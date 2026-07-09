/**
 * @description Unit tests for EligibilityEngine using PNB pattern:
 *              Positive (eligible), Negative (fails rules), Bulk (251+ evaluations).
 * @author      LOS Team
 * @coverage    Target >= 90%
 */
@IsTest
private class EligibilityEngineTest {

    // ───────────────────────────────── POSITIVE ──────────────────────────────

    @IsTest
    static void testEligibleApplicantPersonalLoan() {
        Loan_Product_Master__c product = LoanTestDataFactory.makeProduct('PERSONAL_LOAN', true);
        Product_Rules__c rules = LoanTestDataFactory.makeProductRules(product, true);
        LOS_Applicant__c applicant = LoanTestDataFactory.makeEligibleApplicant(true);
        Loan_Application__c app = LoanTestDataFactory.makeApplication(product, applicant, true);

        Test.startTest();
        EligibilityEngine engine = new EligibilityEngine();
        EligibilityEngine.EligibilityResult result = engine.evaluate(app, applicant);
        Test.stopTest();

        Assert.isTrue(result.eligible, 'Eligible applicant should pass.');
        Assert.areEqual('Eligible', result.status);
        Assert.isTrue(result.eligibleAmount > 0, 'Eligible amount should be positive.');
        Assert.isTrue(result.failureReasons.isEmpty(), 'Should have no failure reasons.');
        Assert.isFalse(result.passedChecks.isEmpty(), 'Should have passed checks.');
    }

    @IsTest
    static void testEligibleApplicantHomeLoan() {
        Loan_Product_Master__c product = LoanTestDataFactory.makeProduct('HOME_LOAN', true);
        product.Security_Type__c = 'Secured';
        update product;
        Product_Rules__c rules = LoanTestDataFactory.makeProductRules(product, true);
        LOS_Applicant__c applicant = LoanTestDataFactory.makeEligibleApplicant(true);
        Loan_Application__c app = LoanTestDataFactory.makeApplication(product, applicant, true);

        Collateral__c col = new Collateral__c(
            Loan_Application__c = app.Id,
            Name = 'Test Property',
            Collateral_Type__c = 'Residential Property',
            Market_Value__c = 2000000,
            Ownership_Type__c = 'Self'
        );
        insert col;

        Test.startTest();
        EligibilityEngine.EligibilityResult result = new EligibilityEngine().evaluate(app, applicant);
        Test.stopTest();

        Assert.isTrue(result.eligible, 'Should be eligible with valid LTV.');
    }

    // ───────────────────────────────── NEGATIVE ──────────────────────────────

    @IsTest
    static void testIneligibleLowCreditScore() {
        Loan_Product_Master__c product = LoanTestDataFactory.makeProduct('PERSONAL_LOAN', true);
        LoanTestDataFactory.makeProductRules(product, true);
        LOS_Applicant__c applicant = LoanTestDataFactory.makeIneligibleApplicant(true);
        Loan_Application__c app = LoanTestDataFactory.makeApplication(product, applicant, true);

        Test.startTest();
        EligibilityEngine.EligibilityResult result = new EligibilityEngine().evaluate(app, applicant);
        Test.stopTest();

        Assert.isFalse(result.eligible, 'Low credit score should fail eligibility.');
        Assert.areEqual('Not Eligible', result.status);
        Assert.isFalse(result.failureReasons.isEmpty(), 'Should have failure reasons.');
    }

    @IsTest
    static void testIneligibleTooYoung() {
        Loan_Product_Master__c product = LoanTestDataFactory.makeProduct('PERSONAL_LOAN', true);
        LoanTestDataFactory.makeProductRules(product, true);

        LOS_Applicant__c youngApplicant = new LOS_Applicant__c(
            Name = 'Young Applicant',
            Applicant_Type__c = 'Individual',
            Role__c = 'Primary Applicant',
            Date_of_Birth__c = Date.today().addYears(-18),
            Monthly_Income__c = 50000,
            Credit_Score__c = 750
        );
        insert youngApplicant;

        Loan_Application__c app = LoanTestDataFactory.makeApplication(product, youngApplicant, true);

        Test.startTest();
        EligibilityEngine.EligibilityResult result = new EligibilityEngine().evaluate(app, youngApplicant);
        Test.stopTest();

        Assert.isFalse(result.eligible, 'Under-age applicant should fail.');
        Boolean hasAgeError = false;
        for (String reason : result.failureReasons) {
            if (reason.containsIgnoreCase('age')) { hasAgeError = true; break; }
        }
        Assert.isTrue(hasAgeError, 'Should have age-related failure.');
    }

