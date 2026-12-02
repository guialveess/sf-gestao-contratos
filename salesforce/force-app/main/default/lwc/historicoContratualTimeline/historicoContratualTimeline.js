import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { subscribe, unsubscribe, MessageContext } from 'lightning/messageService';
import listHistory from '@salesforce/apex/ContractHistoryController.listHistory';
import CONTRACT_UPDATED_CHANNEL from '@salesforce/messageChannel/ContratoAtualizado__c';

const ICON_BY_EVENT_TYPE = {
    'Criação': 'utility:add',
    'Alteração': 'utility:edit',
    'Aditivo': 'utility:attach',
    'Renovação': 'utility:refresh',
    'Cancelamento': 'utility:close',
    'Reajuste': 'utility:currency',
    'Análise de IA': 'utility:einstein',
    'Integração': 'utility:link'
};

const EVENT_TYPE_AI = 'Análise de IA';
const EVENT_TYPE_INTEGRATION = 'Integração';

export default class ContractHistoryTimeline extends LightningElement {
    @api recordId;

    items = [];
    isLoading = true;
    hasError = false;

    wiredHistory;
    subscription;

    @wire(MessageContext)
    messageContext;

    @wire(listHistory, { contractId: '$recordId' })
    loadHistory(result) {
        this.wiredHistory = result;
        const { data, error } = result;
        this.isLoading = false;
        if (data) {
            this.hasError = false;
            this.items = data.map((record) => this.toItem(record));
        } else if (error) {
            this.hasError = true;
            this.items = [];
        }
    }

    connectedCallback() {
        this.subscription = subscribe(
            this.messageContext,
            CONTRACT_UPDATED_CHANNEL,
            (message) => this.handleContractUpdated(message)
        );
    }

    disconnectedCallback() {
        unsubscribe(this.subscription);
        this.subscription = undefined;
    }

    handleContractUpdated(message) {
        if (message && message.recordId === this.recordId) {
            refreshApex(this.wiredHistory);
        }
    }

    toItem(record) {
        const isAi = record.Tipo_de_Evento__c === EVENT_TYPE_AI;
        const isIntegration = record.Tipo_de_Evento__c === EVENT_TYPE_INTEGRATION;
        return {
            id: record.Id,
            eventType: record.Tipo_de_Evento__c,
            description: record.Descricao_do_Evento__c,
            formattedDate: this.formatDate(record.Data_do_Evento__c),
            userName: record.Usuario_Responsavel__r ? record.Usuario_Responsavel__r.Name : 'Sistema',
            isAi,
            isIntegration,
            itemClass: this.itemClass(isAi, isIntegration),
            markerClass: this.markerClass(isAi, isIntegration),
            iconName: ICON_BY_EVENT_TYPE[record.Tipo_de_Evento__c] || 'utility:activity',
            iconVariant: isAi || isIntegration ? 'inverse' : 'default'
        };
    }

    itemClass(isAi, isIntegration) {
        if (isAi) {
            return 'timeline-item timeline-item_ai';
        }
        if (isIntegration) {
            return 'timeline-item timeline-item_integration';
        }
        return 'timeline-item';
    }

    markerClass(isAi, isIntegration) {
        if (isAi) {
            return 'timeline-marker timeline-marker_ai';
        }
        if (isIntegration) {
            return 'timeline-marker timeline-marker_integration';
        }
        return 'timeline-marker';
    }

    formatDate(value) {
        if (!value) {
            return '';
        }
        return new Intl.DateTimeFormat('pt-BR', {
            dateStyle: 'short',
            timeStyle: 'short'
        }).format(new Date(value));
    }

    get hasItems() {
        return this.items && this.items.length > 0;
    }

    get showEmptyState() {
        return !this.isLoading && !this.hasError && !this.hasItems;
    }
}
