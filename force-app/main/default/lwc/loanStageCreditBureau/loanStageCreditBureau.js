import { LightningElement, api, track } from 'lwc';
import pullCreditBureau from '@salesforce/apex/LoanProcessingController.pullCreditBureau';

const BUREAUS = [
    { label: 'CIBIL', value: 'CIBIL' },
    { label: 'Experian', value: 'Experian' },
    { label: 'Equifax', value: 'Equifax' },
    { label: 'CRIF High Mark', value: 'CRIF' }
];

export default class LoanStageCreditBureau extends LightningElement {

    @api applicationId;
    @api appContext;

    @track selectedBureau = 'CIBIL';
    @track isProcessing = false;
    @track form = { bureauScore: null, activeLoans: 0, enquiries6M: 0, dpd30: 0, dpd90: 0 };

    get bureauOptions() {
        return BUREAUS.map(b => ({
            ...b,
            css: `los-bureau-tab ${b.value === this.selectedBureau ? 'los-bureau-tab--active' : ''}`
        }));
    }

    get showRiskGrid() { return this.form.bureauScore != null && this.form.bureauScore > 0; }

    get riskSignals() {
        const score = parseInt(this.form.bureauScore, 10) || 0;
        const enquiries = parseInt(this.form.enquiries6M, 10) || 0;
        const dpd90 = parseInt(this.form.dpd90, 10) || 0;
        const active = parseInt(this.form.activeLoans, 10) || 0;

        const scoreOk = score >= 700;
        const enquiryOk = enquiries <= 3;
        const dpdOk = dpd90 === 0;
        const activeOk = active <= 3;

        return [
            { label: 'Score', value: score, indicator: scoreOk ? 'Pass' : 'Fail', cardCss: `los-risk-card ${scoreOk ? 'los-risk-card--pass' : 'los-risk-card--fail'}`, indicatorCss: scoreOk ? 'los-ri--pass' : 'los-ri--fail' },
            { label: 'Enquiries', value: enquiries, indicator: enquiryOk ? 'Pass' : 'High', cardCss: `los-risk-card ${enquiryOk ? 'los-risk-card--pass' : 'los-risk-card--warn'}`, indicatorCss: enquiryOk ? 'los-ri--pass' : 'los-ri--warn' },
            { label: '90+ DPD', value: dpd90, indicator: dpdOk ? 'Clear' : 'Risk', cardCss: `los-risk-card ${dpdOk ? 'los-risk-card--pass' : 'los-risk-card--fail'}`, indicatorCss: dpdOk ? 'los-ri--pass' : 'los-ri--fail' },
            { label: 'Active Loans', value: active, indicator: activeOk ? 'OK' : 'High', cardCss: `los-risk-card ${activeOk ? 'los-risk-card--pass' : 'los-risk-card--warn'}`, indicatorCss: activeOk ? 'los-ri--pass' : 'los-ri--warn' }
        ];
    }

    handleBureauSelect(e) { this.selectedBureau = e.currentTarget.dataset.bureau; }
    handleChange(e)        { this.form = { ...this.form, [e.target.name]: e.target.value }; }

    async handleSave() {
        this.isProcessing = true;
        try {
            const result = await pullCreditBureau({
                applicationId: this.applicationId,
                req: {
                    bureauScore: parseInt(this.form.bureauScore, 10) || 0,
                    bureauName:  this.selectedBureau,
                    activeLoans: parseInt(this.form.activeLoans, 10) || 0,
                    enquiries6M: parseInt(this.form.enquiries6M, 10) || 0,
                    dpd30:       parseInt(this.form.dpd30, 10) || 0,
                    dpd90:       parseInt(this.form.dpd90, 10) || 0
                }
            });
            this.dispatchEvent(new CustomEvent('bureaupulled', {
                detail: { message: result.message, nextStage: result.nextStage, variant: 'success' },
                bubbles: true
            }));
        } catch (err) {
            this.dispatchEvent(new CustomEvent('bureaupulled', {
                detail: { message: err.body?.message || 'Bureau pull failed.', variant: 'error' },
                bubbles: true
            }));
        } finally {
            this.isProcessing = false;
        }
    }
}
