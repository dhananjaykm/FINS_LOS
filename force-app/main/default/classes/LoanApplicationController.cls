/**
 * @description AuraEnabled controller for loan application LWC components.
 *              Routes UI actions to the LoanApplicationService and returns
 *              structured results for the wizard and detail views.
 * @author      LOS Team
 */
public with sharing class LoanApplicationController {

    private static final LoanApplicationSelector appSelector = new LoanApplicationSelector();
    private static final LoanApplicationService appService = new LoanApplicationService();
    private static final WorkflowEngine workflowEngine = new WorkflowEngine();
    private static final LoanProductSelector productSelector = new LoanProductSelector();

    /**
     * @description Creates a new loan application from the LWC wizard submission.
     * @param requestJson  JSON-serialized ApplicationRequest
     * @return Id of the created application
     */
    @AuraEnabled
    public static Id createApplication(String requestJson) {
        try {
            LoanApplicationService.ApplicationRequest req =
                (LoanApplicationService.ApplicationRequest) JSON.deserialize(
                    requestJson, LoanApplicationService.ApplicationRequest.class
                );
            return appService.createApplication(req);
        } catch (Exception e) {
            throw new AuraHandledException('Failed to create application: ' + e.getMessage());
        }
    }

    /**
     * @description Retrieves the full application detail for the detail/progress view.
     * @param applicationId  The loan application Id
     * @return Loan_Application__c with all related child records
     */
    @AuraEnabled(cacheable=false)
    public static Loan_Application__c getApplicationDetail(Id applicationId) {
        try {
            return appSelector.selectByIdWithDetails(applicationId);
        } catch (Exception e) {
            throw new AuraHandledException('Failed to load application: ' + e.getMessage());
        }
    }

    /**
     * @description Returns the workflow stage progress for the journey visualizer.
     * @param applicationId  The loan application Id
     * @return List of WorkflowEngine.StageStatus records
     */
    @AuraEnabled(cacheable=false)
    public static List<WorkflowEngine.StageStatus> getStageProgress(Id applicationId) {
        try {
            Loan_Application__c app = [
                SELECT Application_Stage__c, Loan_Product__c
                FROM Loan_Application__c
                WHERE Id = :applicationId
                WITH USER_MODE
                LIMIT 1
            ];
            Loan_Product_Master__c product = productSelector.selectByIdWithRules(app.Loan_Product__c);
            return workflowEngine.getStageProgress(app.Application_Stage__c, product);
        } catch (Exception e) {
            throw new AuraHandledException('Failed to load stage progress: ' + e.getMessage());
        }
    }

    /**
     * @description Advances the application to the next workflow stage.
     * @param applicationId  The loan application Id
     * @return The new stage name
     */
    @AuraEnabled
    public static String advanceStage(Id applicationId) {
        try {
            return appService.advanceStage(applicationId);
        } catch (Exception e) {
            throw new AuraHandledException('Stage advance failed: ' + e.getMessage());
        }
    }

    /**
     * @description Runs eligibility check and returns the result to the LWC.
     * @param applicationId  The loan application Id
     * @return EligibilityEngine.EligibilityResult
     */
    @AuraEnabled
    public static EligibilityEngine.EligibilityResult checkEligibility(Id applicationId) {
        try {
            return appService.runEligibilityCheck(applicationId);
        } catch (Exception e) {
            throw new AuraHandledException('Eligibility check failed: ' + e.getMessage());
        }
    }

    /**
     * @description Records the sanction decision.
     * @param applicationId  Application being sanctioned
     * @param amount         Sanctioned amount
     * @param tenure         Sanctioned tenure in months
     * @param rate           Interest rate
     * @param conditions     Conditions of sanction
     * @return Loan_Offer__c Id
     */
    @AuraEnabled
    public static Id recordSanction(Id applicationId, Decimal amount, Integer tenure,
                                     Decimal rate, String conditions) {
        try {
            return appService.recordSanction(applicationId, amount, tenure, rate, conditions);
        } catch (Exception e) {
            throw new AuraHandledException('Sanction recording failed: ' + e.getMessage());
        }
    }

    /**
     * @description Records disbursement.
     * @param applicationId   Application Id
     * @param amount          Disbursement amount
     * @param mode            Mode (NEFT/RTGS/etc.)
     * @param accountNumber   Beneficiary account
     * @param ifsc            Beneficiary IFSC
     * @param trancheNumber   Tranche number
     * @return Disbursement__c Id
     */
    @AuraEnabled
    public static Id recordDisbursement(Id applicationId, Decimal amount, String mode,
                                         String accountNumber, String ifsc, Integer trancheNumber) {
        try {
            return appService.recordDisbursement(applicationId, amount, mode, accountNumber, ifsc, trancheNumber);
        } catch (Exception e) {
            throw new AuraHandledException('Disbursement recording failed: ' + e.getMessage());
        }
    }

    /**
     * @description Rejects the application.
     * @param applicationId  Application to reject
     * @param reason         Rejection reason
     */
    @AuraEnabled
    public static void rejectApplication(Id applicationId, String reason) {
        try {
            appService.rejectApplication(applicationId, reason);
        } catch (Exception e) {
            throw new AuraHandledException('Rejection failed: ' + e.getMessage());
        }
    }

    /**
     * @description Returns applications assigned to the running user.
     * @return List of open applications for the current user
     */
    @AuraEnabled(cacheable=false)
    public static List<Loan_Application__c> getMyApplications() {
        return appSelector.selectMyOpenApplications();
    }

    /**
     * @description Returns the approval routing info for an application.
     * @param applicationId  Application Id
     * @return ApprovalEngine.ApprovalDecision
     */
    @AuraEnabled(cacheable=false)
    public static ApprovalEngine.ApprovalDecision getApprovalDecision(Id applicationId) {
        try {
            return new ApprovalEngine().getRequiredApprovalLevel(applicationId);
        } catch (Exception e) {
            throw new AuraHandledException('Could not determine approval level: ' + e.getMessage());
        }
    }

    /**
     * @description Submits the application through the Salesforce Approval Process.
     * @param applicationId  Application Id
     * @param comment        Submitter comment
     * @return true on success
     */
    @AuraEnabled
    public static Boolean submitForApproval(Id applicationId, String comment) {
        try {
            return new ApprovalEngine().submitForApproval(applicationId, comment);
        } catch (Exception e) {
            throw new AuraHandledException('Approval submission failed: ' + e.getMessage());
        }
    }

    /**
     * @description Updates a document checklist item status.
     * @param checklistId  Document_Checklist__c Id
     * @param newStatus    New status value
     * @param remarks      Optional remarks
     */
    @AuraEnabled
    public static void updateDocumentStatus(Id checklistId, String newStatus, String remarks) {
        try {
            new DocumentChecklistEngine().updateDocumentStatus(checklistId, newStatus, remarks);
        } catch (Exception e) {
            throw new AuraHandledException('Document update failed: ' + e.getMessage());
        }
    }
}
