public with sharing class RubricaIntegrationService {

    public class SignatureResult {
        @AuraEnabled public Boolean success;
        @AuraEnabled public String message;
        @AuraEnabled public String verificationUrl;
    }

    public class RubricaIntegrationException extends Exception {}

    private static final String NAMED_CREDENTIAL = 'callout:Rubrica';
    private static final String NAMED_CREDENTIAL_NAME = 'Rubrica';
    private static final String DEFAULT_METADATA_RECORD = 'Padrao';
    private static final String GATEWAY_TOKEN_HEADER = 'X-ContratAI-Token';
    private static final Integer REQUEST_TIMEOUT_MS = 60000;
    private static final String STATUS_SIGNED = 'Assinado';
    private static final String STATUS_FAILED = 'Falha';
    private static final String EVENT_TYPE_INTEGRATION = 'Integração';

    private static String gatewayToken;

    public static RubricaIntegrationService.SignatureResult sendForSignature(Id contractId) {
        Contrato_de_Servico__c contract = findContract(contractId);

        if (contract.Status_Assinatura__c == STATUS_SIGNED) {
            throw new RubricaIntegrationException('Este contrato já foi assinado. Para formalizar uma mudança nos termos, crie um Aditivo em vez de reenviar para assinatura.');
        }
        if (contract.Signatario__c == null) {
            throw new RubricaIntegrationException('Defina o Signatário do contrato antes de enviar para assinatura.');
        }
        if (contract.Cliente__c == null) {
            throw new RubricaIntegrationException('O contrato precisa ter um Cliente definido antes de enviar para assinatura.');
        }

        Representante_Contratada__mdt representative = findContractorRepresentative(contract.Representante_Contratada__c);
        String htmlContent = buildContractHtml(contract, representative);

        Map<String, Object> payload = new Map<String, Object>{
            'numeroContrato' => contract.Name,
            'conteudoHtml' => htmlContent,
            'contratante' => new Map<String, Object>{
                'nome' => contract.Signatario__r.Name,
                'cargo' => contract.Signatario__r.Title,
                'empresa' => contract.Cliente__r.Name,
                'email' => contract.Signatario__r.Email
            },
            'contratada' => new Map<String, Object>{
                'nome' => representative.Nome__c,
                'cargo' => representative.Cargo__c,
                'empresa' => representative.Empresa__c,
                'email' => representative.Email__c
            }
        };

        Savepoint beforeSaving;
        try {
            Map<String, Object> signatureRequest = callApi('POST', '/api/solicitacoes', payload);
            String signatureRequestId = (String) signatureRequest.get('id');
            callApi('POST', '/api/solicitacoes/' + signatureRequestId + '/confirmar', null);
            Blob pdf = downloadPdf(signatureRequestId);
            String verificationUrl = getGatewayEndpoint() + '/api/verificacoes/' + signatureRequestId;

            beforeSaving = Database.setSavepoint();
            attachFile(contractId, contract.Name, pdf);
            updateContract(contractId, STATUS_SIGNED, signatureRequestId, verificationUrl, null);
            logIntegrationHistory(
                contractId,
                'Contrato assinado digitalmente via Rubrica (solicitação ' + signatureRequestId + '). PDF assinado anexado aos Arquivos do registro.'
            );
            return buildResult(true, 'Contrato assinado e anexado com sucesso.', verificationUrl);

        } catch (Exception e) {
            if (beforeSaving != null) {
                Database.rollback(beforeSaving);
            }
            updateContract(contractId, STATUS_FAILED, null, null, e.getMessage());
            logIntegrationHistory(
                contractId,
                'Falha ao enviar o contrato para assinatura via Rubrica: ' + e.getMessage()
            );
            return buildResult(false, 'Falha ao enviar o contrato para assinatura: ' + e.getMessage(), null);
        }
    }

    private static RubricaIntegrationService.SignatureResult buildResult(Boolean success, String message, String verificationUrl) {
        RubricaIntegrationService.SignatureResult result = new RubricaIntegrationService.SignatureResult();
        result.success = success;
        result.message = message;
        result.verificationUrl = verificationUrl;
        return result;
    }

    private static void logIntegrationHistory(Id contractId, String description) {
        insert new Historico_Contratual__c(
            Contrato__c = contractId,
            Tipo_de_Evento__c = EVENT_TYPE_INTEGRATION,
            Descricao_do_Evento__c = description,
            Data_do_Evento__c = Datetime.now(),
            Usuario_Responsavel__c = UserInfo.getUserId()
        );
    }

    private static String getGatewayEndpoint() {
        List<NamedCredential> credentials = [
            SELECT Endpoint
            FROM NamedCredential
            WHERE DeveloperName = :NAMED_CREDENTIAL_NAME
            LIMIT 1
        ];
        if (credentials.isEmpty()) {
            throw new RubricaIntegrationException('Named Credential "Rubrica" não encontrada.');
        }
        return credentials[0].Endpoint;
    }

    private static Contrato_de_Servico__c findContract(Id contractId) {
        return [
            SELECT Id, Name, Objeto_do_Contrato__c, Status__c, Valor_Mensal__c,
                   Data_de_Inicio__c, Data_de_Termino__c, Renovacao_Automatica__c,
                   Cliente__c, Cliente__r.Name,
                   Signatario__c, Signatario__r.Name, Signatario__r.Title, Signatario__r.Email,
                   Representante_Contratada__c, Status_Assinatura__c
            FROM Contrato_de_Servico__c
            WHERE Id = :contractId
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
    }

    private static Representante_Contratada__mdt findContractorRepresentative(String developerName) {
        String recordName = String.isNotBlank(developerName) ? developerName : DEFAULT_METADATA_RECORD;

        List<Representante_Contratada__mdt> records = [
            SELECT Nome__c, Cargo__c, Empresa__c, Email__c
            FROM Representante_Contratada__mdt
            WHERE DeveloperName = :recordName
            LIMIT 1
        ];
        if (records.isEmpty()) {
            throw new RubricaIntegrationException('Configure o Custom Metadata "Representante_Contratada.' + recordName + '" antes de enviar este contrato para assinatura.');
        }
        return records[0];
    }

    private static String buildContractHtml(Contrato_de_Servico__c contract, Representante_Contratada__mdt representative) {
        String subjectText = (String.isNotBlank(contract.Objeto_do_Contrato__c) ? contract.Objeto_do_Contrato__c : 'não especificado').escapeHtml4();
        String customerName = contract.Cliente__r.Name.escapeHtml4();
        String contractorCompany = representative.Empresa__c.escapeHtml4();
        String contractNumber = contract.Name.escapeHtml4();
        String formattedValue = contract.Valor_Mensal__c != null
                ? 'R$ ' + contract.Valor_Mensal__c.setScale(2).format()
                : 'a combinar entre as partes';
        String startDateText = contract.Data_de_Inicio__c != null ? contract.Data_de_Inicio__c.format() : '—';
        String endDateText = contract.Data_de_Termino__c != null ? contract.Data_de_Termino__c.format() : '—';
        String renewalClause = contract.Renovacao_Automatica__c == true
                ? ', podendo ser renovado automaticamente por períodos iguais e sucessivos'
                : '';

        List<String> html = new List<String>();
        html.add('<h1>Contrato de Prestação de Serviços</h1>');
        html.add('<span class="subtitulo">INSTRUMENTO PARTICULAR Nº ' + contractNumber + '</span>');
        html.add('<p>Pelo presente instrumento particular de prestação de serviços, as partes abaixo qualificadas, de um lado como CONTRATANTE e de outro como CONTRATADA, têm entre si justo e acertado o presente contrato, que se regerá pelas cláusulas e condições a seguir:</p>');
        html.add('<table class="partes"><tr>');
        html.add('<td><span class="rotulo">Contratante</span><span class="nome-parte">' + customerName + '</span></td>');
        html.add('<td><span class="rotulo">Contratada</span><span class="nome-parte">' + contractorCompany + '</span></td>');
        html.add('</tr></table>');
        html.add('<h2>Cláusula Primeira — Do Objeto</h2>');
        html.add('<p>O presente contrato tem como objeto a prestação, pela CONTRATADA à CONTRATANTE, do serviço de ' + subjectText + '.</p>');
        html.add('<h2>Cláusula Segunda — Do Valor e da Forma de Pagamento</h2>');
        html.add('<p>Pela prestação dos serviços descritos na Cláusula Primeira, a CONTRATANTE pagará à CONTRATADA o valor mensal de ' + formattedValue + '.</p>');
        html.add('<h2>Cláusula Terceira — Da Vigência e Renovação</h2>');
        html.add('<p>O presente contrato vigorará com início em ' + startDateText + ' e término em ' + endDateText + renewalClause + '.</p>');
        html.add('<h2>Cláusula Sexta — Do Foro</h2>');
        html.add('<p>Fica eleito o foro do domicílio da CONTRATADA para dirimir quaisquer dúvidas ou controvérsias oriundas do presente contrato.</p>');
        return String.join(html, '\n');
    }

    private static String getGatewayToken() {
        if (gatewayToken != null) {
            return gatewayToken;
        }
        List<Integracao_Config__mdt> configs = [
            SELECT Rubrica_Gateway_Token__c
            FROM Integracao_Config__mdt
            WHERE DeveloperName = :DEFAULT_METADATA_RECORD
            LIMIT 1
        ];
        if (configs.isEmpty() || String.isBlank(configs[0].Rubrica_Gateway_Token__c)) {
            throw new RubricaIntegrationException('Configure o Custom Metadata "Integracao_Config.Padrao" com o token do Rubrica Gateway.');
        }
        gatewayToken = configs[0].Rubrica_Gateway_Token__c;
        return gatewayToken;
    }

    private static HttpRequest buildRequest(String method, String path) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(NAMED_CREDENTIAL + path);
        req.setMethod(method);
        req.setTimeout(REQUEST_TIMEOUT_MS);
        req.setHeader(GATEWAY_TOKEN_HEADER, getGatewayToken());
        return req;
    }

    private static Map<String, Object> callApi(String method, String path, Object body) {
        HttpRequest req = buildRequest(method, path);
        if (body != null) {
            req.setHeader('Content-Type', 'application/json');
            req.setBody(JSON.serialize(body));
        }

        HttpResponse res = new Http().send(req);

        if (res.getStatusCode() < 200 || res.getStatusCode() >= 300) {
            throw new RubricaIntegrationException('Rubrica retornou status ' + res.getStatusCode() + ': ' + res.getBody());
        }
        if (String.isBlank(res.getBody())) {
            return new Map<String, Object>();
        }
        return (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
    }

    private static Blob downloadPdf(String signatureRequestId) {
        HttpResponse res = new Http().send(buildRequest('GET', '/api/solicitacoes/' + signatureRequestId + '/pdf'));

        if (res.getStatusCode() != 200) {
            throw new RubricaIntegrationException('Falha ao baixar o PDF assinado: status ' + res.getStatusCode());
        }
        return res.getBodyAsBlob();
    }

    private static void attachFile(Id contractId, String contractNumber, Blob pdf) {
        ContentVersion contentVersion = new ContentVersion(
            Title = 'Contrato Assinado - ' + contractNumber,
            PathOnClient = contractNumber + '.pdf',
            VersionData = pdf,
            FirstPublishLocationId = contractId
        );
        insert contentVersion;
    }

    private static void updateContract(Id contractId, String status, String signatureRequestId, String verificationUrl, String errorMessage) {
        Contrato_de_Servico__c contractUpdate = new Contrato_de_Servico__c(
            Id = contractId,
            Status_Assinatura__c = status,
            Erro_Assinatura__c = errorMessage
        );
        if (signatureRequestId != null) {
            contractUpdate.Rubrica_Solicitacao_Id__c = signatureRequestId;
            contractUpdate.Data_Assinatura__c = System.now();
        }
        if (verificationUrl != null) {
            contractUpdate.Link_Verificacao__c = verificationUrl;
        }
        update contractUpdate;
    }
}
