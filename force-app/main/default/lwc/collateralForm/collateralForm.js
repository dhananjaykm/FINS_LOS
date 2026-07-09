import { LightningElement, api, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { createRecord } from 'lightning/uiRecordApi';
import COLLATERAL_OBJECT from '@salesforce/schema/Collateral__c';
import LOAN_APPLICATION_FIELD from '@salesforce/schema/Collateral__c.Loan_Application__c';
import COLLATERAL_TYPE_FIELD from '@salesforce/schema/Collateral__c.Collateral_Type__c';
import MARKET_VALUE_FIELD from '@salesforce/schema/Collateral__c.Market_Value__c';
import OWNERSHIP_TYPE_FIELD from '@salesforce/schema/Collateral__c.Ownership_Type__c';
import DESCRIPTION_FIELD from '@salesforce/schema/Collateral__c.Description__c';
import GOLD_WEIGHT_FIELD from '@salesforce/schema/Collateral__c.Gold_Weight_Grams__c';
import GOLD_PURITY_FIELD from '@salesforce/schema/Collateral__c.Gold_Purity_Karats__c';
import VEHICLE_REG_FIELD from '@salesforce/schema/Collateral__c.Vehicle_Registration__c';
import VALUATION_AGENCY_FIELD from '@salesforce/schema/Collateral__c.Valuation_Agency__c';

const COLLATERAL_TYPES = [
    { label: 'Residential Property', value: 'Residential Property' },
    { label: 'Commercial Property', value: 'Commercial Property' },
    { label: 'Plot', value: 'Plot' },
    { label: 'Vehicle', value: 'Vehicle' },
    { label: 'Gold', value: 'Gold' },
    { label: 'Machinery', value: 'Machinery' },
    { label: 'Farm Equipment', value: 'Farm Equipment' },
    { label: 'Warehouse Receipt', value: 'Warehouse Receipt' },
    { label: 'Fixed Deposit', value: 'Fixed Deposit' }
];

const OWNERSHIP_TYPES = [
    { label: 'Self', value: 'Self' },
    { label: 'Joint', value: 'Joint' },
    { label: 'Third Party', value: 'Third Party' }
];

const GOLD_PURITY = [
    { label: '18K (75% pure)', value: '18' },
    { label: '20K (83% pure)', value: '20' },
    { label: '22K (91.6% pure)', value: '22' },
    { label: '24K (99.9% pure)', value: '24' }
];

export default class CollateralForm extends LightningElement {
    @api applicationId;
    @api selectedProduct;

    @track isLoading = false;
    @track savedCollaterals = [];
    @track formData = {
        collateralType: '',
        ownershipType: 'Self',
        marketValue: null,
        valuationAgency: '',
        goldWeight: null,
        goldPurity: '22',
        vehicleReg: '',
        description: ''
    };

    get collateralTypeOptions() { return COLLATERAL_TYPES; }
    get ownershipOptions() { return OWNERSHIP_TYPES; }
    get goldPurityOptions() { return GOLD_PURITY; }
    get isGold() { return this.formData.collateralType === 'Gold'; }
    get isVehicle() { return this.formData.collateralType === 'Vehicle'; }
    get isSaveDisabled() { return !this.formData.collateralType || !this.formData.marketValue || this.isLoading; }

    handleChange(event) {
        this.formData = { ...this.formData, [event.target.name]: event.target.value };
    }

    async handleSave() {
        this.isLoading = true;
        try {
            const fields = {};
            fields[LOAN_APPLICATION_FIELD.fieldApiName] = this.applicationId;
            fields[COLLATERAL_TYPE_FIELD.fieldApiName] = this.formData.collateralType;
            fields[MARKET_VALUE_FIELD.fieldApiName] = this.formData.marketValue;
            fields[OWNERSHIP_TYPE_FIELD.fieldApiName] = this.formData.ownershipType;
            fields[DESCRIPTION_FIELD.fieldApiName] = this.formData.description;
            fields[VALUATION_AGENCY_FIELD.fieldApiName] = this.formData.valuationAgency;

            if (this.isGold) {
                fields[GOLD_WEIGHT_FIELD.fieldApiName] = this.formData.goldWeight;
                fields[GOLD_PURITY_FIELD.fieldApiName] = this.formData.goldPurity;
            }
            if (this.isVehicle) {
                fields[VEHICLE_REG_FIELD.fieldApiName] = this.formData.vehicleReg;
            }

            const result = await createRecord({ apiName: COLLATERAL_OBJECT.objectApiName, fields });
            this.savedCollaterals = [...this.savedCollaterals, {
                Id: result.id,
                Collateral_Type__c: this.formData.collateralType,
                marketValueFormatted: this.formatINR(this.formData.marketValue),
                LTV_Percentage__c: 'N/A'
            }];

            this.dispatchEvent(new ShowToastEvent({
                title: 'Collateral Saved',
                message: 'Collateral has been added successfully.',
                variant: 'success'
            }));

            this.dispatchEvent(new CustomEvent('collateralsaved', {
                detail: { collateralId: result.id },
                bubbles: true
            }));

            this.resetForm();
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error',
                message: error.body?.message || 'Failed to save collateral.',
                variant: 'error'
            }));
        } finally {
            this.isLoading = false;
        }
    }

    resetForm() {
        this.formData = {
            collateralType: '', ownershipType: 'Self', marketValue: null,
            valuationAgency: '', goldWeight: null, goldPurity: '22',
            vehicleReg: '', description: ''
        };
    }

    formatINR(amount) {
        if (!amount) return '₹0';
        if (amount >= 10000000) return '₹' + (amount / 10000000).toFixed(2) + ' Cr';
        if (amount >= 100000) return '₹' + (amount / 100000).toFixed(2) + ' L';
        return '₹' + Number(amount).toLocaleString('en-IN');
    }
}
