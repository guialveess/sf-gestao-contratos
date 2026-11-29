import { LightningElement, api, wire } from 'lwc';
import listarHistoricos from '@salesforce/apex/HistoricoContratualController.listarHistoricos';

const ICONE_POR_TIPO = {
    'Criação': 'utility:add',
    'Alteração': 'utility:edit',
    'Aditivo': 'utility:attach',
    'Renovação': 'utility:refresh',
    'Cancelamento': 'utility:close',
    'Reajuste': 'utility:currency',
    'Análise de IA': 'utility:einstein'
};

const TIPO_IA = 'Análise de IA';

export default class HistoricoContratualTimeline extends LightningElement {
    @api recordId;

    itens = [];
    carregando = true;
    temErro = false;

    @wire(listarHistoricos, { contratoId: '$recordId' })
    carregarHistoricos({ data, error }) {
        this.carregando = false;
        if (data) {
            this.temErro = false;
            this.itens = data.map((registro) => this.montarItem(registro));
        } else if (error) {
            this.temErro = true;
            this.itens = [];
        }
    }

    montarItem(registro) {
        const isIA = registro.Tipo_de_Evento__c === TIPO_IA;
        return {
            id: registro.Id,
            tipo: registro.Tipo_de_Evento__c,
            descricao: registro.Descricao_do_Evento__c,
            dataFormatada: this.formatarData(registro.Data_do_Evento__c),
            usuarioNome: registro.Usuario_Responsavel__r ? registro.Usuario_Responsavel__r.Name : 'Sistema',
            isIA: isIA,
            itemClass: isIA
                ? 'timeline-item timeline-item_ia'
                : 'timeline-item',
            marcadorClass: isIA
                ? 'timeline-marcador timeline-marcador_ia'
                : 'timeline-marcador',
            iconName: ICONE_POR_TIPO[registro.Tipo_de_Evento__c] || 'utility:activity',
            iconVariant: isIA ? 'inverse' : 'default'
        };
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
