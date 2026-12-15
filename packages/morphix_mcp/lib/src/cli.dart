import 'dart:io';
import 'dart:convert';

import 'package:args/args.dart';
import 'package:dart_mcp/stdio.dart';
import 'package:http/http.dart' as http;

import 'catalog_service.dart';
import 'graph.dart';
import 'project.dart';
import 'render.dart';
import 'server.dart';
import 'service.dart';
import 'snapshot.dart';
import 'sources.dart';
import 'workspace.dart';

const _usage = '''
morphix_mcp: servidor MCP (stdio) só de leitura e relatório de impacto.

Uso:
  morphix_mcp [serve] [opções]          inicia o servidor MCP por stdio
  morphix_mcp report --pr <n> [opções]  imprime o relatório de impacto
  morphix_mcp todo --pr <n>             o que fazer na PR, por prioridade
  morphix_mcp what-changed --pr <n> [--component <id>]
                                        o que mudou, em texto
  morphix_mcp risk --symbol <nome>      risco de mudar um widget ou token

Opções:
  --root <pasta>          pasta do projeto com morphix.yaml (padrão: atual)
  --scope <id>            equipe em morphix.workspace.yaml (ou MORPHIX_SCOPE)
  --local-catalog        servidor de catálogo somente local (sem GitHub)
  --catalog              inclui catálogo e funciona localmente sem repositório
  --json                 relatório JSON estruturado (report)
  --repo <dono/nome>      repositório no GitHub (padrão: remote origin)
  --previews-url <url>    URL pública dos previews (padrão: morphix.yaml)
  --graph-file <arquivo> graph.json local para usos depreciados (opcional)
  --pr <n|link>           PR do relatório (report)
  --out <arquivo>         grava o relatório no arquivo (report)
  --component <id>        componente (what-changed)
  --symbol <nome>         classe, token ou componente (risk)
  --profile <lista>       tools anunciadas: dev, review, release, support
                          ou all (padrão: all; também MORPHIX_PROFILE)

Ambiente: GITHUB_TOKEN (ou GH_TOKEN) para a API do GitHub, opcional em
repositório público; MORPHIX_REPO, MORPHIX_PREVIEWS_URL, GITHUB_API_URL,
MORPHIX_GRAPH_FILE e MORPHIX_REVIEW_BOT (login confiável para pedidos).
''';

/// [url] without user info, query or fragment (for logs).
String redactUrl(String url) {
  final u = Uri.tryParse(url);
  if (u == null || !u.hasScheme) return '(URL inválida)';
  return Uri(
    scheme: u.scheme,
    host: u.host,
    port: u.hasPort ? u.port : null,
    path: u.path,
  ).toString();
}

/// An empty `GITHUB_TOKEN` (unset secret) must not hide `GH_TOKEN`.
String? _firstNonEmpty(List<String?> values) {
  for (final v in values) {
    if (v != null && v.trim().isNotEmpty) return v;
  }
  return null;
}

ArgParser _parser() => ArgParser()
  ..addOption('root')
  ..addOption('scope')
  ..addFlag('local-catalog', negatable: false)
  ..addFlag('catalog', negatable: false)
  ..addFlag('json', negatable: false)
  ..addOption('repo')
  ..addOption('previews-url')
  ..addOption('graph-file')
  ..addOption('pr')
  ..addOption('out')
  ..addOption('component')
  ..addOption('symbol')
  ..addOption('profile')
  ..addFlag('help', abbr: 'h', negatable: false);

