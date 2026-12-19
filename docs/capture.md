# Captura local e mapas de fluxo

O piloto gera PNGs das telas da fixture Flutter e um mapa HTML navegável a partir dos arquivos `.flow.yaml`. A renderização local da fixture funciona offline depois de preparar as ferramentas. Ela usa dados de teste e não executa operações bancárias. Use somente fixtures, contas e conteúdo fictícios.

## Executar o piloto Pix

Requisitos do exemplo: Flutter 3.50.2 e dependências locais já declaradas em [`examples/capture_pix/pubspec.yaml`](../examples/capture_pix/pubspec.yaml). A partir da raiz do checkout:

```sh
cd examples/capture_pix
flutter pub get
dart run morphix capture --flow pay_pix --profile phone_pt
```

O comando roda `flutter test --no-pub` no teste de captura e grava uma nova execução em `.morphix/captures/`. A saída mostra o caminho do `index.html`; abra esse arquivo localmente para ver o fluxo, os PNGs e os metadados. Cada execução recebe uma pasta própria. As telas são capturadas uma vez, mesmo quando aparecem em mais de uma etapa.

Para capturar somente os estados da etapa `review`:

```sh
dart run morphix capture --flow pay_pix --profile phone_pt --step review
```

`--step` recebe o ID da etapa no YAML, não o ID da tela. A revisão gera três imagens. O mapa mantém as outras etapas pendentes.

## Configurar a marca da jornada

O exemplo usa `indigo` por padrão. Para executar a mesma jornada com a marca fictícia `jade`, rode no pacote de testes:

```sh
dart run morphix capture --flow pay_pix --profile phone_pt --brand jade
dart run morphix map --flow retry_pix --from .morphix/captures/pay_pix-<execucao> --brand jade
```

Substitua `<execucao>` pelo sufixo da primeira saída. O registro opcional abaixo também permite conferir o conjunto de recursos antes do Flutter. O segundo comando exige uma origem da marca indicada. Uma captura antiga sem marca continua utilizável quando nenhuma marca é exigida. A marca e o identificador dos recursos aparecem em “Dados da captura”. O índice registra `requestedBrand` quando a opção foi explícita, além de `brand` e `resourceId` para as imagens aprovadas.

O [setup da fixture](../examples/capture_pix/test/support/pix_brands.dart) é compartilhado entre os fluxos. Em `captureTests`, use `create` para um pacote sem marcas ou configure `brands` e `defaultBrand` juntos. Cada entrada de `brands` fornece:

- `create` cria uma sessão nova com a marca escolhida antes de registrar serviços, executar o builder ou chegar ao `initState`.
- `loadResources` opcional carrega os recursos específicos depois dos comuns. Uma falha bloqueia as imagens da execução.
- `resourceId` identifica o conjunto de recursos. Use letras ASCII, números, sublinhado ou hífen, até 100 caracteres, tanto para a marca quanto para os recursos. Atualize esse identificador quando mudar o conjunto. Ele é declarado pela equipe.
- `matches` verifica a configuração aplicada no contexto de cada marcador. O exemplo confere o registro no GetIt e o tema e valida o ícone e o botão nas telas que os exibem. As duas marcas usam o mesmo perfil claro e a mesma fonte de texto.

Cada comando inicia um processo Flutter separado. Para integrar um design system, reuse a fábrica de tema do app e os módulos comuns inspecionados na fixture. Se a marca depender de um flavor nativo, execute e valide o build correspondente no ambiente do consumidor. A opção `--brand` seleciona configurações Dart registradas e não recompila o aplicativo nativo.

## Estados e movimento

A jornada Pix tem seis etapas e oito imagens. No cartão de revisão, escolha **Padrão**, **Carregando** ou **Erro**. Cada opção tem um link próprio e funciona com o histórico do navegador. As ações do fluxo aparecem na opção padrão. O botão de nova tentativa no PNG ilustra a tela. A recuperação real é exercitada no teste Flutter.

Registre as variantes no `morphix.yaml` do pacote. O mesmo registro vale para qualquer jornada que use a tela base. As chaves internas completam o ID dentro da mesma página. Os arquivos `.flow.yaml` continuam definindo a ordem e as ações.

```yaml
capture:
  brands:
    indigo: material_icons_default
    jade: material_icons_eco
  variants:
    payment_ui/review/pix_ready:
      pix_loading: Carregando
      pix_error: Erro
```

