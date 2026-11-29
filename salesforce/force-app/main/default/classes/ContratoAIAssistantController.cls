public with sharing class ContratoAIAssistantController {

    @AuraEnabled
    public static ContratoAIAnalysisService.ResultadoAnalise analisarContrato(Id contratoId) {
        try {
            return ContratoAIAnalysisService.analisar(contratoId, 'Manual (Botão)');
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }
}
