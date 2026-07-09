/**
 * @description Daily interest accrual for active loan accounts. Accrues
 *              outstanding * (annualRate/365) since the last accrual date and stamps
 *              Last_Accrual_Date__c. Bulk-safe and idempotent for a given day.
 *
 * @flow-candidate
 * @flow-type   Scheduled Flow + Autolaunched Flow
 * @flow-notes  High-volume financial math better kept in Apex batch; a scheduled flow
 *              would only orchestrate invocation.
 * @author      LOS Team
 */
public with sharing class InterestAccrualBatch implements Database.Batchable<SObject>, Database.Stateful {

    public Integer recordsProcessed = 0;

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, Outstanding_Balance__c, Interest_Rate__c, Accrued_Interest__c, Last_Accrual_Date__c
            FROM Loan_Account__c
            WHERE Account_Status__c = :LOSConstants.ACCOUNT_ACTIVE
              AND Outstanding_Balance__c > 0
              AND (Last_Accrual_Date__c = null OR Last_Accrual_Date__c < TODAY)
            WITH USER_MODE
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Loan_Account__c> scope) {
        for (Loan_Account__c acc : scope) {
            Integer days = acc.Last_Accrual_Date__c == null ? 1 : acc.Last_Accrual_Date__c.daysBetween(Date.today());
            if (days <= 0) {
                days = 1;
            }
            Decimal rate = acc.Interest_Rate__c == null ? 0 : acc.Interest_Rate__c;
            Decimal dailyInterest = (acc.Outstanding_Balance__c * (rate / 100) / 365 * days).setScale(2);
            acc.Accrued_Interest__c = (acc.Accrued_Interest__c == null ? 0 : acc.Accrued_Interest__c) + dailyInterest;
            acc.Last_Accrual_Date__c = Date.today();
        }
        update as user scope;
        recordsProcessed += scope.size();
    }

    public void finish(Database.BatchableContext bc) {
        System.debug(LoggingLevel.INFO, 'InterestAccrualBatch processed ' + recordsProcessed);
    }
}
