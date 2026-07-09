/**
 * @description AuraEnabled controller for LWC components that need loan product data.
 *              All methods are cacheable where possible to reduce server round-trips.
 * @author      LOS Team
 */
public with sharing class LoanProductController {

    private static final LoanProductSelector selector = new LoanProductSelector();

    /**
     * @description Returns all active loan products for the product selector component.
     * @return List of Loan_Product_Master__c records
     */
    @AuraEnabled(cacheable=true)
    public static List<Loan_Product_Master__c> getActiveProducts() {
        return selector.selectActive();
    }

    /**
     * @description Returns active products filtered by major category.
     * @param majorCategory  The category to filter by
     * @return List of products in that category
     */
    @AuraEnabled(cacheable=true)
    public static List<Loan_Product_Master__c> getProductsByCategory(String majorCategory) {
        return selector.selectByMajorCategory(majorCategory);
    }

    /**
     * @description Returns full product details including product rules.
     * @param productId  Id of the Loan_Product_Master__c
     * @return Single product record with Product_Rules__r
     */
    @AuraEnabled(cacheable=true)
    public static Loan_Product_Master__c getProductWithRules(Id productId) {
        return selector.selectByIdWithRules(productId);
    }

    /**
     * @description Returns distinct major categories for navigation rendering.
     * @return List of major category strings
     */
    @AuraEnabled(cacheable=true)
    public static List<String> getMajorCategories() {
        return selector.selectDistinctMajorCategories();
    }

    /**
     * @description Returns all picklist values for a given field in a structured format.
     *              Used by LWC to build dynamic dropdowns.
     * @param objectApiName  API name of the object
     * @param fieldApiName   API name of the field
     * @return List of PicklistOption wrappers
     */
    @AuraEnabled(cacheable=true)
    public static List<PicklistOption> getPicklistValues(String objectApiName, String fieldApiName) {
        List<PicklistOption> options = new List<PicklistOption>();
        Schema.SObjectType sObjType = Schema.getGlobalDescribe().get(objectApiName);
        if (sObjType == null) return options;

        Schema.DescribeFieldResult fieldDesc = sObjType.getDescribe().fields.getMap()
            .get(fieldApiName)?.getDescribe();
        if (fieldDesc == null) return options;

        for (Schema.PicklistEntry entry : fieldDesc.getPicklistValues()) {
            if (entry.isActive()) {
                options.add(new PicklistOption(entry.getValue(), entry.getLabel()));
            }
        }
        return options;
    }

    /** Picklist option wrapper */
    public class PicklistOption {
        @AuraEnabled public String value { get; set; }
        @AuraEnabled public String label { get; set; }
        public PicklistOption(String val, String lbl) {
            this.value = val;
            this.label = lbl;
        }
    }
}
