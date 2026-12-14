# Revisão por Produto e Design

**Estado:** primeira melhoria visual implementada; fase 5 (solicitações com conversa, ciclo de vida, evidência e resumo único) implementada, pendente de validação com Produto e Design (ver [handoff da fase 5](phase-5-handoff.md)). Este plano complementa [páginas e fluxos](pages-flows-a11y.md) e [telas e fluxos](screens-and-flows.md).

## Objetivo

Permitir que pessoas de Produto e Design abram uma prévia, interajam com os cenários, comparem antes e depois e registrem uma decisão visual sobre uma alteração sem conta no GitHub ou conhecimento de PR, branch, commit ou CI. A equipe de desenvolvimento continua responsável pela integração do código.

## Experiência visual: diagnóstico inicial

As capturas enviadas pelo Pablo mostram uma área de descrição e seleção de estados ocupando espaço acima da comparação, um painel **Props** que não oferece ação no estado selecionado e informações técnicas como Base, Head, branch, identificador e tempo de carregamento com destaque. A comparação acaba dividindo a atenção com esses elementos. O estado **Error** selecionado parece representar um cenário da tela; a imagem, por si só, não comprova uma falha real de carregamento. A ausência da tela na versão anterior também aparece como mensagem técnica, apesar de a alteração ser apresentada como componente novo.

Esses exemplos são ponto de partida: revisar a interface completa com Produto e Design para identificar conteúdo repetido, controles sem uso e outras barreiras, sem presumir que as capturas cobrem todo o Studio.

## Direção de experiência

- **Comparação em primeiro plano:** priorizar a área útil das telas, contraste, espaçamento e hierarquia. Apresentar “Antes” e “Depois” de modo imediatamente compreensível; manter modos de comparação e ações úteis acessíveis, sem várias barras competindo pela atenção.
- **Uma organização clara para cenários e propriedades:** avaliar levar descrição e seleção de estados para o painel lateral junto às propriedades, como sugerido pelo Pablo. Cenários e propriedades editáveis são coisas diferentes: manter ambos identificáveis, disponíveis e sem duplicação. Evitar abrir um painel vazio quando não há propriedade editável; oferecer acesso claro ao cenário interativo quando existir.
- **Interação compreensível:** permitir editar e restaurar propriedades quando disponíveis, distinguir cenário fixo de controles ainda carregando e explicar quando uma propriedade só afeta um dos lados da comparação.
- **Prévia com aparência de aplicativo:** dar às telas de celular uma apresentação coerente com suas dimensões e proporções, com tratamento visual de dispositivo quando ajudar, sem cortar conteúdo ou prejudicar interação, rolagem e acessibilidade. A apresentação não deve sugerir que uma prévia web equivale a um teste em aparelho real.
- **Linguagem orientada à tarefa:** mostrar nomes e estados compreensíveis para Produto e Design; colocar branch, SHA, tempos, diagnósticos e outros detalhes técnicos sob demanda, preservando-os para quem precisa investigar.
- **Estados claros:** tela nova deve indicar que não existe versão anterior e destacar a versão disponível; tela removida deve explicar a situação inversa. Distinguir cenário de erro do aplicativo de falha real na prévia. Carregamento, falha, ausência e conteúdo parcial devem ser inequívocos e não parecer aprovação de algo que não foi visto.
- **Sistema visual consistente:** redesenhar hierarquia, tipografia, cores, componentes e densidade como uma interface de produto coesa. Considerar contraste, navegação por teclado, leitor de tela, tamanhos de janela e adaptação para telas menores.
- **Decisões transparentes:** tornar claros o escopo e a consequência de “marcar como revisado”, “aprovar” e “solicitar ajustes”. O marcador atual é progresso pessoal por componente, guardado na sessão do navegador; ele não é uma decisão compartilhada. Definir se a futura decisão cobre toda a alteração ou cenários designados e mostrar essa cobertura antes de confirmar.

## Fluxo desejado

1. A pessoa desenvolvedora compartilha um link de revisão com contexto da mudança e cenários relevantes.
2. Produto e Design abrem a prévia, navegam por telas e estados e veem o antes e depois com linguagem simples. Ausência ou falha de uma prévia deve ser informada claramente.
3. Cada revisor pode aprovar a alteração visual ou solicitar ajustes com uma justificativa. A interface explica o que a decisão significa e confirma o resultado.
4. O Morphix associa a decisão à alteração e à versão exata revisada, informa o resultado à equipe e atualiza o status correspondente na PR. Uma nova versão invalida ou exige nova confirmação da decisão anterior; links vencidos e prévias removidas precisam ter uma mensagem clara.

