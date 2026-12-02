public with sharing class AuraExceptions {

    public static AuraHandledException wrap(Exception cause) {
        return wrap(cause.getMessage());
    }

    public static AuraHandledException wrap(String message) {
        AuraHandledException error = new AuraHandledException(message);
        error.setMessage(message);
        return error;
    }
}
