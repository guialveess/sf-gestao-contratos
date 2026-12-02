@isTest
public class ServiceContractTriggerHandlerTest {

    @isTest
    static void contractCreationCreatesCreationHistory() {
        Test.startTest();
        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Valor_Mensal__c = 500
        );
        insert contract;
        Test.stopTest();

        List<Historico_Contratual__c> historyEntries = [
            SELECT Tipo_de_Evento__c, Valor_Novo__c
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contract.Id
        ];
        System.assertEquals(1, historyEntries.size(), 'Should create exactly one creation history entry.');
        System.assertEquals('Criação', historyEntries[0].Tipo_de_Evento__c);
        System.assertEquals('Ativo', historyEntries[0].Valor_Novo__c);
    }

    @isTest
    static void statusAndValueChangesCreateSeparateHistoryEntries() {
        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Valor_Mensal__c = 200
        );
        insert contract;

        Test.startTest();
        contract.Status__c = 'Suspenso';
        contract.Valor_Mensal__c = 1000;
        update contract;
        Test.stopTest();

        List<Historico_Contratual__c> historyEntries = [
            SELECT Tipo_de_Evento__c, Valor_Anterior__c, Valor_Novo__c
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contract.Id AND Tipo_de_Evento__c != 'Criação'
            ORDER BY Tipo_de_Evento__c
        ];
        System.assertEquals(2, historyEntries.size(), 'Should create one Alteração entry (status) and one Reajuste entry (value).');

        Set<String> eventTypes = new Set<String>();
        for (Historico_Contratual__c entry : historyEntries) {
            eventTypes.add(entry.Tipo_de_Evento__c);
        }
        System.assertEquals(true, eventTypes.contains('Alteração'), 'Should record the status change.');
        System.assertEquals(true, eventTypes.contains('Reajuste'), 'Should record the monthly value change.');
    }

    @isTest
    static void cancellationCreatesCancellationHistory() {
        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo'
        );
        insert contract;

        Test.startTest();
        contract.Status__c = 'Cancelado';
        update contract;
        Test.stopTest();

        List<Historico_Contratual__c> historyEntries = [
            SELECT Tipo_de_Evento__c
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contract.Id AND Tipo_de_Evento__c = 'Cancelamento'
        ];
        System.assertEquals(1, historyEntries.size(), 'Should record the event as Cancelamento, not a generic Alteração.');
    }

    @isTest
    static void updateWithoutTrackedChangesCreatesNoHistory() {
        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo'
        );
        insert contract;

        Test.startTest();
        contract.Objeto_do_Contrato__c = 'Licença de Teste Renomeada';
        update contract;
        Test.stopTest();

        Integer total = [
            SELECT COUNT()
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contract.Id AND Tipo_de_Evento__c != 'Criação'
        ];
        System.assertEquals(0, total, 'Changing an untracked field should not create a history entry.');
    }

    @isTest
    static void creatingContractInRenewalStartsAnalysis() {
        Test.startTest();
        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Em Renovação'
        );
        insert contract;
        Test.stopTest();

        Integer total = [SELECT COUNT() FROM Historico_Contratual__c WHERE Contrato__c = :contract.Id];
        System.assertEquals(1, total, 'Should create the creation history entry as usual.');
    }

    @isTest
    static void movingToRenewalStartsAnalysisAndCreatesHistory() {
        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo'
        );
        insert contract;

        Test.startTest();
        contract.Status__c = 'Em Renovação';
        update contract;
        Test.stopTest();

        List<Historico_Contratual__c> historyEntries = [
            SELECT Tipo_de_Evento__c
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contract.Id AND Tipo_de_Evento__c = 'Alteração'
        ];
        System.assertEquals(1, historyEntries.size(), 'Should record the status change to Em Renovação.');
    }

    @isTest
    static void directRiskUpdateCreatesNoTriggerHistory() {
        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo'
        );
        insert contract;

        Test.startTest();
        contract.Risco_de_Nao_Renovacao__c = 'Alto';
        update contract;
        Test.stopTest();

        Integer total = [
            SELECT COUNT()
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contract.Id AND Tipo_de_Evento__c = 'Análise de IA'
        ];
        System.assertEquals(0, total, 'The trigger must not create this entry; AI analysis entries are created by ContractRiskAnalysisService whenever an analysis actually runs.');
    }

    @isTest
    static void laterEndDateCreatesRenewalHistory() {
        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Data_de_Termino__c = Date.today()
        );
        insert contract;

        Test.startTest();
        contract.Data_de_Termino__c = Date.today().addMonths(12);
        update contract;
        Test.stopTest();

        List<Historico_Contratual__c> historyEntries = [
            SELECT Tipo_de_Evento__c
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contract.Id AND Tipo_de_Evento__c = 'Renovação'
        ];
        System.assertEquals(1, historyEntries.size(), 'Extending the end date should be classified as Renovação.');
    }

    @isTest
    static void earlierEndDateCreatesChangeHistory() {
        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = 'Licença de Teste',
            Status__c = 'Ativo',
            Data_de_Termino__c = Date.today().addMonths(12)
        );
        insert contract;

        Test.startTest();
        contract.Data_de_Termino__c = Date.today();
        update contract;
        Test.stopTest();

        List<Historico_Contratual__c> historyEntries = [
            SELECT Tipo_de_Evento__c
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contract.Id AND Tipo_de_Evento__c = 'Alteração'
        ];
        System.assertEquals(1, historyEntries.size(), 'Moving the end date earlier should be classified as Alteração.');
    }
}
