/**
 * @description Marks applications whose SLA_Due_Date__c has passed (and are still open)
 *              as breached and escalates them. SLA targets are computed on stage entry
 *              from LOS_SLA_Config__mdt.
 *
 * @flow-candidate
 * @flow-type   Scheduled Flow
 * @author      LOS Team
 */
public with sharing class SLABreachBatch implements Database.Batchable<SObject>, Database.Stateful {

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, SLA_Due_Date__c, SLA_Breached__c, Escalation_Level__c, Application_Status__c
            FROM Loan_Application__c
            WHERE SLA_Due_Date__c != null
              AND SLA_Due_Date__c < :System.now()
              AND SLA_Breached__c = false
              AND Application_Status__c NOT IN (:LOSConstants.STATUS_REJECTED, :LOSConstants.STATUS_DISBURSED)
            WITH USER_MODE
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Loan_Application__c> scope) {
        for (Loan_Application__c app : scope) {
            app.SLA_Breached__c = true;
            Integer level = app.Escalation_Level__c == null ? 0 : Integer.valueOf(app.Escalation_Level__c);
            app.Escalation_Level__c = level + 1;
        }
        update as user scope;
    }

    public void finish(Database.BatchableContext bc) {}
}
