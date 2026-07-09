/**
 * @description Async credit-bureau pull. Records an Integration_Log__c (idempotency
 *              ledger) and publishes a Bureau_Response__e the subscriber trigger applies
 *              back to the applicant/application. Designed for Queueable + future callout.
 *
 * @flow-candidate
 * @flow-type   Autolaunched Flow + Platform Event
 * @flow-notes  Outbound callouts cannot run from flow; kept in a Queueable.
 * @author      LOS Team
 */
public with sharing class BureauPullQueueable implements Queueable {

    private Id applicationId;
    private Id applicantId;

    public BureauPullQueueable(Id applicationId, Id applicantId) {
        this.applicationId = applicationId;
        this.applicantId = applicantId;
    }

    public void execute(QueueableContext ctx) {
        String key = 'BUREAU-' + applicationId + '-' + applicantId;
        if (IntegrationLogService.isAlreadyProcessed(key)) {
            return;
        }
        // Placeholder for the real HTTP callout to the bureau.
        Integer simulatedScore = 700 + Math.mod(Math.abs(String.valueOf(applicantId).hashCode()), 150);

        IntegrationLogService.log(key, 'CreditBureau', 'Outbound',
            LOSConstants.INTEG_SUCCESS, applicationId, '{"applicantId":"' + applicantId + '"}',
            '{"score":' + simulatedScore + '}', null);

        EventBus.publish(new Bureau_Response__e(
            Application_Id__c = applicationId,
            Applicant_Id__c = applicantId,
            Score__c = simulatedScore,
            Status__c = LOSConstants.INTEG_SUCCESS,
            Idempotency_Key__c = key
        ));
    }
}
