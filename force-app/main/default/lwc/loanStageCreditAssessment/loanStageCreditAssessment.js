import { LightningElement, api, track } from 'lwc';
import saveAssessment from '@salesforce/apex/LoanProcessingController.saveAssessment';

export default class LoanStageCreditAssessment extends LightningElement {

    @api applicationId;
    @api appContext;
    @track isProcessing = false;
    @track form = {
        bureauScore: null, internalScore: null, foir: null,
        dti: null, eligibleAmount: null, eligibilityStatus: 'Eligible', notes: ''
    };

    get app()            { return this.appContext?.application; }
    get applicant()      { return this.app?.Primary_Applicant__r; }
    get bureauScore()    { return this.applicant?.Credit_Score__c ?? '—'; }
    get monthlyIncome()  { return this.applicant?.Monthly_Income__c; }
    get requestedAmountFmt() { return this.fmt(this.app?.Requested_Amount__c); }
    get monthlyIncomeFmt()   { return this.fmt(this.monthlyIncome); }
    get annualIncomeFmt()    { return this.fmt(this.applicant?.Annual_Income__c); }
    get showMetrics()         { return !!(this.form.foir && this.form.eligibleAmount); }
    get eligibleAmtFmt()     { return this.fmt(this.form.eligibleAmount); }

    get maxEMIFmt() {
        const income = this.monthlyIncome || 0;
        const foir = parseFloat(this.form.foir) || 50;
        return this.fmt(income * (foir / 100));
    }

    get eligibilityOptions() {
        return [
            { label: 'Eligible', value: 'Eligible' },
            { label: 'Conditional', value: 'Conditional' },
            { label: 'Not Eligible', value: 'Not Eligible' }
        ];
    }

    get foirStatus() {
        const f = parseFloat(this.form.foir) || 0;
        if (f <= 40) return { cardCss: 'los-ca-metric-card los-ca-metric-card--pass', badgeCss: 'los-ri--pass', label: 'Healthy' };
        if (f <= 55) return { cardCss: 'los-ca-metric-card los-ca-metric-card--warn', badgeCss: 'los-ri--warn', label: 'Acceptable' };
        return { cardCss: 'los-ca-metric-card los-ca-metric-card--fail', badgeCss: 'los-ri--fail', label: 'High Risk' };
    }

    get eligibleStatus() {
        const e = this.form.eligibilityStatus;
        if (e === 'Eligible')    return { cardCss: 'los-ca-metric-card los-ca-metric-card--pass', badgeCss: 'los-ri--pass', label: 'Eligible' };
        if (e === 'Conditional') return { cardCss: 'los-ca-metric-card los-ca-metric-card--warn', badgeCss: 'los-ri--warn', label: 'Conditional' };
        return { cardCss: 'los-ca-metric-card los-ca-metric-card--fail', badgeCss: 'los-ri--fail', label: 'Not Eligible' };
    }

    handleChange(e) {
        this.form = { ...this.form, [e.target.name]: e.target.value };
        if (e.target.name === 'bureauScore' && !this.form.internalScore) {
            const score = parseInt(e.target.value, 10) || 0;
            this.form = { ...this.form, internalScore: Math.round((score - 300) / 600 * 100) };
        }
    }

    async handleSave() {
        this.isProcessing = true;
        try {
            const result = await saveAssessment({
                applicationId: this.applicationId,
                req: {
                    bureauScore:       parseInt(this.form.bureauScore, 10) || null,
                    internalScore:     parseFloat(this.form.internalScore) || null,
                    foir:              parseFloat(this.form.foir) || null,
                    dti:               parseFloat(this.form.dti) || null,
                    eligibleAmount:    parseFloat(this.form.eligibleAmount) || null,
                    eligibilityStatus: this.form.eligibilityStatus,
                    notes:             this.form.notes
                }
            });
            this.dispatchEvent(new CustomEvent('assessmentsaved', {
                detail: { message: result.message, nextStage: result.nextStage, variant: 'success' },
                bubbles: true
            }));
        } catch (err) {
            this.dispatchEvent(new CustomEvent('assessmentsaved', {
                detail: { message: err.body?.message || 'Assessment save failed.', variant: 'error' },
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
