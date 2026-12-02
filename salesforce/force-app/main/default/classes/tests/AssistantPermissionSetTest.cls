@isTest
public class AssistantPermissionSetTest {

    private class AIResponseMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setHeader('Content-Type', 'application/json');
            res.setBody(JSON.serialize(new Map<String, Object>{
                'choices' => new List<Object>{
                    new Map<String, Object>{
                        'message' => new Map<String, Object>{
                            'content' => '{"cliente_id": null, "cliente_nome": null, ' +
                                '"objeto_do_contrato": "Suporte de TI", "valor_mensal": 1000, ' +
                                '"tipo_contrato": "Anual", "renovacao_automatica": false, ' +
                                '"data_de_inicio": "2026-12-01", "data_de_termino": "2027-12-01", ' +
                                '"observacao": ""}'
                        }
                    }
                },
                'usage' => new Map<String, Object>{ 'prompt_tokens' => 10, 'completion_tokens' => 10, 'total_tokens' => 20 }
            }));
            return res;
        }
    }

    private class RubricaMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            if (req.getEndpoint().endsWith('/pdf')) {
                res.setBodyAsBlob(Blob.valueOf('%PDF-1.4 test'));
            } else {
                res.setBody('{"id": "test-request"}');
            }
            return res;
        }
    }

    @TestSetup
    static void setup() {
        insert new Prompt_Configuration__c(
            Name = 'Criacao_Contrato_Assistida',
            Prompt__c = 'Extraia os dados do pedido e responda em JSON.',
            Modelo_IA__c = 'modelo-de-teste',
            Ativo__c = true
        );

        System.runAs(new User(Id = UserInfo.getUserId())) {
            Profile platformProfile = [SELECT Id FROM Profile WHERE Name = 'Usuário de plataforma padrão' LIMIT 1];
            User assistant = new User(
                FirstName = 'Teste',
                LastName = 'Assistente',
                Email = 'teste.assistente@sf-gestao-contratos-teste.com',
                Username = 'teste.assistente.' + String.valueOf(DateTime.now().getTime()) + '@sf-gestao-contratos-teste.com',
                Alias = 'tassis',
                TimeZoneSidKey = 'America/Sao_Paulo',
                LocaleSidKey = 'pt_BR',
                EmailEncodingKey = 'UTF-8',
                LanguageLocaleKey = 'pt_BR',
                ProfileId = platformProfile.Id,
                IsActive = true
            );
            insert assistant;

            PermissionSet permissionSet = [SELECT Id FROM PermissionSet WHERE Name = 'ContratAI_Assistente' LIMIT 1];
            insert new PermissionSetAssignment(AssigneeId = assistant.Id, PermissionSetId = permissionSet.Id);
        }
    }

    @isTest
    static void assistantReadsContractsButNotPromptConfigOrLogs() {
        User assistant = [SELECT Id FROM User WHERE LastName = 'Assistente' LIMIT 1];

        System.runAs(assistant) {
            Boolean canReadContracts = Schema.SObjectType.Contrato_de_Servico__c.isAccessible();
            Boolean canReadPromptConfig = Schema.SObjectType.Prompt_Configuration__c.isAccessible();
            Boolean canReadLogs = Schema.SObjectType.Log_Integracao_IA__c.isAccessible();

            System.assertEquals(true, canReadContracts,
                'The assistant should be able to read contracts');
            System.assertEquals(false, canReadPromptConfig,
                'The assistant must not read Prompt Configuration');
            System.assertEquals(false, canReadLogs,
                'The assistant must not read the AI integration log');
        }
    }

    @isTest
    static void assistantCanCreateContractWithAIWithoutPromptConfigAccess() {
        User assistant = [SELECT Id FROM User WHERE LastName = 'Assistente' LIMIT 1];
        Test.setMock(HttpCalloutMock.class, new AIResponseMock());

        System.runAs(assistant) {
            Test.startTest();
            AIContractCreationService.ContractSuggestion suggestion =
                AIContractCreationController.interpretRequest('Preciso de um contrato de suporte de TI.');
            Test.stopTest();

            System.assertEquals('Suporte de TI', suggestion.subject,
                'The assistant should be able to create contracts with AI without direct access to Prompt Configuration.');
        }
    }

    @isTest
    static void assistantCannotDeleteContracts() {
        User assistant = [SELECT Id FROM User WHERE LastName = 'Assistente' LIMIT 1];

        System.runAs(assistant) {
            Boolean canDelete = Schema.SObjectType.Contrato_de_Servico__c.isDeletable();
            System.assertEquals(false, canDelete,
                'The assistant must not delete contracts');
        }
    }

    @isTest
    static void assistantCanSendContractForSignature() {
        Account customer = new Account(Name = 'Customer Ltda');
        insert customer;
        Contact signer = new Contact(LastName = 'Signer', AccountId = customer.Id, Email = 'signer@example.com', Title = 'Director');
        insert signer;
        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Support',
            Status__c = 'Ativo',
            Cliente__c = customer.Id,
            Signatario__c = signer.Id
        );
        insert contract;

        User assistant = [SELECT Id FROM User WHERE LastName = 'Assistente' LIMIT 1];
        Test.setMock(HttpCalloutMock.class, new RubricaMock());

        System.runAs(assistant) {
            Test.startTest();
            RubricaIntegrationService.SignatureResult result = RubricaIntegrationController.sendForSignature(contract.Id);
            Test.stopTest();

            System.assertEquals(true, result.success, result.message);
        }
    }
}
