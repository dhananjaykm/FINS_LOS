/**
 * @description Single trigger per object. All logic is delegated to the handler
 *              via the TriggerHandler framework.
 */
trigger LOSApplicantTrigger on LOS_Applicant__c (before insert, before update) {
    new LOSApplicantTriggerHandler().run();
}
