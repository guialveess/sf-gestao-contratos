@isTest
private class AIContractCreationServiceTest {

    private class AIResponseMock implements HttpCalloutMock {
        private final String contractType;
        private final String customerName;

        AIResponseMock() {
            this('Anual');
        }

        AIResponseMock(String contractType) {
            this(contractType, null);
        }

        AIResponseMock(String contractType, String customerName) {
            this.contractType = contractType;
            this.customerName = customerName;
        }

        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setHeader('Content-Type', 'application/json');
            res.setBody(JSON.serialize(new Map<String, Object>{
                'choices' => new List<Object>{
                    new Map<String, Object>{
                        'message' => new Map<String, Object>{
                            'content' => '{"cliente_id": null, "cliente_nome": ' + JSON.serialize(customerName) + ', ' +
                                '"objeto_do_contrato": "Reforma predial para Natal", "valor_mensal": null, ' +
                                '"tipo_contrato": "' + contractType + '", "renovacao_automatica": false, ' +
                                '"data_de_inicio": "2026-11-29", "data_de_termino": "2026-12-31", ' +
                                '"observacao": "Cliente não identificado; valor mensal não informado."}'
                        }
                    }
                },
                'usage' => new Map<String, Object>{
                    'prompt_tokens' => 80,
                    'completion_tokens' => 30,
                    'total_tokens' => 110
                }
            }));
            return res;
        }
    }

    @testSetup
    static void setup() {
        insert new Prompt_Configuration__c(
            Name = 'Criacao_Contrato_Assistida',
            Prompt__c = 'Extraia os dados do pedido e responda em JSON.',
            Modelo_IA__c = 'modelo-de-teste',
            Ativo__c = true
        );
    }

    @isTest
    static void interpretReturnsUnlinkedLogId() {
        Test.setMock(HttpCalloutMock.class, new AIResponseMock());

        Test.startTest();
        AIContractCreationService.ContractSuggestion suggestion = AIContractCreationService.interpretRequest('Preciso de uma reforma predial pro Natal.');
        Test.stopTest();

        System.assertEquals('Reforma predial para Natal', suggestion.subject);
        System.assertNotEquals(null, suggestion.logId, 'interpretRequest() must return the generated log Id.');

        Log_Integracao_IA__c log = [SELECT Contrato__c FROM Log_Integracao_IA__c WHERE Id = :suggestion.logId];
        System.assertEquals(null, log.Contrato__c, 'Before the contract is created, the log must not be linked to any record.');
    }

    @isTest
    static void createLinksContractToSuggestionLog() {
        Test.setMock(HttpCalloutMock.class, new AIResponseMock());

        Test.startTest();
        AIContractCreationService.ContractSuggestion suggestion = AIContractCreationService.interpretRequest('Preciso de uma reforma predial pro Natal.');
        Id contractId = AIContractCreationService.createContract(suggestion);
        Test.stopTest();

        Log_Integracao_IA__c log = [SELECT Contrato__c FROM Log_Integracao_IA__c WHERE Id = :suggestion.logId];
        System.assertEquals(contractId, log.Contrato__c, 'After the contract is created, the log must be linked to it.');
    }

    @isTest
    static void createWithoutSubjectThrows() {
        AIContractCreationService.ContractSuggestion input = new AIContractCreationService.ContractSuggestion();
        input.subject = '';

        Boolean exceptionThrown = false;
        Test.startTest();
        try {
            AIContractCreationService.createContract(input);
        } catch (AIContractCreationService.ContractCreationException e) {
            exceptionThrown = true;
        }
        Test.stopTest();

        System.assertEquals(true, exceptionThrown, 'Creating without a subject must throw instead of saving a blank record.');
        System.assertEquals(0, [SELECT COUNT() FROM Contrato_de_Servico__c], 'No contract should have been created.');
    }

    @isTest
    static void longSubjectIsTruncatedInsteadOfFailing() {
        String longText = '';
        for (Integer i = 0; i < 40; i++) {
            longText += 'Descrição bem longa gerada pela IA. ';
        }
        System.assert(longText.length() > 255, 'The test text must be longer than the field limit.');

        AIContractCreationService.ContractSuggestion input = new AIContractCreationService.ContractSuggestion();
        input.subject = longText;

        Test.startTest();
        Id contractId = AIContractCreationService.createContract(input);
        Test.stopTest();

        Contrato_de_Servico__c contract = [SELECT Objeto_do_Contrato__c FROM Contrato_de_Servico__c WHERE Id = :contractId];
        System.assertEquals(255, contract.Objeto_do_Contrato__c.length(), 'The saved value must respect the 255-character field limit.');
        System.assert(contract.Objeto_do_Contrato__c.endsWith('…'), 'The truncated value must show that it was cut.');
    }

    @isTest
    static void brazilianFormattedMonthlyValueIsParsed() {
        AIContractCreationService.ContractSuggestion input = new AIContractCreationService.ContractSuggestion();
        input.subject = 'Manutenção de TI';
        input.monthlyValue = '5.000,00';

        Test.startTest();
        Id contractId = AIContractCreationService.createContract(input);
        Test.stopTest();

        Contrato_de_Servico__c contract = [SELECT Valor_Mensal__c FROM Contrato_de_Servico__c WHERE Id = :contractId];
        System.assertEquals(5000.00, contract.Valor_Mensal__c, 'A pt-BR formatted value (dot as thousands separator, comma as decimal) must be parsed.');
    }

    @isTest
    static void standardFormattedMonthlyValueIsParsed() {
        AIContractCreationService.ContractSuggestion input = new AIContractCreationService.ContractSuggestion();
        input.subject = 'Licença de Software';
        input.monthlyValue = '2500.50';

        Test.startTest();
        Id contractId = AIContractCreationService.createContract(input);
        Test.stopTest();

        Contrato_de_Servico__c contract = [SELECT Valor_Mensal__c FROM Contrato_de_Servico__c WHERE Id = :contractId];
        System.assertEquals(2500.50, contract.Valor_Mensal__c, 'A value in the standard format (dot as decimal) must still be parsed.');
    }

    @isTest
    static void createWithoutLogIdWorks() {
        AIContractCreationService.ContractSuggestion input = new AIContractCreationService.ContractSuggestion();
        input.subject = 'Licença de Software';
        input.contractType = 'Anual';

        Test.startTest();
        Id contractId = AIContractCreationService.createContract(input);
        Test.stopTest();

        System.assertNotEquals(null, contractId);
    }

    @isTest
    static void controllerExposesInterpretListAndCreate() {
        Test.setMock(HttpCalloutMock.class, new AIResponseMock());

        Test.startTest();
        AIContractCreationService.ContractSuggestion suggestion = AIContractCreationController.interpretRequest('Preciso de uma reforma predial pro Natal.');
        List<Account> customers = AIContractCreationController.listAvailableCustomers();
        Id contractId = AIContractCreationController.createContract(JSON.serialize(suggestion));
        Test.stopTest();

        System.assertEquals('Reforma predial para Natal', suggestion.subject);
        System.assertEquals(true, customers.isEmpty());
        System.assertNotEquals(null, contractId);

        Log_Integracao_IA__c log = [SELECT Contrato__c FROM Log_Integracao_IA__c WHERE Id = :suggestion.logId];
        System.assertEquals(contractId, log.Contrato__c);
    }

    @isTest
    static void controllerReturnsFriendlyErrorForEmptyDescription() {
        Boolean exceptionThrown = false;
        Test.startTest();
        try {
            AIContractCreationController.interpretRequest('');
        } catch (AuraHandledException e) {
            exceptionThrown = true;
            System.assertEquals('Descreva o contrato que deseja criar.', e.getMessage(),
                'The friendly message must reach the LWC instead of "Script-thrown exception".');
        }
        Test.stopTest();

        System.assertEquals(true, exceptionThrown);
    }

    @isTest
    static void controllerReturnsFriendlyErrorForMissingSubject() {
        AIContractCreationService.ContractSuggestion input = new AIContractCreationService.ContractSuggestion();
        input.subject = '';

        Boolean exceptionThrown = false;
        Test.startTest();
        try {
            AIContractCreationController.createContract(JSON.serialize(input));
        } catch (AuraHandledException e) {
            exceptionThrown = true;
        }
        Test.stopTest();

        System.assertEquals(true, exceptionThrown);
    }

    @isTest
    static void temporaryContractUsesTheTemporaryRecordType() {
        AIContractCreationService.ContractSuggestion input = new AIContractCreationService.ContractSuggestion();
        input.subject = 'Decoração de Natal';
        input.contractType = 'Temporário';

        Test.startTest();
        Id contractId = AIContractCreationService.createContract(input);
        Test.stopTest();

        Contrato_de_Servico__c contract = [SELECT RecordType.DeveloperName FROM Contrato_de_Servico__c WHERE Id = :contractId];
        System.assertEquals('Temporario', contract.RecordType.DeveloperName);
    }

    @isTest
    static void contractTypeWithoutAccentFromTheAIIsRecognized() {
        Test.setMock(HttpCalloutMock.class, new AIResponseMock('temporario'));

        Test.startTest();
        AIContractCreationService.ContractSuggestion suggestion = AIContractCreationService.interpretRequest('Limpeza durante o Natal.');
        Test.stopTest();

        System.assertEquals('Temporário', suggestion.contractType);
    }

    @isTest
    static void partialCustomerNameIsMatchedToTheRegisteredAccount() {
        Account olinda = new Account(Name = 'Prefeitura Municipal de Olinda');
        insert new List<Account>{ olinda, new Account(Name = 'TechNova Soluções Ltda') };
        Test.setMock(HttpCalloutMock.class, new AIResponseMock('Temporário', 'olinda'));

        Test.startTest();
        AIContractCreationService.ContractSuggestion suggestion = AIContractCreationService.interpretRequest('Limpeza em Olinda no Carnaval.');
        Test.stopTest();

        System.assertEquals(olinda.Id, suggestion.customerId);
        System.assertEquals('Prefeitura Municipal de Olinda', suggestion.customerName);
        System.assert(!suggestion.notes.containsIgnoreCase('cliente'), 'The customer warning must be dropped once the customer is matched.');
    }

    @isTest
    static void ambiguousCustomerNameIsNotMatched() {
        insert new List<Account>{ new Account(Name = 'Prefeitura de Olinda'), new Account(Name = 'Hospital de Olinda') };
        Test.setMock(HttpCalloutMock.class, new AIResponseMock('Anual', 'Olinda'));

        Test.startTest();
        AIContractCreationService.ContractSuggestion suggestion = AIContractCreationService.interpretRequest('Contrato em Olinda.');
        Test.stopTest();

        System.assertEquals(null, suggestion.customerId);
        System.assertEquals(false, suggestion.customerFound);
    }
}
