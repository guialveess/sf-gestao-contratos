public with sharing class ContractHistoryController {

    @AuraEnabled(cacheable=true)
    public static List<Historico_Contratual__c> listHistory(Id contractId) {
        return [
            SELECT Id, Tipo_de_Evento__c, Descricao_do_Evento__c, Data_do_Evento__c,
                   Valor_Anterior__c, Valor_Novo__c, Usuario_Responsavel__r.Name
            FROM Historico_Contratual__c
            WHERE Contrato__c = :contractId
            WITH SECURITY_ENFORCED
            ORDER BY Data_do_Evento__c DESC
            LIMIT 100
        ];
    }
}
