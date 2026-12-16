# Prévia local dos cartões do Teams

Na raiz do Morphix, com Flutter e npm instalados, execute

```sh
cd packages/morphix
flutter pub get
npm ci --ignore-scripts --prefix tool/teams_local
dart tool/teams_local/server.dart
```

Abra http://127.0.0.1:8794/ no mesmo computador. Para encerrar, pressione Ctrl+C. Para reiniciar em `packages/morphix`, repita o último comando.

O simulador usa dados fictícios e as funções de notificação do SDK. A PR de alto risco e a RC geram cartões. A PR de baixo risco é filtrada. A falha simulada mantém a caixa de entrada intacta. Expanda cada cartão para ver o JSON e o registro. **Abrir Studio** exibe o endereço fictício sem navegar.

O transporte é interceptado em memória. Não configure credenciais ou webhooks. A prévia usa a biblioteca Adaptive Cards da Microsoft e não recebe eventos do CI. A entrega e a aparência final no aplicativo exigem validação separada no Teams.
