/**
 * @description Tests for the loan-servicing layer: EMI schedule generation, NACH posting,
 *              DPD/NPA, interest accrual, late fees, roll-ups, offer expiry, consumer
 *              alert refresh, commission, and asset creation.
 * @author      LOS Team
 */
@IsTest
private class LOSServicingTest {

    @TestSetup
    static void setup() {
        LoanTestDataFactory.assignAdmin();
        Loan_Product_Master__c product = LoanTestDataFactory.makeProduct('PERSONAL_LOAN', true);
        LOS_Applicant__c applicant = LoanTestDataFactory.makeEligibleApplicant(true);
        Loan_Application__c app = LoanTestDataFactory.makeApplication(product, applicant, true);
        Account acct = LoanTestDataFactory.makeAccount(true);
        // NACH false so installments stay pending for DPD / late-fee tests
        LoanTestDataFactory.makeLoanAccount(app, acct, false, true);
    }

    private static Loan_Account__c getLoanAccount() {
        return [SELECT Id, Account__c, Asset__c FROM Loan_Account__c LIMIT 1];
    }

    @IsTest
    static void scheduleGeneratedOnBooking() {
        Loan_Account__c la = getLoanAccount();
        Integer count = [SELECT COUNT() FROM EMI_Schedule__c WHERE Loan_Account__c = :la.Id];
        System.assertEquals(12, count, 'Expected 12 monthly installments');
        System.assertNotEquals(null, la.Asset__c, 'Asset should be created and linked on booking');
    }

    @IsTest
    static void nachPostingCollectsDueEmis() {
        Loan_Account__c la = getLoanAccount();
        update new Loan_Account__c(Id = la.Id, NACH_Registered__c = true);

        Test.startTest();
        Database.executeBatch(new EMIPostingBatch(), 50);
        Test.stopTest();

        Integer paid = [SELECT COUNT() FROM EMI_Schedule__c WHERE Loan_Account__c = :la.Id AND Status__c = 'Paid'];
        System.assert(paid >= 1, 'At least the due installment should be auto-collected');
        Integer repayments = [SELECT COUNT() FROM Loan_Repayment__c WHERE Loan_Account__c = :la.Id];
        System.assert(repayments >= 1, 'A repayment should be posted');
    }

    @IsTest
    static void dpdAndNpaClassification() {
        Loan_Account__c la = getLoanAccount();
        Test.startTest();
        Database.executeBatch(new DPDUpdateBatch(), 50);
        Test.stopTest();

        Loan_Account__c refreshed = [SELECT DPD__c, DPD_Bucket__c, Overdue_Amount__c FROM Loan_Account__c WHERE Id = :la.Id];
        System.assert(refreshed.DPD__c >= 1, 'DPD should be positive for the past-due installment');
        System.assert(refreshed.Overdue_Amount__c > 0, 'Overdue amount should be populated');

        Database.executeBatch(new NPAClassificationBatch(), 50);
        Loan_Account__c afterNpa = [SELECT NPA_Classification__c FROM Loan_Account__c WHERE Id = :la.Id];
        System.assertNotEquals(null, afterNpa.NPA_Classification__c, 'NPA classification should be set');
    }

    @IsTest
    static void interestAccrual() {
        Loan_Account__c la = getLoanAccount();
        Test.startTest();
        Database.executeBatch(new InterestAccrualBatch(), 50);
        Test.stopTest();
        Loan_Account__c refreshed = [SELECT Accrued_Interest__c FROM Loan_Account__c WHERE Id = :la.Id];
        System.assert(refreshed.Accrued_Interest__c > 0, 'Interest should accrue');
    }

    @IsTest
    static void lateFeeApplication() {
        Loan_Account__c la = getLoanAccount();
        Test.startTest();
        Database.executeBatch(new LateFeeBatch(), 50);
        Test.stopTest();
        Integer overdue = [SELECT COUNT() FROM EMI_Schedule__c WHERE Loan_Account__c = :la.Id AND Status__c = 'Overdue'];
        System.assert(overdue >= 1, 'Past-due installment should be flagged overdue with a late fee');
    }

    @IsTest
    static void rollupRecalc() {
        Test.startTest();
        Database.executeBatch(new RollupRecalcBatch(), 50);
        Test.stopTest();
        Loan_Account__c refreshed = [SELECT Total_Paid__c, EMI_Remaining__c FROM Loan_Account__c LIMIT 1];
        System.assertNotEquals(null, refreshed.EMI_Remaining__c, 'Remaining EMIs recomputed');
    }

    @IsTest
    static void offerExpiryAndAlerts() {
        Loan_Application__c app = [SELECT Id, Account__c FROM Loan_Application__c LIMIT 1];
        update new Loan_Application__c(Id = app.Id, Account__c = getLoanAccount().Account__c);
        insert new Loan_Offer__c(
            Loan_Application__c = app.Id,
            Sanctioned_Amount__c = 100000,
            Interest_Rate__c = 12,
            Tenure_Months__c = 12,
            Offer_Date__c = Date.today().addDays(-40),
            Offer_Expiry_Date__c = Date.today().addDays(-1),
            Offer_Status__c = 'Issued'
        );
        Test.startTest();
        Database.executeBatch(new OfferExpiryBatch(), 50);
        Test.stopTest();
        Integer expired = [SELECT COUNT() FROM Loan_Offer__c WHERE Offer_Status__c = 'Expired'];
        System.assertEquals(1, expired, 'Past-expiry offer should be expired');
    }

    @IsTest
    static void consumerAlertRefresh() {
        Database.executeBatch(new DPDUpdateBatch(), 50);
        Test.startTest();
        Database.executeBatch(new ConsumerAlertRefreshBatch(), 50);
        Test.stopTest();
        Integer alerts = [SELECT COUNT() FROM Consumer_Alert__c];
        System.assert(alerts >= 1, 'Refresh should generate at least one alert for the overdue account');
    }

    @IsTest
    static void commissionAccrualAndPayout() {
        insert new Commission_Plan__c(
            Name = 'Origination 1%', Scope__c = 'Channel', Method__c = 'Percent of Disbursed',
            Rate__c = 1, Active__c = true, Clawback_Period_Days__c = 180
        );
        Loan_Account__c la = getLoanAccount();
        Test.startTest();
        CommissionService.accrueForAccounts(new Set<Id>{ la.Id });
        Database.executeBatch(new CommissionPayoutBatch(), 50);
        Test.stopTest();
        Integer paid = [SELECT COUNT() FROM Commission__c WHERE Status__c = 'Paid'];
        System.assert(paid >= 1, 'Commission should be accrued and paid');
        CommissionService.clawback(new Set<Id>{ la.Id }, 'Foreclosed early');
        Integer clawed = [SELECT COUNT() FROM Commission__c WHERE Status__c = 'Clawback'];
        System.assertEquals(1, clawed, 'Commission should be clawed back');
    }
}
