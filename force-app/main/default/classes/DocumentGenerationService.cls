/**
 * @description Lightweight merge-field document generator. Resolves a template from
 *              LOS_Document_Template__mdt (active version) and substitutes {{field}}
 *              tokens with application/offer values. Backs the sanction-letter VF PDF and
 *              any future e-sign payloads.
 *
 * @flow-candidate
 * @flow-type   Autolaunched Flow + Apex (PDF render)
 * @flow-action DocumentGenerationService.renderForApplication
 * @author      LOS Team
 */
public with sharing class DocumentGenerationService {

    /**
     * @description Renders a merged document body for an application + template type.
     */
    public static String renderForApplication(Id applicationId, String templateType) {
        Loan_Application__c app = [
            SELECT Id, Name, Sanction_Amount__c, Sanction_Tenure_Months__c, Interest_Rate__c,
                   EMI_Amount__c, Sanction_Date__c, Primary_Applicant__r.Name,
                   Loan_Product__r.Name
            FROM Loan_Application__c
            WHERE Id = :applicationId
            WITH USER_MODE
            LIMIT 1
        ];

        String body = resolveTemplate(templateType);
        Map<String, String> tokens = new Map<String, String>{
            'applicantName' => app.Primary_Applicant__r != null ? app.Primary_Applicant__r.Name : '',
            'productName'   => app.Loan_Product__r != null ? app.Loan_Product__r.Name : '',
            'applicationNo' => app.Name,
            'sanctionAmount'=> string.valueOf(app.Sanction_Amount__c),
            'tenure'        => string.valueOf(app.Sanction_Tenure_Months__c),
            'rate'          => string.valueOf(app.Interest_Rate__c),
            'emi'           => string.valueOf(app.EMI_Amount__c),
            'sanctionDate'  => app.Sanction_Date__c == null ? '' : app.Sanction_Date__c.format()
        };
        for (String key : tokens.keySet()) {
            body = body.replace('{{' + key + '}}', tokens.get(key) == null ? '' : tokens.get(key));
        }
        return body;
    }

    private static String resolveTemplate(String templateType) {
        List<LOS_Document_Template__mdt> templates = [
            SELECT Body__c
            FROM LOS_Document_Template__mdt
            WHERE Template_Type__c = :templateType AND Active__c = true
            LIMIT 1
        ];
        if (!templates.isEmpty() && String.isNotBlank(templates[0].Body__c)) {
            return templates[0].Body__c;
        }
        return defaultSanctionLetter();
    }

    private static String defaultSanctionLetter() {
        return
            'Dear {{applicantName}},\n\n' +
            'We are pleased to sanction your {{productName}} (Application {{applicationNo}}).\n\n' +
            'Sanctioned Amount: {{sanctionAmount}}\n' +
            'Tenure (months): {{tenure}}\n' +
            'Interest Rate: {{rate}}%\n' +
            'EMI: {{emi}}\n' +
            'Sanction Date: {{sanctionDate}}\n\n' +
            'This offer is subject to the terms and conditions of the loan agreement.\n\n' +
            'Sincerely,\nLoan Origination Team';
    }
}
