# Da instalação à primeira revisão

O [roteiro de adoção do plugin](../plugins/morphix/skills/morphix-setup/references/adocao.md) orienta o diagnóstico com `morphix-setup`, inclusive em monorepos e projetos já configurados.

## 1. Abra o catálogo no seu computador

Use Flutter 3.24 ou superior e Dart 3.5 ou superior. Adicione [as dependências no pubspec do pacote](../README.md#1-adicionar-as-dependências) e execute na raiz de um projeto Flutter simples.

```sh
flutter pub get
dart run morphix init --guided --ci none
dart run morphix serve
```

Abra o endereço impresso pelo servidor. Selecione **Sample Button** no Catálogo e altere o texto nas propriedades. O exemplo fica em `sample_button.dart` no primeiro diretório de widgets detectado. O catálogo fica em `.dart_tool`. Mantenha as fontes e o YAML no Git e deixe a pasta gerada fora dele.

O modo guiado cria a configuração e o exemplo e executa o diagnóstico. Ele preserva arquivos existentes e recusa `--force`. Se já existe `morphix.yaml`, só executa o diagnóstico, mesmo com outras opções. Corrija os erros indicados e rode `dart run morphix doctor` novamente.

## 2. Compare a primeira mudança

Para incluir a CI desde o início, substitua `--ci none` por `--ci github`, `--ci azure` ou `--ci gitlab`. Se já criou o YAML local, rode `dart run morphix init --ci github` **sem** `--guided` para gerar o workflow preservando a configuração. Nesse caso confira também o destino das prévias, pois o modo local usa artefato.

1. Revise os arquivos criados. No GitHub o padrão da instalação com CI é GitHub Pages na raiz da branch `gh-pages`. Antes de publicar, confirme que o conteúdo pode ser público. Para manter os arquivos na execução da CI, use `previews.target: artifact`.
2. Integre a configuração à branch padrão e aguarde a primeira execução. Ela gera a base da comparação.
3. Em outra branch, altere o texto ou o estilo do botão e abra uma PR. No Studio, abra **Revisar** e confira Antes e Depois. Se usar artefatos, consulte a execução da CI.

## 3. Simule avisos no Teams (opcional)

Em um projeto novo, use este comando no lugar da inicialização do passo 1.

```sh
dart run morphix init --guided --ci github --teams
```

O comando prepara a Central de Impacto com avisos de PRs de alto risco e cortes em tags como `v1.0.0-rc.1`. O workflow GitHub gerado inclui o gatilho de tags e o histórico completo. Em outras CIs ou em workflows já existentes, configure os dois manualmente.

O diagnóstico mostra o modo configurado. A simulação ocorre na CI, com `dry_run: true`, sem webhook e sem enviar mensagens. Confira os logs de uma execução elegível. O aviso sobre o grafo desligado indica que as cadeias de dependência e os tokens ficam fora da análise.

Para um projeto existente ou para habilitar entregas reais, consulte [a configuração da CI](ci.md). Guarde a URL no secret `MORPHIX_TEAMS_WEBHOOK` e exponha-o somente em execuções confiáveis. O envio de PR também exige `MORPHIX_SEND_PR_NOTIFICATIONS=true`. Nunca grave a URL no YAML.
