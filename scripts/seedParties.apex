// ───────────────────────────────────────────────────────────────────────────
// Supplemental seed: creates spare applicants and uses them to populate
// co-borrower / guarantor Loan_Party__c rows and Group_Member__c rows that the
// main servicing seed could not fill (all original applicants were primaries).
// Idempotent on applicant PAN prefix 'COBOR' and on existing parties/members.
// ───────────────────────────────────────────────────────────────────────────

// 1. Spare applicants (idempotent on PAN)
List<LOS_Applicant__c> spare = [SELECT Id FROM LOS_Applicant__c WHERE PAN__c LIKE 'COBOR%'];
if (spare.isEmpty()) {
    List<String> fns = new List<String>{'Manoj','Sunita','Ravi','Geeta','Vinod','Asha','Sanjay','Rekha',
        'Prakash','Lata','Dinesh','Usha','Mahesh','Sushma','Ramesh','Kavita','Naresh','Anita','Yogesh','Pooja',
        'Kailash','Seema','Mukesh','Renu','Hari','Maya','Girish','Nita','Dev','Bina'};
    List<LOS_Applicant__c> toAdd = new List<LOS_Applicant__c>();
    for (Integer i = 0; i < fns.size(); i++) {
        Integer inc = 20000 + Math.mod(i*5417, 120000);
        toAdd.add(new LOS_Applicant__c(Name=fns[i]+' Co', Applicant_Type__c='Individual',
            Role__c='Co-Applicant',
            PAN__c='COBOR'+String.valueOf(1000+i).leftPad(4,'0').substring(0,4),
            Mobile__c='8'+String.valueOf(100000000+i*271).left(9),
            Email__c='cobor'+i+'@example.com',
            Date_of_Birth__c=Date.today().addYears(-(28+Math.mod(i,25))),
            Employment_Type__c=(Math.mod(i,2)==0?'Salaried':'Self-Employed Business'),
            Monthly_Income__c=inc, Annual_Income__c=inc*12, Credit_Score__c=680+Math.mod(i*23,150)));
    }
    insert toAdd;
    spare = toAdd;
}

// 2. Co-borrower / guarantor parties for booked apps lacking secondary parties
Set<Id> appsWithSecondary = new Set<Id>();
for (Loan_Party__c p : [SELECT Loan_Application__c FROM Loan_Party__c WHERE Role__c != 'Primary Borrower']) {
    appsWithSecondary.add(p.Loan_Application__c);
}
List<Id> bookedAppIds = new List<Id>();
for (Loan_Account__c la : [SELECT Loan_Application__c FROM Loan_Account__c WHERE Loan_Application__c != null]) {
    bookedAppIds.add(la.Loan_Application__c);
}
List<Loan_Party__c> newParties = new List<Loan_Party__c>();
Integer s = 0;
for (Id appId : bookedAppIds) {
    if (appsWithSecondary.contains(appId)) continue;
    if (s < spare.size()) {
        newParties.add(new Loan_Party__c(Loan_Application__c=appId, Applicant__c=spare[s++].Id,
            Role__c='Co-Borrower', Is_Primary__c=false, Ownership_Share__c=40,
            Liability_Share__c=40, Income_Considered__c=true));
    }
    if (s < spare.size() && Math.mod(s,2)==0) {
        newParties.add(new Loan_Party__c(Loan_Application__c=appId, Applicant__c=spare[s++].Id,
            Role__c='Guarantor', Is_Primary__c=false, Ownership_Share__c=0,
            Liability_Share__c=0, Income_Considered__c=false));
    }
}
if (!newParties.isEmpty()) insert newParties;

// 3. Group members for groups that have none
List<Group_Member__c> newMembers = new List<Group_Member__c>();
for (Lending_Group__c g : [SELECT Id, (SELECT Id FROM Group_Members__r LIMIT 1) FROM Lending_Group__c]) {
    if (!g.Group_Members__r.isEmpty()) continue;
    for (Integer k = 0; k < 5 && s < spare.size(); k++) {
        newMembers.add(new Group_Member__c(Lending_Group__c=g.Id, Applicant__c=spare[s++].Id,
            Is_Group_Leader__c=(k==0), Joint_Liability_Share__c=20, Status__c='Active'));
    }
}
if (!newMembers.isEmpty()) insert newMembers;

System.debug('PARTIES SUPPLEMENT DONE -> spareApplicants:'+spare.size()
    +' newParties:'+newParties.size()+' newMembers:'+newMembers.size());
