/**
 * @description Subscriber for credit-bureau callback platform events.
 */
trigger BureauResponseTrigger on Bureau_Response__e (after insert) {
    LoanEventSubscriber.handleBureau(Trigger.new);
}
