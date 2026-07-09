import { LightningElement, track, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getDashboardStats from '@salesforce/apex/LoanDashboardController.getDashboardStats';
import getPipelineApplications from '@salesforce/apex/LoanDashboardController.getPipelineApplications';
import getMyWorkQueue from '@salesforce/apex/LoanDashboardController.getMyWorkQueue';
import getApprovalMatrix from '@salesforce/apex/LoanDashboardController.getApprovalMatrix';

const PIPELINE_COLUMNS = [
    { label: 'Application #', fieldName: 'recordUrl', type: 'url', typeAttributes: { label: { fieldName: 'Name' }, target: '_self' } },
    { label: 'Product', fieldName: 'productName', type: 'text' },
    { label: 'Applicant', fieldName: 'applicantName', type: 'text' },
    { label: 'Amount (₹)', fieldName: 'Requested_Amount__c', type: 'currency', typeAttributes: { currencyCode: 'INR', minimumFractionDigits: 0 } },
    { label: 'Stage', fieldName: 'Application_Stage__c', type: 'text' },
    { label: 'Status', fieldName: 'Application_Status__c', type: 'text' },
    { label: 'Submitted', fieldName: 'Submission_Date__c', type: 'date' },
    { type: 'action', typeAttributes: { rowActions: [{ label: 'View', name: 'view' }, { label: 'Advance Stage', name: 'advance' }] } }
];

const MATRIX_COLUMNS = [
    { label: 'Category', fieldName: 'category', type: 'text' },
    { label: 'Level 1 Range', fieldName: 'level1Range', type: 'text' },
    { label: 'Level 1 Approver', fieldName: 'level1Approver', type: 'text' },
    { label: 'Level 2 Range', fieldName: 'level2Range', type: 'text' },
    { label: 'Level 2 Approver', fieldName: 'level2Approver', type: 'text' },
    { label: 'Level 3 Range', fieldName: 'level3Range', type: 'text' },
    { label: 'Level 3 Approver', fieldName: 'level3Approver', type: 'text' }
];

export default class LoanDashboard extends NavigationMixin(LightningElement) {
    @track isLoading = true;
    @track dashboardStats = null;
    @track pipelineApplications = [];
    @track myApplications = [];
    @track approvalMatrix = [];

    pipelineColumns = PIPELINE_COLUMNS;
    matrixColumns = MATRIX_COLUMNS;

    connectedCallback() {
        this.loadDashboard();
    }

    async loadDashboard() {
        this.isLoading = true;
        try {
            const [stats, pipeline, myQueue, matrix] = await Promise.all([
                getDashboardStats(),
                getPipelineApplications(),
                getMyWorkQueue(),
                getApprovalMatrix()
            ]);
            this.dashboardStats = stats;
            this.pipelineApplications = this.enrichApplications(pipeline);
            this.myApplications = myQueue;
            this.approvalMatrix = matrix;
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Dashboard Load Error',
                message: error.body?.message || 'Failed to load dashboard data.',
                variant: 'error'
            }));
        } finally {
            this.isLoading = false;
        }
    }

    enrichApplications(apps) {
        return (apps || []).map(app => ({
            ...app,
            recordUrl: `/lightning/r/Loan_Application__c/${app.Id}/view`,
            productName: app.Loan_Product__r?.Name || '',
            applicantName: app.Primary_Applicant__r?.Name || app.Account__r?.Name || ''
        }));
    }

    get kpiCards() {
        const stats = this.dashboardStats;
        const total = stats?.totalApplications || 0;
        const statusMap = {};
        (stats?.statusBreakdown || []).forEach(s => { statusMap[s.status] = s; });

        const inProgress = (statusMap['Submitted']?.count || 0) + (statusMap['In Progress']?.count || 0);
        const pendingApproval = statusMap['Pending Approval']?.count || 0;
        const disbursed = statusMap['Disbursed']?.count || 0;
        const totalSanctioned = statusMap['Approved']?.totalSanctioned || 0;

        return [
            { label: 'Total Applications', value: total, icon: 'utility:file', cardCss: 'slds-box los-kpi-card' },
            { label: 'In Processing', value: inProgress, icon: 'utility:clock', cardCss: 'slds-box los-kpi-card los-kpi-processing' },
            { label: 'Pending Approval', value: pendingApproval, icon: 'utility:shield', cardCss: 'slds-box los-kpi-card los-kpi-pending' },
            { label: 'Disbursed', value: disbursed, icon: 'utility:check_filled', subtitle: this.formatINR(totalSanctioned), cardCss: 'slds-box los-kpi-card los-kpi-disbursed' }
        ];
    }

    get hasPipelineApplications() { return this.pipelineApplications.length > 0; }
    get hasMyApplications() { return this.myApplications.length > 0; }
    get pipelineCount() { return String(this.pipelineApplications.length); }

    get categoryStats() {
        const cats = this.dashboardStats?.categoryBreakdown || [];
        const maxCount = Math.max(...cats.map(c => c.count), 1);
        return cats.map(c => ({
            ...c,
            percent: Math.round((c.count / maxCount) * 100),
            barStyle: `width: ${Math.round((c.count / maxCount) * 100)}%`
        }));
    }

    handleNewApplication() {
        this[NavigationMixin.Navigate]({
            type: 'standard__webPage',
            attributes: { url: '/lightning/n/Loan_Application_Wizard' }
        });
    }

    refreshData() {
        this.loadDashboard();
    }

    handleRowAction(event) {
        const actionName = event.detail.action.name;
        const row = event.detail.row;
        if (actionName === 'view') {
            this[NavigationMixin.Navigate]({
                type: 'standard__recordPage',
                attributes: { recordId: row.Id, actionName: 'view' }
            });
        } else if (actionName === 'advance') {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Stage Advance',
                message: 'Use the application detail page to advance the stage.',
                variant: 'info'
            }));
        }
    }

    handleApplicationClick(event) {
        const appId = event.currentTarget.dataset.id;
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId: appId, actionName: 'view' }
        });
    }

    formatINR(amount) {
        if (!amount) return '';
        if (amount >= 10000000) return '₹' + (amount / 10000000).toFixed(1) + ' Cr';
        if (amount >= 100000) return '₹' + (amount / 100000).toFixed(1) + ' L';
        return '₹' + Number(amount).toLocaleString('en-IN');
    }
}
