import { LightningElement, api, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import checkEligibility from '@salesforce/apex/LoanApplicationController.checkEligibility';

export default class LoanEligibilityChecker extends LightningElement {
    @api applicationId;
    @api selectedProduct;

    @track isLoading = false;
    @track hasResult = false;
    @track eligibilityResult = null;

    get productName() {
        return this.selectedProduct?.Name || 'selected product';
    }

    get isEligible() {
        return this.eligibilityResult?.eligible === true;
    }

    get resultBannerCss() {
        return `slds-p-around_medium slds-m-bottom_medium los-result-banner ${this.isEligible ? 'los-banner-success' : 'los-banner-error'}`;
    }

    get resultIcon() {
        return this.isEligible ? 'utility:check_filled' : 'utility:error';
    }

    get resultTitle() {
        return this.isEligible ? 'Congratulations! You are Eligible.' : 'Not Eligible at This Time';
    }

    get resultSubtitle() {
        return this.isEligible
            ? `Your profile meets the lending criteria for ${this.productName}.`
            : 'Please review the criteria below and consider applying for a different product.';
    }

    get eligibleAmountFormatted() {
        return this.formatINR(this.eligibilityResult?.eligibleAmount);
    }

    get requestedAmountFormatted() {
        return this.formatINR(this.selectedProduct?.requestedAmount);
    }

    get hasPassedChecks() {
        return this.eligibilityResult?.passedChecks?.length > 0;
    }

    get hasFailureReasons() {
        return this.eligibilityResult?.failureReasons?.length > 0;
    }

    get passedCount() {
        return this.eligibilityResult?.passedChecks?.length || 0;
    }

    get failureCount() {
        return this.eligibilityResult?.failureReasons?.length || 0;
    }

    async runEligibilityCheck() {
        if (!this.applicationId) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error',
                message: 'Please complete applicant details before running the eligibility check.',
                variant: 'error'
            }));
            return;
        }

        this.isLoading = true;
        this.hasResult = false;

        try {
            this.eligibilityResult = await checkEligibility({ applicationId: this.applicationId });
            this.hasResult = true;

            this.dispatchEvent(new CustomEvent('applicationupdated', {
                detail: {
                    applicationId: this.applicationId,
                    isEligible: this.eligibilityResult.eligible
                },
                bubbles: true
            }));

            if (!this.eligibilityResult.eligible) {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Eligibility Check Complete',
                    message: 'Your profile does not meet all eligibility criteria. Please review the details.',
                    variant: 'warning',
                    mode: 'sticky'
                }));
            }
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Eligibility Check Failed',
                message: error.body?.message || 'An error occurred while checking eligibility.',
                variant: 'error'
            }));
        } finally {
            this.isLoading = false;
        }
    }

    formatINR(amount) {
        if (!amount) return '₹0';
        if (amount >= 10000000) return '₹' + (amount / 10000000).toFixed(2) + ' Cr';
        if (amount >= 100000) return '₹' + (amount / 100000).toFixed(2) + ' L';
        return '₹' + Number(amount).toLocaleString('en-IN');
    }
}
