import { LightningElement, api, track } from 'lwc';
import saveUnderwritingDecision from '@salesforce/apex/LoanProcessingController.saveUnderwritingDecision';

const DECISIONS = [
    { label: 'Approved', value: 'Approved' },
    { label: 'Approved with Conditions', value: 'Approved with Conditions' },
    { label: 'Deferred', value: 'Deferred' },
    { label: 'Rejected', value: 'Rejected' }
];

const GRADES = [
    { label: 'A+', value: 'A+' }, { label: 'A', value: 'A' }, { label: 'B+', value: 'B+' },
    { label: 'B', value: 'B' }, { label: 'C', value: 'C' }, { label: 'D', value: 'D' }
];

export default class LoanStageUnderwriting extends LightningElement {

    @api applicationId;
    @api appContext;
    @track isProcessing = false;
    @track selectedGrade = 'B+';
    @track selectedDecision = 'Approved';
    @track form = {
        recommendedAmount: null, recommendedRate: null, recommendedTenure: null,
        conditions: '', exceptions: '', rejectionReason: '', notes: ''
    };

    connectedCallback() {
        const app = this.appContext?.application;
        if (app) {
            this.form = {
                ...this.form,
                recommendedAmount: app.Requested_Amount__c,
                recommendedRate:   app.Loan_Product__r?.Interest_Rate__c,
                recommendedTenure: app.Requested_Tenure_Months__c
            };
        }
    }

    get riskGrades() {
        return GRADES.map(g => ({
            ...g,
            css: `los-grade-btn los-grade-btn--${g.value.replace('+', 'plus')} ${g.value === this.selectedGrade ? 'los-grade-btn--active' : ''}`
        }));
    }

    get decisionOptions() {
        return DECISIONS.map(d => ({
            ...d,
            checked: d.value === this.selectedDecision,
            css: `los-decision-option ${d.value === this.selectedDecision ? 'los-decision-option--active' : ''} ${d.value === 'Rejected' ? 'los-decision-option--reject' : ''}`
        }));
    }

    get isRejected()  { return this.selectedDecision === 'Rejected'; }
    get saveLabel()   { return this.isRejected ? 'Submit Rejection' : 'Submit Decision'; }
    get saveVariant() { return this.isRejected ? 'destructive' : 'brand'; }

    get showEMI() {
        return this.form.recommendedAmount && this.form.recommendedRate && this.form.recommendedTenure;
    }

    get computedEMI() {
        const p = parseFloat(this.form.recommendedAmount) || 0;
        const r = (parseFloat(this.form.recommendedRate) || 0) / 12 / 100;
        const n = parseInt(this.form.recommendedTenure, 10) || 1;
        if (!p || !r) return '—';
        const emi = p * r * Math.pow(1 + r, n) / (Math.pow(1 + r, n) - 1);
        return '₹' + Math.round(emi).toLocaleString('en-IN');
    }

    handleGradeSelect(e) { this.selectedGrade = e.currentTarget.dataset.grade; }
    handleDecisionChange(e) { this.selectedDecision = e.target.value; }
    handleChange(e) { this.form = { ...this.form, [e.target.name]: e.target.value }; }

    async handleSave() {
        this.isProcessing = true;
        try {
            const result = await saveUnderwritingDecision({
                applicationId: this.applicationId,
                req: {
                    decision:            this.selectedDecision,
                    riskGrade:           this.selectedGrade,
                    recommendedAmount:   parseFloat(this.form.recommendedAmount) || null,
                    recommendedRate:     parseFloat(this.form.recommendedRate)   || null,
                    recommendedTenure:   parseInt(this.form.recommendedTenure, 10) || null,
                    conditions:          this.form.conditions,
                    exceptions:          this.form.exceptions,
                    rejectionReason:     this.form.rejectionReason,
                    notes:               this.form.notes
                }
            });
            this.dispatchEvent(new CustomEvent('decisionsaved', {
                detail: { message: result.message, nextStage: result.nextStage, variant: 'success' },
                bubbles: true
            }));
        } catch (err) {
            this.dispatchEvent(new CustomEvent('decisionsaved', {
                detail: { message: err.body?.message || 'Underwriting save failed.', variant: 'error' },
                bubbles: true
            }));
        } finally {
            this.isProcessing = false;
        }
    }
}
