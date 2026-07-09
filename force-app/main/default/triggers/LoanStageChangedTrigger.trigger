/**
 * @description Subscriber for loan stage-change platform events (notification fan-out).
 */
trigger LoanStageChangedTrigger on Loan_Stage_Changed__e (after insert) {
    LoanEventSubscriber.handleStageChanged(Trigger.new);
}
