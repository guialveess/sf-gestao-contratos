@isTest
private class ContractRiskAnalysisServiceTest {

    private class SuccessfulAIResponseMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setHeader('Content-Type', 'application/json');
            res.setBody(JSON.serialize(new Map<String, Object>{
                'choices' => new List<Object>{
                    new Map<String, Object>{
                        'message' => new Map<String, Object>{
                            'content' => '{"risco":"Alto","recomendacao":"Entrar em contato imediatamente com o cliente."}'
                        }
                    }
                },
                'usage' => new Map<String, Object>{
                    'prompt_tokens' => 120,
                    'completion_tokens' => 40,
                    'total_tokens' => 160
                }
            }));
            return res;
        }
    }

    private class FailedAIResponseMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(500);
            res.setBody('Erro interno simulado.');
            return res;
        }
    }

    @testSetup
    static void setup() {
        insert new Prompt_Configuration__c(
            Name = 'Analise_Renovacao_Contrato',
            Prompt__c = 'Analise o contrato a seguir e responda em JSON com risco e recomendacao.',
            Modelo_IA__c = 'modelo-de-teste',
            Ativo__c = true
        );
    }

    @isTest
    static void successfulAnalysisUpdatesContractAndCreatesHistory() {
        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Risco_de_Nao_Renovacao__c = 'Baixo'
        );
        insert contract;

        Test.setMock(HttpCalloutMock.class, new SuccessfulAIResponseMock());

        Test.startTest();
        ContractRiskAnalysisService.AnalysisResult result = ContractRiskAnalysisService.analyze(contract.Id, 'Manual (Botão)');
        Test.stopTest();

        System.assertEquals('Alto', result.risk);

        Contrato_de_Servico__c updated = [
            SELECT Risco_de_Nao_Renovacao__c, Recomendacao_da_IA__c, Data_Ultima_Analise_IA__c
            FROM Contrato_de_Servico__c
            WHERE Id = :contract.Id
        ];
        System.assertEquals('Alto', updated.Risco_de_Nao_Renovacao__c);
        System.assertNotEquals(null, updated.Data_Ultima_Analise_IA__c);

        List<Historico_Contratual__c> historyEntries = [
            SELECT Valor_Anterior__c, Valor_Novo__c, Descricao_do_Evento__c
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contract.Id AND Tipo_de_Evento__c = 'Análise de IA'
        ];
        System.assertEquals(1, historyEntries.size(), 'Every successful AI analysis must create a history entry, even when the risk changes.');
        System.assertEquals('Baixo', historyEntries[0].Valor_Anterior__c);
        System.assertEquals('Alto', historyEntries[0].Valor_Novo__c);

        List<Log_Integracao_IA__c> logs = [SELECT Status__c FROM Log_Integracao_IA__c WHERE Contrato__c = :contract.Id];
        System.assertEquals(1, logs.size());
        System.assertEquals('Sucesso', logs[0].Status__c);
    }

    @isTest
    static void repeatedRiskStillCreatesHistoryEntry() {
        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Risco_de_Nao_Renovacao__c = 'Alto'
        );
        insert contract;

        Test.setMock(HttpCalloutMock.class, new SuccessfulAIResponseMock());

        Test.startTest();
        ContractRiskAnalysisService.analyze(contract.Id, 'Automática (Trigger)');
        Test.stopTest();

        List<Historico_Contratual__c> historyEntries = [
            SELECT Valor_Anterior__c, Valor_Novo__c
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contract.Id AND Tipo_de_Evento__c = 'Análise de IA'
        ];
        System.assertEquals(1, historyEntries.size(), 'Even when the risk does not change (Alto -> Alto), the analysis must be recorded in the history.');
        System.assertEquals('Alto', historyEntries[0].Valor_Anterior__c);
        System.assertEquals('Alto', historyEntries[0].Valor_Novo__c);
    }

    @isTest
    static void failedAICallCreatesNoHistoryAndThrows() {
        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo'
        );
        insert contract;

        Test.setMock(HttpCalloutMock.class, new FailedAIResponseMock());

        Boolean exceptionThrown = false;
        Test.startTest();
        try {
            ContractRiskAnalysisService.analyze(contract.Id, 'Manual (Botão)');
        } catch (ContractRiskAnalysisService.ContractRiskAnalysisException e) {
            exceptionThrown = true;
        }
        Test.stopTest();

        System.assertEquals(true, exceptionThrown, 'A failed AI call must throw ContractRiskAnalysisException.');

        Integer aiHistoryCount = [
            SELECT COUNT()
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contract.Id AND Tipo_de_Evento__c = 'Análise de IA'
        ];
        System.assertEquals(0, aiHistoryCount, 'A failed analysis must not create an AI analysis history entry.');

        List<Log_Integracao_IA__c> logs = [SELECT Status__c FROM Log_Integracao_IA__c WHERE Contrato__c = :contract.Id];
        System.assertEquals(1, logs.size());
        System.assertEquals('Falha', logs[0].Status__c);
    }

    @isTest
    static void controllerReturnsTheAnalysisAndExposesFailureMessages() {
        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(Objeto_do_Contrato__c = 'Licença de Teste', Status__c = 'Ativo');
        insert contract;

        Test.setMock(HttpCalloutMock.class, new SuccessfulAIResponseMock());
        Test.startTest();
        ContractRiskAnalysisService.AnalysisResult result = ContractRiskAnalysisController.analyzeContract(contract.Id);
        Test.stopTest();
        System.assertEquals('Alto', result.risk);

        Test.setMock(HttpCalloutMock.class, new FailedAIResponseMock());
        try {
            ContractRiskAnalysisController.analyzeContract(contract.Id);
            System.assert(false, 'The AI failure should be propagated to the LWC.');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage().startsWith('Falha ao analisar contrato com IA'), e.getMessage());
        }
    }
}
