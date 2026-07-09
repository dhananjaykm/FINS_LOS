// ───────────────────────────────────────────────────────────────────────────
// Seed script (servicing layer): books loan accounts from sanctioned/disbursed
// applications and populates the downstream servicing + relationship model:
//   Accounts/Contacts, Loan_Account__c (-> EMI_Schedule__c, Asset, Commission__c
//   via trigger), Loan_Repayment__c, Loan_Party__c, Party_Liability__c,
//   Collateral__c (+ valuation + charge), Insurance_Policy__c, Lending_Group__c +
//   Group_Member__c, Merchant_Store__c, Cases (dispute/service/complaint) and
//   Consumer_Alert__c.
// Idempotent: exits early if loan accounts already exist; consumer alerts are
// de-duped on Dedupe_Key__c.
// ───────────────────────────────────────────────────────────────────────────

Id uid = UserInfo.getUserId();

if ([SELECT COUNT() FROM Loan_Account__c] > 0) {
    System.debug('SERVICING SEED SKIPPED — loan accounts already present.');
    return;
}

// ---- 0. Commission plan (Name is a Text field) -----------------------------
Commission_Plan__c plan;
List<Commission_Plan__c> plans = [SELECT Id FROM Commission_Plan__c WHERE Name = 'DSA Standard Plan' LIMIT 1];
if (plans.isEmpty()) {
    plan = new Commission_Plan__c(Name='DSA Standard Plan', Scope__c='Channel',
        Method__c='Percent of Disbursed', Rate__c=1.5, Payout_Schedule__c='Monthly',
        Clawback_Period_Days__c=180, Active__c=true);
    insert plan;
} else {
    plan = plans[0];
}

// ---- 1. Sanctioned / disbursed applications to book ------------------------
List<Loan_Application__c> booked = [
    SELECT Id, Name, Primary_Applicant__c, Primary_Applicant__r.Name,
           Primary_Applicant__r.Mobile__c, Primary_Applicant__r.Email__c,
           Loan_Product__c, Loan_Product__r.Major_Category__c,
           Sanction_Amount__c, Interest_Rate__c, EMI_Amount__c,
           Sanction_Tenure_Months__c, Disbursement_Date__c, Application_Status__c
    FROM Loan_Application__c
    WHERE Sanction_Amount__c != null
    ORDER BY CreatedDate
    LIMIT 20
];

// ---- 2. Borrower Accounts + Contacts ---------------------------------------
Map<Id, Account> acctByApp = new Map<Id, Account>();
List<Account> accts = new List<Account>();
for (Loan_Application__c a : booked) {
    Account ac = new Account(Name = a.Primary_Applicant__r.Name + ' (Borrower)');
    accts.add(ac);
    acctByApp.put(a.Id, ac);
}
insert accts;

List<Contact> conts = new List<Contact>();
Map<Id, Contact> contByApp = new Map<Id, Contact>();
for (Loan_Application__c a : booked) {
    String nm = a.Primary_Applicant__r.Name;
    String last = nm.contains(' ') ? nm.substringAfterLast(' ') : nm;
    String first = nm.contains(' ') ? nm.substringBeforeLast(' ') : '.';
    Contact c = new Contact(FirstName=first, LastName=last, AccountId=acctByApp.get(a.Id).Id,
        Phone=a.Primary_Applicant__r.Mobile__c, Email=a.Primary_Applicant__r.Email__c);
    conts.add(c);
    contByApp.put(a.Id, c);
}
insert conts;

// ---- 3. Loan accounts (trigger -> EMI schedule, Asset, Commission) ---------
List<Loan_Account__c> laccts = new List<Loan_Account__c>();
Map<Integer, Id> idxToApp = new Map<Integer, Id>();
Integer idx = 0;
for (Loan_Application__c a : booked) {
    Integer tenure = a.Sanction_Tenure_Months__c == null ? 60 : (Integer) a.Sanction_Tenure_Months__c;
    Date disb = a.Disbursement_Date__c != null ? a.Disbursement_Date__c : Date.today().addDays(-Math.mod(idx*5, 120) - 30);
    Boolean overdue = Math.mod(idx, 4) == 0;            // make some accounts delinquent
    Date nextEmi = overdue ? Date.today().addDays(-15) : Date.today().addDays(10);
    laccts.add(new Loan_Account__c(
        Loan_Application__c = a.Id,
        Account__c          = acctByApp.get(a.Id).Id,
        Loan_Product__c     = a.Loan_Product__c,
        Principal_Amount__c = a.Sanction_Amount__c,
        Outstanding_Balance__c = (a.Sanction_Amount__c * 0.85).setScale(2),
        Interest_Rate__c    = a.Interest_Rate__c,
        EMI_Amount__c       = a.EMI_Amount__c,
        Tenure_Months__c    = tenure,
        Disbursement_Date__c= disb,
        EMI_Due_Date__c     = nextEmi,
        Next_EMI_Date__c    = nextEmi,
        Maturity_Date__c    = disb.addMonths(tenure),
        Account_Status__c   = 'Active',
        NACH_Registered__c  = Math.mod(idx,3) != 0,
        Overdue_Amount__c   = overdue ? a.EMI_Amount__c : 0
    ));
    idxToApp.put(idx, a.Id);
    idx++;
}
insert laccts;

