public with sharing class ContractRiskAnalysisBatch implements Database.Batchable<SObject>, Database.AllowsCallouts {

    private final Set<Id> contractIds;

    public ContractRiskAnalysisBatch(Set<Id> contractIds) {
        this.contractIds = contractIds;
    }

    public Database.QueryLocator start(Database.BatchableContext context) {
        return Database.getQueryLocator([
            SELECT Id
            FROM Contrato_de_Servico__c
            WHERE Id IN :contractIds
        ]);
    }

    public void execute(Database.BatchableContext context, List<Contrato_de_Servico__c> scope) {
        for (Contrato_de_Servico__c contract : scope) {
            try {
                ContractRiskAnalysisService.analyze(contract.Id, AIIntegrationLogger.ORIGIN_AUTOMATIC);
            } catch (ContractRiskAnalysisService.ContractRiskAnalysisException e) {
                System.debug(LoggingLevel.ERROR, 'AI risk analysis failed for contract ' + contract.Id + ': ' + e.getMessage());
            }
        }
    }

    public void finish(Database.BatchableContext context) {}
}
