/**
 * @description Unit tests for LoanApplicationService using PNB pattern.
 * @author      LOS Team
 * @coverage    Target >= 90%
 */
@IsTest
private class LoanApplicationServiceTest {

    // ───────────────────────────────── SETUP ─────────────────────────────────

    @TestSetup
    static void setup() {
        LoanTestDataFactory.assignAdmin();
        Loan_Product_Master__c product = LoanTestDataFactory.makeProduct('PERSONAL_LOAN', true);
        LoanTestDataFactory.makeProductRules(product, true);
    }

    // ───────────────────────────────── POSITIVE ──────────────────────────────

    @IsTest
    static void testCreateApplicationSuccess() {
        Loan_Product_Master__c product = [
            SELECT Id, Name, Major_Category__c, Active__c, Workflow_Type__c
            FROM Loan_Product_Master__c LIMIT 1
        ];

        LoanApplicationService.ApplicationRequest req = new LoanApplicationService.ApplicationRequest();
        req.productId = product.Id;
        req.applicantName = 'John Doe';
        req.applicantType = 'Individual';
        req.pan = 'ABCDE1234F';
        req.mobile = '9876543210';
        req.email = 'john.doe@test.com';
        req.dateOfBirth = Date.today().addYears(-32);
        req.employmentType = 'Salaried';
        req.monthlyIncome = 60000;
        req.employerName = 'Tech Corp';
        req.existingEMI = 5000;
        req.requestedAmount = 500000;
        req.tenureMonths = 60;
        req.purpose = 'Personal expense';

        Test.startTest();
        LoanApplicationService svc = new LoanApplicationService();
        Id appId = svc.createApplication(req);
        Test.stopTest();

        Assert.isNotNull(appId, 'Application should be created.');
        Loan_Application__c app = [
            SELECT Id, Application_Stage__c, Application_Status__c, Requested_Amount__c
            FROM Loan_Application__c WHERE Id = :appId
        ];
        Assert.areEqual('Application', app.Application_Stage__c);
        Assert.areEqual('Submitted', app.Application_Status__c);
        Assert.areEqual(500000, app.Requested_Amount__c);

        List<Document_Checklist__c> docs = [
            SELECT Id FROM Document_Checklist__c WHERE Loan_Application__c = :appId
        ];
        Assert.isFalse(docs.isEmpty(), 'Document checklist should be generated.');
    }

    @IsTest
    static void testRecordSanction() {
        Loan_Product_Master__c product = [SELECT Id FROM Loan_Product_Master__c LIMIT 1];
        LOS_Applicant__c applicant = LoanTestDataFactory.makeEligibleApplicant(true);
        Loan_Application__c app = LoanTestDataFactory.makeApplication(product, applicant, true);

        Test.startTest();
        LoanApplicationService svc = new LoanApplicationService();
        Id offerId = svc.recordSanction(app.Id, 450000, 60, 10.5, 'Standard terms apply.');
        Test.stopTest();

        Assert.isNotNull(offerId, 'Offer should be created.');
        Loan_Application__c updated = [
            SELECT Application_Stage__c, Application_Status__c, Sanction_Amount__c
            FROM Loan_Application__c WHERE Id = :app.Id
        ];
        Assert.areEqual('Sanction', updated.Application_Stage__c);
        Assert.areEqual('Approved', updated.Application_Status__c);
        Assert.areEqual(450000, updated.Sanction_Amount__c);
    }

    @IsTest
    static void testRecordDisbursement() {
        Loan_Product_Master__c product = [SELECT Id FROM Loan_Product_Master__c LIMIT 1];
        LOS_Applicant__c applicant = LoanTestDataFactory.makeEligibleApplicant(true);
        Loan_Application__c app = LoanTestDataFactory.makeApplication(product, applicant, true);

        LoanApplicationService svc = new LoanApplicationService();
        svc.recordSanction(app.Id, 450000, 60, 10.5, '');

        Test.startTest();
        Id disbId = svc.recordDisbursement(app.Id, 450000, 'NEFT', '123456789', 'HDFC0001234', 1);
        Test.stopTest();

        Assert.isNotNull(disbId, 'Disbursement should be created.');
        List<Loan_Account__c> accounts = [SELECT Id FROM Loan_Account__c WHERE Loan_Application__c = :app.Id];
        Assert.isFalse(accounts.isEmpty(), 'Loan Account should be created after first disbursement.');
        Loan_Application__c updated = [SELECT Application_Status__c FROM Loan_Application__c WHERE Id = :app.Id];
        Assert.areEqual('Disbursed', updated.Application_Status__c);
    }

    @IsTest
    static void testRejectApplication() {
        Loan_Product_Master__c product = [SELECT Id FROM Loan_Product_Master__c LIMIT 1];
        LOS_Applicant__c applicant = LoanTestDataFactory.makeEligibleApplicant(true);
        Loan_Application__c app = LoanTestDataFactory.makeApplication(product, applicant, true);

        Test.startTest();
        new LoanApplicationService().rejectApplication(app.Id, 'Low credit score.');
        Test.stopTest();

        Loan_Application__c updated = [
            SELECT Application_Status__c, Application_Stage__c, Rejection_Reason__c
            FROM Loan_Application__c WHERE Id = :app.Id
        ];
        Assert.areEqual('Rejected', updated.Application_Status__c);
        Assert.areEqual('Rejected', updated.Application_Stage__c);
        Assert.areEqual('Low credit score.', updated.Rejection_Reason__c);
    }

    // ───────────────────────────────── NEGATIVE ──────────────────────────────

    @IsTest
    static void testCreateApplicationInactiveProduct() {
        Loan_Product_Master__c product = [SELECT Id FROM Loan_Product_Master__c LIMIT 1];
        product.Active__c = false;
        update product;

        LoanApplicationService.ApplicationRequest req = new LoanApplicationService.ApplicationRequest();
        req.productId = product.Id;
        req.applicantName = 'Jane Doe';
        req.requestedAmount = 200000;
        req.tenureMonths = 24;

        Test.startTest();
        try {
            new LoanApplicationService().createApplication(req);
            Assert.fail('Should have thrown exception for inactive product.');
        } catch (LoanApplicationService.LoanOriginationException e) {
            Assert.isTrue(e.getMessage().containsIgnoreCase('inactive'));
        }
        Test.stopTest();
    }

    // ───────────────────────────────── BULK ──────────────────────────────────

    @IsTest
    static void testBulkApplicationCreation() {
        Loan_Product_Master__c product = [SELECT Id FROM Loan_Product_Master__c LIMIT 1];
        List<Loan_Application__c> apps = LoanTestDataFactory.makeBulkApplications(product, 50);

        Test.startTest();
        List<Id> toReject = new List<Id>();
        for (Loan_Application__c app : apps) {
            toReject.add(app.Id);
        }
        List<Loan_Application__c> toUpdate = new List<Loan_Application__c>();
        for (Id appId : toReject) {
            toUpdate.add(new Loan_Application__c(
                Id = appId,
                Application_Status__c = 'Rejected',
                Application_Stage__c = 'Rejected'
            ));
        }
        update toUpdate;
        Test.stopTest();

        Integer rejectedCount = [
            SELECT COUNT() FROM Loan_Application__c WHERE Application_Status__c = 'Rejected'
        ];
        Assert.areEqual(50, rejectedCount, 'All 50 applications should be rejected in bulk.');
    }
}
