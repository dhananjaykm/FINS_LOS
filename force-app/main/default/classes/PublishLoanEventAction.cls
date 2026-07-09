/**
 * @description Invocable + Apex façade for publishing loan lifecycle platform events
 *              (Loan_Stage_Changed__e). Decouples origination automation from
 *              downstream subscribers (notifications, analytics, external sync).
 *
 * @flow-candidate
 * @flow-type   Autolaunched Flow / Platform Event
 * @flow-action PublishLoanEventAction.publish
 * @flow-notes  A record-triggered flow on Loan_Application__c could publish this event
 *              directly via a Create Records element; kept invocable for parity.
 * @author      LOS Team
 */
public with sharing class PublishLoanEventAction {

    public class StageChange {
        @InvocableVariable(required=true) public Id applicationId;
        @InvocableVariable public String oldStage;
        @InvocableVariable public String newStage;
        @InvocableVariable public String newStatus;
    }

    @InvocableMethod(label='Publish Loan Stage Changed Event'
                     description='Publishes a Loan_Stage_Changed__e platform event for each input')
    public static void publishStageChanges(List<StageChange> changes) {
        List<Loan_Stage_Changed__e> events = new List<Loan_Stage_Changed__e>();
        for (StageChange c : changes) {
            events.add(new Loan_Stage_Changed__e(
                Application_Id__c = c.applicationId,
                Old_Stage__c = c.oldStage,
                New_Stage__c = c.newStage,
                New_Status__c = c.newStatus,
                Changed_By__c = UserInfo.getUserId()
            ));
        }
        publish(events);
    }

    /**
     * @description Bulk publish helper used by trigger orchestration.
     */
    public static void publish(List<Loan_Stage_Changed__e> events) {
        if (events == null || events.isEmpty()) {
            return;
        }
        List<Database.SaveResult> results = EventBus.publish(events);
        for (Database.SaveResult sr : results) {
            if (!sr.isSuccess()) {
                for (Database.Error err : sr.getErrors()) {
                    System.debug(LoggingLevel.ERROR, 'Stage event publish failed: ' + err.getMessage());
                }
            }
        }
    }
}