Inclua os IDs completos em `screens` e implemente a montagem, a condição de negócio em `ready` e os marcadores de cada estado na fixture. Para uma animação contínua, mantenha a resposta pendente e passe o instante a `captureTests`.

```dart
sampleAfter: const {
  'payment_ui/review/pix_loading': Duration(milliseconds: 400),
},
```

O relógio simulado começa quando o estado e seus marcadores aparecem. O motor avança em passos de até 16 ms e rejeita a captura se o estado desaparecer antes do instante pedido. O intervalo aceito é de 0 a 5000 ms inteiros. O JSON registra `motion: sampled` e `sampleAfterMs`.

Por padrão, o motor aguarda até cinco segundos simulados pela tela pronta, sem frames agendados, e exige quatro PNGs iguais em intervalos diferentes (`motion: settled`). A fixture precisa sinalizar consultas e recursos pendentes em `ready`, pois um timer futuro pode disparar depois da observação. Cada marcador deve conter alguma variação de pixels na área delimitada com margem de um pixel. Isso detecta uma cobertura uniforme sobre a região, mas não garante legibilidade nem detecta toda sobreposição. Use marcadores de conteúdo visível, como texto ou botões.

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

## Descobrir dependências e gerar fábricas do GetIt

Em um pacote que já usa `get_it`, selecione os arquivos de entrada no `morphix.yaml` da raiz do pacote de testes. Use mapas em bloco e listas de nomes ou caminhos. O [exemplo do Pix](../examples/capture_pix/morphix.yaml) inclui as quatro bibliotecas da jornada.

```yaml
capture:
  factories:
    sources:
      - packages/pix/lib/pix.dart
      - packages/payment_ui/lib/payment_ui.dart
      - packages/security/lib/security.dart
      - packages/receipts/lib/receipts.dart
    provided: [PixRepository]
    manual: [AuthorizationSimulation]
```

O comando `capture --flow` prepara as fábricas antes de executar o Flutter. Para inspecionar a saída ou usar `flutter test` e `flutter analyze` diretamente, gere o arquivo primeiro. Repita após mudar as entradas, os construtores ou a configuração e após limpar `.dart_tool`.

```sh
cd examples/capture_pix
flutter pub get
dart run morphix capture setup
flutter analyze
flutter test --no-pub test/pix_fixture_test.dart
```

O analisador roda no pacote isolado `morphix_graph`, com Dart 3.11 ou superior. A resolução inicial das ferramentas pode precisar da rede para obter dependências. O comando `map` não dispara essa preparação. Pacotes sem `capture.factories` continuam usando a montagem que já possuíam.

| Configuração | Efeito |
|---|---|
| `sources` | Arquivos Dart dentro do pacote consumidor, com tipos resolvidos. O gerador encontra acessos diretos a `GetIt.I<T>()` e `GetIt.I.get<T>()`, inclusive pelo getter `instance`. Chamadas compatíveis repetidas usam uma única fábrica por tipo. |
| `provided` | A fixture entrega uma instância por tipo. O código gerado a registra como singleton no escopo atual. No piloto, os dois Cubits recebem o mesmo repositório em memória. |
| `manual` | A fixture registra o tipo no callback síncrono `registerManual`. O código gerado confirma o registro. Use esse caminho para uma fábrica específica ou uma simulação de teste. |

O arquivo `.dart_tool/morphix/capture/factories.g.dart` fica fora do Git. O trecho abaixo mostra a chamada dentro de `prepare()` em um arquivo sob `test/support/`, depois de abrir um escopo exclusivo em `GetIt.I`.

```dart
import '../../.dart_tool/morphix/capture/factories.g.dart';

// Dentro de prepare(), usando apenas dados de teste.
registerCaptureFactories(
  providedPixRepository: PixRepository()..cents = 8000,
  registerManual: (di) =>
      di.registerSingleton<AuthorizationSimulation>(AuthorizationSimulation()),
);
```

Para variar um único cenário no Pix, use `PixFixture(createRepository: () => PixRepository()..cents = 8000)`. A próxima sessão volta ao padrão de R$ 125,00. O callback opcional `onCreate` permite que a fixture observe as instâncias criadas para verificar o estado. Os providers da árvore continuam com a responsabilidade original. A página de valor fecha seu Cubit e a revisão deixa o `BlocProvider` fechar o dela. A fixture deve encerrar o escopo inclusive em falhas de preparo. Cada dependência criada fora da árvore precisa de um proprietário que a descarte.

