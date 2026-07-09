/**
 * @description Recomputes summary fields on Loan_Account__c from child EMI schedules and
 *              repayments: Total_Paid__c, EMI_Paid__c, EMI_Remaining__c,
 *              Outstanding_Balance__c, Next_EMI_Date__c. Replaces fragile roll-up
 *              summaries with a deterministic, bulk recompute.
 *
 * @flow-candidate
 * @flow-type   Scheduled Flow
 * @author      LOS Team
 */
public with sharing class RollupRecalcBatch implements Database.Batchable<SObject>, Database.Stateful {

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, Principal_Amount__c, Tenure_Months__c
            FROM Loan_Account__c
            WHERE Account_Status__c != :LOSConstants.ACCOUNT_CLOSED
            WITH USER_MODE
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Loan_Account__c> scope) {
        Set<Id> accIds = new Map<Id, Loan_Account__c>(scope).keySet();

        Map<Id, Decimal> principalPaid = new Map<Id, Decimal>();
        Map<Id, Decimal> totalPaid = new Map<Id, Decimal>();
        for (AggregateResult ar : [
            SELECT Loan_Account__c acc, SUM(Amount__c) amt, SUM(Principal_Component__c) prin
            FROM Loan_Repayment__c
            WHERE Loan_Account__c IN :accIds AND Status__c = :LOSConstants.REPAY_POSTED
            WITH USER_MODE
            GROUP BY Loan_Account__c
        ]) {
            Id acc = (Id) ar.get('acc');
            totalPaid.put(acc, (Decimal) ar.get('amt'));
            principalPaid.put(acc, ar.get('prin') == null ? 0 : (Decimal) ar.get('prin'));
        }

        Map<Id, Integer> paidCount = new Map<Id, Integer>();
        for (AggregateResult ar : [
            SELECT Loan_Account__c acc, COUNT(Id) cnt
            FROM EMI_Schedule__c
            WHERE Loan_Account__c IN :accIds AND Status__c = :LOSConstants.EMI_PAID
            WITH USER_MODE
            GROUP BY Loan_Account__c
        ]) {
            paidCount.put((Id) ar.get('acc'), (Integer) ar.get('cnt'));
        }

        Map<Id, Date> nextDue = new Map<Id, Date>();
        for (EMI_Schedule__c emi : [
            SELECT Loan_Account__c, Due_Date__c
            FROM EMI_Schedule__c
            WHERE Loan_Account__c IN :accIds AND Status__c = :LOSConstants.EMI_PENDING
            WITH USER_MODE
            ORDER BY Due_Date__c ASC
        ]) {
            if (!nextDue.containsKey(emi.Loan_Account__c)) {
                nextDue.put(emi.Loan_Account__c, emi.Due_Date__c);
            }
        }

        for (Loan_Account__c acc : scope) {
            Decimal paidPrincipal = principalPaid.containsKey(acc.Id) ? principalPaid.get(acc.Id) : 0;
            Integer paid = paidCount.containsKey(acc.Id) ? paidCount.get(acc.Id) : 0;
            Integer tenure = acc.Tenure_Months__c == null ? 0 : Integer.valueOf(acc.Tenure_Months__c);
            acc.Total_Paid__c = totalPaid.containsKey(acc.Id) ? totalPaid.get(acc.Id) : 0;
            acc.EMI_Paid__c = paid;
            acc.EMI_Remaining__c = Math.max(0, tenure - paid);
            acc.Outstanding_Balance__c = Math.max(0, (acc.Principal_Amount__c == null ? 0 : acc.Principal_Amount__c) - paidPrincipal);
            acc.Next_EMI_Date__c = nextDue.get(acc.Id);
            if (acc.Outstanding_Balance__c == 0 && paid >= tenure && tenure > 0) {
                acc.Account_Status__c = LOSConstants.ACCOUNT_CLOSED;
            }
        }
        update as user scope;
    }

    public void finish(Database.BatchableContext bc) {}
}