// ---- 4. Repayments for the first 2 installments of each account ------------
List<EMI_Schedule__c> emis = [
    SELECT Id, Loan_Account__c, Installment_Number__c, EMI_Amount__c,
           Principal_Component__c, Interest_Component__c, Status__c
    FROM EMI_Schedule__c
    WHERE Loan_Account__c IN :laccts AND Installment_Number__c <= 2
    ORDER BY Loan_Account__c, Installment_Number__c
];
List<Loan_Repayment__c> repays = new List<Loan_Repayment__c>();
List<EMI_Schedule__c> emiUpdates = new List<EMI_Schedule__c>();
for (EMI_Schedule__c e : emis) {
    repays.add(new Loan_Repayment__c(
        Loan_Account__c   = e.Loan_Account__c,
        EMI_Schedule__c   = e.Id,
        Transaction_Type__c = 'EMI Payment',
        Amount__c         = e.EMI_Amount__c,
        Principal_Component__c = e.Principal_Component__c,
        Interest_Component__c  = e.Interest_Component__c,
        Transaction_Date__c = Date.today().addDays(-(Integer)(e.Installment_Number__c) * 10),
        Mode__c           = 'NACH',
        Status__c         = 'Posted',
        Reference_Number__c = 'RCPT-' + e.Id,
        Idempotency_Key__c = 'SEEDPAY-' + e.Id
    ));
    e.Status__c = 'Paid';
    e.Paid_Amount__c = e.EMI_Amount__c;
    e.Paid_Date__c = Date.today();
    emiUpdates.add(e);
}
if (!repays.isEmpty()) insert repays;
if (!emiUpdates.isEmpty()) update emiUpdates;

// ---- 5. Additional parties (co-borrower / guarantor) ----------------------
List<LOS_Applicant__c> spareApplicants = [
    SELECT Id FROM LOS_Applicant__c
    WHERE Id NOT IN (SELECT Primary_Applicant__c FROM Loan_Application__c WHERE Primary_Applicant__c != null)
    LIMIT 40
];
List<Loan_Party__c> parties = new List<Loan_Party__c>();
Integer sp = 0;
for (Loan_Application__c a : booked) {
    // primary borrower row
    parties.add(new Loan_Party__c(Loan_Application__c=a.Id, Applicant__c=a.Primary_Applicant__c,
        Party_Account__c=acctByApp.get(a.Id).Id, Party_Contact__c=contByApp.get(a.Id).Id,
        Role__c='Primary Borrower', Is_Primary__c=true, Ownership_Share__c=60,
        Liability_Share__c=60, Income_Considered__c=true));
    if (sp < spareApplicants.size()) {
        parties.add(new Loan_Party__c(Loan_Application__c=a.Id, Applicant__c=spareApplicants[sp++].Id,
            Role__c='Co-Borrower', Is_Primary__c=false, Ownership_Share__c=40,
            Liability_Share__c=40, Income_Considered__c=true));
    }
    if (sp < spareApplicants.size() && Math.mod(sp,2)==0) {
        parties.add(new Loan_Party__c(Loan_Application__c=a.Id, Applicant__c=spareApplicants[sp++].Id,
            Role__c='Guarantor', Is_Primary__c=false, Ownership_Share__c=0,
            Liability_Share__c=0, Income_Considered__c=false));
    }
}
if (!parties.isEmpty()) insert parties;

