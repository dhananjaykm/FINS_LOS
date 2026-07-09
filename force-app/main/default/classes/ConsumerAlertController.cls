/**
 * @description LWC controller surfacing contextual Consumer_Alert__c records on
 *              Account / Contact / Loan_Application__c / Loan_Account__c record pages
 *              and the self-service portal. Runs with sharing + WITH USER_MODE so
 *              community users only ever see their own alerts.
 *
 * @flow-candidate
 * @flow-type   Screen Flow
 * @flow-action ConsumerAlertController.acknowledge / dismiss
 * @flow-notes  The alert banner/list maps to a screen flow component.
 * @author      LOS Team
 */
public with sharing class ConsumerAlertController {

    @AuraEnabled(cacheable=true)
    public static List<Consumer_Alert__c> getAlerts(Id recordId) {
        if (recordId == null) {
            return new List<Consumer_Alert__c>();
        }
        String sobjType = String.valueOf(recordId.getSObjectType());
        String field;
        switch on sobjType {
            when 'Account'             { field = 'Account__c'; }
            when 'Contact'             { field = 'Contact__c'; }
            when 'Loan_Application__c' { field = 'Loan_Application__c'; }
            when 'Loan_Account__c'     { field = 'Loan_Account__c'; }
            when 'LOS_Applicant__c'    { field = 'Applicant__c'; }
            when 'Case'                { field = 'Case__c'; }
            when else { return new List<Consumer_Alert__c>(); }
        }
        String soql =
            'SELECT Id, Name, Alert_Type__c, Severity__c, Title__c, Message__c, ' +
            'Action_Label__c, Action_URL__c, Status__c, Effective_Date__c, Expiry_Date__c ' +
            'FROM Consumer_Alert__c ' +
            'WHERE ' + field + ' = :recordId ' +
            'AND Status__c = :activeStatus ' +
            'ORDER BY Effective_Date__c DESC';
        String activeStatus = LOSConstants.ALERT_STATUS_ACTIVE;
        return Database.queryWithBinds(
            soql,
            new Map<String, Object>{ 'recordId' => recordId, 'activeStatus' => activeStatus },
            AccessLevel.USER_MODE
        );
    }

    @AuraEnabled
    public static void acknowledge(Id alertId) {
        setStatus(alertId, LOSConstants.ALERT_STATUS_ACKNOWLEDGED);
    }

    @AuraEnabled
    public static void dismiss(Id alertId) {
        setStatus(alertId, LOSConstants.ALERT_STATUS_DISMISSED);
    }

    private static void setStatus(Id alertId, String status) {
        if (alertId == null) {
            return;
        }
        update as user new Consumer_Alert__c(Id = alertId, Status__c = status);
    }
}
