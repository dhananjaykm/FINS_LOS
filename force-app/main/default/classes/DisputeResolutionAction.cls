/**
 * @description Resolves transaction-dispute Cases: applies provisional credit or final
 *              adjustment to the loan account (as a reversing Loan_Repayment__c), closes
 *              the case, and raises a customer-facing Consumer_Alert__c with the outcome.
 *
 * @flow-candidate
 * @flow-type   Screen Flow / Autolaunched Flow
 * @flow-action DisputeResolutionAction.resolve
 * @flow-object Case
 * @author      LOS Team
 */
public with sharing class DisputeResolutionAction {

    // Resolution outcomes that credit the customer's loan account.
    private static final Set<String> CREDIT_OUTCOMES = new Set<String>{
        'Adjustment', 'Reversal', 'Provisional Credit', 'Merchant Chargeback'
    };
    // Maps a resolution outcome to a valid Loan_Repayment__c transaction type.
    private static final Set<String> REPAYMENT_TYPES = new Set<String>{
        'Adjustment', 'Reversal', 'Provisional Credit'
    };

    public class Request {
        @InvocableVariable(required=true) public Id caseId;
        // Picklist value: Adjustment / Reversal / Provisional Credit / Merchant Chargeback / Rejected / No Action
        @InvocableVariable(required=true) public String resolutionType;
        @InvocableVariable public Decimal amount;
        @InvocableVariable public String notes;
    }

    @InvocableMethod(label='Resolve Transaction Dispute'
                     description='Applies adjustments and closes dispute cases')
    public static void resolve(List<Request> requests) {
        if (requests == null || requests.isEmpty()) {
            return;
        }
        Map<Id, Request> byCaseId = new Map<Id, Request>();
        for (Request r : requests) {
            byCaseId.put(r.caseId, r);
        }

        List<Case> cases = [
            SELECT Id, Status, Loan_Account__c, Loan_Repayment__c, Disputed_Amount__c,
                   AccountId, ContactId
            FROM Case
            WHERE Id IN :byCaseId.keySet()
            WITH USER_MODE
        ];

        List<Loan_Repayment__c> adjustments = new List<Loan_Repayment__c>();
        List<Case> caseUpdates = new List<Case>();
        List<ConsumerAlertService.AlertDraft> alerts = new List<ConsumerAlertService.AlertDraft>();

        for (Case c : cases) {
            Request r = byCaseId.get(c.Id);
            Decimal amt = r.amount != null ? r.amount : c.Disputed_Amount__c;

            if (CREDIT_OUTCOMES.contains(r.resolutionType)
                && c.Loan_Account__c != null && amt != null && amt > 0) {
                String txnType = REPAYMENT_TYPES.contains(r.resolutionType) ? r.resolutionType : 'Adjustment';
                adjustments.add(new Loan_Repayment__c(
                    Loan_Account__c = c.Loan_Account__c,
                    EMI_Schedule__c = null,
                    Transaction_Type__c = txnType,
                    Amount__c = amt,
                    Transaction_Date__c = Date.today(),
                    Mode__c = 'System',
                    Reference_Number__c = 'DISP-' + c.Id,
                    Status__c = LOSConstants.REPAY_POSTED,
                    Idempotency_Key__c = 'DISP-' + c.Id
                ));
            }

            caseUpdates.add(new Case(
                Id = c.Id,
                Status = 'Closed',
                Resolution_Type__c = r.resolutionType,
                Provisional_Credit__c = r.resolutionType == 'Provisional Credit' ? amt : null,
                Resolution_Notes__c = r.notes
            ));

            ConsumerAlertService.AlertDraft a = new ConsumerAlertService.AlertDraft();
            a.accountId = c.AccountId;
            a.contactId = c.ContactId;
            a.loanAccountId = c.Loan_Account__c;
            a.caseId = c.Id;
            a.alertType = LOSConstants.ALERT_DISPUTE;
            a.severity = LOSConstants.SEVERITY_INFO;
            a.title = 'Dispute ' + r.resolutionType;
            a.message = 'Your dispute has been resolved: ' + r.resolutionType
                + (amt != null && amt > 0 ? ' (amount ' + amt + ')' : '') + '.';
            a.effectiveDate = Date.today();
            a.expiryDate = Date.today().addDays(30);
            alerts.add(a);
        }

        if (!adjustments.isEmpty()) {
            insert as user adjustments;
        }
        if (!caseUpdates.isEmpty()) {
            update as user caseUpdates;
        }
        if (!alerts.isEmpty()) {
            ConsumerAlertService.upsertAlerts(alerts);
        }
    }
}
