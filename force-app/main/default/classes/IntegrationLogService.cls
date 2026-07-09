/**
 * @description Idempotency + retry ledger helper for async integrations and batch
 *              error capture. Every outbound call / inbound callback / batch failure
 *              is recorded against an Integration_Log__c keyed by an idempotency key,
 *              enabling safe replay (no double processing) and retry-with-backoff.
 * @author      LOS Team
 */
public with sharing class IntegrationLogService {

    /**
     * @description Returns true when a successful log already exists for the key,
     *              so callers can short-circuit duplicate processing.
     */
    public static Boolean isAlreadyProcessed(String idempotencyKey) {
        if (String.isBlank(idempotencyKey)) {
            return false;
        }
        return [
            SELECT COUNT()
            FROM Integration_Log__c
            WHERE Idempotency_Key__c = :idempotencyKey
              AND Status__c = :LOSConstants.INTEG_SUCCESS
            WITH USER_MODE
        ] > 0;
    }

    /**
     * @description Upserts a log entry by idempotency key.
     */
    public static Integration_Log__c log(
        String idempotencyKey, String integrationType, String direction,
        String status, Id applicationId, String request, String response, String error
    ) {
        Integration_Log__c logRec = new Integration_Log__c(
            Idempotency_Key__c = idempotencyKey,
            Integration_Type__c = integrationType,
            Direction__c = direction,
            Status__c = status,
            Loan_Application__c = applicationId,
            Request_Payload__c = truncate(request, 32000),
            Response_Payload__c = truncate(response, 32000),
            Error_Message__c = truncate(error, 2000),
            Last_Attempt__c = System.now()
        );
        if (String.isNotBlank(idempotencyKey)) {
            upsert as user logRec Idempotency_Key__c;
        } else {
            insert as user logRec;
        }
        return logRec;
    }

    private static String truncate(String value, Integer max) {
        if (value == null) {
            return null;
        }
        return value.length() > max ? value.substring(0, max) : value;
    }
}
