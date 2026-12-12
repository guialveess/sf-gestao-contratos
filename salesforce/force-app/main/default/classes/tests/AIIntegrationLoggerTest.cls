@isTest
private class AIIntegrationLoggerTest {

    @isTest
    static void failureLogSurvivesTransactionRollback() {
        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(Objeto_do_Contrato__c = 'Test', Status__c = 'Ativo');
        insert contract;

        Test.startTest();
        Savepoint beforeFailure = Database.setSavepoint();
        AIIntegrationLogger.logFailure(contract.Id, null, 'test-model', AIIntegrationLogger.ORIGIN_MANUAL, 'simulated failure');
        Database.rollback(beforeFailure);
        Test.stopTest();

        List<Log_Integracao_IA__c> logs = [
            SELECT Status__c, Origem__c, Mensagem_de_Erro__c
            FROM Log_Integracao_IA__c
            WHERE Contrato__c = :contract.Id
        ];
        System.assertEquals(1, logs.size());
        System.assertEquals('Falha', logs[0].Status__c);
        System.assertEquals(AIIntegrationLogger.ORIGIN_MANUAL, logs[0].Origem__c);
        System.assertEquals('simulated failure', logs[0].Mensagem_de_Erro__c);
    }

    @isTest
    static void successLogStoresCallMetrics() {
        AICompletionService.CompletionResult call = new AICompletionService.CompletionResult();
        call.content = '{"ok": true}';
        call.durationMs = 150;
        call.promptTokens = 10;
        call.completionTokens = 5;
        call.totalTokens = 15;

        Id logId = AIIntegrationLogger.logSuccess(null, null, 'test-model', AIIntegrationLogger.ORIGIN_MANUAL, call);

        Log_Integracao_IA__c log = [SELECT Status__c, Tokens_Total__c, Duracao_ms__c FROM Log_Integracao_IA__c WHERE Id = :logId];
        System.assertEquals('Sucesso', log.Status__c);
        System.assertEquals(15, log.Tokens_Total__c);
        System.assertEquals(150, log.Duracao_ms__c);
    }
}
