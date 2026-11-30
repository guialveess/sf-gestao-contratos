# Dashboard e Relatórios

> Atende ao feedback pós-apresentação de adicionar indicadores visuais (charts), e também avança o requisito obrigatório de Dashboard Executivo/Operacional.

## Reports criados (via API, já na org)

| Report | Agrupado por | Mostra |
|---|---|---|
| **ContratAI - Contratos por Status** | Status__c | Valor Mensal e Data de Término de cada contrato |
| **ContratAI - Contratos por Tipo** | Record Type (Anual/Bienal/Corporativo) | Status e Valor Mensal de cada contrato |
| **ContratAI - Receita Recorrente** | Cliente__c | Soma do Valor Mensal dos contratos Ativos (R$ 31.000,00 / 6 contratos no momento da criação) |
| **ContratAI - Proximos do Vencimento** | — (lista tabular) | Contratos Ativos com Dias para Vencimento ≤ 30 |
| **ContratAI - Status de Assinatura** | Status_Assinatura__c | Quantos contratos estão Assinados / Pendentes / Falha via Rubrica |

Todos os cinco reports foram criados diretamente via **API REST de Analytics do Salesforce** (`/services/data/v62.0/analytics/reports`), em vez de montados na tela — mesmo princípio de todo o resto do projeto (configuração registrada via comando, não clique avulso). Ficam na pasta pessoal de relatórios do usuário que os criou (a API não aceita `folderId` de uma pasta de Dashboard para salvar um Report — são tipos de pasta diferentes no Salesforce); qualquer usuário com acesso de leitura ao relatório consegue usá-lo para montar o Dashboard normalmente.

## Dashboard — passo a passo para montar (manual, poucos minutos)

A criação de Dashboard via API tem um formato de JSON mais complexo e não documentado de forma acessível publicamente; o caminho mais confiável é montar pela interface, usando os reports que já existem:

1. **App Launcher → "Dashboards"** → **Novo Dashboard**
2. Nome: **"ContratAI - Visão Geral"**, pasta: **ContratAI Dashboards**
3. **+ Componente** → report **"ContratAI - Contratos por Status"** → gráfico tipo **Rosca (Donut)**
4. **+ Componente** → report **"ContratAI - Contratos por Tipo"** → gráfico tipo **Coluna (Vertical Column)**
5. **+ Componente** → report **"ContratAI - Receita Recorrente"** → gráfico tipo **Coluna (Vertical Column)** ou **Métrica** (mostrando o total)
6. **+ Componente** → report **"ContratAI - Proximos do Vencimento"** → **Tabela**
7. **+ Componente** → report **"ContratAI - Status de Assinatura"** → gráfico tipo **Rosca (Donut)**
8. Salvar

## Pendências

- [ ] Dashboard "ContratAI - Visão Geral" montado na UI (passo a passo acima)
