public with sharing class ContratoAIAssistantController {

    @AuraEnabled
    public static ContratoAIAnalysisService.ResultadoAnalise analisarContrato(Id contratoId) {
        try {
            return ContratoAIAnalysisService.analisar(contratoId, AIIntegrationLogger.ORIGIN_MANUAL);
        } catch (Exception e) {
            throw AuraExceptions.wrap(e);
        }
    }
}
