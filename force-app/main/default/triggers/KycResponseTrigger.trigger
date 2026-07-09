/**
 * @description Subscriber for KYC callback platform events.
 */
trigger KycResponseTrigger on KYC_Response__e (after insert) {
    LoanEventSubscriber.handleKyc(Trigger.new);
}
