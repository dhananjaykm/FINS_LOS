/**
 * @description Core service layer for Loan_Application__c operations.
 *              Orchestrates creation, stage advancement, eligibility checks,
 *              document checklists, and offer generation.
 *              All DML is performed in one place for governor limit safety.
 * @author      LOS Team
 */
public with sharing class LoanApplicationService {

    private LoanProductSelector productSelector;
    private EligibilityEngine eligEngine;
    private DocumentChecklistEngine checklistEngine;
    private WorkflowEngine workflowEngine;

    public LoanApplicationService() {
        this.productSelector = new LoanProductSelector();
        this.eligEngine = new EligibilityEngine();
        this.checklistEngine = new DocumentChecklistEngine();
        this.workflowEngine = new WorkflowEngine();
    }

    // --- Application Creation ---

    /**
     * @description Creates a new loan application with all related records.
     * @param request  ApplicationRequest DTO populated from the LWC wizard
     * @return Id of the newly created Loan_Application__c
     */
    public Id createApplication(ApplicationRequest request) {
        Loan_Product_Master__c product = productSelector.selectByIdWithRules(request.productId);

        if (product == null || !product.Active__c) {
            throw new LoanOriginationException('Selected loan product is inactive or not found.');
        }

        LOS_Applicant__c applicant = buildApplicant(request);
        insert as user applicant;

        Loan_Application__c app = buildApplication(request, applicant.Id, product);
        insert as user app;

        checklistEngine.generateChecklist(app.Id, product);

        return app.Id;
    }

    /**
     * @description Updates an existing application's core financial fields.
     * @param applicationId  Target application Id
     * @param amount         Updated requested amount
     * @param tenureMonths   Updated requested tenure
     * @param purpose        Loan purpose text
     */
    public void updateApplicationDetails(Id applicationId, Decimal amount, Integer tenureMonths, String purpose) {
        update as user new Loan_Application__c(
            Id = applicationId,
            Requested_Amount__c = amount,
            Requested_Tenure_Months__c = tenureMonths,
            Purpose__c = purpose
        );
    }

    // --- Eligibility ---

    /**
     * @description Runs eligibility evaluation and persists the result on the application.
     * @param applicationId  The loan application Id
     * @return EligibilityResult from the rules engine
     */
    public EligibilityEngine.EligibilityResult runEligibilityCheck(Id applicationId) {
        Loan_Application__c app = [
            SELECT Id, Requested_Amount__c, Requested_Tenure_Months__c,
                   Loan_Product__c, Primary_Applicant__c
            FROM Loan_Application__c
            WHERE Id = :applicationId
            WITH USER_MODE
            LIMIT 1
        ];

        LOS_Applicant__c applicant = [
            SELECT Id, Date_of_Birth__c, Monthly_Income__c, Annual_Income__c,
                   Credit_Score__c, Existing_EMI__c, Employment_Type__c
            FROM LOS_Applicant__c
            WHERE Id = :app.Primary_Applicant__c
            WITH USER_MODE
            LIMIT 1
        ];

        EligibilityEngine.EligibilityResult result = eligEngine.evaluate(app, applicant);

        update as user new Loan_Application__c(
            Id = applicationId,
            Is_Eligible__c = result.eligible,
            Eligibility_Notes__c = String.join(
                result.eligible ? result.passedChecks : result.failureReasons, '\n'
            )
        );

        return result;
    }

    // --- Stage Advancement ---

    /**
     * @description Advances the application to the next workflow stage.
     * @param applicationId  Application to advance
     * @return The new stage name
     */
    public String advanceStage(Id applicationId) {
        Loan_Application__c app = [
            SELECT Id, Loan_Product__c
            FROM Loan_Application__c
            WHERE Id = :applicationId
            WITH USER_MODE
            LIMIT 1
        ];
        Loan_Product_Master__c product = productSelector.selectByIdWithRules(app.Loan_Product__c);
        return workflowEngine.advanceToNextStage(applicationId, product);
    }

    // --- Sanction / Offer ---

    /**
     * @description Records the sanction decision and creates a Loan_Offer__c record.
     * @param applicationId    Application being sanctioned
     * @param sanctionAmount   Approved amount
     * @param tenureMonths     Approved tenure
     * @param interestRate     Approved rate
     * @param conditions       Conditions of sanction
     * @return Id of the created Loan_Offer__c
     */
    public Id recordSanction(Id applicationId, Decimal sanctionAmount, Integer tenureMonths,
                             Decimal interestRate, String conditions) {
        Decimal emi = EMICalculator.calculateEMI(sanctionAmount, interestRate, tenureMonths);

        update as user new Loan_Application__c(
            Id = applicationId,
            Sanction_Amount__c = sanctionAmount,
            Sanction_Tenure_Months__c = tenureMonths,
            Interest_Rate__c = interestRate,
            EMI_Amount__c = emi,
            Application_Stage__c = LOSConstants.STAGE_SANCTION,
            Application_Status__c = LOSConstants.STATUS_APPROVED,
            Sanction_Date__c = Date.today()
        );

        Loan_Offer__c offer = new Loan_Offer__c(
            Loan_Application__c = applicationId,
            Sanctioned_Amount__c = sanctionAmount,
            Interest_Rate__c = interestRate,
            Tenure_Months__c = tenureMonths,
            EMI_Amount__c = emi,
            Offer_Date__c = Date.today(),
            Offer_Expiry_Date__c = Date.today().addDays(30),
            Offer_Status__c = LOSConstants.OFFER_ISSUED,
            Conditions__c = conditions
        );
        insert as user offer;
        return offer.Id;
    }

    // --- Disbursement ---

    /**
     * @description Records a disbursement and creates Loan_Account__c if this is the first tranche.
     * @param applicationId    The loan application Id
     * @param amount           Disbursement amount
     * @param mode             Disbursement mode (NEFT, RTGS, etc.)
     * @param beneficiaryAcct  Beneficiary bank account number
     * @param ifsc             Beneficiary IFSC code
     * @param trancheNumber    Tranche sequence number
     * @return Id of the Disbursement__c record
     */
    public Id recordDisbursement(Id applicationId, Decimal amount, String mode,
                                  String beneficiaryAcct, String ifsc, Integer trancheNumber) {
        Disbursement__c dis = new Disbursement__c(
            Loan_Application__c = applicationId,
            Disbursement_Amount__c = amount,
            Disbursement_Date__c = Date.today(),
            Disbursement_Mode__c = mode,
            Beneficiary_Account__c = beneficiaryAcct,
            Beneficiary_IFSC__c = ifsc,
            Tranche_Number__c = trancheNumber,
            Status__c = LOSConstants.DISBURSEMENT_INIT
        );
        insert as user dis;

        if (trancheNumber == 1) {
            Loan_Application__c app = [
                SELECT Id, Sanction_Amount__c, Sanction_Tenure_Months__c,
                       Interest_Rate__c, EMI_Amount__c, Loan_Product__c, Account__c
                FROM Loan_Application__c
                WHERE Id = :applicationId
                WITH USER_MODE
                LIMIT 1
            ];

            Date maturity = Date.today().addMonths(app.Sanction_Tenure_Months__c != null
                ? (Integer) app.Sanction_Tenure_Months__c : 12);

            Loan_Account__c la = new Loan_Account__c(
                Loan_Application__c = applicationId,
                Account__c = app.Account__c,
                Loan_Product__c = app.Loan_Product__c,
                Principal_Amount__c = app.Sanction_Amount__c,
                Outstanding_Balance__c = app.Sanction_Amount__c,
                Interest_Rate__c = app.Interest_Rate__c,
                EMI_Amount__c = app.EMI_Amount__c,
                Tenure_Months__c = app.Sanction_Tenure_Months__c != null
                    ? (Integer) app.Sanction_Tenure_Months__c : 12,
                Disbursement_Date__c = Date.today(),
                Maturity_Date__c = maturity,
                Next_EMI_Date__c = Date.today().addMonths(1),
                Account_Status__c = LOSConstants.ACCOUNT_ACTIVE,
                EMI_Paid__c = 0,
                EMI_Remaining__c = app.Sanction_Tenure_Months__c != null
                    ? (Integer) app.Sanction_Tenure_Months__c : 12
            );
            insert as user la;

            update as user new Loan_Application__c(
                Id = applicationId,
                Application_Stage__c = LOSConstants.STAGE_DISBURSEMENT,
                Application_Status__c = LOSConstants.STATUS_DISBURSED,
                Disbursement_Date__c = Date.today()
            );
        }

        return dis.Id;
    }

    // --- Rejection ---

    /**
     * @description Rejects a loan application with a reason.
     * @param applicationId  Application to reject
     * @param reason         Rejection reason text
     */
    public void rejectApplication(Id applicationId, String reason) {
        update as user new Loan_Application__c(
            Id = applicationId,
            Application_Stage__c = LOSConstants.STAGE_REJECTED,
            Application_Status__c = LOSConstants.STATUS_REJECTED,
            Rejection_Reason__c = reason
        );
    }

    // --- Private builders ---

    private LOS_Applicant__c buildApplicant(ApplicationRequest req) {
        return new LOS_Applicant__c(
            Name = req.applicantName,
            Applicant_Type__c = req.applicantType ?? LOSConstants.APPLICANT_INDIVIDUAL,
            Role__c = LOSConstants.ROLE_PRIMARY,
            PAN__c = req.pan,
            Mobile__c = req.mobile,
            Email__c = req.email,
            Date_of_Birth__c = req.dateOfBirth,
            Employment_Type__c = req.employmentType,
            Monthly_Income__c = req.monthlyIncome,
            Annual_Income__c = LOSUtils.annualFromMonthly(req.monthlyIncome),
            Employer_Name__c = req.employerName,
            Existing_EMI__c = req.existingEMI ?? 0
        );
    }

    private Loan_Application__c buildApplication(
        ApplicationRequest req, Id applicantId, Loan_Product_Master__c product
    ) {
        return new Loan_Application__c(
            Loan_Product__c = product.Id,
            Primary_Applicant__c = applicantId,
            Requested_Amount__c = req.requestedAmount,
            Requested_Tenure_Months__c = req.tenureMonths,
            Purpose__c = req.purpose,
            Application_Stage__c = LOSConstants.STAGE_APPLICATION,
            Application_Status__c = LOSConstants.STATUS_SUBMITTED,
            Submission_Date__c = DateTime.now(),
            RecordTypeId = LOSUtils.loanApplicationRecordTypeId(product.Major_Category__c)
        );
    }

    // --- DTOs ---

    public class ApplicationRequest {
        @AuraEnabled public Id productId { get; set; }
        @AuraEnabled public String applicantName { get; set; }
        @AuraEnabled public String applicantType { get; set; }
        @AuraEnabled public String pan { get; set; }
        @AuraEnabled public String mobile { get; set; }
        @AuraEnabled public String email { get; set; }
        @AuraEnabled public Date dateOfBirth { get; set; }
        @AuraEnabled public String employmentType { get; set; }
        @AuraEnabled public Decimal monthlyIncome { get; set; }
        @AuraEnabled public String employerName { get; set; }
        @AuraEnabled public Decimal existingEMI { get; set; }
        @AuraEnabled public Decimal requestedAmount { get; set; }
        @AuraEnabled public Integer tenureMonths { get; set; }
        @AuraEnabled public String purpose { get; set; }
    }

    public class LoanOriginationException extends Exception {}
}
