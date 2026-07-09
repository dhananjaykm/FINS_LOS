import { LightningElement, api, wire, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getApplicationDetail from '@salesforce/apex/LoanApplicationController.getApplicationDetail';
import updateDocumentStatus from '@salesforce/apex/LoanApplicationController.updateDocumentStatus';

const STATUS_CONFIG = {
    'Pending':      { icon: 'utility:clock',        variant: 'warning', label: 'Pending upload' },
    'Submitted':    { icon: 'utility:upload',        variant: '',        label: 'Submitted – under review' },
    'Under Review': { icon: 'utility:preview',       variant: '',        label: 'Under review' },
    'Approved':     { icon: 'utility:check_filled',  variant: 'success', label: 'Verified and approved' },
    'Rejected':     { icon: 'utility:error',         variant: 'error',   label: 'Rejected – re-upload required' },
    'Waived':       { icon: 'utility:skip',          variant: '',        label: 'Waived' }
};

export default class DocumentChecklist extends LightningElement {
    @api applicationId;

    @track isLoading = false;
    @track showUploadModal = false;
    @track uploadingDocId = null;
    @track uploadingDocType = '';

    wiredAppResult;

    @wire(getApplicationDetail, { applicationId: '$applicationId' })
    wiredApp(result) {
        this.wiredAppResult = result;
    }

    get documents() {
        const app = this.wiredAppResult?.data;
        if (!app?.Document_Checklists__r) return [];
        return app.Document_Checklists__r.map(doc => {
            const cfg = STATUS_CONFIG[doc.Status__c] || STATUS_CONFIG['Pending'];
            return {
                ...doc,
                statusIcon: cfg.icon,
                statusVariant: cfg.variant,
                statusLabel: cfg.label,
                canUpload: doc.Status__c === 'Pending' || doc.Status__c === 'Rejected',
                isSubmitted: ['Submitted', 'Under Review', 'Approved'].includes(doc.Status__c),
                rowCss: `los-doc-row slds-p-around_small slds-m-bottom_xx-small ${doc.Status__c === 'Approved' ? 'los-doc-approved' : doc.Status__c === 'Rejected' ? 'los-doc-rejected' : ''}`
            };
        });
    }

    get totalDocs() { return this.documents.length; }

    get submittedCount() {
        return this.documents.filter(d => ['Submitted', 'Under Review', 'Approved', 'Waived'].includes(d.Status__c)).length;
    }

    get mandatoryPendingCount() {
        return this.documents.filter(d => d.Is_Mandatory__c && d.Status__c === 'Pending').length;
    }

    get completionPercent() {
        if (this.totalDocs === 0) return 0;
        return Math.round((this.submittedCount / this.totalDocs) * 100);
    }

    get completionBarStyle() { return `width: ${this.completionPercent}%`; }

    get submittedLabel() { return `Submitted: ${this.submittedCount}`; }
    get pendingLabel() { return `Pending: ${this.totalDocs - this.submittedCount}`; }

    get allComplete() {
        return this.mandatoryPendingCount === 0 && this.totalDocs > 0;
    }

    get acceptedFormats() {
        return ['.pdf', '.jpg', '.jpeg', '.png', '.doc', '.docx'];
    }

    handleUpload(event) {
        const docId = event.target.dataset.docId;
        const doc = this.documents.find(d => d.Id === docId);
        this.uploadingDocId = docId;
        this.uploadingDocType = doc?.Document_Type__c || 'Document';
        this.showUploadModal = true;
    }

    handleView(event) {
        // Navigate to content document – implementation depends on org setup
        const docId = event.target.dataset.docId;
        this.dispatchEvent(new ShowToastEvent({
            title: 'Info',
            message: 'Document viewer functionality will be configured per org.',
            variant: 'info'
        }));
    }

    closeUploadModal() {
        this.showUploadModal = false;
        this.uploadingDocId = null;
        this.uploadingDocType = '';
    }

    async handleUploadFinished(event) {
        const uploadedFiles = event.detail.files;
        if (!uploadedFiles.length || !this.uploadingDocId) return;

        try {
            await updateDocumentStatus({
                checklistId: this.uploadingDocId,
                newStatus: 'Submitted',
                remarks: ''
            });
            await refreshApex(this.wiredAppResult);
            this.closeUploadModal();

            this.dispatchEvent(new ShowToastEvent({
                title: 'Document Uploaded',
                message: 'Document has been submitted for review.',
                variant: 'success'
            }));

            if (this.allComplete) {
                this.dispatchEvent(new CustomEvent('allcomplete', { bubbles: true }));
            }
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Upload Failed',
                message: error.body?.message || 'Failed to update document status.',
                variant: 'error'
            }));
        }
    }
}
