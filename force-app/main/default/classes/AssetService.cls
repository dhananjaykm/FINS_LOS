/**
 * @description Creates and links standard Asset records to booked loans (the financed
 *              product / collateral as a serviceable asset on the customer Account).
 *              Idempotent: skips loan accounts that already have an Asset linked.
 *
 * @flow-candidate
 * @flow-type   Autolaunched Flow
 * @flow-object Asset
 * @flow-action AssetService.createForAccounts
 * @author      LOS Team
 */
public with sharing class AssetService {

    /**
     * @description Creates an Asset per loan account (if missing) and back-links it.
     */
    public static List<Asset> createForAccounts(Set<Id> accountIds) {
        if (accountIds == null || accountIds.isEmpty()) {
            return new List<Asset>();
        }
        List<Loan_Account__c> accounts = [
            SELECT Id, Name, Account__c, Asset__c, Principal_Amount__c,
                   Loan_Product__r.Name
            FROM Loan_Account__c
            WHERE Id IN :accountIds AND Asset__c = null AND Account__c != null
            WITH USER_MODE
        ];
        if (accounts.isEmpty()) {
            return new List<Asset>();
        }

        List<Asset> assets = new List<Asset>();
        for (Loan_Account__c acc : accounts) {
            assets.add(new Asset(
                Name = (acc.Loan_Product__r != null ? acc.Loan_Product__r.Name : 'Loan') + ' - ' + acc.Name,
                AccountId = acc.Account__c,
                Status = 'Active',
                Price = acc.Principal_Amount__c,
                PurchaseDate = Date.today()
            ));
        }
        insert as user assets;

        List<Loan_Account__c> backlinks = new List<Loan_Account__c>();
        for (Integer i = 0; i < accounts.size(); i++) {
            backlinks.add(new Loan_Account__c(Id = accounts[i].Id, Asset__c = assets[i].Id));
        }
        update as user backlinks;
        return assets;
    }
}
