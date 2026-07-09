/**
 * @description Selector class for Loan_Product_Master__c queries.
 *              All SOQL is centralized here to ensure consistent field sets,
 *              avoid SOQL in loops, and support easy mock injection in tests.
 * @author      LOS Team
 */
public with sharing class LoanProductSelector {

    /** All fields used across the application for product records */
    private static final String PRODUCT_FIELDS =
        'Id, Name, Product_Code__c, Major_Category__c, Product_Category__c, ' +
        'Security_Type__c, Active__c, Min_Amount__c, Max_Amount__c, ' +
        'Min_Tenure_Months__c, Max_Tenure_Months__c, Interest_Rate__c, ' +
        'Processing_Fee__c, Description__c, Workflow_Type__c';

    /**
     * @description Returns all active loan products.
     * @return List of active Loan_Product_Master__c records
     */
    public List<Loan_Product_Master__c> selectActive() {
        return [
            SELECT Id, Name, Product_Code__c, Major_Category__c, Product_Category__c,
                   Security_Type__c, Active__c, Min_Amount__c, Max_Amount__c,
                   Min_Tenure_Months__c, Max_Tenure_Months__c, Interest_Rate__c,
                   Processing_Fee__c, Description__c, Workflow_Type__c
            FROM Loan_Product_Master__c
            WHERE Active__c = true
            WITH USER_MODE
            ORDER BY Major_Category__c, Product_Category__c, Name
        ];
    }

    /**
     * @description Returns active products filtered by major category.
     * @param majorCategory  The Major_Category__c picklist value
     * @return Filtered list of active products
     */
    public List<Loan_Product_Master__c> selectByMajorCategory(String majorCategory) {
        return [
            SELECT Id, Name, Product_Code__c, Major_Category__c, Product_Category__c,
                   Security_Type__c, Active__c, Min_Amount__c, Max_Amount__c,
                   Min_Tenure_Months__c, Max_Tenure_Months__c, Interest_Rate__c,
                   Processing_Fee__c, Description__c, Workflow_Type__c
            FROM Loan_Product_Master__c
            WHERE Active__c = true
              AND Major_Category__c = :majorCategory
            WITH USER_MODE
            ORDER BY Product_Category__c, Name
        ];
    }

    /**
     * @description Returns a single product by Id, including its product rules.
     * @param productId  The Id of the loan product
     * @return Single Loan_Product_Master__c with nested Product_Rules__r
     */
    public Loan_Product_Master__c selectByIdWithRules(Id productId) {
        List<Loan_Product_Master__c> results = [
            SELECT Id, Name, Product_Code__c, Major_Category__c, Product_Category__c,
                   Security_Type__c, Active__c, Min_Amount__c, Max_Amount__c,
                   Min_Tenure_Months__c, Max_Tenure_Months__c, Interest_Rate__c,
                   Processing_Fee__c, Description__c, Workflow_Type__c,
                   (SELECT Id, Minimum_Age__c, Maximum_Age__c, Minimum_Income__c,
                           Maximum_LTV__c, Bureau_Score_Cutoff__c, Maximum_FOIR__c,
                           Maximum_DTI__c, Gold_Purity_Min_Karats__c,
                           Requires_Land_Ownership__c, Required_Documents__c,
                           Workflow_Stages__c, Approval_Level_1_Amount__c,
                           Approval_Level_2_Amount__c, Active__c
                    FROM Product_Rules__r
                    WHERE Active__c = true
                    LIMIT 1)
            FROM Loan_Product_Master__c
            WHERE Id = :productId
            WITH USER_MODE
            LIMIT 1
        ];
        return results.isEmpty() ? null : results[0];
    }

    /**
     * @description Returns products by a set of Ids.
     * @param productIds  Set of product Ids
     * @return Map of Id to Loan_Product_Master__c
     */
    public Map<Id, Loan_Product_Master__c> selectByIds(Set<Id> productIds) {
        return new Map<Id, Loan_Product_Master__c>([
            SELECT Id, Name, Product_Code__c, Major_Category__c, Product_Category__c,
                   Security_Type__c, Active__c, Min_Amount__c, Max_Amount__c,
                   Min_Tenure_Months__c, Max_Tenure_Months__c, Interest_Rate__c,
                   Processing_Fee__c, Description__c, Workflow_Type__c
            FROM Loan_Product_Master__c
            WHERE Id IN :productIds
            WITH USER_MODE
        ]);
    }

    /**
     * @description Returns distinct major categories for active products.
     * @return List of strings representing major categories in use
     */
    public List<String> selectDistinctMajorCategories() {
        List<String> categories = new List<String>();
        for (AggregateResult ar : [
            SELECT Major_Category__c cat
            FROM Loan_Product_Master__c
            WHERE Active__c = true
            WITH USER_MODE
            GROUP BY Major_Category__c
            ORDER BY Major_Category__c
        ]) {
            categories.add((String) ar.get('cat'));
        }
        return categories;
    }
}