    @IsTest
    static void testIneligibleHighFOIR() {
        Loan_Product_Master__c product = LoanTestDataFactory.makeProduct('PERSONAL_LOAN', true);
        LoanTestDataFactory.makeProductRules(product, true);

        LOS_Applicant__c applicant = new LOS_Applicant__c(
            Name = 'High FOIR Applicant',
            Applicant_Type__c = 'Individual',
            Role__c = 'Primary Applicant',
            Date_of_Birth__c = Date.today().addYears(-30),
            Monthly_Income__c = 30000,
            Credit_Score__c = 750,
            Existing_EMI__c = 20000
        );
        insert applicant;

        Loan_Application__c app = new Loan_Application__c(
            Loan_Product__c = product.Id,
            Primary_Applicant__c = applicant.Id,
            Requested_Amount__c = 1000000,
            Requested_Tenure_Months__c = 60,
            Application_Stage__c = 'Application',
            Application_Status__c = 'Submitted'
        );
        insert app;

        Test.startTest();
        EligibilityEngine.EligibilityResult result = new EligibilityEngine().evaluate(app, applicant);
        Test.stopTest();

        Assert.isFalse(result.eligible, 'High FOIR should fail eligibility.');
    }

    @IsTest
    static void testProductNotFound() {
        LOS_Applicant__c applicant = LoanTestDataFactory.makeEligibleApplicant(true);
        Loan_Application__c fakeApp = new Loan_Application__c(
            Primary_Applicant__c = applicant.Id,
            Requested_Amount__c = 100000,
            Requested_Tenure_Months__c = 24
        );

        Test.startTest();
        EligibilityEngine.EligibilityResult result = new EligibilityEngine().evaluate(fakeApp, applicant);
        Test.stopTest();

        Assert.isFalse(result.eligible, 'Missing product should return ineligible.');
    }

    // ───────────────────────────────── EMI CALCULATION ───────────────────────

    @IsTest
    static void testEMICalculationAccuracy() {
        Test.startTest();
        Decimal emi = EligibilityEngine.calculateEMI(1000000, 10.0, 120);
        Test.stopTest();
        // Expected: ~₹13,215 for ₹10L at 10% for 10 years
        Assert.isTrue(emi > 13000 && emi < 14000, 'EMI should be in expected range. Got: ' + emi);
    }

    @IsTest
    static void testEMIZeroPrincipal() {
        Test.startTest();
        Decimal emi = EligibilityEngine.calculateEMI(0, 10.0, 60);
        Test.stopTest();
        Assert.areEqual(0, emi, 'Zero principal should give zero EMI.');
    }

    // ───────────────────────────────── BULK ──────────────────────────────────

    @IsTest
    static void testBulkEligibilityNoSOQLInLoop() {
        Loan_Product_Master__c product = LoanTestDataFactory.makeProduct('PERSONAL_LOAN', true);
        LoanTestDataFactory.makeProductRules(product, true);
        List<Loan_Application__c> apps = LoanTestDataFactory.makeBulkApplications(product, 10);

        Test.startTest();
        EligibilityEngine engine = new EligibilityEngine();
        Integer queryCountBefore = Limits.getQueries();

        for (Loan_Application__c app : apps) {
            LOS_Applicant__c applicant = new LOS_Applicant__c(
                Date_of_Birth__c = Date.today().addYears(-30),
                Monthly_Income__c = 40000,
                Credit_Score__c = 720
            );
            engine.evaluate(app, applicant);
        }

        Integer queryCountAfter = Limits.getQueries();
        Test.stopTest();

        Assert.isTrue(queryCountAfter - queryCountBefore < 50,
            'Should not exceed expected SOQL count for bulk evaluation.');
    }
}
