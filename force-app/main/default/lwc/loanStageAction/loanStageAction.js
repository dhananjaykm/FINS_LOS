import { LightningElement, api, track } from 'lwc';
import advanceToNextStage     from '@salesforce/apex/LoanProcessingController.advanceToNextStage';
import recordGoldAppraisal    from '@salesforce/apex/LoanProcessingController.recordGoldAppraisal';
import recordPropertyValuation from '@salesforce/apex/LoanProcessingController.recordPropertyValuation';
import recordGSTVerification  from '@salesforce/apex/LoanProcessingController.recordGSTVerification';
import recordBankStatementAnalysis from '@salesforce/apex/LoanProcessingController.recordBankStatementAnalysis';
import recordIncomeVerification from '@salesforce/apex/LoanProcessingController.recordIncomeVerification';
import submitForApproval      from '@salesforce/apex/LoanProcessingController.submitForApproval';
import recordApprovalOutcome  from '@salesforce/apex/LoanProcessingController.recordApprovalOutcome';
import recordESignStatus      from '@salesforce/apex/LoanProcessingController.recordESignStatus';

const STAGE_META = {
    'Application':            { icon: 'utility:new',         desc: 'Review initial application details and run eligibility check.',   advance: false },
    'KYC':                    { icon: 'utility:identity',    desc: 'Verify applicant identity through Aadhaar, PAN & CKYC.',          advance: false },
    'Credit Bureau':          { icon: 'utility:chart',       desc: 'Pull CIBIL/Experian/Equifax bureau report.',                       advance: false },
    'Document Collection':    { icon: 'utility:file',        desc: 'Collect and verify all required documents.',                       advance: true  },
    'Income Verification':    { icon: 'utility:currency',    desc: 'Verify income through salary slips, ITR, or Form 16.',            advance: false },
    'Gold Appraisal':         { icon: 'utility:events',      desc: 'Record gold weight, purity, and appraised market value.',         advance: false },
    'Property Evaluation':    { icon: 'utility:home',        desc: 'Record property market value and LTV.',                           advance: false },
    'Legal Verification':     { icon: 'utility:shield',      desc: 'Verify legal title, encumbrance & chain of documents.',           advance: true  },
    'Technical Verification': { icon: 'utility:settings',   desc: 'Technical site visit for property/vehicle verification.',          advance: true  },
    'GST Verification':       { icon: 'utility:company',     desc: 'Verify GSTIN and GST filing compliance.',                         advance: false },
    'Bank Statement Analysis':{ icon: 'utility:money',       desc: 'Analyse 6–12 months bank statements for cash flow.',             advance: false },
    'Financial Assessment':   { icon: 'utility:trending',    desc: 'Assess overall financial health, FOIR, and creditworthiness.',   advance: true  },
    'Collateral Review':      { icon: 'utility:lock',        desc: 'Final review of collateral valuation and legal status.',         advance: true  },
    'Credit Assessment':      { icon: 'utility:metrics',     desc: 'Run credit scoring, FOIR calculation, and eligibility decision.', advance: false },
    'Underwriting':           { icon: 'utility:decision',    desc: 'Underwriter reviews risk and issues credit decision.',            advance: false },
    'Approval':               { icon: 'utility:approval',    desc: 'Submit to approval authority based on loan amount.',              advance: false },
    'Sanction':               { icon: 'utility:check',       desc: 'Issue sanction letter with approved terms and EMI.',             advance: false },
    'E-Sign':                 { icon: 'utility:signature',   desc: 'Borrower e-signs sanction letter and loan agreement.',           advance: false },
    'Mortgage Creation':      { icon: 'utility:home',        desc: 'Create equitable/registered mortgage as per collateral type.',   advance: true  },
    'Disbursement':           { icon: 'utility:upload',      desc: 'Disburse sanctioned amount to borrower account.',                advance: false }
};

const TERMINAL_STAGES = ['Disbursed', 'Rejected', 'Cancelled', 'Closed'];

