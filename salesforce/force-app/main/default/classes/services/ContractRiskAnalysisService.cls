public with sharing class ContractRiskAnalysisService {

    public class ContractRiskAnalysisException extends Exception {}

    private static final String PROMPT_NAME = 'Analise_Renovacao_Contrato';
    private static final String DEFAULT_MODEL = 'nvidia/nemotron-3.5-lightning:free';
    private static final String EVENT_TYPE_AI_ANALYSIS = 'Análise de IA';
    private static final Set<String> VALID_RISK_VALUES = new Set<String>{ 'Baixo', 'Médio', 'Alto' };

    public class AnalysisResult {
        @AuraEnabled public String risk;
        @AuraEnabled public String recommendation;
    }

    public static AnalysisResult analyze(Id contractId, String origin) {
        Contrato_de_Servico__c contract = findContract(contractId);
        Prompt_Configuration__c config = PromptConfigurationSelector.findActiveByName(PROMPT_NAME);
        if (config == null) {
            throw new ContractRiskAnalysisException(
                'Registro de Prompt Configuration "' + PROMPT_NAME + '" não encontrado ou inativo.'
            );
        }

        String fullPrompt = config.Prompt__c + '\n\nDados do contrato:\n' + buildPromptContext(contract);
        String model = String.isNotBlank(config.Modelo_IA__c) ? config.Modelo_IA__c : DEFAULT_MODEL;

        try {
            AICompletionService.CompletionResult completion = AICompletionService.complete(config.Provedor_IA__c, model, fullPrompt);
            AnalysisResult result = parseResponse(completion.content);

            updateContract(contract, result);
            AIIntegrationLogger.logSuccess(contract.Id, config.Id, model, origin, completion);
            return result;
        } catch (Exception e) {
            AIIntegrationLogger.logFailure(contract.Id, config.Id, model, origin, e.getMessage());
            throw new ContractRiskAnalysisException('Falha ao analisar contrato com IA: ' + e.getMessage());
        }
    }

    private static Contrato_de_Servico__c findContract(Id contractId) {
        return [
            SELECT Id, Name, Objeto_do_Contrato__c, Status__c, Valor_Mensal__c,
                   Data_de_Inicio__c, Data_de_Termino__c, Dias_para_Vencimento__c,
                   Total_de_Aditivos__c, Valor_Acumulado__c, Cliente__r.Name,
                   Risco_de_Nao_Renovacao__c
            FROM Contrato_de_Servico__c
            WHERE Id = :contractId
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
    }

    private static String buildPromptContext(Contrato_de_Servico__c contract) {
        return
            'Objeto do Contrato: ' + contract.Objeto_do_Contrato__c + '\n' +
            'Cliente: ' + (contract.Cliente__r != null ? contract.Cliente__r.Name : 'não informado') + '\n' +
            'Status atual: ' + contract.Status__c + '\n' +
            'Valor mensal: ' + contract.Valor_Mensal__c + '\n' +
            'Data de início: ' + contract.Data_de_Inicio__c + '\n' +
            'Data de término: ' + contract.Data_de_Termino__c + '\n' +
            'Dias para vencimento: ' + contract.Dias_para_Vencimento__c + '\n' +
            'Total de aditivos: ' + contract.Total_de_Aditivos__c + '\n' +
            'Valor acumulado em aditivos: ' + contract.Valor_Acumulado__c;
    }

    private static AnalysisResult parseResponse(String rawResponse) {
        AnalysisResult result = new AnalysisResult();
        try {
            String jsonText = AICompletionService.extractJsonObject(rawResponse);
            Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(jsonText);
            result.risk = normalizeRisk((String) parsed.get('risco'));
            result.recommendation = (String) parsed.get('recomendacao');
        } catch (Exception e) {
            result.risk = null;
            result.recommendation = 'Não foi possível interpretar a resposta da IA em formato estruturado. Resposta bruta: ' + rawResponse;
        }
        return result;
    }

    private static String normalizeRisk(String rawValue) {
        if (String.isBlank(rawValue)) {
            return null;
        }
        String value = rawValue.trim();
        for (String validValue : VALID_RISK_VALUES) {
            if (validValue.equalsIgnoreCase(value)) {
                return validValue;
            }
        }
        String withoutAccent = value.replace('é', 'e').replace('É', 'E');
        if (withoutAccent.equalsIgnoreCase('Medio')) {
            return 'Médio';
        }
        return null;
    }

    private static void updateContract(Contrato_de_Servico__c currentContract, AnalysisResult result) {
        Contrato_de_Servico__c contractUpdate = new Contrato_de_Servico__c(
            Id = currentContract.Id,
            Data_Ultima_Analise_IA__c = System.now()
        );
        if (String.isNotBlank(result.risk)) {
            contractUpdate.Risco_de_Nao_Renovacao__c = result.risk;
        }
        if (String.isNotBlank(result.recommendation)) {
            contractUpdate.Recomendacao_da_IA__c = result.recommendation;
        }
        update contractUpdate;

        insert new Historico_Contratual__c(
            Contrato__c = currentContract.Id,
            Tipo_de_Evento__c = EVENT_TYPE_AI_ANALYSIS,
            Descricao_do_Evento__c = result.recommendation,
            Data_do_Evento__c = Datetime.now(),
            Usuario_Responsavel__c = UserInfo.getUserId(),
            Valor_Anterior__c = currentContract.Risco_de_Nao_Renovacao__c,
            Valor_Novo__c = result.risk
        );
    }
}
