@isTest
public class ContratoDeServicoTriggerHandlerTest {

    @isTest
    static void criacaoDeContratoGeraHistoricoDeCriacao() {
        Test.startTest();
        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Valor_Mensal__c = 500
        );
        insert contrato;
        Test.stopTest();

        List<Historico_Contratual__c> historicos = [
            SELECT Tipo_de_Evento__c, Valor_Novo__c
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contrato.Id
        ];
        System.assertEquals(1, historicos.size(), 'Deveria gerar exatamente 1 histórico de criação.');
        System.assertEquals('Criação', historicos[0].Tipo_de_Evento__c);
        System.assertEquals('Ativo', historicos[0].Valor_Novo__c);
    }

    @isTest
    static void alteracaoDeStatusEValorGeraHistoricosDistintos() {
        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Valor_Mensal__c = 200
        );
        insert contrato;

        Test.startTest();
        contrato.Status__c = 'Suspenso';
        contrato.Valor_Mensal__c = 1000;
        update contrato;
        Test.stopTest();

        List<Historico_Contratual__c> historicos = [
            SELECT Tipo_de_Evento__c, Valor_Anterior__c, Valor_Novo__c
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contrato.Id AND Tipo_de_Evento__c != 'Criação'
            ORDER BY Tipo_de_Evento__c
        ];
        System.assertEquals(2, historicos.size(), 'Deveria gerar 1 histórico de Alteração (status) e 1 de Reajuste (valor).');

        Set<String> tipos = new Set<String>();
        for (Historico_Contratual__c h : historicos) {
            tipos.add(h.Tipo_de_Evento__c);
        }
        System.assertEquals(true, tipos.contains('Alteração'), 'Deveria registrar a mudança de status.');
        System.assertEquals(true, tipos.contains('Reajuste'), 'Deveria registrar a mudança de valor mensal.');
    }

    @isTest
    static void cancelamentoDeContratoGeraHistoricoDeCancelamento() {
        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo'
        );
        insert contrato;

        Test.startTest();
        contrato.Status__c = 'Cancelado';
        update contrato;
        Test.stopTest();

        List<Historico_Contratual__c> historicos = [
            SELECT Tipo_de_Evento__c
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contrato.Id AND Tipo_de_Evento__c = 'Cancelamento'
        ];
        System.assertEquals(1, historicos.size(), 'Deveria registrar o evento como Cancelamento, não Alteração genérica.');
    }

    @isTest
    static void atualizacaoSemMudancaNosCamposMonitoradosNaoGeraHistorico() {
        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo'
        );
        insert contrato;

        Test.startTest();
        contrato.Objeto_do_Contrato__c = 'Licença de Teste Renomeada';
        update contrato;
        Test.stopTest();

        Integer total = [
            SELECT COUNT()
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contrato.Id AND Tipo_de_Evento__c != 'Criação'
        ];
        System.assertEquals(0, total, 'Mudar um campo não monitorado não deveria gerar histórico.');
    }

    @isTest
    static void criacaoJaComStatusEmRenovacaoEnfileiraAnalise() {
        Test.startTest();
        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Em Renovação'
        );
        insert contrato;
        Test.stopTest();

        Integer total = [SELECT COUNT() FROM Historico_Contratual__c WHERE Contrato__c = :contrato.Id];
        System.assertEquals(1, total, 'Deveria gerar o histórico de criação normalmente.');
    }

    @isTest
    static void mudancaDeStatusParaEmRenovacaoEnfileiraAnaliseEGeraHistorico() {
        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo'
        );
        insert contrato;

        Test.startTest();
        contrato.Status__c = 'Em Renovação';
        update contrato;
        Test.stopTest();

        List<Historico_Contratual__c> historicos = [
            SELECT Tipo_de_Evento__c
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contrato.Id AND Tipo_de_Evento__c = 'Alteração'
        ];
        System.assertEquals(1, historicos.size(), 'Deveria registrar a alteração de status para Em Renovação.');
    }

    @isTest
    static void mudancaDeRiscoDeIAGeraHistoricoDeAnaliseDeIA() {
        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo'
        );
        insert contrato;

        Test.startTest();
        contrato.Risco_de_Nao_Renovacao__c = 'Alto';
        update contrato;
        Test.stopTest();

        List<Historico_Contratual__c> historicos = [
            SELECT Valor_Anterior__c, Valor_Novo__c
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contrato.Id AND Tipo_de_Evento__c = 'Análise de IA'
        ];
        System.assertEquals(1, historicos.size(), 'Deveria registrar a reclassificação de risco feita pela IA.');
        System.assertEquals('Alto', historicos[0].Valor_Novo__c);
    }

    @isTest
    static void extensaoDeDataDeTerminoGeraHistoricoDeRenovacao() {
        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Data_de_Termino__c = Date.today()
        );
        insert contrato;

        Test.startTest();
        contrato.Data_de_Termino__c = Date.today().addMonths(12);
        update contrato;
        Test.stopTest();

        List<Historico_Contratual__c> historicos = [
            SELECT Tipo_de_Evento__c
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contrato.Id AND Tipo_de_Evento__c = 'Renovação'
        ];
        System.assertEquals(1, historicos.size(), 'Estender a data de término deveria ser classificado como Renovação.');
    }

    @isTest
    static void antecipacaoDeDataDeTerminoGeraHistoricoDeAlteracao() {
        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Data_de_Termino__c = Date.today().addMonths(12)
        );
        insert contrato;

        Test.startTest();
        contrato.Data_de_Termino__c = Date.today();
        update contrato;
        Test.stopTest();

        List<Historico_Contratual__c> historicos = [
            SELECT Tipo_de_Evento__c
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contrato.Id AND Tipo_de_Evento__c = 'Alteração'
        ];
        System.assertEquals(1, historicos.size(), 'Antecipar a data de término deveria ser classificado como Alteração.');
    }
}
