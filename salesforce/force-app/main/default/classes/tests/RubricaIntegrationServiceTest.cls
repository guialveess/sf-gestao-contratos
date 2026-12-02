@isTest
private class RubricaIntegrationServiceTest {

    private class SuccessfulRubricaMock implements HttpCalloutMock {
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

    private class FailedRubricaMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(500);
            res.setBody('erro simulado');
            return res;
        }
    }

    private static Contact createSigner(Id accountId) {
        Contact signer = new Contact(
            FirstName = 'Maria',
            LastName = 'Teste',
            AccountId = accountId,
            Title = 'Diretora',
            Email = 'maria@clienteteste.com'
        );
        insert signer;
        return signer;
    }

    @isTest
    static void successfulSignatureAttachesPdfAndUpdatesContract() {
        Account customer = new Account(Name = 'Cliente Teste Ltda');
        insert customer;
        Contact signer = createSigner(customer.Id);

        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Valor_Mensal__c = 1000,
            Cliente__c = customer.Id,
            Signatario__c = signer.Id
        );
        insert contract;

        Test.setMock(HttpCalloutMock.class, new SuccessfulRubricaMock());

        Test.startTest();
        RubricaIntegrationService.SignatureResult result = RubricaIntegrationController.sendForSignature(contract.Id);
        Test.stopTest();

        System.assertEquals(true, result.success);
        System.assertNotEquals(null, result.verificationUrl);

        Contrato_de_Servico__c updated = [
            SELECT Status_Assinatura__c, Rubrica_Solicitacao_Id__c, Link_Verificacao__c, Data_Assinatura__c
            FROM Contrato_de_Servico__c
            WHERE Id = :contract.Id
        ];
        System.assertEquals('Assinado', updated.Status_Assinatura__c);
        System.assertEquals('solic-teste-001', updated.Rubrica_Solicitacao_Id__c);
        System.assertNotEquals(null, updated.Link_Verificacao__c);
        System.assertNotEquals(null, updated.Data_Assinatura__c);

        List<ContentDocumentLink> links = [
            SELECT ContentDocumentId FROM ContentDocumentLink WHERE LinkedEntityId = :contract.Id
        ];
        System.assertEquals(1, links.size(), 'The signed PDF should have been attached as a File on the contract.');
    }

    @isTest
    static void sendingUsesTheContractRepresentative() {
        Account customer = new Account(Name = 'Cliente Teste Ltda');
        insert customer;
        Contact signer = createSigner(customer.Id);

        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Cliente__c = customer.Id,
            Signatario__c = signer.Id,
            Representante_Contratada__c = 'Outro'
        );
        insert contract;

        Test.setMock(HttpCalloutMock.class, new SuccessfulRubricaMock());

        Test.startTest();
        RubricaIntegrationService.SignatureResult result = RubricaIntegrationController.sendForSignature(contract.Id);
        Test.stopTest();

        System.assertEquals(true, result.success);
    }

    @isTest
    static void sendingWithoutSignerIsRejected() {
        Account customer = new Account(Name = 'Cliente Teste Ltda');
        insert customer;

        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Cliente__c = customer.Id
        );
        insert contract;

        Boolean exceptionThrown = false;
        Test.startTest();
        try {
            RubricaIntegrationController.sendForSignature(contract.Id);
        } catch (AuraHandledException e) {
            exceptionThrown = true;
            System.assertEquals('Defina o Signatário do contrato antes de enviar para assinatura.', e.getMessage());
        }
        Test.stopTest();

        System.assertEquals(true, exceptionThrown);
    }

    @isTest
    static void alreadySignedContractIsRejectedWithoutCallout() {
        Account customer = new Account(Name = 'Cliente Teste Ltda');
        insert customer;
        Contact signer = createSigner(customer.Id);

        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Cliente__c = customer.Id,
            Signatario__c = signer.Id,
            Status_Assinatura__c = 'Assinado'
        );
        insert contract;

        Boolean exceptionThrown = false;
        Test.startTest();
        try {
            RubricaIntegrationController.sendForSignature(contract.Id);
        } catch (AuraHandledException e) {
            exceptionThrown = true;
        }
        Test.stopTest();

        System.assertEquals(true, exceptionThrown);
        System.assertEquals(0, Limits.getCallouts(), 'No HTTP call should be made for an already signed contract.');
    }

    @isTest
    static void apiFailureIsSavedOnTheContract() {
        Account customer = new Account(Name = 'Cliente Teste Ltda');
        insert customer;
        Contact signer = createSigner(customer.Id);

        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Cliente__c = customer.Id,
            Signatario__c = signer.Id
        );
        insert contract;

        Test.setMock(HttpCalloutMock.class, new FailedRubricaMock());

        Test.startTest();
        RubricaIntegrationService.SignatureResult result = RubricaIntegrationController.sendForSignature(contract.Id);
        Test.stopTest();

        System.assertEquals(false, result.success, 'An API failure must be returned as a result, not thrown, so the failure record is not rolled back.');
        System.assert(result.message.contains('erro simulado'));

        Integer failureHistoryCount = [
            SELECT COUNT()
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contract.Id AND Tipo_de_Evento__c = 'Integração'
        ];
        System.assertEquals(1, failureHistoryCount, 'The failure must be recorded in the contract history.');

        Contrato_de_Servico__c updated = [
            SELECT Status_Assinatura__c, Erro_Assinatura__c
            FROM Contrato_de_Servico__c
            WHERE Id = :contract.Id
        ];
        System.assertEquals('Falha', updated.Status_Assinatura__c);
        System.assertNotEquals(null, updated.Erro_Assinatura__c);
    }
}
