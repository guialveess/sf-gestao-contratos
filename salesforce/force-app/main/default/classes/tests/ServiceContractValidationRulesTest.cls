@isTest
private class ServiceContractValidationRulesTest {

    @isTest
    static void endDateBeforeStartDateIsRejected() {
        Account customer = new Account(Name = 'Cliente Teste Validacao de Datas');
        insert customer;

        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Serviço de Teste',
            Status__c = 'Ativo',
            Cliente__c = customer.Id,
            Data_de_Inicio__c = Date.today(),
            Data_de_Termino__c = Date.today().addDays(-1)
        );

        Boolean exceptionThrown = false;
        try {
            insert contract;
        } catch (DmlException e) {
            exceptionThrown = true;
            System.assert(
                e.getMessage().contains('A Data de Término não pode ser anterior à Data de Início do contrato.'),
                'The error message should explain that the dates are inverted.'
            );
        }

        System.assertEquals(true, exceptionThrown, 'Should block saving when the end date is before the start date.');
    }

    @isTest
    static void endDateAfterStartDateIsSaved() {
        Account customer = new Account(Name = 'Cliente Teste Validacao de Datas');
        insert customer;

        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Serviço de Teste',
            Status__c = 'Ativo',
            Cliente__c = customer.Id,
            Data_de_Inicio__c = Date.today(),
            Data_de_Termino__c = Date.today().addMonths(12)
        );

        insert contract;

        System.assertNotEquals(null, contract.Id);
    }
}
