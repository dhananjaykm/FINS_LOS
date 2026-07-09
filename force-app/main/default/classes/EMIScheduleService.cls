/**
 * @description Builds and maintains the amortisation schedule (EMI_Schedule__c) for
 *              booked loan accounts. Generation is idempotent per account (skips
 *              accounts that already have a schedule) and fully bulkified.
 *
 * @flow-candidate
 * @flow-type   Autolaunched Flow
 * @flow-object EMI_Schedule__c
 * @flow-action EMIScheduleService.generateForAccounts
 * @flow-notes  Triggered when a Loan_Account__c is activated/disbursed.
 * @author      LOS Team
 */
public with sharing class EMIScheduleService {

    /**
     * @description Generates schedules for the given loan accounts that do not yet
     *              have any installments. Returns the inserted rows.
     */
    public static List<EMI_Schedule__c> generateForAccounts(Set<Id> accountIds) {
        if (accountIds == null || accountIds.isEmpty()) {
            return new List<EMI_Schedule__c>();
        }
        Set<Id> withSchedule = new Set<Id>();
        for (AggregateResult ar : [
            SELECT Loan_Account__c acc
            FROM EMI_Schedule__c
            WHERE Loan_Account__c IN :accountIds
            WITH USER_MODE
            GROUP BY Loan_Account__c
        ]) {
            withSchedule.add((Id) ar.get('acc'));
        }

        List<Loan_Account__c> accounts = [
            SELECT Id, Principal_Amount__c, Interest_Rate__c, Tenure_Months__c,
                   Disbursement_Date__c, Next_EMI_Date__c, EMI_Amount__c
            FROM Loan_Account__c
            WHERE Id IN :accountIds
            WITH USER_MODE
        ];

        List<EMI_Schedule__c> toInsert = new List<EMI_Schedule__c>();
        for (Loan_Account__c acc : accounts) {
            if (withSchedule.contains(acc.Id)) {
                continue;
            }
            toInsert.addAll(buildRows(acc));
        }
        if (!toInsert.isEmpty()) {
            insert as user toInsert;
        }
        return toInsert;
    }

    /**
     * @description Pure builder – returns (unsaved) schedule rows for one account.
     */
    public static List<EMI_Schedule__c> buildRows(Loan_Account__c acc) {
        List<EMI_Schedule__c> rows = new List<EMI_Schedule__c>();
        Integer tenure = acc.Tenure_Months__c == null ? 0 : Integer.valueOf(acc.Tenure_Months__c);
        if (tenure <= 0 || acc.Principal_Amount__c == null || acc.Principal_Amount__c <= 0) {
            return rows;
        }
        Decimal principal = acc.Principal_Amount__c;
        Decimal annualRate = acc.Interest_Rate__c == null ? 0 : acc.Interest_Rate__c;
        Decimal monthlyRate = (annualRate / 100) / 12;
        Decimal emi = acc.EMI_Amount__c != null && acc.EMI_Amount__c > 0
            ? acc.EMI_Amount__c
            : EMICalculator.calculateEMI(principal, annualRate, tenure);

        Date firstDue = acc.Next_EMI_Date__c != null
            ? acc.Next_EMI_Date__c
            : (acc.Disbursement_Date__c != null ? acc.Disbursement_Date__c.addMonths(1) : Date.today().addMonths(1));

        Decimal balance = principal;
        for (Integer i = 1; i <= tenure; i++) {
            Decimal interest = (balance * monthlyRate).setScale(2);
            Decimal principalComp = (emi - interest).setScale(2);
            if (i == tenure || principalComp > balance) {
                // settle remaining balance on the final/last affordable installment
                principalComp = balance.setScale(2);
                emi = (principalComp + interest).setScale(2);
            }
            Decimal closing = (balance - principalComp).setScale(2);
            rows.add(new EMI_Schedule__c(
                Loan_Account__c = acc.Id,
                Installment_Number__c = i,
                Due_Date__c = firstDue.addMonths(i - 1),
                EMI_Amount__c = emi,
                Principal_Component__c = principalComp,
                Interest_Component__c = interest,
                Opening_Balance__c = balance,
                Closing_Balance__c = closing < 0 ? 0 : closing,
                Status__c = LOSConstants.EMI_PENDING,
                DPD__c = 0,
                Late_Fee__c = 0,
                Paid_Amount__c = 0
            ));
            balance = closing;
            if (balance <= 0) {
                break;
            }
        }
        return rows;
    }
}
