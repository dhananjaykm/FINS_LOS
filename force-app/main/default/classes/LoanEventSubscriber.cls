/**
 * @description Centralised platform-event subscriber logic for inbound integration
 *              callbacks (bureau, KYC, penny-drop) and lifecycle fan-out. Keeps event
 *              triggers thin; all are bulk-safe and idempotent.
 * @author      LOS Team
 */
public with sharing class LoanEventSubscriber {

    public static void handleBureau(List<Bureau_Response__e> events) {
        Map<Id, Decimal> scoreByApplicant = new Map<Id, Decimal>();
        Map<Id, String> statusByApp = new Map<Id, String>();
        for (Bureau_Response__e e : events) {
            if (e.Applicant_Id__c != null) {
                scoreByApplicant.put(e.Applicant_Id__c, e.Score__c);
            }
            if (e.Application_Id__c != null) {
                statusByApp.put(e.Application_Id__c, 'Success');
            }
        }
        List<LOS_Applicant__c> applicants = new List<LOS_Applicant__c>();
        for (Id appId : scoreByApplicant.keySet()) {
            applicants.add(new LOS_Applicant__c(Id = appId, Credit_Score__c = scoreByApplicant.get(appId)));
        }
        if (!applicants.isEmpty()) {
            update as user applicants;
        }
        updateApps(statusByApp, 'External_Bureau_Status__c');
    }

    public static void handleKyc(List<KYC_Response__e> events) {
        Map<Id, String> statusByApp = new Map<Id, String>();
        List<LOS_Applicant__c> applicants = new List<LOS_Applicant__c>();
        for (KYC_Response__e e : events) {
            if (e.Application_Id__c != null) {
                statusByApp.put(e.Application_Id__c, e.Status__c == 'Verified' ? 'Verified' : 'Failed');
            }
            if (e.Applicant_Id__c != null && e.Status__c == 'Verified') {
                applicants.add(new LOS_Applicant__c(
                    Id = e.Applicant_Id__c, KYC_Verified__c = true, KYC_Verified_Date__c = Date.today()));
            }
        }
        if (!applicants.isEmpty()) {
            update as user applicants;
        }
        updateApps(statusByApp, 'KYC_Status__c');
    }

    public static void handlePennyDrop(List<Penny_Drop_Response__e> events) {
        Map<Id, String> statusByApp = new Map<Id, String>();
        for (Penny_Drop_Response__e e : events) {
            if (e.Application_Id__c != null) {
                statusByApp.put(e.Application_Id__c, e.Status__c == 'Verified' ? 'Success' : 'Failed');
            }
        }
        updateApps(statusByApp, 'Penny_Drop_Status__c');
    }

    public static void handleStageChanged(List<Loan_Stage_Changed__e> events) {
        List<NotificationAction.Request> notifications = new List<NotificationAction.Request>();
        for (Loan_Stage_Changed__e e : events) {
            if (e.Application_Id__c == null) {
                continue;
            }
            NotificationAction.Request r = new NotificationAction.Request();
            r.eventKey = 'STAGE_CHANGED';
            r.targetId = e.Application_Id__c;
            r.title = 'Loan moved to ' + e.New_Stage__c;
            r.body = 'Status: ' + e.New_Status__c;
            notifications.add(r);
        }
        NotificationAction.notify(notifications);
    }

    private static void updateApps(Map<Id, String> statusByApp, String field) {
        if (statusByApp.isEmpty()) {
            return;
        }
        List<Loan_Application__c> apps = new List<Loan_Application__c>();
        for (Id appId : statusByApp.keySet()) {
            Loan_Application__c a = new Loan_Application__c(Id = appId);
            a.put(field, statusByApp.get(appId));
            apps.add(a);
        }
        update as user apps;
    }
}
