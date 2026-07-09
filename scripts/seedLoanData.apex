// ───────────────────────────────────────────────────────────────────────────
// Seed script: creates loan products + rules, applicants, and 50 loan applications
// spread across realistic stages/statuses. Idempotent on products via Product_Code__c.
// ───────────────────────────────────────────────────────────────────────────

Id currentUserId = UserInfo.getUserId();

// --- 1. Products (upsert by external-id Product_Code__c) ---
List<Loan_Product_Master__c> products = new List<Loan_Product_Master__c>{
    new Loan_Product_Master__c(Product_Code__c='HL-001', Name='Home Loan - Purchase',
        Major_Category__c='Home Loans', Product_Category__c='Purchase', Security_Type__c='Secured',
        Active__c=true, Min_Amount__c=2500000, Max_Amount__c=8000000, Min_Tenure_Months__c=60,
        Max_Tenure_Months__c=360, Interest_Rate__c=8.5, Processing_Fee__c=0.5, Workflow_Type__c='HOME_LOAN',
        Description__c='Home loan for property purchase'),
    new Loan_Product_Master__c(Product_Code__c='PL-001', Name='Personal Loan - Salaried',
        Major_Category__c='Personal Loans', Product_Category__c='Salaried', Security_Type__c='Unsecured',
        Active__c=true, Min_Amount__c=100000, Max_Amount__c=1500000, Min_Tenure_Months__c=12,
        Max_Tenure_Months__c=60, Interest_Rate__c=13.5, Processing_Fee__c=2.0, Workflow_Type__c='PERSONAL_LOAN',
        Description__c='Unsecured personal loan for salaried individuals'),
    new Loan_Product_Master__c(Product_Code__c='AL-001', Name='Auto Loan - New Vehicle',
        Major_Category__c='Auto Loans', Product_Category__c='New Vehicle', Security_Type__c='Secured',
        Active__c=true, Min_Amount__c=300000, Max_Amount__c=1500000, Min_Tenure_Months__c=12,
        Max_Tenure_Months__c=84, Interest_Rate__c=9.5, Processing_Fee__c=1.0, Workflow_Type__c='AUTO_LOAN',
        Description__c='Auto loan for new vehicles'),
    new Loan_Product_Master__c(Product_Code__c='ML-001', Name='MSME Term Loan',
        Major_Category__c='Commercial Loans', Product_Category__c='MSME', Security_Type__c='Partially Secured',
        Active__c=true, Min_Amount__c=1000000, Max_Amount__c=10000000, Min_Tenure_Months__c=12,
        Max_Tenure_Months__c=120, Interest_Rate__c=14.0, Processing_Fee__c=1.5, Workflow_Type__c='MSME_LOAN',
        Description__c='Working capital and term loan for MSMEs'),
    new Loan_Product_Master__c(Product_Code__c='GL-001', Name='Gold Loan',
        Major_Category__c='Agriculture Loans', Product_Category__c='Gold Loan', Security_Type__c='Secured',
        Active__c=true, Min_Amount__c=50000, Max_Amount__c=500000, Min_Tenure_Months__c=6,
        Max_Tenure_Months__c=36, Interest_Rate__c=11.0, Processing_Fee__c=0.5, Workflow_Type__c='GOLD_LOAN',
        Description__c='Loan against gold ornaments'),
    new Loan_Product_Master__c(Product_Code__c='AG-001', Name='Crop Finance',
        Major_Category__c='Agriculture Loans', Product_Category__c='Crop Finance', Security_Type__c='Secured',
        Active__c=true, Min_Amount__c=100000, Max_Amount__c=1000000, Min_Tenure_Months__c=6,
        Max_Tenure_Months__c=60, Interest_Rate__c=10.0, Processing_Fee__c=0.5, Workflow_Type__c='AGRICULTURE_LOAN',
        Description__c='Seasonal crop finance for farmers')
};
upsert products Product_Code__c;

