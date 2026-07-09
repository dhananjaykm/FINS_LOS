/**
 * @description Selector class for Loan_Application__c queries.
 *              Centralizes all SOQL for loan applications, preventing scattered
 *              queries and governor limit issues.
 * @author      LOS Team
 */
public with sharing class LoanApplicationSelector {

    /**
     * @description Retrieves a full loan application with all related records.
     * @param applicationId  Id of the Loan_Application__c record
     * @return Loan_Application__c with all child relationships populated
     */
    public Loan_Application__c selectByIdWithDetails(Id applicationId) {
        List<Loan_Application__c> results = [
            SELECT Id, Name, Application_Stage__c, Application_Status__c,
                   Requested_Amount__c, Requested_Tenure_Months__c,
                   Sanction_Amount__c, Sanction_Tenure_Months__c,
                   Interest_Rate__c, EMI_Amount__c, Purpose__c,
                   Submission_Date__c, Sanction_Date__c, Disbursement_Date__c,
                   Branch_Code__c, Is_Eligible__c, Eligibility_Notes__c,
                   Rejection_Reason__c,
                   Loan_Product__c, Loan_Product__r.Name, Loan_Product__r.Major_Category__c,
                   Loan_Product__r.Product_Category__c, Loan_Product__r.Workflow_Type__c,
                   Loan_Product__r.Security_Type__c, Loan_Product__r.Interest_Rate__c,
                   Primary_Applicant__c, Primary_Applicant__r.Name,
                   Primary_Applicant__r.PAN__c, Primary_Applicant__r.Mobile__c,
                   Primary_Applicant__r.Email__c, Primary_Applicant__r.Monthly_Income__c,
                   Primary_Applicant__r.Credit_Score__c, Primary_Applicant__r.Applicant_Type__c,
                   Assigned_To__c, Assigned_To__r.Name,
                   Account__c, Account__r.Name,
                   RecordTypeId, RecordType.Name,
                   (SELECT Id, Name, Document_Type__c, Status__c, Is_Mandatory__c,
                           Submission_Date__c, Remarks__c
                    FROM Document_Checklists__r
                    ORDER BY Is_Mandatory__c DESC, Document_Type__c),
                   (SELECT Id, Name, Collateral_Type__c, Market_Value__c,
                           LTV_Percentage__c, Ownership_Type__c, Verified__c
                    FROM Collaterals__r),
                   (SELECT Id, Name, Bureau_Score__c, Bureau_Name__c, FOIR__c,
                           DTI__c, Eligible_Amount__c, Eligibility_Status__c,
                           Assessment_Date__c
                    FROM Credit_Assessments__r
                    ORDER BY Assessment_Date__c DESC
                    LIMIT 1),
                   (SELECT Id, Name, Decision__c, Risk_Grade__c, Recommended_Amount__c,
                           Recommended_Rate__c, Recommended_Tenure__c, Decision_Date__c
                    FROM Underwriting_Decisions__r
                    ORDER BY Decision_Date__c DESC
                    LIMIT 1),
                   (SELECT Id, Name, Sanctioned_Amount__c, Interest_Rate__c,
                           Tenure_Months__c, EMI_Amount__c, Offer_Status__c, Offer_Expiry_Date__c
                    FROM Loan_Offers__r
                    ORDER BY CreatedDate DESC
                    LIMIT 1)
            FROM Loan_Application__c
            WHERE Id = :applicationId
            WITH USER_MODE
            LIMIT 1
        ];
        return results.isEmpty() ? null : results[0];
    }

    /**
     * @description Retrieves loan applications for a given account with summary fields.
     * @param accountId  Account Id of the borrower
     * @return List of loan applications ordered by creation date
     */
    public List<Loan_Application__c> selectByAccountId(Id accountId) {
        return [
            SELECT Id, Name, Application_Stage__c, Application_Status__c,
                   Requested_Amount__c, Sanction_Amount__c,
                   Interest_Rate__c, EMI_Amount__c,
                   Loan_Product__c, Loan_Product__r.Name, Loan_Product__r.Major_Category__c,
                   Submission_Date__c, Disbursement_Date__c,
                   RecordType.Name
            FROM Loan_Application__c
            WHERE Account__c = :accountId
            WITH USER_MODE
            ORDER BY CreatedDate DESC
        ];
    }

    /**
     * @description Retrieves open applications assigned to the current user.
     * @return List of in-progress applications for the running user
     */
    public List<Loan_Application__c> selectMyOpenApplications() {
        return [
            SELECT Id, Name, Application_Stage__c, Application_Status__c,
                   Requested_Amount__c, Loan_Product__r.Name,
                   Primary_Applicant__r.Name, Submission_Date__c,
                   RecordType.Name
            FROM Loan_Application__c
            WHERE Assigned_To__c = :UserInfo.getUserId()
              AND Application_Status__c NOT IN ('Disbursed', 'Cancelled', 'Rejected')
            WITH USER_MODE
            ORDER BY Submission_Date__c ASC
        ];
    }

    /**
     * @description Retrieves applications by status for pipeline management.
     * @param statuses  Set of Application_Status__c values
     * @return List of matching loan applications
     */
    public List<Loan_Application__c> selectByStatuses(Set<String> statuses) {
        return [
            SELECT Id, Name, Application_Stage__c, Application_Status__c,
                   Requested_Amount__c, Sanction_Amount__c,
                   Loan_Product__r.Name, Loan_Product__r.Major_Category__c,
                   Primary_Applicant__r.Name, Account__r.Name,
                   Assigned_To__r.Name, Submission_Date__c,
                   RecordType.Name
            FROM Loan_Application__c
            WHERE Application_Status__c IN :statuses
            WITH USER_MODE
            ORDER BY Submission_Date__c ASC
            LIMIT 500
        ];
    }

    /**
     * @description Returns applications in bulk for batch processing.
     * @param applicationIds  Set of Ids to fetch
     * @return Map of Id to Loan_Application__c
     */
    public Map<Id, Loan_Application__c> selectByIds(Set<Id> applicationIds) {
        return new Map<Id, Loan_Application__c>([
            SELECT Id, Name, Application_Stage__c, Application_Status__c,
                   Requested_Amount__c, Sanction_Amount__c,
                   Loan_Product__c, Loan_Product__r.Workflow_Type__c,
                   Primary_Applicant__c, Account__c, RecordTypeId
            FROM Loan_Application__c
            WHERE Id IN :applicationIds
            WITH USER_MODE
        ]);
    }

    /**
     * @description Dashboard stats: count and sum by status.
     * @return List of AggregateResult with cnt and totalAmount grouped by status
     */
    public List<AggregateResult> selectDashboardStats() {
        return [
            SELECT Application_Status__c status,
                   COUNT(Id) cnt,
                   SUM(Requested_Amount__c) totalRequested,
                   SUM(Sanction_Amount__c) totalSanctioned
            FROM Loan_Application__c
            WITH USER_MODE
            GROUP BY Application_Status__c
        ];
    }
}
