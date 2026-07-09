import { LightningElement, api, wire, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getStageProgress from '@salesforce/apex/LoanApplicationController.getStageProgress';
import advanceStage from '@salesforce/apex/LoanApplicationController.advanceStage';

export default class LoanWorkflowProgress extends LightningElement {
    @api recordId;
    @track isAdvancing = false;

    wiredStagesResult;
    stagesData = [];

    @wire(getStageProgress, { applicationId: '$recordId' })
    wiredStages(result) {
        this.wiredStagesResult = result;
        if (result.data) {
            this.stagesData = result.data;
        }
    }

    get isLoading() {
        return !this.wiredStagesResult;
    }

    get stages() {
        const total = this.stagesData.length;
        return this.stagesData.map((s, index) => ({
            ...s,
            displayIndex: index + 1,
            isLast: index === total - 1,
            containerCss: 'los-timeline-item',
            nodeCss: `los-node ${s.isCompleted ? 'los-node-completed' : ''} ${s.isCurrent ? 'los-node-current' : ''} ${!s.isCompleted && !s.isCurrent ? 'los-node-upcoming' : ''}`,
            connectorCss: `los-connector ${s.isCompleted ? 'los-connector-done' : ''}`,
            labelCss: `slds-text-body_small ${s.isCurrent ? 'slds-text-title_bold' : ''} ${s.isCompleted ? 'slds-text-color_weak' : ''}`
        }));
    }

    get currentStage() {
        const current = this.stagesData.find(s => s.isCurrent);
        return current?.stageName || '';
    }

    get nextStage() {
        const currentIdx = this.stagesData.findIndex(s => s.isCurrent);
        if (currentIdx >= 0 && currentIdx < this.stagesData.length - 1) {
            return this.stagesData[currentIdx + 1]?.stageName;
        }
        return null;
    }

    get canAdvance() {
        const nonAdvanceable = ['Disbursement', 'Rejected', 'Withdrawn'];
        return this.currentStage && !nonAdvanceable.includes(this.currentStage) && !!this.nextStage;
    }

    async handleAdvanceStage() {
        this.isAdvancing = true;
        try {
            const newStage = await advanceStage({ applicationId: this.recordId });
            await refreshApex(this.wiredStagesResult);
            this.dispatchEvent(new ShowToastEvent({
                title: 'Stage Advanced',
                message: `Application moved to: ${newStage}`,
                variant: 'success'
            }));
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error',
                message: error.body?.message || 'Failed to advance stage.',
                variant: 'error'
            }));
        } finally {
            this.isAdvancing = false;
        }
    }
}
