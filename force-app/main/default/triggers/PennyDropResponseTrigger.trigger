/**
 * @description Subscriber for penny-drop (bank validation) callback platform events.
 */
trigger PennyDropResponseTrigger on Penny_Drop_Response__e (after insert) {
    LoanEventSubscriber.handlePennyDrop(Trigger.new);
}
