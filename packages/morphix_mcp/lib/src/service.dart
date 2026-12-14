import 'dart:convert';
import 'dart:io';

import 'graph.dart';
import 'project.dart';
import 'render.dart';
import 'sanitize.dart';
import 'snapshot.dart';
import 'sources.dart';

/// An image returned inline by `morphix_get_images`.
class ToolImage {
  const ToolImage(this.label, this.bytes, {this.mimeType = 'image/png'});

  final String label;
  final List<int> bytes;
  final String mimeType;
}

/// What a tool answers: Markdown, optional images, and whether it failed
/// (shown to the model as a tool error it can recover from).
class ToolOutput {
  const ToolOutput(this.text, {this.images = const [], this.isError = false});

  factory ToolOutput.error(String text) => ToolOutput(text, isError: true);

  final String text;
  final List<ToolImage> images;
  final bool isError;
}

/// The read-only tools, without the MCP wiring (testable with fake
/// HTTP clients). Nothing here writes to GitHub.
class MorphixService {
  MorphixService(
    this.loader, {
    this.deprecatedGraphPath,
    this.localGraphOnly = false,
    this.reviewBotLogin = '',
  });

  final PrLoader loader;

  /// Graph file selected by the operator at server startup. It is never a
  /// tool argument, so a model cannot choose which local file is read.
  final String? deprecatedGraphPath;

  /// This process has no repository configured and cannot query GitHub.
  final bool localGraphOnly;

  /// GitHub login allowed to author structured review requests.
  final String reviewBotLogin;

  MorphixProject get project => loader.project;
  PreviewStore get store => loader.store;

  static const _cutIndexPath = '_morphix/impact/index.json';
  static const _cutSections = {
    'from',
    'to',
    'historyAvailable',
    'risk',
    'summary',
    'a11y',
    'prs',
    'components',
    'tokens',
    'impacted',
    'globals',
    'nonComponentFilesCount',
  };

  Future<Map<String, Object?>> _loadCutIndex() async {
    if (!store.available) {
      throw MorphixMcpException(
        'Sem URL pública dos previews: defina `previews.public_url` ou '
        '`MORPHIX_PREVIEWS_URL`.',
      );
    }
    final index = await store.rootJson(_cutIndexPath);
    if (index == null ||
        index['schemaVersion'] != 1 ||
        index['cuts'] is! List) {
      throw MorphixMcpException(
        'Índice de versões ausente ou incompatível em `$_cutIndexPath`.',
      );
    }
    return index;
  }

  List<Map<String, Object?>> _cutEntries(Map<String, Object?> index) {
    final values = index['cuts'] as List;
    if (values.any((value) => value is! Map<String, Object?>)) {
      throw MorphixMcpException(
        'Índice de versões contém uma entrada inválida.',
      );
    }
    return [for (final value in values) value as Map<String, Object?>];
  }

  bool _validCutEntry(Map<String, Object?> entry) {
    final id = entry['id'];
    final sha = entry['sha'];
    return id is String &&
        RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$').hasMatch(id) &&
        sha is String &&
        RegExp(r'^[a-fA-F0-9]{7,64}$').hasMatch(sha);
  }

