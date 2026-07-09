import { LightningElement, api, track } from 'lwc';

const APPLICANT_TYPES = [
    { label: 'Individual', value: 'Individual' },
    { label: 'Sole Proprietor', value: 'Sole Proprietor' },
    { label: 'Partnership', value: 'Partnership' },
    { label: 'Company', value: 'Company' },
    { label: 'Trust', value: 'Trust' },
    { label: 'FPO', value: 'FPO' }
];

const EMPLOYMENT_TYPES = [
    { label: 'Salaried', value: 'Salaried' },
    { label: 'Self-Employed Professional', value: 'Self-Employed Professional' },
    { label: 'Self-Employed Business', value: 'Self-Employed Business' },
    { label: 'Agriculturist', value: 'Agriculturist' },
    { label: 'Pensioner', value: 'Pensioner' },
    { label: 'Other', value: 'Other' }
];

const BUSINESS_TYPES = ['Sole Proprietor', 'Partnership', 'Company', 'Trust', 'FPO'];

export default class ApplicantDetailsForm extends LightningElement {
    @api selectedProduct = null;

    @track formData = {
        applicantName: '',
        applicantType: 'Individual',
        mobile: '',
        email: '',
        dateOfBirth: '',
        pan: '',
        gstin: '',
        cin: '',
        employmentType: 'Salaried',
        employerName: '',
        monthlyIncome: null,
        existingEMI: 0,
        requestedAmount: null,
        tenureMonths: null,
        purpose: ''
    };

    get applicantTypeOptions() { return APPLICANT_TYPES; }
    get employmentOptions() { return EMPLOYMENT_TYPES; }

    get showBusinessFields() {
        return BUSINESS_TYPES.includes(this.formData.applicantType);
    }

    get maxDOB() {
        const d = new Date();
        d.setFullYear(d.getFullYear() - 18);
        return d.toISOString().split('T')[0];
    }

    get minAmount() { return this.selectedProduct?.Min_Amount__c || 0; }
    get maxAmount() { return this.selectedProduct?.Max_Amount__c || 100000000; }
    get minTenure() { return this.selectedProduct?.Min_Tenure_Months__c || 12; }
    get maxTenure() { return this.selectedProduct?.Max_Tenure_Months__c || 360; }

    get productMinFormatted() { return this.formatINR(this.selectedProduct?.Min_Amount__c); }
    get productMaxFormatted() { return this.formatINR(this.selectedProduct?.Max_Amount__c); }

    get interestRateDisplay() {
        return this.selectedProduct?.Interest_Rate__c || 10;
    }

    get showEMIPreview() {
        return this.formData.requestedAmount > 0 && this.formData.tenureMonths > 0;
    }

    get estimatedEMI() {
        const emi = this.calculateEMI(
            this.formData.requestedAmount,
            this.interestRateDisplay,
            this.formData.tenureMonths
        );
        return this.formatINR(emi);
    }

    get totalPayable() {
        const emi = this.calculateEMI(
            this.formData.requestedAmount,
            this.interestRateDisplay,
            this.formData.tenureMonths
        );
        return this.formatINR(emi * this.formData.tenureMonths);
    }

    get totalInterest() {
        const emi = this.calculateEMI(
            this.formData.requestedAmount,
            this.interestRateDisplay,
            this.formData.tenureMonths
        );
        return this.formatINR((emi * this.formData.tenureMonths) - this.formData.requestedAmount);
    }

    handleChange(event) {
        const field = event.target.name;
        let value = event.target.type === 'number' ? parseFloat(event.target.value) : event.target.value;
        this.formData = { ...this.formData, [field]: value };
        this.validateAndDispatch();
    }

    handlePANChange(event) {
        this.formData = { ...this.formData, pan: event.target.value.toUpperCase() };
        this.validateAndDispatch();
    }

    validateAndDispatch() {
        const isValid = this.validateForm();
        if (isValid) {
            this.dispatchEvent(new CustomEvent('formvalid', {
                detail: { ...this.formData },
                bubbles: true
            }));
        }
    }

    validateForm() {
        const required = ['applicantName', 'mobile', 'email', 'dateOfBirth', 'pan',
                          'employmentType', 'monthlyIncome', 'requestedAmount', 'tenureMonths'];
        for (const field of required) {
            if (!this.formData[field]) return false;
        }
        if (!/^[A-Z]{5}[0-9]{4}[A-Z]{1}$/.test(this.formData.pan)) return false;
        if (!/^[0-9]{10}$/.test(this.formData.mobile)) return false;
        if (this.formData.requestedAmount < this.minAmount || this.formData.requestedAmount > this.maxAmount) return false;
        if (this.formData.tenureMonths < this.minTenure || this.formData.tenureMonths > this.maxTenure) return false;
        return true;
    }

    calculateEMI(principal, annualRatePct, tenureMonths) {
        if (!principal || !tenureMonths) return 0;
        const r = (annualRatePct / 100) / 12;
        if (r === 0) return principal / tenureMonths;
        const pow = Math.pow(1 + r, tenureMonths);
        return Math.round(principal * r * pow / (pow - 1));
    }

    formatINR(amount) {
        if (!amount) return '₹0';
        if (amount >= 10000000) return '₹' + (amount / 10000000).toFixed(2) + ' Cr';
        if (amount >= 100000) return '₹' + (amount / 100000).toFixed(2) + ' L';
        return '₹' + Number(amount).toLocaleString('en-IN');
    }
}
