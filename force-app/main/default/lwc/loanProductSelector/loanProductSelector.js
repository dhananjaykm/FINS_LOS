import { LightningElement, track, wire } from 'lwc';
import getActiveProducts from '@salesforce/apex/LoanProductController.getActiveProducts';

const CATEGORY_ICONS = {
    'Home Loans': 'standard:home',
    'Personal Loans': 'standard:person_account',
    'Auto Loans': 'standard:vehicle_record',
    'Commercial Loans': 'standard:account',
    'Agriculture Loans': 'standard:individual',
    'Retail Loans': 'standard:opportunity'
};

export default class LoanProductSelector extends LightningElement {
    @track selectedProductId = null;
    @track selectedProduct = null;
    @track activeCategory = 'All';
    @track isLoading = false;
    @track hasError = false;
    @track errorMessage = '';

    products = [];

    @wire(getActiveProducts)
    wiredProducts({ error, data }) {
        if (data) {
            this.products = data;
            this.hasError = false;
        } else if (error) {
            this.hasError = true;
            this.errorMessage = error.body?.message || 'Failed to load loan products.';
        }
        this.isLoading = false;
    }

    get categories() {
        const cats = new Set(this.products.map(p => p.Major_Category__c));
        return [...cats].sort();
    }

    get filteredProducts() {
        const raw = this.activeCategory === 'All'
            ? this.products
            : this.products.filter(p => p.Major_Category__c === this.activeCategory);

        return raw.map(p => ({
            ...p,
            isSelected: p.Id === this.selectedProductId,
            cardCss: `los-product-card slds-box slds-p-around_medium ${p.Id === this.selectedProductId ? 'los-product-card_selected' : ''}`,
            iconName: CATEGORY_ICONS[p.Major_Category__c] || 'standard:opportunity',
            minAmountFormatted: this.formatINR(p.Min_Amount__c),
            maxAmountFormatted: this.formatINR(p.Max_Amount__c),
            rateFormatted: p.Interest_Rate__c ? p.Interest_Rate__c + '% p.a.' : 'N/A',
            tenureFormatted: p.Max_Tenure_Months__c ? Math.floor(p.Max_Tenure_Months__c / 12) + ' yrs' : 'N/A',
            securityBadgeCss: `los-security-badge ${p.Security_Type__c === 'Secured' ? 'los-secured' : 'los-unsecured'}`
        }));
    }

    get hasNoProducts() {
        return !this.isLoading && this.filteredProducts.length === 0;
    }

    get allButtonVariant() {
        return this.activeCategory === 'All' ? 'brand' : 'neutral';
    }

    handleCategoryAll() {
        this.activeCategory = 'All';
    }

    handleCategoryFilter(event) {
        this.activeCategory = event.target.dataset.category;
    }

    handleProductClick(event) {
        const productId = event.currentTarget.dataset.productId;
        this.selectProduct(productId);
    }

    handleProductKeypress(event) {
        if (event.key === 'Enter' || event.key === ' ') {
            const productId = event.currentTarget.dataset.productId;
            this.selectProduct(productId);
        }
    }

    selectProduct(productId) {
        this.selectedProductId = productId;
        this.selectedProduct = this.products.find(p => p.Id === productId);
        this.dispatchEvent(new CustomEvent('productselected', {
            detail: { product: this.selectedProduct },
            bubbles: true
        }));
    }

    formatINR(amount) {
        if (!amount) return 'N/A';
        if (amount >= 10000000) return '₹' + (amount / 10000000).toFixed(1) + 'Cr';
        if (amount >= 100000) return '₹' + (amount / 100000).toFixed(1) + 'L';
        if (amount >= 1000) return '₹' + (amount / 1000).toFixed(0) + 'K';
        return '₹' + amount;
    }
}
