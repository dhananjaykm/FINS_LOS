/**
 * @description Computes Days-Past-Due and DPD bucket per loan account from the oldest
 *              unpaid, past-due EMI installment, and refreshes Overdue_Amount__c.
 *
 * @flow-candidate
 * @flow-type   Scheduled Flow
 * @author      LOS Team
 */
public with sharing class DPDUpdateBatch implements Database.Batchable<SObject>, Database.Stateful {

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, DPD__c, DPD_Bucket__c, Overdue_Amount__c
            FROM Loan_Account__c
            WHERE Account_Status__c IN (:LOSConstants.ACCOUNT_ACTIVE, :LOSConstants.ACCOUNT_NPA)
            WITH USER_MODE
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Loan_Account__c> scope) {
        Set<Id> accIds = new Map<Id, Loan_Account__c>(scope).keySet();

        Map<Id, Date> oldestDue = new Map<Id, Date>();
        Map<Id, Decimal> overdue = new Map<Id, Decimal>();
        for (EMI_Schedule__c emi : [
            SELECT Loan_Account__c, Due_Date__c, EMI_Amount__c, Paid_Amount__c
            FROM EMI_Schedule__c
            WHERE Loan_Account__c IN :accIds
              AND Status__c IN (:LOSConstants.EMI_PENDING, :LOSConstants.EMI_OVERDUE, :LOSConstants.EMI_PARTIALLY_PAID)
              AND Due_Date__c < TODAY
            WITH USER_MODE
            ORDER BY Due_Date__c ASC
        ]) {
            if (!oldestDue.containsKey(emi.Loan_Account__c)) {
                oldestDue.put(emi.Loan_Account__c, emi.Due_Date__c);
            }
            Decimal due = (emi.EMI_Amount__c == null ? 0 : emi.EMI_Amount__c)
                - (emi.Paid_Amount__c == null ? 0 : emi.Paid_Amount__c);
            overdue.put(emi.Loan_Account__c, (overdue.containsKey(emi.Loan_Account__c) ? overdue.get(emi.Loan_Account__c) : 0) + due);
        }

        for (Loan_Account__c acc : scope) {
            Integer dpd = 0;
            if (oldestDue.containsKey(acc.Id)) {
                dpd = oldestDue.get(acc.Id).daysBetween(Date.today());
                dpd = dpd < 0 ? 0 : dpd;
            }
            acc.DPD__c = dpd;
            acc.DPD_Bucket__c = bucketFor(dpd);
            acc.Overdue_Amount__c = overdue.containsKey(acc.Id) ? overdue.get(acc.Id) : 0;
        }
        update as user scope;
    }

    public void finish(Database.BatchableContext bc) {
        if (!Test.isRunningTest()) {
            Database.executeBatch(new NPAClassificationBatch(), 200);
        }
    }

    @TestVisible
    private static String bucketFor(Integer dpd) {
        if (dpd <= 0)   { return 'Current'; }
        if (dpd <= 30)  { return '1-30'; }
        if (dpd <= 60)  { return '31-60'; }
        if (dpd <= 90)  { return '61-90'; }
        return '90+';
    }
}
