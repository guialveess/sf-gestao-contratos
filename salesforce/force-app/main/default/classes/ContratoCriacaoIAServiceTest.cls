@isTest
private class ContratoCriacaoIAServiceTest {

    private class MockRespostaIA implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setHeader('Content-Type', 'application/json');
            res.setBody(JSON.serialize(new Map<String, Object>{
                'choices' => new List<Object>{
                    new Map<String, Object>{
                        'message' => new Map<String, Object>{
                            'content' => '{"cliente_id": null, "cliente_nome": null, ' +
                                '"objeto_do_contrato": "Reforma predial para Natal", "valor_mensal": null, ' +
                                '"tipo_contrato": "Anual", "renovacao_automatica": false, ' +
                                '"data_de_inicio": "2026-11-29", "data_de_termino": "2026-12-31", ' +
                                '"observacao": "Cliente não identificado; valor mensal não informado."}'
                        }
                    }
                },
                'usage' => new Map<String, Object>{
                    'prompt_tokens' => 80,
                    'completion_tokens' => 30,
                    'total_tokens' => 110
                }
            }));
            return res;
        }
    }

    @testSetup
    static void setup() {
        insert new Prompt_Configuration__c(
            Name = 'Criacao_Contrato_Assistida',
            Prompt__c = 'Extraia os dados do pedido e responda em JSON.',
            Modelo_IA__c = 'modelo-de-teste',
            Ativo__c = true
        );
    }

    @isTest
    static void interpretarRetornaLogIdEAindaNaoVinculadoANenhumContrato() {
        Test.setMock(HttpCalloutMock.class, new MockRespostaIA());

        Test.startTest();
        ContratoCriacaoIAController.SugestaoContrato sugestao = ContratoCriacaoIAService.interpretar('Preciso de uma reforma predial pro Natal.');
        Test.stopTest();

        System.assertEquals('Reforma predial para Natal', sugestao.objetoDoContrato);
        System.assertNotEquals(null, sugestao.logId, 'interpretar() deve retornar o Id do log gerado.');

        Log_Integracao_IA__c log = [SELECT Contrato__c FROM Log_Integracao_IA__c WHERE Id = :sugestao.logId];
        System.assertEquals(null, log.Contrato__c, 'Antes de criar o contrato, o log ainda não deve estar vinculado a nenhum registro.');
    }

    @isTest
    static void criarVinculaOContratoAoLogQueOriginouASugestao() {
        Test.setMock(HttpCalloutMock.class, new MockRespostaIA());

        Test.startTest();
        ContratoCriacaoIAController.SugestaoContrato sugestao = ContratoCriacaoIAService.interpretar('Preciso de uma reforma predial pro Natal.');
        Id contratoId = ContratoCriacaoIAService.criar(sugestao);
        Test.stopTest();

        Log_Integracao_IA__c log = [SELECT Contrato__c FROM Log_Integracao_IA__c WHERE Id = :sugestao.logId];
        System.assertEquals(contratoId, log.Contrato__c, 'Depois de criar o contrato, o log deve ficar vinculado a ele.');
    }

    @isTest
    static void criarSemObjetoDoContratoLancaExcecao() {
        ContratoCriacaoIAController.SugestaoContrato dados = new ContratoCriacaoIAController.SugestaoContrato();
        dados.objetoDoContrato = '';

        Boolean capturouExcecao = false;
        Test.startTest();
        try {
            ContratoCriacaoIAService.criar(dados);
        } catch (ContratoCriacaoIAService.ContractCreationException e) {
            capturouExcecao = true;
        }
        Test.stopTest();

        System.assertEquals(true, capturouExcecao, 'Criar sem Objeto do Contrato deve lançar uma excecao em vez de gravar um registro em branco.');
        System.assertEquals(0, [SELECT COUNT() FROM Contrato_de_Servico__c], 'Nenhum contrato deveria ter sido criado.');
    }

    @isTest
    static void criarComObjetoDoContratoMuitoLongoTruncaEmVezDeFalhar() {
        String textoLongo = '';
        for (Integer i = 0; i < 40; i++) {
            textoLongo += 'Descrição bem longa gerada pela IA. ';
        }
        System.assert(textoLongo.length() > 255, 'O texto de teste precisa ser maior que o limite do campo.');

        ContratoCriacaoIAController.SugestaoContrato dados = new ContratoCriacaoIAController.SugestaoContrato();
        dados.objetoDoContrato = textoLongo;

        Test.startTest();
        Id contratoId = ContratoCriacaoIAService.criar(dados);
        Test.stopTest();

        Contrato_de_Servico__c contrato = [SELECT Objeto_do_Contrato__c FROM Contrato_de_Servico__c WHERE Id = :contratoId];
        System.assertEquals(255, contrato.Objeto_do_Contrato__c.length(), 'O valor gravado deve respeitar o limite de 255 caracteres do campo.');
        System.assert(contrato.Objeto_do_Contrato__c.endsWith('…'), 'O valor truncado deve indicar visualmente que foi cortado.');
    }

    @isTest
    static void criarComValorMensalFormatadoEmPtBrConvertCorretamente() {
        ContratoCriacaoIAController.SugestaoContrato dados = new ContratoCriacaoIAController.SugestaoContrato();
        dados.objetoDoContrato = 'Manutenção de TI';
        dados.valorMensal = '5.000,00';

        Test.startTest();
        Id contratoId = ContratoCriacaoIAService.criar(dados);
        Test.stopTest();

        Contrato_de_Servico__c contrato = [SELECT Valor_Mensal__c FROM Contrato_de_Servico__c WHERE Id = :contratoId];
        System.assertEquals(5000.00, contrato.Valor_Mensal__c, 'Valor no formato pt-BR (ponto como milhar, vírgula como decimal) deve ser convertido corretamente.');
    }

    @isTest
    static void criarComValorMensalNoFormatoPadraoContinuaFuncionando() {
        ContratoCriacaoIAController.SugestaoContrato dados = new ContratoCriacaoIAController.SugestaoContrato();
        dados.objetoDoContrato = 'Licença de Software';
        dados.valorMensal = '2500.50';

        Test.startTest();
        Id contratoId = ContratoCriacaoIAService.criar(dados);
        Test.stopTest();

        Contrato_de_Servico__c contrato = [SELECT Valor_Mensal__c FROM Contrato_de_Servico__c WHERE Id = :contratoId];
        System.assertEquals(2500.50, contrato.Valor_Mensal__c, 'Valor já no formato padrão (ponto como decimal) deve continuar funcionando.');
    }

    @isTest
    static void criarSemLogIdNaoQuebraEFuncionaNormalmente() {
        ContratoCriacaoIAController.SugestaoContrato dados = new ContratoCriacaoIAController.SugestaoContrato();
        dados.objetoDoContrato = 'Licença de Software';
        dados.tipoContrato = 'Anual';

        Test.startTest();
        Id contratoId = ContratoCriacaoIAService.criar(dados);
        Test.stopTest();

        System.assertNotEquals(null, contratoId);
    }

    @isTest
    static void controllerExpoeInterpretarEListarEcriarCorretamente() {
        Test.setMock(HttpCalloutMock.class, new MockRespostaIA());

        Test.startTest();
        ContratoCriacaoIAController.SugestaoContrato sugestao = ContratoCriacaoIAController.interpretarPedido('Preciso de uma reforma predial pro Natal.');
        List<Account> clientes = ContratoCriacaoIAController.listarClientesDisponiveis();
        Id contratoId = ContratoCriacaoIAController.criarContrato(sugestao);
        Test.stopTest();

        System.assertEquals('Reforma predial para Natal', sugestao.objetoDoContrato);
        System.assertEquals(true, clientes.isEmpty());
        System.assertNotEquals(null, contratoId);

        Log_Integracao_IA__c log = [SELECT Contrato__c FROM Log_Integracao_IA__c WHERE Id = :sugestao.logId];
        System.assertEquals(contratoId, log.Contrato__c);
    }

    @isTest
    static void controllerPropagaExcecaoAmigavelQuandoDescricaoEstaVazia() {
        Boolean capturouExcecao = false;
        Test.startTest();
        try {
            ContratoCriacaoIAController.interpretarPedido('');
        } catch (AuraHandledException e) {
            capturouExcecao = true;
            System.assertEquals('Descreva o contrato que deseja criar.', e.getMessage(),
                'A mensagem amigável deve chegar ao LWC em vez de "Script-thrown exception".');
        }
        Test.stopTest();

        System.assertEquals(true, capturouExcecao);
    }

    @isTest
    static void controllerPropagaExcecaoAmigavelQuandoFaltaObjetoDoContrato() {
        ContratoCriacaoIAController.SugestaoContrato dados = new ContratoCriacaoIAController.SugestaoContrato();
        dados.objetoDoContrato = '';

        Boolean capturouExcecao = false;
        Test.startTest();
        try {
            ContratoCriacaoIAController.criarContrato(dados);
        } catch (AuraHandledException e) {
            capturouExcecao = true;
        }
        Test.stopTest();

        System.assertEquals(true, capturouExcecao);
    }
}