## Aprovação e segurança

- A decisão no Morphix é **aprovação visual**, não uma aprovação nativa de review do GitHub. Um check de status pode refletir a decisão visual e ser exigido para mesclar, se configurado no repositório. Regras do GitHub que exigem aprovação nativa de usuários autorizados continuam exigindo essa aprovação; o Morphix não deve fingir substituí-la.
- O gate atual usa uma aprovação genérica que pode liberar outros eixos. A futura decisão externa precisa de status próprio ou escopo visual separado: não pode aprovar Figma, fuzz, acessibilidade ou outros bloqueios técnicos. Quando a nova política visual for obrigatória, uma aprovação genérica anterior não a satisfaz automaticamente.
- Vincular no servidor a decisão ao repositório, à PR, às versões exatas de Antes e Depois e aos artefatos realmente exibidos. URLs de prévia por branch e parâmetros de cache não congelam artefatos. Se qualquer lado mudar, a publicação estiver em andamento ou o link estiver desatualizado, apresentar uma versão preservada verificável ou pedir atualização antes de permitir uma decisão.
- Definir quem pode votar, como verificar identidade e permissão, quem pode configurar a política, quantas aprovações são necessárias e como tratar pedidos de ajustes, revogação e alterações simultâneas. Não confiar apenas na posse de um link para autorizar uma aprovação.
- Cada decisão deve registrar pessoa, data, resultado, justificativa quando aplicável e versão revisada, com histórico auditável. O serviço responsável deve verificar permissões e versão no servidor e usar credenciais de integração com permissões mínimas, nunca expostas no navegador. Falha de integração deve ficar visível e não resultar em aprovação silenciosa.
- Não presumir que o login seja o obstáculo: a escolha de identidade e a política de acesso pertencem à organização. Avaliar proteção das prévias e dos dados exibidos de acordo com o ambiente.
- A prévia executa código da alteração; na implementação futura, isolar sua origem da interface de decisão, validar mensagens entre janelas e proteger também assets e relatórios. Uma prévia não confiável não pode ler credenciais nem registrar votos em nome da pessoa.

## Situação atual e limites

O Studio já oferece comparação visual e o pipeline publica prévias; os destinos disponíveis incluem GitHub Pages, bucket e artifact. O artifact não fornece link de prévia na PR, e o acesso ao destino depende da infraestrutura escolhida. Atualmente a prévia da branch é removida quando a PR fecha. O gate existente usa uma aprovação única para a PR inteira, por label ou comando no GitHub; não há neste plano a suposição de que ele já receba decisões externas.

### Progresso

- Implementado: rótulos **Antes** e **Depois** nos painéis e modos da comparação interativa, com traduções e nomes acessíveis; branch e SHA permanecem visíveis com menor destaque. A comparação por pixels ainda usa Base e Head.
- Verificação: testes do Studio (104 testes) e build passaram.
- Pendente: melhorar a apresentação das telas; validar a experiência com Produto e Design; definir e implementar a aprovação visual compartilhada. A melhoria inicial não implementa nem valida esse fluxo de aprovação.
- Implementado localmente: descrição e seleção de variações e exemplos na aba Propriedades, liberando espaço para a comparação. Variações geradas expõem propriedades editáveis com seus próprios valores iniciais; exemplos personalizados mantêm apenas os controles que disponibilizam.
- Direção acordada: apresentar primeiro o componente, suas **variações e estados** e as **propriedades** disponíveis. Ao selecionar uma variação, iniciar a prévia e os controles com os valores correspondentes; permitir editar e restaurar esses valores sem exigir que a pessoa encontre o Playground. Manter a comparação Antes × Depois coerente com os controles de cada versão.
- Stories continuam como conceito interno. Na interface, tratar exemplos personalizados, como texto longo, como **exemplos** ou **cenários**, sem sugerir que todos são variações do componente. Quando um exemplo não permitir editar uma propriedade, explicar a limitação e não mostrar um controle que não funcione.
- Pendente: validar o fluxo com Produto e Design, incluindo casos com versões diferentes na comparação e acessibilidade por teclado e leitor de tela.

## Etapas propostas

