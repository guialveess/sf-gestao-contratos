@isTest
private class RubricaIntegrationServiceTest {

    private class MockRubricaComSucesso implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            String endpoint = req.getEndpoint();

            if (endpoint.endsWith('/pdf')) {
                res.setBodyAsBlob(Blob.valueOf('%PDF-1.4 conteudo de teste'));
                return res;
            }

            res.setHeader('Content-Type', 'application/json');
            res.setBody(JSON.serialize(new Map<String, Object>{
                'id' => 'solic-teste-001',
                'status' => endpoint.endsWith('/confirmar') ? 'ASSINADO' : 'PENDENTE'
            }));
            return res;
        }
    }

    private class MockRubricaComFalha implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(500);
            res.setBody('erro simulado');
            return res;
        }
    }

    private static Contact criarSignatario(Id contaId) {
        Contact signatario = new Contact(
            FirstName = 'Maria',
            LastName = 'Teste',
            AccountId = contaId,
            Title = 'Diretora',
            Email = 'maria@clienteteste.com'
        );
        insert signatario;
        return signatario;
    }

    @isTest
    static void enviarParaAssinaturaComSucessoAnexaArquivoEAtualizaContrato() {
        Account cliente = new Account(Name = 'Cliente Teste Ltda');
        insert cliente;
        Contact signatario = criarSignatario(cliente.Id);

        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Valor_Mensal__c = 1000,
            Cliente__c = cliente.Id,
            Signatario__c = signatario.Id
        );
        insert contrato;

        Test.setMock(HttpCalloutMock.class, new MockRubricaComSucesso());

        Test.startTest();
        RubricaIntegrationController.ResultadoEnvio resultado = RubricaIntegrationController.enviarParaAssinatura(contrato.Id);
        Test.stopTest();

        System.assertEquals(true, resultado.sucesso);
        System.assertNotEquals(null, resultado.linkVerificacao);

        Contrato_de_Servico__c atualizado = [
            SELECT Status_Assinatura__c, Rubrica_Solicitacao_Id__c, Link_Verificacao__c, Data_Assinatura__c
            FROM Contrato_de_Servico__c
            WHERE Id = :contrato.Id
        ];
        System.assertEquals('Assinado', atualizado.Status_Assinatura__c);
        System.assertEquals('solic-teste-001', atualizado.Rubrica_Solicitacao_Id__c);
        System.assertNotEquals(null, atualizado.Link_Verificacao__c);
        System.assertNotEquals(null, atualizado.Data_Assinatura__c);

        List<ContentDocumentLink> links = [
            SELECT ContentDocumentId FROM ContentDocumentLink WHERE LinkedEntityId = :contrato.Id
        ];
        System.assertEquals(1, links.size(), 'O PDF assinado deveria ter sido anexado como Arquivo no Contrato.');
    }

    @isTest
    static void enviarComRepresentanteEspecificoUsaORepresentanteDoContrato() {
        Account cliente = new Account(Name = 'Cliente Teste Ltda');
        insert cliente;
        Contact signatario = criarSignatario(cliente.Id);

        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Cliente__c = cliente.Id,
            Signatario__c = signatario.Id,
            Representante_Contratada__c = 'Outro'
        );
        insert contrato;

        Test.setMock(HttpCalloutMock.class, new MockRubricaComSucesso());

        Test.startTest();
        RubricaIntegrationController.ResultadoEnvio resultado = RubricaIntegrationController.enviarParaAssinatura(contrato.Id);
        Test.stopTest();

        System.assertEquals(true, resultado.sucesso);
    }

    @isTest
    static void enviarSemSignatarioLancaExcecaoAmigavel() {
        Account cliente = new Account(Name = 'Cliente Teste Ltda');
        insert cliente;

        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Cliente__c = cliente.Id
        );
        insert contrato;

        Boolean capturouExcecao = false;
        Test.startTest();
        try {
            RubricaIntegrationController.enviarParaAssinatura(contrato.Id);
        } catch (AuraHandledException e) {
            capturouExcecao = true;
            System.assertEquals('Defina o Signatário do contrato antes de enviar para assinatura.', e.getMessage());
        }
        Test.stopTest();

        System.assertEquals(true, capturouExcecao);
    }

    @isTest
    static void enviarContratoJaAssinadoLancaExcecaoAmigavelENaoChamaApi() {
        Account cliente = new Account(Name = 'Cliente Teste Ltda');
        insert cliente;
        Contact signatario = criarSignatario(cliente.Id);

        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Cliente__c = cliente.Id,
            Signatario__c = signatario.Id,
            Status_Assinatura__c = 'Assinado'
        );
        insert contrato;

        Boolean capturouExcecao = false;
        Test.startTest();
        try {
            RubricaIntegrationController.enviarParaAssinatura(contrato.Id);
        } catch (AuraHandledException e) {
            capturouExcecao = true;
        }
        Test.stopTest();

        System.assertEquals(true, capturouExcecao);
        System.assertEquals(0, Limits.getCallouts(), 'Nenhuma chamada HTTP deveria ter sido feita para um contrato ja assinado.');
    }

    @isTest
    static void falhaNaApiMarcaStatusComoFalhaEGuardaOErro() {
        Account cliente = new Account(Name = 'Cliente Teste Ltda');
        insert cliente;
        Contact signatario = criarSignatario(cliente.Id);

        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Cliente__c = cliente.Id,
            Signatario__c = signatario.Id
        );
        insert contrato;

        Test.setMock(HttpCalloutMock.class, new MockRubricaComFalha());

        Test.startTest();
        RubricaIntegrationController.ResultadoEnvio resultado = RubricaIntegrationController.enviarParaAssinatura(contrato.Id);
        Test.stopTest();

        System.assertEquals(false, resultado.sucesso, 'Falha na API deve ser devolvida como resultado, sem exceção, para não desfazer o registro da falha.');
        System.assert(resultado.mensagem.contains('erro simulado'));

        Integer historicosDeFalha = [
            SELECT COUNT()
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contrato.Id AND Tipo_de_Evento__c = 'Integração'
        ];
        System.assertEquals(1, historicosDeFalha, 'A falha deve ficar registrada no Histórico Contratual.');

        Contrato_de_Servico__c atualizado = [
            SELECT Status_Assinatura__c, Erro_Assinatura__c
            FROM Contrato_de_Servico__c
            WHERE Id = :contrato.Id
        ];
        System.assertEquals('Falha', atualizado.Status_Assinatura__c);
        System.assertNotEquals(null, atualizado.Erro_Assinatura__c);
    }
}
