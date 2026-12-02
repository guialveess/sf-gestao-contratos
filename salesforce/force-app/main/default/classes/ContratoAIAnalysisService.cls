public with sharing class ContratoAIAnalysisService {

    public class ContratoAIAnalysisException extends Exception {}

    private static final String NOME_PROMPT = 'Analise_Renovacao_Contrato';
    private static final String MODELO_PADRAO = 'nvidia/nemotron-3.5-lightning:free';
    private static final String EVENT_TYPE_AI_ANALYSIS = 'Análise de IA';
    private static final Set<String> VALORES_RISCO_VALIDOS = new Set<String>{ 'Baixo', 'Médio', 'Alto' };

    public class ResultadoAnalise {
        @AuraEnabled public String risco;
        @AuraEnabled public String recomendacao;
    }

    public static ResultadoAnalise analisar(Id contratoId, String origem) {
        Contrato_de_Servico__c contrato = buscarContrato(contratoId);
        Prompt_Configuration__c config = PromptConfigurationSelector.buscarPorNome(NOME_PROMPT);
        if (config == null) {
            throw new ContratoAIAnalysisException(
                'Registro de Prompt Configuration "' + NOME_PROMPT + '" não encontrado ou inativo.'
            );
        }

        String promptFinal = config.Prompt__c + '\n\nDados do contrato:\n' + montarContexto(contrato);
        String modelo = String.isNotBlank(config.Modelo_IA__c) ? config.Modelo_IA__c : MODELO_PADRAO;

        try {
            OpenRouterService.ResultadoChamada chamada = OpenRouterService.chamar(modelo, promptFinal);
            ResultadoAnalise resultado = interpretarResposta(chamada.conteudo);

            atualizarContrato(contrato, resultado);
            AIIntegrationLogger.logSuccess(contrato.Id, config.Id, modelo, origem, chamada);
            return resultado;
        } catch (Exception e) {
            AIIntegrationLogger.logFailure(contrato.Id, config.Id, modelo, origem, e.getMessage());
            throw new ContratoAIAnalysisException('Falha ao analisar contrato com IA: ' + e.getMessage());
        }
    }

    private static Contrato_de_Servico__c buscarContrato(Id contratoId) {
        return [
            SELECT Id, Name, Objeto_do_Contrato__c, Status__c, Valor_Mensal__c,
                   Data_de_Inicio__c, Data_de_Termino__c, Dias_para_Vencimento__c,
                   Total_de_Aditivos__c, Valor_Acumulado__c, Cliente__r.Name,
                   Risco_de_Nao_Renovacao__c
            FROM Contrato_de_Servico__c
            WHERE Id = :contratoId
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
    }

    private static String montarContexto(Contrato_de_Servico__c c) {
        return
            'Objeto do Contrato: ' + c.Objeto_do_Contrato__c + '\n' +
            'Cliente: ' + (c.Cliente__r != null ? c.Cliente__r.Name : 'não informado') + '\n' +
            'Status atual: ' + c.Status__c + '\n' +
            'Valor mensal: ' + c.Valor_Mensal__c + '\n' +
            'Data de início: ' + c.Data_de_Inicio__c + '\n' +
            'Data de término: ' + c.Data_de_Termino__c + '\n' +
            'Dias para vencimento: ' + c.Dias_para_Vencimento__c + '\n' +
            'Total de aditivos: ' + c.Total_de_Aditivos__c + '\n' +
            'Valor acumulado em aditivos: ' + c.Valor_Acumulado__c;
    }

    private static ResultadoAnalise interpretarResposta(String respostaBruta) {
        ResultadoAnalise resultado = new ResultadoAnalise();
        try {
            String jsonExtraido = OpenRouterService.extractJsonObject(respostaBruta);
            Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(jsonExtraido);
            resultado.risco = normalizarRisco((String) parsed.get('risco'));
            resultado.recomendacao = (String) parsed.get('recomendacao');
        } catch (Exception e) {
            resultado.risco = null;
            resultado.recomendacao = 'Não foi possível interpretar a resposta da IA em formato estruturado. Resposta bruta: ' + respostaBruta;
        }
        return resultado;
    }

    private static String normalizarRisco(String valorBruto) {
        if (String.isBlank(valorBruto)) {
            return null;
        }
        String valor = valorBruto.trim();
        for (String valido : VALORES_RISCO_VALIDOS) {
            if (valido.equalsIgnoreCase(valor)) {
                return valido;
            }
        }
        String semAcento = valor.replace('é', 'e').replace('É', 'E');
        if (semAcento.equalsIgnoreCase('Medio')) {
            return 'Médio';
        }
        return null;
    }

    private static void atualizarContrato(Contrato_de_Servico__c contratoAtual, ResultadoAnalise resultado) {
        Contrato_de_Servico__c atualizacao = new Contrato_de_Servico__c(
            Id = contratoAtual.Id,
            Data_Ultima_Analise_IA__c = System.now()
        );
        if (String.isNotBlank(resultado.risco)) {
            atualizacao.Risco_de_Nao_Renovacao__c = resultado.risco;
        }
        if (String.isNotBlank(resultado.recomendacao)) {
            atualizacao.Recomendacao_da_IA__c = resultado.recomendacao;
        }
        update atualizacao;

        insert new Historico_Contratual__c(
            Contrato__c = contratoAtual.Id,
            Tipo_de_Evento__c = EVENT_TYPE_AI_ANALYSIS,
            Descricao_do_Evento__c = resultado.recomendacao,
            Data_do_Evento__c = Datetime.now(),
            Usuario_Responsavel__c = UserInfo.getUserId(),
            Valor_Anterior__c = contratoAtual.Risco_de_Nao_Renovacao__c,
            Valor_Novo__c = resultado.risco
        );
    }
}
