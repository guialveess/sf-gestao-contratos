@isTest
public class ContractHistoryControllerTest {

    @isTest
    static void listHistoryReturnsEntriesNewestFirst() {
        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo'
        );
        insert contract;

        insert new Historico_Contratual__c(
            Contrato__c = contract.Id,
            Tipo_de_Evento__c = 'Análise de IA',
            Descricao_do_Evento__c = 'IA reclassificou o risco.',
            Data_do_Evento__c = Datetime.now().addMinutes(1),
            Valor_Anterior__c = 'Baixo',
            Valor_Novo__c = 'Alto'
        );

        Test.startTest();
        List<Historico_Contratual__c> result = ContractHistoryController.listHistory(contract.Id);
        Test.stopTest();

        System.assertEquals(2, result.size(), 'Should return the automatic creation entry and the manually inserted AI entry.');
        System.assertEquals('Análise de IA', result[0].Tipo_de_Evento__c, 'The newest entry (AI) should come first.');
    }
}
