public with sharing class RubricaIntegrationService {

    public class RubricaIntegrationException extends Exception {}

    private static final String NAMED_CREDENTIAL = 'callout:Rubrica';

    public static RubricaIntegrationController.ResultadoEnvio enviarParaAssinatura(Id contratoId) {
        Contrato_de_Servico__c contrato = buscarContrato(contratoId);

        if (contrato.Status_Assinatura__c == 'Assinado') {
            throw new RubricaIntegrationException('Este contrato já foi assinado. Para formalizar uma mudança nos termos, crie um Aditivo em vez de reenviar para assinatura.');
        }
        if (contrato.Signatario__c == null) {
            throw new RubricaIntegrationException('Defina o Signatário do contrato antes de enviar para assinatura.');
        }
        if (contrato.Cliente__c == null) {
            throw new RubricaIntegrationException('O contrato precisa ter um Cliente definido antes de enviar para assinatura.');
        }

        Representante_Contratada__mdt representante = buscarRepresentanteContratada(contrato.Representante_Contratada__c);
        String conteudoHtml = montarHtmlContrato(contrato, representante);

        Map<String, Object> payload = new Map<String, Object>{
            'numeroContrato' => contrato.Name,
            'conteudoHtml' => conteudoHtml,
            'contratante' => new Map<String, Object>{
                'nome' => contrato.Signatario__r.Name,
                'cargo' => contrato.Signatario__r.Title,
                'empresa' => contrato.Cliente__r.Name,
                'email' => contrato.Signatario__r.Email
            },
            'contratada' => new Map<String, Object>{
                'nome' => representante.Nome__c,
                'cargo' => representante.Cargo__c,
                'empresa' => representante.Empresa__c,
                'email' => representante.Email__c
            }
        };

        try {
            Map<String, Object> solicitacao = chamarApi('POST', '/api/solicitacoes', payload);
            String solicitacaoId = (String) solicitacao.get('id');

            chamarApi('POST', '/api/solicitacoes/' + solicitacaoId + '/confirmar', null);

            Blob pdf = baixarPdf(solicitacaoId);
            anexarArquivo(contratoId, contrato.Name, pdf);

            String urlVerificacao = buscarEndpointGateway() + '/api/verificacoes/' + solicitacaoId;
            atualizarContrato(contratoId, 'Assinado', solicitacaoId, urlVerificacao, null);
            registrarHistoricoIntegracao(
                contratoId,
                'Contrato assinado digitalmente via Rubrica (solicitação ' + solicitacaoId + '). PDF assinado anexado aos Arquivos do registro.'
            );

            RubricaIntegrationController.ResultadoEnvio resultado = new RubricaIntegrationController.ResultadoEnvio();
            resultado.sucesso = true;
            resultado.mensagem = 'Contrato assinado e anexado com sucesso.';
            resultado.linkVerificacao = urlVerificacao;
            return resultado;

        } catch (Exception e) {
            atualizarContrato(contratoId, 'Falha', null, null, e.getMessage());
            registrarHistoricoIntegracao(
                contratoId,
                'Falha ao enviar o contrato para assinatura via Rubrica: ' + e.getMessage()
            );
            throw new RubricaIntegrationException('Falha ao enviar o contrato para assinatura: ' + e.getMessage());
        }
    }

    private static void registrarHistoricoIntegracao(Id contratoId, String descricao) {
        insert new Historico_Contratual__c(
            Contrato__c = contratoId,
            Tipo_de_Evento__c = 'Integração',
            Descricao_do_Evento__c = descricao,
            Data_do_Evento__c = Datetime.now(),
            Usuario_Responsavel__c = UserInfo.getUserId()
        );
    }

    private static String buscarEndpointGateway() {
        List<NamedCredential> credenciais = [
            SELECT Endpoint
            FROM NamedCredential
            WHERE DeveloperName = 'Rubrica'
            LIMIT 1
        ];
        if (credenciais.isEmpty()) {
            throw new RubricaIntegrationException('Named Credential "Rubrica" não encontrada.');
        }
        return credenciais[0].Endpoint;
    }

    private static Contrato_de_Servico__c buscarContrato(Id contratoId) {
        return [
            SELECT Id, Name, Objeto_do_Contrato__c, Status__c, Valor_Mensal__c,
                   Data_de_Inicio__c, Data_de_Termino__c, Renovacao_Automatica__c,
                   Cliente__c, Cliente__r.Name,
                   Signatario__c, Signatario__r.Name, Signatario__r.Title, Signatario__r.Email,
                   Representante_Contratada__c, Status_Assinatura__c
            FROM Contrato_de_Servico__c
            WHERE Id = :contratoId
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
    }

    private static Representante_Contratada__mdt buscarRepresentanteContratada(String developerName) {
        String nome = String.isNotBlank(developerName) ? developerName : 'Padrao';

        List<Representante_Contratada__mdt> registros = [
            SELECT Nome__c, Cargo__c, Empresa__c, Email__c
            FROM Representante_Contratada__mdt
            WHERE DeveloperName = :nome
            LIMIT 1
        ];
        if (registros.isEmpty()) {
            throw new RubricaIntegrationException('Configure o Custom Metadata "Representante_Contratada.' + nome + '" antes de enviar este contrato para assinatura.');
        }
        return registros[0];
    }

    private static String montarHtmlContrato(Contrato_de_Servico__c contrato, Representante_Contratada__mdt representante) {
        String objeto = (String.isNotBlank(contrato.Objeto_do_Contrato__c) ? contrato.Objeto_do_Contrato__c : 'não especificado').escapeHtml4();
        String clienteNome = contrato.Cliente__r.Name.escapeHtml4();
        String empresaContratada = representante.Empresa__c.escapeHtml4();
        String numeroContrato = contrato.Name.escapeHtml4();
        String valorFormatado = contrato.Valor_Mensal__c != null
                ? 'R$ ' + contrato.Valor_Mensal__c.setScale(2).format()
                : 'a combinar entre as partes';
        String dataInicio = contrato.Data_de_Inicio__c != null ? contrato.Data_de_Inicio__c.format() : '—';
        String dataTermino = contrato.Data_de_Termino__c != null ? contrato.Data_de_Termino__c.format() : '—';
        String renovacao = contrato.Renovacao_Automatica__c == true
                ? ', podendo ser renovado automaticamente por períodos iguais e sucessivos'
                : '';

        List<String> html = new List<String>();
        html.add('<h1>Contrato de Prestação de Serviços</h1>');
        html.add('<span class="subtitulo">INSTRUMENTO PARTICULAR Nº ' + numeroContrato + '</span>');
        html.add('<p>Pelo presente instrumento particular de prestação de serviços, as partes abaixo qualificadas, de um lado como CONTRATANTE e de outro como CONTRATADA, têm entre si justo e acertado o presente contrato, que se regerá pelas cláusulas e condições a seguir:</p>');
        html.add('<table class="partes"><tr>');
        html.add('<td><span class="rotulo">Contratante</span><span class="nome-parte">' + clienteNome + '</span></td>');
        html.add('<td><span class="rotulo">Contratada</span><span class="nome-parte">' + empresaContratada + '</span></td>');
        html.add('</tr></table>');
        html.add('<h2>Cláusula Primeira — Do Objeto</h2>');
        html.add('<p>O presente contrato tem como objeto a prestação, pela CONTRATADA à CONTRATANTE, do serviço de ' + objeto + '.</p>');
        html.add('<h2>Cláusula Segunda — Do Valor e da Forma de Pagamento</h2>');
        html.add('<p>Pela prestação dos serviços descritos na Cláusula Primeira, a CONTRATANTE pagará à CONTRATADA o valor mensal de ' + valorFormatado + '.</p>');
        html.add('<h2>Cláusula Terceira — Da Vigência e Renovação</h2>');
        html.add('<p>O presente contrato vigorará com início em ' + dataInicio + ' e término em ' + dataTermino + renovacao + '.</p>');
        html.add('<h2>Cláusula Sexta — Do Foro</h2>');
        html.add('<p>Fica eleito o foro do domicílio da CONTRATADA para dirimir quaisquer dúvidas ou controvérsias oriundas do presente contrato.</p>');
        return String.join(html, '\n');
    }

    private static String buscarTokenGateway() {
        List<Integracao_Config__mdt> configs = [
            SELECT Rubrica_Gateway_Token__c
            FROM Integracao_Config__mdt
            WHERE DeveloperName = 'Padrao'
            LIMIT 1
        ];
        if (configs.isEmpty() || String.isBlank(configs[0].Rubrica_Gateway_Token__c)) {
            throw new RubricaIntegrationException('Configure o Custom Metadata "Integracao_Config.Padrao" com o token do Rubrica Gateway.');
        }
        return configs[0].Rubrica_Gateway_Token__c;
    }

    private static Map<String, Object> chamarApi(String metodo, String caminho, Object corpo) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(NAMED_CREDENTIAL + caminho);
        req.setMethod(metodo);
        req.setTimeout(60000);
        req.setHeader('X-ContratAI-Token', buscarTokenGateway());
        if (corpo != null) {
            req.setHeader('Content-Type', 'application/json');
            req.setBody(JSON.serialize(corpo));
        }

        Http http = new Http();
        HttpResponse res = http.send(req);

        if (res.getStatusCode() < 200 || res.getStatusCode() >= 300) {
            throw new RubricaIntegrationException('Rubrica retornou status ' + res.getStatusCode() + ': ' + res.getBody());
        }
        if (String.isBlank(res.getBody())) {
            return new Map<String, Object>();
        }
        return (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
    }

    private static Blob baixarPdf(String solicitacaoId) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(NAMED_CREDENTIAL + '/api/solicitacoes/' + solicitacaoId + '/pdf');
        req.setMethod('GET');
        req.setTimeout(60000);
        req.setHeader('X-ContratAI-Token', buscarTokenGateway());

        Http http = new Http();
        HttpResponse res = http.send(req);

        if (res.getStatusCode() != 200) {
            throw new RubricaIntegrationException('Falha ao baixar o PDF assinado: status ' + res.getStatusCode());
        }
        return res.getBodyAsBlob();
    }

    private static void anexarArquivo(Id contratoId, String numeroContrato, Blob pdf) {
        ContentVersion versao = new ContentVersion(
            Title = 'Contrato Assinado - ' + numeroContrato,
            PathOnClient = numeroContrato + '.pdf',
            VersionData = pdf,
            FirstPublishLocationId = contratoId
        );
        insert versao;
    }

    private static void atualizarContrato(Id contratoId, String status, String solicitacaoId, String urlVerificacao, String erro) {
        Contrato_de_Servico__c atualizacao = new Contrato_de_Servico__c(
            Id = contratoId,
            Status_Assinatura__c = status,
            Erro_Assinatura__c = erro
        );
        if (solicitacaoId != null) {
            atualizacao.Rubrica_Solicitacao_Id__c = solicitacaoId;
            atualizacao.Data_Assinatura__c = System.now();
        }
        if (urlVerificacao != null) {
            atualizacao.Link_Verificacao__c = urlVerificacao;
        }
        update atualizacao;
    }
}
