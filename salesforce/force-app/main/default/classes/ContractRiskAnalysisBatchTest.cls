@isTest
private class ContractRiskAnalysisBatchTest {

    private class AIResponseMock implements HttpCalloutMock {
        private final Integer statusCode;

        AIResponseMock(Integer statusCode) {
            this.statusCode = statusCode;
        }

        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(statusCode);
            res.setBody(statusCode != 200 ? 'simulated error' : JSON.serialize(new Map<String, Object>{
                'choices' => new List<Object>{
                    new Map<String, Object>{
                        'message' => new Map<String, Object>{
                            'content' => '{"risco":"Alto","recomendacao":"Contact the customer."}'
                        }
                    }
                }
            }));
            return res;
        }
    }

    @TestSetup
    static void setup() {
        insert new Prompt_Configuration__c(
            Name = 'Analise_Renovacao_Contrato',
            Prompt__c = 'Analyze the contract and answer in JSON.',
            Modelo_IA__c = 'test-model',
            Ativo__c = true
        );
        insert new Contrato_de_Servico__c(Objeto_do_Contrato__c = 'Test', Status__c = 'Ativo');
    }

    @isTest
    static void analyzesTheContractAsAnAutomaticCall() {
        Contrato_de_Servico__c contract = [SELECT Id FROM Contrato_de_Servico__c LIMIT 1];
        Test.setMock(HttpCalloutMock.class, new AIResponseMock(200));

        Test.startTest();
        Database.executeBatch(new ContractRiskAnalysisBatch(new Set<Id>{ contract.Id }), 1);
        Test.stopTest();

        Contrato_de_Servico__c analyzed = [SELECT Risco_de_Nao_Renovacao__c FROM Contrato_de_Servico__c WHERE Id = :contract.Id];
        System.assertEquals('Alto', analyzed.Risco_de_Nao_Renovacao__c);

        Log_Integracao_IA__c log = [SELECT Origem__c, Status__c FROM Log_Integracao_IA__c WHERE Contrato__c = :contract.Id];
        System.assertEquals(AIIntegrationLogger.ORIGIN_AUTOMATIC, log.Origem__c);
        System.assertEquals('Sucesso', log.Status__c);
    }

    @isTest
    static void aFailedAnalysisDoesNotAbortTheBatchAndIsLogged() {
        Contrato_de_Servico__c contract = [SELECT Id FROM Contrato_de_Servico__c LIMIT 1];
        Test.setMock(HttpCalloutMock.class, new AIResponseMock(500));

        Test.startTest();
        Database.executeBatch(new ContractRiskAnalysisBatch(new Set<Id>{ contract.Id }), 1);
        Test.stopTest();
        Test.getEventBus().deliver();

        Log_Integracao_IA__c log = [SELECT Status__c FROM Log_Integracao_IA__c WHERE Contrato__c = :contract.Id];
        System.assertEquals('Falha', log.Status__c);
    }
}
