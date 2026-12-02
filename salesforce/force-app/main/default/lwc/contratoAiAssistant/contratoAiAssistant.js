import { LightningElement, api, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import { RefreshEvent } from 'lightning/refresh';
import { publish, MessageContext } from 'lightning/messageService';
import CONTRACT_UPDATED_CHANNEL from '@salesforce/messageChannel/ContratoAtualizado__c';
import analyzeContract from '@salesforce/apex/ContractRiskAnalysisController.analyzeContract';

const RISK_THEME = {
    'Alto': 'slds-theme_error',
    'Médio': 'slds-theme_warning',
    'Baixo': 'slds-theme_success'
};

export default class ContractRiskAssistant extends LightningElement {
    @api recordId;

    isLoading = false;
    result;

    @wire(MessageContext)
    messageContext;

    get badgeClass() {
        const base = 'slds-notify slds-notify_alert slds-theme_alert-texture slds-p-around_small';
        const theme = (this.result && RISK_THEME[this.result.risk]) || 'slds-theme_info';
        return `${base} ${theme}`;
    }

    handleAnalyze() {
        this.isLoading = true;
        this.result = undefined;

        analyzeContract({ contractId: this.recordId })
            .then((result) => {
                this.result = result;
                this.notifyContractUpdated();
            })
            .catch((error) => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Erro na análise de IA',
                        message: (error && error.body && error.body.message) || 'Falha ao analisar o contrato com IA.',
                        variant: 'error'
                    })
                );
            })
            .finally(() => {
                this.isLoading = false;
            });
    }

    notifyContractUpdated() {
        notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
        this.dispatchEvent(new RefreshEvent());
        publish(this.messageContext, CONTRACT_UPDATED_CHANNEL, { recordId: this.recordId });
    }
}
