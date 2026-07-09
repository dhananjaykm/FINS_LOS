/**
 * @description Integration tests for the object triggers and their handlers:
 *              applicant normalisation and application defaulting / date stamping /
 *              record-type assignment, plus the bypass path.
 * @author      LOS Team
 */
@IsTest
private class LOSTriggerTest {

    @IsTest
    static void applicant_normalisedOnInsertAndUpdate() {
        LOS_Applicant__c a = new LOS_Applicant__c(
            Name = 'Trigger Applicant',
            PAN__c = 'abcde1234f',
            Mobile__c = '9999999999',
            Date_of_Birth__c = Date.today().addYears(-30),
            Monthly_Income__c = 50000,
            Employment_Type__c = 'Salaried'
        );

        Test.startTest();
        insert a;
        Test.stopTest();

        LOS_Applicant__c inserted = [
            SELECT PAN__c, Annual_Income__c, Applicant_Type__c, Role__c
            FROM LOS_Applicant__c WHERE Id = :a.Id
        ];
        System.assertEquals('ABCDE1234F', inserted.PAN__c, 'PAN should be uppercased');
        System.assertEquals(600000, inserted.Annual_Income__c, 'Annual income derived from monthly');
        System.assertEquals(LOSConstants.APPLICANT_INDIVIDUAL, inserted.Applicant_Type__c, 'Default applicant type');
        System.assertEquals(LOSConstants.ROLE_PRIMARY, inserted.Role__c, 'Default role');

        inserted.Monthly_Income__c = 80000;
        update inserted;
        LOS_Applicant__c updated = [SELECT Annual_Income__c FROM LOS_Applicant__c WHERE Id = :a.Id];
        System.assertEquals(960000, updated.Annual_Income__c, 'Annual income recomputed on monthly change');
    }

    @IsTest
    static void application_defaultsAndRecordTypeOnInsert() {
        Loan_Product_Master__c product = LoanTestDataFactory.makeProduct(LOSConstants.WF_HOME, true);
        LOS_Applicant__c applicant = LoanTestDataFactory.makeEligibleApplicant(true);

        Loan_Application__c app = new Loan_Application__c(
            Loan_Product__c = product.Id,
            Primary_Applicant__c = applicant.Id,
            Requested_Amount__c = 500000,
            Requested_Tenure_Months__c = 60
        );

        Test.startTest();
        insert app;
        Test.stopTest();

        Loan_Application__c inserted = [
            SELECT Application_Stage__c, Application_Status__c, RecordTypeId, Is_Eligible__c
            FROM Loan_Application__c WHERE Id = :app.Id
        ];
        System.assertEquals(LOSConstants.STAGE_APPLICATION, inserted.Application_Stage__c, 'Default stage');
        System.assertEquals(LOSConstants.STATUS_DRAFT, inserted.Application_Status__c, 'Default status');
        System.assertNotEquals(null, inserted.RecordTypeId, 'Record type auto-assigned from product category');
        System.assertEquals(false, inserted.Is_Eligible__c, 'Eligibility defaults to false');
    }

    @IsTest
    static void application_lifecycleDateStamping() {
        Loan_Product_Master__c product = LoanTestDataFactory.makeProduct(LOSConstants.WF_PERSONAL, true);
        LOS_Applicant__c applicant = LoanTestDataFactory.makeEligibleApplicant(true);

        Loan_Application__c app = new Loan_Application__c(
            Loan_Product__c = product.Id,
            Primary_Applicant__c = applicant.Id,
            Requested_Amount__c = 300000,
            Requested_Tenure_Months__c = 48,
            Application_Status__c = LOSConstants.STATUS_SUBMITTED
        );
        insert app;

        Loan_Application__c afterInsert = [SELECT Submission_Date__c FROM Loan_Application__c WHERE Id = :app.Id];
        System.assertNotEquals(null, afterInsert.Submission_Date__c, 'Submission date stamped on submitted insert');

        Test.startTest();
        update new Loan_Application__c(Id = app.Id, Application_Status__c = LOSConstants.STATUS_APPROVED);
        Loan_Application__c approved = [SELECT Sanction_Date__c FROM Loan_Application__c WHERE Id = :app.Id];
        System.assertNotEquals(null, approved.Sanction_Date__c, 'Sanction date stamped on approval');

        update new Loan_Application__c(Id = app.Id, Application_Status__c = LOSConstants.STATUS_DISBURSED);
        Loan_Application__c disbursed = [SELECT Disbursement_Date__c FROM Loan_Application__c WHERE Id = :app.Id];
        System.assertNotEquals(null, disbursed.Disbursement_Date__c, 'Disbursement date stamped on disbursal');
        Test.stopTest();
    }

    @IsTest
    static void bypass_skipsApplicantNormalisation() {
        TriggerHandler.bypass('LOSApplicantTriggerHandler');

        LOS_Applicant__c a = new LOS_Applicant__c(
            Name = 'Bypassed Applicant',
            PAN__c = 'lower1234x',
            Mobile__c = '8888888888',
            Date_of_Birth__c = Date.today().addYears(-30),
            Monthly_Income__c = 50000,
            Applicant_Type__c = LOSConstants.APPLICANT_INDIVIDUAL,
            Role__c = LOSConstants.ROLE_PRIMARY
        );
        insert a;
        TriggerHandler.clearBypass('LOSApplicantTriggerHandler');

        LOS_Applicant__c inserted = [SELECT PAN__c, Annual_Income__c FROM LOS_Applicant__c WHERE Id = :a.Id];
        System.assertEquals('lower1234x', inserted.PAN__c, 'PAN not normalised when handler bypassed');
        System.assertEquals(null, inserted.Annual_Income__c, 'Annual income not derived when handler bypassed');
    }
}
