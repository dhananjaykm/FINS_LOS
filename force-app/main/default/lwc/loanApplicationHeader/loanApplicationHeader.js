import { LightningElement, api } from 'lwc';

const CATEGORY_ICONS = {
    'Home Loans':        'standard:home',
    'Personal Loans':    'standard:person_account',
    'Auto Loans':        'standard:vehicle_record',
    'Commercial Loans':  'standard:account',
    'Agriculture Loans': 'standard:individual',
    'Retail Loans':      'standard:opportunity'
};

const STATUS_CSS = {
    'Draft':            'los-status-chip los-status-chip--grey',
    'Submitted':        'los-status-chip los-status-chip--blue',
    'In Progress':      'los-status-chip los-status-chip--yellow',
    'Pending Approval': 'los-status-chip los-status-chip--purple',
    'Approved':         'los-status-chip los-status-chip--green',
    'Disbursed':        'los-status-chip los-status-chip--teal',
    'Rejected':         'los-status-chip los-status-chip--red',
    'Cancelled':        'los-status-chip los-status-chip--grey'
};

export default class LoanApplicationHeader extends LightningElement {
    @api appContext;

    get app() { return this.appContext?.application; }

    get appNumber()        { return this.app?.Name ?? '—'; }
    get applicantName()    { return this.app?.Primary_Applicant__r?.Name ?? this.app?.Account__r?.Name ?? '—'; }
    get productName()      { return this.app?.Loan_Product__r?.Name ?? '—'; }
    get category()         { return this.app?.Loan_Product__r?.Major_Category__c ?? ''; }
    get categoryIcon()     { return CATEGORY_ICONS[this.category] || 'standard:opportunity'; }
    get currentStage()     { return this.appContext?.currentStage ?? '—'; }
    get status()           { return this.app?.Application_Status__c ?? '—'; }
    get statusCss()        { return STATUS_CSS[this.status] ?? 'los-status-chip los-status-chip--grey'; }
    get isSecured()        { return this.appContext?.isSecured === true; }

    get requestedAmountFmt() { return this.fmt(this.app?.Requested_Amount__c); }
    get sanctionAmount()     { return this.app?.Sanction_Amount__c; }
    get sanctionAmountFmt()  { return this.fmt(this.sanctionAmount); }
    get emiAmount()          { return this.app?.EMI_Amount__c; }
    get emiFmt()             { return this.fmt(this.emiAmount); }
    get interestRate()       { return this.app?.Interest_Rate__c; }

    get tenureLabel() {
        const months = this.app?.Sanction_Tenure_Months__c ?? this.app?.Requested_Tenure_Months__c;
        if (!months) return '—';
        return months >= 24 ? Math.floor(months / 12) + ' yrs' : months + ' mo';
    }

    get showApprover() {
        return this.appContext?.approvalDecision?.approverLabel &&
               this.status === 'Pending Approval';
    }

    get approverLabel() { return this.appContext?.approvalDecision?.approverLabel ?? ''; }

    get docSummary()   { return this.appContext?.docSummary ?? {}; }
    get docPercent() {
        const s = this.docSummary;
        if (!s.total || s.total === 0) return 0;
        return Math.round(((s.submitted ?? 0) + (s.approved ?? 0)) / s.total * 100);
    }
    get docBarStyle() { return `width: ${this.docPercent}%`; }

    handleStageClick() {
        this.dispatchEvent(new CustomEvent('stagebadgeclick', { bubbles: true }));
    }

    fmt(n) {
        if (n == null) return '—';
        if (n >= 10000000) return '₹' + (n / 10000000).toFixed(1) + 'Cr';
        if (n >= 100000)   return '₹' + (n / 100000).toFixed(1) + 'L';
        return '₹' + Number(n).toLocaleString('en-IN');
    }
}