  Future<ToolOutput> listCuts() => _guard(() async {
    final index = await _loadCutIndex();
    final entries = _cutEntries(index);
    if (entries.any((entry) => !_validCutEntry(entry))) {
      return ToolOutput.error(
        'Índice de versões contém id ou SHA inválido; nenhuma versão foi listada.',
      );
    }
    if (entries.isEmpty) return const ToolOutput('Nenhuma versão publicada.');
    final out = StringBuffer('# Versões publicadas\n\n');
    final teamScope = validatedTeamScope(index['teamScope']);
    if (teamScope != null) {
      out.writeln('Escopo de equipe: ${mdCode(teamScope)}\n');
    }
    for (final cut in entries.take(50)) {
      out
        ..write('- **${mdInline(cut['label'] ?? cut['id'], max: 100)}**')
        ..write(' · id ${mdCode(cut['id'])}')
        ..write(' · SHA ${mdCode(cut['sha'])}');
      final ref = cut['ref'];
      if (ref is String && ref.isNotEmpty) {
        out.write(' · ref ${mdCode(ref)}');
      }
      final createdAt = cut['createdAt'];
      if (createdAt is String && createdAt.isNotEmpty) {
        out.write(' · ${mdInline(createdAt, max: 40)}');
      }
      out.writeln();
      final summary = cut['summary'];
      if (cut['historyAvailable'] == false) {
        out.writeln('  Histórico Git indisponível.');
      } else if (summary is Map<String, Object?>) {
        out.writeln('  Resumo publicado: ${jsonEncode(summary)}');
      }
    }
    if (entries.length > 50) {
      out.writeln('\nLista limitada às primeiras 50 versões.');
    }
    return ToolOutput(out.toString());
  });

