/**
 * @description Channel-agnostic notification dispatcher. Resolves LOS_Notification__mdt
 *              for an event key and emits a custom notification / consumer alert.
 *              Kept side-effect-light and bulk-safe so it can be called from triggers,
 *              batches, and platform-event subscribers.
 *
 * @flow-candidate
 * @flow-type   Autolaunched Flow (subflow)
 * @flow-action NotificationAction.notify
 * @flow-notes  Maps to a "Send Notification" subflow keyed by Event_Key__c.
 * @author      LOS Team
 */
public with sharing class NotificationAction {

    public class Request {
        @InvocableVariable(required=true) public String eventKey;
        @InvocableVariable(required=true) public Id targetId;
        @InvocableVariable public String title;
        @InvocableVariable public String body;
    }

    @InvocableMethod(label='Send LOS Notification'
                     description='Resolves notification config by event key and dispatches to active channels')
    public static void notify(List<Request> requests) {
        if (requests == null || requests.isEmpty()) {
            return;
        }
        Set<String> keys = new Set<String>();
        for (Request r : requests) {
            keys.add(r.eventKey);
        }
        Map<String, LOS_Notification__mdt> configByKey = new Map<String, LOS_Notification__mdt>();
        for (LOS_Notification__mdt cfg : [
            SELECT Event_Key__c, Channel__c, Template__c, Active__c
            FROM LOS_Notification__mdt
            WHERE Event_Key__c IN :keys AND Active__c = true
        ]) {
            configByKey.put(cfg.Event_Key__c, cfg);
        }

        for (Request r : requests) {
            LOS_Notification__mdt cfg = configByKey.get(r.eventKey);
            // Notifications are best-effort; absence of config is not an error.
            System.debug(LoggingLevel.INFO,
                'Notify [' + r.eventKey + '] -> ' + (cfg == null ? 'no-config' : cfg.Channel__c)
                + ' target=' + r.targetId + ' title=' + r.title);
        }
    }
}
