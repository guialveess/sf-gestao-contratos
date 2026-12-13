# ContratAI — Gestão de Contratos e Renovações

> "Cada contrato, no prazo certo."

Projeto da Residência em Software & IA (CESAR + Capgemini + Porto Digital). Tema do grupo: **Gestão de Contratos e Renovações**. Este repositório é o entregável oficial de código-fonte e integrações de IA da **Entrega Final**.

![Logo ContratAI](docs/assets/logo-contratai.png)

## O que é

O **ContratAI** é um app Salesforce para controlar contratos de serviço, aditivos, reajustes e renovações — e usar IA de verdade (não só como ferramenta de desenvolvimento, mas embutida no produto) para reduzir o trabalho manual de quem gerencia esses contratos: analisar risco de não-renovação, criar contratos a partir de uma descrição em linguagem natural e manter um histórico auditável de tudo isso.

![Tela do Contrato com o Assistente de Renovação (IA)](docs/assets/screenshots/contrato-assistente-ia.png)

![Lista de Contratos](docs/assets/screenshots/lista-todos-os-contratos.png)

![Dashboard ContratAI - Visão Geral](docs/assets/screenshots/dashboard-visao-geral.png)

## Onde a IA entra (MVP "AI-Powered")

Integração real com LLM, chamada diretamente do Apex via Named Credential — sem chave de API em nenhum arquivo do repositório (ver [Configuração](#configuração-chaves-de-api-e-variáveis-de-ambiente)). O provedor é configurável por prompt, sem deploy, pelo campo **Provedor de IA** do `Prompt_Configuration__c`: [OpenAI](https://platform.openai.com/) (modelo em uso: `gpt-4.1-mini`) ou [OpenRouter](https://openrouter.ai/) (ex.: `nvidia/nemotron-3.5-lightning:free`, gratuito).

| Funcionalidade | O que faz | Onde está |
|---|---|---|
| **Análise de Risco de Renovação** | A IA lê os dados do contrato (status, valor, datas, aditivos) e classifica o risco de não-renovação (Baixo/Médio/Alto) com uma recomendação textual. Roda automaticamente quando o contrato muda para "Em Renovação" e também sob demanda, pelo botão "Analisar com IA". | `ContractRiskAnalysisService.cls`, `lwc/contratoAiAssistant` |
| **Criar Contrato com IA** | O usuário descreve o contrato em linguagem natural ("preciso de um contrato anual de licença Office para a TechNova, R$ 2.500/mês"); a IA identifica o cliente (comparando com a lista real de contas; se ela devolver só parte do nome, como "olinda", o Apex associa ao cadastro quando há um único candidato), sugere objeto, valor, tipo e datas — tudo revisável e editável por um humano antes de gravar. | `AIContractCreationController/Service.cls`, `lwc/criarContratoComIA` |
| **Histórico Contratual com rastro de IA** | Toda mudança relevante do contrato (status, valor, data de término) e toda análise de IA gera um registro de auditoria automático, com antes/depois. Eventos gerados pela IA aparecem destacados na timeline com o ícone de robô. | `ServiceContractTriggerHandler.cls`, `lwc/historicoContratualTimeline` |
| **Segurança por perfil (estilo IAM)** | Um Permission Set restrito ("Assistente") dá acesso completo aos contratos, às duas funcionalidades de IA acima e à assinatura digital, mas **nega explicitamente** leitura de `Prompt_Configuration__c` e `Log_Integracao_IA__c` e qualquer exclusão de registros — validado por teste automatizado, não só escondido na UI. | `ContratAI_Assistente.permissionset-meta.xml`, `AssistantPermissionSetTest.cls` |

### Conta de demonstração (acesso restrito)

Pra quem quiser testar o app na prática, sem precisar de acesso de administrador, deixamos um login pronto com o Permission Set "Assistente" (menor privilégio, descrito na linha acima):

- **URL da org**: https://orgfarm-fe59a2912e-dev-ed.develop.my.salesforce.com
- **Usuário**: `assistente2.contratai@sf-gestao-contratos.com`
- **Senha**: `643!=tOnCRF{9Ii&ZRl~+87X`

Essa conta consegue usar normalmente a criação/análise de contrato com IA e a assinatura digital, mas não tem acesso ao Setup, não vê `Prompt_Configuration__c`/`Log_Integracao_IA__c` e não consegue excluir nenhum registro — é intencional, pra servir também como demonstração viva do princípio de menor privilégio.

![Histórico Contratual com eventos de IA e de Integração](docs/assets/screenshots/historico-contratual-timeline.png)

Arquitetura das integrações (Salesforce → OpenRouter para IA; Salesforce → Cloudflare Worker → Rubrica para assinatura digital):

![Arquitetura das integrações](docs/assets/screenshots/architecture-overview.png)

Gateway `rubrica-gateway` em produção no Cloudflare Workers, com os KV namespaces de rate limit e auditoria e a fila de auditoria assíncrona:

![Gateway no Cloudflare Workers](docs/assets/screenshots/cloudflare-gateway.png)

PDF do contrato gerado e assinado digitalmente de ponta a ponta (hash SHA-256 + assinatura RSA, via o serviço Rubrica + gateway Cloudflare Worker):

![Contrato assinado digitalmente, gerado pelo serviço Rubrica](docs/assets/screenshots/contrato-assinado-pdf.png)

Os prompts usados em produção ficam versionados **dentro da própria org**, no objeto `Prompt_Configuration__c` (não hardcoded no Apex), o que permite trocar/ajustar um prompt sem novo deploy e manter rastreabilidade de quem alterou o quê (Field History Tracking habilitado nesse objeto). O texto completo de cada prompt, a arquitetura da integração e os guard-rails de validação da resposta da IA estão documentados em [docs/08-integracao-ia-e-engenharia-de-prompt.md](docs/08-integracao-ia-e-engenharia-de-prompt.md).

## Como a IA foi usada para construir o projeto

Além de estar embutida no produto, IA (Claude/Claude Code) foi usada como par de desenvolvimento durante todo o projeto:

- **Geração e revisão de metadados Salesforce**: scaffolding de objetos customizados, campos, Record Types, Permission Sets e Layouts a partir de descrições do que cada objeto deveria fazer, com ajuste manual nos XMLs gerados.
- **Componentes Lightning (LWC + Apex)**: os três componentes de IA (`contratoAiAssistant`, `criarContratoComIA`, `historicoContratualTimeline`) e seus controllers/services foram desenhados, implementados e depurados com apoio de IA — incluindo a correção de bugs reais encontrados em teste manual (ex.: um bug onde o formulário de criação de contrato perdia os dados do cliente por usar `event.target.value` em vez de `event.detail.value` nos componentes `lightning-combobox`/`lightning-input`).
- **Testes Apex**: geração dos primeiros rascunhos de `@isTest`, incluindo os mocks de `HttpCalloutMock` para simular respostas da OpenRouter sem depender de um callout real durante o teste.
- **Modelagem de segurança**: o desenho do Permission Set "Assistente" (menor privilégio) foi discutido e implementado com apoio de IA, inspirado em política de least-privilege (estilo AWS IAM), e depois validado com teste automatizado (`System.runAs`).

Ou seja, a IA ajudou tanto *a construir* o ContratAI quanto *dentro* do ContratAI — e essa distinção é intencional, para deixar claro nos dois níveis como ferramentas de IA foram aplicadas.

## Exemplos de prompts que falharam (e como foram ajustados)

1. **Cliente/valor ausentes só eram parcialmente sinalizados.** Na primeira versão do prompt de "Criar Contrato com IA", pedir um contrato sem informar o cliente fazia a IA preencher o resto normalmente e mencionar a ausência do cliente só de forma solta no texto — o operador só percebia o problema depois de tentar salvar. Ajuste: o prompt passou a exigir que **todas** as informações faltantes sejam listadas juntas em um campo de observação dedicado, exibido na tela antes de qualquer gravação, com cada pendência numa badge separada (componente `aiSuggestionNotes`).
2. **Contrato sazonal forçado em Record Type anual.** Ao pedir um "contrato temporário de 3 meses para cobertura de evento", a IA sugeriu Tipo de Contrato "Anual" (único valor que "parecia" mais próximo) e uma data de término de 12 meses, por não ter um Record Type que representasse contratos de curta duração. Ajuste: o prompt passou a instruir a IA a calcular uma data de término realista com base no que foi pedido (não forçar 12 meses) e a sinalizar explicitamente essa limitação do modelo de dados atual na observação exibida ao usuário, em vez de simplesmente inventar um valor. Depois, a limitação foi resolvida na origem: o Contrato de Serviço ganhou o Record Type **Temporário**, para prazos definidos menores que 12 meses, e o prompt passou a usá-lo.

Essa validação foi feita manualmente, comparando a saída da IA com o que um humano preencheria no mesmo cenário, antes de qualquer gravação em definitivo (o fluxo sempre exige revisão humana antes de persistir o registro).

## Custo e observabilidade

Toda chamada à IA (sucesso ou falha) é logada em `Log_Integracao_IA__c`, com modelo usado, origem (automática/manual), duração e tokens consumidos — dado real coletado durante o desenvolvimento:

| | Modelo gratuito (`nemotron-3.5-lightning:free`) | `gpt-4.1-mini` |
|---|---|---|
| Chamadas bem-sucedidas | 24 | 17 |
| Duração média | 25,0 s | 2,8 s |
| Tokens médios por chamada | 3.848 | 974 |
| Tokens de resposta | ~3.200 (raciocínio antes de responder) | ~100 |

Medição real a partir desses logs: com o modelo gratuito da OpenRouter (`nvidia/nemotron-3.5-lightning:free`), a análise de risco levava em média **15,9 s** e a criação de contrato **43,3 s** (chegando a 1min41). Com a OpenAI (`gpt-4.1-mini`), as mesmas operações ficaram entre **1,3 s e 3,6 s** (com um pico isolado de 6,4 s). O `gpt-4o-mini` foi um pouco mais rápido, mas ignorava regras do prompt (prazos e datas pedidos) e copiava o exemplo de observação, então ficamos com o `gpt-4.1-mini`. O modelo gratuito continua disponível pelo campo Provedor de IA, e o objeto já está pronto para medir custo real do modelo pago: bastaria aplicar o preço por token do modelo escolhido sobre o volume de tokens já registrado para estimar o custo mensal em escala de produção, e comparar com o ganho de tempo da equipe comercial ao não precisar analisar cada contrato manualmente.

## Limites e qualidade

- A IA nunca grava nada sozinha sem passar por uma camada de validação de dados (ex.: `cliente_id` sugerido é sempre validado contra a lista real de contas antes de aceitar) e, na criação de contrato, sempre exige revisão humana explícita antes do insert.
- Respostas fora do formato esperado (JSON malformado, campos fora dos valores de picklist válidos) são tratadas de forma defensiva — o sistema prefere sinalizar "não entendi" a inventar um valor.
- Falhas de chamada (erro de rede, status HTTP diferente de 200) são sempre logadas com a mensagem de erro, nunca mascaradas silenciosamente.

## Estrutura do repositório

```
sf-gestao-contratos/
├── docs/                                 # documentação do projeto
│   ├── 00-requisitos-obrigatorios.md
│   ├── 01-tema-e-objetivo.md
│   ├── 02-marca.md
│   ├── 03-modelo-de-dados.md
│   ├── 05-prompts-mentor.md
│   ├── 06-diagrama-modelo-dados.md
│   ├── 07-dashboard-e-relatorios.md
│   ├── final-ship/                       # rubrica oficial da Entrega Final
│   └── assets/                           # logo e screenshots
├── salesforce/
│   ├── sfdx-project.json
│   ├── data/                             # massa de dados de demonstração
│   └── force-app/main/default/
│       ├── objects/                      # 9 objetos customizados (negócio + suporte de IA)
│       ├── classes/
│       │   ├── controllers/              # métodos @AuraEnabled chamados pelos LWCs
│       │   ├── services/                 # regras de negócio e integrações (OpenAI/OpenRouter, Rubrica)
│       │   ├── selectors/                # consultas reutilizáveis
│       │   ├── handlers/                 # lógica do trigger de Contrato de Serviço
│       │   ├── async/                    # Batch de análise de risco
│       │   ├── utils/                    # helpers compartilhados
│       │   └── tests/                    # classes de teste
│       ├── triggers/                     # ServiceContractTrigger e AILogEventTrigger
│       ├── lwc/                          # contratoAiAssistant, criarContratoComIA, enviarContratoAssinatura, historicoContratualTimeline
│       ├── permissionsets/                # ContratAI_Access (completo) e ContratAI_Assistente (restrito)
│       ├── applications/                 # app ContratAI
│       └── tabs/, layouts/, flexipages/
```

## Configuração: chaves de API e variáveis de ambiente

**Nenhuma chave de API fica neste repositório nem em nenhum arquivo versionado.** As integrações de IA usam External Credential + Named Credential do Salesforce.

**OpenAI** (credenciais já versionadas em `externalCredentials/OpenAI` e `namedCredentials/OpenAI`): depois do deploy, falta só cadastrar a chave em **Setup → Named Credentials → External Credentials → OpenAI → Principal `OpenAIPrincipal` → Authentication Parameters → Add**, com nome `ApiKey` e o valor da chave. O acesso ao principal já vem nos Permission Sets `ContratAI_Access` e `ContratAI_Assistente`.

**OpenRouter** (configurada apenas pela UI de Setup):

1. **Setup → Named Credentials → External Credentials → New** → protocolo "Custom", nome `OpenRouter`.
2. Em **Principals**, crie um Principal e adicione um **Authentication Parameter** (nome livre, ex. `ApiKey`) com o valor sendo a sua chave da OpenRouter (gerada em [openrouter.ai](https://openrouter.ai) após criar conta) — esse valor nunca aparece em texto depois de salvo.
3. Em **Named Credentials → New**, aponte para o External Credential `OpenRouter`, URL `https://openrouter.ai`, desmarque "Generate Authorization Header" e marque "Allow Formulas in HTTP Header".
4. Adicione um **Custom Header** com fórmula `{!'Bearer ' & $Credential.OpenRouter.ApiKey}` (ajuste `ApiKey` para o nome do parâmetro que você criou).
5. Dê acesso ao Principal pelo Permission Set `ContratAI_Access` (campo `externalCredentialPrincipalAccesses`, já versionado no metadado — só falta atribuir o Permission Set ao usuário).

## Como recriar o ambiente

```bash
# autenticar numa org (Developer Edition ou scratch org)
sf org login web --alias sf-gestao-contratos

# implantar todos os metadados
sf project deploy start --source-dir salesforce/force-app --target-org sf-gestao-contratos

# atribuir os Permission Sets ao usuário
sf org assign permset --name ContratAI_Access --target-org sf-gestao-contratos

# rodar os testes Apex
sf apex run test --test-level RunLocalTests --target-org sf-gestao-contratos --result-format human
```

Depois disso, configure a Named Credential (passo anterior) e importe os dados de demonstração em `salesforce/data/` (ver [salesforce/data/README.md](salesforce/data/README.md)).

## Testes automatizados

| Classe de teste | Cobre |
|---|---|
| `ContractRiskAnalysisServiceTest` | Análise de IA com sucesso, risco repetido (ainda assim gera histórico), falha de callout e controller do botão "Analisar com IA" |
| `AIContractCreationServiceTest` | Criação de contrato com IA, truncamento do objeto, valor em formato pt-BR, tipo Temporário e mensagens de erro que chegam ao LWC |
| `AssistantPermissionSetTest` | Perfil restrito acessa Contratos mas **não** acessa Prompt Configuration nem Log de IA, não consegue excluir, e ainda assim consegue usar a criação de contrato com IA e a assinatura digital |
| `ServiceContractTriggerHandlerTest` | Geração automática de Histórico Contratual em criação, mudança de status, valor, data e cancelamento |
| `ContractRiskAnalysisBatchTest` | Análise de risco automática em lote (uma transação por contrato), inclusive quando a IA falha |
| `RubricaIntegrationServiceTest` | Assinatura digital com sucesso, validações (signatário, contrato já assinado) e falha da API registrada no contrato e no histórico |
| `AICompletionServiceTest` | Roteamento da chamada de IA para o provedor configurado (OpenAI ou OpenRouter) |
| `AIIntegrationLoggerTest` | Log de falha de IA sobrevive ao rollback da transação (via Platform Event) |
| `ServiceContractValidationRulesTest` | Regra de validação de datas do contrato |
| `ContractHistoryControllerTest` | Leitura ordenada do histórico de um contrato |

51 testes, cobertura de 92% nas classes Apex.

Residência em Software & IA — CESAR + Capgemini + Porto Digital, 2026.2.

## Equipe

- Guilherme Alves de Souza — gas6@cesar.school
- Luan Arruda Santos — las9@cesar.school
- Hilton Resende Montes Neto — hrmn@cesar.school
- Ademir Pedro da Silva Filho — apsf@cesar.school
- Luiz Mario Moreira Dias de Oliveira — lmmdo@cesar.school
- João Vitor de Medeiros Castro Ferreira — jvmcf@cesar.school
- João Antonio Bezerra Ferreira de Medeiros — jabfm@cesar.school

## Documentação complementar

- [docs/01-tema-e-objetivo.md](docs/01-tema-e-objetivo.md) — tema e objetos do grupo
- [docs/02-marca.md](docs/02-marca.md) — marca e identidade visual
- [docs/03-modelo-de-dados.md](docs/03-modelo-de-dados.md) — campos de cada objeto
- [docs/06-diagrama-modelo-dados.md](docs/06-diagrama-modelo-dados.md) — diagrama ER
- [docs/08-integracao-ia-e-engenharia-de-prompt.md](docs/08-integracao-ia-e-engenharia-de-prompt.md) — arquitetura de IA, prompts completos e guard-rails
- [docs/07-dashboard-e-relatorios.md](docs/07-dashboard-e-relatorios.md) — reports e dashboard
- [docs/final-ship/](docs/final-ship/) — rubrica oficial da Entrega Final
