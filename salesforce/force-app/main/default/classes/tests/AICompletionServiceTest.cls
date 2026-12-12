@isTest
private class AICompletionServiceTest {

    private class EndpointCapturingMock implements HttpCalloutMock {
        public String endpoint;

        public HttpResponse respond(HttpRequest req) {
            endpoint = req.getEndpoint();
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setBody('{"choices":[{"message":{"content":"ok"}}],"usage":{"prompt_tokens":1,"completion_tokens":1,"total_tokens":2}}');
            return res;
        }
    }

    @isTest
    static void routesOpenAIRequestsToTheOpenAINamedCredential() {
        EndpointCapturingMock mock = new EndpointCapturingMock();
        Test.setMock(HttpCalloutMock.class, mock);

        AICompletionService.CompletionResult result = AICompletionService.complete(AICompletionService.PROVIDER_OPENAI, 'test-model', 'hi');

        System.assertEquals('callout:OpenAI/v1/chat/completions', mock.endpoint);
        System.assertEquals('ok', result.content);
        System.assertEquals(2, result.totalTokens);
    }

    @isTest
    static void defaultsToOpenRouterWhenNoProviderIsSet() {
        EndpointCapturingMock mock = new EndpointCapturingMock();
        Test.setMock(HttpCalloutMock.class, mock);

        AICompletionService.complete(null, 'test-model', 'hi');

        System.assertEquals('callout:OpenRouter/api/v1/chat/completions', mock.endpoint);
    }

    @isTest
    static void rejectsUnsupportedProviders() {
        try {
            AICompletionService.complete('Unknown', 'test-model', 'hi');
            System.assert(false, 'An unsupported provider should throw.');
        } catch (AICompletionService.AICompletionException e) {
            System.assert(e.getMessage().contains('Unknown'), e.getMessage());
        }
    }
}
