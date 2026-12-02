@isTest
public class ContratoAIAssistenteSecurityTest {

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

    @TestSetup
    static void setup() {
        Profile perfilPlataforma = [SELECT Id FROM Profile WHERE Name = 'Usuário de plataforma padrão' LIMIT 1];

        User assistente = new User(
            FirstName = 'Teste',
            LastName = 'Assistente',
            Email = 'teste.assistente@sf-gestao-contratos-teste.com',
            Username = 'teste.assistente.' + String.valueOf(DateTime.now().getTime()) + '@sf-gestao-contratos-teste.com',
            Alias = 'tassis',
            TimeZoneSidKey = 'America/Sao_Paulo',
            LocaleSidKey = 'pt_BR',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'pt_BR',
            ProfileId = perfilPlataforma.Id,
            IsActive = true
        );
        insert assistente;

        PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = 'ContratAI_Assistente' LIMIT 1];
        insert new PermissionSetAssignment(AssigneeId = assistente.Id, PermissionSetId = ps.Id);

        insert new Prompt_Configuration__c(
            Name = 'Criacao_Contrato_Assistida',
            Prompt__c = 'Extraia os dados do pedido e responda em JSON.',
            Modelo_IA__c = 'modelo-de-teste',
            Ativo__c = true
        );
    }

    @isTest
    static void assistenteAcessaContratoMasNaoAcessaPromptConfigNemLog() {
        User assistente = [SELECT Id FROM User WHERE LastName = 'Assistente' LIMIT 1];

        System.runAs(assistente) {
            Boolean acessaContrato = Schema.SObjectType.Contrato_de_Servico__c.isAccessible();
            Boolean acessaPromptConfig = Schema.SObjectType.Prompt_Configuration__c.isAccessible();
            Boolean acessaLog = Schema.SObjectType.Log_Integracao_IA__c.isAccessible();

            System.assertEquals(true, acessaContrato,
                'Assistente deveria conseguir acessar Contrato de Servico');
            System.assertEquals(false, acessaPromptConfig,
                'Assistente NAO deveria conseguir acessar Prompt Configuration');
            System.assertEquals(false, acessaLog,
                'Assistente NAO deveria conseguir acessar Log de Integracao IA');
        }
    }

    @isTest
    static void assistenteConsegueCriarContratoComIAApesarDeNaoAcessarPromptConfigDiretamente() {
        User assistente = [SELECT Id FROM User WHERE LastName = 'Assistente' LIMIT 1];
        Test.setMock(HttpCalloutMock.class, new MockRespostaIA());

        System.runAs(assistente) {
            Test.startTest();
            ContratoCriacaoIAController.SugestaoContrato sugestao =
                ContratoCriacaoIAController.interpretarPedido('Preciso de um contrato de suporte de TI.');
            Test.stopTest();

            System.assertEquals('Suporte de TI', sugestao.objetoDoContrato,
                'Assistente deveria conseguir usar "Criar Contrato com IA" mesmo sem acesso direto a Prompt Configuration.');
        }
    }

    @isTest
    static void assistenteNaoConsegueExcluirContrato() {
        User assistente = [SELECT Id FROM User WHERE LastName = 'Assistente' LIMIT 1];

        System.runAs(assistente) {
            Boolean podeExcluir = Schema.SObjectType.Contrato_de_Servico__c.isDeletable();
            System.assertEquals(false, podeExcluir,
                'Assistente NAO deveria conseguir excluir Contrato de Servico');
        }
    }
}
