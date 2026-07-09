/**
 * @description Auto-collects EMIs due today for NACH-registered loan accounts by posting
 *              a Loan_Repayment__c and marking the installment Paid. Idempotent via the
 *              repayment Idempotency_Key__c (one auto-debit per installment per day).
 *
 * @flow-candidate
 * @flow-type   Scheduled Flow
 * @flow-object EMI_Schedule__c
 * @author      LOS Team
 */
public with sharing class EMIPostingBatch implements Database.Batchable<SObject>, Database.Stateful {

    public Integer postedCount = 0;

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, Loan_Account__c, Installment_Number__c, EMI_Amount__c,
                   Principal_Component__c, Interest_Component__c, Status__c,
                   Loan_Account__r.NACH_Registered__c
            FROM EMI_Schedule__c
            WHERE Status__c = :LOSConstants.EMI_PENDING
              AND Due_Date__c <= TODAY
              AND Loan_Account__r.NACH_Registered__c = true
              AND Loan_Account__r.Account_Status__c = :LOSConstants.ACCOUNT_ACTIVE
            WITH USER_MODE
        ]);
    }

    public void execute(Database.BatchableContext bc, List<EMI_Schedule__c> scope) {
        List<Loan_Repayment__c> repayments = new List<Loan_Repayment__c>();
        for (EMI_Schedule__c emi : scope) {
            repayments.add(new Loan_Repayment__c(
                Loan_Account__c = emi.Loan_Account__c,
                EMI_Schedule__c = emi.Id,
                Transaction_Type__c = 'EMI Payment',
                Amount__c = emi.EMI_Amount__c,
                Principal_Component__c = emi.Principal_Component__c,
                Interest_Component__c = emi.Interest_Component__c,
                Transaction_Date__c = Date.today(),
                Mode__c = 'NACH',
                Reference_Number__c = 'NACH-' + emi.Id,
                Status__c = LOSConstants.REPAY_POSTED,
                Idempotency_Key__c = 'NACH-' + emi.Id
            ));
            emi.Status__c = LOSConstants.EMI_PAID;
            emi.Paid_Amount__c = emi.EMI_Amount__c;
            emi.Paid_Date__c = Date.today();
        }
        if (!repayments.isEmpty()) {
            // Automated NACH auto-debit posting runs as a back-office system process, so
            // DML executes in system mode (no interactive user FLS context applies here).
            // Idempotency key prevents double auto-debit on batch retries.
            upsert as system repayments Idempotency_Key__c;
            update as system scope;
            postedCount += repayments.size();
        }
    }

    public void finish(Database.BatchableContext bc) {
        if (!Test.isRunningTest()) {
            Database.executeBatch(new RollupRecalcBatch(), 200);
        }
    }
}
