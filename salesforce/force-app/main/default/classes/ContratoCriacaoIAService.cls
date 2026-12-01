public with sharing class ContratoCriacaoIAService {

    private static final String NOME_PROMPT = 'Criacao_Contrato_Assistida';
    private static final String MODELO_PADRAO = 'nvidia/nemotron-3.5-lightning:free';
    private static final Set<String> TIPOS_VALIDOS = new Set<String>{ 'Anual', 'Bienal', 'Corporativo' };
    private static final Integer TAMANHO_MAXIMO_OBJETO_CONTRATO = 255;

    public static List<Account> listarClientes() {
        return [
            SELECT Id, Name
            FROM Account
            WITH SECURITY_ENFORCED
            ORDER BY Name
            LIMIT 200
        ];
    }

    public static ContratoCriacaoIAController.SugestaoContrato interpretar(String descricao) {
        if (String.isBlank(descricao)) {
            throw new AuraHandledException('Descreva o contrato que deseja criar.');
        }

        List<Account> clientes = [
            SELECT Id, Name
            FROM Account
            WITH SECURITY_ENFORCED
            ORDER BY Name
            LIMIT 200
        ];

        Prompt_Configuration__c config = PromptConfigurationSelector.buscarPorNome(NOME_PROMPT);
        if (config == null) {
            throw new AuraHandledException('Registro de Prompt Configuration "' + NOME_PROMPT + '" não encontrado ou inativo.');
        }

        String promptFinal = config.Prompt__c +
            '\n\nClientes já cadastrados (nome | id):\n' + montarListaClientes(clientes) +
            '\n\nData de hoje: ' + String.valueOf(Date.today()) +
            '\n\nPedido do usuário:\n' + descricao;

        String modelo = String.isNotBlank(config.Modelo_IA__c) ? config.Modelo_IA__c : MODELO_PADRAO;

        ContratoCriacaoIAController.SugestaoContrato sugestao;
        try {
            OpenRouterService.ResultadoChamada chamada = OpenRouterService.chamar(modelo, promptFinal);
            sugestao = interpretarResposta(chamada.conteudo, clientes);
            sugestao.logId = registrarLog(config.Id, modelo, 'Sucesso', chamada, null);
        } catch (Exception e) {
            registrarLog(config.Id, modelo, 'Falha', null, e.getMessage());
            throw new AuraHandledException('Falha ao interpretar pedido com IA: ' + e.getMessage());
        }
        return sugestao;
    }

    public static Id criar(ContratoCriacaoIAController.SugestaoContrato dados) {
        if (String.isBlank(dados.objetoDoContrato)) {
            throw new AuraHandledException('Informe o Objeto do Contrato antes de criar.');
        }

        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = truncarObjetoDoContrato(dados.objetoDoContrato),
            Valor_Mensal__c = parseValorMonetario(dados.valorMensal),
            Status__c = 'Ativo',
            Renovacao_Automatica__c = dados.renovacaoAutomatica == true
        );

        if (dados.clienteId != null) {
            contrato.Cliente__c = dados.clienteId;
        }
        if (String.isNotBlank(dados.dataDeInicio)) {
            contrato.Data_de_Inicio__c = Date.valueOf(dados.dataDeInicio);
        }
        if (String.isNotBlank(dados.dataDeTermino)) {
            contrato.Data_de_Termino__c = Date.valueOf(dados.dataDeTermino);
        }

        Id recordTypeId = buscarRecordTypeId(dados.tipoContrato);
        if (recordTypeId != null) {
            contrato.RecordTypeId = recordTypeId;
        }

        insert contrato;

        if (dados.logId != null) {
            update new Log_Integracao_IA__c(Id = dados.logId, Contrato__c = contrato.Id);
        }

        return contrato.Id;
    }

    private static Decimal parseValorMonetario(String texto) {
        if (String.isBlank(texto)) {
            return null;
        }
        String normalizado = texto.trim();
        if (normalizado.contains(',') && normalizado.contains('.')) {
            // Formato BR "5.000,00": ponto é separador de milhar, vírgula é decimal.
            normalizado = normalizado.replace('.', '').replace(',', '.');
        } else if (normalizado.contains(',')) {
            // Formato BR sem milhar "5000,00": vírgula é decimal.
            normalizado = normalizado.replace(',', '.');
        }
        // Caso contrário já está no formato padrão "5000.00" enviado pelo input.
        try {
            return Decimal.valueOf(normalizado);
        } catch (Exception e) {
            return null;
        }
    }

    private static String truncarObjetoDoContrato(String texto) {
        if (String.isBlank(texto) || texto.length() <= TAMANHO_MAXIMO_OBJETO_CONTRATO) {
            return texto;
        }
        return texto.substring(0, TAMANHO_MAXIMO_OBJETO_CONTRATO - 1) + '…';
    }

    private static String montarListaClientes(List<Account> clientes) {
        if (clientes.isEmpty()) {
            return '(nenhum cliente cadastrado ainda)';
        }
        List<String> linhas = new List<String>();
        for (Account acc : clientes) {
            linhas.add(acc.Name + ' | ' + acc.Id);
        }
        return String.join(linhas, '\n');
    }

    private static ContratoCriacaoIAController.SugestaoContrato interpretarResposta(String respostaBruta, List<Account> clientes) {
        String jsonExtraido = extrairJson(respostaBruta);
        Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(jsonExtraido);

        ContratoCriacaoIAController.SugestaoContrato sugestao = new ContratoCriacaoIAController.SugestaoContrato();
        Id clienteId = idValidoNaLista((String) parsed.get('cliente_id'), clientes);
        sugestao.clienteId = clienteId;
        sugestao.clienteNome = (String) parsed.get('cliente_nome');
        sugestao.clienteEncontrado = clienteId != null;
        sugestao.objetoDoContrato = truncarObjetoDoContrato((String) parsed.get('objeto_do_contrato'));
        Decimal valorSugerido = paraDecimal(parsed.get('valor_mensal'));
        sugestao.valorMensal = valorSugerido == null ? null : String.valueOf(valorSugerido);
        sugestao.tipoContrato = normalizarTipo((String) parsed.get('tipo_contrato'));
        sugestao.renovacaoAutomatica = parsed.get('renovacao_automatica') == true;
        sugestao.dataDeInicio = (String) parsed.get('data_de_inicio');
        sugestao.dataDeTermino = (String) parsed.get('data_de_termino');
        sugestao.observacao = (String) parsed.get('observacao');
        return sugestao;
    }

    private static Id idValidoNaLista(String idTexto, List<Account> clientes) {
        if (String.isBlank(idTexto)) {
            return null;
        }
        try {
            Id candidato = Id.valueOf(idTexto.trim());
            for (Account acc : clientes) {
                if (acc.Id == candidato) {
                    return candidato;
                }
            }
        } catch (Exception e) {
            // Id invalido ou mal formatado devolvido pela IA; ignora e segue sem cliente
        }
        return null;
    }

    private static Decimal paraDecimal(Object valor) {
        if (valor == null) {
            return null;
        }
        try {
            return Decimal.valueOf(String.valueOf(valor));
        } catch (Exception e) {
            return null;
        }
    }

    private static String normalizarTipo(String tipo) {
        if (String.isBlank(tipo)) {
            return null;
        }
        String candidato = tipo.trim();
        for (String valido : TIPOS_VALIDOS) {
            if (valido.equalsIgnoreCase(candidato)) {
                return valido;
            }
        }
        return null;
    }

    private static Id buscarRecordTypeId(String tipo) {
        if (String.isBlank(tipo)) {
            return null;
        }
        Map<String, Schema.RecordTypeInfo> infos =
            Contrato_de_Servico__c.SObjectType.getDescribe().getRecordTypeInfosByName();
        if (infos.containsKey(tipo)) {
            return infos.get(tipo).getRecordTypeId();
        }
        return null;
    }

    private static String extrairJson(String texto) {
        Integer inicio = texto.indexOf('{');
        Integer fim = texto.lastIndexOf('}');
        if (inicio == -1 || fim == -1 || fim < inicio) {
            throw new AuraHandledException('Resposta da IA não contém um JSON válido.');
        }
        return texto.substring(inicio, fim + 1);
    }

    private static Id registrarLog(
        Id promptConfigId,
        String modelo,
        String status,
        OpenRouterService.ResultadoChamada chamada,
        String mensagemErro
    ) {
        Log_Integracao_IA__c log = new Log_Integracao_IA__c(
            Prompt_Utilizado__c = promptConfigId,
            Modelo_IA__c = modelo,
            Origem__c = 'Manual (Botão)',
            Status__c = status,
            Mensagem_de_Erro__c = mensagemErro
        );
        if (chamada != null) {
            log.Duracao_ms__c = chamada.duracaoMs;
            log.Tokens_Prompt__c = chamada.tokensPrompt;
            log.Tokens_Resposta__c = chamada.tokensResposta;
            log.Tokens_Total__c = chamada.tokensTotal;
            log.Resposta_Bruta__c = chamada.conteudo;
        }
        insert log;
        return log.Id;
    }
}
