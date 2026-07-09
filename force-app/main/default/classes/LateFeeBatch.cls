/**
 * @description Flags past-due unpaid installments as Overdue and applies a one-time late
 *              fee (rate sourced from LOS_Payment_Term__mdt, default 2%). Idempotent:
 *              only applies the fee once per installment.
 *
 * @flow-candidate
 * @flow-type   Scheduled Flow
 * @author      LOS Team
 */
public with sharing class LateFeeBatch implements Database.Batchable<SObject>, Database.Stateful {

    private Decimal lateFeeRate;

    public Database.QueryLocator start(Database.BatchableContext bc) {
        lateFeeRate = resolveRate();
        return Database.getQueryLocator([
            SELECT Id, EMI_Amount__c, Late_Fee__c, Status__c
            FROM EMI_Schedule__c
            WHERE Status__c = :LOSConstants.EMI_PENDING
              AND Due_Date__c < TODAY
            WITH USER_MODE
        ]);
    }

    public void execute(Database.BatchableContext bc, List<EMI_Schedule__c> scope) {
        for (EMI_Schedule__c emi : scope) {
            emi.Status__c = LOSConstants.EMI_OVERDUE;
            if (emi.Late_Fee__c == null || emi.Late_Fee__c == 0) {
                emi.Late_Fee__c = ((emi.EMI_Amount__c == null ? 0 : emi.EMI_Amount__c) * lateFeeRate / 100).setScale(2);
            }
        }
        update as user scope;
    }

    public void finish(Database.BatchableContext bc) {}

    private Decimal resolveRate() {
        List<LOS_Payment_Term__mdt> terms = [
            SELECT Late_Fee_Rate__c FROM LOS_Payment_Term__mdt
            WHERE Late_Fee_Rate__c != null LIMIT 1
        ];
        return terms.isEmpty() || terms[0].Late_Fee_Rate__c == null ? 2 : terms[0].Late_Fee_Rate__c;
    }
}
