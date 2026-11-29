public with sharing class ContratoDeServicoTriggerHandler {

    private static final String STATUS_GATILHO = 'Em Renovação';

    public static void aposInserir(List<Contrato_de_Servico__c> novosRegistros) {
        for (Contrato_de_Servico__c contrato : novosRegistros) {
            if (contrato.Status__c == STATUS_GATILHO) {
                enfileirarAnalise(contrato.Id);
            }
        }
    }

    public static void aposAtualizar(List<Contrato_de_Servico__c> novosRegistros, Map<Id, Contrato_de_Servico__c> registrosAntigos) {
        for (Contrato_de_Servico__c contrato : novosRegistros) {
            Contrato_de_Servico__c anterior = registrosAntigos.get(contrato.Id);
            Boolean mudouParaRenovacao = contrato.Status__c == STATUS_GATILHO && anterior.Status__c != STATUS_GATILHO;
            if (mudouParaRenovacao) {
                enfileirarAnalise(contrato.Id);
            }
        }
    }

    private static void enfileirarAnalise(Id contratoId) {
        if (!Test.isRunningTest()) {
            System.enqueueJob(new ContratoAIAnalysisQueueable(contratoId));
        }
    }
}
