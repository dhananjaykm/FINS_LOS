import { LightningElement, api, track } from 'lwc';
import processDisbursement from '@salesforce/apex/LoanProcessingController.processDisbursement';

const MODE_OPTIONS = [
    { label: 'NEFT', value: 'NEFT' },
    { label: 'RTGS', value: 'RTGS' },
    { label: 'Cheque', value: 'Cheque' },
    { label: 'Demand Draft', value: 'Demand Draft' },
    { label: 'Cash', value: 'Cash' }
];

const PRE_CHECKS = [
    { label: 'Sanction letter signed by borrower', checked: false },
    { label: 'Loan agreement executed', checked: false },
    { label: 'PDCs / eMandate collected', checked: false },
    { label: 'Insurance policy verified (if applicable)', checked: false },
    { label: 'KYC documents in file', checked: false }
];

export default class LoanStageDisbursement extends LightningElement {

    @api applicationId;
    @api appContext;
    @track isProcessing = false;
    @track disbType = 'full';
    @track preCheckItems = PRE_CHECKS.map(i => ({ ...i }));
    @track form = { amount: null, mode: 'NEFT', beneficiaryAccount: '', ifsc: '', trancheNumber: 1 };

    connectedCallback() {
        const offer = this.offer;
        if (offer) this.form = { ...this.form, amount: offer.Sanctioned_Amount__c };
    }

    get offer()              { return this.appContext?.application?.Loan_Offers__r?.[0]; }
    get sanctionedAmountFmt(){ return this.fmt(this.offer?.Sanctioned_Amount__c); }
    get emiFmt()             { return this.fmt(this.offer?.EMI_Amount__c); }
    get interestRate()       { return this.offer?.Interest_Rate__c ?? this.appContext?.application?.Interest_Rate__c ?? '—'; }
    get tenure()             { return this.offer?.Tenure_Months__c ?? this.appContext?.application?.Sanction_Tenure_Months__c ?? '—'; }
    get isPartial()          { return this.disbType === 'partial'; }
    get modeOptions()        { return MODE_OPTIONS; }

    get fullBtn()    { return `los-tranche-btn ${this.disbType === 'full' ? 'los-tranche-btn--active' : ''}`; }
    get partialBtn() { return `los-tranche-btn ${this.disbType === 'partial' ? 'los-tranche-btn--active' : ''}`; }

    handleTypeChange(e) {
        this.disbType = e.currentTarget.dataset.type;
        if (this.disbType === 'full') {
            this.form = { ...this.form, amount: this.offer?.Sanctioned_Amount__c, trancheNumber: 1 };
        }
    }

    handleChange(e) { this.form = { ...this.form, [e.target.name]: e.target.value }; }

    handleCheckItem(e) {
        const lbl = e.currentTarget.dataset.label;
        this.preCheckItems = this.preCheckItems.map(i =>
            i.label === lbl ? { ...i, checked: e.target.checked } : i
        );
    }

    async handleSave() {
        this.isProcessing = true;
        try {
            const result = await processDisbursement({
                applicationId: this.applicationId,
                req: {
                    amount:             parseFloat(this.form.amount) || null,
                    mode:               this.form.mode,
                    beneficiaryAccount: this.form.beneficiaryAccount,
                    ifsc:               this.form.ifsc,
                    trancheNumber:      parseInt(this.form.trancheNumber, 10) || 1
                }
            });
            this.dispatchEvent(new CustomEvent('disbursementcomplete', {
                detail: { message: result.message, nextStage: result.nextStage, variant: 'success' },
                bubbles: true
            }));
        } catch (err) {
            this.dispatchEvent(new CustomEvent('disbursementcomplete', {
                detail: { message: err.body?.message || 'Disbursement failed.', variant: 'error' },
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
