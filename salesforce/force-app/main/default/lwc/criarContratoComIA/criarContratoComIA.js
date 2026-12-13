import { LightningElement, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import interpretRequest from '@salesforce/apex/AIContractCreationController.interpretRequest';
import createContract from '@salesforce/apex/AIContractCreationController.createContract';
import listAvailableCustomers from '@salesforce/apex/AIContractCreationController.listAvailableCustomers';

export default class AIContractCreator extends LightningElement {
    description = '';
    suggestion;
    createdContractId;
    isInterpreting = false;
    isCreating = false;
    customerOptions = [];
    isNoticeDismissed = false;

    contractTypeOptions = [
        { label: 'Anual', value: 'Anual' },
        { label: 'Bienal', value: 'Bienal' },
        { label: 'Corporativo', value: 'Corporativo' },
        { label: 'Temporário', value: 'Temporário' }
    ];

    @wire(listAvailableCustomers)
    loadCustomers({ data, error }) {
        if (data) {
            this.customerOptions = data.map((account) => ({
                label: account.Name,
                value: account.Id
            }));
        } else if (error) {
            this.showError('Não foi possível carregar a lista de clientes.');
        }
    }

    get createdContractUrl() {
        return '/lightning/r/Contrato_de_Servico__c/' + this.createdContractId + '/view';
    }

    get showCustomerNotFoundWarning() {
        return this.suggestion && this.suggestion.customerName && !this.suggestion.customerId;
    }

    get showNotesNotice() {
        return this.suggestion && this.suggestion.notes && !this.isNoticeDismissed;
    }

    handleDismissNotice() {
        this.isNoticeDismissed = true;
    }

    handleDescriptionChange(event) {
        this.description = event.target.value;
    }

    handleInterpret() {
        if (!this.description || !this.description.trim()) {
            this.showError('Descreva o contrato antes de gerar a sugestão.');
            return;
        }
        this.isInterpreting = true;
        interpretRequest({ description: this.description })
            .then((suggestion) => {
                this.suggestion = { ...suggestion };
                this.isNoticeDismissed = false;
            })
            .catch((error) => {
                this.showError(this.errorMessage(error));
            })
            .finally(() => {
                this.isInterpreting = false;
            });
    }

    handleFieldChange(event) {
        const field = event.target.dataset.field;
        const value = field === 'autoRenewal' ? event.detail.checked : event.detail.value;
        this.suggestion = { ...this.suggestion, [field]: value };
    }

    handleCreate() {
        this.isCreating = true;
        createContract({ suggestionJson: JSON.stringify(this.suggestion) })
            .then((contractId) => {
                this.createdContractId = contractId;
            })
            .catch((error) => {
                this.showError(this.errorMessage(error));
            })
            .finally(() => {
                this.isCreating = false;
            });
    }

    handleReset() {
        this.description = '';
        this.suggestion = undefined;
        this.createdContractId = undefined;
        this.isNoticeDismissed = false;
    }

    errorMessage(error) {
        return (error && error.body && error.body.message) || 'Ocorreu um erro inesperado.';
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
}