// ---- 6. Party liabilities --------------------------------------------------
List<String> liabTypes = new List<String>{'Term Loan','Credit Card','Overdraft','BNPL'};
List<Party_Liability__c> liabs = new List<Party_Liability__c>();
Integer li = 0;
for (Loan_Application__c a : booked) {
    liabs.add(new Party_Liability__c(Applicant__c=a.Primary_Applicant__c,
        Liability_Type__c=liabTypes[Math.mod(li,4)], Lender__c='Bank '+Math.mod(li,5),
        Outstanding_Amount__c=50000 + Math.mod(li*13000,400000),
        EMI_Amount__c=2000 + Math.mod(li*900,18000),
        Remaining_Tenure_Months__c=6 + Math.mod(li*5,48), Is_Closed__c=false));
    li++;
}
if (!liabs.isEmpty()) insert liabs;

// ---- 7. Collateral (+ valuation + charge) for secured products ------------
Map<String,String> collTypeByCat = new Map<String,String>{
    'Home Loans'=>'Residential Property', 'Auto Loans'=>'Vehicle',
    'Agriculture Loans'=>'Gold', 'Commercial Loans'=>'Commercial Property'};
List<Collateral__c> colls = new List<Collateral__c>();
Map<Integer,Id> collIdxApp = new Map<Integer,Id>();
Integer ci = 0;
for (Loan_Application__c a : booked) {
    String ct = collTypeByCat.get(a.Loan_Product__r.Major_Category__c);
    if (ct == null) continue;
    Decimal mv = (a.Sanction_Amount__c * 1.4).setScale(0);
    Collateral__c col = new Collateral__c(
        Name = ct + ' - ' + a.Name,
        Loan_Application__c = a.Id, Collateral_Type__c = ct,
        Market_Value__c = mv, Distress_Value__c = (mv*0.8).setScale(0),
        Ownership_Type__c = 'Self', LTV_Percentage__c = 70,
        Valuation_Date__c = Date.today().addDays(-30), Valuation_Agency__c = 'ValuPro Services',
        Charge_Type__c = (ct=='Gold' ? 'Pledge' : (ct=='Vehicle' ? 'Hypothecation' : 'Mortgage')),
        Charge_Status__c = 'Created', Encumbrance_Amount__c = a.Sanction_Amount__c,
        Verified__c = true);
    if (ct == 'Gold') { col.Gold_Weight_Grams__c = 50 + Math.mod(ci*7,200); col.Gold_Purity_Karats__c = 22; }
    if (ct == 'Vehicle') { col.Vehicle_Registration__c = 'MH'+String.valueOf(Math.mod(ci,12)+1).leftPad(2,'0')+'AB'+(1000+ci); }
    colls.add(col);
    collIdxApp.put(ci, a.Id);
    ci++;
}
if (!colls.isEmpty()) insert colls;

List<Collateral_Valuation__c> vals = new List<Collateral_Valuation__c>();
List<Collateral_Charge__c> charges = new List<Collateral_Charge__c>();
for (Collateral__c col : colls) {
    vals.add(new Collateral_Valuation__c(Collateral__c=col.Id, Valuation_Date__c=Date.today().addDays(-30),
        Valuer__c='ValuPro Services', Market_Value__c=col.Market_Value__c,
        Distress_Value__c=col.Distress_Value__c, LTV__c=70));
    charges.add(new Collateral_Charge__c(Collateral__c=col.Id, Charge_Type__c=col.Charge_Type__c,
        Charge_Status__c='Created', Charge_Amount__c=col.Encumbrance_Amount__c,
        Creation_Date__c=Date.today().addDays(-25), Registration_Number__c='CHG-'+col.Id));
}
if (!vals.isEmpty()) insert vals;
if (!charges.isEmpty()) insert charges;

// ---- 8. Insurance policies -------------------------------------------------
List<Insurance_Policy__c> pols = new List<Insurance_Policy__c>();
Integer pi = 0;
for (Loan_Account__c la : laccts) {
    pols.add(new Insurance_Policy__c(
        Name = 'Credit Life - ' + la.Id,
        Loan_Account__c = la.Id, Policy_Type__c = 'Credit Life',
        Provider__c = 'SecureLife Insurance', Policy_Number__c = 'POL-'+la.Id,
        Premium__c = (la.Principal_Amount__c * 0.01).setScale(0), Sum_Assured__c = la.Principal_Amount__c,
        Term_Months__c = la.Tenure_Months__c, Premium_Financed__c = true, Status__c = 'Active',
        Start_Date__c = la.Disbursement_Date__c, End_Date__c = la.Maturity_Date__c));
    pi++;
}
if (!pols.isEmpty()) insert pols;

