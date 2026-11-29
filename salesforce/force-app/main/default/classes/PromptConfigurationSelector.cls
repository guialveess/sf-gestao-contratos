public with sharing class PromptConfigurationSelector {

    public static Prompt_Configuration__c buscarPorNome(String nome) {
        List<Prompt_Configuration__c> registros = [
            SELECT Id, Name, Prompt__c, Modelo_IA__c, Ativo__c
            FROM Prompt_Configuration__c
            WHERE Name = :nome AND Ativo__c = true
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
        return registros.isEmpty() ? null : registros[0];
    }
}