// --- 2. Product rules (one active rule per product) ---
Map<Id, Product_Rules__c> rulesByProduct = new Map<Id, Product_Rules__c>();
for (Product_Rules__c pr : [SELECT Id, Loan_Product__c FROM Product_Rules__c WHERE Loan_Product__c IN :products AND Active__c = true]) {
    rulesByProduct.put(pr.Loan_Product__c, pr);
}
List<Product_Rules__c> rulesToInsert = new List<Product_Rules__c>();
for (Loan_Product_Master__c p : products) {
    if (rulesByProduct.containsKey(p.Id)) continue;
    rulesToInsert.add(new Product_Rules__c(
        Name = p.Name + ' Rules', Loan_Product__c = p.Id,
        Minimum_Age__c = 21, Maximum_Age__c = 65, Minimum_Income__c = 25000,
        Maximum_LTV__c = (p.Security_Type__c == 'Unsecured' ? null : 80),
        Bureau_Score_Cutoff__c = 700, Maximum_FOIR__c = 50, Maximum_DTI__c = 60,
        Approval_Level_1_Amount__c = 1000000, Approval_Level_2_Amount__c = 5000000, Active__c = true
    ));
}
if (!rulesToInsert.isEmpty()) insert rulesToInsert;

// --- Record type map ---
Map<String,Id> rtByDev = new Map<String,Id>();
for (RecordTypeInfo rti : Loan_Application__c.SObjectType.getDescribe().getRecordTypeInfos()) {
    rtByDev.put(rti.getDeveloperName(), rti.getRecordTypeId());
}
Map<String,String> rtForCategory = new Map<String,String>{
    'Home Loans'=>'Home_Loan', 'Personal Loans'=>'Personal_Loan', 'Auto Loans'=>'Auto_Loan',
    'Commercial Loans'=>'Commercial_Loan', 'Agriculture Loans'=>'Agriculture_Loan', 'Retail Loans'=>'Retail_Loan'
};

// --- 3. Applicants ---
List<String> firstNames = new List<String>{'Aarav','Vivaan','Aditya','Vihaan','Arjun','Sai','Reyansh','Ayaan','Krishna','Ishaan',
    'Ananya','Diya','Saanvi','Aadhya','Pari','Anika','Navya','Myra','Sara','Kiara',
    'Rahul','Priya','Amit','Sneha','Vikram','Pooja','Rohan','Neha','Karan','Divya',
    'Suresh','Meera','Rajesh','Kavya','Manish','Anjali','Deepak','Riya','Sanjay','Nisha',
    'Gaurav','Shreya','Nikhil','Tanvi','Varun','Isha','Akash','Sakshi','Harsh','Pooja'};
List<String> lastNames = new List<String>{'Sharma','Verma','Patel','Reddy','Nair','Iyer','Gupta','Singh','Kumar','Desai',
    'Mehta','Joshi','Rao','Chopra','Malhotra','Bose','Das','Mishra','Pillai','Shetty'};

List<LOS_Applicant__c> applicants = new List<LOS_Applicant__c>();
for (Integer i = 0; i < 50; i++) {
    String fn = firstNames[i];
    String ln = lastNames[Math.mod(i, lastNames.size())];
    Integer income = 25000 + Math.mod(i * 7919, 200000);
    Integer score = 650 + Math.mod(i * 37, 200); // 650-849
    applicants.add(new LOS_Applicant__c(
        Name = fn + ' ' + ln,
        Applicant_Type__c = 'Individual',
        Role__c = 'Primary Applicant',
        PAN__c = 'ABCDE' + String.valueOf(1000 + i).leftPad(4,'0') + 'F'.substring(0,1),
        Mobile__c = '9' + String.valueOf(100000000 + i * 137).left(9),
        Email__c = fn.toLowerCase() + '.' + ln.toLowerCase() + i + '@example.com',
        Date_of_Birth__c = Date.today().addYears(-(25 + Math.mod(i, 30))),
        Employment_Type__c = (Math.mod(i,3)==0 ? 'Self-Employed Business' : 'Salaried'),
        Monthly_Income__c = income,
        Annual_Income__c = income * 12,
        Employer_Name__c = 'Employer ' + Math.mod(i,10),
        Credit_Score__c = score,
        Existing_EMI__c = Math.mod(i,4) * 5000
    ));
}
insert applicants;

