/**
 * @description Generates dynamic document checklists based on loan product configuration.
 *              The required documents are driven by Product_Rules__c.Required_Documents__c
 *              (comma-separated list), so no code change is needed when products evolve.
 * @author      LOS Team
 */
public with sharing class DocumentChecklistEngine {

    /** Fallback document requirements by workflow type (in case product rules not configured) */
    private static final Map<String, List<String>> DEFAULT_DOCS_BY_WORKFLOW = new Map<String, List<String>>{
        'HOME_LOAN' => new List<String>{
            'Aadhaar Card', 'PAN Card', 'Salary Slip', 'Property Documents',
            'Bank Statement', 'Sale Agreement', 'NOC Builder', 'ITR', 'Form 16'
        },
        'PERSONAL_LOAN' => new List<String>{
            'Aadhaar Card', 'PAN Card', 'Salary Slip', 'Bank Statement', 'Form 16', 'ITR'
        },
        'GOLD_LOAN' => new List<String>{
            'Aadhaar Card', 'PAN Card', 'Gold Valuation Report'
        },
        'AUTO_LOAN' => new List<String>{
            'Aadhaar Card', 'PAN Card', 'Salary Slip', 'Bank Statement',
            'Vehicle Invoice', 'Vehicle RC Book'
        },
        'MSME_LOAN' => new List<String>{
            'Aadhaar Card', 'PAN Card', 'GST Returns', 'Bank Statement',
            'Financial Statements', 'Udyam Registration', 'MOA/AOA'
        },
        'AGRICULTURE_LOAN' => new List<String>{
            'Aadhaar Card', 'PAN Card', 'Land Records', 'Crop Document', 'Bank Statement'
        }
    };

    /**
     * @description Generates and inserts Document_Checklist__c records for a new loan application.
     * @param applicationId  Id of the Loan_Application__c
     * @param product        The loan product with workflow type and product rules
     * @return List of created Document_Checklist__c Ids
     */
    public List<Id> generateChecklist(Id applicationId, Loan_Product_Master__c product) {
        List<String> requiredDocs = resolveRequiredDocuments(product);
        List<Document_Checklist__c> checklists = new List<Document_Checklist__c>();

        for (String docType : requiredDocs) {
            checklists.add(new Document_Checklist__c(
                Loan_Application__c = applicationId,
                Name = docType,
                Document_Type__c = docType,
                Is_Mandatory__c = true,
                Status__c = 'Pending'
            ));
        }

        if (!checklists.isEmpty()) {
            insert as user checklists;
        }

        List<Id> createdIds = new List<Id>();
        for (Document_Checklist__c d : checklists) {
            createdIds.add(d.Id);
        }
        return createdIds;
    }

    /**
     * @description Updates status of a specific document checklist item.
     * @param checklistId  The Id of the Document_Checklist__c to update
     * @param newStatus    The new status value (must match picklist)
     * @param remarks      Optional remarks from the reviewer
     */
    public void updateDocumentStatus(Id checklistId, String newStatus, String remarks) {
        Document_Checklist__c doc = new Document_Checklist__c(
            Id = checklistId,
            Status__c = newStatus,
            Remarks__c = remarks
        );
        if (newStatus == 'Submitted') {
            doc.Submission_Date__c = DateTime.now();
        }
        update as user doc;
    }

    /**
     * @description Checks whether all mandatory documents for an application have been submitted.
     * @param applicationId  The loan application Id
     * @return true if all mandatory documents are in Submitted or Approved or Waived status
     */
    public Boolean areMandatoryDocumentsComplete(Id applicationId) {
        List<Document_Checklist__c> pending = [
            SELECT Id
            FROM Document_Checklist__c
            WHERE Loan_Application__c = :applicationId
              AND Is_Mandatory__c = true
              AND Status__c NOT IN ('Submitted', 'Approved', 'Waived')
            WITH USER_MODE
            LIMIT 1
        ];
        return pending.isEmpty();
    }

    /**
     * @description Returns the checklist summary for an application.
     * @param applicationId  The loan application Id
     * @return Map with keys 'total', 'pending', 'submitted', 'approved', 'rejected'
     */
    public Map<String, Integer> getChecklistSummary(Id applicationId) {
        Map<String, Integer> summary = new Map<String, Integer>{
            'total' => 0, 'pending' => 0, 'submitted' => 0,
            'approved' => 0, 'rejected' => 0, 'waived' => 0
        };
        for (AggregateResult ar : [
            SELECT Status__c status, COUNT(Id) cnt
            FROM Document_Checklist__c
            WHERE Loan_Application__c = :applicationId
            WITH USER_MODE
            GROUP BY Status__c
        ]) {
            String status = ((String) ar.get('status')).toLowerCase();
            Integer cnt = (Integer) ar.get('cnt');
            summary.put('total', summary.get('total') + cnt);
            if (summary.containsKey(status)) {
                summary.put(status, cnt);
            }
        }
        return summary;
    }

    // --- Private helpers ---

    private List<String> resolveRequiredDocuments(Loan_Product_Master__c product) {
        if (product.Product_Rules__r != null && !product.Product_Rules__r.isEmpty()) {
            Product_Rules__c rules = product.Product_Rules__r[0];
            if (String.isNotBlank(rules.Required_Documents__c)) {
                List<String> docs = LOSUtils.splitCsv(rules.Required_Documents__c);
                if (!docs.isEmpty()) {
                    return docs;
                }
            }
        }
        String workflowType = product.Workflow_Type__c ?? LOSConstants.WF_PERSONAL;
        return DEFAULT_DOCS_BY_WORKFLOW.get(workflowType)
            ?? DEFAULT_DOCS_BY_WORKFLOW.get(LOSConstants.WF_PERSONAL);
    }
}
