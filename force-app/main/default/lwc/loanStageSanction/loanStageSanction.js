import { LightningElement, api, track } from 'lwc';
import processSanction from '@salesforce/apex/LoanProcessingController.processSanction';

export default class LoanStageSanction extends LightningElement {

    @api applicationId;
    @api appContext;
    @track isProcessing = false;
    @track form = { amount: null, interestRate: null, tenureMonths: null, conditions: '' };

    connectedCallback() { this.prefillFromContext(); }
    renderedCallback()  { this.prefillFromContext(); }

    prefillFromContext() {
        const uw = this.underwriting;
        if (!uw || this.form.amount) return;
        this.form = {
            ...this.form,
            amount:       uw.Recommended_Amount__c ?? this.appContext?.application?.Requested_Amount__c,
            interestRate: uw.Recommended_Rate__c   ?? this.appContext?.application?.Loan_Product__r?.Interest_Rate__c,
            tenureMonths: uw.Recommended_Tenure__c ?? this.appContext?.application?.Requested_Tenure_Months__c,
            conditions:   uw.Conditions__c ?? ''
        };
    }

    get underwriting()       { return this.appContext?.application?.Underwriting_Decisions__r?.[0]; }
    get hasRecommendation()  { return !!this.underwriting?.Recommended_Amount__c; }
    get recAmountFmt()       { return this.fmt(this.underwriting?.Recommended_Amount__c); }
    get recRate()            { return this.underwriting?.Recommended_Rate__c; }
    get recTenure()          { return this.underwriting?.Recommended_Tenure__c; }

    get showEMI() { return !!(this.form.amount && this.form.interestRate && this.form.tenureMonths); }

    get computedEMI() {
        const emi = this.calcEMI(parseFloat(this.form.amount), parseFloat(this.form.interestRate), parseInt(this.form.tenureMonths, 10));
        return emi ? '₹' + Math.round(emi).toLocaleString('en-IN') : '—';
    }

    get totalInterest() {
        const p = parseFloat(this.form.amount) || 0;
        const n = parseInt(this.form.tenureMonths, 10) || 1;
        const emi = this.calcEMI(p, parseFloat(this.form.interestRate), n) || 0;
        return '₹' + Math.round(emi * n - p).toLocaleString('en-IN');
    }

    get totalPayment() {
        const p = parseFloat(this.form.amount) || 0;
        const n = parseInt(this.form.tenureMonths, 10) || 1;
        const emi = this.calcEMI(p, parseFloat(this.form.interestRate), n) || 0;
        return '₹' + Math.round(emi * n).toLocaleString('en-IN');
    }

    get processingFee() {
        return '₹' + Math.round((parseFloat(this.form.amount) || 0) * 0.01).toLocaleString('en-IN');
    }

    calcEMI(p, rate, n) {
        if (!p || !rate || !n) return 0;
        const r = rate / 12 / 100;
        return p * r * Math.pow(1 + r, n) / (Math.pow(1 + r, n) - 1);
    }

    handleChange(e) { this.form = { ...this.form, [e.target.name]: e.target.value }; }
    useRecommendedAmount()  { this.form = { ...this.form, amount: this.underwriting?.Recommended_Amount__c }; }
    useRecommendedRate()    { this.form = { ...this.form, interestRate: this.underwriting?.Recommended_Rate__c }; }
    useRecommendedTenure()  { this.form = { ...this.form, tenureMonths: this.underwriting?.Recommended_Tenure__c }; }

    async handleSave() {
        this.isProcessing = true;
        try {
            const result = await processSanction({
                applicationId: this.applicationId,
                req: {
                    amount:       parseFloat(this.form.amount)        || null,
                    interestRate: parseFloat(this.form.interestRate)  || null,
                    tenureMonths: parseInt(this.form.tenureMonths, 10) || null,
                    conditions:   this.form.conditions
                }
            });
            this.dispatchEvent(new CustomEvent('sanctioncomplete', {
                detail: { message: result.message, nextStage: result.nextStage, variant: 'success' },
                bubbles: true
            }));
        } catch (err) {
            this.dispatchEvent(new CustomEvent('sanctioncomplete', {
                detail: { message: err.body?.message || 'Sanction failed.', variant: 'error' },
                bubbles: true
            }));
        } finally {
            this.isProcessing = false;
        }
    }

    fmt(n) {
        if (n == null) return '—';
        if (n >= 10000000) return '₹' + (n / 10000000).toFixed(1) + 'Cr';
        if (n >= 100000)   return '₹' + (n / 100000).toFixed(1) + 'L';
        return '₹' + Number(n).toLocaleString('en-IN');
    }
}
