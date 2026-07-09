/**
 * @description Single source of truth for picklist values, workflow types, record
 *              type developer names, and other magic strings used across the Loan
 *              Origination System. Centralising these enables safe refactoring and
 *              prevents picklist drift between Apex and metadata.
 * @author      LOS Team
 */
public inherited sharing class LOSConstants {

    private LOSConstants() {} // utility class – never instantiated

    // --- Application stages (Loan_Application__c.Application_Stage__c) ---
    public static final String STAGE_LEAD                = 'Lead';
    public static final String STAGE_APPLICATION         = 'Application';
    public static final String STAGE_KYC                 = 'KYC';
    public static final String STAGE_DOCUMENT_COLLECTION = 'Document Collection';
    public static final String STAGE_PROPERTY_EVALUATION = 'Property Evaluation';
    public static final String STAGE_LEGAL_VERIFICATION  = 'Legal Verification';
    public static final String STAGE_TECHNICAL_VERIF     = 'Technical Verification';
    public static final String STAGE_GST_VERIFICATION    = 'GST Verification';
    public static final String STAGE_BANK_STMT_ANALYSIS  = 'Bank Statement Analysis';
    public static final String STAGE_GOLD_APPRAISAL      = 'Gold Appraisal';
    public static final String STAGE_INCOME_VERIFICATION = 'Income Verification';
    public static final String STAGE_CREDIT_BUREAU       = 'Credit Bureau';
    public static final String STAGE_CREDIT_ASSESSMENT   = 'Credit Assessment';
    public static final String STAGE_FINANCIAL_ASSESS    = 'Financial Assessment';
    public static final String STAGE_COLLATERAL_REVIEW   = 'Collateral Review';
    public static final String STAGE_UNDERWRITING        = 'Underwriting';
    public static final String STAGE_APPROVAL            = 'Approval';
    public static final String STAGE_SANCTION            = 'Sanction';
    public static final String STAGE_ESIGN               = 'E-Sign';
    public static final String STAGE_MORTGAGE_CREATION   = 'Mortgage Creation';
    public static final String STAGE_DISBURSEMENT        = 'Disbursement';
    public static final String STAGE_REJECTED            = 'Rejected';
    public static final String STAGE_WITHDRAWN           = 'Withdrawn';

    // --- Application statuses (Loan_Application__c.Application_Status__c) ---
    public static final String STATUS_DRAFT            = 'Draft';
    public static final String STATUS_SUBMITTED        = 'Submitted';
    public static final String STATUS_IN_PROGRESS      = 'In Progress';
    public static final String STATUS_PENDING_APPROVAL = 'Pending Approval';
    public static final String STATUS_APPROVED         = 'Approved';
    public static final String STATUS_REJECTED         = 'Rejected';
    public static final String STATUS_DISBURSED        = 'Disbursed';
    public static final String STATUS_CANCELLED        = 'Cancelled';

    public static final Set<String> CLOSED_STATUSES = new Set<String>{
        STATUS_DISBURSED, STATUS_CANCELLED, STATUS_REJECTED
    };

    // --- Workflow types (Loan_Product_Master__c.Workflow_Type__c) ---
    public static final String WF_HOME        = 'HOME_LOAN';
    public static final String WF_PERSONAL    = 'PERSONAL_LOAN';
    public static final String WF_GOLD        = 'GOLD_LOAN';
    public static final String WF_AUTO        = 'AUTO_LOAN';
    public static final String WF_MSME        = 'MSME_LOAN';
    public static final String WF_AGRICULTURE = 'AGRICULTURE_LOAN';

    // --- Major categories (Loan_Product_Master__c.Major_Category__c) ---
    public static final String CAT_HOME        = 'Home Loans';
    public static final String CAT_RETAIL      = 'Retail Loans';
    public static final String CAT_PERSONAL    = 'Personal Loans';
    public static final String CAT_AUTO        = 'Auto Loans';
    public static final String CAT_COMMERCIAL  = 'Commercial Loans';
    public static final String CAT_AGRICULTURE = 'Agriculture Loans';

    // --- Record type developer names (Loan_Application__c) ---
    public static final String RT_HOME        = 'Home_Loan';
    public static final String RT_PERSONAL    = 'Personal_Loan';
    public static final String RT_AUTO        = 'Auto_Loan';
    public static final String RT_COMMERCIAL  = 'Commercial_Loan';
    public static final String RT_AGRICULTURE = 'Agriculture_Loan';
    public static final String RT_RETAIL      = 'Retail_Loan';

    // --- Security types ---
    public static final String SECURITY_SECURED   = 'Secured';
    public static final String SECURITY_UNSECURED = 'Unsecured';
    public static final String SECURITY_PARTIAL   = 'Partially Secured';

    // --- Applicant ---
    public static final String APPLICANT_INDIVIDUAL = 'Individual';
    public static final String ROLE_PRIMARY         = 'Primary Applicant';

    // --- Offer / disbursement / account statuses ---
    public static final String OFFER_ISSUED         = 'Issued';
    public static final String OFFER_ACCEPTED       = 'Accepted';
    public static final String OFFER_REJECTED       = 'Rejected by Applicant';
    public static final String OFFER_EXPIRED        = 'Expired';
    public static final String DISBURSEMENT_INIT    = 'Initiated';
    public static final String DISBURSEMENT_PENDING = 'Pending';
    public static final String DISBURSEMENT_DONE    = 'Completed';
    public static final String DISBURSEMENT_FAILED  = 'Failed';
    public static final String ACCOUNT_ACTIVE       = 'Active';
    public static final String ACCOUNT_NPA          = 'NPA';
    public static final String ACCOUNT_CLOSED       = 'Closed';

    // --- Extended workflow types (microfinance / BNPL / retail POS) ---
    public static final String WF_MICROFINANCE = 'MICROFINANCE_LOAN';
    public static final String WF_BNPL         = 'BNPL';
    public static final String WF_CONSUMER_DUR = 'CONSUMER_DURABLE_LOAN';

    // --- Extended record type developer names (Loan_Application__c) ---
    public static final String RT_MICROFINANCE = 'Microfinance_Loan';
    public static final String RT_BNPL         = 'BNPL';
    public static final String RT_CONSUMER_DUR = 'Consumer_Durable_Loan';

    // --- Consumer alert types ---
    public static final String ALERT_DISPUTE          = 'Transaction Dispute';
    public static final String ALERT_PENDING_EMI      = 'Pending EMI';
    public static final String ALERT_OVERDUE          = 'Overdue/Bad Debt';
    public static final String ALERT_OFFER_EXPIRING   = 'Offer Expiring';
    public static final String ALERT_DOC_PENDING      = 'Document Pending';
    public static final String ALERT_INSURANCE        = 'Insurance Renewal';
    public static final String ALERT_KYC              = 'KYC Update Needed';

    // --- Consumer alert statuses / severities ---
    public static final String ALERT_STATUS_ACTIVE       = 'Active';
    public static final String ALERT_STATUS_ACKNOWLEDGED = 'Acknowledged';
    public static final String ALERT_STATUS_DISMISSED    = 'Dismissed';
    public static final String ALERT_STATUS_EXPIRED      = 'Expired';
    public static final String SEVERITY_INFO     = 'Info';
    public static final String SEVERITY_WARNING  = 'Warning';
    public static final String SEVERITY_CRITICAL = 'Critical';

    // --- EMI schedule / repayment statuses ---
    public static final String EMI_PENDING        = 'Pending';
    public static final String EMI_PAID           = 'Paid';
    public static final String EMI_OVERDUE        = 'Overdue';
    public static final String EMI_PARTIALLY_PAID = 'Partially Paid';
    public static final String REPAY_POSTED   = 'Posted';
    public static final String REPAY_REVERSED = 'Reversed';

    // --- Integration log ---
    public static final String INTEG_PENDING  = 'Pending';
    public static final String INTEG_SUCCESS  = 'Success';
    public static final String INTEG_FAILED   = 'Failed';
    public static final String INTEG_RETRYING = 'Retrying';

    // --- Case record types ---
    public static final String CASE_RT_DISPUTE = 'Transaction_Dispute';
    public static final String CASE_RT_SERVICE = 'Service_Request';
    public static final String CASE_RT_COMPLAINT = 'Complaint';

    // --- Commission statuses ---
    public static final String COMM_ACCRUED  = 'Accrued';
    public static final String COMM_APPROVED = 'Approved';
    public static final String COMM_PAID     = 'Paid';
    public static final String COMM_CLAWBACK = 'Clawback';

    // --- Eligibility statuses (Credit_Assessment__c.Eligibility_Status__c) ---
    public static final String ELIG_ELIGIBLE     = 'Eligible';
    public static final String ELIG_NOT_ELIGIBLE = 'Not Eligible';
    public static final String ELIG_CONDITIONAL  = 'Conditional';

    // --- Maps for derivation ---

    /** Major category -> Loan_Application__c record type developer name. */
    public static final Map<String, String> RECORD_TYPE_BY_CATEGORY = new Map<String, String>{
        CAT_HOME        => RT_HOME,
        CAT_PERSONAL    => RT_PERSONAL,
        CAT_AUTO        => RT_AUTO,
        CAT_COMMERCIAL  => RT_COMMERCIAL,
        CAT_AGRICULTURE => RT_AGRICULTURE,
        CAT_RETAIL      => RT_RETAIL
    };

    /** Workflow type -> Major category. */
    public static final Map<String, String> CATEGORY_BY_WORKFLOW = new Map<String, String>{
        WF_HOME        => CAT_HOME,
        WF_PERSONAL    => CAT_PERSONAL,
        WF_AUTO        => CAT_AUTO,
        WF_MSME        => CAT_COMMERCIAL,
        WF_GOLD        => CAT_AGRICULTURE,
        WF_AGRICULTURE => CAT_AGRICULTURE
    };
}
