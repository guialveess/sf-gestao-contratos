@isTest
private class ContratoDeServicoValidationRulesTest {

    @isTest
    static void dataDeTerminoAnteriorAoInicioBloqueiaOSalvamento() {
        Account cliente = new Account(Name = 'Cliente Teste Validacao de Datas');
        insert cliente;

        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Serviço de Teste',
            Status__c = 'Ativo',
            Cliente__c = cliente.Id,
            Data_de_Inicio__c = Date.today(),
            Data_de_Termino__c = Date.today().addDays(-1)
        );

        Boolean capturouExcecao = false;
        try {
            insert contrato;
        } catch (DmlException e) {
            capturouExcecao = true;
            System.assert(
                e.getMessage().contains('A Data de Término não pode ser anterior à Data de Início do contrato.'),
                'A mensagem de erro deveria orientar sobre a inversao das datas.'
            );
        }

        System.assertEquals(true, capturouExcecao, 'Deveria bloquear o salvamento quando a Data de Término é anterior à Data de Início.');
    }

    @isTest
    static void dataDeTerminoAposOInicioSalvaNormalmente() {
        Account cliente = new Account(Name = 'Cliente Teste Validacao de Datas');
        insert cliente;

        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Serviço de Teste',
            Status__c = 'Ativo',
            Cliente__c = cliente.Id,
            Data_de_Inicio__c = Date.today(),
            Data_de_Termino__c = Date.today().addMonths(12)
        );

        insert contrato;

        System.assertNotEquals(null, contrato.Id);
    }
}
