/**
 * @description Centralised test data factory for all LOS test classes.
 *              Prevents data duplication across tests and simplifies maintenance.
 * @author      LOS Team
 */
@IsTest
public class LoanTestDataFactory {

    /**
     * @description Creates a Loan_Product_Master__c with sensible defaults.
     * @param workflowType  Workflow type picklist value
     * @param doInsert      Whether to insert immediately
     * @return Loan_Product_Master__c record
     */
    public static Loan_Product_Master__c makeProduct(String workflowType, Boolean doInsert) {
        Loan_Product_Master__c p = new Loan_Product_Master__c(
            Name = workflowType + ' Test Product',
            Product_Code__c = 'TST-' + workflowType.left(4) + '-001',
            Major_Category__c = deriveMajorCategory(workflowType),
            Product_Category__c = 'Purchase',
            Security_Type__c = workflowType == 'GOLD_LOAN' ? 'Secured' : 'Unsecured',
            Active__c = true,
            Min_Amount__c = 50000,
            Max_Amount__c = 5000000,
            Min_Tenure_Months__c = 12,
            Max_Tenure_Months__c = 360,
            Interest_Rate__c = 10.5,
            Processing_Fee__c = 1.0,
            Workflow_Type__c = workflowType
        );
        if (doInsert) insert p;
        return p;
    }

    /**
     * @description Creates a Product_Rules__c with standard eligibility thresholds.
     * @param product   Parent loan product
     * @param doInsert  Whether to insert immediately
     * @return Product_Rules__c record
     */
    public static Product_Rules__c makeProductRules(Loan_Product_Master__c product, Boolean doInsert) {
        Product_Rules__c r = new Product_Rules__c(
            Name = product.Name + ' Rules',
            Loan_Product__c = product.Id,
            Minimum_Age__c = 21,
            Maximum_Age__c = 65,
            Minimum_Income__c = 25000,
            Maximum_LTV__c = 80,
            Bureau_Score_Cutoff__c = 700,
            Maximum_FOIR__c = 50,
            Maximum_DTI__c = 60,
            Approval_Level_1_Amount__c = 500000,
            Approval_Level_2_Amount__c = 2000000,
            Active__c = true
        );
        if (doInsert) insert r;
        return r;
    }

    /**
     * @description Creates an eligible LOS_Applicant__c.
     * @param doInsert  Whether to insert immediately
     * @return LOS_Applicant__c with credit score 750, income 50000/month
     */
    public static LOS_Applicant__c makeEligibleApplicant(Boolean doInsert) {
        LOS_Applicant__c a = new LOS_Applicant__c(
            Name = 'Test Applicant',
            Applicant_Type__c = 'Individual',
            Role__c = 'Primary Applicant',
            PAN__c = 'ABCDE1234F',
            Mobile__c = '9999999999',
            Email__c = 'test@example.com',
            Date_of_Birth__c = Date.today().addYears(-30),
            Employment_Type__c = 'Salaried',
            Monthly_Income__c = 50000,
            Annual_Income__c = 600000,
            Employer_Name__c = 'Test Corp',
            Credit_Score__c = 750,
            Existing_EMI__c = 5000
        );
        if (doInsert) insert a;
        return a;
    }

    /**
     * @description Creates an ineligible applicant (low income, low credit score).
     * @param doInsert  Whether to insert immediately
     * @return LOS_Applicant__c with credit score 500, income 10000/month
     */
    public static LOS_Applicant__c makeIneligibleApplicant(Boolean doInsert) {
        LOS_Applicant__c a = new LOS_Applicant__c(
            Name = 'Ineligible Applicant',
            Applicant_Type__c = 'Individual',
            Role__c = 'Primary Applicant',
            PAN__c = 'ZZZZZ9999Z',
            Mobile__c = '8888888888',
            Email__c = 'bad@example.com',
            Date_of_Birth__c = Date.today().addYears(-30),
            Employment_Type__c = 'Salaried',
            Monthly_Income__c = 10000,
            Annual_Income__c = 120000,
            Credit_Score__c = 500,
            Existing_EMI__c = 8000
        );
        if (doInsert) insert a;
        return a;
    }

    /**
     * @description Creates a Loan_Application__c for a given product and applicant.
     * @param product    Loan product
     * @param applicant  Primary applicant
     * @param doInsert   Whether to insert immediately
     * @return Loan_Application__c in 'Application' stage
     */
    public static Loan_Application__c makeApplication(
        Loan_Product_Master__c product, LOS_Applicant__c applicant, Boolean doInsert
    ) {
        String rtDevName = deriveRecordType(majorCategoryOf(product));
        Id rtId = Schema.SObjectType.Loan_Application__c.getRecordTypeInfosByDeveloperName()
            .get(rtDevName)?.getRecordTypeId();

        Loan_Application__c app = new Loan_Application__c(
            Loan_Product__c = product.Id,
            Primary_Applicant__c = applicant.Id,
            Requested_Amount__c = 500000,
            Requested_Tenure_Months__c = 60,
            Purpose__c = 'Test loan application',
            Application_Stage__c = 'Application',
            Application_Status__c = 'Submitted',
            Submission_Date__c = DateTime.now(),
            RecordTypeId = rtId
        );
        if (doInsert) insert app;
        return app;
    }

