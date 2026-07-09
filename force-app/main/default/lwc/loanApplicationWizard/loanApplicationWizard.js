import { LightningElement, track } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import createApplication from '@salesforce/apex/LoanApplicationController.createApplication';
import advanceStage from '@salesforce/apex/LoanApplicationController.advanceStage';
import getApplicationDetail from '@salesforce/apex/LoanApplicationController.getApplicationDetail';

const STEPS = [
    { value: '1', label: 'Product', iconName: 'utility:product_workspace' },
    { value: '2', label: 'Applicant', iconName: 'utility:people' },
    { value: '3', label: 'Eligibility', iconName: 'utility:chart' },
    { value: '4', label: 'Documents', iconName: 'utility:file' },
    { value: '5', label: 'Collateral', iconName: 'utility:home' },
    { value: '6', label: 'Review', iconName: 'utility:preview' }
];

export default class LoanApplicationWizard extends NavigationMixin(LightningElement) {
    @track currentStep = 1;
    @track isLoading = false;
    @track hasError = false;
    @track hasSuccess = false;
    @track errorMessage = '';
    @track successMessage = '';
    @track isComplete = false;

    // Data collected across steps
    @track selectedProduct = null;
    @track applicantData = null;
    @track applicationId = null;
    @track applicationNumber = '';

    // Step readiness flags
    @track isProductSelected = false;
    @track isApplicantValid = false;
    @track isEligible = false;
    @track isDocsComplete = false;
    @track isCollateralSaved = false;

    get steps() {
        return STEPS.map((step, index) => {
            const stepNum = index + 1;
            const isCompleted = stepNum < this.currentStep;
            const isCurrent = stepNum === this.currentStep;
            return {
                ...step,
                cssClass: `slds-progress__item ${isCompleted ? 'slds-is-completed' : ''} ${isCurrent ? 'slds-is-active' : ''}`,
                labelCss: `slds-text-body_small ${isCurrent ? 'slds-text-color_default slds-text-title_bold' : 'slds-text-color_weak'}`,
                isCompleted,
                isCurrent
            };
        });
    }

    get currentStepNumber() { return this.currentStep; }
    get totalSteps() { return STEPS.length; }
    get isFirstStep() { return this.currentStep === 1; }
    get isLastStep() { return this.currentStep === STEPS.length; }
    get progressPercent() { return Math.round(((this.currentStep - 1) / (STEPS.length - 1)) * 100); }
    get progressBarStyle() { return `width: ${this.progressPercent}%`; }
    get currentStepLabel() { return STEPS[this.currentStep - 1]?.label || ''; }
    get nextButtonLabel() { return this.currentStep === STEPS.length - 1 ? 'Review' : 'Next'; }

    get isStep1() { return this.currentStep === 1; }
    get isStep2() { return this.currentStep === 2; }
    get isStep3() { return this.currentStep === 3; }
    get isStep4() { return this.currentStep === 4; }
    get isStep5() { return this.currentStep === 5; }
    get isStep6() { return this.currentStep === 6; }

    get isNextDisabled() {
        if (this.isLoading) return true;
        if (this.currentStep === 1) return !this.isProductSelected;
        if (this.currentStep === 2) return !this.isApplicantValid;
        return false;
    }

    get isSecuredProduct() {
        return this.selectedProduct?.Security_Type__c === 'Secured' ||
               this.selectedProduct?.Security_Type__c === 'Partially Secured';
    }

    // ── Event Handlers from child components ──────────────────────────────────

    handleProductSelected(event) {
        this.selectedProduct = event.detail.product;
        this.isProductSelected = true;
        this.clearMessages();
    }

    handleApplicantValid(event) {
        this.applicantData = event.detail;
        this.isApplicantValid = true;
    }

    handleApplicationUpdated(event) {
        this.applicationId = event.detail.applicationId;
        this.isEligible = event.detail.isEligible;
    }

