trigger ServiceContractTrigger on Contrato_de_Servico__c (after insert, after update) {
    if (Trigger.isAfter && Trigger.isInsert) {
        ServiceContractTriggerHandler.afterInsert(Trigger.new);
    }
    if (Trigger.isAfter && Trigger.isUpdate) {
        ServiceContractTriggerHandler.afterUpdate(Trigger.new, Trigger.oldMap);
    }
}
