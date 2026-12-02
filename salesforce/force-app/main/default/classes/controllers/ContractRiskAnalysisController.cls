public with sharing class ContractRiskAnalysisController {

    @AuraEnabled
    public static ContractRiskAnalysisService.AnalysisResult analyzeContract(Id contractId) {
        try {
            return ContractRiskAnalysisService.analyze(contractId, AIIntegrationLogger.ORIGIN_MANUAL);
        } catch (Exception e) {
            throw AuraExceptions.wrap(e);
        }
    }
}
