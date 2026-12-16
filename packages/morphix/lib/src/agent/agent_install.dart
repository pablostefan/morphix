import 'dart:io';
import 'dart:isolate';

const agentsUsage = '''
  dart run morphix agents install --client opencode|copilot|codex|agents
      [--project <pasta>] [--profile dev,review] [--review-bot <login>] [--force]
      Perfis MCP: dev, review, release, support ou all (padrao).
      Use --review-bot apenas com o login confiavel que publica os pedidos.
      Instala no projeto atual ou na pasta indicada (shell POSIX).
      Copilot CLI: plugin do usuario com skills, MCP e preferencias por projeto.
      OpenCode: skills e MCP. Codex: MCP. agents: apenas skills.
      --force substitui apenas as skills do Morphix. Configuracoes existentes
      sao preservadas e a entrada para mesclar e impressa.''';

Future<int> runAgentsCommand(List<String> args) async {
  if (args.contains('--help') || args.contains('-h')) {
    stdout.writeln(agentsUsage);
    return 0;
  }
  if (args.length < 2 || args.first != 'install') {
    stderr.writeln(agentsUsage);
    return 64;
  }

  // Resolve from the installed SDK, never from the consumer's working directory.
  final library = await Isolate.resolvePackageUri(
    Uri.parse('package:morphix/morphix.dart'),
  );
  if (library == null ||
      library.scheme != 'file' ||
      !library.path.endsWith('/packages/morphix/lib/morphix.dart')) {
    stderr.writeln(
        'Use o Morphix via Git ou execute plugins/morphix/scripts/install.sh em um checkout confiavel.');
    return 66;
  }
  final installer = File.fromUri(
    library.resolve('../../../plugins/morphix/scripts/install.sh'),
  );
  if (!installer.existsSync()) {
    stderr.writeln(
        'Instalador ausente: ${installer.path}. Use o checkout completo do Morphix.');
    return 66;
  }
  try {
    final process = await Process.start(
      'sh',
      [installer.path, ...args.skip(1)],
      mode: ProcessStartMode.inheritStdio,
    );
    return await process.exitCode;
  } on ProcessException catch (error) {
    stderr.writeln(
        'Nao foi possivel iniciar o instalador POSIX (sh): ${error.message}');
    return 69;
  }
}
