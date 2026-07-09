/**
 * @description Regenerates contextual Consumer_Alert__c records across the active book:
 *              upcoming/pending EMI reminders and overdue/bad-debt warnings. Expired
 *              alerts are swept in finish(). Idempotent via dedupe keys.
 *
 * @flow-candidate
 * @flow-type   Scheduled Flow
 * @flow-object Consumer_Alert__c
 * @author      LOS Team
 */
public with sharing class ConsumerAlertRefreshBatch implements Database.Batchable<SObject>, Database.Stateful {

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, Account__c, DPD__c, Overdue_Amount__c, Next_EMI_Date__c, EMI_Amount__c,
                   Account_Status__c
            FROM Loan_Account__c
            WHERE Account_Status__c IN (:LOSConstants.ACCOUNT_ACTIVE, :LOSConstants.ACCOUNT_NPA)
              AND Account__c != null
            WITH USER_MODE
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Loan_Account__c> scope) {
        List<ConsumerAlertService.AlertDraft> drafts = new List<ConsumerAlertService.AlertDraft>();
        for (Loan_Account__c acc : scope) {
            Decimal overdue = acc.Overdue_Amount__c == null ? 0 : acc.Overdue_Amount__c;
            Integer dpd = acc.DPD__c == null ? 0 : Integer.valueOf(acc.DPD__c);

            if (overdue > 0) {
                ConsumerAlertService.AlertDraft a = new ConsumerAlertService.AlertDraft();
                a.accountId = acc.Account__c;
                a.loanAccountId = acc.Id;
                a.alertType = dpd > 90 ? LOSConstants.ALERT_OVERDUE : LOSConstants.ALERT_PENDING_EMI;
                a.severity = dpd > 90 ? LOSConstants.SEVERITY_CRITICAL
                    : (dpd > 0 ? LOSConstants.SEVERITY_WARNING : LOSConstants.SEVERITY_INFO);
                a.title = dpd > 90 ? 'Loan Overdue - Action Required' : 'EMI Payment Due';
                a.message = 'Overdue amount of ' + overdue + ' (DPD ' + dpd + '). Please pay to avoid penalties.';
                a.actionLabel = 'Pay Now';
                a.effectiveDate = Date.today();
                a.expiryDate = Date.today().addDays(15);
                drafts.add(a);
            } else if (acc.Next_EMI_Date__c != null && acc.Next_EMI_Date__c <= Date.today().addDays(5)) {
                ConsumerAlertService.AlertDraft a = new ConsumerAlertService.AlertDraft();
                a.accountId = acc.Account__c;
                a.loanAccountId = acc.Id;
                a.alertType = LOSConstants.ALERT_PENDING_EMI;
                a.severity = LOSConstants.SEVERITY_INFO;
                a.title = 'Upcoming EMI';
                a.message = 'Your next EMI of ' + acc.EMI_Amount__c + ' is due on ' + acc.Next_EMI_Date__c.format() + '.';
                a.actionLabel = 'View Schedule';
                a.effectiveDate = Date.today();
                a.expiryDate = acc.Next_EMI_Date__c;
                drafts.add(a);
            }
        }
        if (!drafts.isEmpty()) {
            ConsumerAlertService.upsertAlerts(drafts);
        }
    }

    public void finish(Database.BatchableContext bc) {
        ConsumerAlertService.expireOverdueAlerts();
    }
}
