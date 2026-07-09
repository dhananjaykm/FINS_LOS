/**
 * @description Classifies asset quality per RBI-style buckets from DPD and flips account
 *              status to NPA where applicable. Standard < SMA-0 < SMA-1 < SMA-2 < NPA.
 *
 * @flow-candidate
 * @flow-type   Scheduled Flow
 * @author      LOS Team
 */
public with sharing class NPAClassificationBatch implements Database.Batchable<SObject>, Database.Stateful {

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, DPD__c, NPA_Classification__c, Account_Status__c
            FROM Loan_Account__c
            WHERE Account_Status__c IN (:LOSConstants.ACCOUNT_ACTIVE, :LOSConstants.ACCOUNT_NPA)
            WITH USER_MODE
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Loan_Account__c> scope) {
        for (Loan_Account__c acc : scope) {
            Integer dpd = acc.DPD__c == null ? 0 : Integer.valueOf(acc.DPD__c);
            acc.NPA_Classification__c = classify(dpd);
            if (dpd > 90) {
                acc.Account_Status__c = LOSConstants.ACCOUNT_NPA;
            } else if (acc.Account_Status__c == LOSConstants.ACCOUNT_NPA && dpd <= 90) {
                acc.Account_Status__c = LOSConstants.ACCOUNT_ACTIVE;
            }
        }
        update as user scope;
    }

    public void finish(Database.BatchableContext bc) {}

    @TestVisible
    private static String classify(Integer dpd) {
        if (dpd == 0)   { return 'Standard'; }
        if (dpd <= 30)  { return 'SMA-0'; }
        if (dpd <= 60)  { return 'SMA-1'; }
        if (dpd <= 90)  { return 'SMA-2'; }
        return 'NPA';
    }
}
