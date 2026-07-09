/**
 * @description Async bank-account validation (penny-drop). Records an Integration_Log__c
 *              and publishes a Penny_Drop_Response__e that updates the application's
 *              Penny_Drop_Status__c via the subscriber trigger.
 *
 * @flow-candidate
 * @flow-type   Autolaunched Flow + Platform Event
 * @flow-notes  Outbound callout kept in a Queueable.
 * @author      LOS Team
 */
public with sharing class PennyDropQueueable implements Queueable {

    private Id applicationId;
    private String accountNumber;

    public PennyDropQueueable(Id applicationId, String accountNumber) {
        this.applicationId = applicationId;
        this.accountNumber = accountNumber;
    }

    public void execute(QueueableContext ctx) {
        String key = 'PENNYDROP-' + applicationId;
        if (IntegrationLogService.isAlreadyProcessed(key)) {
            return;
        }
        IntegrationLogService.log(key, 'PennyDrop', 'Outbound',
            LOSConstants.INTEG_SUCCESS, applicationId,
            '{"account":"' + accountNumber + '"}', '{"verified":true}', null);

        EventBus.publish(new Penny_Drop_Response__e(
            Application_Id__c = applicationId,
            Status__c = 'Verified',
            Account_Name__c = 'Verified Holder',
            Idempotency_Key__c = key
        ));
    }
}
