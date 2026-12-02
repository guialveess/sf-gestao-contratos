public with sharing class OpenRouterService {

    public class OpenRouterException extends Exception {}

    public class ResultadoChamada {
        public String conteudo;
        public Integer tokensPrompt;
        public Integer tokensResposta;
        public Integer tokensTotal;
        public Integer duracaoMs;
    }

    private static final String NAMED_CREDENTIAL_PATH = 'callout:OpenRouter/api/v1/chat/completions';

    public static ResultadoChamada chamar(String modelo, String prompt) {
        Long inicio = System.currentTimeMillis();

        HttpRequest req = new HttpRequest();
        req.setEndpoint(NAMED_CREDENTIAL_PATH);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setTimeout(60000);

        Map<String, Object> corpo = new Map<String, Object>{
            'model' => modelo,
            'messages' => new List<Object>{
                new Map<String, Object>{
                    'role' => 'user',
                    'content' => prompt
                }
            }
        };
        req.setBody(JSON.serialize(corpo));

        Http http = new Http();
        HttpResponse res = http.send(req);

        Integer duracaoMs = Integer.valueOf(System.currentTimeMillis() - inicio);

        if (res.getStatusCode() != 200) {
            throw new OpenRouterException(
                'OpenRouter retornou status ' + res.getStatusCode() + ': ' + res.getBody()
            );
        }

        Map<String, Object> respostaMap = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
        List<Object> choices = (List<Object>) respostaMap.get('choices');
        if (choices == null || choices.isEmpty()) {
            throw new OpenRouterException('Resposta da IA sem "choices": ' + res.getBody());
        }
        Map<String, Object> primeiraEscolha = (Map<String, Object>) choices[0];
        Map<String, Object> mensagem = (Map<String, Object>) primeiraEscolha.get('message');

        ResultadoChamada resultado = new ResultadoChamada();
        resultado.conteudo = (String) mensagem.get('content');
        resultado.duracaoMs = duracaoMs;

        Map<String, Object> uso = (Map<String, Object>) respostaMap.get('usage');
        if (uso != null) {
            resultado.tokensPrompt = extrairInteiro(uso.get('prompt_tokens'));
            resultado.tokensResposta = extrairInteiro(uso.get('completion_tokens'));
            resultado.tokensTotal = extrairInteiro(uso.get('total_tokens'));
        }

        return resultado;
    }

    public static String extractJsonObject(String text) {
        Integer start = text == null ? -1 : text.indexOf('{');
        Integer finish = text == null ? -1 : text.lastIndexOf('}');
        if (start == -1 || finish < start) {
            throw new OpenRouterException('Resposta da IA não contém um JSON válido.');
        }
        return text.substring(start, finish + 1);
    }

    private static Integer extrairInteiro(Object valor) {
        if (valor == null) {
            return null;
        }
        return Integer.valueOf((Decimal) valor);
    }
}
