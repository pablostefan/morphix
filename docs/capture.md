# Captura local e mapas de fluxo

O piloto gera PNGs das telas da fixture Flutter e um mapa HTML navegável a partir dos arquivos `.flow.yaml`. A execução é local e offline: não inicia o app bancário, não acessa serviços reais e não executa operações. Use somente fixtures, contas e conteúdo fictícios.

## Executar o piloto Pix

Requisitos do exemplo: Flutter 3.50.2 e dependências locais já declaradas em [`examples/capture_pix/pubspec.yaml`](../examples/capture_pix/pubspec.yaml). A partir da raiz do checkout:

```sh
cd examples/capture_pix
flutter pub get
dart run morphix capture --flow pay_pix --profile phone_pt
```

O comando roda `flutter test --no-pub` no teste de captura e grava uma nova execução em `.morphix/captures/`. A saída mostra o caminho do `index.html`; abra esse arquivo localmente para ver o fluxo, os PNGs e os metadados. Cada execução recebe uma pasta própria. As telas são capturadas uma vez, mesmo quando aparecem em mais de uma etapa.

Para capturar somente a tela da etapa `review`:

```sh
dart run morphix capture --flow pay_pix --profile phone_pt --step review
```

`--step` recebe o ID da etapa no YAML, não o ID da tela. A imagem continua identificada pela tela `payment_ui/review/pix_ready`.

## Criar mapas

Um mapa sem imagens é útil para revisar a ordem e as transições antes de capturar:

```sh
dart run morphix map --flow pay_pix
```

Para montar uma segunda jornada só com YAML, sem executar captura, use o fluxo `retry_pix`:

```sh
dart run morphix map --flow retry_pix
```

Para reutilizar PNGs de uma execução anterior, passe explicitamente a pasta daquela execução. Copie o caminho exibido pelo comando de captura:

```sh
dart run morphix map --flow retry_pix --from ".morphix/captures/pay_pix-<execucao>"
```

Substitua `<execucao>` pelo sufixo real da pasta. `--from` aponta para a pasta que contém `index.json` e `images/`, não para `index.html`. O mapa mantém a proveniência da captura original; não representa uma nova execução nem valida navegação real. O comando confere os hashes e associa os IDs. A escolha da execução de origem é explícita. Verifique se o cenário, o tema e o perfil atendem à nova jornada. Etapas sem imagem aparecem como pendentes.

Todos os comandos aceitam `--dir <pacote>` para indicar o diretório do exemplo que contém `flows/`. A saída fica em `<pacote>/.morphix/captures/`.

## Contrato dos fluxos

Cada arquivo `flows/**/*.flow.yaml` define um fluxo independente. O exemplo principal está em [`examples/capture_pix/flows/payments/pay_pix.flow.yaml`](../examples/capture_pix/flows/payments/pay_pix.flow.yaml), e a jornada alternativa em [`retry_pix.flow.yaml`](../examples/capture_pix/flows/payments/retry_pix.flow.yaml).

- `schemaVersion: 1`, `id` e `title` identificam o documento. IDs aceitam letras ASCII, números, `_` e `-`.
- `order` lista cada ID de etapa exatamente uma vez e determina a apresentação no mapa.
- `steps` associa cada etapa a `title`, `screen` e a um mapa de `actions`, ou a `end: true`.
- `screen` usa o formato estável `pacote/página/estado`, por exemplo `pix/recipient/selected`. Mantenha esses IDs independentes dos títulos visíveis.
- Cada action tem `label` e `to`, sendo `to` o ID de destino. Ações podem voltar, repetir ou desviar. Toda etapa precisa ser alcançável e conseguir chegar a um fim.
- O parser aceita mapas aninhados e listas escalares; não aceita listas de mapas. Não há transições implícitas baseadas em `order`: a ordem organiza as etapas, e as actions definem as ligações.

Edite o `.flow.yaml` para criar ou reorganizar uma jornada quando as telas já existirem. O mapa é uma representação declarativa: clicar numa action do HTML não prova que o app navega dessa forma.

## Fixture, DI e perfil

Adicione `morphix`, `morphix_capture` e `flutter_test` às dependências de desenvolvimento do pacote de testes. Use como referência o [registro do exemplo](../examples/capture_pix/test/morphix_capture_test.dart) e a [montagem das rotas](../examples/capture_pix/test/support/pix_fixture.dart). O piloto usa os caminhos locais do checkout e a fonte existente em `examples/morphix_demo_app/assets/`.

O contrato de integração está em [`packages/morphix_capture/lib/morphix_capture.dart`](../packages/morphix_capture/lib/morphix_capture.dart). O pacote consumidor registra `captureTests` em `test/morphix_capture_test.dart`, declarando telas, cenário, perfil, carregamento de recursos e fábrica da fixture. A fixture implementa `CaptureFixture`: prepara dependências, monta a tela pedida, informa tela e estado de negócio atuais, expõe marcadores visíveis e descarta recursos.

No Pix de exemplo, cada tela nasce em uma navegação real da fixture; `review` também pode ser aberta diretamente. O GetIt global estático é preparado em escopo exclusivo antes de montar a árvore e descartado ao final. Essa integração usa `get_it` diretamente, sem Injectable, plugins ou serviços reais. Preserve BLoCs e widgets reais que o fluxo exige; substitua repositórios por dados em memória. Uma fixture que reutiliza dependências, não atinge o estado esperado ou falha ao liberar recursos não deve ser considerada captura válida.

`phone_pt` fixa 390×844, DPR 1, escala de texto 1, área segura, `pt-BR`, tema claro e fonte `DemoRoboto`. Configure também os assets de fonte e ícones antes de capturar. Um perfil diferente precisa ser declarado no teste e solicitado por seu ID; perfil não compatível resulta em `unsupported`.

A captura espera estado de negócio correto, marcadores únicos e visíveis, viewport e perfil corretos, recursos carregados, frame estável e ausência de exceções. Falhas são registradas como `failed`, bloqueios como `blocked` e superfícies indisponíveis como `unsupported`; captura incompleta retorna código diferente de zero. Uma recusa de autorização é um estado de negócio capturável do exemplo, não uma falha técnica.

O runner bloqueia chamadas via `HttpClient` dentro da zona de teste, mas isso não é sandbox do processo nem controle de toda forma de rede. A fixture fornecida não faz tráfego externo. Não configure autenticação, rede, credenciais, telemetria ou dados bancários reais para usar este piloto.

## Limites

A integração com aplicações consumidoras é local e manual. O mapa HTML funciona offline e pode citar resultados anteriores, mas isso não automatiza fluxos, valida o roteador do app consumidor, garante fidelidade em dispositivo físico ou substitui QA. O índice JSON registra perfil, versão do Flutter, revisão e estado local do checkout para ajudar a reproduzir a execução. Compartilhe apenas a pasta completa da execução por canais privados. Os arquivos gerados ficam fora do Git.
