import { LightningElement, api, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getApplicationDetail from '@salesforce/apex/LoanApplicationController.getApplicationDetail';
import getApprovalDecision from '@salesforce/apex/LoanApplicationController.getApprovalDecision';
import recordSanction from '@salesforce/apex/LoanApplicationController.recordSanction';
import submitForApproval from '@salesforce/apex/LoanApplicationController.submitForApproval';
import rejectApplication from '@salesforce/apex/LoanApplicationController.rejectApplication';

export default class LoanOfferView extends LightningElement {
    @api applicationId;

    @track isLoading = false;
    @track application = null;
    @track approvalDecision = null;
    @track showRejectModal = false;
    @track rejectionReason = '';

    @track sanctionData = {
        amount: null,
        rate: null,
        tenure: null,
        conditions: ''
    };

    connectedCallback() {
        this.loadApplication();
    }

    async loadApplication() {
        if (!this.applicationId) return;
        this.isLoading = true;
        try {
            const [app, decision] = await Promise.all([
                getApplicationDetail({ applicationId: this.applicationId }),
                getApprovalDecision({ applicationId: this.applicationId })
            ]);
            this.application = app;
            this.approvalDecision = decision;

            // Pre-fill sanction data from application if available
            if (app.Sanction_Amount__c) {
                this.sanctionData = {
                    amount: app.Sanction_Amount__c,
                    rate: app.Interest_Rate__c,
                    tenure: app.Sanction_Tenure_Months__c,
                    conditions: ''
                };
            } else {
                this.sanctionData = {
                    amount: app.Requested_Amount__c,
                    rate: app.Loan_Product__r?.Interest_Rate__c || 10,
                    tenure: app.Requested_Tenure_Months__c,
                    conditions: ''
                };
            }
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error',
                message: error.body?.message || 'Failed to load application.',
                variant: 'error'
            }));
        } finally {
            this.isLoading = false;
        }
    }

    get showSanctionForm() {
        const blockingStages = ['Sanctioned', 'Disbursement', 'Rejected', 'Withdrawn'];
        return this.application && !blockingStages.includes(this.application.Application_Stage__c);
    }

    get latestOffer() {
        return this.application?.Loan_Offers__r?.[0] || null;
    }

    get offerAmountFormatted() {
        return this.formatINR(this.latestOffer?.Sanctioned_Amount__c);
    }

    get offerEMIFormatted() {
        return this.formatINR(this.latestOffer?.EMI_Amount__c);
    }

    get showEMICalculation() {
        return this.sanctionData.amount && this.sanctionData.rate && this.sanctionData.tenure;
    }

    get calculatedEMI() {
        const emi = this.calcEMI(this.sanctionData.amount, this.sanctionData.rate, this.sanctionData.tenure);
        return this.formatINR(emi);
    }

    get totalPayable() {
        const emi = this.calcEMI(this.sanctionData.amount, this.sanctionData.rate, this.sanctionData.tenure);
        return this.formatINR(emi * this.sanctionData.tenure);
    }

    get isSanctionDisabled() {
        return !this.sanctionData.amount || !this.sanctionData.rate || !this.sanctionData.tenure;
    }

    handleSanctionChange(event) {
        const field = event.target.name;
        let value = ['sanctionAmount', 'interestRate', 'tenure'].includes(field)
            ? parseFloat(event.target.value)
            : event.target.value;
        const keyMap = { sanctionAmount: 'amount', interestRate: 'rate', tenure: 'tenure', conditions: 'conditions' };
        this.sanctionData = { ...this.sanctionData, [keyMap[field] || field]: value };
    }

    async handleSaveSanction() {
        this.isLoading = true;
        try {
            await recordSanction({
                applicationId: this.applicationId,
                amount: this.sanctionData.amount,
                tenure: parseInt(this.sanctionData.tenure, 10),
                rate: this.sanctionData.rate,
                conditions: this.sanctionData.conditions
            });
            this.dispatchEvent(new ShowToastEvent({
                title: 'Sanction Terms Saved',
                message: 'Loan offer has been created successfully.',
                variant: 'success'
            }));
            await this.loadApplication();
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error',
                message: error.body?.message || 'Failed to save sanction terms.',
                variant: 'error'
            }));
        } finally {
            this.isLoading = false;
        }
    }

    async handleSubmitApproval() {
        this.isLoading = true;
        try {
            await recordSanction({
                applicationId: this.applicationId,
                amount: this.sanctionData.amount,
                tenure: parseInt(this.sanctionData.tenure, 10),
                rate: this.sanctionData.rate,
                conditions: this.sanctionData.conditions
            });
            await submitForApproval({
                applicationId: this.applicationId,
                comment: 'Submitted for approval after credit assessment.'
            });
            this.dispatchEvent(new ShowToastEvent({
                title: 'Submitted for Approval',
                message: `Application sent to ${this.approvalDecision?.approverLabel || 'approver'}.`,
                variant: 'success'
            }));
            this.dispatchEvent(new CustomEvent('sanctioned', { bubbles: true }));
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Submission Failed',
                message: error.body?.message || 'Approval submission failed.',
                variant: 'error'
            }));
        } finally {
            this.isLoading = false;
        }
    }

    get isRejectDisabled() { return !this.rejectionReason; }

    handleReject() { this.showRejectModal = true; }
    closeRejectModal() { this.showRejectModal = false; this.rejectionReason = ''; }
    handleReasonChange(event) { this.rejectionReason = event.target.value; }

    async confirmReject() {
        this.showRejectModal = false;
        this.isLoading = true;
        try {
            await rejectApplication({ applicationId: this.applicationId, reason: this.rejectionReason });
            this.dispatchEvent(new ShowToastEvent({
                title: 'Application Rejected',
                message: 'The loan application has been rejected.',
                variant: 'warning'
            }));
            await this.loadApplication();
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error',
                message: error.body?.message || 'Rejection failed.',
                variant: 'error'
            }));
        } finally {
            this.isLoading = false;
        }
    }

    calcEMI(principal, annualRate, months) {
        if (!principal || !months) return 0;
        const r = (annualRate / 100) / 12;
        if (r === 0) return principal / months;
        const pow = Math.pow(1 + r, months);
        return Math.round(principal * r * pow / (pow - 1));
    }

    formatINR(amount) {
        if (!amount) return '₹0';
        if (amount >= 10000000) return '₹' + (amount / 10000000).toFixed(2) + ' Cr';
        if (amount >= 100000) return '₹' + (amount / 100000).toFixed(2) + ' L';
        return '₹' + Number(amount).toLocaleString('en-IN');
    }
}
