@isTest
private class AuraExceptionsTest {

    @isTest
    static void wrapExposesTheOriginalMessage() {
        AuraHandledException error = AuraExceptions.wrap(new DmlException('original message'));

        System.assertEquals('original message', error.getMessage());
    }
}