const STAGE_ADVANCE_ONLY = [
    'Legal Verification', 'Technical Verification', 'Financial Assessment',
    'Collateral Review', 'Mortgage Creation', 'Document Collection'
];

export default class LoanStageAction extends LightningElement {

    @api appContext;

    @track isProcessing = false;
    @track processingMessage = 'Processing…';
    @track showRejectModal = false;
    @track rejectReason = '';
    @track approvalComment = '';

    // Stage-specific forms
    @track goldForm = { weightGrams: null, purityKarats: '22', marketValue: null, ltvPercent: 75, appraisalAgency: '' };
    @track propertyForm = { collateralType: 'Residential Property', marketValue: null, distressValue: null, ltvPercent: 75, valuationAgency: '', propertyAddress: '' };
    @track gstForm = { gstin: '', annualTurnover: null, filingStatus: 'Regular' };
    @track bankForm = { avgMonthlyCredit: null, avgBankBalance: null, monthsAnalysed: 6, chequeReturns: 0 };
    @track incomeForm = { verifiedMonthlyIncome: null, employmentType: 'Salaried', employerName: '' };
    @track esignForm = { status: 'Sent', referenceId: '' };

    // ── Computed properties ───────────────────────────────────────────────────

    get applicationId()  { return this.appContext?.application?.Id; }
    get currentStage()   { return this.appContext?.currentStage ?? ''; }
    get stageActions()   { return this.appContext?.stageActions ?? []; }
    get approvalDecision(){ return this.appContext?.approvalDecision; }

    get stageIcon()        { return STAGE_META[this.currentStage]?.icon ?? 'utility:flow'; }
    get stageDescription() { return STAGE_META[this.currentStage]?.desc ?? 'Complete the required actions below.'; }

    get isTerminal()    { return TERMINAL_STAGES.includes(this.currentStage) || TERMINAL_STAGES.includes(this.appContext?.application?.Application_Status__c); }
    get terminalIcon()  { return this.currentStage === 'Rejected' ? 'utility:error' : 'utility:check'; }
    get terminalVariant(){ return this.currentStage === 'Rejected' ? 'error' : 'success'; }
    get terminalTitle() { return this.currentStage === 'Rejected' ? 'Application Rejected' : 'Processing Complete'; }
    get terminalMessage() {
        if (this.currentStage === 'Rejected')  return this.appContext?.application?.Rejection_Reason__c ?? 'Application has been declined.';
        if (this.currentStage === 'Disbursed') return 'Loan disbursement has been processed. Loan account is active.';
        return 'Application is in ' + this.currentStage + ' state.';
    }

    get canAdvance() { return this.stageActions.includes('advance') && !this.isTerminal; }
    get canReject()  { return this.stageActions.includes('reject') && !this.isTerminal; }

    get advanceLabel() {
        const next = this.getNextStageName();
        return next ? `Advance to ${next}` : 'Mark Complete';
    }

    get isApplication()       { return !this.isTerminal && this.currentStage === 'Application'; }
    get isKYC()               { return !this.isTerminal && this.stageActions.includes('kyc'); }
    get isCreditBureau()      { return !this.isTerminal && this.stageActions.includes('bureau'); }
    get isGoldAppraisal()     { return !this.isTerminal && this.stageActions.includes('gold'); }
    get isPropertyEvaluation(){ return !this.isTerminal && this.stageActions.includes('property'); }
    get isGSTVerification()   { return !this.isTerminal && this.stageActions.includes('gst'); }
    get isBankStatement()     { return !this.isTerminal && this.stageActions.includes('bank'); }
    get isIncomeVerification(){ return !this.isTerminal && this.stageActions.includes('income'); }
    get isCreditAssessment()  { return !this.isTerminal && this.stageActions.includes('assessment'); }
    get isUnderwriting()      { return !this.isTerminal && this.stageActions.includes('underwriting'); }
    get isApproval()          { return !this.isTerminal && this.stageActions.includes('approval'); }
    get isSanction()          { return !this.isTerminal && this.stageActions.includes('sanction'); }
    get isESign()             { return !this.isTerminal && this.stageActions.includes('esign'); }
    get isDisbursement()      { return !this.isTerminal && this.stageActions.includes('disbursement'); }
    get isGenericAdvance() {
        return !this.isTerminal &&
               !this.isApplication && !this.isKYC && !this.isCreditBureau &&
               !this.isGoldAppraisal && !this.isPropertyEvaluation && !this.isGSTVerification &&
               !this.isBankStatement && !this.isIncomeVerification && !this.isCreditAssessment &&
               !this.isUnderwriting && !this.isApproval && !this.isSanction && !this.isESign && !this.isDisbursement;
    }

