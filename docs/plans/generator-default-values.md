# Plano: valores padrão no catálogo gerado

## Problema

O gerador copia expressões de valores padrão para o catálogo, mas o catálogo tem seu próprio escopo de imports. Uma função ou constante que funciona no arquivo do componente pode não existir nesse escopo, impedindo a compilação da prévia. Valores privados e imports com prefixos ou conflitos exigem atenção. A disponibilidade de um nome não deve ser presumida a partir de seu texto.

O CI também apontou uma falha separada em `morphix_param_types_test.dart`: o teste espera o título literal, mas o gerador agora cria um controle editável para ele.

## Etapas

1. **Reproduzir e delimitar.** Criar uma fixture Flutter mínima que importe uma função e uma constante de outro arquivo, use-as como valores padrão e gere o catálogo. Analisar ou compilar o catálogo gerado e confirmar a falha antes da correção. Verificar também valores no mesmo arquivo, privados e imports com prefixo; registrar o comportamento existente de stories e propriedades editáveis.
2. **Definir o tratamento seguro.** Priorizar omitir argumentos opcionais quando for possível deixar o próprio construtor aplicar o padrão sem alterar o comportamento. Para controles que precisam do valor inicial ou expressões explícitas de `@Morphix`, investigar a resolução de nomes e imports no gerador textual atual. Preservar aliases, prefixos, imports condicionais e conflitos; não copiar imports cegamente. Para expressões que não possam ser resolvidas com segurança, produzir diagnóstico claro e orientado à correção, em vez de gerar Dart inválido. Confirmar que a abordagem não adiciona dependências pesadas ao SDK e mantém suporte ao Flutter 3.24 / Dart 3.5.3.
3. **Implementar no gerador.** Aplicar a solução no ponto compartilhado de construção de argumentos e controles, preservando valores explícitos de `@Morphix`, stories, callbacks, enums e valores literais. Tratar parâmetros posicionais e nomeados conforme as regras de Dart, sem tentar acessar símbolos privados de outra biblioteca.
4. **Corrigir a falha independente do CI.** Revisar a intenção de `morphix_param_types_test.dart` e atualizar a expectativa do título para o controle editável, mantendo a verificação dos demais tipos e do valor inicial correto.
5. **Validar e revisar.** Executar os testes direcionados e analisar ou compilar a fixture gerada; cobrir callback e constante externos, aliases ou conflitos, valor privado, literais e argumentos explícitos. Rodar `flutter analyze` e a suíte de testes de `packages/morphix`, incluindo a versão mínima suportada quando disponível. Após o push, conferir os checks das PRs e a prévia da PR de exemplo.

## Critérios de conclusão

- O catálogo da fixture com símbolos externos compila e respeita os padrões do componente; casos não suportados têm diagnóstico claro.
- Propriedades editáveis, stories e argumentos explícitos mantêm o comportamento esperado.
- Os testes e análises aplicáveis passam, incluindo o teste que falhou no CI; resultado da execução remota registrado na PR.
- Nenhuma garantia de suporte universal é assumida sem teste para o caso correspondente.

## Fora do escopo

Redesenho do Studio, alterações no protocolo do MCP e adição de um analisador pesado como dependência do SDK.
