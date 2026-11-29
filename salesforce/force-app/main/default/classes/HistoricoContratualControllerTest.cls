@isTest
public class HistoricoContratualControllerTest {

    @isTest
    static void listarHistoricosRetornaEventosDoContratoOrdenadosPorData() {
        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo'
        );
        insert contrato;

        insert new Historico_Contratual__c(
            Contrato__c = contrato.Id,
            Tipo_de_Evento__c = 'Análise de IA',
            Descricao_do_Evento__c = 'IA reclassificou o risco.',
            Data_do_Evento__c = Datetime.now().addMinutes(1),
            Valor_Anterior__c = 'Baixo',
            Valor_Novo__c = 'Alto'
        );

        Test.startTest();
        List<Historico_Contratual__c> resultado = HistoricoContratualController.listarHistoricos(contrato.Id);
        Test.stopTest();

        System.assertEquals(2, resultado.size(), 'Deveria retornar o evento de criação automática e o evento de IA inserido manualmente.');
        System.assertEquals('Análise de IA', resultado[0].Tipo_de_Evento__c, 'O evento mais recente (IA) deveria vir primeiro.');
    }
}
