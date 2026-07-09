import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getAlerts from '@salesforce/apex/ConsumerAlertController.getAlerts';
import acknowledge from '@salesforce/apex/ConsumerAlertController.acknowledge';
import dismiss from '@salesforce/apex/ConsumerAlertController.dismiss';

const SEVERITY_THEME = {
    Critical: 'slds-theme_error',
    Warning: 'slds-theme_warning',
    Info: 'slds-theme_info'
};

const SEVERITY_ICON = {
    Critical: 'utility:error',
    Warning: 'utility:warning',
    Info: 'utility:info'
};

export default class ConsumerAlerts extends LightningElement {
    @api recordId;
    @api cardTitle = 'Alerts & Notifications';
    alerts = [];
    wiredResult;

    @wire(getAlerts, { recordId: '$recordId' })
    wiredAlerts(result) {
        this.wiredResult = result;
        if (result.data) {
            this.alerts = result.data.map((a) => ({
                ...a,
                theme: `slds-box slds-box_x-small slds-m-bottom_x-small ${SEVERITY_THEME[a.Severity__c] || 'slds-theme_info'}`,
                iconName: SEVERITY_ICON[a.Severity__c] || 'utility:info'
            }));
        } else if (result.error) {
            this.alerts = [];
        }
    }

    get hasAlerts() {
        return this.alerts && this.alerts.length > 0;
    }

    get alertCount() {
        return this.alerts ? this.alerts.length : 0;
    }

    handleAcknowledge(event) {
        const alertId = event.target.dataset.id;
        acknowledge({ alertId })
            .then(() => this.afterAction('Alert acknowledged'))
            .catch((e) => this.showError(e));
    }

    handleDismiss(event) {
        const alertId = event.target.dataset.id;
        dismiss({ alertId })
            .then(() => this.afterAction('Alert dismissed'))
            .catch((e) => this.showError(e));
    }

    afterAction(message) {
        this.dispatchEvent(new ShowToastEvent({ title: message, variant: 'success' }));
        return refreshApex(this.wiredResult);
    }

    showError(error) {
        const message = error && error.body && error.body.message ? error.body.message : 'Unexpected error';
        this.dispatchEvent(new ShowToastEvent({ title: 'Error', message, variant: 'error' }));
    }
}