### O que fica explícito

- A geração automática cobre BLoCs e Cubits concretos, públicos, sem parâmetros genéricos no tipo solicitado, com construtor generativo sem nome. Ela segue parâmetros obrigatórios posicionais e nomeados. Parâmetros opcionais mantêm o padrão do construtor. Revise os construtores e seus efeitos antes de executar os testes.
- Um único `param1` pode vir da rota se seu tipo estático corresponder a exatamente um argumento obrigatório. No Pix, a rota fornece o identificador da transação. Configure uma fábrica manual para outras assinaturas síncronas simples.
- O gerador rejeita dependências sem definição, ciclos, configurações sem uso e nomes ambíguos entre bibliotecas. Em caso de conflito, escolha a implementação adequada no pacote de teste. O preparo verifica registros herdados antes de cadastrar os tipos da sessão. Uma falha de geração encerra o comando antes de capturar.
- Serviços de produção, módulos Injectable, wrappers de tema, navegação, dados de negócio e seleção de marca continuam com a fixture. Para inicialização assíncrona, prepare o objeto antecipadamente e use `provided`. Para locators personalizados, buscas nomeadas, tipos genéricos ou padrões dinâmicos, prefira uma fixture própria. A descoberta cobre as chamadas reconhecidas nos arquivos indicados. Ela não audita todo o aplicativo nem garante isolamento de código nativo.

## Fixture, DI e perfil

Adicione `morphix`, `morphix_capture` e `flutter_test` às dependências de desenvolvimento do pacote de testes. Use como referência o [registro do exemplo](../examples/capture_pix/test/morphix_capture_test.dart) e a [montagem das rotas](../examples/capture_pix/test/support/pix_fixture.dart). O piloto usa os caminhos locais do checkout e a fonte existente em `examples/morphix_demo_app/assets/`.

O contrato de integração está em [`packages/morphix_capture/lib/morphix_capture.dart`](../packages/morphix_capture/lib/morphix_capture.dart). O pacote consumidor registra `captureTests` em `test/morphix_capture_test.dart`, declarando telas, cenário, perfil, carregamento de recursos e fábrica da fixture. A fixture implementa `CaptureFixture`: prepara dependências, monta a tela pedida, informa tela e estado de negócio atuais, expõe marcadores visíveis e descarta recursos.

No Pix de exemplo, cada tela nasce em uma navegação real da fixture; `review` também pode ser aberta diretamente. O GetIt global estático é preparado em escopo exclusivo antes de montar a árvore e descartado ao final. Essa integração usa `get_it` diretamente, sem Injectable, plugins ou serviços reais. Preserve BLoCs e widgets reais que o fluxo exige; substitua repositórios por dados em memória. Uma fixture que reutiliza dependências, não atinge o estado esperado ou falha ao liberar recursos não deve ser considerada captura válida.

`phone_pt` fixa 390×844, DPR 1, escala de texto 1, área segura, `pt-BR`, tema claro e fonte `DemoRoboto`. Configure também os assets de fonte e ícones antes de capturar. Um perfil diferente precisa ser declarado no teste e solicitado por seu ID; perfil não compatível resulta em `unsupported`.

A captura espera estado de negócio correto, marcadores únicos e visíveis, viewport e perfil corretos, recursos carregados, frame estável e ausência de exceções. Falhas são registradas como `failed`, bloqueios como `blocked` e superfícies indisponíveis como `unsupported`; captura incompleta retorna código diferente de zero. Uma recusa de autorização é um estado de negócio capturável do exemplo, não uma falha técnica.

O runner bloqueia chamadas via `HttpClient` dentro da zona de teste, mas isso não é sandbox do processo nem controle de toda forma de rede. A fixture fornecida não faz tráfego externo. Não configure autenticação, rede, credenciais, telemetria ou dados bancários reais para usar este piloto.

## Limites

O pacote consumidor continua responsável pelo ambiente e pela validação de cada estado. O mapa HTML funciona offline e pode citar resultados anteriores, mas isso não automatiza fluxos, valida o roteador do app consumidor, garante fidelidade em dispositivo físico ou substitui QA. O índice JSON registra perfil, versão do Flutter, revisão e estado local do checkout para ajudar a reproduzir a execução. Compartilhe apenas a pasta completa da execução por canais privados. Os arquivos gerados ficam fora do Git.
