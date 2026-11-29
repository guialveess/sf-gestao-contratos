import { LightningElement, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import interpretarPedido from '@salesforce/apex/ContratoCriacaoIAController.interpretarPedido';
import criarContrato from '@salesforce/apex/ContratoCriacaoIAController.criarContrato';
import listarClientesDisponiveis from '@salesforce/apex/ContratoCriacaoIAController.listarClientesDisponiveis';

export default class CriarContratoComIA extends LightningElement {
    descricao = '';
    sugestao;
    contratoIdCriado;
    isLoadingInterpretar = false;
    isLoadingCriar = false;
    opcoesClientes = [];
    avisoFechado = false;

    opcoesTipoContrato = [
        { label: 'Anual', value: 'Anual' },
        { label: 'Bienal', value: 'Bienal' },
        { label: 'Corporativo', value: 'Corporativo' }
    ];

    @wire(listarClientesDisponiveis)
    carregarClientes({ data, error }) {
        if (data) {
            this.opcoesClientes = data.map((conta) => ({
                label: conta.Name,
                value: conta.Id
            }));
        } else if (error) {
            this.mostrarErro('Não foi possível carregar a lista de clientes.');
        }
    }

    get urlNovoContrato() {
        return '/lightning/r/Contrato_de_Servico__c/' + this.contratoIdCriado + '/view';
    }

    get mostrarAvisoClienteNaoEncontrado() {
        return this.sugestao && this.sugestao.clienteNome && !this.sugestao.clienteId;
    }

    get mostrarAvisoObservacao() {
        return this.sugestao && this.sugestao.observacao && !this.avisoFechado;
    }

    handleFecharAviso() {
        this.avisoFechado = true;
    }

    handleDescricaoChange(event) {
        this.descricao = event.target.value;
    }

    handleInterpretar() {
        if (!this.descricao || !this.descricao.trim()) {
            this.mostrarErro('Descreva o contrato antes de gerar a sugestão.');
            return;
        }
        this.isLoadingInterpretar = true;
        interpretarPedido({ descricao: this.descricao })
            .then((resultado) => {
                this.sugestao = { ...resultado };
                this.avisoFechado = false;
            })
            .catch((erro) => {
                this.mostrarErro(this.mensagemDeErro(erro));
            })
            .finally(() => {
                this.isLoadingInterpretar = false;
            });
    }

    handleCampoChange(event) {
        const campo = event.target.dataset.campo;
        const valor = (campo === 'renovacaoAutomatica') ? event.detail.checked : event.detail.value;
        this.sugestao = { ...this.sugestao, [campo]: valor };
    }

    handleCriar() {
        this.isLoadingCriar = true;
        criarContrato({ dados: this.sugestao })
            .then((novoId) => {
                this.contratoIdCriado = novoId;
            })
            .catch((erro) => {
                this.mostrarErro(this.mensagemDeErro(erro));
            })
            .finally(() => {
                this.isLoadingCriar = false;
            });
    }

    handleReiniciar() {
        this.descricao = '';
        this.sugestao = undefined;
        this.contratoIdCriado = undefined;
        this.avisoFechado = false;
    }

    mensagemDeErro(erro) {
        return (erro && erro.body && erro.body.message) ? erro.body.message : 'Ocorreu um erro inesperado.';
    }

    mostrarErro(mensagem) {
        this.dispatchEvent(
            new ShowToastEvent({
                title: 'Erro',
                message: mensagem,
                variant: 'error'
            })
        );
    }
}
