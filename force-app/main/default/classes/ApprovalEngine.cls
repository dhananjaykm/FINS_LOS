/**
 * @description Dynamic approval routing engine for the Loan Origination System.
 *              Determines the appropriate approver level based on loan amount, product type,
 *              and the product-level approval thresholds configured in Product_Rules__c.
 * @author      LOS Team
 */
public with sharing class ApprovalEngine {

    public enum ApproverLevel { LOAN_OFFICER, CREDIT_MANAGER, CREDIT_HEAD, BRANCH_MANAGER, REGIONAL_MANAGER, CREDIT_COMMITTEE }

    /** Default thresholds per workflow type when Product Rules are not configured */
    private static final Map<String, List<Decimal>> DEFAULT_THRESHOLDS = new Map<String, List<Decimal>>{
        'PERSONAL_LOAN'   => new List<Decimal>{ 500000, 2000000 },
        'HOME_LOAN'       => new List<Decimal>{ 2500000, 10000000 },
        'AUTO_LOAN'       => new List<Decimal>{ 500000, 2000000 },
        'MSME_LOAN'       => new List<Decimal>{ 5000000, 50000000 },
        'GOLD_LOAN'       => new List<Decimal>{ 100000, 500000 },
        'AGRICULTURE_LOAN'=> new List<Decimal>{ 300000, 1000000 }
    };

    private static final Map<String, List<String>> APPROVER_LABELS = new Map<String, List<String>>{
        'PERSONAL_LOAN'   => new List<String>{ 'Loan Officer', 'Credit Manager', 'Credit Head' },
        'HOME_LOAN'       => new List<String>{ 'Branch Manager', 'Regional Manager', 'Credit Committee' },
        'AUTO_LOAN'       => new List<String>{ 'Loan Officer', 'Credit Manager', 'Credit Head' },
        'MSME_LOAN'       => new List<String>{ 'Credit Manager', 'Regional Credit Head', 'Credit Committee' },
        'GOLD_LOAN'       => new List<String>{ 'Loan Officer', 'Branch Manager', 'Credit Manager' },
        'AGRICULTURE_LOAN'=> new List<String>{ 'Loan Officer', 'Branch Manager', 'Regional Manager' }
    };

    /**
     * @description Evaluates the required approval level for a loan application.
     * @param applicationId  The loan application Id
     * @return ApprovalDecision wrapper with level, label, and amount context
     */
    public ApprovalDecision getRequiredApprovalLevel(Id applicationId) {
        Loan_Application__c app = [
            SELECT Id, Requested_Amount__c, Sanction_Amount__c,
                   Loan_Product__c, Loan_Product__r.Workflow_Type__c
            FROM Loan_Application__c
            WHERE Id = :applicationId
            WITH USER_MODE
            LIMIT 1
        ];

        Decimal evalAmount = app.Sanction_Amount__c ?? app.Requested_Amount__c ?? 0;
        String workflowType = app.Loan_Product__r?.Workflow_Type__c ?? 'PERSONAL_LOAN';

        List<Product_Rules__c> rules = app.Loan_Product__c == null ? new List<Product_Rules__c>() : [
            SELECT Approval_Level_1_Amount__c, Approval_Level_2_Amount__c
            FROM Product_Rules__c
            WHERE Loan_Product__c = :app.Loan_Product__c
              AND Active__c = true
            WITH USER_MODE
            LIMIT 1
        ];

        Decimal level1Cap;
        Decimal level2Cap;

        if (!rules.isEmpty()) {
            level1Cap = rules[0].Approval_Level_1_Amount__c;
            level2Cap = rules[0].Approval_Level_2_Amount__c;
        } else {
            List<Decimal> defaults = DEFAULT_THRESHOLDS.get(workflowType)
                ?? DEFAULT_THRESHOLDS.get('PERSONAL_LOAN');
            level1Cap = defaults[0];
            level2Cap = defaults[1];
        }

        List<String> labels = APPROVER_LABELS.get(workflowType)
            ?? APPROVER_LABELS.get('PERSONAL_LOAN');

        ApprovalDecision decision = new ApprovalDecision();
        decision.applicationId = applicationId;
        decision.evaluatedAmount = evalAmount;
        decision.workflowType = workflowType;

        if (level1Cap != null && evalAmount <= level1Cap) {
            decision.approverLevel = 'LEVEL_1';
            decision.approverLabel = labels[0];
        } else if (level2Cap != null && evalAmount <= level2Cap) {
            decision.approverLevel = 'LEVEL_2';
            decision.approverLabel = labels[1];
        } else {
            decision.approverLevel = 'LEVEL_3';
            decision.approverLabel = labels[2];
        }

        decision.level1Cap = level1Cap;
        decision.level2Cap = level2Cap;

        return decision;
    }

    /**
     * @description Submits a loan application to the Salesforce Approval Process.
     * @param applicationId  The loan application to submit
     * @param submitterComment  Comment from the submitting officer
     * @return true if submission succeeded
     */
    public Boolean submitForApproval(Id applicationId, String submitterComment) {
        Approval.ProcessSubmitRequest req = new Approval.ProcessSubmitRequest();
        req.setObjectId(applicationId);
        req.setSubmitterId(UserInfo.getUserId());
        req.setComments(submitterComment ?? 'Loan application submitted for approval.');
        req.setProcessDefinitionNameOrId('Loan_Application_Approval');
        req.setSkipEntryCriteria(false);

        try {
            Approval.ProcessResult result = Approval.process(req);
            return result.isSuccess();
        } catch (Exception e) {
            throw new LoanOriginationException('Approval submission failed: ' + e.getMessage());
        }
    }

    /**
     * @description Returns the full approval matrix for all workflow types (used by LWC).
     * @return List of ApprovalMatrixRow for display
     */
    @AuraEnabled(cacheable=true)
    public static List<ApprovalMatrixRow> getApprovalMatrix() {
        List<ApprovalMatrixRow> matrix = new List<ApprovalMatrixRow>();
        Map<String, List<String>> friendlyNames = new Map<String, List<String>>{
            'PERSONAL_LOAN'   => new List<String>{ 'Personal Loans', '< ₹5L', '₹5L–₹20L', '> ₹20L' },
            'HOME_LOAN'       => new List<String>{ 'Home Loans', '< ₹25L', '₹25L–₹1Cr', '> ₹1Cr' },
            'AUTO_LOAN'       => new List<String>{ 'Auto Loans', '< ₹5L', '₹5L–₹20L', '> ₹20L' },
            'MSME_LOAN'       => new List<String>{ 'Commercial Loans', '< ₹50L', '₹50L–₹5Cr', '> ₹5Cr' },
            'GOLD_LOAN'       => new List<String>{ 'Gold Loans', '< ₹1L', '₹1L–₹5L', '> ₹5L' },
            'AGRICULTURE_LOAN'=> new List<String>{ 'Agriculture Loans', '< ₹3L', '₹3L–₹10L', '> ₹10L' }
        };

        for (String wfType : APPROVER_LABELS.keySet()) {
            List<String> labels = APPROVER_LABELS.get(wfType);
            List<String> names = friendlyNames.get(wfType);
            ApprovalMatrixRow row = new ApprovalMatrixRow();
            row.category = names[0];
            row.level1Range = names[1];
            row.level1Approver = labels[0];
            row.level2Range = names[2];
            row.level2Approver = labels[1];
            row.level3Range = names[3];
            row.level3Approver = labels[2];
            matrix.add(row);
        }
        return matrix;
    }

    /** Approval decision result wrapper */
    public class ApprovalDecision {
        @AuraEnabled public Id applicationId { get; set; }
        @AuraEnabled public Decimal evaluatedAmount { get; set; }
        @AuraEnabled public String workflowType { get; set; }
        @AuraEnabled public String approverLevel { get; set; }
        @AuraEnabled public String approverLabel { get; set; }
        @AuraEnabled public Decimal level1Cap { get; set; }
        @AuraEnabled public Decimal level2Cap { get; set; }
    }

    /** Matrix row for UI display */
    public class ApprovalMatrixRow {
        @AuraEnabled public String category { get; set; }
        @AuraEnabled public String level1Range { get; set; }
        @AuraEnabled public String level1Approver { get; set; }
        @AuraEnabled public String level2Range { get; set; }
        @AuraEnabled public String level2Approver { get; set; }
        @AuraEnabled public String level3Range { get; set; }
        @AuraEnabled public String level3Approver { get; set; }
    }

    /** Custom exception for approval errors */
    public class LoanOriginationException extends Exception {}
}