    handleDocsComplete() {
        this.isDocsComplete = true;
    }

    handleCollateralSaved(event) {
        this.isCollateralSaved = true;
    }

    handleSanctioned(event) {
        this.isComplete = true;
        this.successMessage = 'Loan application submitted successfully!';
    }

    // ── Navigation ────────────────────────────────────────────────────────────

    async handleNext() {
        this.clearMessages();
        if (this.currentStep === 2 && !this.applicationId) {
            await this.createLoanApplication();
            if (!this.applicationId) return;
        }
        if (this.currentStep < STEPS.length) {
            this.currentStep += 1;
            if (!this.isSecuredProduct && this.currentStep === 5) {
                this.currentStep += 1;
            }
        }
    }

    handleBack() {
        this.clearMessages();
        if (this.currentStep > 1) {
            this.currentStep -= 1;
            if (!this.isSecuredProduct && this.currentStep === 5) {
                this.currentStep -= 1;
            }
        }
    }

    async handleSubmit() {
        this.isLoading = true;
        try {
            if (this.applicationId) {
                await advanceStage({ applicationId: this.applicationId });
            }
            this.isComplete = true;
            const detail = await getApplicationDetail({ applicationId: this.applicationId });
            this.applicationNumber = detail?.Name || this.applicationId;
            this.dispatchEvent(new ShowToastEvent({
                title: 'Application Submitted',
                message: 'Your loan application has been submitted successfully.',
                variant: 'success'
            }));
        } catch (error) {
            this.showError(error.body?.message || 'Submission failed. Please try again.');
        } finally {
            this.isLoading = false;
        }
    }

    // ── Application Creation ──────────────────────────────────────────────────

    async createLoanApplication() {
        if (!this.applicantData || !this.selectedProduct) {
            this.showError('Please complete all required fields before proceeding.');
            return;
        }
        this.isLoading = true;
        try {
            const request = {
                productId: this.selectedProduct.Id,
                applicantName: this.applicantData.applicantName,
                applicantType: this.applicantData.applicantType || 'Individual',
                pan: this.applicantData.pan,
                mobile: this.applicantData.mobile,
                email: this.applicantData.email,
                dateOfBirth: this.applicantData.dateOfBirth,
                employmentType: this.applicantData.employmentType,
                monthlyIncome: this.applicantData.monthlyIncome,
                employerName: this.applicantData.employerName,
                existingEMI: this.applicantData.existingEMI || 0,
                requestedAmount: this.applicantData.requestedAmount,
                tenureMonths: this.applicantData.tenureMonths,
                purpose: this.applicantData.purpose
            };
            this.applicationId = await createApplication({ requestJson: JSON.stringify(request) });
            this.dispatchEvent(new ShowToastEvent({
                title: 'Application Created',
                message: 'Your loan application has been created. Application ID: ' + this.applicationId,
                variant: 'success'
            }));
        } catch (error) {
            this.showError(error.body?.message || 'Failed to create application.');
        } finally {
            this.isLoading = false;
        }
    }

    // ── Utilities ─────────────────────────────────────────────────────────────

    navigateToApplication() {
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: this.applicationId,
                actionName: 'view'
            }
        });
    }

    resetWizard() {
        this.currentStep = 1;
        this.selectedProduct = null;
        this.applicantData = null;
        this.applicationId = null;
        this.applicationNumber = '';
        this.isProductSelected = false;
        this.isApplicantValid = false;
        this.isEligible = false;
        this.isDocsComplete = false;
        this.isCollateralSaved = false;
        this.isComplete = false;
        this.clearMessages();
    }

    showError(message) {
        this.hasError = true;
        this.hasSuccess = false;
        this.errorMessage = message;
    }

    clearError() { this.hasError = false; this.errorMessage = ''; }
    clearMessages() { this.hasError = false; this.hasSuccess = false; this.errorMessage = ''; this.successMessage = ''; }
}
