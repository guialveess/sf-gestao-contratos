public with sharing class AIContractCreationService {

    public class ContractSuggestion {
        @AuraEnabled public Id logId;
        @AuraEnabled public Id customerId;
        @AuraEnabled public String customerName;
        @AuraEnabled public Boolean customerFound;
        @AuraEnabled public String subject;
        @AuraEnabled public String monthlyValue;
        @AuraEnabled public String contractType;
        @AuraEnabled public Boolean autoRenewal;
        @AuraEnabled public String startDate;
        @AuraEnabled public String endDate;
        @AuraEnabled public String notes;
    }

    public class ContractCreationException extends Exception {}

    private static final String PROMPT_NAME = 'Criacao_Contrato_Assistida';
    private static final String DEFAULT_MODEL = 'nvidia/nemotron-3.5-lightning:free';
    private static final Map<String, String> RECORD_TYPE_BY_CONTRACT_TYPE = new Map<String, String>{
        'Anual' => 'Anual',
        'Bienal' => 'Bienal',
        'Corporativo' => 'Corporativo',
        'Temporário' => 'Temporario'
    };
    private static final Integer MAX_SUBJECT_LENGTH = 255;
    private static final String STATUS_ACTIVE = 'Ativo';

    public static List<Account> listCustomers() {
        return [
            SELECT Id, Name
            FROM Account
            WITH SECURITY_ENFORCED
            ORDER BY Name
            LIMIT 200
        ];
    }

    public static AIContractCreationService.ContractSuggestion interpretRequest(String description) {
        if (String.isBlank(description)) {
            throw new ContractCreationException('Descreva o contrato que deseja criar.');
        }

        List<Account> customers = listCustomers();
        Prompt_Configuration__c config = PromptConfigurationSelector.findActiveByName(PROMPT_NAME);
        if (config == null) {
            throw new ContractCreationException('Registro de Prompt Configuration "' + PROMPT_NAME + '" não encontrado ou inativo.');
        }

        String fullPrompt = config.Prompt__c +
            '\n\nClientes já cadastrados (nome | id):\n' + buildCustomerList(customers) +
            '\n\nData de hoje: ' + String.valueOf(Date.today()) +
            '\n\nPedido do usuário:\n' + description;

        String model = String.isNotBlank(config.Modelo_IA__c) ? config.Modelo_IA__c : DEFAULT_MODEL;

        try {
            AICompletionService.CompletionResult completion = AICompletionService.complete(config.Provedor_IA__c, model, fullPrompt);
            AIContractCreationService.ContractSuggestion suggestion = parseResponse(completion.content, customers);
            suggestion.logId = AIIntegrationLogger.logSuccess(null, config.Id, model, AIIntegrationLogger.ORIGIN_MANUAL, completion);
            return suggestion;
        } catch (Exception e) {
            AIIntegrationLogger.logFailure(null, config.Id, model, AIIntegrationLogger.ORIGIN_MANUAL, e.getMessage());
            throw new ContractCreationException('Falha ao interpretar pedido com IA: ' + e.getMessage());
        }
    }

    public static Id createContract(AIContractCreationService.ContractSuggestion input) {
        if (String.isBlank(input.subject)) {
            throw new ContractCreationException('Informe o Objeto do Contrato antes de criar.');
        }

        Contrato_de_Servico__c contract = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = truncateSubject(input.subject),
            Valor_Mensal__c = parseCurrency(input.monthlyValue),
            Status__c = STATUS_ACTIVE,
            Renovacao_Automatica__c = input.autoRenewal == true
        );

        if (input.customerId != null) {
            contract.Cliente__c = input.customerId;
        }
        if (String.isNotBlank(input.startDate)) {
            contract.Data_de_Inicio__c = Date.valueOf(input.startDate);
        }
        if (String.isNotBlank(input.endDate)) {
            contract.Data_de_Termino__c = Date.valueOf(input.endDate);
        }

        Id recordTypeId = findRecordTypeId(input.contractType);
        if (recordTypeId != null) {
            contract.RecordTypeId = recordTypeId;
        }

        insert contract;

        if (input.logId != null) {
            update new Log_Integracao_IA__c(Id = input.logId, Contrato__c = contract.Id);
        }

        return contract.Id;
    }

    private static Decimal parseCurrency(String text) {
        if (String.isBlank(text)) {
            return null;
        }
        String normalized = text.trim();
        if (normalized.contains(',') && normalized.contains('.')) {
            normalized = normalized.replace('.', '').replace(',', '.');
        } else if (normalized.contains(',')) {
            normalized = normalized.replace(',', '.');
        }
        try {
            return Decimal.valueOf(normalized);
        } catch (Exception e) {
            return null;
        }
    }

    private static String truncateSubject(String text) {
        if (String.isBlank(text) || text.length() <= MAX_SUBJECT_LENGTH) {
            return text;
        }
        return text.substring(0, MAX_SUBJECT_LENGTH - 1) + '…';
    }

    private static String buildCustomerList(List<Account> customers) {
        if (customers.isEmpty()) {
            return '(nenhum cliente cadastrado ainda)';
        }
        List<String> lines = new List<String>();
        for (Account account : customers) {
            lines.add(account.Name + ' | ' + account.Id);
        }
        return String.join(lines, '\n');
    }

    private static AIContractCreationService.ContractSuggestion parseResponse(String rawResponse, List<Account> customers) {
        String jsonText = AICompletionService.extractJsonObject(rawResponse);
        Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(jsonText);

        AIContractCreationService.ContractSuggestion suggestion = new AIContractCreationService.ContractSuggestion();
        String customerName = (String) parsed.get('cliente_nome');
        String notes = (String) parsed.get('observacao');
        Id customerId = findListedCustomerId((String) parsed.get('cliente_id'), customers);
        if (customerId == null) {
            Account matched = findCustomerByName(customerName, customers);
            if (matched != null) {
                customerId = matched.Id;
                customerName = matched.Name;
                notes = removeCustomerNotes(notes);
            }
        }
        suggestion.customerId = customerId;
        suggestion.customerName = customerName;
        suggestion.customerFound = customerId != null;
        suggestion.subject = truncateSubject((String) parsed.get('objeto_do_contrato'));
        Decimal suggestedValue = toDecimal(parsed.get('valor_mensal'));
        suggestion.monthlyValue = suggestedValue == null ? null : String.valueOf(suggestedValue);
        suggestion.contractType = normalizeContractType((String) parsed.get('tipo_contrato'));
        suggestion.autoRenewal = parsed.get('renovacao_automatica') == true;
        suggestion.startDate = (String) parsed.get('data_de_inicio');
        suggestion.endDate = (String) parsed.get('data_de_termino');
        suggestion.notes = notes;
        return suggestion;
    }

    private static Id findListedCustomerId(String idText, List<Account> customers) {
        if (String.isBlank(idText)) {
            return null;
        }
        try {
            Id candidate = Id.valueOf(idText.trim());
            for (Account account : customers) {
                if (account.Id == candidate) {
                    return candidate;
                }
            }
        } catch (StringException e) {
            return null;
        }
        return null;
    }

    private static Account findCustomerByName(String name, List<Account> customers) {
        Set<String> wantedTokens = significantTokens(name);
        if (wantedTokens.isEmpty()) {
            return null;
        }
        Account match;
        for (Account account : customers) {
            if (significantTokens(account.Name).containsAll(wantedTokens)) {
                if (match != null) {
                    return null;
                }
                match = account;
            }
        }
        return match;
    }

    private static Set<String> significantTokens(String text) {
        Set<String> tokens = new Set<String>();
        if (String.isBlank(text)) {
            return tokens;
        }
        for (String token : withoutAccents(text).toLowerCase().split('[^a-z0-9]+')) {
            if (token.length() >= 3) {
                tokens.add(token);
            }
        }
        return tokens;
    }

    private static String removeCustomerNotes(String notes) {
        if (String.isBlank(notes)) {
            return notes;
        }
        List<String> kept = new List<String>();
        for (String item : notes.split(';')) {
            if (String.isNotBlank(item) && !item.toLowerCase().contains('cliente')) {
                kept.add(item.trim());
            }
        }
        return String.join(kept, '; ');
    }

    private static Decimal toDecimal(Object value) {
        if (value == null) {
            return null;
        }
        try {
            return Decimal.valueOf(String.valueOf(value));
        } catch (Exception e) {
            return null;
        }
    }

    private static String normalizeContractType(String contractType) {
        if (String.isBlank(contractType)) {
            return null;
        }
        String candidate = withoutAccents(contractType.trim());
        for (String validValue : RECORD_TYPE_BY_CONTRACT_TYPE.keySet()) {
            if (withoutAccents(validValue).equalsIgnoreCase(candidate)) {
                return validValue;
            }
        }
        return null;
    }

    private static String withoutAccents(String text) {
        return text.replace('á', 'a').replace('Á', 'A').replace('é', 'e').replace('É', 'E')
            .replace('í', 'i').replace('Í', 'I').replace('ó', 'o').replace('Ó', 'O')
            .replace('ú', 'u').replace('Ú', 'U').replace('ã', 'a').replace('Ã', 'A')
            .replace('õ', 'o').replace('Õ', 'O').replace('â', 'a').replace('Â', 'A').replace('ê', 'e').replace('Ê', 'E')
            .replace('ô', 'o').replace('Ô', 'O').replace('ç', 'c').replace('Ç', 'C');
    }

    private static Id findRecordTypeId(String contractType) {
        if (String.isBlank(contractType)) {
            return null;
        }
        String developerName = RECORD_TYPE_BY_CONTRACT_TYPE.get(contractType);
        Map<String, Schema.RecordTypeInfo> recordTypes =
            Contrato_de_Servico__c.SObjectType.getDescribe().getRecordTypeInfosByDeveloperName();
        if (developerName != null && recordTypes.containsKey(developerName)) {
            return recordTypes.get(developerName).getRecordTypeId();
        }
        return null;
    }
}