// ---- 9. Microfinance lending groups + members -----------------------------
List<Lending_Group__c> groups = new List<Lending_Group__c>{
    new Lending_Group__c(Name='Sunrise JLG', Group_Type__c='JLG', Center_Name__c='Center-A',
        Meeting_Frequency__c='Weekly', Status__c='Active', Loan_Officer__c=uid),
    new Lending_Group__c(Name='Pragati SHG', Group_Type__c='SHG', Center_Name__c='Center-B',
        Meeting_Frequency__c='Fortnightly', Status__c='Active', Loan_Officer__c=uid)
};
insert groups;
List<Group_Member__c> members = new List<Group_Member__c>();
Integer gm = 0;
for (Lending_Group__c g : groups) {
    for (Integer k = 0; k < 5 && gm < spareApplicants.size(); k++) {
        members.add(new Group_Member__c(Lending_Group__c=g.Id, Applicant__c=spareApplicants[gm++].Id,
            Is_Group_Leader__c=(k==0), Joint_Liability_Share__c=20, Status__c='Active'));
    }
}
if (!members.isEmpty()) insert members;

// ---- 10. BNPL merchant + stores -------------------------------------------
Account merchant = new Account(Name='QuickBuy Retail Pvt Ltd');
insert merchant;
List<Merchant_Store__c> stores = new List<Merchant_Store__c>{
    new Merchant_Store__c(Name='QuickBuy - MG Road', Merchant_Account__c=merchant.Id,
        Store_Code__c='QB-001', Location__c='MG Road', City__c='Bengaluru',
        Subvention_Rate__c=4.5, Is_Active__c=true, Daily_BNPL_Limit__c=500000),
    new Merchant_Store__c(Name='QuickBuy - Andheri', Merchant_Account__c=merchant.Id,
        Store_Code__c='QB-002', Location__c='Andheri West', City__c='Mumbai',
        Subvention_Rate__c=5.0, Is_Active__c=true, Daily_BNPL_Limit__c=750000)
};
insert stores;

// ---- 11. Cases: dispute / service / complaint -----------------------------
List<Case> cases = new List<Case>();
Map<String,Id> caseRt = new Map<String,Id>();
for (RecordTypeInfo rti : Case.SObjectType.getDescribe().getRecordTypeInfos()) {
    caseRt.put(rti.getDeveloperName(), rti.getRecordTypeId());
}
Integer cidx = 0;
for (Loan_Account__c la : laccts) {
    Id contactId = null;
    Id appId = idxToApp.get(cidx);
    if (appId != null && contByApp.containsKey(appId)) contactId = contByApp.get(appId).Id;
    Integer mode = Math.mod(cidx, 3);
    if (mode == 0) {
        cases.add(new Case(RecordTypeId=caseRt.get('Transaction_Dispute'), Status='New',
            Origin='Phone', Subject='Duplicate EMI debit dispute', ContactId=contactId,
            Loan_Account__c=la.Id, Dispute_Reason__c='Duplicate Debit',
            Disputed_Amount__c=la.EMI_Amount__c, Priority='High'));
    } else if (mode == 1) {
        cases.add(new Case(RecordTypeId=caseRt.get('Service_Request'), Status='New',
            Origin='Web', Subject='Request for amortization statement', ContactId=contactId,
            Loan_Account__c=la.Id, Priority='Medium'));
    } else {
        cases.add(new Case(RecordTypeId=caseRt.get('Complaint'), Status='New',
            Origin='Email', Subject='Service quality complaint', ContactId=contactId,
            Loan_Account__c=la.Id, Priority='Medium'));
    }
    cidx++;
}
if (!cases.isEmpty()) insert cases;

