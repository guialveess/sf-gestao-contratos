public with sharing class AICompletionService {

    public class AICompletionException extends Exception {}

    public class CompletionResult {
        public String content;
        public Integer promptTokens;
        public Integer completionTokens;
        public Integer totalTokens;
        public Integer durationMs;
    }

    public static final String PROVIDER_OPENROUTER = 'OpenRouter';
    public static final String PROVIDER_OPENAI = 'OpenAI';

    private static final Map<String, String> ENDPOINT_BY_PROVIDER = new Map<String, String>{
        PROVIDER_OPENROUTER => 'callout:OpenRouter/api/v1/chat/completions',
        PROVIDER_OPENAI => 'callout:OpenAI/v1/chat/completions'
    };
    private static final Integer REQUEST_TIMEOUT_MS = 60000;

    public static CompletionResult complete(String provider, String model, String prompt) {
        String resolvedProvider = String.isBlank(provider) ? PROVIDER_OPENROUTER : provider;
        String endpoint = ENDPOINT_BY_PROVIDER.get(resolvedProvider);
        if (endpoint == null) {
            throw new AICompletionException('Provedor de IA não suportado: ' + resolvedProvider);
        }

        Long startedAt = System.currentTimeMillis();

        HttpRequest req = new HttpRequest();
        req.setEndpoint(endpoint);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setTimeout(REQUEST_TIMEOUT_MS);

        Map<String, Object> body = new Map<String, Object>{
            'model' => model,
            'messages' => new List<Object>{
                new Map<String, Object>{
                    'role' => 'user',
                    'content' => prompt
                }
            }
        };
        req.setBody(JSON.serialize(body));

        Http http = new Http();
        HttpResponse res = http.send(req);

        Integer durationMs = Integer.valueOf(System.currentTimeMillis() - startedAt);

        if (res.getStatusCode() != 200) {
            throw new AICompletionException(
                resolvedProvider + ' retornou status ' + res.getStatusCode() + ': ' + res.getBody()
            );
        }

        Map<String, Object> responseBody = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
        List<Object> choices = (List<Object>) responseBody.get('choices');
        if (choices == null || choices.isEmpty()) {
            throw new AICompletionException('Resposta da IA sem "choices": ' + res.getBody());
        }
        Map<String, Object> firstChoice = (Map<String, Object>) choices[0];
        Map<String, Object> message = (Map<String, Object>) firstChoice.get('message');

        CompletionResult result = new CompletionResult();
        result.content = (String) message.get('content');
        result.durationMs = durationMs;

        Map<String, Object> usage = (Map<String, Object>) responseBody.get('usage');
        if (usage != null) {
            result.promptTokens = toInteger(usage.get('prompt_tokens'));
            result.completionTokens = toInteger(usage.get('completion_tokens'));
            result.totalTokens = toInteger(usage.get('total_tokens'));
        }

        return result;
    }

    public static String extractJsonObject(String text) {
        Integer start = text == null ? -1 : text.indexOf('{');
        Integer finish = text == null ? -1 : text.lastIndexOf('}');
        if (start == -1 || finish < start) {
            throw new AICompletionException('Resposta da IA não contém um JSON válido.');
        }
        return text.substring(start, finish + 1);
    }

    private static Integer toInteger(Object value) {
        if (value == null) {
            return null;
        }
        return Integer.valueOf((Decimal) value);
    }
}