// --- 4. Applications (50), distributed across stages/statuses ---
// stage, status pairs representing the pipeline
List<List<String>> flow = new List<List<String>>{
    new List<String>{'Application','Submitted'},
    new List<String>{'KYC','In Progress'},
    new List<String>{'Document Collection','In Progress'},
    new List<String>{'Credit Bureau','In Progress'},
    new List<String>{'Credit Assessment','In Progress'},
    new List<String>{'Underwriting','In Progress'},
    new List<String>{'Approval','Pending Approval'},
    new List<String>{'Sanction','Approved'},
    new List<String>{'Disbursement','Approved'},
    new List<String>{'Disbursement','Disbursed'},
    new List<String>{'Rejected','Rejected'}
};

List<Loan_Application__c> apps = new List<Loan_Application__c>();
for (Integer i = 0; i < 50; i++) {
    Loan_Product_Master__c p = products[Math.mod(i, products.size())];
    List<String> sp = flow[Math.mod(i, flow.size())];
    String stage = sp[0];
    String status = sp[1];

    Integer span = (Integer)(p.Max_Amount__c - p.Min_Amount__c);
    Decimal reqAmt = Decimal.valueOf((Integer)p.Min_Amount__c + Math.mod(i * 50000, span));
    Integer minT = (Integer) p.Min_Tenure_Months__c;
    Integer maxT = (Integer) p.Max_Tenure_Months__c;
    Integer tenure = minT + Math.mod(i * 6, Math.max(maxT - minT, 1));

    Loan_Application__c app = new Loan_Application__c(
        Loan_Product__c = p.Id,
        Primary_Applicant__c = applicants[i].Id,
        Requested_Amount__c = reqAmt,
        Requested_Tenure_Months__c = tenure,
        Purpose__c = p.Name + ' for applicant ' + (i+1),
        Application_Stage__c = stage,
        Application_Status__c = status,
        Submission_Date__c = DateTime.now().addDays(-Math.mod(i*3, 90)),
        Branch_Code__c = 'BR' + String.valueOf(Math.mod(i,9)+1).leftPad(3,'0'),
        RecordTypeId = rtByDev.get(rtForCategory.get(p.Major_Category__c)),
        Assigned_To__c = (Math.mod(i,2)==0 ? currentUserId : null)
    );

    // Populate sanction details for later stages
    Boolean sanctioned = (new Set<String>{'Sanction','Disbursement'}).contains(stage);
    if (sanctioned) {
        Decimal sancAmt = (reqAmt * 0.9).setScale(0);
        Decimal rate = p.Interest_Rate__c;
        Decimal r = (rate/100)/12;
        Double pw = Math.pow(1 + r.doubleValue(), tenure);
        Decimal emi = Decimal.valueOf(sancAmt.doubleValue() * r.doubleValue() * pw / (pw - 1)).setScale(2);
        app.Sanction_Amount__c = sancAmt;
        app.Sanction_Tenure_Months__c = tenure;
        app.Interest_Rate__c = rate;
        app.EMI_Amount__c = emi;
        app.Sanction_Date__c = Date.today().addDays(-Math.mod(i*2, 30));
        app.Is_Eligible__c = true;
        if (status == 'Disbursed') {
            app.Disbursement_Date__c = Date.today().addDays(-Math.mod(i, 15));
        }
    }
    if (status == 'Rejected') {
        app.Rejection_Reason__c = 'Credit score below threshold / insufficient income.';
        app.Is_Eligible__c = false;
    }
    apps.add(app);
}
insert apps;

System.debug('SEED DONE -> products: ' + products.size() + ', applicants: ' + applicants.size() + ', applications: ' + apps.size());