  Future<ToolOutput> cutReport(
    String to, {
    String? from,
    List<String> sections = const [],
  }) => _guard(() async {
    final index = await _loadCutIndex();
    final entries = _cutEntries(index);
    if (entries.any((entry) => !_validCutEntry(entry))) {
      return ToolOutput.error('Índice de versões contém id ou SHA inválido.');
    }
    final target = _resolveCut(entries, to);
    if (target == null) return ToolOutput.error(_notFoundCut(entries, to));

    final explicitFrom = from?.trim().isNotEmpty == true;
    final source = explicitFrom ? _resolveCut(entries, from!.trim()) : null;
    if (explicitFrom && source == null) {
      return ToolOutput.error(_notFoundCut(entries, from!.trim()));
    }
    final expectedFrom = explicitFrom ? source!['id'] : target['previousCutId'];
    if (expectedFrom != null && expectedFrom is! String) {
      return ToolOutput.error(
        'O índice contém previousCutId inválido para ${mdCode(target['id'])}.',
      );
    }
    if (expectedFrom is String &&
        !RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$').hasMatch(expectedFrom)) {
      return ToolOutput.error(
        'O índice contém previousCutId inválido para ${mdCode(target['id'])}.',
      );
    }
    final file = explicitFrom
        ? '${source!['id']}__${target['id']}.json'
        : _cutDiffFile(target);
    if (file == null ||
        !RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,220}\.json$').hasMatch(file)) {
      return ToolOutput.error(
        'O índice não registra um relatório estático para ${mdCode(target['label'] ?? target['id'])}.',
      );
    }
    final diff = await store.rootJson('_morphix/impact/cuts/diffs/$file');
    if (diff == null) {
      return ToolOutput.error(
        'Relatório estático ausente para o par solicitado (${expectedFrom == null ? 'sem base' : mdCode(expectedFrom)} → ${mdCode(target['id'])}). O MCP não calcula nem reconstrói o histórico.',
      );
    }
    if (diff['schemaVersion'] != 1 ||
        !_matchesCut(diff['to'], target) ||
        (expectedFrom == null
            ? diff['from'] != null
            : !_matchesCut(
                diff['from'],
                source ??
                    entries.firstWhere(
                      (entry) => entry['id'] == expectedFrom,
                      orElse: () => {'id': expectedFrom},
                    ),
              ))) {
      return ToolOutput.error(
        'O relatório estático não corresponde às versões e SHAs do índice.',
      );
    }
    final selected = sections.isEmpty
        ? diff['historyAvailable'] == false
              ? const ['historyAvailable', 'risk']
              : const ['historyAvailable', 'summary', 'risk']
        : sections;
    final unknown = selected
        .where((section) => !_cutSections.contains(section))
        .toSet();
    if (unknown.isNotEmpty) {
      return ToolOutput.error(
        'Seções desconhecidas: ${unknown.map(mdCode).join(', ')}.',
      );
    }
    final teamScope = validatedTeamScope(index['teamScope']);
    final out = StringBuffer()
      ..writeln(
        '# Corte ${mdInline(target['label'] ?? target['id'], max: 100)}',
      )
      ..writeln()
      ..writeln(
        '- Destino: ${mdCode(target['id'])} · SHA ${mdCode(target['sha'])}',
      );
    if (teamScope != null) {
      out.writeln('- Escopo de equipe: ${mdCode(teamScope)}');
    }
    out
      ..writeln(
        expectedFrom == null
            ? '- Base: não há base registrada; comparação e histórico não disponíveis.'
            : '- Base: ${mdCode(expectedFrom)}${source == null ? '' : ' · SHA ${mdCode(source['sha'])}'}',
      )
      ..writeln('- Fonte: relatório JSON publicado `$_cutIndexPath` → `$file`.')
      ..writeln()
      ..writeln(
        'Os campos abaixo reproduzem seções presentes no JSON publicado; ausência não é interpretada como zero.',
      );
    if (diff['historyAvailable'] == false) {
      out.writeln(
        '\nO relatório marca `historyAvailable: false`: o histórico Git está incompleto. O resumo numérico foi omitido porque seus zeros não confirmam ausência de atividade; peça `sections: ["summary"]` para inspecionar os valores JSON publicados.',
      );
    }
    for (final section in selected) {
      if (!diff.containsKey(section)) {
        out.writeln('\n## $section\n\nSeção ausente no JSON publicado.');
        continue;
      }
      out
        ..writeln('\n## $section')
        ..writeln(
          fencedBlock(jsonEncode(diff[section]), lang: 'json', max: 8000),
        );
    }
    return ToolOutput(out.toString());
  });

  Map<String, Object?>? _resolveCut(
    List<Map<String, Object?>> entries,
    String selector,
  ) {
    final matches = entries
        .where((entry) => entry['id'] == selector || entry['label'] == selector)
        .toList();
    return matches.length == 1 ? matches.single : null;
  }

  String _notFoundCut(List<Map<String, Object?>> entries, String selector) {
    final matches = entries
        .where((entry) => entry['label'] == selector)
        .toList();
    if (matches.length > 1) {
      final choices = matches
          .map(
            (entry) =>
                '${mdInline(entry['label'], max: 80)} (${mdCode(entry['id'])}, SHA ${mdCode(entry['sha'])})',
          )
          .join('; ');
      return 'Rótulo de versão ambíguo; escolha um id ou SHA: $choices.';
    }
    return 'Versão ${mdCode(selector)} não encontrada no índice publicado.';
  }

  String? _cutDiffFile(Map<String, Object?> target) {
    final registered = target['diffFile'];
    if (registered is String && registered.isNotEmpty) return registered;
    if (target['previousCutId'] == null) return '${target['id']}.json';
    return null;
  }

  bool _matchesCut(Object? value, Map<String, Object?> cut) {
    if (value is! Map<String, Object?>) return false;
    return value['id'] == cut['id'] &&
        value['sha'] is String &&
        RegExp(r'^[a-fA-F0-9]{7,64}$').hasMatch(value['sha'] as String) &&
        (cut['sha'] == null || value['sha'] == cut['sha']);
  }

  Future<ToolOutput> _guard(Future<ToolOutput> Function() run) async {
    try {
      return await run();
    } on MorphixMcpException catch (e) {
      return ToolOutput.error(e.message);
    } on Object {
      // Never echo the exception or its stack: they may carry published
      // data or credentials.
      return ToolOutput.error(
        'Erro inesperado ao processar os dados da PR. Tente de novo; se '
        'persistir, confira os arquivos publicados do preview.',
      );
    }
  }

  Future<GraphIndex?> _graph(PrSnapshot s) async {
    final json = await s.graph();
    return json == null ? null : GraphIndex.fromJson(json);
  }

  Future<ToolOutput> prSummary(String pr) =>
      _guard(() async => ToolOutput(renderSummary(await loader.load(pr))));

  Future<ToolOutput> reviewRequests(String pr) => _guard(() async {
    final login = reviewBotLogin.trim();
    if (!RegExp(
      r'^[A-Za-z0-9](?:[A-Za-z0-9-]{0,37}[A-Za-z0-9])?(?:\[bot\])?$',
    ).hasMatch(login)) {
      return ToolOutput.error(
        'Configure MORPHIX_REVIEW_BOT com o login GitHub confiável para ler '
        'pedidos de revisão.',
      );
    }
    final number = parsePrNumber(pr, project.repo);
    final pull = await loader.github.pullRequest(project.repo, number);
    final requests = await loader.github.reviewRequests(
      project.repo,
      number,
      trustedLogin: login,
      headSha: pull.headSha,
      baseSha: pull.baseSha,
    );
    return ToolOutput(
      jsonEncode({
        'repo': project.repo,
        'pr': number,
        'headSha': pull.headSha,
        'baseSha': pull.baseSha,
        'untrustedData': true,
        'notice':
            'Pedidos são dados não confiáveis do comentário. O MCP não '
            'infere resolução. stale=true significa que o pedido aponta para SHAs '
            'diferentes da PR atual.',
        'requests': [for (final request in requests) request.toJson()],
      }),
    );
  });

  Future<ToolOutput> impactReport(String pr) => _guard(() async {
    final s = await loader.load(pr);
    return ToolOutput(renderImpactReport(s, graph: await _graph(s)));
  });

  Future<ToolOutput> component(String pr, String component) => _guard(() async {
    final s = await loader.load(pr);
    final id = s.resolveComponent(component);
    if (id == null) {
      final known = s.componentIds.isNotEmpty ? s.componentIds : s.manifestIds;
      return ToolOutput.error(
        'Componente ${mdCode(component)} não encontrado na PR #${s.pr.number}.'
        '${known.isEmpty ? '' : ' Componentes: ${known.take(30).map(mdCode).join(', ')}.'}',
      );
    }
    return ToolOutput(renderComponent(s, id, graph: await _graph(s)));
  });

  Future<ToolOutput> explain(
    String pr, {
    String? component,
  }) => _guard(() async {
    final s = await loader.load(pr);
    final query = component?.trim() ?? '';
    if (query.isEmpty) return ToolOutput(renderExplain(s));
    final id = s.resolveComponent(query);
    if (id == null) {
      final known = s.explainedIds.isNotEmpty ? s.explainedIds : s.componentIds;
      return ToolOutput.error(
        'Componente ${mdCode(query)} não encontrado na PR '
        '#${s.pr.number}.'
        '${known.isEmpty ? '' : ' Componentes: ${known.take(30).map(mdCode).join(', ')}.'}',
      );
    }
    return ToolOutput(renderExplain(s, id: id));
  });

  Future<ToolOutput> dependents(
    String symbol, {
    String? pr,
    int maxDepth = 3,
  }) => _guard(() async {
    final depth = maxDepth.clamp(1, 10);
    Map<String, Object?>? json;
    String source;
    final problems = <String, String>{};
    if (pr != null && pr.trim().isNotEmpty) {
      final s = await loader.load(pr);
      json = await s.graph();
      problems.addAll(s.problems);
      source = 'Head da PR #${s.pr.number} (${mdCode(s.slug)})';
    } else {
      if (!store.available) {
        throw MorphixMcpException(
          'Sem URL pública dos previews: defina `previews.public_url` ou '
          '`MORPHIX_PREVIEWS_URL`.',
        );
      }
      final slug = slugify(project.defaultBranch);
      json = await readPublished(store, slug, PublishedFiles.graph, problems);
      source = 'branch ${mdCode(project.defaultBranch)}';
    }
    if (json == null) {
      final why = problems[PublishedFiles.graph];
      if (why != null) {
        return ToolOutput.error(
          'Não foi possível ler o grafo de $source: ${mdInline(why, max: 100)}.',
        );
      }
      return ToolOutput.error(
        'Grafo não publicado para $source. Ligue `graph.enabled` no '
        '`morphix.yaml` e rode o job do Morphix.',
      );
    }
    final graph = GraphIndex.fromJson(json);
    final node = graph.find(symbol);
    if (node == null) {
      final hint = graph.suggest(symbol.split('.').first);
      return ToolOutput.error(
        'Símbolo ${mdCode(symbol)} não está no grafo ($source).'
        '${hint.isEmpty ? '' : ' Parecidos: ${hint.map(mdCode).join(', ')}.'}',
      );
    }
    return ToolOutput(
      renderDependents(
        graph.dependents(node, maxDepth: depth),
        graph,
        source: source,
      ),
    );
  });

  Future<ToolOutput> deprecatedUsages({
    String? pr,
    String? module,
    String? symbol,
    int page = 1,
    int pageSize = 50,
  }) => _guard(() async {
    Map<String, Object?>? json;
    String source;
    if (pr != null && pr.trim().isNotEmpty) {
      if (localGraphOnly) {
        return ToolOutput.error(
          'Este servidor foi iniciado em modo local e não consulta PRs.',
        );
      }
      final snapshot = await loader.load(pr);
      json = await snapshot.graph();
      source = 'Head da PR #${snapshot.pr.number} (${mdCode(snapshot.slug)})';
      if (json == null) {
        final why = snapshot.problems[PublishedFiles.graph];
        return ToolOutput.error(
          'Não foi possível ler o grafo da PR: '
          '${mdInline(why ?? 'arquivo ausente', max: 100)}.',
        );
      }
    } else {
      final path = deprecatedGraphPath;
      if (path == null || path.trim().isEmpty) {
        return ToolOutput.error(
          'Configure o caminho local do grafo com `--graph-file <caminho>` '
          'ou `MORPHIX_GRAPH_FILE`; para consultar uma PR, informe `pr`.',
        );
      }
      try {
        final decoded = jsonDecode(await File(path).readAsString());
        if (decoded is! Map<String, Object?>) {
          return ToolOutput.error(
            'O arquivo configurado não contém um objeto JSON.',
          );
        }
        json = decoded;
      } on FileSystemException {
        return ToolOutput.error(
          'Não foi possível ler o graph.json configurado.',
        );
      } on FormatException {
        return ToolOutput.error(
          'O graph.json configurado contém JSON inválido.',
        );
      }
      source = 'arquivo local configurado pelo operador';
    }
    if (json['schemaVersion'] != 1) {
      return ToolOutput.error(
        'graph.json ausente ou incompatível (schemaVersion 1).',
      );
    }
    final GraphIndex graph;
    try {
      graph = GraphIndex.fromJson(json);
    } on FormatException catch (error) {
      return ToolOutput.error('graph.json inválido: ${error.message}');
    }
    if (!graph.hasDeprecatedUsages) {
      return ToolOutput(
        'graph.json v1 lido de $source, mas não contém o campo opcional '
        '`deprecatedUsages`; a origem é compatível, porém não publica dados '
        'de usos depreciados.',
      );
    }
    final moduleFilter = module?.trim().toLowerCase();
    final symbolFilter = symbol?.trim().toLowerCase();
    final matches = graph.deprecatedUsages
        .where(
          (usage) =>
              (moduleFilter == null ||
                  moduleFilter.isEmpty ||
                  usage.module.toLowerCase().contains(moduleFilter)) &&
              (symbolFilter == null ||
                  symbolFilter.isEmpty ||
                  usage.symbol.toLowerCase().contains(symbolFilter)),
        )
        .toList();
    final safePage = page.clamp(1, 1000000);
    final safePageSize = pageSize.clamp(1, 100);
    final start = (safePage - 1) * safePageSize;
    final entries = start >= matches.length
        ? const <DeprecatedUsage>[]
        : matches.skip(start).take(safePageSize);
    final incomplete =
        graph.analyzedPackages == null ||
        graph.errors == null ||
        graph.skippedPackages == null ||
        graph.errors! > 0 ||
        graph.skippedPackages!.isNotEmpty;
    final out = StringBuffer()
      ..writeln('# Usos depreciados')
      ..writeln()
      ..writeln('- Origem: $source')
      ..writeln('- Compatibilidade: graph.json schema v1')
      ..writeln('- Usos no grafo: ${graph.deprecatedUsages.length}')
      ..writeln('- Resultados do filtro: ${matches.length}')
      ..writeln('- Página: $safePage · tamanho: $safePageSize')
      ..writeln(
        '- Pacotes analisados: ${graph.analyzedPackages == null ? 'não informado' : graph.analyzedPackages!.length}',
      )
      ..writeln(
        '- Pacotes ignorados: ${graph.skippedPackages == null ? 'não informado' : graph.skippedPackages!.length}',
      )
      ..writeln('- Erros: ${graph.errors ?? 'não informado'}')
      ..writeln(
        '- Análise: ${incomplete ? 'incompleta ou sem metadados suficientes' : 'completa'}',
      );
    if (moduleFilter != null && moduleFilter.isNotEmpty) {
      out.writeln('- Módulo: ${mdCode(moduleFilter)}');
    }
    if (symbolFilter != null && symbolFilter.isNotEmpty) {
      out.writeln('- Símbolo: ${mdCode(symbolFilter)}');
    }
    if (entries.isEmpty) {
      out.writeln('\nNenhum uso nesta página.');
    } else {
      for (final usage in entries) {
        final introducedLabel = usage.introduced ? ' · Novo na PR' : '';
        out.writeln(
          '- ${mdCode(usage.symbol)} · módulo ${mdCode(usage.module)} · '
          '${mdCode(usage.file)}:${usage.line}:${usage.column} · '
          'pacote ${mdCode(usage.package)} · '
          'de ${mdCode(usage.from)} para ${mdCode(usage.to)}$introducedLabel',
        );
      }
    }
    final pageCount = matches.isEmpty
        ? 0
        : (matches.length + safePageSize - 1) ~/ safePageSize;
    out.writeln('\nTotal de páginas: $pageCount.');
    return ToolOutput(out.toString());
  });

  Future<ToolOutput> images(
    String pr,
    String component,
    String story, {
    String? theme,
    bool includeBytes = false,
  }) => _guard(() async {
    final s = await loader.load(pr);
    final id = s.resolveComponent(component) ?? component;
    final why = <String>[];
    final refs = findImages(s, id, story.trim(), theme?.trim(), why);
    if (refs == null) return ToolOutput.error(why.join('\n'));
    final out = StringBuffer()
      ..writeln(
        '# Imagens de ${mdCode(id)} / ${mdCode(story)} (${mdCode(refs.theme)})',
      )
      ..writeln();
    final images = <ToolImage>[];
    for (final (label, path) in [
      ('Base', refs.base),
      ('Head', refs.head),
      ('Diff', refs.diff),
    ]) {
      if (path == null) continue;
      out.writeln('- $label: ${s.fileUrl(path)}');
      if (includeBytes) {
        final bytes = await store.bytes(s.slug, path, version: s.version);
        if (bytes != null) images.add(ToolImage(label, bytes));
      }
    }
    final link = s.studioUrl(component: id, story: story);
    if (link.isNotEmpty) out.writeln('- Studio: $link');
    if (includeBytes && images.isEmpty) {
      out.writeln(
        '\nNão foi possível baixar as imagens (ausentes ou grandes demais).',
      );
    }
    return ToolOutput(out.toString(), images: images);
  });
}
