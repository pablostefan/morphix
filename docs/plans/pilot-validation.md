# Validação ampla de adoção

Checklist para a próxima rodada com um consumidor real do Morphix. O objetivo é observar as jornadas completas, registrar resultados reproduzíveis e separar validações reais de simulações. Não inclua nomes de organizações ou pessoas, URLs privadas, tokens, convites, payloads com dados pessoais ou outros segredos nas evidências.

## Estado conhecido

- GitHub Issues #30 e Azure Boards #1 foram exercitados e excluídos pelo fechamento. Revalidar apenas se mudar a integração ou o fluxo de suporte.
- Teams foi exercitado somente em `dry_run`; Slack foi adiado.
- Cobrança e Figma foram adiados.
- Os itens acima não contam como validação da rodada ampla nem como integração ativa.

## Checklist da rodada

### Adoção e primeira entrega

- [ ] **Instalação limpa:** seguir a documentação em um checkout novo, sem cache ou artefatos prévios. Registrar versões de Flutter/Dart, comandos e resultado; confirmar que a configuração fica funcional.
- [ ] **Segunda execução:** repetir os mesmos comandos sem limpar o ambiente. Confirmar que o resultado é estável, não duplica configuração e não altera arquivos inesperadamente; guardar o diff antes/depois.
- [ ] **Primeiro CI por provedor configurado:** abrir uma mudança pequena e segura no consumidor e acompanhar a execução desde o gatilho até o término. Registrar provedor, ref/SHA, link ou identificador da execução, jobs, status e duração, removendo dados privados.
- [ ] **Primeira publicação por provedor configurado:** verificar que o CI publicou os artefatos esperados para o SHA correto e que o Studio os carrega. Anexar manifesto e relatório redigidos ou seus hashes, links de artefato e capturas das telas relevantes. Não inferir sucesso de publicação a partir apenas de build local.

### Revisão por convite em celular

- [ ] Emitir um **convite real** para uma revisão de teste com backend ativo e abri-lo em celular. Cobrir carregamento, identidade do alvo e versão, evidência, comentários, resposta/ação permitida e retorno após atualizar a página.
- [ ] Conferir larguras de celular, orientação e teclado virtual; registrar modelo/viewport, navegador, tema, idioma e cada ação concluída.
- [ ] Guardar capturas sem dados pessoais e o resultado das chamadas relevantes com credenciais e identificadores sensíveis removidos. Fixtures ou interceptações locais não substituem esta etapa.

### Piloto autônomo de Produto e Design

- [ ] Entregar o link de revisão e a tarefa sem conduzir a navegação. Observar se participantes encontram a versão, comparam alterações e distinguem evidência, impacto e estado da revisão.
- [ ] Pedir que concluam uma revisão e registrem decisão/comentário. Anotar dúvidas, bloqueios, passos que exigiram ajuda e resultado, sem registrar nomes institucionais ou pessoais.
- [ ] Repetir a jornada em uma mudança pequena e outra com impacto visual ou de acessibilidade, se disponíveis. Preservar links/SHAs redigidos, capturas e notas de observação.

### Consulta de release, MCP, grafo e integrações no consumidor

- [ ] No consumidor, consultar uma RC real no Studio: confirmar RC/base, componentes e métricas de adoção, impactos e limites visuais; comparar os números com o relatório publicado para a mesma ref. Anexar links/SHAs e capturas.
- [ ] Consultar a mesma RC pelo MCP de leitura e comparar respostas com Studio/artefatos: componentes, dados ausentes e estado de comparação. Guardar chamadas e respostas redigidas, incluindo ferramenta e versão do cliente.
- [ ] Abrir o grafo do consumidor e seguir pelo menos uma relação de dependência até código/componente. Registrar a origem da relação, o alvo esperado e qualquer dependência que não apareça; anexar captura e consulta correspondente.
- [ ] Exercitar integrações habilitadas no consumidor de ponta a ponta e conferir o destino, conteúdo, deduplicação e falhas recuperáveis. Registrar execução e resultado sem copiar segredos ou dados privados.
- [ ] Marcar separadamente integrações não habilitadas, simuladas ou adiadas. `dry_run` comprova somente a geração local do conteúdo, não a entrega no provedor.

## Pacote mínimo de evidências

- [ ] Tabela de jornadas com data/hora e fuso, ambiente, ref/SHA, provedor, resultado e bloqueios.
- [ ] Links ou identificadores das execuções e publicações, mais logs pertinentes com segredos removidos.
- [ ] Capturas da instalação, revisão mobile, piloto, RC, MCP e grafo; cada captura identifica tela, viewport, tema e idioma.
- [ ] Relatório/manifesto publicados (ou hashes), respostas MCP redigidas e comparação com os valores exibidos no Studio.
- [ ] Lista explícita do que foi real, local, simulado, indisponível ou adiado; nenhuma etapa fica marcada como concluída apenas por evidência de outra jornada.

## Critério de conclusão

A rodada termina quando cada jornada aplicável tem evidência verificável e resultado registrado; falhas e itens adiados ficam explícitos, com responsável e próximo passo. Não tratar publicação local, `dry_run`, fixtures, checks verdes isolados ou evidência de uma jornada como comprovação das demais.
