public with sharing class PromptConfigurationSelector {

    public static Prompt_Configuration__c findActiveByName(String recordName) {
        List<Prompt_Configuration__c> records = [
            SELECT Id, Name, Prompt__c, Modelo_IA__c, Provedor_IA__c, Ativo__c
            FROM Prompt_Configuration__c
            WHERE Name = :recordName AND Ativo__c = true
            LIMIT 1
        ];
        return records.isEmpty() ? null : records[0];
    }
}
