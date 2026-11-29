import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import { RefreshEvent } from 'lightning/refresh';
import analisarContrato from '@salesforce/apex/ContratoAIAssistantController.analisarContrato';

export default class ContratoAiAssistant extends LightningElement {
    @api recordId;

    isLoading = false;
    resultado;

    get badgeClass() {
        const base = 'slds-notify slds-notify_alert slds-theme_alert-texture slds-p-around_small';
        if (!this.resultado || !this.resultado.risco) {
            return base + ' slds-theme_info';
        }
        if (this.resultado.risco === 'Alto') {
            return base + ' slds-theme_error';
        }
        if (this.resultado.risco === 'Médio') {
            return base + ' slds-theme_warning';
        }
        return base + ' slds-theme_success';
    }

    handleAnalisar() {
        this.isLoading = true;
        this.resultado = undefined;

        analisarContrato({ contratoId: this.recordId })
            .then((resposta) => {
                this.resultado = resposta;
                // avisa a Lightning Data Service que o registro mudou
                notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
                // forca a atualizacao dos componentes padrao da pagina
                // (ex: o painel "Detalhes"), sem precisar de F5
                this.dispatchEvent(new RefreshEvent());
            })
            .catch((erro) => {
                const mensagem = (erro && erro.body && erro.body.message)
                    ? erro.body.message
                    : 'Falha ao analisar o contrato com IA.';
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Erro na análise de IA',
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
