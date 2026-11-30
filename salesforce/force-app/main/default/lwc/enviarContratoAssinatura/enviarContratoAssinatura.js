import { LightningElement, api, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import { RefreshEvent } from 'lightning/refresh';
import { publish, MessageContext } from 'lightning/messageService';
import CONTRATO_ATUALIZADO_CHANNEL from '@salesforce/messageChannel/ContratoAtualizado__c';
import enviarParaAssinatura from '@salesforce/apex/RubricaIntegrationController.enviarParaAssinatura';

export default class EnviarContratoAssinatura extends LightningElement {
    @api recordId;

    isLoading = false;
    resultado;

    @wire(MessageContext)
    messageContext;

    handleEnviar() {
        this.isLoading = true;
        this.resultado = undefined;

        enviarParaAssinatura({ contratoId: this.recordId })
            .then((resposta) => {
                this.resultado = resposta;
                notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
                this.dispatchEvent(new RefreshEvent());
                publish(this.messageContext, CONTRATO_ATUALIZADO_CHANNEL, { recordId: this.recordId });
            })
            .catch((erro) => {
                const mensagem = (erro && erro.body && erro.body.message)
                    ? erro.body.message
                    : 'Falha ao enviar o contrato para assinatura.';
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Erro',
                        message: mensagem,
                        variant: 'error'
                    })
                );
                notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
                this.dispatchEvent(new RefreshEvent());
                publish(this.messageContext, CONTRATO_ATUALIZADO_CHANNEL, { recordId: this.recordId });
            })
            .finally(() => {
                this.isLoading = false;
            });
    }
}
