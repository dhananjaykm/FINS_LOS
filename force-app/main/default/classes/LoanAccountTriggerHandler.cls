/**
 * @description Trigger handler for Loan_Account__c. On booking (after insert) it
 *              generates the amortisation schedule, creates the serviceable Asset, and
 *              accrues channel commission. All work is bulkified and delegated to
 *              dedicated services so the trigger stays thin and Flow-convertible.
 *
 * @flow-candidate
 * @flow-type   Record-Triggered Flow (after save)
 * @flow-object Loan_Account__c
 * @flow-action EMIScheduleService / AssetService / CommissionService
 * @author      LOS Team
 */
public with sharing class LoanAccountTriggerHandler extends TriggerHandler {

    private List<Loan_Account__c> newList;

    public LoanAccountTriggerHandler() {
        this.newList = (List<Loan_Account__c>) Trigger.new;
    }

    protected override void afterInsert() {
        Set<Id> accountIds = new Set<Id>();
        for (Loan_Account__c acc : this.newList) {
            if (acc.Account_Status__c == LOSConstants.ACCOUNT_ACTIVE) {
                accountIds.add(acc.Id);
            }
        }
        if (accountIds.isEmpty()) {
            return;
        }
        EMIScheduleService.generateForAccounts(accountIds);
        AssetService.createForAccounts(accountIds);
        CommissionService.accrueForAccounts(accountIds);
    }
}
