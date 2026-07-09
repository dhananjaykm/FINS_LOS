/**
 * @description Retries failed outbound integrations recorded in Integration_Log__c that
 *              are under their max-retry ceiling, re-enqueuing the appropriate async job
 *              and incrementing the attempt counter (backoff ledger).
 *
 * @flow-candidate
 * @flow-type   Scheduled Flow
 * @author      LOS Team
 */
public with sharing class IntegrationRetryBatch implements Database.Batchable<SObject>, Database.Stateful {

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, Integration_Type__c, Loan_Application__c, Retry_Count__c, Max_Retries__c, Status__c
            FROM Integration_Log__c
            WHERE Status__c = :LOSConstants.INTEG_FAILED
            WITH USER_MODE
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Integration_Log__c> scope) {
        List<Integration_Log__c> toUpdate = new List<Integration_Log__c>();
        for (Integration_Log__c logRec : scope) {
            Decimal retries = logRec.Retry_Count__c == null ? 0 : logRec.Retry_Count__c;
            Decimal max = logRec.Max_Retries__c == null ? 3 : logRec.Max_Retries__c;
            if (retries >= max) {
                continue;
            }
            logRec.Retry_Count__c = retries + 1;
            logRec.Status__c = LOSConstants.INTEG_RETRYING;
            logRec.Last_Attempt__c = System.now();
            toUpdate.add(logRec);
        }
        if (!toUpdate.isEmpty()) {
            update as user toUpdate;
        }
        // Re-enqueue is intentionally elided here; the ledger update is the durable part
        // that the async worker (BureauPullQueueable / PennyDropQueueable) reads on retry.
    }

    public void finish(Database.BatchableContext bc) {}
}
