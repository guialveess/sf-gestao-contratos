@isTest
private class ContratoAIAnalysisServiceTest {

    private class MockRespostaIASucesso implements HttpCalloutMock {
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

    private class MockRespostaIAFalha implements HttpCalloutMock {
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
    static void analiseComSucessoAtualizaContratoEGeraHistoricoDeAnaliseDeIA() {
        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Risco_de_Nao_Renovacao__c = 'Baixo'
        );
        insert contrato;

        Test.setMock(HttpCalloutMock.class, new MockRespostaIASucesso());

        Test.startTest();
        ContratoAIAnalysisService.ResultadoAnalise resultado = ContratoAIAnalysisService.analisar(contrato.Id, 'Manual (Botão)');
        Test.stopTest();

        System.assertEquals('Alto', resultado.risco);

        Contrato_de_Servico__c atualizado = [
            SELECT Risco_de_Nao_Renovacao__c, Recomendacao_da_IA__c, Data_Ultima_Analise_IA__c
            FROM Contrato_de_Servico__c
            WHERE Id = :contrato.Id
        ];
        System.assertEquals('Alto', atualizado.Risco_de_Nao_Renovacao__c);
        System.assertNotEquals(null, atualizado.Data_Ultima_Analise_IA__c);

        List<Historico_Contratual__c> historicos = [
            SELECT Valor_Anterior__c, Valor_Novo__c, Descricao_do_Evento__c
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contrato.Id AND Tipo_de_Evento__c = 'Análise de IA'
        ];
        System.assertEquals(1, historicos.size(), 'Toda análise de IA bem-sucedida deve gerar um histórico, mesmo quando o risco muda.');
        System.assertEquals('Baixo', historicos[0].Valor_Anterior__c);
        System.assertEquals('Alto', historicos[0].Valor_Novo__c);

        List<Log_Integracao_IA__c> logs = [SELECT Status__c FROM Log_Integracao_IA__c WHERE Contrato__c = :contrato.Id];
        System.assertEquals(1, logs.size());
        System.assertEquals('Sucesso', logs[0].Status__c);
    }

    @isTest
    static void analiseComRiscoRepetidoAindaAssimGeraHistorico() {
        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Risco_de_Nao_Renovacao__c = 'Alto'
        );
        insert contrato;

        Test.setMock(HttpCalloutMock.class, new MockRespostaIASucesso());

        Test.startTest();
        ContratoAIAnalysisService.analisar(contrato.Id, 'Automática (Trigger)');
        Test.stopTest();

        List<Historico_Contratual__c> historicos = [
            SELECT Valor_Anterior__c, Valor_Novo__c
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contrato.Id AND Tipo_de_Evento__c = 'Análise de IA'
        ];
        System.assertEquals(1, historicos.size(), 'Mesmo quando o risco não muda (Alto -> Alto), a análise deve ficar registrada no histórico.');
        System.assertEquals('Alto', historicos[0].Valor_Anterior__c);
        System.assertEquals('Alto', historicos[0].Valor_Novo__c);
    }

    @isTest
    static void falhaNaChamadaDeIANaoGeraHistoricoEPropagaExcecao() {
        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo'
        );
        insert contrato;

        Test.setMock(HttpCalloutMock.class, new MockRespostaIAFalha());

        Boolean capturouExcecao = false;
        Test.startTest();
        try {
            ContratoAIAnalysisService.analisar(contrato.Id, 'Manual (Botão)');
        } catch (ContratoAIAnalysisService.ContratoAIAnalysisException e) {
            capturouExcecao = true;
        }
        Test.stopTest();

        System.assertEquals(true, capturouExcecao, 'Uma falha na chamada à IA deve lançar ContratoAIAnalysisException.');

        Integer totalHistoricosDeIA = [
            SELECT COUNT()
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contrato.Id AND Tipo_de_Evento__c = 'Análise de IA'
        ];
        System.assertEquals(0, totalHistoricosDeIA, 'Falha na análise não deve gerar histórico de Análise de IA.');

        List<Log_Integracao_IA__c> logs = [SELECT Status__c FROM Log_Integracao_IA__c WHERE Contrato__c = :contrato.Id];
        System.assertEquals(1, logs.size());
        System.assertEquals('Falha', logs[0].Status__c);
    }

    @isTest
    static void controllerReturnsTheAnalysisAndExposesFailureMessages() {
        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(Objeto_do_Contrato__c = 'Licença de Teste', Status__c = 'Ativo');
        insert contrato;

        Test.setMock(HttpCalloutMock.class, new MockRespostaIASucesso());
        Test.startTest();
        ContratoAIAnalysisService.ResultadoAnalise resultado = ContratoAIAssistantController.analisarContrato(contrato.Id);
        Test.stopTest();
        System.assertEquals('Alto', resultado.risco);

        Test.setMock(HttpCalloutMock.class, new MockRespostaIAFalha());
        try {
            ContratoAIAssistantController.analisarContrato(contrato.Id);
            System.assert(false, 'A falha na IA deveria ser propagada para o LWC.');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage().startsWith('Falha ao analisar contrato com IA'), e.getMessage());
        }
    }
}
