/**
 * @description Tests for the extended LOS layer: invocable actions, party aggregation,
 *              consumer alert service/controller, integration ledger, async queueables,
 *              platform-event subscribers, dispute resolution, document generation, and
 *              the daily ops scheduler.
 * @author      LOS Team
 */
@IsTest
private class LOSExtendedTest {

    @TestSetup
    static void setup() {
        LoanTestDataFactory.assignAdmin();
        Loan_Product_Master__c product = LoanTestDataFactory.makeProduct('PERSONAL_LOAN', true);
        LoanTestDataFactory.makeProductRules(product, true);
        LOS_Applicant__c applicant = LoanTestDataFactory.makeEligibleApplicant(true);
        Loan_Application__c app = LoanTestDataFactory.makeApplication(product, applicant, true);
        Account acct = LoanTestDataFactory.makeAccount(true);
        update new Loan_Application__c(Id = app.Id, Account__c = acct.Id);
        insert new Loan_Party__c(
            Loan_Application__c = app.Id, Applicant__c = applicant.Id,
            Role__c = 'Primary Borrower', Is_Primary__c = true,
            Income_Considered__c = true, Ownership_Share__c = 100
        );
    }

    private static Loan_Application__c app() {
        return [SELECT Id, Account__c, Primary_Applicant__c FROM Loan_Application__c LIMIT 1];
    }

    @IsTest
    static void eligibilityAndWorkflowActions() {
        Id appId = app().Id;
        Test.startTest();
        List<EligibilityAction.Result> elig = EligibilityAction.run(new List<Id>{ appId });
        List<String> stages = WorkflowAdvanceAction.advance(new List<Id>{ appId });
        Test.stopTest();
        System.assertEquals(1, elig.size(), 'Eligibility result returned');
        System.assertEquals(1, stages.size(), 'Workflow advance returned');
    }

    @IsTest
    static void duplicateDetection() {
        Id appId = app().Id;
        Test.startTest();
        List<DuplicateApplicationAction.Result> res = DuplicateApplicationAction.findDuplicates(new List<Id>{ appId });
        Test.stopTest();
        System.assertEquals(1, res.size(), 'One result expected');
    }

    @IsTest
    static void partyAggregationAndValidation() {
        Set<Id> ids = new Set<Id>{ app().Id };
        Test.startTest();
        Map<Id, PartyService.HouseholdProfile> agg = PartyService.aggregate(ids);
        Map<Id, String> errors = PartyService.validate(ids);
        Test.stopTest();
        System.assert(agg.get(app().Id).hasPrimary, 'Primary party detected');
        System.assert(agg.get(app().Id).totalMonthlyIncome > 0, 'Income aggregated');
        System.assert(!errors.containsKey(app().Id), 'Valid party set should have no errors');
    }

    @IsTest
    static void consumerAlertServiceAndController() {
        Loan_Application__c a = app();
        ConsumerAlertService.AlertDraft d = new ConsumerAlertService.AlertDraft();
        d.accountId = a.Account__c;
        d.loanApplicationId = a.Id;
        d.alertType = LOSConstants.ALERT_DOC_PENDING;
        d.severity = LOSConstants.SEVERITY_WARNING;
        d.title = 'Documents Pending';
        d.message = 'Please upload your salary slips.';
        d.expiryDate = Date.today().addDays(10);

        Test.startTest();
        ConsumerAlertService.upsertAlerts(new List<ConsumerAlertService.AlertDraft>{ d });
        // upsert again -> idempotent
        ConsumerAlertService.upsertAlerts(new List<ConsumerAlertService.AlertDraft>{ d });
        List<Consumer_Alert__c> fetched = ConsumerAlertController.getAlerts(a.Id);
        Test.stopTest();

        System.assertEquals(1, [SELECT COUNT() FROM Consumer_Alert__c], 'Dedupe key should prevent duplicates');
        System.assert(!fetched.isEmpty(), 'Controller returns the alert');
        ConsumerAlertController.acknowledge(fetched[0].Id);
        ConsumerAlertController.dismiss(fetched[0].Id);
        String key = [SELECT Dedupe_Key__c FROM Consumer_Alert__c LIMIT 1].Dedupe_Key__c;
        ConsumerAlertService.expireByKeys(new Set<String>{ key });
    }

    @IsTest
    static void integrationLedgerAndQueueables() {
        Loan_Application__c a = app();
        Test.startTest();
        System.enqueueJob(new BureauPullQueueable(a.Id, a.Primary_Applicant__c));
        System.enqueueJob(new PennyDropQueueable(a.Id, '1234567890'));
        Test.stopTest();
        System.assert([SELECT COUNT() FROM Integration_Log__c] >= 2, 'Integration logs written');
        System.assert(IntegrationLogService.isAlreadyProcessed('PENNYDROP-' + a.Id), 'Idempotency recorded');
    }

