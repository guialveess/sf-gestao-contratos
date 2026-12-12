public with sharing class AIIntegrationLogger {

    public static final String ORIGIN_MANUAL = 'Manual (Botão)';
    public static final String ORIGIN_AUTOMATIC = 'Automática (Trigger)';

    private static final String STATUS_SUCCESS = 'Sucesso';
    private static final String STATUS_FAILURE = 'Falha';
    private static final Integer MAX_LONG_TEXT_LENGTH = 32768;

    public static Id logSuccess(
        Id contractId,
        Id promptConfigurationId,
        String model,
        String origin,
        AICompletionService.CompletionResult call
    ) {
        Log_Integracao_IA__c log = new Log_Integracao_IA__c(
            Contrato__c = contractId,
            Prompt_Utilizado__c = promptConfigurationId,
            Modelo_IA__c = model,
            Origem__c = origin,
            Status__c = STATUS_SUCCESS,
            Duracao_ms__c = call.durationMs,
            Tokens_Prompt__c = call.promptTokens,
            Tokens_Resposta__c = call.completionTokens,
            Tokens_Total__c = call.totalTokens,
            Resposta_Bruta__c = call.content?.left(MAX_LONG_TEXT_LENGTH)
        );
        insert log;
        return log.Id;
    }

    public static void logFailure(
        Id contractId,
        Id promptConfigurationId,
        String model,
        String origin,
        String errorMessage
    ) {
        Database.SaveResult result = EventBus.publish(new AI_Log_Event__e(
            Contract_Id__c = contractId,
            Prompt_Configuration_Id__c = promptConfigurationId,
            Model__c = model,
            Origin__c = origin,
            Error_Message__c = errorMessage?.left(MAX_LONG_TEXT_LENGTH)
        ));
        if (!result.isSuccess()) {
            System.debug(LoggingLevel.ERROR, 'Could not publish AI failure log: ' + result.getErrors());
        }
    }

    public static void saveFailureLogs(List<AI_Log_Event__e> events) {
        List<Log_Integracao_IA__c> logs = new List<Log_Integracao_IA__c>();
        for (AI_Log_Event__e event : events) {
            logs.add(new Log_Integracao_IA__c(
                Contrato__c = event.Contract_Id__c,
                Prompt_Utilizado__c = event.Prompt_Configuration_Id__c,
                Modelo_IA__c = event.Model__c,
                Origem__c = event.Origin__c,
                Status__c = STATUS_FAILURE,
                Mensagem_de_Erro__c = event.Error_Message__c
            ));
        }
        insert logs;
    }
}