    get evaluatedAmountFmt() {
        const n = this.appContext?.application?.Sanction_Amount__c ?? this.appContext?.application?.Requested_Amount__c;
        if (!n) return '—';
        return '₹' + Number(n).toLocaleString('en-IN');
    }

    // Application checklist
    get applicationChecklist() {
        const app = this.appContext?.application;
        return [
            { label: 'Product selected',      icon: 'utility:check', variant: 'success' },
            { label: 'Applicant profile complete', icon: app?.Primary_Applicant__c ? 'utility:check' : 'utility:warning', variant: app?.Primary_Applicant__c ? 'success' : 'warning' },
            { label: 'Requested amount filled', icon: app?.Requested_Amount__c ? 'utility:check' : 'utility:warning', variant: app?.Requested_Amount__c ? 'success' : 'warning' },
        ];
    }

    // Picklist options
    get goldPurityOptions() {
        return [{ label: '24K (99.9%)', value: '24' }, { label: '22K (91.6%)', value: '22' }, { label: '18K (75.0%)', value: '18' }];
    }
    get propertyTypeOptions() {
        return [
            { label: 'Residential Property', value: 'Residential Property' },
            { label: 'Commercial Property', value: 'Commercial Property' },
            { label: 'Plot', value: 'Plot' }
        ];
    }
    get gstFilingOptions() {
        return [{ label: 'Regular', value: 'Regular' }, { label: 'Composition', value: 'Composition' }, { label: 'Exempt', value: 'Exempt' }];
    }
    get employmentOptions() {
        return [{ label: 'Salaried', value: 'Salaried' }, { label: 'Self-Employed', value: 'Self-Employed' }, { label: 'Business', value: 'Business' }, { label: 'Farmer', value: 'Farmer' }];
    }
    get esignStatusOptions() {
        return [{ label: 'Pending', value: 'Pending' }, { label: 'Sent', value: 'Sent' }, { label: 'Signed', value: 'Signed' }, { label: 'Declined', value: 'Declined' }];
    }

    // ── Form change handlers ──────────────────────────────────────────────────
    handleGoldChange(e)     { this.goldForm     = { ...this.goldForm,     [e.target.name]: e.target.value }; }
    handlePropertyChange(e) { this.propertyForm = { ...this.propertyForm, [e.target.name]: e.target.value }; }
    handleGSTChange(e)      { this.gstForm      = { ...this.gstForm,      [e.target.name]: e.target.value }; }
    handleBankChange(e)     { this.bankForm     = { ...this.bankForm,     [e.target.name]: e.target.value }; }
    handleIncomeChange(e)   { this.incomeForm   = { ...this.incomeForm,   [e.target.name]: e.target.value }; }
    handleESignChange(e)    { this.esignForm    = { ...this.esignForm,    [e.target.name]: e.target.value }; }
    handleApprovalCommentChange(e) { this.approvalComment = e.target.value; }
    handleRejectReasonChange(e)    { this.rejectReason = e.target.value; }

    // ── Action handlers ───────────────────────────────────────────────────────

