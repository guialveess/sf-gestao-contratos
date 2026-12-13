public with sharing class AIContractCreationController {

    @AuraEnabled
    public static AIContractCreationService.ContractSuggestion interpretRequest(String description) {
        try {
            return AIContractCreationService.interpretRequest(description);
        } catch (Exception e) {
            throw AuraExceptions.wrap(e);
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<Account> listAvailableCustomers() {
        try {
            return AIContractCreationService.listCustomers();
        } catch (Exception e) {
            throw AuraExceptions.wrap(e);
        }
    }

    @AuraEnabled
    public static Id createContract(String suggestionJson) {
        try {
            AIContractCreationService.ContractSuggestion input = (AIContractCreationService.ContractSuggestion)
                JSON.deserialize(suggestionJson, AIContractCreationService.ContractSuggestion.class);
            return AIContractCreationService.createContract(input);
        } catch (Exception e) {
            throw AuraExceptions.wrap(e);
        }
    }
}