1. **Descoberta:** observar uma revisão real com Produto, Design e desenvolvimento; identificar cenários, permissões e como a decisão deve afetar a entrega. Confirmar se o resultado desejado é um check visual obrigatório ou apenas informativo.
2. **Desenho e protótipo:** mapear a interface inteira, classificar informações por utilidade e eliminar repetições; explorar a reorganização do painel e a apresentação de telas e comparação. Definir jornada, textos, estados de erro, política de votação e integração segura com o gate. Validar um protótipo com pessoas de Produto e Design sem familiaridade com GitHub, incluindo comparação, mudança de cenário, tela nova e decisão visual. Comparar as opções de hospedagem e identidade existentes na empresa antes de escolher infraestrutura.
3. **Implementação posterior:** aproveitar Studio e publicação atuais; implementar o registro e a integração de decisões na camada responsável, preservando o gate existente e as regras nativas do GitHub. Planejar retenção de histórico separadamente da vida útil da prévia.
4. **Piloto:** acompanhar revisões reais, medir conclusão e compreensão do fluxo, testar permissão negada, nova versão após aprovação e falha de comunicação com GitHub.

## Solicitações de ajuste na revisão visual (fase 5)

A pessoa revisora pode clicar em um ponto ou arrastar para marcar uma região e escrever o pedido na caixa de texto. Para um pedido geral, pode abrir a mesma caixa sem marcar a prévia. As duas opções geram solicitações com o mesmo histórico e visibilidade.

- Registrar a versão, o componente ou tela, o cenário, a etapa do fluxo quando disponível e o lado da comparação. Para marcações, guardar coordenadas proporcionais à imagem e preservar a evidência original. Sinalizar quando a versão mudar.
- Atualizar o resumo na PR com o texto, o estado e um link direto para cada pedido. Expor os mesmos registros e evidências pelo MCP somente para leitura, com filtro de pendências por PR.
- Desenvolvimento responde e indica o ajuste. A pessoa revisora confirma a resolução ou reabre o pedido. Um novo commit não resolve pedidos automaticamente.
- Validar permissões no servidor e limitar e sanitizar o conteúdo. Comentar, resolver ou consultar pelo MCP não concede aprovação nem libera bloqueios técnicos.

### Primeira entrega por convite

[Configuração e limites](../review.md). A integração opcional oferece convite por PR aberta, comentário geral ou marcado, aprovação visual informativa, histórico da versão e consulta de solicitações pelo MCP. O mesmo link acompanha os commits, mas cada aprovação vale apenas para as revisões avaliadas. Fechamento e merge encerram o convite. Reabrir a PR exige outro link. O prazo em dias é opcional. O convite é uma credencial compartilhável e não comprova identidade pessoal.

**Fase 5 implementada** ([detalhes](phase-5-handoff.md)): respostas, ciclo de vida (pendente, para validar, resolvida, reaberta), filtros e contadores, resumo único na PR, imagem original em R2 opcional e `morphix_review_threads` no MCP. Papel pelo convite (revisão ou desenvolvimento) e nome opcional, sem identidade verificada. O piloto com pessoas de Produto e Design segue pendente.

## Critérios de aceite

- Uma pessoa autorizada, sem acesso ao GitHub, consegue abrir a prévia, entender a alteração, testar os cenários e aprovar visualmente ou solicitar ajustes.
- Em teste com Produto e Design, participantes identificam sem orientação o que mudou, alternam cenários e reconhecem tela nova ou removida. A comparação recebe a maior parte da atenção visual, e informações técnicas ficam disponíveis sem dominar a revisão.
- A apresentação de telas mantém proporção, legibilidade e interação em janelas suportadas; cenários de erro não são confundidos com falhas da prévia. Controles continuam acessíveis por teclado e leitor de tela.
- A pessoa consegue editar e restaurar propriedades disponíveis e entende quando uma mudança se aplica a apenas um lado. O progresso pessoal fica distinto da decisão compartilhada e seu escopo é apresentado antes da confirmação.
- A decisão aparece para desenvolvimento e fica vinculada à versão exata revisada; não vale para uma versão posterior sem nova confirmação.
- Mudanças em qualquer lado, republicação durante a revisão e links antigos não geram aprovação de artefatos diferentes dos exibidos. Aprovação visual não libera bloqueios técnicos e código da prévia não consegue votar em nome do usuário.
- Uma pessoa não autorizada não consegue registrar decisão; falhas, ausência de prévia e expiração são comunicadas sem aprovação indevida.
- A configuração deixa explícito se a decisão é informativa ou participa do gate, e as exigências de aprovação nativa do GitHub permanecem claras.

## Decisões pendentes

- Aprovação visual obrigatória ou informativa? Quais papéis, quantas pessoas e quais condições de bloqueio?
- Qual identidade, infraestrutura e política de acesso cada organização utilizará?
- Onde ficam as decisões e por quanto tempo, inclusive após o fechamento da PR? Como tratar reabertura e nova versão?
- Como o convite e as notificações chegam aos revisores sem pressupor GitHub?
