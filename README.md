<div align="center">

<img src="docs/assets/morphix-logo.svg" alt="Morphix logo" width="88" />

<h1>Morphix</h1>

<p><strong>Revisão visual, análise de impacto e contexto para agentes de IA em projetos Flutter.</strong></p>

<p>
  <a href="https://github.com/pablostefan/morphix/actions/workflows/ds-preview.yml"><img src="https://github.com/pablostefan/morphix/actions/workflows/ds-preview.yml/badge.svg" alt="DS Preview" /></a>
  <a href="https://flutter.dev"><img src="https://img.shields.io/badge/Flutter-Web%20%26%20Mobile-02569B?logo=flutter&logoColor=white" alt="Flutter Web & Mobile" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-green.svg" alt="License: MIT" /></a>
</p>

<p>
  <a href="https://pablostefan.github.io/morphix-ds-playground/">
    <img src="https://img.shields.io/badge/Morphix_Studio-main-FF5A1F?style=for-the-badge&logo=googlechrome&logoColor=white" alt="Abrir Morphix Studio ao vivo (main)" />
  </a>
  <a href="https://pablostefan.github.io/morphix-ds-playground/?compare=1&component=ds_button&story=primary&base=main&head=codex-test-latest-morphix&pr=1&repo=pablostefan%2Fmorphix-ds-playground">
    <img src="https://img.shields.io/badge/Demo_Interativa-PR_%231-0D9488?style=for-the-badge&logo=github&logoColor=white" alt="Abrir demo interativa de PR (Base main vs Head PR #1)" />
  </a>
</p>

<p>
  <a href="#por-que-morphix">Por que Morphix</a> ·
  <a href="#como-funciona-na-prática">Galeria Visual</a> ·
  <a href="#fluxograma-de-produto">Fluxo de Produto</a> ·
  <a href="#fluxogramas-técnicos">Arquitetura Técnica</a> ·
  <a href="#adoção-rápida-em-qualquer-repositório-flutter">Adoção Rápida</a> ·
  <a href="#configuração-morphixyaml">Configuração</a> ·
  <a href="docs/mcp.md">Servidor MCP</a> ·
  <a href="docs/agent-plugin.md">Plugin para agentes</a> ·
  <a href="docs/ci.md">Docs CI</a>
</p>

</div>

O **Morphix** gera um catálogo a partir dos widgets Flutter e publica uma prévia de cada alteração. Produto e Design podem navegar por componentes, páginas e fluxos no navegador. Engenharia pode comparar as capturas, investigar dependências e perguntar ao agente de IA quais telas precisam de teste.

