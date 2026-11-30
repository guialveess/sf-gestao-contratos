public with sharing class RubricaIntegrationController {

    public class ResultadoEnvio {
        @AuraEnabled public Boolean sucesso;
        @AuraEnabled public String mensagem;
        @AuraEnabled public String linkVerificacao;
    }

    @AuraEnabled
    public static ResultadoEnvio enviarParaAssinatura(Id contratoId) {
        try {
            return RubricaIntegrationService.enviarParaAssinatura(contratoId);
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }
}
