import { LightningElement, track, wire } from 'lwc';
import { CurrentPageReference } from 'lightning/navigation';
import { NavigationMixin } from 'lightning/navigation';
import { getRecord, getFieldValue } from 'lightning/uiRecordApi';
import USER_NAME_FIELD from '@salesforce/schema/User.Name';
import USER_ID from '@salesforce/user/Id';
import loadApplicationContext from '@salesforce/apex/LoanProcessingController.loadApplicationContext';

const TABS = [
    { id: 'stage',      label: 'Stage Action',   icon: 'utility:flow' },
    { id: 'workflow',   label: 'Journey',        icon: 'utility:list' },
    { id: 'documents',  label: 'Documents',      icon: 'utility:file' },
    { id: 'collateral', label: 'Collateral',     icon: 'utility:home' },
    { id: 'info',       label: 'Details',        icon: 'utility:info' }
];

export default class LoanProcessingConsole extends NavigationMixin(LightningElement) {

    // ── State ─────────────────────────────────────────────────────────────────
    @track selectedApplicationId = null;
    @track appContext = null;
    @track isContextLoading = false;
    @track activeTab = 'stage';
    @track leftPanelCollapsed = false;

    @track showToast = false;
    @track toastMessage = '';
    @track toastVariant = 'success';
    @track toastTimer = null;

    @track showNewAppModal = false;

    userId = USER_ID;

    // ── Wire: current user name ───────────────────────────────────────────────
    @wire(getRecord, { recordId: '$userId', fields: [USER_NAME_FIELD] })
    currentUser;

    get currentUserName() {
        return getFieldValue(this.currentUser.data, USER_NAME_FIELD) || 'Loan Officer';
    }

    // ── Panel layout ──────────────────────────────────────────────────────────
    get leftPanelCss() {
        return `los-left-panel ${this.leftPanelCollapsed ? 'los-left-panel--collapsed' : ''}`;
    }

    get toggleIcon() { return this.leftPanelCollapsed ? 'utility:chevronright' : 'utility:chevronleft'; }
    get toggleTitle() { return this.leftPanelCollapsed ? 'Expand list' : 'Collapse list'; }

    handlePanelToggle() { this.leftPanelCollapsed = !this.leftPanelCollapsed; }

    // ── Tabs ──────────────────────────────────────────────────────────────────
    get tabs() {
        const docSummary = this.appContext?.docSummary;
        const pendingDocs = docSummary ? (docSummary.pending ?? 0) : 0;
        const hasCollateral = this.appContext?.isSecured;

        return TABS
            .filter(t => t.id !== 'collateral' || hasCollateral)
            .map(t => ({
                ...t,
                active: t.id === this.activeTab,
                css: `los-tab-btn ${t.id === this.activeTab ? 'los-tab-btn--active' : ''}`,
                badge: t.id === 'documents' && pendingDocs > 0 ? String(pendingDocs) : null,
                hasAlert: t.id === 'documents' && pendingDocs > 0
            }));
    }

    get isTabStage()     { return this.activeTab === 'stage'; }
    get isTabWorkflow()  { return this.activeTab === 'workflow'; }
    get isTabDocuments() { return this.activeTab === 'documents'; }
    get isTabCollateral(){ return this.activeTab === 'collateral'; }
    get isTabInfo()      { return this.activeTab === 'info'; }

    get showRejection() {
        return this.appContext?.application?.Application_Status__c === 'Rejected';
    }

    get toastCss() {
        const variants = {
            success: 'los-toast los-toast--success',
            error:   'los-toast los-toast--error',
            warning: 'los-toast los-toast--warning',
            info:    'los-toast los-toast--info'
        };
        return variants[this.toastVariant] ?? 'los-toast los-toast--info';
    }

    get toastIcon() {
        const icons = { success: 'utility:check', error: 'utility:error', warning: 'utility:warning', info: 'utility:info' };
        return icons[this.toastVariant] ?? 'utility:info';
    }

    // ── Handlers ──────────────────────────────────────────────────────────────

    handleApplicationSelected(event) {
        const appId = event.detail.applicationId;
        if (appId === this.selectedApplicationId) return;
        this.selectedApplicationId = appId;
        this.activeTab = 'stage';
        this.appContext = null;
        this.loadContext();
    }

    handleTabChange(event) {
        this.activeTab = event.currentTarget.dataset.tab;
    }

    handleStageBadgeClick() {
        this.activeTab = 'workflow';
    }

    async handleActionComplete(event) {
        const { message, nextStage, variant } = event.detail;
        this.showNotification(message, variant ?? 'success');
        await this.loadContext();
        if (nextStage) {
            this.activeTab = 'stage';
        }
    }

    async handleRejectApp(event) {
        this.showNotification('Application has been rejected.', 'warning');
        await this.loadContext();
    }

    handleDocsComplete() {
        this.showNotification('All required documents have been submitted.', 'success');
        this.loadContext();
    }

    handleNewApplication() {
        this.showNewAppModal = true;
    }

    closeNewAppModal() {
        this.showNewAppModal = false;
    }

    handleApplicationCreated(event) {
        this.showNewAppModal = false;
        const newId = event.detail?.applicationId;
        if (newId) {
            this.selectedApplicationId = newId;
            this.loadContext();
        }
        this.template.querySelector('c-loan-application-list')?.refresh();
    }

    handleRefresh() {
        this.loadContext();
        this.template.querySelector('c-loan-application-list')?.refresh();
    }

    // ── Context Loading ───────────────────────────────────────────────────────

    async loadContext() {
        if (!this.selectedApplicationId) return;
        this.isContextLoading = true;
        try {
            const ctx = await loadApplicationContext({ applicationId: this.selectedApplicationId });
            // Enrich stage progress for timeline rendering
            ctx.stageProgress = (ctx.stageProgress || []).map((s, i, arr) => ({
                ...s,
                isLast: i === arr.length - 1,
                itemCss: 'los-tl-item',
                nodeCss: `los-tl-node ${s.isCompleted ? 'los-tl-node--done' : ''} ${s.isCurrent ? 'los-tl-node--current' : ''} ${!s.isCompleted && !s.isCurrent ? 'los-tl-node--upcoming' : ''}`,
                lineCss: `los-tl-line ${s.isCompleted ? 'los-tl-line--done' : ''}`,
                labelCss: `los-tl-label-text ${s.isCurrent ? 'los-tl-label-text--current' : ''} ${s.isCompleted ? 'los-tl-label-text--done' : ''}`
            }));
            this.appContext = ctx;
        } catch (err) {
            this.showNotification(err.body?.message || 'Failed to load application context.', 'error');
        } finally {
            this.isContextLoading = false;
        }
    }

    // ── Notifications ─────────────────────────────────────────────────────────

    showNotification(message, variant = 'success') {
        clearTimeout(this.toastTimer);
        this.toastMessage = message;
        this.toastVariant = variant;
        this.showToast = true;
        this.toastTimer = setTimeout(() => { this.showToast = false; }, 5000);
    }

    dismissToast() {
        clearTimeout(this.toastTimer);
        this.showToast = false;
    }
}
