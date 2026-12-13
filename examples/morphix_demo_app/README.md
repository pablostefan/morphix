# Morphix Demo App — POC S0

App Flutter separado, que consome o pacote `morphix_ds_playground` do repositório externo [morphix-ds-playground](https://github.com/pablostefan/morphix-ds-playground), fixado a um commit no `pubspec.yaml`. Demonstra um catálogo de produtos fictícios, reserva com formulário e confirmação. O repositório é em memória, a fixture controla todos os estados, falhas e perfis, e nenhuma operação de rede ou dado pessoal real é necessário. Esta POC não altera o SDK, não é um runner de flows de produção e não implementa um gate de PR.

## Executar

A partir da raiz do Morphix:

```bash
cd tools/visual-diff
npm ci
node node_modules/playwright-core/cli.js install chromium
cd ../../examples/morphix_demo_app
flutter pub get
flutter analyze
flutter test
flutter build web --no-web-resources-cdn
node tool/probe.mjs
```

Em Linux, é possível instalar também as dependências de sistema necessárias ao Chromium com `node node_modules/playwright-core/cli.js install --with-deps chromium`. O workflow `.github/workflows/screen-flow-probe.yml` (manual ou PR com alterações na POC) executa esse procedimento em Linux, independente do gate de PR, e retém o relatório e as capturas, inclusive quando a POC falha. Não é necessário instalar outro runner: o script reutiliza Playwright e o comparador de PNG de `tools/visual-diff`.

Por padrão o probe abre o Chromium instalado pelo Playwright. Em uma máquina com Chromium compatível já instalado, configure `MORPHIX_CHROMIUM_PATH` com o caminho do executável.

Para exploração interativa, a partir deste diretório:

```bash
flutter run -d chrome
```

## Fixtures

Os parâmetros são passados na query string da URL do app:

| Parâmetro | Valores | Padrão |
| --- | --- | --- |
| `state` | `success`, `loading`, `empty`, `error` | `success` |
| `failFirst` | `true` para falhar na primeira reserva; `false` para sucesso imediato | `false` |
| `theme` | `light`, `dark` | `light` |
| `brand` | `standard`, `plum` | `standard` |
| `textScale` | de `1` a `2` | `1` |
| `regression` | identificadores da tabela abaixo | `none` |

Exemplo: `/?state=success&failFirst=true&theme=dark&textScale=2`. O carregamento da fixture exibe progresso fixo (não depende de timer). A fonte local é declarada também como família Roboto no `FontManifest` para impedir que CanvasKit precise buscar a fonte padrão remotamente; o carregamento explícito com `FontLoader` é condição para o app exibir `catalog.title`. O reset recria o estado do formulário e limpa o contador de tentativas do repositório.

## Protocolo de medição

O probe abre um servidor HTTP apenas em loopback, bloqueia requisições externas e service workers, exige a árvore semântica do Flutter e usa `flt-semantics-identifier` combinado com roles acessíveis. Não existe fallback para coordenadas ou textos traduzidos. Os perfis são:

| Perfil | Viewport (CSS px) | Tema | Text scale | Marca |
| --- | --- | --- | --- | --- |
| `phone-light` | 390 × 844 | claro | 1 | standard |
| `phone-dark` | 390 × 844 | escuro | 1 | standard |
| `small` | 320 × 568 | claro | 2 | standard |
| `tablet-plum` | 800 × 1024 | claro | 1 | plum |

Escala de pixels do dispositivo 1, locale en-US e mesmo build CanvasKit em todos os casos. São cinco contextos independentes por perfil, com checkpoints `initial`, `modal`, `invalid`, `error`, `confirmation`, `back` e `reset`. Além desses fluxos, o probe verifica fixtures `loading`, `empty` e `error`/retry. A captura exige a condição semântica correspondente ao passo e duas imagens consecutivas idênticas, em até 20 tentativas. O relatório registra PNG, bytes, hash, tempo de captura, duração de cada passo e falhas de console/rede, além dos hashes do app e da fonte, a revisão da engine e a versão do Chromium.

O critério inicial é conservador: pixelmatch com `threshold: 0` e `includeAA: true` (diagnóstico, não limiar de produção). Todas as 112 comparações intra-perfil previstas devem ter zero pixels divergentes, e cada regressão deve ser detectada pela evidência esperada. Um timeout genérico, crash ou erro de infraestrutura não é evidência de regressão funcional.

| Regressão | Evidência exigida |
| --- | --- |
| `padding` | diff de pixels em `initial` |
| `clippedButton` | diff em `initial` de 320 px, nenhuma diferença na largura 390 px |
| `brokenRoute` | `initial` idêntico e ausência da confirmação após retry |
| `missingSelector` | ID do botão alterado, mesmo texto, seletor esperado não encontra o alvo |
| `emptyData` | estado vazio no lugar do formulário |
| `eternalLoading` | loading no lugar do erro/continuação da reserva |
| `wrongModal` | ID de título errado no diálogo |
| `missingFont` | marcador de erro da fonte e ausência da tela pronta |

Os resultados ficam em `build/probe/run-*/report.json`, com PNGs nas pastas respectivas. `accepted: true` só significa que todo esse experimento passou. A execução retorna código não zero em caso de reprovação ou infraestrutura indisponível.

## Resultado local até 11/12/2026

- Flutter **3.50.2**, Dart **3.14.2**, engine **243fd89367**: `flutter analyze` sem problemas; **20 testes** aprovados; `flutter build web --no-web-resources-cdn` aprovado. Os testes incluem layout estreito com text scale 2, scroll, formulário inválido, erro/retry, confirmação, back/reset, diálogo e as regressões deliberadas. Também demonstram disparo de ações Flutter Semantics (`tap` e `setText`) pelo nó identificado, sem coordenadas.
- O Chromium local não conseguiu iniciar neste ambiente macOS por uma restrição de acesso do sistema (`bootstrap_check_in ... Permission denied (1100)`); Chrome instalado também encerrou antes de abrir o app. O último probe gerou relatório com `accepted: false`, `runs: []`, `stability: []` e `regressions: []`.
- Em 11/12, a nova tentativa sem override falhou antes de abrir o app: o Playwright esperava Chromium headless shell revisão 1255, ausente do cache local. O relatório também não contém execuções ou medidas.
- Em 11/12, alternativa: o navegador integrado abriu o build Web servido por HTTP em loopback. Smoke test interativo passou: modal/fechar, e-mail inválido, reserva com falha simulada, retry, confirmação, back e reset. O DOM expôs identificadores `flt-semantics-identifier` como `catalog.email`, `catalog.submit` e `catalog.product.notebook`; ações por acessibilidade funcionaram sem coordenadas.
- **Não há ainda medidas de pixels, tempos ou bytes de captura, nem aceite completo no Chromium automatizado.** O build e os testes Flutter não são substitutos de uma execução Web bem-sucedida. Repetir o probe em ambiente com Chromium autorizado (por exemplo, o workflow manual) antes de declarar aceite S0, escolher limiares de produção ou decidir entre Playwright e um adapter Flutter para ações.
- Mesmo quando a POC Web passar, ela não comprova funcionamento em iOS/Android nativos. Essa validação permanece na POC S4.
