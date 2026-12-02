public with sharing class RubricaIntegrationController {

    @AuraEnabled
    public static RubricaIntegrationService.SignatureResult sendForSignature(Id contractId) {
        try {
            return RubricaIntegrationService.sendForSignature(contractId);
        } catch (Exception e) {
            throw AuraExceptions.wrap(e);
        }
    }
}
