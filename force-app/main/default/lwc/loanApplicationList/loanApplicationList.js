import { LightningElement, api, track, wire } from 'lwc';
import searchApplications from '@salesforce/apex/LoanProcessingController.searchApplications';
import getFilterOptions from '@salesforce/apex/LoanProcessingController.getFilterOptions';

const CATEGORY_COLORS = {
    'Home Loans':        '#0176d3',
    'Personal Loans':    '#7f8c8d',
    'Auto Loans':        '#27ae60',
    'Commercial Loans':  '#8e44ad',
    'Agriculture Loans': '#e67e22',
    'Retail Loans':      '#2980b9'
};

const STATUS_PILL = {
    'Submitted':        'los-pill los-pill--blue',
    'In Progress':      'los-pill los-pill--yellow',
    'Pending Approval': 'los-pill los-pill--purple',
    'Approved':         'los-pill los-pill--green',
    'Disbursed':        'los-pill los-pill--teal',
    'Rejected':         'los-pill los-pill--red',
    'Draft':            'los-pill los-pill--grey'
};

export default class LoanApplicationList extends LightningElement {

    @api selectedApplicationId = null;

    @track searchTerm = '';
    @track statusFilter = 'All';
    @track categoryFilter = 'All';
    @track mineOnly = false;
    @track applications = [];
    @track isLoading = false;
    @track filterOptions = { statuses: ['All'], categories: ['All'] };

    searchDebounce = null;

    // ── Wire filter options ───────────────────────────────────────────────────
    @wire(getFilterOptions)
    wiredFilters({ data }) {
        if (data) this.filterOptions = data;
    }

    connectedCallback() {
        this.loadApplications();
    }

    get statusOptions() { return this.filterOptions.statuses ?? ['All']; }
    get categoryOptions() { return this.filterOptions.categories ?? ['All']; }
    get hasItems() { return this.applications.length > 0; }
    get resultLabel() { return `${this.applications.length} application${this.applications.length !== 1 ? 's' : ''}`; }
    get myQueueCss() { return `los-mine-btn ${this.mineOnly ? 'los-mine-btn--active' : ''}`; }

    // ── Data Loading ──────────────────────────────────────────────────────────
    async loadApplications() {
        this.isLoading = true;
        try {
            const raw = await searchApplications({
                searchTerm: this.searchTerm,
                statusFilter: this.statusFilter,
                categoryFilter: this.categoryFilter,
                assigneeFilter: this.mineOnly ? 'Mine' : 'All'
            });
            this.applications = this.enrichApplications(raw || []);
        } catch (err) {
            this.applications = [];
        } finally {
            this.isLoading = false;
        }
    }

    @api
    refresh() {
        this.loadApplications();
    }

    enrichApplications(apps) {
        return apps.map(app => {
            const color = CATEGORY_COLORS[app.category] || '#706e6b';
            return {
                ...app,
                isSelected: app.id === this.selectedApplicationId,
                itemCss: `los-list-item ${app.id === this.selectedApplicationId ? 'los-list-item--selected' : ''}`,
                stripCss: 'los-list-item__strip',
                statusPillCss: STATUS_PILL[app.status] ?? 'los-pill los-pill--grey',
                amountFormatted: this.formatINR(app.requestedAmount),
                dateLabel: this.formatDate(app.submissionDate)
            };
        });
    }

    // ── Event Handlers ────────────────────────────────────────────────────────
    handleSearchInput(event) {
        this.searchTerm = event.target.value;
        clearTimeout(this.searchDebounce);
        this.searchDebounce = setTimeout(() => this.loadApplications(), 320);
    }

    handleStatusChange(event) {
        this.statusFilter = event.target.value;
        this.loadApplications();
    }

    handleCategoryChange(event) {
        this.categoryFilter = event.target.value;
        this.loadApplications();
    }

    handleMineToggle() {
        this.mineOnly = !this.mineOnly;
        this.loadApplications();
    }

    handleItemClick(event) {
        const id = event.currentTarget.dataset.id;
        this.selectApp(id);
    }

    handleItemKeypress(event) {
        if (event.key === 'Enter' || event.key === ' ') {
            this.selectApp(event.currentTarget.dataset.id);
        }
    }

    selectApp(id) {
        if (id === this.selectedApplicationId) return;
        this.applications = this.applications.map(a => ({
            ...a,
            isSelected: a.id === id,
            itemCss: `los-list-item ${a.id === id ? 'los-list-item--selected' : ''}`
        }));
        this.dispatchEvent(new CustomEvent('appselected', {
            detail: { applicationId: id },
            bubbles: true
        }));
    }

    // ── Formatting ────────────────────────────────────────────────────────────
    formatINR(n) {
        if (!n) return '';
        if (n >= 10000000) return '₹' + (n / 10000000).toFixed(1) + 'Cr';
        if (n >= 100000)   return '₹' + (n / 100000).toFixed(1) + 'L';
        return '₹' + Number(n).toLocaleString('en-IN');
    }

    formatDate(dt) {
        if (!dt) return '';
        return new Date(dt).toLocaleDateString('en-IN', { day: '2-digit', month: 'short', year: '2-digit' });
    }
}
