# AGENTS.md

Guia curto para agentes de código (Antigravity, Claude Code, Cursor, Codex) neste repositório.

## O que é

Morphix: SDK Flutter (`@Morphix`, `@Story`, knobs, CLI `generate | init | doctor | ci`) + Morphix Studio (React, compara Base × Head) + pipeline de PR (`dart run morphix ci run`, `action.yml`) com diff de pixels, comentário e gate.

## Mapa

| Pasta | Conteúdo |
| --- | --- |
| `packages/morphix/` | SDK e CLI. `lib/src/generator/` (scanner de texto, catálogo escondido), `lib/src/ci/` (pipeline de PR), `lib/src/ui/` (app de catálogo) |
| `packages/morphix_annotations/` | Anotações `@Morphix`, `@Story`, `@MorphixTheme` |
| `packages/morphix_mcp/` | Servidor MCP só leitura (stdio) e `report`; isolado, não é dependência de `packages/morphix` |
| `studio/` | Morphix Studio (Vite + React + TypeScript) |
| `tools/visual-diff/` | Runner Node (Playwright + pixelmatch) que gera `morphix-diff/report.json` |
| [morphix-ds-playground](https://github.com/pablostefan/morphix-ds-playground) | DS externo para integração e prévias |
| `templates/` | Pipelines para Azure DevOps e GitLab |
| `docs/` | Documentação (em português). `docs/ci.md` tem config, códigos `MX-xxx` e segurança |
| `docs/plans/` | **Planos de evolução auditados e executáveis. Comece por [docs/plans/README.md](docs/plans/README.md); a divisão por modelo está em [docs/plans/execution.md](docs/plans/execution.md).** |

## Comandos

```bash
cd packages/morphix && flutter pub get && flutter analyze && flutter test
cd studio && npm ci && npm test && npm run build
cd tools/visual-diff && npm ci && npm test
cd packages/morphix_mcp && dart pub get && dart analyze && dart test
```

O CI (`.github/workflows/ds-preview.yml`, job `checks`) roda todos eles; o job `morphix` faz dogfooding da action (`uses: ./`).

## Regras

- Na orquestração Codex, use a versão mais recente de cada família e a skill `orchestrate` como padrão em todas as tarefas do projeto. Delegue trabalhos muito simples ao Luna/high. Para as demais tarefas, use Sol/medium por padrão. Sempre que usar Luna, escolha esforço alto. A meta de economia de 20% é experimental e mantém a qualidade como prioridade.

- **QA de funcionalidades antes da publicação.** Após implementar uma funcionalidade, peça ao chat Tester que valide a versão local. Informe o caminho do checkout, a branch, o comportamento esperado e os testes já executados. Aguarde o OK explícito do Tester antes de fazer push ou abrir a PR. Encaminhe falhas ao Fixer e solicite novo teste após correções ou mudanças funcionais. Se o Tester estiver indisponível, mantenha a entrega local e avise o usuário. A aprovação de QA não substitui os checks da CI nem autoriza merge por si só.

- **Preflight Git obrigatório, sem exceção:** antes de investigar ou modificar código, criar branches, delegar, commitar ou publicar, confira `git status -sb`, execute `git fetch --prune origin` e compare a branch atual com seu upstream remoto e com `origin/main` (ou a branch padrão do repositório). Atualize a branch de trabalho de forma segura, preservando mudanças locais; não use reset destrutivo, force-push nem sobrescreva trabalho alheio. Se houver divergência, conflitos, trabalho local não salvo ou restrição de acesso, resolva/avise antes de implementar. Repita a conferência antes de publicar.

- Código e identificadores em inglês. A UI do Studio é bilíngue: o texto-fonte fica em inglês e o dicionário PT-BR (padrão) está em `studio/src/lib/pt.ts`, usado via `useT()`; todo texto novo precisa de entrada no dicionário. Documentação em português.
- Ao alterar a UI do Studio (`studio/`), siga os padrões visuais e de UX documentados em `docs/studio-design-system.md` (tokens, seleção única, `appearance: none` + `::picker-icon { display: none; }`, sem underline laranja em pills/abas).
- `morphix.yaml` é lido por um parser próprio (`packages/morphix/lib/src/ci/ci_yaml.dart`): mapas aninhados e listas de escalares, **sem lista de mapas**.
- Não adicionar dependências pesadas a `packages/morphix` (é dev_dependency do app de quem usa). Ferramentas com `package:analyzer` rodam isoladas (ver `docs/plans/impact-graph.md`).
- O Studio aceita só `schemaVersion: 1` no manifest e no relatório: mudanças de formato são aditivas.
- Erros do pipeline usam `MorphixCiError` com código `MX-xxx` (`ci_errors.dart`) e não derrubam o diff visual quando são de um eixo opcional.
- Ferramenta ainda não lançada: sem preocupação com versionamento ou tags; documentação usa `ref: main`.
- Subagentes do Claude Code para os planos: `.claude/agents/` (architect e reviewer em Opus, implementer em Sonnet, scout em Haiku).
- Antigravity: regra em `.agents/rules/`, skills em `.agents/skills/` (implementar tarefa, revisar fase, batedor). Este `AGENTS.md` já é carregado sempre.

## Coordenação proativa

- Conduza cada entrega autorizada até a publicação. Ao iniciar ou retomar, confira PRs abertas, pendências do Tester e o [roadmap](docs/plans/roadmap.md). Não espere que o usuário avise que os checks terminaram ou peça a próxima etapa.
- Após o OK do Tester para a versão de uma funcionalidade, publique a PR, acompanhe o CI e investigue falhas. Coordene correções com o Fixer e retestes com o Tester. Com os checks verdes, sem bloqueios e dentro da autorização do usuário, integre o commit validado, confira a main e verifique o resultado publicado. Preserve PRs de teste e rascunhos que devam ficar abertos.
- Mantenha o Tester ativo também nas funcionalidades já entregues que ainda não tenham validação registrada. Cruze o roadmap e as evidências de QA, priorize risco e uso real e encaminhe lotes pequenos sem duplicar testes. Registre versão, cenário, resultado e lacunas. Dê precedência aos retestes que bloqueiam entregas.
- Enquanto aguarda, avance em trabalho independente. Escolha a próxima tarefa pelo impacto, pelas dependências e pelas prioridades acordadas. Informe o que foi entregue, a evidência e o que vem a seguir. Peça uma decisão apenas quando faltar autorização, houver risco relevante ou o escopo estiver ambíguo. Respeite itens adiados e o trabalho de outros chats.

## QA e correções

- Siga [o fluxo de qualidade](docs/testing/README.md). Para testar ou retestar, use `morphix-qa`. Para corrigir defeitos, use `morphix-fix`. As duas skills estão em `.agents/skills/`.
- Toda correção deve incluir teste de regressão e registro da causa, prova antes/depois e prevenção em [regressões](docs/testing/regressions.md). Se a automação for inviável, documente o motivo e o roteiro manual. A validação final cabe ao QA independente.
