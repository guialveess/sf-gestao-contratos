public with sharing class ContratoCriacaoIAService {

    public class ContractCreationException extends Exception {}

    private static final String NOME_PROMPT = 'Criacao_Contrato_Assistida';
    private static final String MODELO_PADRAO = 'nvidia/nemotron-3.5-lightning:free';
    private static final Set<String> TIPOS_VALIDOS = new Set<String>{ 'Anual', 'Bienal', 'Corporativo' };
    private static final Integer TAMANHO_MAXIMO_OBJETO_CONTRATO = 255;
    private static final String STATUS_ACTIVE = 'Ativo';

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
            throw new ContractCreationException('Descreva o contrato que deseja criar.');
        }

        List<Account> clientes = listarClientes();
        Prompt_Configuration__c config = PromptConfigurationSelector.buscarPorNome(NOME_PROMPT);
        if (config == null) {
            throw new ContractCreationException('Registro de Prompt Configuration "' + NOME_PROMPT + '" não encontrado ou inativo.');
        }

        String promptFinal = config.Prompt__c +
            '\n\nClientes já cadastrados (nome | id):\n' + montarListaClientes(clientes) +
            '\n\nData de hoje: ' + String.valueOf(Date.today()) +
            '\n\nPedido do usuário:\n' + descricao;

        String modelo = String.isNotBlank(config.Modelo_IA__c) ? config.Modelo_IA__c : MODELO_PADRAO;

        try {
            OpenRouterService.ResultadoChamada chamada = OpenRouterService.chamar(modelo, promptFinal);
            ContratoCriacaoIAController.SugestaoContrato sugestao = interpretarResposta(chamada.conteudo, clientes);
            sugestao.logId = AIIntegrationLogger.logSuccess(null, config.Id, modelo, AIIntegrationLogger.ORIGIN_MANUAL, chamada);
            return sugestao;
        } catch (Exception e) {
            AIIntegrationLogger.logFailure(null, config.Id, modelo, AIIntegrationLogger.ORIGIN_MANUAL, e.getMessage());
            throw new ContractCreationException('Falha ao interpretar pedido com IA: ' + e.getMessage());
        }
    }

    public static Id criar(ContratoCriacaoIAController.SugestaoContrato dados) {
        if (String.isBlank(dados.objetoDoContrato)) {
            throw new ContractCreationException('Informe o Objeto do Contrato antes de criar.');
        }

        Contrato_de_Servico__c contrato = new Contrato_de_Servico__c(
            Objeto_do_Contrato__c = truncarObjetoDoContrato(dados.objetoDoContrato),
            Valor_Mensal__c = parseValorMonetario(dados.valorMensal),
            Status__c = STATUS_ACTIVE,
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
            normalizado = normalizado.replace('.', '').replace(',', '.');
        } else if (normalizado.contains(',')) {
            normalizado = normalizado.replace(',', '.');
        }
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
        String jsonExtraido = OpenRouterService.extractJsonObject(respostaBruta);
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
        } catch (StringException e) {
            return null;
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
            Contrato_de_Servico__c.SObjectType.getDescribe().getRecordTypeInfosByDeveloperName();
        if (infos.containsKey(tipo)) {
            return infos.get(tipo).getRecordTypeId();
        }
        return null;
    }
}
