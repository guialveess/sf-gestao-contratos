public with sharing class ServiceContractTriggerHandler {

    private static final String RENEWAL_STATUS = 'Em Renovação';
    private static final Integer ANALYSIS_BATCH_SIZE = 1;

    public static void afterInsert(List<Contrato_de_Servico__c> newRecords) {
        List<Historico_Contratual__c> historyEntries = new List<Historico_Contratual__c>();
        Set<Id> contractsToAnalyze = new Set<Id>();
        for (Contrato_de_Servico__c contract : newRecords) {
            if (contract.Status__c == RENEWAL_STATUS) {
                contractsToAnalyze.add(contract.Id);
            }
            historyEntries.add(newHistoryEntry(
                contract.Id, 'Criação',
                'Contrato criado com status "' + contract.Status__c + '".',
                null, contract.Status__c
            ));
        }
        if (!historyEntries.isEmpty()) {
            insert historyEntries;
        }
        startRiskAnalysis(contractsToAnalyze);
    }

    public static void afterUpdate(List<Contrato_de_Servico__c> newRecords, Map<Id, Contrato_de_Servico__c> oldRecordsById) {
        List<Historico_Contratual__c> historyEntries = new List<Historico_Contratual__c>();
        Set<Id> contractsToAnalyze = new Set<Id>();
        for (Contrato_de_Servico__c contract : newRecords) {
            Contrato_de_Servico__c previous = oldRecordsById.get(contract.Id);
            Boolean movedToRenewal = contract.Status__c == RENEWAL_STATUS && previous.Status__c != RENEWAL_STATUS;
            if (movedToRenewal) {
                contractsToAnalyze.add(contract.Id);
            }
            historyEntries.addAll(buildChangeHistory(contract, previous));
        }
        if (!historyEntries.isEmpty()) {
            insert historyEntries;
        }
        startRiskAnalysis(contractsToAnalyze);
    }

    private static List<Historico_Contratual__c> buildChangeHistory(Contrato_de_Servico__c contract, Contrato_de_Servico__c previous) {
        List<Historico_Contratual__c> historyEntries = new List<Historico_Contratual__c>();

        if (contract.Status__c != previous.Status__c) {
            String eventType = (contract.Status__c == 'Cancelado') ? 'Cancelamento' : 'Alteração';
            historyEntries.add(newHistoryEntry(
                contract.Id, eventType,
                'Status alterado de "' + previous.Status__c + '" para "' + contract.Status__c + '".',
                previous.Status__c, contract.Status__c
            ));
        }

        if (contract.Valor_Mensal__c != previous.Valor_Mensal__c) {
            historyEntries.add(newHistoryEntry(
                contract.Id, 'Reajuste',
                'Valor mensal alterado de ' + formatCurrency(previous.Valor_Mensal__c) + ' para ' + formatCurrency(contract.Valor_Mensal__c) + '.',
                formatCurrency(previous.Valor_Mensal__c), formatCurrency(contract.Valor_Mensal__c)
            ));
        }

        if (contract.Data_de_Termino__c != previous.Data_de_Termino__c) {
            Boolean extended = contract.Data_de_Termino__c != null && previous.Data_de_Termino__c != null
                && contract.Data_de_Termino__c > previous.Data_de_Termino__c;
            String eventType = extended ? 'Renovação' : 'Alteração';
            historyEntries.add(newHistoryEntry(
                contract.Id, eventType,
                'Data de término alterada de ' + formatDate(previous.Data_de_Termino__c) + ' para ' + formatDate(contract.Data_de_Termino__c) + '.',
                formatDate(previous.Data_de_Termino__c), formatDate(contract.Data_de_Termino__c)
            ));
        }

        return historyEntries;
    }

    private static Historico_Contratual__c newHistoryEntry(Id contractId, String eventType, String description, String previousValue, String newValue) {
        return new Historico_Contratual__c(
            Contrato__c = contractId,
            Tipo_de_Evento__c = eventType,
            Descricao_do_Evento__c = description,
            Data_do_Evento__c = Datetime.now(),
            Usuario_Responsavel__c = UserInfo.getUserId(),
            Valor_Anterior__c = previousValue,
            Valor_Novo__c = newValue
        );
    }

    private static String formatCurrency(Decimal value) {
        return value == null ? '-' : 'R$ ' + value.setScale(2).format();
    }

    private static String formatDate(Date data) {
        return data == null ? '-' : data.format();
    }

    private static void startRiskAnalysis(Set<Id> contractIds) {
        if (contractIds.isEmpty() || Test.isRunningTest()) {
            return;
        }
        Database.executeBatch(new ContractRiskAnalysisBatch(contractIds), ANALYSIS_BATCH_SIZE);
    }
}