// ---- 12. Consumer alerts (varied, de-duped on Dedupe_Key__c) --------------
Set<String> existingKeys = new Set<String>();
for (Consumer_Alert__c ca : [SELECT Dedupe_Key__c FROM Consumer_Alert__c WHERE Dedupe_Key__c != null]) {
    existingKeys.add(ca.Dedupe_Key__c);
}
List<Consumer_Alert__c> alerts = new List<Consumer_Alert__c>();
// Pending-EMI / overdue alerts per account
Integer ai = 0;
for (Loan_Account__c la : laccts) {
    Boolean overdue = la.Overdue_Amount__c != null && la.Overdue_Amount__c > 0;
    String key = (overdue ? 'OVERDUE-' : 'PENDEMI-') + la.Id;
    if (!existingKeys.contains(key)) {
        alerts.add(new Consumer_Alert__c(
            Loan_Account__c=la.Id, Account__c=la.Account__c,
            Alert_Type__c=(overdue ? 'Overdue/Bad Debt' : 'Pending EMI'),
            Severity__c=(overdue ? 'Critical' : 'Warning'),
            Title__c=(overdue ? 'EMI overdue' : 'EMI due soon'),
            Message__c=(overdue ? 'Your EMI is overdue. Please pay immediately to avoid penalties.'
                                : 'Your next EMI is due shortly.'),
            Action_Label__c='Pay Now', Status__c='Active',
            Effective_Date__c=Date.today(), Expiry_Date__c=Date.today().addDays(30),
            Is_Customer_Visible__c=true, Dedupe_Key__c=key));
        existingKeys.add(key);
    }
    ai++;
}
// Offer-expiring alerts for un-booked sanctioned offers
for (Loan_Application__c a : [SELECT Id, Primary_Applicant__c FROM Loan_Application__c
        WHERE Application_Status__c='Approved' AND Id NOT IN (SELECT Loan_Application__c FROM Loan_Account__c)
        LIMIT 10]) {
    String key = 'OFFEREXP-' + a.Id;
    if (existingKeys.contains(key)) continue;
    alerts.add(new Consumer_Alert__c(Loan_Application__c=a.Id, Applicant__c=a.Primary_Applicant__c,
        Alert_Type__c='Offer Expiring', Severity__c='Warning', Title__c='Sanction offer expiring',
        Message__c='Your sanctioned loan offer is expiring soon. Accept to proceed.',
        Action_Label__c='Accept Offer', Status__c='Active', Effective_Date__c=Date.today(),
        Expiry_Date__c=Date.today().addDays(7), Is_Customer_Visible__c=true, Dedupe_Key__c=key));
    existingKeys.add(key);
}
// Dispute alerts linked to dispute cases
for (Case c : [SELECT Id, Loan_Account__c, ContactId, AccountId FROM Case
        WHERE Dispute_Reason__c != null LIMIT 10]) {
    String key = 'DISPUTE-' + c.Id;
    if (existingKeys.contains(key)) continue;
    alerts.add(new Consumer_Alert__c(Case__c=c.Id, Loan_Account__c=c.Loan_Account__c,
        Contact__c=c.ContactId, Account__c=c.AccountId, Alert_Type__c='Transaction Dispute',
        Severity__c='Info', Title__c='Dispute under review',
        Message__c='Your transaction dispute is being reviewed. We will update you shortly.',
        Action_Label__c='View Case', Status__c='Active', Effective_Date__c=Date.today(),
        Expiry_Date__c=Date.today().addDays(45), Is_Customer_Visible__c=true, Dedupe_Key__c=key));
    existingKeys.add(key);
}
// Document-pending + KYC alerts for in-progress applications
Integer dp = 0;
for (Loan_Application__c a : [SELECT Id, Primary_Applicant__c FROM Loan_Application__c
        WHERE Application_Status__c='In Progress' LIMIT 12]) {
    String aType = Math.mod(dp,2)==0 ? 'Document Pending' : 'KYC Update Needed';
    String key = (Math.mod(dp,2)==0 ? 'DOCPEND-' : 'KYC-') + a.Id;
    dp++;
    if (existingKeys.contains(key)) continue;
    alerts.add(new Consumer_Alert__c(Loan_Application__c=a.Id, Applicant__c=a.Primary_Applicant__c,
        Alert_Type__c=aType, Severity__c='Warning', Title__c=aType,
        Message__c=(aType=='Document Pending' ? 'Please upload pending documents to continue.'
                                              : 'Please update your KYC details.'),
        Action_Label__c='Upload', Status__c='Active', Effective_Date__c=Date.today(),
        Expiry_Date__c=Date.today().addDays(15), Is_Customer_Visible__c=true, Dedupe_Key__c=key));
    existingKeys.add(key);
}
if (!alerts.isEmpty()) insert alerts;

System.debug('SERVICING SEED DONE -> accounts:'+laccts.size()+' repayments:'+repays.size()
    +' parties:'+parties.size()+' liabilities:'+liabs.size()+' collateral:'+colls.size()
    +' insurance:'+pols.size()+' groups:'+groups.size()+' members:'+members.size()
    +' stores:'+stores.size()+' cases:'+cases.size()+' alerts:'+alerts.size());
