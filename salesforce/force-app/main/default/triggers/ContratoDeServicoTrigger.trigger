trigger ContratoDeServicoTrigger on Contrato_de_Servico__c (after insert, after update) {
    if (Trigger.isAfter && Trigger.isInsert) {
        ContratoDeServicoTriggerHandler.aposInserir(Trigger.new);
    }
    if (Trigger.isAfter && Trigger.isUpdate) {
        ContratoDeServicoTriggerHandler.aposAtualizar(Trigger.new, Trigger.oldMap);
    }
}
