/**
 * @description Dynamic origination workflow engine for the Loan Origination System.
 *              Manages stage transitions for each product type based on configurable
 *              stage sequences stored in Product_Rules__c.Workflow_Stages__c.
 * @author      LOS Team
 */
public with sharing class WorkflowEngine {

    /** Default stage sequences per workflow type */
    private static final Map<String, List<String>> DEFAULT_WORKFLOWS = new Map<String, List<String>>{
        LOSConstants.WF_HOME => new List<String>{
            LOSConstants.STAGE_APPLICATION, LOSConstants.STAGE_DOCUMENT_COLLECTION, LOSConstants.STAGE_PROPERTY_EVALUATION,
            LOSConstants.STAGE_LEGAL_VERIFICATION, LOSConstants.STAGE_TECHNICAL_VERIF, LOSConstants.STAGE_CREDIT_ASSESSMENT,
            LOSConstants.STAGE_UNDERWRITING, LOSConstants.STAGE_APPROVAL, LOSConstants.STAGE_SANCTION,
            LOSConstants.STAGE_MORTGAGE_CREATION, LOSConstants.STAGE_DISBURSEMENT
        },
        LOSConstants.WF_PERSONAL => new List<String>{
            LOSConstants.STAGE_APPLICATION, LOSConstants.STAGE_KYC, LOSConstants.STAGE_DOCUMENT_COLLECTION, LOSConstants.STAGE_CREDIT_BUREAU,
            LOSConstants.STAGE_INCOME_VERIFICATION, LOSConstants.STAGE_CREDIT_ASSESSMENT, LOSConstants.STAGE_APPROVAL,
            LOSConstants.STAGE_ESIGN, LOSConstants.STAGE_DISBURSEMENT
        },
        LOSConstants.WF_GOLD => new List<String>{
            LOSConstants.STAGE_APPLICATION, LOSConstants.STAGE_KYC, LOSConstants.STAGE_GOLD_APPRAISAL, LOSConstants.STAGE_CREDIT_ASSESSMENT,
            LOSConstants.STAGE_APPROVAL, LOSConstants.STAGE_DISBURSEMENT
        },
        LOSConstants.WF_AUTO => new List<String>{
            LOSConstants.STAGE_APPLICATION, LOSConstants.STAGE_KYC, LOSConstants.STAGE_DOCUMENT_COLLECTION, LOSConstants.STAGE_CREDIT_BUREAU,
            LOSConstants.STAGE_INCOME_VERIFICATION, LOSConstants.STAGE_CREDIT_ASSESSMENT, LOSConstants.STAGE_APPROVAL, LOSConstants.STAGE_DISBURSEMENT
        },
        LOSConstants.WF_MSME => new List<String>{
            LOSConstants.STAGE_APPLICATION, LOSConstants.STAGE_GST_VERIFICATION, LOSConstants.STAGE_BANK_STMT_ANALYSIS,
            LOSConstants.STAGE_FINANCIAL_ASSESS, LOSConstants.STAGE_COLLATERAL_REVIEW, LOSConstants.STAGE_CREDIT_ASSESSMENT,
            LOSConstants.STAGE_UNDERWRITING, LOSConstants.STAGE_APPROVAL, LOSConstants.STAGE_DISBURSEMENT
        },
        LOSConstants.WF_AGRICULTURE => new List<String>{
            LOSConstants.STAGE_APPLICATION, LOSConstants.STAGE_KYC, LOSConstants.STAGE_DOCUMENT_COLLECTION, LOSConstants.STAGE_CREDIT_ASSESSMENT,
            LOSConstants.STAGE_APPROVAL, LOSConstants.STAGE_DISBURSEMENT
        }
    };

    /**
     * @description Returns the ordered list of stages for a given product's workflow.
     * @param product  Loan_Product_Master__c with Product_Rules__r populated
     * @return Ordered list of stage names
     */
    public List<String> getWorkflowStages(Loan_Product_Master__c product) {
        if (product.Product_Rules__r != null && !product.Product_Rules__r.isEmpty()) {
            Product_Rules__c rules = product.Product_Rules__r[0];
            if (String.isNotBlank(rules.Workflow_Stages__c)) {
                List<String> stages = LOSUtils.splitCsv(rules.Workflow_Stages__c);
                if (!stages.isEmpty()) return stages;
            }
        }
        String workflowType = product.Workflow_Type__c ?? LOSConstants.WF_PERSONAL;
        return DEFAULT_WORKFLOWS.get(workflowType)
            ?? DEFAULT_WORKFLOWS.get(LOSConstants.WF_PERSONAL);
    }

    /**
     * @description Advances a loan application to the next stage.
     * @param applicationId  Id of the Loan_Application__c
     * @param product        Loan product with workflow config
     * @return The new stage name, or null if already at final stage
     */
    public String advanceToNextStage(Id applicationId, Loan_Product_Master__c product) {
        Loan_Application__c app = [
            SELECT Id, Application_Stage__c, Application_Status__c
            FROM Loan_Application__c
            WHERE Id = :applicationId
            WITH USER_MODE
            LIMIT 1
        ];

        List<String> stages = getWorkflowStages(product);
        String currentStage = app.Application_Stage__c;
        Integer currentIndex = stages.indexOf(currentStage);

        if (currentIndex < 0 || currentIndex >= stages.size() - 1) {
            return null;
        }

        String nextStage = stages[currentIndex + 1];
        String newStatus = deriveStatus(nextStage, stages);

        update as user new Loan_Application__c(
            Id = applicationId,
            Application_Stage__c = nextStage,
            Application_Status__c = newStatus
        );

        return nextStage;
    }

    /**
     * @description Returns a progress map for the LWC journey visualizer.
     * @param currentStage  The current Application_Stage__c value
     * @param product       Loan product with workflow config
     * @return List of StageStatus wrappers for rendering
     */
    public List<StageStatus> getStageProgress(String currentStage, Loan_Product_Master__c product) {
        List<String> stages = getWorkflowStages(product);
        Integer currentIndex = stages.indexOf(currentStage);
        List<StageStatus> progress = new List<StageStatus>();

        for (Integer i = 0; i < stages.size(); i++) {
            StageStatus ss = new StageStatus();
            ss.stageName = stages[i];
            ss.stageIndex = i;
            if (i < currentIndex) {
                ss.status = 'completed';
            } else if (i == currentIndex) {
                ss.status = 'current';
            } else {
                ss.status = 'upcoming';
            }
            ss.isCompleted = i < currentIndex;
            ss.isCurrent = i == currentIndex;
            progress.add(ss);
        }
        return progress;
    }

    /**
     * @description Determines the next stage for a given workflow type.
     * @param workflowType  Workflow_Type__c picklist value
     * @param currentStage  Current stage name
     * @return Next stage name or 'Disbursement' if at end
     */
    @InvocableMethod(label='Get Next Workflow Stage' description='Returns the next stage for a loan application based on product workflow type')
    public static List<String> getNextStageInvocable(List<NextStageRequest> requests) {
        List<String> results = new List<String>();
        for (NextStageRequest req : requests) {
            List<String> stages = DEFAULT_WORKFLOWS.get(req.workflowType)
                ?? DEFAULT_WORKFLOWS.get(LOSConstants.WF_PERSONAL);
            Integer idx = stages.indexOf(req.currentStage);
            results.add(idx >= 0 && idx < stages.size() - 1 ? stages[idx + 1] : req.currentStage);
        }
        return results;
    }

    /** Wrapper for @InvocableMethod input */
    public class NextStageRequest {
        @InvocableVariable(label='Workflow Type' required=true)
        public String workflowType;
        @InvocableVariable(label='Current Stage' required=true)
        public String currentStage;
    }

    /** Progress wrapper for LWC rendering */
    public class StageStatus {
        @AuraEnabled public String stageName { get; set; }
        @AuraEnabled public Integer stageIndex { get; set; }
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public Boolean isCompleted { get; set; }
        @AuraEnabled public Boolean isCurrent { get; set; }
    }

    private String deriveStatus(String stage, List<String> allStages) {
        if (stage == LOSConstants.STAGE_DISBURSEMENT) return LOSConstants.STATUS_DISBURSED;
        if (stage == LOSConstants.STAGE_APPROVAL) return LOSConstants.STATUS_PENDING_APPROVAL;
        if (stage == allStages[allStages.size() - 1]) return LOSConstants.STATUS_DISBURSED;
        return LOSConstants.STATUS_IN_PROGRESS;
    }
}
