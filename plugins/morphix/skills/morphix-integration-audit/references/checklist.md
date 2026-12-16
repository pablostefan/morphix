# Checklist de integração

Use a tabela como roteiro. Marque cada linha com `validado`, `configurado sem teste`, `pendente` ou `fora do escopo`, e anote a evidência.

Aplique os limites de leitura, isolamento e anonimização da skill em todas as etapas. Use apenas os itens relevantes para a configuração do time.

## 1. Projeto e compatibilidade

- [ ] Pacote Flutter responsável identificado em um monorepo.
- [ ] `pubspec.yaml`, lockfile, `morphix.yaml` e CI localizados.
- [ ] Flutter e Dart registrados, incluindo a versão usada pela CI.
- [ ] Constraints e versão/ref do Morphix são compatíveis.
- [ ] Temas, marcas, fontes, assets, localização e dependências de prévia documentados.

## 2. Configuração e catálogo

- [ ] Se o DS importa anotações em `lib/`, `morphix_annotations` está em `dependencies`. Confira a compilação de um app consumidor em ambiente isolado ou registre a verificação como pendente.
- [ ] `dart run morphix doctor --json` executa ou a falha foi registrada.
- [ ] Catálogo foi gerado em cópia temporária ou sua origem foi conferida.
- [ ] Há componentes com propriedades editáveis.
- [ ] Há pelo menos uma página com `@MorphixPage` quando o item ocupa a tela.
- [ ] Há pelo menos um fluxo com avanço, retorno e estado inicial determinístico.

## 3. Prévia e PR

- [ ] Branch padrão/base publicada com SHA conhecido.
- [ ] Head ou PR de teste publicada com SHA conhecido.
- [ ] Antes e Depois mostram a mesma variação e viewport.
- [ ] Componente novo é distinguido de componente sem comparação.
- [ ] Página, fluxo e componente carregam sem captura vazia.
- [ ] Falha de renderização, timeout e cobertura parcial são visíveis.
- [ ] Comentário, link da prévia e status do gate apontam para a mesma execução.

## 4. Qualidade e histórico

- [ ] Acessibilidade foi executada em um item representativo.
- [ ] Grafo tem um consumidor conhecido e não depende de anotações para todos os usos.
- [ ] Limites visuais distinguem regressões, achados preexistentes e cobertura parcial.
- [ ] Governança/depreciações distingue achado novo, preexistente e análise indisponível.
- [ ] Duas RCs ou duas versões foram comparadas quando cortes estão habilitados.
- [ ] Relatórios antigos não são tratados como baseline completa sem evidência.

## 5. Plugin, MCP e canais

- [ ] Cliente usado pelo time foi identificado.
- [ ] Skills e MCP disponíveis conforme o cliente. Copilot CLI e Claude Code incluem o MCP no plugin, OpenCode usa o instalador e Codex registra o servidor separadamente.
- [ ] Ferramentas listadas e consulta de componente conhecida respondem.
- [ ] `unavailable`, `stale`, repositório sem `origin` e permissões insuficientes foram tratados.
- [ ] Simulação do Teams e evidência de entrega prévia foram avaliadas separadamente, sem envio.
- [ ] Nenhum segredo aparece em logs, commits, artefatos ou relatório.

## Registro de cada achado

Registre cada problema com os campos abaixo.

- severidade e eixo (`configuração`, `renderização`, `acessibilidade`, `MCP`, `canal`);
- ambiente, cliente, viewport, tema, idioma e alias da versão;
- passos mínimos para reproduzir;
- esperado e observado;
- descrição anonimizada da evidência e código de erro, se houver;
- impacto para o time;
- sugestão de correção, sem aplicar a mudança;
- status da evidência e o que ainda falta confirmar.