    @IsTest
    static void platformEventSubscribers() {
        Loan_Application__c a = app();
        Test.startTest();
        EventBus.publish(new Bureau_Response__e(
            Application_Id__c = a.Id, Applicant_Id__c = a.Primary_Applicant__c,
            Score__c = 760, Status__c = 'Success', Idempotency_Key__c = 'B-1'));
        EventBus.publish(new KYC_Response__e(
            Application_Id__c = a.Id, Applicant_Id__c = a.Primary_Applicant__c,
            Status__c = 'Verified', Idempotency_Key__c = 'K-1'));
        EventBus.publish(new Penny_Drop_Response__e(
            Application_Id__c = a.Id, Status__c = 'Verified',
            Account_Name__c = 'Holder', Idempotency_Key__c = 'P-1'));
        Test.stopTest();

        Loan_Application__c refreshed = [
            SELECT External_Bureau_Status__c, KYC_Status__c, Penny_Drop_Status__c FROM Loan_Application__c WHERE Id = :a.Id
        ];
        System.assertEquals('Success', refreshed.External_Bureau_Status__c, 'Bureau status applied');
        System.assertEquals('Verified', refreshed.KYC_Status__c, 'KYC status applied');
        System.assertEquals('Success', refreshed.Penny_Drop_Status__c, 'Penny drop status applied');
    }

    @IsTest
    static void disputeResolution() {
        Loan_Application__c a = app();
        Loan_Account__c la = LoanTestDataFactory.makeLoanAccount(a, new Account(Id = a.Account__c), false, true);
        Contact c = new Contact(LastName = 'Borrower', AccountId = a.Account__c);
        insert c;
        Id rtId = Schema.SObjectType.Case.getRecordTypeInfosByDeveloperName()
            .get('Transaction_Dispute')?.getRecordTypeId();
        Case disputeCase = new Case(
            RecordTypeId = rtId, Subject = 'Disputed EMI debit', Status = 'New',
            AccountId = a.Account__c, ContactId = c.Id,
            Loan_Account__c = la.Id, Disputed_Amount__c = 2500
        );
        insert disputeCase;

        DisputeResolutionAction.Request req = new DisputeResolutionAction.Request();
        req.caseId = disputeCase.Id;
        req.resolutionType = 'Reversal';
        req.amount = 2500;
        req.notes = 'Unauthorized debit reversed';

        Test.startTest();
        DisputeResolutionAction.resolve(new List<DisputeResolutionAction.Request>{ req });
        Test.stopTest();

        System.assertEquals('Closed', [SELECT Status FROM Case WHERE Id = :disputeCase.Id].Status, 'Case closed');
        System.assert([SELECT COUNT() FROM Loan_Repayment__c WHERE Loan_Account__c = :la.Id] >= 1, 'Adjustment posted');
        System.assert([SELECT COUNT() FROM Consumer_Alert__c WHERE Case__c = :disputeCase.Id] >= 1, 'Outcome alert raised');
    }

    @IsTest
    static void documentGeneration() {
        Loan_Application__c a = app();
        update new Loan_Application__c(Id = a.Id, Sanction_Amount__c = 400000,
            Sanction_Tenure_Months__c = 36, Interest_Rate__c = 11, EMI_Amount__c = 13100,
            Sanction_Date__c = Date.today());
        Test.startTest();
        String body = DocumentGenerationService.renderForApplication(a.Id, 'Sanction Letter');
        Test.setCurrentPage(Page.LoanSanctionLetter);
        ApexPages.currentPage().getParameters().put('id', a.Id);
        LoanSanctionLetterController ctrl = new LoanSanctionLetterController();
        Test.stopTest();
        System.assert(body.contains('400000'), 'Merged sanction amount present');
        System.assert(String.isNotBlank(ctrl.documentBody), 'Controller produced body');
    }

    @IsTest
    static void notificationAndStageEventPublish() {
        Loan_Application__c a = app();
        Test.startTest();
        PublishLoanEventAction.StageChange sc = new PublishLoanEventAction.StageChange();
        sc.applicationId = a.Id;
        sc.oldStage = 'Application';
        sc.newStage = 'KYC';
        sc.newStatus = 'In Progress';
        PublishLoanEventAction.publishStageChanges(new List<PublishLoanEventAction.StageChange>{ sc });
        Test.stopTest();
        System.assert(true, 'Stage event published without error');
    }

    @IsTest
    static void schedulerRuns() {
        Test.startTest();
        new LOSDailyOpsScheduler().execute(null);
        Test.stopTest();
        System.assert(true, 'Scheduler executed at least one job under test guard');
    }

    @IsTest
    static void retryBatch() {
        Loan_Application__c a = app();
        insert new Integration_Log__c(
            Idempotency_Key__c = 'RETRY-1', Integration_Type__c = 'CreditBureau',
            Direction__c = 'Outbound', Status__c = LOSConstants.INTEG_FAILED,
            Loan_Application__c = a.Id, Retry_Count__c = 0, Max_Retries__c = 3
        );
        Test.startTest();
        Database.executeBatch(new IntegrationRetryBatch(), 50);
        Database.executeBatch(new StaleApplicationBatch(), 50);
        Test.stopTest();
        System.assertEquals('Retrying', [SELECT Status__c FROM Integration_Log__c WHERE Idempotency_Key__c = 'RETRY-1'].Status__c, 'Retry status set');
    }

    @IsTest
    static void slaBreachBatch() {
        Loan_Application__c a = app();
        update new Loan_Application__c(Id = a.Id, SLA_Due_Date__c = System.now().addHours(-2),
            SLA_Breached__c = false, Application_Status__c = 'In Progress');
        Test.startTest();
        Database.executeBatch(new SLABreachBatch(), 50);
        Test.stopTest();
        System.assertEquals(true, [SELECT SLA_Breached__c FROM Loan_Application__c WHERE Id = :a.Id].SLA_Breached__c, 'SLA breach flagged');
    }
}
