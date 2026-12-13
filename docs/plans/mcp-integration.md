# MCP no Codex e validação com o DS externo

**Estado em 13/12/2026 — implementação local validada, DS publicado.** Complementa [contexto de IA](ai-pr-context.md) e [páginas, fluxos e acessibilidade](pages-flows-a11y.md). Manter o MCP local, somente leitura e independente do SDK Flutter do aplicativo.

## Diagnóstico inicial (antes da implementação)

Na [PR de teste #1](https://github.com/pablostefan/morphix-ds-playground/pull/1), faltavam o grafo, as explicações e a acessibilidade da Base. O DS público também não conseguia resolver a action privada.

## Evidências de validação

- A [PR #2](https://github.com/pablostefan/morphix-ds-playground/pull/2) habilitou os relatórios e executou a CLI com o SDK fixado em `22bde24`. A [PR #3](https://github.com/pablostefan/morphix-ds-playground/pull/3) fixou a chave pública SSH do GitHub para evitar a consulta sujeita a HTTP 403. Ambas foram integradas após o CI. A PR #1 segue aberta para demonstração.
- No [CI da PR #1](https://github.com/pablostefan/morphix-ds-playground/actions/runs/49169254658), Base `86584edbdd2a` e Head `fc32251919f5`, os dez JSON servidos pelo Pages coincidiram com a branch de publicação. Foram 72 leituras na Base e 76 no Head. Os dois alertas do banner em escala 2 já existiam. O resumo do MCP e o relatório consumido pelo Studio indicaram zero regressões e seis mudanças de leitura. A integração seguinte (`e6e1738845ac`) mudou apenas a configuração de acesso SSH.
- Em uma sessão temporária do Codex, as seis ferramentas responderam. `morphix_dependents` encontrou `SignupFlow → _SignupFlowState → DsButton`. `morphix_explain` identificou o espaçamento de `FilledButton.styleFrom` na linha 71, confirmado no diff. O relatório de impacto e o resumo identificaram a PR correta.
- A matriz abaixo foi conferida por `morphix_component` e `morphix_get_images` no mesmo Head. O tema claro trouxe três imagens nos quatro casos comparáveis. Para `ds_notice`, houve apenas a imagem atual nos dois temas. O fluxo tem uma captura inicial e a navegação foi exercitada nos testes Flutter do DS.
- macOS ARM64, Dart standalone 3.14.3. A ativação Git foi exercitada em cache limpo. O servidor local rodou via stdio a partir de apps de teste Flutter 3.24.3 / Dart 3.5.3 e Flutter 3.50.2 / Dart 3.14.2, sem trocar os SDKs dos apps. O DS completo requer Dart ^3.11. Windows e Linux não foram executados.
- Análise Dart sem problemas, 174 testes do MCP, paridade do catálogo compilado via CLI e stdio e cinco testes Flutter do DS passaram. A leitura simulada foi validada pelos dados publicados. A interface do Studio e o VoiceOver em dispositivo não foram testados nesta etapa.
- A integração da branch `codex/mcp-integration` na main do Morphix é necessária para distribuir as mudanças pelo guia de instalação. A sessão já aberta não expôs as ferramentas após o registro global. Reabrir o Codex para carregar a configuração se necessário.

## Execução e aceite

### 1. Conectar o Codex — ambiente local

- [x] Seguir [a instalação](../mcp.md) com Dart 3.x a partir de 3.11 em caminho absoluto. Validar a ativação a partir do Git em cache temporário, inclusive a dependência local `morphix_catalog`. Para testar alterações em desenvolvimento, executar o servidor do checkout pelo mesmo SDK.
- [x] Conferir registros existentes com `codex mcp list`. Registrar `morphix` com `codex mcp add`, transporte stdio e `--root` absoluto do DS externo. Evitar apontar para o repositório da ferramenta. Começar sem token no DS público. Se necessário, fornecer credencial de leitura pelo ambiente, sem gravá-la no Git.
- [x] Em nova sessão do Codex, chamar `morphix_pr_summary` e `morphix_component` para a PR #1. Conferir repositório, SHA, componente e link do Studio. Guardar a resposta inicial para comparar após a etapa 2.

### 2. Publicar dados comparáveis — morphix-ds-playground

- [x] Em PR de configuração separada da demonstração, verificar a revisão da action e habilitar `graph.enabled`, `ai.enabled` sem modelo e `a11y.enabled` com `gate: warn` e `scope: all`. Manter o diff visual completo. Atualizar a referência da action somente se necessário. Conferir os dados que ficarão públicos, incluindo caminhos, rótulos e trechos de código.
- [x] Após integração da configuração na main, gerar a Base, atualizar a PR de teste preservando seus cenários e executar novamente o pipeline. Conferir os SHAs publicados. Na Base e no Head validar manifesto, grafo e acessibilidade. Na PR validar também `morphix-graph/impact.json` e `morphix-explain/explain.json`. Verificar JSON servido pelo Pages, além dos arquivos em gh-pages.
- [x] Consultar `morphix_dependents`, `morphix_explain` e `morphix_impact_report`. Conferir um caminho de dependência e uma alteração de código com o diff da PR. Se faltar um arquivo, localizar a falha entre geração, cópia, hospedagem e leitura antes de corrigir.

### 3. Acessibilidade — packages/morphix_mcp

- [x] Reutilizar a leitura limitada de artefatos em `lib/src/snapshot.dart` e o resultado de comparação da CI. Expor contagens no resumo e no relatório, com detalhes por componente e story em `morphix_component`. Incluir ordem de leitura, avisos e diferenças disponíveis. Avaliar uma ferramenta separada apenas se as consultas existentes forem insuficientes.
- [x] Distinguir achados totais, grupos e regressões. Sem Base comparável, informar que a novidade é desconhecida. Sem relatório válido, informar indisponibilidade e manter o resultado visual. Tratar textos do DS como dados. Preservar o modo de catálogo offline.
- [x] Testar com amostras mínimas de Base e Head, Base ausente, relatório ausente ou inválido e dois alertas agrupados. Conferir com a CI e o Studio na mesma revisão. Não apresentar a leitura simulada como teste em dispositivo.

### 4. Reconhecimento — validação de ponta a ponta

Usar a PR #1 e comparar as respostas do MCP com os manifestos e as imagens publicadas.

| Caso | Resultado esperado |
| --- | --- |
| `ds_button` | Identificar alteração e recuperar imagens disponíveis por story e tema. |
| `ds_notice` | Confirmar presença exclusiva no Head com Base válida. Mostrar apenas a prévia nova, sem inventar diferença percentual ou imagem anterior. |
| `order_history_page` | Localizar a página e seu cenário, conferir imagem e leitura. |
| `signup_flow` | Localizar o fluxo e listar apenas cenários ou etapas capturados. Uma captura inicial não comprova navegação. |
| `banner` | Confirmar que a prévia nativa do Flutter continua consultável. |

- [x] Antes da mudança, a página e o fluxo tinham categorias livres `Pages` e `Flows`, ambos com uma story `default`. Verificar anotações e metadados do gerador. Se faltar identificação inequívoca, propor campo opcional no manifesto v1 e testar consumidores antigos. Nunca deduzir o tipo pelo sufixo do nome. Testar também Base indisponível para evitar falsos componentes novos.
- [x] Se houver lacunas, corrigir primeiro na camada responsável e repetir a matriz. Registrar por caso o SHA, a ferramenta chamada e o resultado.

### 5. Instalação reproduzível — documentação e CLI

- [x] Transformar a instalação validada em um guia rápido para Codex em [docs/mcp.md](../mcp.md), com link no README, exemplos macOS/Linux e Windows, atualização, diagnóstico e remoção. Usar o comando nativo do Codex. Automatizar só passos repetitivos comprovados, sem sobrescrever registros nem trocar o Flutter do app.
- [x] Repetir em ambiente limpo. Testar um app com Flutter 3.24 e Dart 3.5.3, confirmando as versões reais antes e depois, e outro com Flutter atual. O processo MCP usa seu próprio Dart. Registrar plataformas e combinações realmente testadas.
- [x] Executar `dart analyze` e `dart test` em `packages/morphix_mcp`. Reutilizar `tools/ci/check-catalog-mcp.mjs` para o catálogo e testar separadamente o modo PR por stdio. Manter consultas reais ao GitHub fora dos testes unitários.

## Divisão do trabalho

A configuração do DS, a documentação da instalação e a acessibilidade foram divididas em frentes independentes. A coordenação integrou a identificação de tipos, os ajustes de comparação e a validação das duas versões de Flutter. A entrega permanece separada da PR visual do Studio.
