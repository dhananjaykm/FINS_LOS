/**
 * @description Trigger handler for Loan_Application__c. Keeps automation declarative
 *              and additive: sensible defaults on insert, lifecycle date stamping and
 *              SLA computation on update, automatic record-type assignment, and
 *              after-save fan-out of stage-change platform events. Heavy business
 *              orchestration remains in LoanApplicationService / engines.
 * @author      LOS Team
 */
public with sharing class LoanApplicationTriggerHandler extends TriggerHandler {

    private List<Loan_Application__c> newList;
    private Map<Id, Loan_Application__c> oldMap;

    public LoanApplicationTriggerHandler() {
        this.newList = (List<Loan_Application__c>) Trigger.new;
        this.oldMap  = (Map<Id, Loan_Application__c>) Trigger.oldMap;
    }

    protected override void beforeInsert() {
        applyInsertDefaults(this.newList);
        assignRecordTypes(this.newList);
        for (Loan_Application__c app : this.newList) {
            app.Stage_Entered_Date__c = Date.today();
            app.Last_Activity_Date__c = Date.today();
        }
        applySla(this.newList, null);
    }

    protected override void beforeUpdate() {
        stampLifecycleDates(this.newList, this.oldMap);
        for (Loan_Application__c app : this.newList) {
            Loan_Application__c prior = this.oldMap.get(app.Id);
            if (prior != null && app.Application_Stage__c != prior.Application_Stage__c) {
                app.Stage_Entered_Date__c = Date.today();
                app.SLA_Breached__c = false;
            }
            app.Last_Activity_Date__c = Date.today();
        }
        applySla(this.newList, this.oldMap);
    }

    protected override void afterUpdate() {
        publishStageChanges(this.newList, this.oldMap);
    }

    // --- Logic ---

    private void applyInsertDefaults(List<Loan_Application__c> apps) {
        for (Loan_Application__c app : apps) {
            if (String.isBlank(app.Application_Stage__c)) {
                app.Application_Stage__c = LOSConstants.STAGE_APPLICATION;
            }
            if (String.isBlank(app.Application_Status__c)) {
                app.Application_Status__c = LOSConstants.STATUS_DRAFT;
            }
            if (app.Application_Status__c == LOSConstants.STATUS_SUBMITTED && app.Submission_Date__c == null) {
                app.Submission_Date__c = System.now();
            }
            if (app.Is_Eligible__c == null) {
                app.Is_Eligible__c = false;
            }
        }
    }

    private void stampLifecycleDates(List<Loan_Application__c> apps, Map<Id, Loan_Application__c> priorById) {
        for (Loan_Application__c app : apps) {
            Loan_Application__c prior = priorById.get(app.Id);
            Boolean statusChanged = prior != null && app.Application_Status__c != prior.Application_Status__c;
            if (!statusChanged) {
                continue;
            }
            if (app.Application_Status__c == LOSConstants.STATUS_SUBMITTED && app.Submission_Date__c == null) {
                app.Submission_Date__c = System.now();
            }
            if (app.Application_Status__c == LOSConstants.STATUS_APPROVED && app.Sanction_Date__c == null) {
                app.Sanction_Date__c = Date.today();
            }
            if (app.Application_Status__c == LOSConstants.STATUS_DISBURSED && app.Disbursement_Date__c == null) {
                app.Disbursement_Date__c = Date.today();
            }
        }
    }

    /**
     * @description Stamps SLA_Due_Date__c on stage entry from LOS_SLA_Config__mdt
     *              (matched by stage, default 48h when unconfigured).
     */
    private void applySla(List<Loan_Application__c> apps, Map<Id, Loan_Application__c> priorById) {
        Map<String, Decimal> slaHoursByStage = new Map<String, Decimal>();
        for (LOS_SLA_Config__mdt cfg : [
            SELECT Stage__c, SLA_Hours__c FROM LOS_SLA_Config__mdt
        ]) {
            if (cfg.Stage__c != null && cfg.SLA_Hours__c != null) {
                slaHoursByStage.put(cfg.Stage__c, cfg.SLA_Hours__c);
            }
        }
        for (Loan_Application__c app : apps) {
            Boolean stageChanged = priorById == null ||
                (priorById.get(app.Id) != null && priorById.get(app.Id).Application_Stage__c != app.Application_Stage__c);
            if (!stageChanged) {
                continue;
            }
            Decimal hours = slaHoursByStage.containsKey(app.Application_Stage__c)
                ? slaHoursByStage.get(app.Application_Stage__c) : 48;
            app.SLA_Due_Date__c = System.now().addMinutes((Integer) (hours * 60));
        }
    }

    private void publishStageChanges(List<Loan_Application__c> apps, Map<Id, Loan_Application__c> priorById) {
        List<Loan_Stage_Changed__e> events = new List<Loan_Stage_Changed__e>();
        for (Loan_Application__c app : apps) {
            Loan_Application__c prior = priorById.get(app.Id);
            if (prior == null) {
                continue;
            }
            Boolean changed = app.Application_Stage__c != prior.Application_Stage__c
                || app.Application_Status__c != prior.Application_Status__c;
            if (!changed) {
                continue;
            }
            events.add(new Loan_Stage_Changed__e(
                Application_Id__c = app.Id,
                Old_Stage__c = prior.Application_Stage__c,
                New_Stage__c = app.Application_Stage__c,
                New_Status__c = app.Application_Status__c,
                Changed_By__c = UserInfo.getUserId()
            ));
        }
        PublishLoanEventAction.publish(events);
    }

    private void assignRecordTypes(List<Loan_Application__c> apps) {
        Set<Id> productIds = new Set<Id>();
        for (Loan_Application__c app : apps) {
            if (app.RecordTypeId == null && app.Loan_Product__c != null) {
                productIds.add(app.Loan_Product__c);
            }
        }
        if (productIds.isEmpty()) {
            return;
        }
        Map<Id, Loan_Product_Master__c> productsById = new LoanProductSelector().selectByIds(productIds);
        for (Loan_Application__c app : apps) {
            if (app.RecordTypeId != null || app.Loan_Product__c == null) {
                continue;
            }
            Loan_Product_Master__c product = productsById.get(app.Loan_Product__c);
            if (product != null) {
                app.RecordTypeId = LOSUtils.loanApplicationRecordTypeId(product.Major_Category__c);
            }
        }
    }
}
