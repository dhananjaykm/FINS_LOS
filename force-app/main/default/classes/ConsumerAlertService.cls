/**
 * @description Generates, de-duplicates, and lifecycle-manages contextual
 *              Consumer_Alert__c records (pending EMI, overdue/bad-debt, dispute,
 *              offer-expiring, document/insurance/KYC). De-duped per consumer +
 *              alert type + loan via the Dedupe_Key__c external id.
 *
 * @flow-candidate
 * @flow-type    Autolaunched Flow (subflow)
 * @flow-object  Consumer_Alert__c
 * @flow-action  ConsumerAlertService.upsertAlerts / expireAlerts
 * @flow-notes   Bulk alert generation maps to an autolaunched flow invoked by
 *               record-triggered and schedule-triggered flows.
 * @author       LOS Team
 */
public with sharing class ConsumerAlertService {

    /** Fluent draft for a single alert. */
    public class AlertDraft {
        public Id accountId;
        public Id contactId;
        public Id applicantId;
        public Id loanApplicationId;
        public Id loanAccountId;
        public Id caseId;
        public String alertType;
        public String severity;
        public String title;
        public String message;
        public String actionLabel;
        public String actionUrl;
        public Date effectiveDate;
        public Date expiryDate;
        public Boolean customerVisible;
    }

    /**
     * @description Builds the stable de-dupe key for a consumer + type + loan context.
     */
    public static String buildKey(AlertDraft d) {
        String consumer = d.applicantId != null ? String.valueOf(d.applicantId)
            : (d.accountId != null ? String.valueOf(d.accountId)
            : (d.contactId != null ? String.valueOf(d.contactId) : 'NA'));
        String loan = d.loanAccountId != null ? String.valueOf(d.loanAccountId)
            : (d.loanApplicationId != null ? String.valueOf(d.loanApplicationId) : 'NA');
        return (consumer + '|' + d.alertType + '|' + loan);
    }

    /**
     * @description Upserts alerts (idempotent per dedupe key); refreshes message/severity
     *              and re-activates if previously expired but the condition recurs.
     */
    public static List<Consumer_Alert__c> upsertAlerts(List<AlertDraft> drafts) {
        List<Consumer_Alert__c> records = new List<Consumer_Alert__c>();
        Set<String> seen = new Set<String>();
        for (AlertDraft d : drafts) {
            String key = buildKey(d);
            if (seen.contains(key)) {
                continue;
            }
            seen.add(key);
            records.add(new Consumer_Alert__c(
                Dedupe_Key__c = key,
                Account__c = d.accountId,
                Contact__c = d.contactId,
                Applicant__c = d.applicantId,
                Loan_Application__c = d.loanApplicationId,
                Loan_Account__c = d.loanAccountId,
                Case__c = d.caseId,
                Alert_Type__c = d.alertType,
                Severity__c = d.severity ?? LOSConstants.SEVERITY_INFO,
                Title__c = d.title,
                Message__c = d.message,
                Action_Label__c = d.actionLabel,
                Action_URL__c = d.actionUrl,
                Status__c = LOSConstants.ALERT_STATUS_ACTIVE,
                Effective_Date__c = d.effectiveDate ?? Date.today(),
                Expiry_Date__c = d.expiryDate,
                Is_Customer_Visible__c = d.customerVisible == null ? true : d.customerVisible
            ));
        }
        if (!records.isEmpty()) {
            upsert as user records Dedupe_Key__c;
        }
        return records;
    }

    /**
     * @description Expires active alerts whose dedupe keys are no longer relevant
     *              (condition cleared). Safe to call in bulk from the daily batch.
     */
    public static void expireByKeys(Set<String> keysToExpire) {
        if (keysToExpire == null || keysToExpire.isEmpty()) {
            return;
        }
        List<Consumer_Alert__c> toExpire = [
            SELECT Id, Status__c
            FROM Consumer_Alert__c
            WHERE Dedupe_Key__c IN :keysToExpire
              AND Status__c = :LOSConstants.ALERT_STATUS_ACTIVE
            WITH USER_MODE
        ];
        for (Consumer_Alert__c a : toExpire) {
            a.Status__c = LOSConstants.ALERT_STATUS_EXPIRED;
        }
        if (!toExpire.isEmpty()) {
            update as user toExpire;
        }
    }

    /**
     * @description Marks past-expiry-date active alerts as Expired.
     */
    public static Integer expireOverdueAlerts() {
        List<Consumer_Alert__c> stale = [
            SELECT Id, Status__c
            FROM Consumer_Alert__c
            WHERE Status__c = :LOSConstants.ALERT_STATUS_ACTIVE
              AND Expiry_Date__c != null
              AND Expiry_Date__c < TODAY
            WITH USER_MODE
        ];
        for (Consumer_Alert__c a : stale) {
            a.Status__c = LOSConstants.ALERT_STATUS_EXPIRED;
        }
        if (!stale.isEmpty()) {
            update as user stale;
        }
        return stale.size();
    }
}
