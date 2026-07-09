/**
 * @description Moves accrued/approved commissions to Paid and stamps the payout date.
 *              In a real deployment this would also emit a disbursement instruction; here
 *              it transitions status idempotently.
 *
 * @flow-candidate
 * @flow-type   Scheduled Flow
 * @author      LOS Team
 */
public with sharing class CommissionPayoutBatch implements Database.Batchable<SObject>, Database.Stateful {

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, Status__c, Payout_Date__c
            FROM Commission__c
            WHERE Status__c IN (:LOSConstants.COMM_ACCRUED, :LOSConstants.COMM_APPROVED)
            WITH USER_MODE
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Commission__c> scope) {
        for (Commission__c c : scope) {
            c.Status__c = LOSConstants.COMM_PAID;
            c.Payout_Date__c = Date.today();
        }
        update as user scope;
    }

    public void finish(Database.BatchableContext bc) {}
}
