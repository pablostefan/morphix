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

/// The six read-only tools, without the MCP wiring (testable with fake
/// HTTP clients). Nothing here writes to GitHub.
class MorphixService {
  MorphixService(this.loader);

  final PrLoader loader;

  MorphixProject get project => loader.project;
  PreviewStore get store => loader.store;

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
