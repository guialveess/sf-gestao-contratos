public with sharing class ContratoDeServicoTriggerHandler {

    private static final String STATUS_GATILHO = 'Em Renovação';

    public static void aposInserir(List<Contrato_de_Servico__c> novosRegistros) {
        List<Historico_Contratual__c> historicos = new List<Historico_Contratual__c>();
        for (Contrato_de_Servico__c contrato : novosRegistros) {
            if (contrato.Status__c == STATUS_GATILHO) {
                enfileirarAnalise(contrato.Id);
            }
            historicos.add(novoHistorico(
                contrato.Id, 'Criação',
                'Contrato criado com status "' + contrato.Status__c + '".',
                null, contrato.Status__c
            ));
        }
        if (!historicos.isEmpty()) {
            insert historicos;
        }
    }

    public static void aposAtualizar(List<Contrato_de_Servico__c> novosRegistros, Map<Id, Contrato_de_Servico__c> registrosAntigos) {
        List<Historico_Contratual__c> historicos = new List<Historico_Contratual__c>();
        for (Contrato_de_Servico__c contrato : novosRegistros) {
            Contrato_de_Servico__c anterior = registrosAntigos.get(contrato.Id);
            Boolean mudouParaRenovacao = contrato.Status__c == STATUS_GATILHO && anterior.Status__c != STATUS_GATILHO;
            if (mudouParaRenovacao) {
                enfileirarAnalise(contrato.Id);
            }
            historicos.addAll(registrarMudancas(contrato, anterior));
        }
        if (!historicos.isEmpty()) {
            insert historicos;
        }
    }

    private static List<Historico_Contratual__c> registrarMudancas(Contrato_de_Servico__c contrato, Contrato_de_Servico__c anterior) {
        List<Historico_Contratual__c> historicos = new List<Historico_Contratual__c>();

        if (contrato.Status__c != anterior.Status__c) {
            String tipo = (contrato.Status__c == 'Cancelado') ? 'Cancelamento' : 'Alteração';
            historicos.add(novoHistorico(
                contrato.Id, tipo,
                'Status alterado de "' + anterior.Status__c + '" para "' + contrato.Status__c + '".',
                anterior.Status__c, contrato.Status__c
            ));
        }

        if (contrato.Valor_Mensal__c != anterior.Valor_Mensal__c) {
            historicos.add(novoHistorico(
                contrato.Id, 'Reajuste',
                'Valor mensal alterado de ' + formatarValor(anterior.Valor_Mensal__c) + ' para ' + formatarValor(contrato.Valor_Mensal__c) + '.',
                formatarValor(anterior.Valor_Mensal__c), formatarValor(contrato.Valor_Mensal__c)
            ));
        }

        if (contrato.Data_de_Termino__c != anterior.Data_de_Termino__c) {
            Boolean estendeu = contrato.Data_de_Termino__c != null && anterior.Data_de_Termino__c != null
                && contrato.Data_de_Termino__c > anterior.Data_de_Termino__c;
            String tipo = estendeu ? 'Renovação' : 'Alteração';
            historicos.add(novoHistorico(
                contrato.Id, tipo,
                'Data de término alterada de ' + formatarData(anterior.Data_de_Termino__c) + ' para ' + formatarData(contrato.Data_de_Termino__c) + '.',
                formatarData(anterior.Data_de_Termino__c), formatarData(contrato.Data_de_Termino__c)
            ));
        }

        if (contrato.Risco_de_Nao_Renovacao__c != anterior.Risco_de_Nao_Renovacao__c) {
            historicos.add(novoHistorico(
                contrato.Id, 'Análise de IA',
                'IA reclassificou o risco de não-renovação de "' + vazioParaTraco(anterior.Risco_de_Nao_Renovacao__c) + '" para "' + vazioParaTraco(contrato.Risco_de_Nao_Renovacao__c) + '".',
                anterior.Risco_de_Nao_Renovacao__c, contrato.Risco_de_Nao_Renovacao__c
            ));
        }

        return historicos;
    }

    private static Historico_Contratual__c novoHistorico(Id contratoId, String tipo, String descricao, String valorAnterior, String valorNovo) {
        return new Historico_Contratual__c(
            Contrato__c = contratoId,
            Tipo_de_Evento__c = tipo,
            Descricao_do_Evento__c = descricao,
            Data_do_Evento__c = Datetime.now(),
            Usuario_Responsavel__c = UserInfo.getUserId(),
            Valor_Anterior__c = valorAnterior,
            Valor_Novo__c = valorNovo
        );
    }

    private static String formatarValor(Decimal valor) {
        return valor == null ? '-' : 'R$ ' + valor.setScale(2).format();
    }

    private static String formatarData(Date data) {
        return data == null ? '-' : data.format();
    }

    private static String vazioParaTraco(String valor) {
        return String.isBlank(valor) ? '-' : valor;
    }

    private static void enfileirarAnalise(Id contratoId) {
        if (!Test.isRunningTest()) {
            System.enqueueJob(new ContratoAIAnalysisQueueable(contratoId));
        }
    }
}
