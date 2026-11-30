public with sharing class ContratoCriacaoIAController {

    public class SugestaoContrato {
        @AuraEnabled public Id logId;
        @AuraEnabled public Id clienteId;
        @AuraEnabled public String clienteNome;
        @AuraEnabled public Boolean clienteEncontrado;
        @AuraEnabled public String objetoDoContrato;
        @AuraEnabled public Decimal valorMensal;
        @AuraEnabled public String tipoContrato;
        @AuraEnabled public Boolean renovacaoAutomatica;
        @AuraEnabled public String dataDeInicio;
        @AuraEnabled public String dataDeTermino;
        @AuraEnabled public String observacao;
    }

    @AuraEnabled
    public static SugestaoContrato interpretarPedido(String descricao) {
        try {
            return ContratoCriacaoIAService.interpretar(descricao);
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<Account> listarClientesDisponiveis() {
        try {
            return ContratoCriacaoIAService.listarClientes();
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled
    public static Id criarContrato(SugestaoContrato dados) {
        try {
            return ContratoCriacaoIAService.criar(dados);
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }
}
