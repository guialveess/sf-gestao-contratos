import { LightningElement, api, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import { RefreshEvent } from 'lightning/refresh';
import { publish, MessageContext } from 'lightning/messageService';
import CONTRACT_UPDATED_CHANNEL from '@salesforce/messageChannel/ContratoAtualizado__c';
import sendForSignature from '@salesforce/apex/RubricaIntegrationController.sendForSignature';

export default class ContractSignatureSender extends LightningElement {
    @api recordId;

    isLoading = false;
    result;

    @wire(MessageContext)
    messageContext;

    handleSend() {
        this.isLoading = true;
        this.result = undefined;

        sendForSignature({ contractId: this.recordId })
            .then((result) => {
                if (result.success) {
                    this.result = result;
                } else {
                    this.showError(result.message);
                }
            })
            .catch((error) => {
                this.showError((error && error.body && error.body.message) || 'Falha ao enviar o contrato para assinatura.');
            })
            .finally(() => {
                this.isLoading = false;
                this.notifyContractUpdated();
            });
    }

    showError(message) {
        this.dispatchEvent(
            new ShowToastEvent({
                title: 'Erro',
                message,
                variant: 'error'
            })
        );
    }

    notifyContractUpdated() {
        notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
        this.dispatchEvent(new RefreshEvent());
        publish(this.messageContext, CONTRACT_UPDATED_CHANNEL, { recordId: this.recordId });
    }
}
