import { LightningElement, api, track } from 'lwc';
import processKYC from '@salesforce/apex/LoanProcessingController.processKYC';

export default class LoanStageKYC extends LightningElement {

    @api applicationId;
    @api appContext;

    @track isVerified = true;
    @track creditScore = null;
    @track remarks = '';
    @track isProcessing = false;

    get app()            { return this.appContext?.application; }
    get applicant()      { return this.app?.Primary_Applicant__r; }
    get applicantName()  { return this.applicant?.Name ?? '—'; }
    get applicantType()  { return this.applicant?.Applicant_Type__c ?? '—'; }
    get applicantMobile(){ return this.applicant?.Mobile__c ?? '—'; }
    get applicantPAN()   { return this.applicant?.PAN__c ?? '—'; }
    get applicantDOB()   { return this.applicant?.Date_of_Birth__c ?? '—'; }

    get verifiedLabel() {
        return this.isVerified
            ? { text: 'Verified', css: 'los-kyc-status los-kyc-status--verified' }
            : { text: 'Not Verified', css: 'los-kyc-status los-kyc-status--failed' };
    }

    get scoreFillStyle() {
        const pct = Math.max(0, Math.min(100, ((this.creditScore - 300) / 600) * 100));
        const color = this.creditScore >= 750 ? '#2e844a' : this.creditScore >= 600 ? '#e6a817' : '#ba0517';
        return `width: ${pct}%; background: ${color};`;
    }

    get scoreMarkerStyle() {
        const pct = Math.max(0, Math.min(100, ((this.creditScore - 300) / 600) * 100));
        return `left: calc(${pct}% - 6px);`;
    }

    get scoreBarStyle() { return ''; }

    get scoreLabel() {
        const s = parseInt(this.creditScore, 10);
        if (!s) return '';
        if (s >= 800) return `${s} – Excellent`;
        if (s >= 750) return `${s} – Very Good`;
        if (s >= 700) return `${s} – Good`;
        if (s >= 600) return `${s} – Fair`;
        return `${s} – Poor`;
    }

    handleVerifiedChange(e) { this.isVerified = e.target.checked; }
    handleScoreChange(e)    { this.creditScore = e.target.value; }
    handleRemarksChange(e)  { this.remarks = e.target.value; }

    async handleSave() {
        this.isProcessing = true;
        try {
            const result = await processKYC({
                applicationId: this.applicationId,
                req: { verified: this.isVerified, creditScore: parseInt(this.creditScore, 10) || null, remarks: this.remarks }
            });
            this.dispatchEvent(new CustomEvent('kcycomplete', {
                detail: { message: result.message, nextStage: result.nextStage, variant: 'success' },
                bubbles: true
            }));
        } catch (err) {
            this.dispatchEvent(new CustomEvent('kcycomplete', {
                detail: { message: err.body?.message || 'KYC save failed.', variant: 'error' },
                bubbles: true
            }));
        } finally {
            this.isProcessing = false;
        }
    }
}
