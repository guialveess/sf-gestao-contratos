public class ContratoAIAnalysisQueueable implements Queueable, Database.AllowsCallouts {

    private Id contratoId;

    public ContratoAIAnalysisQueueable(Id contratoId) {
        this.contratoId = contratoId;
    }

    public void execute(QueueableContext context) {
        try {
            ContratoAIAnalysisService.analisar(contratoId, 'Automática (Trigger)');
        } catch (Exception e) {
            // A falha na integracao de IA ja fica registrada no Log de Integracao IA
            // dentro do proprio ContratoAIAnalysisService; aqui so evitamos que o job
            // assincrono quebre sem deixar rastro algum.
            System.debug(LoggingLevel.ERROR, 'Falha na análise de IA do contrato ' + contratoId + ': ' + e.getMessage());
        }
    }
}
