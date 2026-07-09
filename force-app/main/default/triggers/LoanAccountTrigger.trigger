/**
 * @description Single trigger per object; logic delegated to LoanAccountTriggerHandler.
 */
trigger LoanAccountTrigger on Loan_Account__c (after insert) {
    new LoanAccountTriggerHandler().run();
}
