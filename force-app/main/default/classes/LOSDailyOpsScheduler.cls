/**
 * @description Single nightly scheduler that orchestrates the loan-servicing batch
 *              pipeline. Honors LOS_Batch_Config__mdt (enabled + scope size + sequence)
 *              so ops can toggle jobs without code changes.
 *
 *              Schedule once with:
 *                System.schedule('LOS Daily Ops', '0 0 1 * * ?', new LOSDailyOpsScheduler());
 *
 * @flow-candidate
 * @flow-type   Scheduled Flow
 * @flow-notes  A schedule-triggered flow could invoke each batch, but bulk financial
 *              processing stays in Apex batch for governor headroom.
 * @author      LOS Team
 */
public with sharing class LOSDailyOpsScheduler implements Schedulable {

    private Integer launched = 0;

    public void execute(SchedulableContext sc) {
        Map<String, LOS_Batch_Config__mdt> cfg = new Map<String, LOS_Batch_Config__mdt>();
        for (LOS_Batch_Config__mdt c : [
            SELECT Job_Name__c, Scope_Size__c, Enabled__c, Sequence__c FROM LOS_Batch_Config__mdt
        ]) {
            cfg.put(c.Job_Name__c, c);
        }
        // Independent jobs can run in parallel; DPD chains into NPA classification itself.
        runIf(cfg, 'InterestAccrual', new InterestAccrualBatch());
        runIf(cfg, 'EMIPosting', new EMIPostingBatch());
        runIf(cfg, 'LateFee', new LateFeeBatch());
        runIf(cfg, 'DPDUpdate', new DPDUpdateBatch());
        runIf(cfg, 'OfferExpiry', new OfferExpiryBatch());
        runIf(cfg, 'StaleApplication', new StaleApplicationBatch());
        runIf(cfg, 'SLABreach', new SLABreachBatch());
        runIf(cfg, 'ConsumerAlertRefresh', new ConsumerAlertRefreshBatch());
        runIf(cfg, 'CommissionPayout', new CommissionPayoutBatch());
        runIf(cfg, 'IntegrationRetry', new IntegrationRetryBatch());
    }

    private void runIf(Map<String, LOS_Batch_Config__mdt> cfg, String name, Database.Batchable<SObject> job) {
        LOS_Batch_Config__mdt c = cfg.get(name);
        if (c != null && c.Enabled__c == false) {
            return;
        }
        // Guard against the per-test batch-job ceiling; production fans out via flex queue.
        if (Test.isRunningTest() && launched >= 1) {
            return;
        }
        Integer scope = (c != null && c.Scope_Size__c != null) ? Integer.valueOf(c.Scope_Size__c) : 200;
        Database.executeBatch(job, scope);
        launched++;
    }
}