    /**
     * @description Creates a list of N loan applications for bulk testing.
     * @param product    Loan product
     * @param n          Number of records to create
     * @return List of inserted Loan_Application__c records
     */
    public static List<Loan_Application__c> makeBulkApplications(Loan_Product_Master__c product, Integer n) {
        List<LOS_Applicant__c> applicants = new List<LOS_Applicant__c>();
        for (Integer i = 0; i < n; i++) {
            applicants.add(new LOS_Applicant__c(
                Name = 'Bulk Applicant ' + i,
                Applicant_Type__c = 'Individual',
                Role__c = 'Primary Applicant',
                PAN__c = 'BULK0000' + String.valueOf(i).leftPad(2, '0'),
                Mobile__c = '700000' + String.valueOf(1000 + i),
                Monthly_Income__c = 40000,
                Credit_Score__c = 720,
                Date_of_Birth__c = Date.today().addYears(-28)
            ));
        }
        insert applicants;

        String rtDevName = deriveRecordType(majorCategoryOf(product));
        Id rtId = Schema.SObjectType.Loan_Application__c.getRecordTypeInfosByDeveloperName()
            .get(rtDevName)?.getRecordTypeId();

        List<Loan_Application__c> apps = new List<Loan_Application__c>();
        for (Integer i = 0; i < n; i++) {
            apps.add(new Loan_Application__c(
                Loan_Product__c = product.Id,
                Primary_Applicant__c = applicants[i].Id,
                Requested_Amount__c = 300000 + (i * 10000),
                Requested_Tenure_Months__c = 48,
                Application_Stage__c = 'Application',
                Application_Status__c = 'Submitted',
                Submission_Date__c = DateTime.now(),
                RecordTypeId = rtId
            ));
        }
        insert apps;
        return apps;
    }

    /**
     * @description Assigns the Loan_Origination_Admin permission set to the running user
     *              so WITH USER_MODE / `as user` DML in services honours full FLS during
     *              tests. Wrapped in System.runAs to avoid mixed setup/non-setup DML.
     */
    public static void assignAdmin() {
        List<PermissionSet> ps = [SELECT Id FROM PermissionSet WHERE Name = 'Loan_Origination_Admin' LIMIT 1];
        if (ps.isEmpty()) {
            return;
        }
        List<PermissionSetAssignment> existing = [
            SELECT Id FROM PermissionSetAssignment
            WHERE AssigneeId = :UserInfo.getUserId() AND PermissionSetId = :ps[0].Id
        ];
        if (!existing.isEmpty()) {
            return;
        }
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert new PermissionSetAssignment(
                AssigneeId = UserInfo.getUserId(), PermissionSetId = ps[0].Id);
        }
    }

    /**
     * @description Creates a customer Account.
     */
    public static Account makeAccount(Boolean doInsert) {
        Account a = new Account(Name = 'Test Borrower Pvt Ltd');
        if (doInsert) insert a;
        return a;
    }

    /**
     * @description Creates an active Loan_Account__c (booked loan). Inserting it fires
     *              LoanAccountTrigger which generates the EMI schedule, Asset, commission.
     */
    public static Loan_Account__c makeLoanAccount(
        Loan_Application__c app, Account acct, Boolean nachRegistered, Boolean doInsert
    ) {
        Loan_Account__c la = new Loan_Account__c(
            Loan_Application__c = app != null ? app.Id : null,
            Account__c = acct != null ? acct.Id : null,
            Principal_Amount__c = 120000,
            Outstanding_Balance__c = 120000,
            Interest_Rate__c = 12,
            EMI_Amount__c = EMICalculator.calculateEMI(120000, 12, 12),
            Tenure_Months__c = 12,
            Disbursement_Date__c = Date.today().addMonths(-2),
            Maturity_Date__c = Date.today().addMonths(10),
            Next_EMI_Date__c = Date.today().addDays(-1),
            Account_Status__c = 'Active',
            NACH_Registered__c = nachRegistered,
            EMI_Paid__c = 0,
            EMI_Remaining__c = 12
        );
        if (doInsert) insert la;
        return la;
    }

    /**
     * @description Null-safe major-category resolver: uses the in-memory value if the
     *              field was queried, otherwise re-fetches it by Id. Prevents
     *              "field not queried" errors when callers pass a sparse product record.
     */
    private static String majorCategoryOf(Loan_Product_Master__c product) {
        if (product.Id != null) {
            return [SELECT Major_Category__c FROM Loan_Product_Master__c WHERE Id = :product.Id LIMIT 1].Major_Category__c;
        }
        return product.Major_Category__c;
    }

    private static String deriveMajorCategory(String workflowType) {
        Map<String, String> m = new Map<String, String>{
            'HOME_LOAN' => 'Home Loans', 'PERSONAL_LOAN' => 'Personal Loans',
            'AUTO_LOAN' => 'Auto Loans', 'MSME_LOAN' => 'Commercial Loans',
            'GOLD_LOAN' => 'Agriculture Loans', 'AGRICULTURE_LOAN' => 'Agriculture Loans'
        };
        return m.get(workflowType) ?? 'Personal Loans';
    }

    private static String deriveRecordType(String majorCategory) {
        Map<String, String> m = new Map<String, String>{
            'Home Loans' => 'Home_Loan', 'Personal Loans' => 'Personal_Loan',
            'Auto Loans' => 'Auto_Loan', 'Commercial Loans' => 'Commercial_Loan',
            'Agriculture Loans' => 'Agriculture_Loan', 'Retail Loans' => 'Retail_Loan'
        };
        return m.get(majorCategory) ?? 'Personal_Loan';
    }
}
