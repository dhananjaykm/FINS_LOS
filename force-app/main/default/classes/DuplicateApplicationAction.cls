/**
 * @description Detects duplicate / concurrent loan applications for the same applicant
 *              (by PAN) that are still in-flight. Used by intake automation to flag or
 *              block accidental re-submissions.
 *
 * @flow-candidate
 * @flow-type   Autolaunched Flow
 * @flow-action DuplicateApplicationAction.findDuplicates
 * @author      LOS Team
 */
public with sharing class DuplicateApplicationAction {

    public class Result {
        @InvocableVariable public Id applicationId;
        @InvocableVariable public Boolean hasDuplicate;
        @InvocableVariable public Integer duplicateCount;
    }

    @InvocableMethod(label='Detect Duplicate Applications'
                     description='Flags applications whose primary applicant PAN matches other open applications')
    public static List<Result> findDuplicates(List<Id> applicationIds) {
        List<Result> results = new List<Result>();
        Map<Id, Loan_Application__c> apps = new Map<Id, Loan_Application__c>([
            SELECT Id, Primary_Applicant__r.PAN__c
            FROM Loan_Application__c
            WHERE Id IN :applicationIds
            WITH USER_MODE
        ]);

        Set<String> pans = new Set<String>();
        for (Loan_Application__c a : apps.values()) {
            if (a.Primary_Applicant__r != null && String.isNotBlank(a.Primary_Applicant__r.PAN__c)) {
                pans.add(a.Primary_Applicant__r.PAN__c);
            }
        }

        Map<String, Integer> openCountByPan = new Map<String, Integer>();
        if (!pans.isEmpty()) {
            for (AggregateResult ar : [
                SELECT Primary_Applicant__r.PAN__c pan, COUNT(Id) cnt
                FROM Loan_Application__c
                WHERE Primary_Applicant__r.PAN__c IN :pans
                  AND Application_Status__c NOT IN (:LOSConstants.STATUS_REJECTED,
                                                    :LOSConstants.STATUS_DISBURSED)
                WITH USER_MODE
                GROUP BY Primary_Applicant__r.PAN__c
            ]) {
                openCountByPan.put((String) ar.get('pan'), (Integer) ar.get('cnt'));
            }
        }

        for (Loan_Application__c a : apps.values()) {
            Result r = new Result();
            r.applicationId = a.Id;
            String pan = a.Primary_Applicant__r != null ? a.Primary_Applicant__r.PAN__c : null;
            Integer cnt = pan != null && openCountByPan.containsKey(pan) ? openCountByPan.get(pan) : 0;
            r.duplicateCount = cnt;
            r.hasDuplicate = cnt > 1;
            results.add(r);
        }
        return results;
    }
}
