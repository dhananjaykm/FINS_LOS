/**
 * @description Expires sanction offers past their expiry date and raises "offer expiring"
 *              consumer alerts for offers lapsing within the next 5 days.
 *
 * @flow-candidate
 * @flow-type   Scheduled Flow
 * @flow-object Loan_Offer__c
 * @author      LOS Team
 */
public with sharing class OfferExpiryBatch implements Database.Batchable<SObject>, Database.Stateful {

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, Offer_Status__c, Offer_Expiry_Date__c, Loan_Application__c,
                   Loan_Application__r.Account__c
            FROM Loan_Offer__c
            WHERE Offer_Status__c = :LOSConstants.OFFER_ISSUED
              AND Offer_Expiry_Date__c != null
              AND Offer_Expiry_Date__c <= :Date.today().addDays(5)
            WITH USER_MODE
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Loan_Offer__c> scope) {
        List<Loan_Offer__c> toExpire = new List<Loan_Offer__c>();
        List<ConsumerAlertService.AlertDraft> alerts = new List<ConsumerAlertService.AlertDraft>();

        for (Loan_Offer__c offer : scope) {
            if (offer.Offer_Expiry_Date__c < Date.today()) {
                toExpire.add(new Loan_Offer__c(Id = offer.Id, Offer_Status__c = LOSConstants.OFFER_EXPIRED));
            } else {
                ConsumerAlertService.AlertDraft a = new ConsumerAlertService.AlertDraft();
                a.accountId = offer.Loan_Application__r != null ? offer.Loan_Application__r.Account__c : null;
                a.loanApplicationId = offer.Loan_Application__c;
                a.alertType = LOSConstants.ALERT_OFFER_EXPIRING;
                a.severity = LOSConstants.SEVERITY_WARNING;
                a.title = 'Loan Offer Expiring Soon';
                a.message = 'Your sanction offer expires on ' + offer.Offer_Expiry_Date__c.format() + '. Accept it to proceed.';
                a.effectiveDate = Date.today();
                a.expiryDate = offer.Offer_Expiry_Date__c;
                alerts.add(a);
            }
        }
        if (!toExpire.isEmpty()) {
            update as user toExpire;
        }
        if (!alerts.isEmpty()) {
            ConsumerAlertService.upsertAlerts(alerts);
        }
    }

    public void finish(Database.BatchableContext bc) {}
}
