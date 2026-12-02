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
                if (resposta.sucesso) {
                    this.resultado = resposta;
                } else {
                    this.showError(resposta.mensagem);
                }
            })
            .catch((erro) => {
                const mensagem = (erro && erro.body && erro.body.message)
                    ? erro.body.message
                    : 'Falha ao enviar o contrato para assinatura.';
                this.showError(mensagem);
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
        publish(this.messageContext, CONTRATO_ATUALIZADO_CHANNEL, { recordId: this.recordId });
    }
}
