import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { subscribe, unsubscribe, MessageContext } from 'lightning/messageService';
import listarHistoricos from '@salesforce/apex/HistoricoContratualController.listarHistoricos';
import CONTRATO_ATUALIZADO_CHANNEL from '@salesforce/messageChannel/ContratoAtualizado__c';

const ICONE_POR_TIPO = {
    'Criação': 'utility:add',
    'Alteração': 'utility:edit',
    'Aditivo': 'utility:attach',
    'Renovação': 'utility:refresh',
    'Cancelamento': 'utility:close',
    'Reajuste': 'utility:currency',
    'Análise de IA': 'utility:einstein',
    'Integração': 'utility:link'
};

const TIPO_IA = 'Análise de IA';
const TIPO_INTEGRACAO = 'Integração';

export default class HistoricoContratualTimeline extends LightningElement {
    @api recordId;

    itens = [];
    carregando = true;
    temErro = false;

    wiredResultadoHistoricos;
    assinaturaMensagem;

    @wire(MessageContext)
    messageContext;

    @wire(listarHistoricos, { contratoId: '$recordId' })
    carregarHistoricos(resultado) {
        this.wiredResultadoHistoricos = resultado;
        const { data, error } = resultado;
        this.carregando = false;
        if (data) {
            this.temErro = false;
            this.itens = data.map((registro) => this.montarItem(registro));
        } else if (error) {
            this.temErro = true;
            this.itens = [];
        }
    }

    connectedCallback() {
        this.assinaturaMensagem = subscribe(
            this.messageContext,
            CONTRATO_ATUALIZADO_CHANNEL,
            (mensagem) => this.handleContratoAtualizado(mensagem)
        );
    }

    disconnectedCallback() {
        unsubscribe(this.assinaturaMensagem);
        this.assinaturaMensagem = undefined;
    }

    handleContratoAtualizado(mensagem) {
        if (mensagem && mensagem.recordId === this.recordId) {
            refreshApex(this.wiredResultadoHistoricos);
        }
    }

    montarItem(registro) {
        const isIA = registro.Tipo_de_Evento__c === TIPO_IA;
        const isIntegracao = registro.Tipo_de_Evento__c === TIPO_INTEGRACAO;
        return {
            id: registro.Id,
            tipo: registro.Tipo_de_Evento__c,
            descricao: registro.Descricao_do_Evento__c,
            dataFormatada: this.formatarData(registro.Data_do_Evento__c),
            usuarioNome: registro.Usuario_Responsavel__r ? registro.Usuario_Responsavel__r.Name : 'Sistema',
            isIA: isIA,
            isIntegracao: isIntegracao,
            itemClass: this.classeItem(isIA, isIntegracao),
            marcadorClass: this.classeMarcador(isIA, isIntegracao),
            iconName: ICONE_POR_TIPO[registro.Tipo_de_Evento__c] || 'utility:activity',
            iconVariant: isIA || isIntegracao ? 'inverse' : 'default'
        };
    }

    classeItem(isIA, isIntegracao) {
        if (isIA) {
            return 'timeline-item timeline-item_ia';
        }
        if (isIntegracao) {
            return 'timeline-item timeline-item_integracao';
        }
        return 'timeline-item';
    }

    classeMarcador(isIA, isIntegracao) {
        if (isIA) {
            return 'timeline-marcador timeline-marcador_ia';
        }
        if (isIntegracao) {
            return 'timeline-marcador timeline-marcador_integracao';
        }
        return 'timeline-marcador';
    }

    formatarData(valor) {
        if (!valor) {
            return '';
        }
        return new Intl.DateTimeFormat('pt-BR', {
            dateStyle: 'short',
            timeStyle: 'short'
        }).format(new Date(valor));
    }

    get temItens() {
        return this.itens && this.itens.length > 0;
    }

    get mostrarVazio() {
        return !this.carregando && !this.temErro && !this.temItens;
    }
}
