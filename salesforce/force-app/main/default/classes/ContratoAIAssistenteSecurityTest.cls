@isTest
public class ContratoAIAssistenteSecurityTest {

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
    static void assistenteNaoConsegueExcluirContrato() {
        User assistente = [SELECT Id FROM User WHERE LastName = 'Assistente' LIMIT 1];

        System.runAs(assistente) {
            Boolean podeExcluir = Schema.SObjectType.Contrato_de_Servico__c.isDeletable();
            System.assertEquals(false, podeExcluir,
                'Assistente NAO deveria conseguir excluir Contrato de Servico');
        }
    }
}
