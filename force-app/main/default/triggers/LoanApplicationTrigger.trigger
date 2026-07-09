/**
 * @description Single trigger per object. All logic is delegated to the handler
 *              via the TriggerHandler framework.
 */
trigger LoanApplicationTrigger on Loan_Application__c (
    before insert, before update, after insert, after update
) {
    new LoanApplicationTriggerHandler().run();
}
