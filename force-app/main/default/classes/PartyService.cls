/**
 * @description Multi-party (co-applicant / guarantor / co-borrower) aggregation and
 *              validation for loan applications. Centralises household-income roll-up,
 *              combined-obligation math, primary-applicant enforcement, and ownership
 *              share validation so eligibility can reason about the whole party set.
 *
 * @flow-candidate
 * @flow-type   Autolaunched Flow
 * @flow-object Loan_Party__c
 * @flow-action PartyService.aggregateHouseholdIncome / validate
 * @author      LOS Team
 */
public with sharing class PartyService {

    /** Aggregated financial picture across all parties on an application. */
    public class HouseholdProfile {
        @AuraEnabled public Decimal totalMonthlyIncome = 0;
        @AuraEnabled public Decimal totalExistingEmi = 0;
        @AuraEnabled public Integer partyCount = 0;
        @AuraEnabled public Boolean hasPrimary = false;
    }

    /**
     * @description Rolls up considered monthly income and existing obligations for each
     *              application from its related parties + their applicant records.
     */
    public static Map<Id, HouseholdProfile> aggregate(Set<Id> applicationIds) {
        Map<Id, HouseholdProfile> result = new Map<Id, HouseholdProfile>();
        if (applicationIds == null || applicationIds.isEmpty()) {
            return result;
        }
        for (Id appId : applicationIds) {
            result.put(appId, new HouseholdProfile());
        }
        for (Loan_Party__c p : [
            SELECT Loan_Application__c, Is_Primary__c, Income_Considered__c,
                   Applicant__r.Monthly_Income__c, Applicant__r.Existing_EMI__c
            FROM Loan_Party__c
            WHERE Loan_Application__c IN :applicationIds
            WITH USER_MODE
        ]) {
            HouseholdProfile hp = result.get(p.Loan_Application__c);
            hp.partyCount++;
            hp.hasPrimary = hp.hasPrimary || (p.Is_Primary__c == true);
            // Income_Considered__c is a flag: only count this party's income when set.
            Boolean countIncome = p.Income_Considered__c == true;
            if (countIncome && p.Applicant__r != null && p.Applicant__r.Monthly_Income__c != null) {
                hp.totalMonthlyIncome += p.Applicant__r.Monthly_Income__c;
            }
            if (p.Applicant__r != null && p.Applicant__r.Existing_EMI__c != null) {
                hp.totalExistingEmi += p.Applicant__r.Existing_EMI__c;
            }
        }
        return result;
    }

    /**
     * @description Validates ownership shares (must total ~100% when any share is set)
     *              and that at least one primary party exists. Returns per-application
     *              error messages (empty when valid).
     */
    public static Map<Id, String> validate(Set<Id> applicationIds) {
        Map<Id, String> errors = new Map<Id, String>();
        if (applicationIds == null || applicationIds.isEmpty()) {
            return errors;
        }
        Map<Id, Decimal> shareTotal = new Map<Id, Decimal>();
        Map<Id, Boolean> hasPrimary = new Map<Id, Boolean>();
        Map<Id, Boolean> hasShare = new Map<Id, Boolean>();
        for (Loan_Party__c p : [
            SELECT Loan_Application__c, Is_Primary__c, Ownership_Share__c
            FROM Loan_Party__c
            WHERE Loan_Application__c IN :applicationIds
            WITH USER_MODE
        ]) {
            Id appId = p.Loan_Application__c;
            if (p.Ownership_Share__c != null) {
                Decimal running = shareTotal.containsKey(appId) ? shareTotal.get(appId) : 0;
                shareTotal.put(appId, running + p.Ownership_Share__c);
                hasShare.put(appId, true);
            }
            if (p.Is_Primary__c == true) {
                hasPrimary.put(appId, true);
            }
        }
        for (Id appId : applicationIds) {
            List<String> msgs = new List<String>();
            if (hasPrimary.get(appId) != true) {
                msgs.add('No primary party defined.');
            }
            if (hasShare.get(appId) == true) {
                Decimal total = shareTotal.get(appId);
                if (total < 99.5 || total > 100.5) {
                    msgs.add('Ownership shares total ' + total + '%, expected 100%.');
                }
            }
            if (!msgs.isEmpty()) {
                errors.put(appId, String.join(msgs, ' '));
            }
        }
        return errors;
    }
}
