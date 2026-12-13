# Telas, estados e fluxos (Screen & Flow Review)

> Nota: referências ao antigo DS interno neste plano descrevem o contexto da época. O exemplo atual fica no [playground externo](https://github.com/pablostefan/morphix-ds-playground).

**Estado:** S0 com app, fixtures, testes e experimento Playwright implementados localmente. Análise limpa, 20 widget tests aprovados e build Web aprovado; smoke test interativo e identificadores semânticos conferidos no navegador integrado; aceite de captura/estabilidade em Chromium automatizado pendente; não iniciar S1 como se a estabilidade Web já estivesse comprovada. S1–S4 permanecem planejadas.
**Depende de:** [shared-foundation.md](shared-foundation.md) (F0), e G1/G2 de [impact-graph.md](impact-graph.md) para execução seletiva quando o grafo for confiável. O primeiro MVP pode rodar sem grafo.
**Complementa:** [agent-platform.md](agent-platform.md), que expõe o catálogo, as capturas e os resultados para IA.

## Objetivo

Evoluir de "este componente renderiza diferente" para "esta tela tem uma regressão neste estado" e "este fluxo não chega à confirmação". Suportar telas reais e suas variações, interagir com a UI e comparar checkpoints equivalentes Base × Head. Dar ao revisor e ao agente evidências de **layout**, **estado**, **comportamento**, **acessibilidade** e **impacto**.

Três unidades diferentes:

- **Component:** widget isolado, stories e knobs atuais.
- **Screen:** tela inteira real, com stories que representam estados independentes (default, loading, empty, error, success etc., conforme o produto).
- **Flow:** sequência reproduzível de ações, assertions e checkpoints sobre uma screen/fixture que pode navegar para outras telas. Um checkpoint representa um momento de uma execução, não um estado fabricado pela IA.

**Público-alvo:** engenharia, agentes de IA e equipes de Produto e Design. O Studio deve permitir validar uma alteração de forma autônoma a partir do link da PR: selecionar tela/estado, reproduzir uma jornada, comparar evidências e entender o primeiro passo que falhou sem instalar Flutter, configurar MCP ou conhecer código. A aprovação continua sujeita às permissões e à política do time.

Não substituir testes unitários/widget/integration do time. O Morphix orquestra e compara evidências visuais, estados e impacto, complementando os testes já existentes.

## Auditoria do código atual

| Onde | Problema ao usar como tela/fluxo |
| --- | --- |
| `morphix_annotations.dart`, `morphix_generator.dart` | Descobre widgets/stories, gera a partir do construtor; telas costumam exigir providers, repositórios, roteamento, locale e fixtures. Não há classificação explícita de screen. |
| `morphix_stage_canvas.dart` | Centraliza, aplica padding de 24, scroll externo, limita maxWidth e usa altura não limitada pelo scroll. Um Scaffold/ListView de página pode estourar constraints ou mudar o layout. |
| `morphix_app.dart`, `morphix_embed_stage.dart` | MaterialApp e Scaffold do catálogo definem o contexto; uma rota/dialog pode escapar da visualização da story. Alternar story não oferece contrato de reset de estado. |
| `iframeBridge.ts`, `morphix_bridge_web.dart` | sync/ping/ready só sincronizam story, tema, zoom, knobs e medidas; não há id de execução, estado semântico nem confirmação rigorosa de readiness. Identificador inválido de story pode cair na primeira story. |
| `tools/visual-diff/src/run-diff.mjs` | Captura componente estático em viewport único (default 600x380, DPR 4), reaproveita páginas, espera fontes/frames e um atraso fixo. No timeout de ready após ping, pode prosseguir. Isso não prova que uma tela/etapa está pronta. |
| `pixel-diff.mjs` | Bounding-box é útil para widget; para tela importa viewport inteiro, regiões de mudança, scroll e overlays. |
| `ci_command.dart` | Seleção de componentes ainda não usa dependentes do G1 no diff. Fluxo pode mudar devido a alteração em rota, regra, token, provider ou fixture. |
| Studio | Compare e Catalog operam sobre component/story. Não há timeline de ações, status de assertions, matriz de estados/dispositivos ou recuperação de falha. |

## Estratégia: aproveitar os motores existentes

| Camada | Motor | Papel |
| --- | --- | --- |
| Estados de tela + diff | Flutter Web do catálogo + Playwright/pixelmatch existentes | MVP de telas e checkpoints comparáveis. |
| Interação em cenário web | Playwright (locators semânticos, screenshots, traces) | Primeiro runner de fluxo. Um browser headless previsível, já usado no projeto. |
| Testes de app e lógica | flutter_test / integration_test do Flutter | Assertions específicas de domínio, estado interno, widget e integração. |
| Dispositivos reais/emuladores | Maestro e/ou Patrol, escolhidos em POC S4 | Interações nativas: teclado, permissões, OS back, plugins, rendering nativo, etc. |
| IA | MCP/CLI/skills | Descobre specs e propõe/testa correções. Não serve de oráculo para aprovação. |

Web não comprova que a aplicação iOS/Android funciona da mesma forma. Não comparar pixels Web × nativo; comparar Base/Head na mesma plataforma, perfil e renderer. Não implementar um clone de Maestro, Patrol ou Playwright.

## S0 — Prova de capacidade e dogfooding

O experimento tem um workflow isolado (manual ou PR que altera os arquivos da POC), [Screen & Flow Probe (S0)](../../.github/workflows/screen-flow-probe.yml), que prepara o Chromium, roda a POC e retém artefatos de sucesso ou falha. Não é um gate de PR e não publica previews ou estados de aprovação.

Criar um app de exemplo funcional, preferencialmente separado do pacote `morphix_design_system` quando precisar simular um consumidor, por exemplo `examples/morphix_demo_app/`. Decisão de layout final após POC, sem inflar o SDK. Usar componentes do DS real e providers/repositórios falsos. Produto fictício simples de catálogo + formulário + confirmação (sem pagamentos ou credenciais reais).

Casos da POC:

1. Tela com Scaffold, SafeArea, AppBar, Column, Expanded, lista scrollável, formulário e botão inferior fixo.
2. Loading, empty, error/retry e success. Estado de loading controlado pela fixture (não depende de atraso real).
3. Fluxo com entrada inválida, erro e retry, navegação para confirmação e back/reset, modal/dialog.
4. Tema claro/escuro, text scale grande, viewport estreito, tablet e marca quando configurada.
5. Regressões plantadas: padding/token afeta tela, clipping de botão apenas em viewport pequeno, rota quebrada com primeira imagem igual, seletor removido, dado vazio, spinner eterno, foco/modal errado e fonte que não carregou.

Medir estabilidade da captura em 5 repetições do mesmo build/perfil, tempo e bytes por checkpoint; não escolher limiares/densidade de execução antes de medir. Meta de aceite inicial: zero falso sucesso para as regressões plantadas; mesmo build e fixture reproduzíveis (zero drift significativo pelo limiar registrado). Comparar Semantics e ações Playwright por id e role; verificar o DOM semântico do Flutter no renderer/versão suportados. Se não for confiável no Web para a POC, não usar coordenadas como solução permanente: testar adapter Flutter/integration_test para ações, preservando captura e relatório.

## S1 — Screens e estados estáticos

### Registro

Reaproveitar `@Morphix` e `@Story`, com extensão simples proposta (literal para o scanner atual):

```dart
// API proposta; não está disponível hoje.
@Morphix(
  id: 'checkout',
  title: 'Checkout',
  kind: 'screen',
  auto: false,
  playground: false,
)
class CheckoutScreen extends StatelessWidget {
  // Implementação real do app; annotations são o único acoplamento.
}

@Story(CheckoutScreen, id: 'empty', name: 'Empty cart')
Widget checkoutEmpty(BuildContext context) =>
    CheckoutFixture.empty().build();

@Story(CheckoutScreen, id: 'error', name: 'Error')
Widget checkoutError(BuildContext context) =>
    CheckoutFixture.error().build();

@Story(CheckoutScreen, id: 'filled', name: 'Filled cart')
Widget checkoutFilled(BuildContext context) =>
    CheckoutFixture.filled().build();
```

`kind` aceita `component` (default) ou `screen`; `@Story(id: ...)` opcional mantém a story estável quando mudar título/tradução. `auto: false, playground: false` explícitos nas telas inicialmente: estados derivados automaticamente do construtor não substituem fixtures. O gerador valida ids/colisões e escreve tipo, paths da tela e da fixture. A fixture é código Dart do time, usa wrappers de DI/state management já utilizados no app e pode montar árvore de navegação. Não exigir Bloc, Riverpod ou GoRouter; disponibilizar exemplos.

O gerador continua gerando registry Dart único (pode reutilizar `MorphixComponent` internamente com kind), mas publica `screens` como coleção **opcional separada** de `components` em `morphix_manifest.json` (mesma forma de stories e sourcePaths). Assim Studio/runner antigos ignoram telas em vez de capturá-las como widget. IDs únicos entre coleções. Novo Studio lê ambos; deep links seguem `component=<id>&story=<id>` por compatibilidade. Adaptar grafo: screen é nó de UI com stories e dependências; não misturar contagem de componentes e telas.

### Stage de tela

- Renderizar em viewport **limitado em largura e altura**, sem Center, padding, scroll externo, Transform.scale ou zoom aplicado ao conteúdo. Screen ocupa todo o viewport (eventual frame de telefone fica no Studio, fora da captura).
- Harness screen/flow fornece tema, locale, text scale e navigator isolado. Validar root navigator, overlays, pop/dialog e troca de rota. Evitar colocar app real dentro do Scaffold do catálogo; para embed, montar raiz de preview própria/isolada. O app pode usar sua própria shell/router dentro do harness com fixture documentada.
- Reset explícito entre stories, temas e execuções (remontar árvore + repositório em memória + navegação). Knobs de tela são opt-in; modificar knob não deveria ocultar falha funcional.
- Readiness rigorosa em modo de automação: requestId/runId, kind, id, storyId, tema/marca, viewport e `found`; aguardar confirmação da renderização atual e condição do cenário. Se id não existir, falhar como unavailable. Não reutilizar fallback da primeira story. Preservar sync/ready para preview interativo antigo; extensões são aditivas. Versão/capabilities negociadas. Validar source/origin e restringir automação a execução autorizada; não expor comando genérico/eval.

### Matriz de captura

Novo bloco opt-in no `morphix.yaml` (só mapas aninhados e listas escalares, aceito pelo parser atual):

```yaml
scenarios:
  enabled: false
  profiles:
    phone:
      viewport: 390x844
      themes: [light, dark]
      text_scale: 1.0
      scale: 2
      locale: pt-BR
    small_accessibility:
      viewport: 320x568
      themes: [light]
      text_scale: 2.0
      scale: 2
      locale: pt-BR
  default_profiles: [phone]
  flows_dir: morphix/flows
  scope: all
  max_runs: 40
  timeout_seconds: 45
```

Valores propostos, não os defaults/DPR do diff de componentes. Perfis nomeados de ambiente; viewport lógico em CSS pixels, scale é DPR da captura, não simulação de hardware. Não prometer safe areas ou teclado nativos no Web; se houver insets sintéticos, configuração explícita e registrada na evidência. Um perfil crítico de acessibilidade, tablet e tema extra sob demanda/nightly. Não fazer produto cartesiano marca × tema × idioma × viewport por default. `scope: affected` entra em S3.

### Visual e comportamento da tela

Captura de tela usa viewport inteiro e reutiliza comparação PNG com threshold/áreas de diff. Não usar bounding-box de componente para percentual decisório de uma tela; pode destacar regiões alteradas (incluindo overlays). Captura de scroll longo: MVP compara viewport e checkpoints após scroll; full-content stitching não é necessário. Oferecer inspeção Base/Head/Heatmap, swipe alinhado, zoom e navegação para estado específico. Marcar adição/remoção/incompatibilidade sem inventar percentuais.

**Aceite S1:** app exemplo com Scaffold, lista, diálogo, estado de erro e tema escuro usa dimensões corretas, preserva navegação dentro do preview e reset; no Studio comparar as mesmas telas em mobile pequeno e tablet; alterações de token e overflow detectadas; componente antigo não muda comportamento. Testes de scanner/manifest, constraints, lifecycle/reset, deep link, captura e compatibilidade com manifest sem `screens`.

## S2 — Fluxos determinísticos e checkpoints

### Declarar cenário

Usar arquivo JSON versionado por fluxo em `morphix/flows/<id>.json`. JSON permite ações ordenadas sem estender o parser YAML do CI; também pode virar JSON Schema para editor e agente. Não criar uma linguagem Turing-completa nem permitir JavaScript/Dart/URL arbitrários dentro da spec. Exemplo ilustrativo:

```json
{
  "schemaVersion": 1,
  "id": "checkout_success",
  "entry": {"screen": "checkout", "story": "filled"},
  "profiles": ["phone"],
  "tags": ["critical"],
  "steps": [
    {"assertVisible": "checkout.email"},
    {"checkpoint": "initial"},
    {"typeText": {"target": "checkout.email", "value": "test@example.invalid"}},
    {"tap": "checkout.submit"},
    {"assertVisible": "confirmation.title"},
    {"assertText": {"target": "confirmation.title", "value": "Pedido confirmado"}},
    {"checkpoint": "confirmation"}
  ]
}
```

Alvos semânticos estáveis (`Semantics(identifier: 'checkout.submit', child: ...)`), IDs não dependem de texto traduzido. No Flutter Web, habilitar Semantics explicitamente em automação e resolver por `flt-semantics-identifier` quando suportado; usar role/nome ou texto somente quando selector escolhido explicitamente e único. Em widget/native, o adapter usa o equivalente estável. Não depender de DOM interno de Flutter além da integração semântica validada. Falhar em selector ausente, ambíguo ou não interagível; nunca clicar coordenadas "adivinhadas" pela IA em execução de CI. Coordenadas podem servir à exploração local manual, não ao gate.

Ações iniciais: `tap`, `typeText` (dados sintéticos), `scroll` (alvo + direção/limite), `assertVisible`, `assertNotVisible`, `assertText`, `checkpoint`. `assertEnabled`, `assertValue`, back/teclado e assertions nativas entram só após POC ou necessidade demonstrada. Esperas por condições com timeout (assertions já esperam), não sleeps ilimitados. Checkpoints são explícitos; o primeiro release não precisa gravador visual nem editor de fluxo.

A spec valida IDs, passos únicos por checkpoint, perfis existentes, uma única operação por step, máximo de passos, tamanhos e timeout; arquivo relativo allowlisted, sem traversal. Para fluxos existentes aplicar **uma mesma spec/digest** (Head, identificada no relatório) aos dois builds; cenário novo, base sem entry/checkpoint, mudança de fixture incompatível ou perfil diferente recebe status não comparável, não um diff inventado. Se spec mudou, exibir mudança da spec, executar a mesma spec compatível nos dois lados e manter indicação de que expectativas mudaram; mudança de assertion também requer revisão humana. Stories e nomes de checkpoints mapeiam por ID, não ordem/título.

### Runner

1. Resolver build Base/Head por SHA e manifest, spec, perfil, fixture/dados e digest. Se Base publicada não corresponde ao SHA esperado, buscar/reconstruir de forma segura ou marcar unavailable.
2. Criar contextos de browser isolados para cada branch/caso, carregar entry e aguardar ready estrito; fakes de API, relógio, locale e seed idênticos. Guardar metadados de renderer, versão Flutter, Chromium, fonte, viewport/DPR.
3. Executar ações em ordem usando locators semânticos. Capturar assertions e duração por passo; interromper o lado no primeiro passo fatal (registrar os seguintes como não executados). Verificar semântica, erros Flutter/console e requests esperadas; não confundir ausência de erro com sucesso.
4. Capturar Base/Head/Heatmap em checkpoint equivalente e screenshots/trace sanitizados para falha. Comparar somente checkpoints alcançados em ambos. Se Base passa e Head falha, regressão funcional — mesmo se a imagem inicial for idêntica.
5. Escrever relatório estruturado e acesso seletivo a artefatos. Repetição controlada diagnóstica identifica instabilidade, não transforma falha em pass; flaky aparece explicitamente.
6. Liberar processos/browser e respeitar timeout/cancelamento. Contextos separados para Head e Base e cache só para resultados de inputs exatamente iguais.

Determinismo:

- Dados sintéticos, sem API de produção, login real, credenciais, PII ou side effects. Bloquear rede externa por padrão na automação; allowlist explícita de assets/fixtures locais e teste. Sem chamadas reais de pagamento.
- Fakes configurados pelo autor (relógio, random, HTTP, armazenamento, permissões). Render de loading usa estado fixo; animations/skeletons/spinner/cursor com estabilização de captura compatível, sem alterar o comportamento que se pretende testar. Não mascarar regiões automaticamente só porque mudaram.
- Readiness: condição esperada + confirmação do render atual + fontes carregadas + estabilização limitada de frames; timeout é erro/indisponível, nunca screenshot rotulada como correta.
- Regras verificáveis de assert e cobertura. Mudanças em baseline, spec, thresholds e máscaras exigem revisão explícita; agente não pode autorizar a si mesmo.

### Relatório proposto

Arquivo separado: `<head>/morphix-scenarios/report.json` (schemaVersion 1). Detalhes por cenário, perfil, estado/step/checkpoint; artefatos relativos e hash. Resumo em `morphix-review.json` (contrato no addendum da F0).

```json
{
  "schemaVersion": 1,
  "baseSha": "base123",
  "headSha": "head456",
  "flows": {
    "checkout_success": {
      "specHash": "sha256:...",
      "specChanged": false,
      "profiles": {
        "phone:light": {
          "base": {"status": "passed"},
          "head": {"status": "failed", "failedStep": 4},
          "status": "functional_regression",
          "checkpoints": {
            "initial": {
              "status": "compared",
              "diffPercent": 0,
              "images": {"base": "checkout_success/phone/light/initial/base.png", "head": "checkout_success/phone/light/initial/head.png", "diff": "checkout_success/phone/light/initial/diff.png"}
            },
            "confirmation": {"status": "head_not_reached"}
          }
        }
      }
    }
  }
}
```

Campos propostos: `screens`, `flows`, `environment`, `coverage` (total/candidatos/executados/excluídos + motivo). Taxonomia distingue `passed`, `visual_changed`, `functional_regression`, `existing_failure`, `fixed`, `unavailable`, `incompatible`, `flaky`, `skipped_budget`, `infrastructure_error`. Não misturar erro de infra com regressão funcional comprovada. Não dar status passed para execução parcial. Índice de step começa em zero. Detalhes dos steps incluem selector, estado esperado/observado sanitizado, elapsed, código de erro e links para evidências. Trace maior fica em artifact privado por padrão, não no site público.

### UI do Studio

- Sidebar com grupos Components, Screens, Flows e contagens separadas.
- Screen: estados, perfis e aparelho/viewport; comparar usando modos existentes, indicador de problema de layout e de execução.
- Flow: timeline de checkpoints com status Base/Head por passo, primeiro passo com erro, motivo e asserts; selecionar checkpoint abre comparação de imagens e contexto de impacto quando disponível.
- Perfil e tema selecionáveis, links para trace sanitizado, deep link para cenário/perfil/checkpoint. Se preview antigo ou sem cenários, não exibir grupos vazios. Todos textos novos em inglês e `studio/src/lib/pt.ts` via `useT()`.
- Para Produto e Design, oferecer nomes de fluxo/estado legíveis, roteiro guiado e explicação factual em linguagem simples; abrir contexto técnico sob demanda, sem exigir terminal.
- A IA consome o mesmo relatório. Não depende de ler screenshot do Studio ou de navegar pela UI para extrair percentuais.

**Aceite S2:** a spec de fluxo do app exemplo passa em Base, e Head com navegação/validação quebrada falha no primeiro passo divergente; um caso visualmente errado mas funcional passa asserts e mostra regressão visual separada; um caso de falha presente em Base recebe diagnóstico correto; reset e isolamento provados por execução repetida; steps/checkpoints ausentes não viram 0% ou pass. Testar schema recusando ação arbitrária, selector ambíguo, timeout, data leaks, Base stale, changed spec, added flow, missing image e artefatos antigos. Adicionar suíte E2E real do Studio (navegação por tela, tema, checkpoint e relatório de falha) além de unit tests do runner.

## S3 — Cobertura por impacto, CI e governança

- Integrar G2: mapear componentes/tokens/providers/rotas para telas pela análise estrutural e `sourcePaths/previewFiles`; mapear flows por entry + dependências declarativas/observadas na POC (dados parciais não equivalem a cobertura completa).
- Sempre incluir tela/fixture/spec alterada, jornadas marcadas `critical`, impacto global (tema/token) e casos atingidos por símbolo. Seleção conservadora quando grafo não resolve: todos os casos relevantes dentro de orçamento; excedeu, reportar **cobertura parcial** com ids e motivo; nunca fallback alfabético silencioso. Executar suíte completa em nightly/manual.
- Separar matriz rápida de PR e completa (mais temas/marcas/viewports). Orçamento inicial configurável, reportar execuções selecionadas/omitidas e estimativa de tempo antes de correr; critical excedendo orçamento gera atenção explícita, não pass.
- Reusar `ci_command.dart`/runner/paths publicados e relatório agregado, sem mesclar cenários com contagem de componentes. Etapa isolada; um erro em cenários não impede que diff de componente/preview seja publicado.
- Gate inicial **informativo** (off por default), sem mudar aprovação de PR. Após medir confiabilidade, permitir gate opt-in de regressão funcional de fluxo crítico, com falha/infra/coverage tratadas explicitamente. Aprovação visual por label não deve mascarar assertion funcional; política de exceção requer decisão do Pablo e revisão do contrato F0. Gate baseado em fatos e política, nunca no modelo.
- Vincular aprovação visual ao SHA validado antes de permitir bloqueio de cenários (evitar label aprovado de commit anterior). PR de fork sem secrets segue limites atuais; não ampliar execução privilegiada via issue_comment.
- Acessibilidade no MVP: semântica identificável, texto ampliado, foco/navegação, overflow observado e labels; aprofundar em S3 com `flutter_test` Accessibility Guideline API, contraste/tamanho de alvo quando suportado e relatórios objetivos. Não declarar conformidade WCAG por screenshots/IA.

**Aceite S3:** PR de alteração de token executa dependentes e pelo menos um fluxo crítico; alteração fora da UI não custa matriz inteira salvo caso incerto; ausência do grafo tem fallback explícito; PR com centenas de states mantém orçamento, cobertura e comentário compacto; testes de gate/regate compatíveis com preview antigo, sem aprovar automaticamente falha funcional; executar workflow dogfooding em PR real antes de considerar pronto.

## S4 — Nativo e integração com testes existentes (POC, depois do Web)

- Comparar dois adapters numa tarefa real: Maestro (black-box, flows com Semantics IDs; CLI/MCP) e Patrol (Dart, integração Flutter + interações nativas). `integration_test` permanece válido para testes Flutter existentes.
- Critérios de escolha: IDs semânticos, device isolation/reset, screenshots por checkpoint, assertions, export de relatório/trace, flakiness, iOS/Android, tempo de setup e facilidade de adoção sem dependência do SDK.
- Não portar todo o JSON runner para três frameworks. Reusar identificadores e contrato de evidência; implementar **um** adapter primeiro, ou importar artefatos/resultados dos testes do time com mapping por ID/checkpoint. Mesma plataforma e perfil em Base/Head.
- Capturas nativas por device/perfil estável, sem misturar com baseline Web. iOS/Android separados. Testes de permissões, teclado, back, deep links, WebView e plugins no device onde necessário.
- Se integração nativa não tiver benefício comprovado, manter importação de resultados no roadmap, não manter adapters redundantes.

## Ordem e estimativa

Estimativas iniciais, sem compromisso de prazo até a POC/métricas.

| Fase | Entrega | Esforço indicativo |
| --- | --- | --- |
| S0 | Playground, POC de tela + Semantics e repetição de capturas | 2–4 dias |
| S1 | Screen states, stage, profiles e visual diff/Studio | 1–2 semanas |
| S2 | Flow spec, runner, assertions, checkpoints, relatório/Studio | 1–2 semanas |
| S3 | Impacto, cobertura, CI e acessibilidade/gate informativo | 1 semana |
| S4 | POC mobile e import/adapter | 3–5 dias de POC; implementação conforme resultado |

AG0 e M1 podem avançar com S0/S1; AG2 consome as capacidades de S1/S2 sem duplicá-las. Priorizar um caminho completo (tela de lista/formulário/confirmar) em vez de muitas ações e plataformas incompletas.

## Perguntas em aberto

| Decisão | Recomendação provisória |
| --- | --- |
| Suporte nativo como requisito do primeiro lançamento? | Primeiro Web de fixtures + integração nativa por import/POC; não chamar Web de validação nativa. |
| Modelo de especificação | JSON restrito para fluxos, Dart para fixture. Reusar Maestro/Patrol quando necessário; evitar DSL grande. |
| Quais cenários mínimos do app exemplo? | Formulário, lista e navegação; loading/empty/error; três jornadas críticas (sucesso, validação, erro/retry). |
| Gate funcional | Informativo no MVP. Block opt-in só depois de validar estabilidade e política de exceções. |
| Privacidade | Imagens sanitizadas opt-in para destinos públicos; traces privados/artifacts e sem dados reais. |
| Geração automática de testes por IA? | IA propõe spec/fixture versionada, humano revisa assertions; runner determinístico. |

## Arquivos candidatos

- `packages/morphix_annotations/lib/morphix_annotations.dart`, `packages/morphix/lib/src/generator/` e `src/model/`: kind, IDs, registry e manifest.
- `src/ui/morphix_app.dart`, `morphix_embed_stage.dart`, novo screen harness, bridge: render e sync/reset estrito.
- `tools/visual-diff/src/`: compartilhar captura, comparação e static server; novo runner/spec validation de cenários, sem alterar algoritmo para componentes sem teste.
- `packages/morphix/lib/src/ci/`: config, orchestration, erros, agregado e links; `packages/morphix_graph/`: novos alvos de impacto.
- `studio/src/types/morphix.ts`, manifestLoader, sidebar, compare, novo Flow timeline e traduções.
- `examples/morphix_demo_app/` (candidato), testes Flutter/Node/Studio, fixtures de relatórios e PRs de dogfooding.
- `docs/contracts.md`, `docs/ci.md`, `docs/scenarios.md`: contratos efetivos e guia somente quando a implementação existir.

## Referências consultadas

- [Flutter — tipos de teste](https://docs.flutter.dev/testing/overview), [integration_test](https://docs.flutter.dev/testing/integration-tests).
- [Flutter — web accessibility](https://docs.flutter.dev/ui/accessibility/web-accessibility) (Canvas e DOM semântico) e [Semantics.identifier](https://api.flutter.dev/flutter/semantics/SemanticsProperties/identifier.html) (Android/iOS/Web).
- [Flutter — Accessibility Guideline API](https://docs.flutter.dev/ui/accessibility/accessibility-testing).
- [Playwright — locators](https://playwright.dev/docs/locators) e [Trace Viewer](https://playwright.dev/docs/trace-viewer).
- [Maestro — Flutter](https://docs.maestro.dev/get-started/supported-platform/flutter), [Maestro MCP](https://docs.maestro.dev/get-started/maestro-mcp).
- [Patrol](https://patrol.leancode.co/): integração Flutter com interações nativas.