/// Entry point of `bin/morphix_mcp.dart`. Returns the exit code; in
/// `serve` mode it completes when the client closes stdin. Never writes to
/// stdout in `serve` mode (it carries the protocol).
Future<int> runCli(
  List<String> args, {
  Map<String, String>? env,
  http.Client? client,
  IOSink? output,
}) async {
  final ArgResults a;
  try {
    a = _parser().parse(args);
  } on FormatException catch (e) {
    stderr.writeln('${e.message}\n\n$_usage');
    return 64;
  }
  if (a.flag('help')) {
    stdout.write(_usage);
    return 0;
  }
  final command = a.rest.isEmpty ? 'serve' : a.rest.first;
  const commands = {'serve', 'report', 'todo', 'what-changed', 'risk'};
  if (!commands.contains(command)) {
    stderr.writeln('Comando desconhecido: $command\n\n$_usage');
    return 64;
  }
  final e = env ?? Platform.environment;
  final WorkspaceSelection selection;
  try {
    selection = WorkspaceSelection.resolve(
      a.option('root') ?? Directory.current.path,
      a.option('scope') ?? _firstNonEmpty([e['MORPHIX_SCOPE']]),
    );
  } on MorphixMcpException catch (err) {
    stderr.writeln(err.message);
    return 65;
  }
  final root = selection.root;
  if (a.flag('local-catalog') && (a.flag('catalog') || command != 'serve')) {
    stderr.writeln(
      '--local-catalog requires serve and cannot be combined with --catalog.',
    );
    return 64;
  }
  if (a.flag('catalog') && command != 'serve') return 64;
  final CatalogService? catalog;
  try {
    catalog = a.flag('catalog') || a.flag('local-catalog')
        ? CatalogService(root)
        : null;
    if (a.flag('local-catalog')) return await _serveCatalog(catalog!);
  } on MorphixMcpException catch (err) {
    stderr.writeln(err.message);
    return 65;
  }
  final Set<String>? allowedTools;
  try {
    allowedTools = toolsForProfiles([
      a.option('profile') ?? e['MORPHIX_PROFILE'] ?? '',
    ]);
  } on FormatException catch (err) {
    stderr.writeln(err.message);
    return 64;
  }
  final graphFile = _firstNonEmpty([
    a.option('graph-file'),
    e['MORPHIX_GRAPH_FILE'],
  ]);
  final canServeCatalog =
      catalog != null &&
      (allowedTools == null || allowedTools.containsAll(catalogToolNames));
  final MorphixProject project;
  try {
    project = MorphixProject.load(
      root: root,
      teamScope: selection.scope,
      studioUrl: selection.studioUrl,
      env: e,
      repoOverride: a.option('repo'),
      previewsUrlOverride: a.option('previews-url'),
      allowMissingRepo:
          command == 'serve' && (graphFile != null || canServeCatalog),
    );
  } on MorphixMcpException catch (err) {
    stderr.writeln(err.message);
    return 65;
  }
  if (project.repo.isEmpty && graphFile == null && catalog != null) {
    stderr.writeln(
      'morphix_mcp: somente catálogo local. Para consultar PRs, '
      'configure MORPHIX_REPO=dono/nome ou o origin do GitHub.',
    );
    return _serveCatalog(catalog);
  }
  final httpClient = client ?? http.Client();
  final loader = PrLoader(
    project: project,
    github: GitHubApi(
      httpClient,
      apiUrl: project.apiUrl,
      token: _firstNonEmpty([e['GITHUB_TOKEN'], e['GH_TOKEN']]),
    ),
    store: PreviewStore(httpClient, baseUrl: project.previewsUrl),
  );

  if (command == 'todo' || command == 'what-changed' || command == 'risk') {
    final service = MorphixService(
      loader,
      reviewBotLogin: e['MORPHIX_REVIEW_BOT'] ?? '',
    );
    final pr = a.option('pr');
    final symbol = a.option('symbol');
    if (command == 'risk'
        ? symbol == null || symbol.isEmpty
        : pr == null || pr.isEmpty) {
      stderr.writeln(
        '$command precisa de ${command == 'risk' ? '--symbol <nome>' : '--pr <n>'}.\n\n$_usage',
      );
      if (client == null) httpClient.close();
      return 64;
    }
    try {
      final out = switch (command) {
        'todo' => await service.prTodo(pr!),
        'what-changed' => await service.whatChanged(
          pr!,
          component: a.option('component'),
        ),
        _ => await service.changeRisk(symbol!),
      };
      if (a.flag('json')) {
        (output ?? stdout).writeln(
          jsonEncode({
            'status': out.isError ? 'error' : 'ok',
            'markdown': out.text,
          }),
        );
      } else {
        (out.isError ? stderr : output ?? stdout).writeln(out.text);
      }
      return out.isError ? 1 : 0;
    } finally {
      if (client == null) httpClient.close();
    }
  }

  if (command == 'report') {
    final pr = a.option('pr');
    if (pr == null || pr.isEmpty) {
      stderr.writeln('report precisa de --pr <n>.\n\n$_usage');
      return 64;
    }
    try {
      final s = await loader.load(pr);
      final graphJson = await s.graph();
      final md = renderImpactReport(
        s,
        graph: graphJson == null ? null : GraphIndex.fromJson(graphJson),
      );
      if (a.flag('json')) {
        if (a.option('out') != null) return 64;
        final partial = s.gaps.isNotEmpty || s.problems.isNotEmpty;
        stdout.writeln(
          jsonEncode({'status': partial ? 'partial' : 'ok', 'markdown': md}),
        );
        return partial ? 2 : 0;
      }
      final out = a.option('out');
      if (out == null) {
        stdout.write(md);
      } else {
        File(out).writeAsStringSync(md);
        stderr.writeln('Relatório gravado em $out');
      }
      return 0;
    } on MorphixMcpException catch (err) {
      stderr.writeln(err.message);
      return 1;
    } on FileSystemException {
      stderr.writeln(
        'Não foi possível gravar o relatório em ${a.option('out')}.',
      );
      return 1;
    } on Object {
      stderr.writeln(
        'Erro inesperado ao gerar o relatório. Confira os arquivos '
        'publicados do preview.',
      );
      return 1;
    } finally {
      if (client == null) httpClient.close();
    }
  }

  // stdout carries the protocol: the only log line goes to stderr, without
  // credentials that a previews URL may embed.
  stderr.writeln(
    project.repo.isEmpty
        ? 'morphix_mcp: modo local de graph.json (sem GitHub)'
        : 'morphix_mcp: ${project.repo}, previews '
              '${project.previewsUrl.isEmpty ? '(sem URL pública)' : redactUrl(project.previewsUrl)}',
  );
  final server = MorphixMcpServer(
    stdioChannel(input: stdin, output: stdout),
    service: MorphixService(
      loader,
      deprecatedGraphPath: graphFile,
      localGraphOnly: project.repo.isEmpty,
      reviewBotLogin: e['MORPHIX_REVIEW_BOT'] ?? '',
    ),
    catalog: catalog,
    allowedTools: allowedTools,
  );
  await server.done;
  if (client == null) httpClient.close();
  return 0;
}

Future<int> _serveCatalog(CatalogService catalog) async {
  final server = MorphixCatalogServer(
    stdioChannel(input: stdin, output: stdout),
    catalog,
  );
  await server.done;
  return 0;
}
