/**
 * @description Unified Apex orchestrator for the Loan Processing Console LWC.
 *              Every stage action in the UI routes through this controller, keeping
 *              all business logic server-side and making the LWC thin / testable.
 *
 *              Stage → Method mapping:
 *                KYC                   → processKYC
 *                Credit Bureau         → pullCreditBureau
 *                Document Collection   → getDocumentSummary / markDocumentsComplete
 *                Gold Appraisal        → recordGoldAppraisal
 *                Property Evaluation   → recordPropertyValuation
 *                GST Verification      → recordGSTVerification
 *                Bank Statement Anal.  → recordBankStatementAnalysis
 *                Income Verification   → recordIncomeVerification
 *                Credit Assessment     → saveAssessment
 *                Underwriting          → saveUnderwritingDecision
 *                Approval              → submitApproval / recordApprovalOutcome
 *                Sanction              → recordSanction (delegated to LoanApplicationService)
 *                E-Sign                → recordESignStatus
 *                Disbursement          → recordDisbursement (delegated to LoanApplicationService)
 *
 * @author  LOS Team
 */
public with sharing class LoanProcessingController {

    private static final LoanApplicationSelector APP_SELECTOR = new LoanApplicationSelector();
    private static final LoanApplicationService  APP_SERVICE  = new LoanApplicationService();
    private static final LoanProductSelector     PROD_SELECTOR= new LoanProductSelector();
    private static final WorkflowEngine          WF_ENGINE    = new WorkflowEngine();

    // ─────────────────────────────────────────────────────────────────────────
    // 1. APPLICATION LOADING
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * @description Returns a full application record for the processing console.
     *              Deliberately NOT cacheable so the console always gets fresh data.
     */
    @AuraEnabled
    public static ApplicationContext loadApplicationContext(Id applicationId) {
        try {
            Loan_Application__c app = APP_SELECTOR.selectByIdWithDetails(applicationId);
            if (app == null) throw new LoanOriginationException('Application not found: ' + applicationId);

            Loan_Product_Master__c product = PROD_SELECTOR.selectByIdWithRules(app.Loan_Product__c);

            ApplicationContext ctx = new ApplicationContext();
            ctx.application = app;
            ctx.stageProgress = WF_ENGINE.getStageProgress(app.Application_Stage__c, product);
            ctx.currentStage  = app.Application_Stage__c;
            ctx.workflowType  = product?.Workflow_Type__c;
            ctx.isSecured     = product?.Security_Type__c == 'Secured' || product?.Security_Type__c == 'Partially Secured';
            ctx.approvalDecision = new ApprovalEngine().getRequiredApprovalLevel(applicationId);
            ctx.docSummary    = getDocumentSummaryInternal(applicationId);
            ctx.stageActions  = resolveStageActions(app.Application_Stage__c, ctx.isSecured);
            return ctx;
        } catch (Exception e) {
            throw new AuraHandledException('Context load failed: ' + e.getMessage());
        }
    }

    /**
     * @description Search/filter applications for the left-panel list.
     */
    @AuraEnabled
    public static List<ApplicationListItem> searchApplications(
        String searchTerm, String statusFilter, String categoryFilter, String assigneeFilter
    ) {
        try {
            String likeSearch = '%' + String.escapeSingleQuotes(searchTerm?.trim() ?? '') + '%';

            Map<String, Object> binds = new Map<String, Object>{ 'likeSearch' => likeSearch };
            List<String> clauses = new List<String>{
                '(Name LIKE :likeSearch OR Primary_Applicant__r.Name LIKE :likeSearch OR Loan_Product__r.Name LIKE :likeSearch)'
            };
            if (String.isNotBlank(statusFilter) && statusFilter != 'All') {
                clauses.add('Application_Status__c = :statusFilter');
                binds.put('statusFilter', statusFilter);
            }
            if (String.isNotBlank(categoryFilter) && categoryFilter != 'All') {
                clauses.add('Loan_Product__r.Major_Category__c = :categoryFilter');
                binds.put('categoryFilter', categoryFilter);
            }
            if (assigneeFilter == 'Mine') {
                clauses.add('Assigned_To__c = :currentUserId');
                binds.put('currentUserId', UserInfo.getUserId());
            }

            String soql =
                'SELECT Id, Name, Application_Stage__c, Application_Status__c, ' +
                'Requested_Amount__c, Sanction_Amount__c, ' +
                'Loan_Product__r.Name, Loan_Product__r.Major_Category__c, ' +
                'Primary_Applicant__r.Name, Primary_Applicant__r.Mobile__c, ' +
                'Assigned_To__r.Name, Submission_Date__c, RecordType.Name ' +
                'FROM Loan_Application__c ' +
                'WHERE ' + String.join(clauses, ' AND ') + ' ' +
                'ORDER BY Submission_Date__c DESC NULLS LAST ' +
                'LIMIT 200';

            List<Loan_Application__c> apps = Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);

            List<ApplicationListItem> items = new List<ApplicationListItem>();
            for (Loan_Application__c a : apps) {
                ApplicationListItem item = new ApplicationListItem();
                item.id               = a.Id;
                item.applicationNumber= a.Name;
                item.productName      = a.Loan_Product__r?.Name;
                item.category         = a.Loan_Product__r?.Major_Category__c;
                item.applicantName    = a.Primary_Applicant__r?.Name;
                item.applicantMobile  = a.Primary_Applicant__r?.Mobile__c;
                item.stage            = a.Application_Stage__c;
                item.status           = a.Application_Status__c;
                item.requestedAmount  = a.Requested_Amount__c;
                item.submissionDate   = a.Submission_Date__c;
                item.assignedTo       = a.Assigned_To__r?.Name;
                item.recordType       = a.RecordType?.Name;
                item.statusCss        = deriveStatusCss(a.Application_Status__c);
                items.add(item);
            }
            return items;
        } catch (Exception e) {
            throw new AuraHandledException('Search failed: ' + e.getMessage());
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 2. KYC STAGE
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * @description Records KYC verification for the primary applicant.
     */
    @AuraEnabled
    public static StageResult processKYC(Id applicationId, KYCRequest req) {
        try {
            Loan_Application__c app = [
                SELECT Primary_Applicant__c FROM Loan_Application__c
                WHERE Id = :applicationId WITH USER_MODE LIMIT 1
            ];

            update as user new LOS_Applicant__c(
                Id = app.Primary_Applicant__c,
                KYC_Verified__c = req.verified,
                KYC_Verified_Date__c = DateTime.now(),
                Credit_Score__c = req.creditScore
            );

            String nextStage = req.verified ? advanceStageInternal(applicationId) : null;
            return okResult(
                req.verified ? 'KYC verified successfully. Application advanced.' : 'KYC flagged – manual review required.',
                nextStage
            );
        } catch (Exception e) {
            throw new AuraHandledException('KYC processing failed: ' + e.getMessage());
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 3. CREDIT BUREAU STAGE
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * @description Records credit bureau pull results.
     */
    @AuraEnabled
    public static StageResult pullCreditBureau(Id applicationId, BureauRequest req) {
        try {
            Loan_Application__c app = [
                SELECT Primary_Applicant__c FROM Loan_Application__c
                WHERE Id = :applicationId WITH USER_MODE LIMIT 1
            ];

            Credit_Assessment__c assessment = new Credit_Assessment__c(
                Loan_Application__c = applicationId,
                Bureau_Score__c     = req.bureauScore,
                Bureau_Name__c      = req.bureauName,
                Bureau_Pull_Date__c = DateTime.now(),
                Number_of_Active_Loans__c = req.activeLoans,
                Number_of_Enquiries__c    = req.enquiries6M,
                DPD_30__c = req.dpd30,
                DPD_90__c = req.dpd90,
                Eligibility_Status__c = 'Pending'
            );
            insert as user assessment;

            update as user new LOS_Applicant__c(
                Id = app.Primary_Applicant__c,
                Credit_Score__c = req.bureauScore,
                Bureau_Name__c  = req.bureauName
            );

            String nextStage = advanceStageInternal(applicationId);
            return okResult('Bureau report recorded. Score: ' + req.bureauScore, nextStage);
        } catch (Exception e) {
            throw new AuraHandledException('Bureau pull failed: ' + e.getMessage());
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 4. GOLD APPRAISAL STAGE
    // ─────────────────────────────────────────────────────────────────────────

    @AuraEnabled
    public static StageResult recordGoldAppraisal(Id applicationId, GoldAppraisalRequest req) {
        try {
            List<Collateral__c> goldItems = [
                SELECT Id FROM Collateral__c
                WHERE Loan_Application__c = :applicationId AND Collateral_Type__c = 'Gold'
                WITH USER_MODE
            ];

            Collateral__c gold;
            if (goldItems.isEmpty()) {
                gold = new Collateral__c(
                    Name = 'Gold Appraisal',
                    Loan_Application__c = applicationId,
                    Collateral_Type__c  = 'Gold'
                );
            } else {
                gold = new Collateral__c(Id = goldItems[0].Id);
            }

            gold.Market_Value__c       = req.marketValue;
            gold.Gold_Weight_Grams__c  = req.weightGrams;
            gold.Gold_Purity_Karats__c = req.purityKarats;
            gold.Valuation_Agency__c   = req.appraisalAgency;
            gold.Valuation_Date__c     = Date.today();
            gold.LTV_Percentage__c     = req.ltvPercent;
            gold.Verified__c           = true;

            if (goldItems.isEmpty()) {
                insert as user gold;
            } else {
                update as user gold;
            }

            String nextStage = advanceStageInternal(applicationId);
            return okResult(
                'Gold appraisal recorded. Market value: ₹' + req.marketValue.setScale(0), nextStage
            );
        } catch (Exception e) {
            throw new AuraHandledException('Gold appraisal failed: ' + e.getMessage());
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 5. PROPERTY EVALUATION STAGE
    // ─────────────────────────────────────────────────────────────────────────

    @AuraEnabled
    public static StageResult recordPropertyValuation(Id applicationId, PropertyValuationRequest req) {
        try {
            List<Collateral__c> props = [
                SELECT Id FROM Collateral__c
                WHERE Loan_Application__c = :applicationId
                  AND Collateral_Type__c IN ('Residential Property','Commercial Property','Plot')
                WITH USER_MODE LIMIT 1
            ];

            Collateral__c prop;
            if (props.isEmpty()) {
                prop = new Collateral__c(
                    Name = req.collateralType + ' – Valuation',
                    Loan_Application__c = applicationId,
                    Collateral_Type__c  = req.collateralType ?? 'Residential Property'
                );
            } else {
                prop = new Collateral__c(Id = props[0].Id);
            }
            prop.Market_Value__c    = req.marketValue;
            prop.Distress_Value__c  = req.distressValue;
            prop.LTV_Percentage__c  = req.ltvPercent;
            prop.Valuation_Agency__c= req.valuationAgency;
            prop.Valuation_Date__c  = Date.today();
            prop.Address__c         = req.propertyAddress;
            prop.Verified__c        = true;

            if (props.isEmpty()) { insert as user prop; } else { update as user prop; }

            update as user new Loan_Application__c(
                Id = applicationId, Application_Stage__c = 'Legal Verification'
            );
            return okResult('Property valuation recorded. Moved to Legal Verification.', 'Legal Verification');
        } catch (Exception e) {
            throw new AuraHandledException('Property valuation failed: ' + e.getMessage());
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 6. GST VERIFICATION STAGE
    // ─────────────────────────────────────────────────────────────────────────

    @AuraEnabled
    public static StageResult recordGSTVerification(Id applicationId, GSTVerificationRequest req) {
        try {
            Loan_Application__c app = [
                SELECT Primary_Applicant__c FROM Loan_Application__c
                WHERE Id = :applicationId WITH USER_MODE LIMIT 1
            ];

            if (String.isNotBlank(req.gstin)) {
                update as user new LOS_Applicant__c(
                    Id = app.Primary_Applicant__c, GSTIN__c = req.gstin
                );
            }

            String turnover = req.annualTurnover != null ? String.valueOf(req.annualTurnover.setScale(0)) : '0';
            String note = 'GST Verified. Annual Turnover: ₹' + turnover +
                          '. Filing Status: ' + (req.filingStatus ?? 'N/A');

            update as user new Loan_Application__c(
                Id = applicationId,
                Application_Stage__c = 'Bank Statement Analysis',
                Eligibility_Notes__c = note
            );
            return okResult('GST verification complete. Moved to Bank Statement Analysis.', 'Bank Statement Analysis');
        } catch (Exception e) {
            throw new AuraHandledException('GST verification failed: ' + e.getMessage());
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 7. BANK STATEMENT ANALYSIS STAGE
    // ─────────────────────────────────────────────────────────────────────────

    @AuraEnabled
    public static StageResult recordBankStatementAnalysis(Id applicationId, BankStatementRequest req) {
        try {
            String avgCredit = req.avgMonthlyCredit != null ? String.valueOf(req.avgMonthlyCredit.setScale(0)) : '0';
            String avgBal    = req.avgBankBalance  != null ? String.valueOf(req.avgBankBalance.setScale(0))  : '0';
            String note = 'Bank Statement Analysis: Avg Monthly Credit ₹' + avgCredit +
                          ' | ABB ₹' + avgBal +
                          ' | Months Analysed: ' + (req.monthsAnalysed ?? 6) +
                          ' | Cheque Returns: ' + (req.chequeReturns ?? 0);

            update as user new Loan_Application__c(
                Id = applicationId,
                Application_Stage__c = 'Financial Assessment',
                Eligibility_Notes__c = note
            );
            return okResult('Bank statement analysis complete. Moved to Financial Assessment.', 'Financial Assessment');
        } catch (Exception e) {
            throw new AuraHandledException('Bank statement analysis failed: ' + e.getMessage());
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 8. INCOME VERIFICATION STAGE
    // ─────────────────────────────────────────────────────────────────────────

    @AuraEnabled
    public static StageResult recordIncomeVerification(Id applicationId, IncomeVerificationRequest req) {
        try {
            Loan_Application__c app = [
                SELECT Primary_Applicant__c FROM Loan_Application__c
                WHERE Id = :applicationId WITH USER_MODE LIMIT 1
            ];

            update as user new LOS_Applicant__c(
                Id = app.Primary_Applicant__c,
                Monthly_Income__c = req.verifiedMonthlyIncome,
                Annual_Income__c  = req.verifiedMonthlyIncome * 12,
                Employer_Name__c  = req.employerName ?? '',
                Employment_Type__c= req.employmentType ?? 'Salaried'
            );

            String nextStage = advanceStageInternal(applicationId);
            return okResult(
                'Income verified: ₹' + req.verifiedMonthlyIncome.setScale(0) + '/month.', nextStage
            );
        } catch (Exception e) {
            throw new AuraHandledException('Income verification failed: ' + e.getMessage());
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 9. CREDIT ASSESSMENT STAGE
    // ─────────────────────────────────────────────────────────────────────────

    @AuraEnabled
    public static StageResult saveAssessment(Id applicationId, AssessmentRequest req) {
        try {
            List<Credit_Assessment__c> existing = [
                SELECT Id FROM Credit_Assessment__c
                WHERE Loan_Application__c = :applicationId
                WITH USER_MODE LIMIT 1
            ];

            Credit_Assessment__c ca;
            if (!existing.isEmpty()) {
                ca = new Credit_Assessment__c(Id = existing[0].Id);
            } else {
                ca = new Credit_Assessment__c(Loan_Application__c = applicationId);
            }

            ca.Bureau_Score__c     = req.bureauScore;
            ca.FOIR__c             = req.foir;
            ca.DTI__c              = req.dti;
            ca.Eligible_Amount__c  = req.eligibleAmount;
            ca.Eligibility_Status__c = req.eligibilityStatus;
            ca.Assessment_Notes__c = req.notes;
            ca.Assessed_By__c      = UserInfo.getUserId();
            ca.Assessment_Date__c  = DateTime.now();
            ca.Internal_Risk_Score__c = req.internalScore;

            if (!existing.isEmpty()) { update as user ca; } else { insert as user ca; }

            update as user new Loan_Application__c(
                Id = applicationId,
                Is_Eligible__c = req.eligibilityStatus == 'Eligible',
                Eligibility_Notes__c = req.notes
            );

            String nextStage = req.eligibilityStatus == 'Eligible' ? advanceStageInternal(applicationId) : null;
            return okResult(
                'Assessment saved. Status: ' + req.eligibilityStatus, nextStage
            );
        } catch (Exception e) {
            throw new AuraHandledException('Assessment save failed: ' + e.getMessage());
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 10. UNDERWRITING STAGE
    // ─────────────────────────────────────────────────────────────────────────

    @AuraEnabled
    public static StageResult saveUnderwritingDecision(Id applicationId, UnderwritingRequest req) {
        try {
            List<Underwriting_Decision__c> existing = [
                SELECT Id FROM Underwriting_Decision__c
                WHERE Loan_Application__c = :applicationId
                WITH USER_MODE LIMIT 1
            ];

            Underwriting_Decision__c uw;
            if (!existing.isEmpty()) {
                uw = new Underwriting_Decision__c(Id = existing[0].Id);
            } else {
                uw = new Underwriting_Decision__c(Loan_Application__c = applicationId);
            }

            uw.Decision__c              = req.decision;
            uw.Risk_Grade__c            = req.riskGrade;
            uw.Recommended_Amount__c    = req.recommendedAmount;
            uw.Recommended_Rate__c      = req.recommendedRate;
            uw.Recommended_Tenure__c    = req.recommendedTenure;
            uw.Conditions__c            = req.conditions;
            uw.Exceptions__c            = req.exceptions;
            uw.Rejection_Reason__c      = req.rejectionReason;
            uw.Notes__c                 = req.notes;
            uw.Underwriter__c           = UserInfo.getUserId();
            uw.Decision_Date__c         = DateTime.now();

            if (!existing.isEmpty()) { update as user uw; } else { insert as user uw; }

            String nextStage = null;
            if (req.decision == 'Approved' || req.decision == 'Approved with Conditions') {
                nextStage = advanceStageInternal(applicationId);
            } else if (req.decision == 'Rejected') {
                APP_SERVICE.rejectApplication(applicationId, req.rejectionReason);
                nextStage = 'Rejected';
            }

            return okResult('Underwriting decision recorded: ' + req.decision, nextStage);
        } catch (Exception e) {
            throw new AuraHandledException('Underwriting failed: ' + e.getMessage());
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 11. APPROVAL STAGE
    // ─────────────────────────────────────────────────────────────────────────

    @AuraEnabled
    public static StageResult submitForApproval(Id applicationId, String comment) {
        try {
            Boolean success = new ApprovalEngine().submitForApproval(applicationId, comment);
            return okResult('Application submitted to approval queue.', 'Approval');
        } catch (Exception e) {
            throw new AuraHandledException('Approval submission failed: ' + e.getMessage());
        }
    }

    @AuraEnabled
    public static StageResult recordApprovalOutcome(Id applicationId, String outcome, String remarks) {
        try {
            String newStage  = outcome == 'Approved' ? 'Sanction' : 'Rejected';
            String newStatus = outcome == 'Approved' ? 'Approved' : 'Rejected';

            update as user new Loan_Application__c(
                Id = applicationId,
                Application_Stage__c  = newStage,
                Application_Status__c = newStatus,
                Rejection_Reason__c   = outcome == 'Rejected' ? remarks : null
            );

            return okResult('Approval outcome recorded: ' + outcome, newStage);
        } catch (Exception e) {
            throw new AuraHandledException('Outcome recording failed: ' + e.getMessage());
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 12. SANCTION STAGE
    // ─────────────────────────────────────────────────────────────────────────

    @AuraEnabled
    public static StageResult processSanction(Id applicationId, SanctionRequest req) {
        try {
            Id offerId = APP_SERVICE.recordSanction(
                applicationId, req.amount, req.tenureMonths, req.interestRate, req.conditions
            );
            return okResult(
                'Loan offer created. EMI: ₹' + EMICalculator.calculateEMI(req.amount, req.interestRate, req.tenureMonths).setScale(0),
                'Sanction'
            );
        } catch (Exception e) {
            throw new AuraHandledException('Sanction processing failed: ' + e.getMessage());
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 13. E-SIGN STAGE
    // ─────────────────────────────────────────────────────────────────────────

    @AuraEnabled
    public static StageResult recordESignStatus(Id applicationId, String eSignStatus, String referenceId) {
        try {
            List<Loan_Offer__c> offers = [
                SELECT Id FROM Loan_Offer__c
                WHERE Loan_Application__c = :applicationId
                WITH USER_MODE
                ORDER BY CreatedDate DESC LIMIT 1
            ];

            if (!offers.isEmpty()) {
                update as user new Loan_Offer__c(Id = offers[0].Id, E_Sign_Status__c = eSignStatus);
            }

            if (eSignStatus == 'Signed') {
                String nextStage = advanceStageInternal(applicationId);
                return okResult('E-Sign complete. Reference: ' + referenceId, nextStage);
            }
            return okResult('E-Sign status updated: ' + eSignStatus, null);
        } catch (Exception e) {
            throw new AuraHandledException('E-Sign update failed: ' + e.getMessage());
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 14. DISBURSEMENT STAGE
    // ─────────────────────────────────────────────────────────────────────────

    @AuraEnabled
    public static StageResult processDisbursement(Id applicationId, DisbursementRequest req) {
        try {
            Id disbId = APP_SERVICE.recordDisbursement(
                applicationId, req.amount, req.mode,
                req.beneficiaryAccount, req.ifsc, req.trancheNumber
            );
            return okResult(
                'Disbursement of ₹' + req.amount.setScale(0) + ' initiated via ' + req.mode + '.', 'Disbursement'
            );
        } catch (Exception e) {
            throw new AuraHandledException('Disbursement failed: ' + e.getMessage());
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 15. GENERIC STAGE ADVANCE
    // ─────────────────────────────────────────────────────────────────────────

    @AuraEnabled
    public static StageResult advanceToNextStage(Id applicationId) {
        try {
            String next = advanceStageInternal(applicationId);
            return okResult('Moved to ' + (next ?? 'final stage'), next);
        } catch (Exception e) {
            throw new AuraHandledException('Stage advance failed: ' + e.getMessage());
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 16. UTILITIES
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * @description Returns the list of distinct statuses and categories for filter dropdowns.
     */
    @AuraEnabled(cacheable=true)
    public static FilterOptions getFilterOptions() {
        FilterOptions opts = new FilterOptions();
        opts.statuses   = new List<String>{ 'All', 'Draft', 'Submitted', 'In Progress', 'Pending Approval', 'Approved', 'Rejected', 'Disbursed' };
        opts.categories = new List<String>{ 'All', 'Home Loans', 'Personal Loans', 'Auto Loans', 'Commercial Loans', 'Agriculture Loans', 'Retail Loans' };
        opts.assignees  = new List<String>{ 'All', 'Mine' };
        return opts;
    }

    @AuraEnabled(cacheable=false)
    public static Map<String, Object> getDocumentSummary(Id applicationId) {
        try {
            return getDocumentSummaryInternal(applicationId);
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Private helpers
    // ─────────────────────────────────────────────────────────────────────────

    private static String advanceStageInternal(Id applicationId) {
        Loan_Application__c app = [
            SELECT Loan_Product__c FROM Loan_Application__c WHERE Id = :applicationId WITH USER_MODE LIMIT 1
        ];
        Loan_Product_Master__c product = PROD_SELECTOR.selectByIdWithRules(app.Loan_Product__c);
        return WF_ENGINE.advanceToNextStage(applicationId, product);
    }

    private static Map<String, Object> getDocumentSummaryInternal(Id applicationId) {
        Map<String, Object> summary = new Map<String, Object>{
            'total' => 0, 'pending' => 0, 'submitted' => 0, 'approved' => 0, 'rejected' => 0
        };
        Integer total = 0;
        for (AggregateResult ar : [
            SELECT Status__c s, COUNT(Id) cnt
            FROM Document_Checklist__c
            WHERE Loan_Application__c = :applicationId
            WITH USER_MODE
            GROUP BY Status__c
        ]) {
            String s = ((String) ar.get('s'))?.toLowerCase();
            Integer cnt = (Integer) ar.get('cnt');
            total += cnt;
            if (summary.containsKey(s)) summary.put(s, cnt);
        }
        summary.put('total', total);
        summary.put('allComplete', (Integer) summary.get('pending') == 0 && total > 0);
        return summary;
    }

    private static String deriveStatusCss(String status) {
        Map<String, String> cssMap = new Map<String, String>{
            'Submitted'       => 'los-status-submitted',
            'In Progress'     => 'los-status-progress',
            'Pending Approval'=> 'los-status-pending',
            'Approved'        => 'los-status-approved',
            'Disbursed'       => 'los-status-disbursed',
            'Rejected'        => 'los-status-rejected'
        };
        return cssMap.get(status) ?? 'los-status-default';
    }

    private static List<String> resolveStageActions(String stage, Boolean isSecured) {
        Map<String, List<String>> actionMap = new Map<String, List<String>>{
            'Application'          => new List<String>{ 'advance', 'reject' },
            'KYC'                  => new List<String>{ 'kyc', 'reject' },
            'Document Collection'  => new List<String>{ 'documents', 'advance', 'reject' },
            'Credit Bureau'        => new List<String>{ 'bureau', 'reject' },
            'Income Verification'  => new List<String>{ 'income', 'reject' },
            'Gold Appraisal'       => new List<String>{ 'gold', 'reject' },
            'Property Evaluation'  => new List<String>{ 'property', 'reject' },
            'Legal Verification'   => new List<String>{ 'advance', 'reject' },
            'Technical Verification'=>new List<String>{ 'advance', 'reject' },
            'GST Verification'     => new List<String>{ 'gst', 'reject' },
            'Bank Statement Analysis'=>new List<String>{ 'bank', 'reject' },
            'Financial Assessment' => new List<String>{ 'advance', 'reject' },
            'Collateral Review'    => new List<String>{ 'advance', 'reject' },
            'Credit Assessment'    => new List<String>{ 'assessment', 'reject' },
            'Underwriting'         => new List<String>{ 'underwriting' },
            'Approval'             => new List<String>{ 'approval' },
            'Sanction'             => new List<String>{ 'sanction' },
            'E-Sign'               => new List<String>{ 'esign' },
            'Mortgage Creation'    => new List<String>{ 'advance' },
            'Disbursement'         => new List<String>{ 'disbursement' }
        };
        return actionMap.get(stage) ?? new List<String>{ 'advance' };
    }

    // ─────────────────────────────────────────────────────────────────────────
    // DTOs & Wrappers
    // ─────────────────────────────────────────────────────────────────────────

    public class ApplicationContext {
        @AuraEnabled public Loan_Application__c application { get; set; }
        @AuraEnabled public List<WorkflowEngine.StageStatus> stageProgress { get; set; }
        @AuraEnabled public String currentStage { get; set; }
        @AuraEnabled public String workflowType { get; set; }
        @AuraEnabled public Boolean isSecured { get; set; }
        @AuraEnabled public ApprovalEngine.ApprovalDecision approvalDecision { get; set; }
        @AuraEnabled public Map<String, Object> docSummary { get; set; }
        @AuraEnabled public List<String> stageActions { get; set; }
    }

    public class ApplicationListItem {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public String applicationNumber { get; set; }
        @AuraEnabled public String productName { get; set; }
        @AuraEnabled public String category { get; set; }
        @AuraEnabled public String applicantName { get; set; }
        @AuraEnabled public String applicantMobile { get; set; }
        @AuraEnabled public String stage { get; set; }
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public Decimal requestedAmount { get; set; }
        @AuraEnabled public DateTime submissionDate { get; set; }
        @AuraEnabled public String assignedTo { get; set; }
        @AuraEnabled public String recordType { get; set; }
        @AuraEnabled public String statusCss { get; set; }
    }

    public class StageResult {
        @AuraEnabled public Boolean success { get; set; }
        @AuraEnabled public String message { get; set; }
        @AuraEnabled public String nextStage { get; set; }

    }

    private static StageResult okResult(String msg, String next) {
        StageResult r = new StageResult();
        r.success = true;
        r.message = msg;
        r.nextStage = next;
        return r;
    }

    public class FilterOptions {
        @AuraEnabled public List<String> statuses { get; set; }
        @AuraEnabled public List<String> categories { get; set; }
        @AuraEnabled public List<String> assignees { get; set; }
    }

    public class KYCRequest {
        @AuraEnabled public Boolean verified { get; set; }
        @AuraEnabled public Integer creditScore { get; set; }
        @AuraEnabled public String remarks { get; set; }
    }

    public class BureauRequest {
        @AuraEnabled public Integer bureauScore { get; set; }
        @AuraEnabled public String bureauName { get; set; }
        @AuraEnabled public Integer activeLoans { get; set; }
        @AuraEnabled public Integer enquiries6M { get; set; }
        @AuraEnabled public Integer dpd30 { get; set; }
        @AuraEnabled public Integer dpd90 { get; set; }
    }

    public class GoldAppraisalRequest {
        @AuraEnabled public Decimal marketValue { get; set; }
        @AuraEnabled public Decimal weightGrams { get; set; }
        @AuraEnabled public Decimal purityKarats { get; set; }
        @AuraEnabled public Decimal ltvPercent { get; set; }
        @AuraEnabled public String appraisalAgency { get; set; }
    }

    public class PropertyValuationRequest {
        @AuraEnabled public String collateralType { get; set; }
        @AuraEnabled public Decimal marketValue { get; set; }
        @AuraEnabled public Decimal distressValue { get; set; }
        @AuraEnabled public Decimal ltvPercent { get; set; }
        @AuraEnabled public String valuationAgency { get; set; }
        @AuraEnabled public String propertyAddress { get; set; }
    }

    public class GSTVerificationRequest {
        @AuraEnabled public String gstin { get; set; }
        @AuraEnabled public Decimal annualTurnover { get; set; }
        @AuraEnabled public String filingStatus { get; set; }
    }

    public class BankStatementRequest {
        @AuraEnabled public Decimal avgMonthlyCredit { get; set; }
        @AuraEnabled public Decimal avgBankBalance { get; set; }
        @AuraEnabled public Integer monthsAnalysed { get; set; }
        @AuraEnabled public Integer chequeReturns { get; set; }
    }

    public class IncomeVerificationRequest {
        @AuraEnabled public Decimal verifiedMonthlyIncome { get; set; }
        @AuraEnabled public String employerName { get; set; }
        @AuraEnabled public String employmentType { get; set; }
    }

    public class AssessmentRequest {
        @AuraEnabled public Integer bureauScore { get; set; }
        @AuraEnabled public Decimal foir { get; set; }
        @AuraEnabled public Decimal dti { get; set; }
        @AuraEnabled public Decimal eligibleAmount { get; set; }
        @AuraEnabled public String eligibilityStatus { get; set; }
        @AuraEnabled public Decimal internalScore { get; set; }
        @AuraEnabled public String notes { get; set; }
    }

    public class UnderwritingRequest {
        @AuraEnabled public String decision { get; set; }
        @AuraEnabled public String riskGrade { get; set; }
        @AuraEnabled public Decimal recommendedAmount { get; set; }
        @AuraEnabled public Decimal recommendedRate { get; set; }
        @AuraEnabled public Integer recommendedTenure { get; set; }
        @AuraEnabled public String conditions { get; set; }
        @AuraEnabled public String exceptions { get; set; }
        @AuraEnabled public String rejectionReason { get; set; }
        @AuraEnabled public String notes { get; set; }
    }

    public class SanctionRequest {
        @AuraEnabled public Decimal amount { get; set; }
        @AuraEnabled public Integer tenureMonths { get; set; }
        @AuraEnabled public Decimal interestRate { get; set; }
        @AuraEnabled public String conditions { get; set; }
    }

    public class DisbursementRequest {
        @AuraEnabled public Decimal amount { get; set; }
        @AuraEnabled public String mode { get; set; }
        @AuraEnabled public String beneficiaryAccount { get; set; }
        @AuraEnabled public String ifsc { get; set; }
        @AuraEnabled public Integer trancheNumber { get; set; }
    }

    public class LoanOriginationException extends Exception {}
}
