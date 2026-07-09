/**
 * @description AuraEnabled controller for the LOS dashboard component.
 *              Aggregates pipeline metrics, application lists, and approval matrix data.
 * @author      LOS Team
 */
public with sharing class LoanDashboardController {

    private static final LoanApplicationSelector appSelector = new LoanApplicationSelector();

    /**
     * @description Returns pipeline KPI data for the dashboard header.
     * @return DashboardStats wrapper
     */
    @AuraEnabled(cacheable=false)
    public static DashboardStats getDashboardStats() {
        DashboardStats stats = new DashboardStats();
        stats.statusBreakdown = new List<StatusStat>();

        for (AggregateResult ar : appSelector.selectDashboardStats()) {
            StatusStat ss = new StatusStat();
            ss.status = (String) ar.get('status');
            ss.count = (Integer) ar.get('cnt');
            ss.totalRequested = (Decimal) ar.get('totalRequested');
            ss.totalSanctioned = (Decimal) ar.get('totalSanctioned');
            stats.statusBreakdown.add(ss);
            stats.totalApplications = (stats.totalApplications ?? 0) + ss.count;
        }

        List<AggregateResult> categoryStats = [
            SELECT Loan_Product__r.Major_Category__c cat, COUNT(Id) cnt,
                   SUM(Requested_Amount__c) totalAmt
            FROM Loan_Application__c
            WHERE Application_Status__c NOT IN ('Cancelled')
            WITH USER_MODE
            GROUP BY Loan_Product__r.Major_Category__c
        ];

        stats.categoryBreakdown = new List<CategoryStat>();
        for (AggregateResult ar : categoryStats) {
            CategoryStat cs = new CategoryStat();
            cs.category = (String) ar.get('cat');
            cs.count = (Integer) ar.get('cnt');
            cs.totalAmount = (Decimal) ar.get('totalAmt');
            stats.categoryBreakdown.add(cs);
        }

        return stats;
    }

    /**
     * @description Returns pipeline applications across key in-progress statuses.
     * @return List of Loan_Application__c for the pipeline table
     */
    @AuraEnabled(cacheable=false)
    public static List<Loan_Application__c> getPipelineApplications() {
        return appSelector.selectByStatuses(
            new Set<String>{ 'Submitted', 'In Progress', 'Pending Approval' }
        );
    }

    /**
     * @description Returns applications assigned to the current user.
     * @return List of applications for the My Work queue
     */
    @AuraEnabled(cacheable=false)
    public static List<Loan_Application__c> getMyWorkQueue() {
        return appSelector.selectMyOpenApplications();
    }

    /**
     * @description Returns the approval matrix for all product types.
     * @return List of ApprovalEngine.ApprovalMatrixRow
     */
    @AuraEnabled(cacheable=true)
    public static List<ApprovalEngine.ApprovalMatrixRow> getApprovalMatrix() {
        return ApprovalEngine.getApprovalMatrix();
    }

    /**
     * @description Returns recently disbursed loan accounts for the portfolio view.
     * @return List of Loan_Account__c
     */
    @AuraEnabled(cacheable=false)
    public static List<Loan_Account__c> getRecentLoanAccounts() {
        return [
            SELECT Id, Name, Account__r.Name, Loan_Product__r.Name,
                   Principal_Amount__c, Outstanding_Balance__c,
                   Interest_Rate__c, EMI_Amount__c, Account_Status__c,
                   Disbursement_Date__c, Next_EMI_Date__c
            FROM Loan_Account__c
            WITH USER_MODE
            ORDER BY CreatedDate DESC
            LIMIT 50
        ];
    }

    // --- Wrappers ---

    public class DashboardStats {
        @AuraEnabled public Integer totalApplications { get; set; }
        @AuraEnabled public List<StatusStat> statusBreakdown { get; set; }
        @AuraEnabled public List<CategoryStat> categoryBreakdown { get; set; }
    }

    public class StatusStat {
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public Integer count { get; set; }
        @AuraEnabled public Decimal totalRequested { get; set; }
        @AuraEnabled public Decimal totalSanctioned { get; set; }
    }

    public class CategoryStat {
        @AuraEnabled public String category { get; set; }
        @AuraEnabled public Integer count { get; set; }
        @AuraEnabled public Decimal totalAmount { get; set; }
    }
}
