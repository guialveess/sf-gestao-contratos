import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import { RefreshEvent } from 'lightning/refresh';
import enviarParaAssinatura from '@salesforce/apex/RubricaIntegrationController.enviarParaAssinatura';

export default class EnviarContratoAssinatura extends LightningElement {
    @api recordId;

    isLoading = false;
    resultado;

    handleEnviar() {
        this.isLoading = true;
        this.resultado = undefined;

        enviarParaAssinatura({ contratoId: this.recordId })
            .then((resposta) => {
                this.resultado = resposta;
                notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
                this.dispatchEvent(new RefreshEvent());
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
            })
            .finally(() => {
                this.isLoading = false;
            });
    }
}
