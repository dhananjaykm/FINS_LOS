/**
 * @description Visualforce controller for the sanction-letter PDF. Reads the application
 *              id from the page and exposes the merged document body for rendering.
 * @author      LOS Team
 */
public with sharing class LoanSanctionLetterController {

    public String documentBody { get; private set; }

    public LoanSanctionLetterController() {
        Id applicationId = ApexPages.currentPage() != null
            ? (Id) ApexPages.currentPage().getParameters().get('id')
            : null;
        if (applicationId != null) {
            documentBody = DocumentGenerationService.renderForApplication(applicationId, 'Sanction Letter');
        } else {
            documentBody = '';
        }
    }
}
