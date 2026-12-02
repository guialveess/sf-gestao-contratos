trigger AILogEventTrigger on AI_Log_Event__e (after insert) {
    AIIntegrationLogger.saveFailureLogs(Trigger.new);
}
