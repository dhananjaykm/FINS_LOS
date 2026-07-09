/**
 * @description Trigger handler for LOS_Applicant__c. Normalises applicant data on
 *              insert/update: derives annual income, uppercases PAN, and applies
 *              required-field defaults so API-created records stay consistent.
 * @author      LOS Team
 */
public with sharing class LOSApplicantTriggerHandler extends TriggerHandler {

    private List<LOS_Applicant__c> newList;
    private Map<Id, LOS_Applicant__c> oldMap;

    public LOSApplicantTriggerHandler() {
        this.newList = (List<LOS_Applicant__c>) Trigger.new;
        this.oldMap  = (Map<Id, LOS_Applicant__c>) Trigger.oldMap;
    }

    protected override void beforeInsert() {
        normalize(this.newList, null);
    }

    protected override void beforeUpdate() {
        normalize(this.newList, this.oldMap);
    }

    private void normalize(List<LOS_Applicant__c> applicants, Map<Id, LOS_Applicant__c> priorById) {
        for (LOS_Applicant__c a : applicants) {
            LOS_Applicant__c prior = priorById == null ? null : priorById.get(a.Id);
            Boolean monthlyChanged = prior == null || a.Monthly_Income__c != prior.Monthly_Income__c;

            if (a.Monthly_Income__c != null && (a.Annual_Income__c == null || monthlyChanged)) {
                a.Annual_Income__c = LOSUtils.annualFromMonthly(a.Monthly_Income__c);
            }
            if (String.isNotBlank(a.PAN__c)) {
                a.PAN__c = a.PAN__c.toUpperCase();
            }
            if (String.isBlank(a.Applicant_Type__c)) {
                a.Applicant_Type__c = LOSConstants.APPLICANT_INDIVIDUAL;
            }
            if (String.isBlank(a.Role__c)) {
                a.Role__c = LOSConstants.ROLE_PRIMARY;
            }
        }
    }
}
