# Integração de IA e Engenharia de Prompt

> Atende ao item 1.2 ("Documentação de Integrações de IA e Engenharia de Prompt") e 1.4 ("Versão final do repositório de prompts com rastreabilidade de alterações") da rubrica da Entrega Final — ver [docs/final-ship/](final-ship/).

## Serviço de IA utilizado

- **Provedor**: configurável por prompt pelo campo `Provedor_IA__c` do `Prompt_Configuration__c` — [OpenAI](https://platform.openai.com/) ou [OpenRouter](https://openrouter.ai/) (gateway com diversos modelos, incluindo gratuitos). Os dois usam a mesma API no padrão `chat/completions`.
- **Modelo em uso**: `gpt-4.1-mini` (OpenAI). Durante o desenvolvimento usamos `nvidia/nemotron-3.5-lightning:free` (OpenRouter), gratuito, mas lento: média de 15,9 s na análise de risco e 43,3 s na criação de contrato. Com o `gpt-4.1-mini`, as mesmas operações ficaram entre 1,3 s e 3,6 s. Testamos também o `gpt-4o-mini`, um pouco mais rápido, mas ele ignorava prazos e datas pedidos e copiava o exemplo de observação do prompt.
- **Transporte**: Named Credential + External Credential do Salesforce (autenticação "Custom", header `Authorization: Bearer <chave>` injetado via fórmula, sem a chave aparecer em nenhum metadado ou log). Ver guia de configuração no [README](../README.md#configuração-chaves-de-api-e-variáveis-de-ambiente).
- **Camada de chamada**: `AICompletionService.cls` — classe única que monta o corpo da requisição, faz o callout (`Http`/`HttpRequest`) e extrai `choices[0].message.content` + `usage` (tokens) da resposta. Toda a lógica de negócio (os dois recursos de IA) chama essa mesma classe, nunca a API diretamente.

## Arquitetura da integração

```
Trigger / botão LWC
        │
        ▼
ContractRiskAnalysisService.cls  /  AIContractCreationService.cls
        │  busca o prompt ativo (Prompt_Configuration__c)
        │  monta o prompt final = template + contexto do registro
        ▼
AICompletionService.cls  ──callout:OpenAI ou callout:OpenRouter──▶  API chat/completions (gpt-4.1-mini)
        │
        │  resposta (JSON em texto + usage.tokens)
        ▼
Parsing defensivo + validação (ex.: cliente_id contra lista real de contas)
        │
        ├─▶ Atualiza o registro de negócio (Contrato_de_Servico__c)
        ├─▶ Historico_Contratual__c (evento "Análise de IA", sempre que a análise roda)
        └─▶ Log_Integracao_IA__c (sucesso/falha, modelo, duração, tokens)
```

## Por que os prompts ficam em `Prompt_Configuration__c` e não hardcoded no Apex

Guardar o prompt como dado (registro do Salesforce) em vez de string fixa no código permite:

1. **Trocar/ajustar um prompt sem novo deploy** — só editar o campo `Prompt__c` do registro.
2. **Rastreabilidade de alterações dentro da própria org** — o objeto tem Field History Tracking habilitado, então toda alteração do prompt fica registrada (quem mudou, quando, valor antigo/novo).
3. **Desligar um prompt sem apagá-lo** — campo `Ativo__c`; se desativado, o serviço lança erro em vez de usar uma versão desatualizada silenciosamente.

Como complemento a isso **dentro do próprio Git** (para rastreabilidade visível a quem só tem acesso ao repositório, sem login na org), os prompts atualmente em produção estão transcritos abaixo. Sempre que um prompt for ajustado na org, este arquivo deve ser atualizado no mesmo commit — o `git log` deste arquivo passa a ser o changelog dos prompts.

## Prompt 1 — Análise de Risco de Renovação

- **Registro**: `Prompt_Configuration__c` / `Analise_Renovacao_Contrato`
- **Contexto de uso**: chamado automaticamente (trigger, quando `Status__c` muda para "Em Renovação") e sob demanda (botão "Analisar com IA" no componente `contratoAiAssistant`). O prompt abaixo é concatenado com um bloco de contexto gerado em Apex (objeto, cliente, status, valor, datas, dias para vencimento, aditivos).
- **Papel do prompt**: é o *core* da funcionalidade — define o próprio critério de classificação de risco (regras de negócio embutidas no prompt, não em código Apex), para que o critério possa ser recalibrado sem deploy.

```text
Você é um assistente especializado em gestão de contratos corporativos de uma empresa de
serviços. Analise os dados do contrato informados abaixo e responda SOMENTE com um JSON
válido, sem nenhum texto antes ou depois, sem markdown, exatamente neste formato:

{"risco": "Baixo", "recomendacao": "texto curto em português explicando o motivo do risco e
a próxima ação recomendada para a equipe comercial"}

O campo "risco" deve ser exatamente um destes três valores: "Baixo", "Médio" ou "Alto".

Critérios para classificar o risco de não-renovação:
- Alto: contrato já vencido ou vencendo em menos de 15 dias sem renovação automática ativa,
  ou com 2 ou mais aditivos recentes reduzindo valor/escopo.
- Médio: vencendo entre 15 e 60 dias, ou com histórico de 1 aditivo.
- Baixo: renovação automática ativa, ou vencimento superior a 60 dias e sem aditivos recentes.

A recomendação deve ser objetiva (1 a 3 frases) e prática, sugerindo a próxima ação concreta
(ex: agendar reunião de renegociação, aplicar reajuste, apenas monitorar, etc).
```

## Prompt 2 — Criação de Contrato Assistida por IA

- **Registro**: `Prompt_Configuration__c` / `Criacao_Contrato_Assistida`
- **Contexto de uso**: chamado pelo componente `criarContratoComIA` quando o usuário descreve, em linguagem natural, o contrato que quer criar. Antes do prompt, o Apex injeta: (1) a lista de clientes cadastrados (`nome | id`), (2) a data de hoje, (3) o texto livre do usuário.
- **Papel do prompt**: age como um agente de extração + validação estruturada — ele é instruído a nunca inventar dados (valor, cliente) e a sempre sinalizar lacunas em vez de preenchê-las silenciosamente. É o prompt que mais evoluiu durante o projeto (ver exemplos de falhas no [README](../README.md#exemplos-de-prompts-que-falharam-e-como-foram-ajustados)).

```text
Você é um assistente que ajuda a criar registros de contrato de serviço a partir de uma descrição em linguagem natural escrita por um usuário comercial.

Você vai receber, nessa ordem: (1) uma lista de clientes já cadastrados no formato "nome | id", (2) a data de hoje, (3) o pedido do usuário em texto livre.

Sua tarefa: extrair as informações do pedido e responder SOMENTE com um JSON válido, sem nenhum texto antes ou depois, sem markdown, exatamente neste formato:

{"cliente_id": "...", "cliente_nome": "...", "objeto_do_contrato": "...", "valor_mensal": 0.0, "tipo_contrato": "Anual", "renovacao_automatica": false, "data_de_inicio": "AAAA-MM-DD", "data_de_termino": "AAAA-MM-DD", "observacao": "..."}

Regras:
- "cliente_id": se o pedido mencionar um cliente que corresponda (mesmo com erro de digitação ou nome parcial) a algum da lista fornecida, retorne o Id exato dele (copie o Id literalmente da lista, sem alterar nenhum caractere). Se não encontrar correspondência razoável, retorne null.
- "cliente_nome": sempre preencha com o nome do cliente mencionado no pedido, mesmo que não tenha sido encontrado na lista. Se o pedido não mencionar nenhum cliente, retorne null.
- "objeto_do_contrato": a descrição formal do que está sendo contratado, como apareceria na cláusula de objeto de um contrato: comece com letra maiúscula e com o tipo de serviço ("Prestação de serviços de...", "Licenciamento de...", "Manutenção de...", "Fornecimento de..."), use linguagem formal, corrija erros de digitação e não copie o texto do pedido literalmente. Não inclua cliente, valor nem datas, que já têm campos próprios. Até 120 caracteres; nunca ultrapasse 200, mesmo que o pedido seja muito detalhado.
- "valor_mensal": o valor mensal em reais, apenas o número, sem símbolo de moeda e sem separador de milhar. Se o pedido não especificar valor, retorne null (nunca invente um número).
- "tipo_contrato": deve ser exatamente um destes quatro valores: "Anual", "Bienal", "Corporativo" ou "Temporário". Use "Temporário" quando o pedido descrever uma necessidade com prazo definido menor que 12 meses, como uma demanda sazonal (datas festivas, picos de demanda), uma obra ou um evento. Use "Bienal" quando o prazo for de 24 meses. Se o pedido não indicar o prazo, infira pelo contexto (contratos com órgãos públicos ou de grande porte tendem a ser "Corporativo"; o padrão quando não há nenhuma pista é "Anual").
- "renovacao_automatica": true somente se o pedido mencionar explicitamente renovação automática, caso contrário false.
- "data_de_inicio": use a data de hoje informada, a menos que o pedido especifique outra data.
- "data_de_termino": calcule a partir da data de início, somando 12 meses para "Anual", 24 meses para "Bienal" e 36 meses para "Corporativo", a menos que o pedido especifique outro prazo. Para "Temporário", use o prazo do pedido; se ele estiver apenas implícito (por exemplo, uma data festiva), estime um término realista para esse período.
- "observacao": liste apenas o que exige revisão humana: um cliente que não está na lista, um valor mensal não informado, ou uma data ou prazo que o pedido não deu e você precisou estimar. Não mencione o que foi informado no pedido, nem o nome do cliente quando ele foi encontrado na lista. Use uma frase curta, começando com letra maiúscula, com as pendências separadas por ponto e vírgula. Se não houver nenhuma pendência, retorne string vazia.
```

## Validação da saída da IA (guard-rails)

Nenhuma das duas integrações confia cegamente na resposta do modelo:

- A resposta é extraída como JSON de forma defensiva (`extrairJson`/`JSON.deserializeUntyped`); se o modelo responder algo fora do formato, o erro é capturado e logado, nunca propagado como dado válido.
- `risco` é normalizado contra um conjunto fechado de valores (`Baixo`/`Médio`/`Alto`); qualquer variação não reconhecida (acentuação, maiúsculas, valor inventado) vira `null` em vez de ser aceita.
- `cliente_id` sugerido pela IA é sempre conferido contra a lista real de contas antes de ser usado — se a IA "alucinar" um Id, ele é descartado e o campo fica em branco para revisão humana.
- `tipo_contrato` é normalizado contra os três valores válidos do picklist.
- A criação do registro final sempre passa por uma tela de revisão humana antes do insert — a IA nunca grava um Contrato sozinha.
- `objeto_do_contrato` é truncado em 255 caracteres (limite real do campo no Salesforce) antes de qualquer gravação, mesmo que o prompt já peça um resumo curto — assim um texto mais longo que o esperado nunca derruba o `insert` com erro de validação de campo.

## Rastreabilidade de alterações

- **Nos prompts**: Field History Tracking habilitado em `Prompt_Configuration__c` (dentro da org) + este arquivo versionado no Git (histórico de commits = changelog dos prompts usados em produção).
- **No uso da IA**: todo callout (sucesso ou falha) gera um registro em `Log_Integracao_IA__c` com modelo, origem, duração e tokens — ver [README § Custo e observabilidade](../README.md#custo-e-observabilidade).
- **No código**: histórico normal de commits deste repositório.