    async handleRunEligibility() {
        await this.runAction(
            () => advanceToNextStage({ applicationId: this.applicationId }),
            'Running eligibility check…', true
        );
    }

    async handleGenericAdvance() {
        await this.runAction(
            () => advanceToNextStage({ applicationId: this.applicationId }),
            'Advancing stage…', true
        );
    }

    async handleGoldAppraisal() {
        await this.runAction(
            () => recordGoldAppraisal({ applicationId: this.applicationId, req: this.goldForm }),
            'Recording gold appraisal…', true
        );
    }

    async handlePropertyValuation() {
        await this.runAction(
            () => recordPropertyValuation({ applicationId: this.applicationId, req: this.propertyForm }),
            'Recording property valuation…', true
        );
    }

    async handleGSTVerification() {
        await this.runAction(
            () => recordGSTVerification({ applicationId: this.applicationId, req: this.gstForm }),
            'Verifying GST details…', true
        );
    }

    async handleBankStatement() {
        await this.runAction(
            () => recordBankStatementAnalysis({ applicationId: this.applicationId, req: this.bankForm }),
            'Saving bank statement analysis…', true
        );
    }

    async handleIncomeVerification() {
        await this.runAction(
            () => recordIncomeVerification({ applicationId: this.applicationId, req: this.incomeForm }),
            'Confirming income…', true
        );
    }

    async handleSubmitApproval() {
        await this.runAction(
            () => submitForApproval({ applicationId: this.applicationId, comment: this.approvalComment }),
            'Submitting to approval queue…', true
        );
    }

    async handleDirectApprove() {
        await this.runAction(
            () => recordApprovalOutcome({ applicationId: this.applicationId, outcome: 'Approved', remarks: this.approvalComment }),
            'Recording approval outcome…', true
        );
    }

    async handleESign() {
        await this.runAction(
            () => recordESignStatus({ applicationId: this.applicationId, eSignStatus: this.esignForm.status, referenceId: this.esignForm.referenceId }),
            'Updating e-sign status…', true
        );
    }

    // ── Reject flow ───────────────────────────────────────────────────────────
    openRejectModal()  { this.showRejectModal = true; }
    closeRejectModal() { this.showRejectModal = false; this.rejectReason = ''; }

    async handleConfirmReject() {
        if (!this.rejectReason?.trim()) return;
        this.closeRejectModal();
        await this.runAction(
            () => recordApprovalOutcome({ applicationId: this.applicationId, outcome: 'Rejected', remarks: this.rejectReason }),
            'Rejecting application…', false
        );
        this.dispatchEvent(new CustomEvent('rejectapp', { bubbles: true }));
    }

    // ── Forwarded events from child stage panels ──────────────────────────────
    forwardActionComplete(event) {
        this.dispatchEvent(new CustomEvent('actioncomplete', {
            detail: event.detail,
            bubbles: true
        }));
    }

    // ── Core async runner ─────────────────────────────────────────────────────
    async runAction(apexFn, processingMsg = 'Processing…', emitComplete = true) {
        this.isProcessing = true;
        this.processingMessage = processingMsg;
        try {
            const result = await apexFn();
            if (emitComplete) {
                this.dispatchEvent(new CustomEvent('actioncomplete', {
                    detail: { message: result?.message ?? 'Done.', nextStage: result?.nextStage, variant: 'success' },
                    bubbles: true
                }));
            }
        } catch (err) {
            this.dispatchEvent(new CustomEvent('actioncomplete', {
                detail: { message: err.body?.message ?? err.message ?? 'An error occurred.', variant: 'error' },
                bubbles: true
            }));
        } finally {
            this.isProcessing = false;
        }
    }

    getNextStageName() {
        const stages = (this.appContext?.stageProgress ?? []).map(s => s.stageName);
        const idx = stages.indexOf(this.currentStage);
        return idx >= 0 && idx < stages.length - 1 ? stages[idx + 1] : null;
    }
}
