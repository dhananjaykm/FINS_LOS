/**
 * @description Finds in-flight applications with no activity for N days and escalates
 *              them (bumps Escalation_Level__c, stamps Last_Activity_Date__c handling).
 *
 * @flow-candidate
 * @flow-type   Scheduled Flow
 * @author      LOS Team
 */
public with sharing class StaleApplicationBatch implements Database.Batchable<SObject>, Database.Stateful {

    private static final Integer STALE_DAYS = 7;

    public Database.QueryLocator start(Database.BatchableContext bc) {
        Date cutoff = Date.today().addDays(-STALE_DAYS);
        return Database.getQueryLocator([
            SELECT Id, Escalation_Level__c, Last_Activity_Date__c, Application_Status__c
            FROM Loan_Application__c
            WHERE Application_Status__c NOT IN (:LOSConstants.STATUS_REJECTED,
                                                :LOSConstants.STATUS_DISBURSED,
                                                :LOSConstants.STATUS_DRAFT)
              AND (Last_Activity_Date__c = null OR Last_Activity_Date__c < :cutoff)
            WITH USER_MODE
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Loan_Application__c> scope) {
        for (Loan_Application__c app : scope) {
            Integer level = app.Escalation_Level__c == null ? 0 : Integer.valueOf(app.Escalation_Level__c);
            app.Escalation_Level__c = level + 1;
        }
        update as user scope;
    }

    public void finish(Database.BatchableContext bc) {}
}
