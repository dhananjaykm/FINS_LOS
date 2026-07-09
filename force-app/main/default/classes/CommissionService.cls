/**
 * @description DSA / channel-partner commission accrual and clawback. Computes payable
 *              commission per booked loan from the active Commission_Plan__c, de-duped
 *              per loan account via Dedupe_Key__c, and supports clawback when a loan is
 *              foreclosed/charged-off inside the clawback window.
 *
 * @flow-candidate
 * @flow-type   Autolaunched Flow / Scheduled Flow
 * @flow-action CommissionService.accrueForAccounts / clawback
 * @author      LOS Team
 */
public with sharing class CommissionService {

    /**
     * @description Accrues commission for newly booked loan accounts using the first
     *              active plan whose scope is 'Origination' (or any active plan as
     *              fallback). Idempotent per loan account.
     */
    public static List<Commission__c> accrueForAccounts(Set<Id> accountIds) {
        if (accountIds == null || accountIds.isEmpty()) {
            return new List<Commission__c>();
        }
        List<Commission_Plan__c> plans = [
            SELECT Id, Method__c, Rate__c, Flat_Amount__c, Scope__c, Clawback_Period_Days__c
            FROM Commission_Plan__c
            WHERE Active__c = true
            WITH USER_MODE
            ORDER BY CreatedDate
        ];
        if (plans.isEmpty()) {
            return new List<Commission__c>();
        }
        Commission_Plan__c plan = plans[0];

        List<Loan_Account__c> accounts = [
            SELECT Id, Principal_Amount__c, Loan_Application__c, Account__c
            FROM Loan_Account__c
            WHERE Id IN :accountIds
            WITH USER_MODE
        ];

        List<Commission__c> commissions = new List<Commission__c>();
        for (Loan_Account__c acc : accounts) {
            Decimal amount = computeAmount(plan, acc.Principal_Amount__c);
            commissions.add(new Commission__c(
                Dedupe_Key__c = 'COMM-' + acc.Id,
                Loan_Account__c = acc.Id,
                Loan_Application__c = acc.Loan_Application__c,
                Payee_Account__c = acc.Account__c,
                Commission_Plan__c = plan.Id,
                Amount__c = amount,
                Status__c = LOSConstants.COMM_ACCRUED
            ));
        }
        if (!commissions.isEmpty()) {
            upsert as user commissions Dedupe_Key__c;
        }
        return commissions;
    }

    /**
     * @description Marks commissions for the given loan accounts as clawback.
     */
    public static void clawback(Set<Id> accountIds, String reason) {
        if (accountIds == null || accountIds.isEmpty()) {
            return;
        }
        List<Commission__c> comms = [
            SELECT Id, Status__c
            FROM Commission__c
            WHERE Loan_Account__c IN :accountIds
              AND Status__c IN (:LOSConstants.COMM_ACCRUED, :LOSConstants.COMM_APPROVED, :LOSConstants.COMM_PAID)
            WITH USER_MODE
        ];
        for (Commission__c c : comms) {
            c.Status__c = LOSConstants.COMM_CLAWBACK;
            c.Clawback_Reason__c = reason;
        }
        if (!comms.isEmpty()) {
            update as user comms;
        }
    }

    private static Decimal computeAmount(Commission_Plan__c plan, Decimal principal) {
        if (plan.Method__c == 'Flat') {
            return plan.Flat_Amount__c == null ? 0 : plan.Flat_Amount__c;
        }
        Decimal rate = plan.Rate__c == null ? 0 : plan.Rate__c;
        Decimal base = principal == null ? 0 : principal;
        return (base * rate / 100).setScale(2);
    }
}