<p align="center">
  <img src="docs/assets/studio-hero-side-by-side.png" alt="Morphix Studio comparando o DsButton na Base main vs Head feat/button-refresh (PR #7) no modo Side by side, com o botão Continuar em azul (Base) e verde (Head)" width="100%" />
  <br />
  <sub><b>Morphix Studio</b> comparando a branch Base (<code>main</code>) vs Head (<code>feat/button-refresh</code>, PR #7) no modo <b>Side by side</b>, com árvore de diffs na lateral, percentuais por story e painel <b>Props</b> ao lado.</sub>
</p>

---

## Por que Morphix?

Imagine que o raio dos cartões mudou. O que precisa ser revisado antes da próxima versão?

1. **Explore a mudança.** No [catálogo de demonstração](https://pablostefan.github.io/morphix-ds-playground/?compare=0&component=ds_notice&head=main), altere propriedades e temas. Para prévias com dados, injete dependências de teste.
2. **Compare as versões.** Em Revisar, escolha uma variação ou etapa de fluxo. Confira Antes e Depois, diferenças de pixels, acessibilidade e limites visuais quando disponíveis. Com o serviço de revisão configurado, convidados podem marcar uma região e pedir ajustes. A aprovação visual é independente da aprovação técnica.
3. **Investigue o impacto.** A Central de Impacto reúne o grafo de dependências, mudanças por PR e comparações entre versões candidatas (RCs). Use o plano de testes e os dados de governança para priorizar a verificação por time. Uma dependência indica onde investigar, sem comprovar uma regressão.
4. **Consulte a IA.** Com o [plugin](docs/agent-plugin.md) e o [MCP](docs/mcp.md), pergunte “Quais telas usam esse componente?” ou “O que mudou entre as duas últimas RCs?”. O agente consulta o catálogo e os relatórios disponíveis. Comece com [morphix-setup](plugins/morphix/skills/morphix-setup/SKILL.md) ou [audite uma integração existente](plugins/morphix/skills/morphix-integration-audit/SKILL.md).
5. **Acompanhe a entrega.** Configure [avisos de PR e RC](docs/ci.md) para Teams ou Slack e sincronize [chamados de suporte](docs/support.md) com GitHub Issues ou Azure Boards conforme o ambiente.

| Pilar | Onde vive | Responsabilidade principal |
| :--- | :--- | :--- |
| **SDK Flutter (`morphix`)** | [`packages/morphix/`](packages/morphix) · [`morphix_annotations/`](packages/morphix_annotations) | Anotações `@Morphix`, `@Story` e `@MorphixTheme`, `MorphixKnobs`, `MorphixThemePreset` (multi-brand), `MorphixApp` (local + `?embed=1`) e CLI (`generate`, `serve`, `init`, `doctor`, `ci`). |
| **Morphix Studio** | [`studio/`](studio) | Catálogo, revisão visual e Central de Impacto no navegador. |
| **Pipeline de PR** | [`lib/src/ci/`](packages/morphix/lib/src/ci) · [`action.yml`](action.yml) · [`templates/`](templates) · [`visual-diff/`](tools/visual-diff) | Build Flutter Web de Base e Head, Pixel Diff headless, publicação (gh-pages, bucket ou artifact), comentário na PR, status `Morphix Visual Review` e aprovação por label ou `/morphix approve`. |

---

## Como funciona na prática

### 1. Pixel Diff automático por componente (Light + Dark)

O [Morphix Capture e Flow Maps](docs/capture.md) permite gerar PNGs de uma versão e consultar a jornada offline em HTML, sem abrir uma PR. O piloto usa um app Flutter fictício e o arquivo `pay_pix.flow.yaml`.

O motor de diff captura snapshots headless das branches **Base** e **Head**, detecta a bounding-box exata do componente renderizado e publica um tríptico (`Base` · `Heatmap Diff` · `Head`) para cada tema configurado em `morphix.yaml`.

| Tema Claro (`light` — 77.7% no componente / 1.07% da tela) | Tema Escuro (`dark` — 77.7% no componente / 1.07% da tela) |
| :---: | :---: |
| ![Pixel Diff CI Claro do DsButton (Base main, Heatmap Diff e Head feat/button-refresh) no Morphix Studio](docs/assets/studio-pixel-diff-light.png) | ![Pixel Diff CI Escuro do DsButton (Base main, Heatmap Diff e Head feat/button-refresh) no Morphix Studio](docs/assets/studio-pixel-diff-dark.png) |

---

### 2. Inspeção interativa, revisão na PR e guia integrado

Além do snapshot gerado no CI, o revisor interage com os dois builds Flutter Web ao vivo no navegador (redimensionando viewport, trocando texto/estado via **Knobs**, comparando via **Swipe** ou **Diff Live**), marca cada componente como revisado e aprova a PR pela barra de revisão.

| Modo Swipe com divisor em 50% | Tema Claro da interface do Studio (Side by side) |
| :---: | :---: |
| ![Modo Swipe no Morphix Studio comparando DsButton Base main e Head feat/button-refresh pixel a pixel](docs/assets/studio-curtain-compare.png) | ![Morphix Studio com a interface em tema claro, comparando DsButton no modo Side by side](docs/assets/studio-review-gate-light.png) |

<details>
<summary><b>Ver modal de onboarding integrado (Guia rápido)</b></summary>
<br />
<p align="center">
  <img src="docs/assets/studio-product-guide.png" alt="Modal Getting started with Morphix (v0.4) no Morphix Studio, com os passos de adoção e os trechos de configuração" width="90%" />
</p>
</details>

### Modos de comparação e atalhos

| Atalho | Modo / Ação | Melhor uso |
| :---: | :--- | :--- |
| **`1`** | **Side by side** | Comparar Base e Head ao mesmo tempo, com zoom **Fit** automático no componente. |
| **`2`** | **Swipe** | Arrastar o divisor e verificar alinhamento, raio de borda e tipografia pixel a pixel. |
| **`3`** | **Diff** | **CI snapshot** (Triptych, Heatmap, Swipe em Light/Dark) ou **Live** (`mix-blend-mode: difference` com `1x`/`2x`/`4x`). |
| **`4` `5` `6`** | **Stacked · Onion skin · Blink** | Modos extras no menu **⋯**: componentes largos, opacidade de `0%` a `100%` e alternância A/B (`Space`). |
| **`R` · `T` · `I` · `/` · `?`** | **Controles rápidos** | Marcar como revisado, tema do componente, inspector (Props, Changes, Figma), busca e atalhos. |

---

## Fluxograma de Produto

Da alteração no código até a aprovação visual e limpeza automática do preview após o merge:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/diagrams/product-flow-dark.svg" />
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/diagrams/product-flow-light.svg" />
    <img alt="Fluxograma de produto do Morphix: do código ao merge com inspeção visual no Studio, gate na PR e limpeza automática do preview" src="docs/assets/diagrams/product-flow-light.svg" width="100%" />
  </picture>
  <br />
  <sub>Checklist de revisão em <a href="docs/pr-compare.md">docs/pr-compare.md</a> · Regras de gate em <a href="docs/ci.md">docs/ci.md</a> · Fonte SVG em <a href="docs/diagrams/generate.mjs">docs/diagrams/generate.mjs</a></sub>
</p>

---

## Fluxogramas Técnicos

### A. Arquitetura e pipeline de PR (`dart run morphix ci`)

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/diagrams/ci-pipeline-dark.svg" />
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/diagrams/ci-pipeline-light.svg" />
    <img alt="Arquitetura e pipeline de PR do Morphix: geração oculta do catálogo, build Flutter Web, Visual Diff Light e Dark, publicação de preview e eventos sem rebuild" src="docs/assets/diagrams/ci-pipeline-light.svg" width="100%" />
  </picture>
  <br />
  <sub>Implementação em <a href="packages/morphix/lib/src/ci">packages/morphix/lib/src/ci/</a> · <a href="action.yml">action.yml</a> · <a href="templates">templates/</a> · Códigos <code>MX-xxx</code> em <a href="docs/ci.md">docs/ci.md</a></sub>
</p>

---

### B. Protocolo Runtime: Studio ↔ Iframes Flutter (`postMessage`)

Depois que Base e Head inicializam CanvasKit uma única vez no navegador, todas as trocas de componente, story, viewport, tema, marca e Knobs trafegam em memória por `postMessage` sem recarregar o app Flutter:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/diagrams/runtime-protocol-dark.svg" />
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/diagrams/runtime-protocol-light.svg" />
    <img alt="Protocolo runtime via postMessage entre Morphix Studio e os iframes Flutter Base e Head, com bootstrap único de CanvasKit e sincronização em memória" src="docs/assets/diagrams/runtime-protocol-light.svg" width="100%" />
  </picture>
  <br />
  <sub>Contratos em <a href="docs/contracts.md">docs/contracts.md</a> · Host React em <a href="studio">studio/</a> · Embed Flutter em <a href="packages/morphix/lib/src/ui">packages/morphix/lib/src/ui/</a></sub>
</p>

---

### C. Motor de Visual Diff v2 por Bounding-Box (`tools/visual-diff`)

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/diagrams/visual-diff-engine-dark.svg" />
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/diagrams/visual-diff-engine-light.svg" />
    <img alt="Motor de Visual Diff v2 por bounding-box: captura Playwright, detecção de fundo pelos 4 cantos, união da área do widget, pixelmatch, métrica dupla e gravação do relatório" src="docs/assets/diagrams/visual-diff-engine-light.svg" width="100%" />
  </picture>
  <br />
  <sub>Runner Playwright + pixelmatch em <a href="tools/visual-diff">tools/visual-diff/</a> · Limites e temas configurados em <a href="morphix.yaml">morphix.yaml</a></sub>
</p>

---

## Adoção rápida em qualquer repositório Flutter

[Guia da primeira prévia](docs/adocao.md) — com as dependências instaladas, use `dart run morphix init --guided --ci none` para experimentar localmente. O guia também cobre a primeira PR e a simulação de avisos no Teams.

O SDK e a CLI exigem Flutter 3.24.0 ou superior, com Dart 3.5.0 ou superior. O servidor MCP e as ferramentas auxiliares podem exigir versões mais recentes; confira os respectivos `pubspec.yaml`.

O grafo de impacto e a geração de mocks para páginas com `provides` exigem Dart 3.11 ou superior. Se o Flutter do projeto usa um Dart mais antigo, instale um SDK Dart separado e defina `MORPHIX_TOOL_DART` com o caminho absoluto para o executável `dart`. O Flutter do projeto continua usando sua própria versão. Para configurar o MCP com esse SDK separado, consulte [o guia do MCP](docs/mcp.md).

### 1. Adicionar as dependências

No `pubspec.yaml` do **design system** (o pacote com os widgets): as anotações (Dart puro, sem Flutter) em `dependencies` e a CLI em `dev_dependencies`. Não existe app de catálogo para criar: o Morphix gera um em `.dart_tool`.

```yaml
dependencies:
  morphix_annotations:
    git:
      url: https://github.com/pablostefan/morphix.git
      path: packages/morphix_annotations
      ref: main

dev_dependencies:
  morphix:
    git:
      url: https://github.com/pablostefan/morphix.git
      path: packages/morphix
      ref: main
```

### 2. Anotar o widget com `@Morphix`

A anotação vai na própria classe do componente. O Morphix lê o construtor e gera as stories e o Playground:

```dart
import 'package:morphix_annotations/morphix_annotations.dart';

/// Botão de ação principal do design system.
@Morphix(
  args: {'label': 'Continuar'},
  figmaUrl: 'https://www.figma.com/design/example/My-DS',
)
class DsButton extends StatelessWidget {
  const DsButton({
    required this.label,
    required this.onPressed,
    this.variant = DsButtonVariant.primary,
    this.isLoading = false,
    super.key,
  });
  // ...
}
```

Isso gera as stories **Primary**, **Secondary** e **Danger** (uma por valor do enum), **Loading** (do `bool`), **Disabled** (`onPressed: null`) e um **Playground** com 4 knobs. O id e o título vêm do nome da classe, a descrição do comentário `///`, a categoria da pasta (`widgets/actions/` vira `Actions`) e o caminho usado para marcar o componente na PR é o próprio arquivo.

| Opção de `@Morphix` | Padrão | Para que serve |
| :--- | :--- | :--- |
| `args` | `{}` | Valores para parâmetros do construtor. Só é obrigatório para tipos que o Morphix não sabe preencher (tudo que não é `String`, `bool`, número, enum ou callback). |
| `auto` | `true` | Gera stories a partir do construtor. |
| `playground` | `true` | Gera a story `Playground` com knobs. |
| `maxBoolStories` | `3` | Quantos parâmetros `bool` ganham story própria. |
| `skipStories` | `[]` | Nomes de stories geradas a descartar (ex.: `['Disabled']`). |
| `id`, `title`, `description`, `category`, `tags`, `figmaUrl`, `defaultDark` | derivados | Sobrescrevem o que o Morphix deduz. |

**E os `assert`s do construtor?** O Morphix respeita eles. No Studio, se um knob levar a uma combinação que viola um `assert`, a mudança é recusada, o knob volta ao último valor válido e aparece a mensagem do assert (sem tela vermelha). Na CI, o build web é release (sem `assert`s), então o `morphix ci` roda antes um teste em debug que constrói cada story; as que violam um `assert` ficam fora do preview e do diff, e o comentário da PR lista elas (MX-206). Para silenciar uma story gerada, use `skipStories`.

Para uma story que não dá para gerar, escreva uma função com `@Story` em qualquer arquivo que o catálogo escaneia:

```dart
@Story(DsButton, name: 'Texto longo')
Widget dsButtonLongLabel(BuildContext context) =>
    DsButton(label: 'Confirmar e continuar para o pagamento', onPressed: () {});
```

O Morphix escaneia os `widgets_dirs` do `morphix.yaml` (ou o `lib/` do pacote) e monta o app do catálogo sozinho em `.dart_tool/morphix/catalog`. Nada disso vai para o Git: o repositório do time guarda só as anotações, o `morphix.yaml` e o workflow.

### Já usa o `@Preview` do Flutter?

O Morphix também lê os previews nativos (`package:flutter/widget_previews.dart`), sem nenhuma anotação nova. Funções top-level, métodos `static` e construtores sem argumentos obrigatórios com `@Preview` viram componentes do catálogo, um story por anotação:

```dart
@Preview(name: 'Light', group: 'Buttons')
@Preview(name: 'Dark', group: 'Buttons', brightness: Brightness.dark)
Widget primaryButton() => const PrimaryButton(label: 'Continuar');
```

Lidos: `name` (nome do story), `group` (categoria), `brightness` (tema inicial), `size` (quando é `Size(largura, altura)` literal) e `wrapper` (função pública do mesmo arquivo). Anotações customizadas que estendem `Preview` entram como um story, mas o Morphix não executa o `transform()` delas. `theme`, `textScaleFactor` e `localizations` são ignorados por enquanto.

### 3. Ver o catálogo (sem `main.dart`, sem arquivos gerados)

```bash
dart run morphix serve      # gera o catálogo escondido e abre no Chrome
dart run morphix generate   # só regenera (útil para conferir se há erro nas anotações)
```

Os temas do catálogo também saem de anotações. Sem `@MorphixTheme` o catálogo usa o tema padrão do Material:

```dart
@MorphixTheme()               // tema claro do catálogo
ThemeData lightTheme() => buildLightTheme();

@MorphixTheme(dark: true)     // tema escuro
ThemeData darkTheme() => buildDarkTheme();

@MorphixTheme(name: 'Alt Brand') // marca extra no seletor (multi-brand)
ThemeData altBrandTheme() => buildAltTheme();
```

> Anotação nova exige reiniciar o `serve`: o hot reload não relê os arquivos.

### 4. Gerar a CI e validar com `morphix doctor`

```bash
dart run morphix init --with-example     # detecta GitHub, Azure ou GitLab (ou --ci <nome>)
dart run morphix doctor
```

Toda a pipeline está na CLI `dart run morphix ci`, então ela roda na CI do próprio time. No GitHub, o arquivo gerado chama a Action:

```yaml
# .github/workflows/morphix.yml (trecho)
jobs:
  morphix:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0
      - uses: pablostefan/morphix@main
```

Para Azure Pipelines e GitLab CI há templates prontos em `templates/`. Os previews podem ir para o `gh-pages`, para um bucket (S3, R2, Azure Blob, GCS) ou ficar como artifact da execução. Tudo isso, as permissões e os códigos de erro `MX-xxx` estão em [docs/ci.md](docs/ci.md).

---

## Configuração (`morphix.yaml`)

```yaml
package_dir: meu_design_system   # pacote com morphix em dev_dependencies (onde roda "dart run morphix")
title: Morphix DS Catalog
default_branch: main
widgets_dirs:
  - meu_design_system/lib
diff:
  themes:
    - light
    - dark
  viewport: 600x380
  text_scale: 1.0
  threshold: 0.12
  max_allowed_percent: 0
  fail_on_changes: false
  approval_label: morphix-approved
previews:
  target: gh-pages   # gh-pages | bucket | artifact (veja docs/ci.md)
```

| Chave em `diff` | Padrão | Descrição |
| :--- | :--- | :--- |
| `themes` | `[light, dark]` | Lista de temas capturados pelo CI (`light`, `dark`). |
| `viewport` | `600x380` | Resolução fixa da captura Base vs Head. |
| `text_scale` | `1.0` | Escala tipográfica aplicada na captura (`1.0`, `1.2`, etc.). |
| `scale` | `2` | Densidade de pixels das capturas (1 a 3). Com `2`, o Studio mostra imagens nítidas em telas retina; Base e Head usam sempre o mesmo valor. |
| `threshold` | `0.12` | Tolerância por canal RGB do `pixelmatch` (`0` a `1`). |
| `max_allowed_percent` | `0` | Percentual máximo tolerado antes de sinalizar alteração visual. |
| `fail_on_changes` | `false` | Se `true`, bloqueia o status `Morphix Visual Review` até receber `/morphix approve` ou `approval_label`. |
| `approval_label` | `morphix-approved` | Nome da label de aprovação visual na PR. |
| `scope` | `auto` | Quais componentes o diff compara: `auto` (todos até 40 stories; acima disso, os alterados), `changed` (só os alterados no git), `all` (todos) ou `affected` (só os alterados e os dependentes do grafo de impacto, sem teto de stories; exige `graph.enabled: true`, senão cai para `auto` com `MX-803`). Veja [docs/ci.md](docs/ci.md#grafo-de-impacto). |
| `affected_on_global` | `all` | Com `scope: affected`, o que comparar quando o tema ou um nome de `graph.globals` muda: `all` (todos) ou `readers` (só quem o grafo liga ao global). |

---

## Estrutura do Monorepo

```text
morphix/
├── packages/morphix_annotations/ # Anotações @Morphix, @Story e @MorphixTheme (Dart puro, sem Flutter)
├── packages/morphix/        # SDK Flutter (MorphixApp, MorphixKnobs, MorphixThemePreset) e CLI generate/serve/init/doctor/ci
├── studio/                  # Morphix Studio (React + TypeScript + Vite)
├── tools/visual-diff/       # Runner headless Playwright + pixelmatch (multi-tema + bounding-box contentDiffPercent)
├── action.yml               # GitHub Action (roda dart run morphix ci)
├── templates/               # Pipelines para Azure DevOps e GitLab CI
├── .github/workflows/
│   ├── ds-preview.yml       # Testes deste repositório + dogfooding da Action (uses: ./)
│   └── release-studio.yml   # Publica morphix-studio-dist.tar.gz e morphix-visual-diff.tar.gz em tags v*
└── docs/
    ├── assets/              # Capturas do Morphix Studio e diagramas SVG (Dark/Light) do README
    ├── diagrams/            # Gerador Node (generate.mjs) dos fluxogramas do README
    ├── ci.md                # Configuração da CI, destinos de preview, códigos MX-xxx e segurança
    ├── contracts.md         # Manifesto, postMessage Studio ↔ Flutter e layout dos previews
    ├── pr-compare.md        # Guia de validação visual em PRs e modos de comparação
    └── plans/               # Planos de evolução
```

---

## Execução Local

Para executar todos os exemplos e ferramentas deste repositório, use **Flutter (`stable`)**, **Dart `^3.11.4`** e **Node.js `22`**.

### Catálogo Flutter para desenvolvimento diário

O exemplo está no repositório externo. Ele usa uma versão publicada do Morphix fixada no seu `pubspec.yaml`; consulte o README do playground para atualizar a integração.

```bash
git clone https://github.com/pablostefan/morphix-ds-playground.git
cd morphix-ds-playground
flutter pub get
flutter test
dart run morphix serve
```

Para testar alterações locais do SDK com a configuração `morphix.yaml` da raiz,
clone o playground em `playground/` e crie `playground/pubspec_overrides.yaml`:

```yaml
dependency_overrides:
  morphix:
    path: ../packages/morphix
  morphix_annotations:
    path: ../packages/morphix_annotations
```

O CI fixa um commit do playground e usa esses mesmos overrides. Quando precisa
reconstruir a Base, o Morphix usa a configuração e, quando disponível, o SDK do
commit histórico. Repositórios externos ignorados pelo Git não são incluídos
automaticamente na worktree: se a Base histórica depender deles, é necessário
disponibilizar a versão correspondente ou usar uma prévia da Base publicada.
Sem uma Base disponível, a comparação visual pode ser ignorada.

### Morphix Studio em modo demo

```bash
cd studio
npm ci
npm run dev
```

O fluxo completo (Base × Head, diff e comentário) também roda fora de uma CI com `dart run morphix ci run`; as variáveis `MORPHIX_BRANCH` e `MORPHIX_BASE_BRANCH` descrevem a execução (veja [docs/ci.md](docs/ci.md)).

---

## Documentação Adicional

- [docs/ci.md](docs/ci.md) — Configuração da pipeline em cada CI, destinos de preview, códigos `MX-xxx` e segurança.
- [docs/pr-compare.md](docs/pr-compare.md) — Checklist de validação visual em Pull Requests, modos de comparação, atalhos e troubleshooting.
- [docs/contracts.md](docs/contracts.md) — Contratos de `morphix_manifest.json`, `postMessage` Studio ↔ Flutter e layout dos previews publicados.
- [Plugin para agentes](docs/agent-plugin.md) — instalação e diagnóstico no OpenCode, GitHub Copilot, Claude Code, Codex e ChatGPT desktop.
- [docs/plans/README.md](docs/plans/README.md) — Planos de evolução (grafo de impacto, IA nas PRs, comparação com Figma), auditados e prontos para execução por agentes.
- [packages/morphix/README.md](packages/morphix/README.md) — Referência do pacote Flutter `morphix` e seus comandos CLI.
