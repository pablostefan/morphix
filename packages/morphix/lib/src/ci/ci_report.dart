import 'dart:convert';
import 'dart:io';

import 'ci_config.dart';
import 'ci_context.dart';
import 'ci_diff.dart';
import 'ci_errors.dart';
import 'ci_review.dart';
import 'ci_scopes.dart';

/// Marker that identifies the Morphix comment on a PR, so it is updated
/// instead of duplicated.
final prCommentMarker = '<!-- morphix-pr-compare$scopeSuffix -->';

/// Name of the status / check shown on the PR.
final reviewStatusName = ciScope.isEmpty
    ? 'Morphix Visual Review'
    : 'Morphix Visual Review ($ciScope)';

enum GateState {
  /// No visual change, or within `max_allowed_percent`.
  passed,

  /// Visual changes approved with the label.
  approved,

  /// Visual changes waiting for review and `fail_on_changes: true`.
  blocked,

  /// Visual changes waiting for review, informational only.
  pending,

  /// No diff ran (no Base yet, diff disabled, fork).
  skipped,

  /// The pipeline failed with an MX code.
  failed,
}

class GateVerdict {
  const GateVerdict(this.state, this.title, this.summary);

  final GateState state;
  final String title;
  final String summary;

  /// Whether the PR may merge as far as Morphix is concerned.
  bool get ok => state != GateState.blocked && state != GateState.failed;
}

Map<String, Object?>? readDiffReport(String path) {
  final file = File(path);
  if (!file.existsSync()) return null;
  try {
    final json = jsonDecode(file.readAsStringSync());
    return json is Map<String, Object?> ? json : null;
  } on FormatException {
    return null;
  }
}

/// Status of the PR as far as Morphix is concerned.
///
/// The visual rule is the one of [DiffConfig]. With [axes], the result is
/// the worst of the visual, the Figma (`axes.figma`, see [FigmaAxisKeys])
/// and the knob fuzz (`axes.fuzz.blocking`, see [FuzzAxisKeys]) states; the
/// graph and the AI axes never change the gate. One approval ([approved])
/// accepts changes but cannot validate a missing or suspect capture.
/// Without a Figma or blocking fuzz axis the result is
/// exactly the visual one.
GateVerdict evaluateGate({
  required DiffConfig diff,
  required DiffSummary? summary,
  required bool approved,
  MorphixCiError? error,
  ReviewAxes? axes,
}) {
  if (error != null) {
    return GateVerdict(GateState.failed, error.message, error.code.fix);
  }
  final visual = _visualGate(diff, summary, approved);
  final figma = _figmaGate(diff, axes?.figma, approved);
  final fuzz = _fuzzGate(diff, axes?.fuzz, approved);
  final a11y = _a11yGate(diff, axes?.a11y, approved);
  var verdict = figma == null ? visual : _worst(visual, figma);
  if (fuzz != null) verdict = _worst(verdict, fuzz);
  if (a11y != null) verdict = _worst(verdict, a11y);
  return verdict;
}

/// VoiceOver part of the gate; null unless the pull request introduces
/// findings and `a11y.gate: block` is set. Only **new** findings count, so a
/// design system with old problems is never blocked by them.
GateVerdict? _a11yGate(DiffConfig diff, ReviewAxis? a11y, bool approved) {
  if (a11y == null || !a11y.enabled) return null;
  final blocking = a11y.count(A11yAxisKeys.blocking);
  if (blocking == 0) return null;
  final what = '$blocking novo(s) problema(s) de VoiceOver em '
      '${a11y.count(A11yAxisKeys.components)} componente(s)';
  if (approved) {
    return GateVerdict(
      GateState.approved,
      'Problemas de VoiceOver aprovados',
      '$what. Aprovado com a etiqueta "${diff.approvalLabel}".',
    );
  }
  return GateVerdict(
    GateState.blocked,
    '${MorphixCiCode.a11yFindings.code}: a pull request adiciona problemas de '
        'VoiceOver',
    '$what. Corrija ou adicione a etiqueta "${diff.approvalLabel}" para aprovar.',
  );
}

/// Knob fuzz part of the gate; null unless it found blocking problems
/// (`fuzz.gate: block`). With `warn` the findings never touch the status.
GateVerdict? _fuzzGate(DiffConfig diff, ReviewAxis? fuzz, bool approved) {
  if (fuzz == null || !fuzz.enabled) return null;
  final blocking = fuzz.count(FuzzAxisKeys.blocking);
  if (blocking == 0) return null;
  final what = fuzz.data['comparison'] == 'available'
      ? '$blocking novo(s) problema(s) de layout encontrado(s) pelo teste de propriedades'
      : '$blocking problema(s) de layout encontrado(s) pelo teste de propriedades em '
          '${fuzz.count(FuzzAxisKeys.components)} componente(s)';
  if (approved) {
    return GateVerdict(
      GateState.approved,
      'Problemas do teste de propriedades aprovados',
      '$what. Aprovado com a etiqueta "${diff.approvalLabel}".',
    );
  }
  return GateVerdict(
    GateState.blocked,
    '${MorphixCiCode.fuzzFindings.code}: teste de propriedades encontrou problemas de layout',
    '$what. Corrija ou adicione a etiqueta "${diff.approvalLabel}" para aprovar.',
  );
}

GateVerdict _visualGate(DiffConfig diff, DiffSummary? summary, bool approved) {
  if (summary == null) {
    return const GateVerdict(
      GateState.skipped,
      'Comparação visual não realizada nesta execução',
      'A versão base ainda não foi publicada ou a comparação está desativada.',
    );
  }
  if (summary.captureFailures > 0) {
    return GateVerdict(
      GateState.failed,
      '${MorphixCiCode.captureFailed.code}: falha na captura da prévia da PR',
      '${summary.captureFailures} captura(s) sem renderização confirmada. '
          'Verifique a prévia e execute a comparação novamente.',
    );
  }
  final pct = summary.maxPercent.toStringAsFixed(2);
  final exceeds = summary.exceedsLimit(diff.maxAllowedPercent);
  if (summary.captureWarnings > 0 && (!exceeds || approved)) {
    return GateVerdict(
      GateState.pending,
      'Comparação visual inconclusiva',
      'Confira ${summary.captureWarnings} captura(s) no Studio.',
    );
  }
  if (!exceeds) {
    return GateVerdict(
      GateState.passed,
      'Comparação de imagens dentro do limite',
      '${summary.changedStories}/${summary.totalStories} variações alteradas '
          '(máximo $pct%).',
    );
  }
  final what = '${summary.changedComponents} componente(s), '
      '${summary.changedStories} variação(ões), até $pct%';
  if (approved) {
    return GateVerdict(
      GateState.approved,
      'Alterações visuais aprovadas',
      '$what. Aprovado com a etiqueta "${diff.approvalLabel}".',
    );
  }
  final how = 'Revise no Morphix Studio e adicione a '
      'etiqueta "${diff.approvalLabel}" para aprovar.';
  return diff.failOnChanges
      ? GateVerdict(
          GateState.blocked,
          '${MorphixCiCode.visualChanges.code}: alterações visuais precisam de revisão',
          '$what (limite ${diff.maxAllowedPercent}%). $how',
        )
      : GateVerdict(
          GateState.pending,
          'Alterações visuais detectadas (informativo)',
          '$what. $how',
        );
}

/// Figma part of the gate; null when the axis is off or found nothing.
GateVerdict? _figmaGate(DiffConfig diff, ReviewAxis? figma, bool approved) {
  if (figma == null || !figma.enabled) return null;
  final blocking = figma.count(FigmaAxisKeys.blocking);
  final warnings = figma.count(FigmaAxisKeys.warnings);
  if (blocking == 0 && warnings == 0) return null;
  final what = '${blocking + warnings} componente(s) diverge(m) do Figma'
      '${blocking > 0 ? ' ($blocking acima do limite)' : ''}';
  if (approved) {
    return GateVerdict(
      GateState.approved,
      'Divergências do Figma aprovadas',
      '$what. Aprovado com a etiqueta "${diff.approvalLabel}".',
    );
  }
  final how = 'Revise no Morphix Studio e adicione a '
      'etiqueta "${diff.approvalLabel}" para aprovar.';
  return blocking > 0
      ? GateVerdict(
          GateState.blocked,
          '${MorphixCiCode.figmaDivergence.code}: divergências do Figma precisam de revisão',
          '$what. $how',
        )
      : GateVerdict(
          GateState.pending,
          'Divergências do Figma (informativo)',
          '$what. $how',
        );
}

int _rank(GateState s) => switch (s) {
      GateState.skipped => 0,
      GateState.passed => 1,
      GateState.approved => 2,
      GateState.pending => 3,
      GateState.blocked => 4,
      GateState.failed => 5,
    };

/// The worse of two verdicts; ties keep [a]. The other one is mentioned in
/// the summary when it also needs attention.
GateVerdict _worst(GateVerdict a, GateVerdict b) {
  final (worse, other) = _rank(b.state) > _rank(a.state) ? (b, a) : (a, b);
  final mention = _rank(other.state) >= _rank(GateState.approved)
      ? ' Também: ${other.title}.'
      : '';
  return GateVerdict(worse.state, worse.title, '${worse.summary}$mention');
}

/// First line of the PR comment: icon, title and summary of the gate.
String verdictLine(GateVerdict verdict) {
  final icon = switch (verdict.state) {
    GateState.passed || GateState.approved => '✅',
    GateState.blocked || GateState.failed => '⛔',
    GateState.pending => '👀',
    GateState.skipped => 'ℹ️',
  };
  final prefix =
      verdict.state == GateState.blocked ? 'Revisão bloqueada · ' : '';
  return '$icon **$prefix${verdict.title}.** ${verdict.summary}';
}

/// Evidence stays valid when a label changes the verdict on the same SHA.
String _axisSummary(ReviewAxis axis, {required bool layout}) {
  final data = axis.data;
  if (data['failed'] == true) return 'falha na análise';
  final total = data['findings'];
  if (total is! int) return 'sem dados';
  final count = '$total ${total == 1 ? "achado" : "achados"}';
  if (layout &&
      (data['comparison'] == 'partial' || data['truncated'] == true)) {
    return '$count (análise parcial)';
  }
  final comparable = layout
      ? data['comparison'] == 'available'
      : data[A11yAxisKeys.baseAvailable] == true;
  final added = data['newFindings'];
  if (!comparable || added is! int) return '$count (sem comparação)';
  return '$count ($added ${added == 1 ? "novo" : "novos"})';
}

/// Replaces the verdict line of an existing comment (after an approval).
String replaceVerdictLine(String body, GateVerdict verdict) {
  final lines = body.split('\n');
  var i = lines.indexOf('## Revisão visual do Morphix');
  if (i < 0) i = lines.indexOf('## Morphix Visual Review');
  if (i < 0 || i + 2 >= lines.length) return body;
  lines[i + 2] = verdictLine(verdict);
  return lines.join('\n');
}

/// Builds the Studio and preview URLs of one comparison.
class StudioLinks {
  StudioLinks({
    required this.siteUrl,
    this.pagesUnavailable = false,
    this.reviewOrigin = '',
    required this.ctx,
    required this.changedIds,
  });

  final String siteUrl;
  final bool pagesUnavailable;
  final String reviewOrigin;
  final CiContext ctx;
  final List<String> changedIds;

  bool get hasSite => siteUrl.isNotEmpty;

  String get _pr {
    if (!ctx.isPullRequest) return '';
    if (ctx.provider == CiProvider.github) {
      return '&pr=${ctx.prNumber}&repo=${Uri.encodeQueryComponent(ctx.repoSlug)}';
    }
    return ctx.prUrl.isEmpty
        ? ''
        : '&prUrl=${Uri.encodeQueryComponent(ctx.prUrl)}';
  }

  String compare({String? component, String? story, bool diff = false}) {
    final id = component ?? (changedIds.isEmpty ? '' : changedIds.first);
    final origin = _cleanReviewOrigin(reviewOrigin);
    final root = origin.isEmpty ? siteUrl : origin;
    final previews = origin.isEmpty || siteUrl.isEmpty
        ? ''
        : '&baseUrl=${Uri.encodeQueryComponent(_branchPreview(ctx.baseSlug))}'
            '&headUrl=${Uri.encodeQueryComponent(_branchPreview(ctx.branchSlug))}';
    return '$root/?compare=1&component=$id'
        '${story == null ? '' : '&story=$story'}'
        '&base=${ctx.baseSlug}&head=${ctx.branchSlug}'
        '&vbase=${ctx.baseShortSha}&vhead=${ctx.shortSha}'
        '&changed=${changedIds.join(',')}$_pr'
        '$previews'
        '${diff ? '&mode=diff' : ''}';
  }

  String _branchPreview(String slug) {
    final root = siteUrl.endsWith('/') ? siteUrl : '$siteUrl/';
    return Uri.parse(root).resolve('$slug/').toString();
  }

  String direct(String slug, String id, String version) =>
      '$siteUrl/$slug/$id?v=$version';

  String asset(String path) =>
      '$siteUrl/${ctx.branchSlug}/$path?v=${ctx.shortSha}';
}

String _cleanReviewOrigin(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      (uri.path.isNotEmpty && uri.path != '/') ||
      uri.hasQuery ||
      uri.hasFragment) {
    return '';
  }
  return uri.replace(path: '', query: null, fragment: null).toString();
}

/// Components and stories listed before the rest is folded or left to Studio.
const _maxVisibleRows = 5;
const _maxVisibleThumbs = 5;

/// Size limit of the whole PR comment. GitHub cuts comments at 65,536
/// characters; the margin covers the job summary and provider quirks.
const maxCommentLength = 60000;

String _pct(double v) =>
    v >= 10 ? '${v.toStringAsFixed(1)}%' : '${v.toStringAsFixed(2)}%';

/// Folded blocks of the PR comment, in the fixed order they are shown and
/// get the character budget (contract 5 of `docs/plans/shared-foundation.md`).
enum CommentBlock {
  /// Impact of the change (graph, `ci_impact.dart`).
  impact,

  /// Explanations per component (deterministic or AI, `ci_explain.dart`).
  explain,

  /// Divergent Figma tokens (`ci_figma.dart`).
  figma,

  /// Layout problems found by the knob fuzz (`ci_fuzz.dart`).
  fuzz,

  /// VoiceOver findings and reading changes (`ci_a11y.dart`).
  a11y,
}

/// One `<details>` block of an axis, placed after the thumbnails.
class CommentDetails {
  const CommentDetails({
    required this.block,
    required this.summary,
    required this.items,
    required this.render,
  });

  final CommentBlock block;

  /// Text of `<summary>`, e.g. `Impact (4 dependents)`.
  final String summary;

  /// Number of entries, shown when the block does not fit the budget.
  final int items;

  /// Markdown body for at most `budget` characters. A body longer than the
  /// budget is replaced by "N items, see them in Morphix Studio.".
  final String Function(int budget) render;
}

String _detailsBlock(String summary, String body) =>
    '\n<details>\n<summary>$summary</summary>\n\n$body\n\n</details>\n';

String _detailsStub(CommentDetails d) =>
    _detailsBlock(d.summary, '${d.items} item(ns), veja no Morphix Studio.');

/// Markdown of the PR comment. Same text on GitHub, Azure DevOps and GitLab.
///
/// The optional axis slots ([aiSummary], [figmaColumn], [readingColumn],
/// [details], [axes]) leave the comment exactly as it was when empty. The
/// comment stays under [maxLength]: past it, the folded components and then
/// the [details] blocks, in [CommentBlock] order, are cut and point to the
/// Studio.
String buildPrComment({
  required CiContext ctx,
  required MorphixCiConfig config,
  required List<Map<String, Object?>> head,
  required List<Map<String, Object?>> base,
  required Map<String, ComponentChange> changes,
  required Map<String, Object?>? report,
  required GateVerdict verdict,
  required StudioLinks links,
  List<String> notes = const [],
  ReviewAxes? axes,
  String aiSummary = '',
  Map<String, String>? figmaColumn,
  Map<String, String>? readingColumn,
  List<CommentDetails> details = const [],
  int maxLength = maxCommentLength,
}) {
  final headById = {for (final c in head) '${c['id']}': c};
  final baseById = {for (final c in base) '${c['id']}': c};
  final diffComps = (report?['components'] as Map?) ?? const {};
  final hasComparison =
      changes.values.any((c) => c == ComponentChange.modified);
  final comparisonId = hasComparison
      ? changes.entries
          .firstWhere((e) => e.value == ComponentChange.modified)
          .key
      : null;

  final summary = report == null ? null : DiffSummary.fromReport(report);
  final state = CommentState(
    sha: ctx.sha,
    summary: summary,
    studioUrl: links.hasSite
        ? links.compare(component: comparisonId, diff: hasComparison)
        : '',
    axes: axes,
  );
  final out = StringBuffer()
    ..writeln(prCommentMarker)
    ..write(ciScope.isEmpty ? '' : '**Escopo** `$ciScope`\n\n')
    ..writeln(state.encode())
    ..writeln('## Revisão visual do Morphix')
    ..writeln()
    ..writeln(verdictLine(verdict))
    ..writeln();
  final checks = [
    if ((axes?.fuzz?.enabled == true || axes?.a11y?.enabled == true) &&
        verdict.state != GateState.passed &&
        summary != null)
      if (summary.captureFailures > 0 || summary.captureWarnings > 0)
        '**Imagens** · verificar capturas'
      else
        '**Imagens** · ${summary.changedStories}/${summary.totalStories} variações alteradas',
    if (axes?.fuzz case final fuzz? when fuzz.enabled)
      '**Limites visuais** · ${_axisSummary(fuzz, layout: true)}',
    if (axes?.a11y case final a11y? when a11y.enabled)
      '**Acessibilidade** · ${_axisSummary(a11y, layout: false)}',
  ];
  if (checks.isNotEmpty) {
    out
      ..writeln(checks.join('  \n'))
      ..writeln();
  }
  out
    ..writeln('**Base** ${ctx.baseBranch} → **Head** ${ctx.branch}')
    ..writeln();

  final issues =
      (report?['captureIssues'] as List? ?? const []).whereType<Map>().toList();
  if (issues.isNotEmpty) {
    String label(Object? value) =>
        '$value'.replaceAll(RegExp(r'[^a-zA-Z0-9_.-]'), '_');
    out
      ..writeln('### Capturas a verificar (${issues.length})')
      ..writeln();
    for (final issue in issues.take(8)) {
      final side = issue['side'] == 'base' ? 'Antes' : 'Depois';
      final reason = switch (issue['reason']) {
        'renderError' => 'falha de renderização do Flutter',
        'empty' => 'imagem possivelmente vazia',
        _ => 'Flutter não confirmou a prévia',
      };
      out.writeln(
          '- `${label(issue['componentId'])}/${label(issue['storyId'])}` '
          '· $side · ${label(issue['theme'])} · $reason');
    }
    if (issues.length > 8) {
      out.writeln('Mais ${issues.length - 8} no relatório.');
    }
    out
      ..writeln()
      ..writeln(
          'Para telas e etapas de fluxo, confira se a anotação é `@MorphixPage`.')
      ..writeln();
  }

  if (changes.containsValue(ComponentChange.added) &&
      diffComps.values.any((c) => c is Map && c['status'] == 'added')) {
    out
      ..writeln('Componentes novos contam como 100% no gate visual, pois ainda '
          'não têm uma versão anterior. Esse valor não representa uma comparação.')
      ..writeln();
  }

  if (links.hasSite && (changes.isNotEmpty || issues.isNotEmpty)) {
    out
      ..writeln(
          '[**Abrir no Morphix Studio**](${links.compare(component: comparisonId, diff: hasComparison)})')
      ..writeln();
  } else if (links.pagesUnavailable) {
    out
      ..writeln(
        'Não foi possível confirmar que o GitHub Pages está ativo. '
        'Para revisar localmente, sirva a raiz da branch '
        '`${config.previews.ghPagesBranch}` com um servidor estático.',
      )
      ..writeln();
  } else if (!links.hasSite) {
    out
      ..writeln(
        'As prévias foram salvas no artefato `morphix-site$scopeSuffix` desta execução. '
        'Baixe-o e abra `index.html` usando um servidor estático.',
      )
      ..writeln();
  }
  if (aiSummary.isNotEmpty) {
    out
      ..writeln(aiSummary)
      ..writeln();
  }

  // Parts after the visible rows, assembled at the end within the budget.
  var foldedRows = const <_Row>[];
  var tableHeader = '';
  final thumbsOut = StringBuffer();
  if (changes.isEmpty) {
    if (issues.isEmpty) {
      out.writeln('Nenhum componente foi alterado nesta pull request.');
    }
  } else {
    tableHeader = [
      '| ${[
        'Componente',
        'Alteração',
        'Variações',
        'Diferença visual',
        if (figmaColumn != null) 'Figma',
        if (readingColumn != null) 'Leitura',
        'Links'
      ].join(' | ')} |',
      '| ${[
        '---',
        ':---:',
        ':---:',
        ':---:',
        if (figmaColumn != null) ':---:',
        if (readingColumn != null) ':---:',
        '---'
      ].join(' | ')} |',
    ].join('\n');
    final rows = <_Row>[];
    final thumbs = <_Thumb>[];
    final newThumbs = <({
      String title,
      String id,
      String story,
      String name,
      String image
    })>[];
    for (final id in changes.keys) {
      final change = changes[id]!;
      final comp = headById[id] ?? baseById[id] ?? const {};
      final title = '${comp['title'] ?? id}';
      int count(Map<String, Object?>? c) =>
          (c?['stories'] as List?)?.length ?? 0;
      final b = count(baseById[id]);
      final h = count(headById[id]);
      final stories = baseById[id] != null && headById[id] != null && b != h
          ? '$b → $h'
          : '${headById[id] != null ? h : b}';
      final cd = diffComps[id];
      var cell = change == ComponentChange.added ? '🆕 novo' : '—';
      var maxPct = -1.0;
      if (cd is Map) {
        final status = cd['status'];
        if (status == 'changed') {
          final p =
              (cd['maxContentDiffPercent'] ?? cd['maxDiffPercent'] ?? 0) as num;
          maxPct = p.toDouble();
          cell =
              '🔴 ${_pct(maxPct)} (${cd['changedStories'] ?? 0}/${cd['totalStories'] ?? 0})';
          final storyNames = {
            for (final s in (comp['stories'] as List?) ?? const [])
              if (s is Map) '${s['id']}': '${s['name'] ?? s['id']}',
          };
          final storyDiffs = (cd['stories'] as Map?) ?? const {};
          for (final e in storyDiffs.entries) {
            final s = e.value;
            if (s is Map &&
                s['status'] == 'changed' &&
                s['diffImage'] != null) {
              final c =
                  (s['contentDiffPercent'] ?? s['diffPercent'] ?? 0) as num;
              final screen = s['contentDiffPercent'] != null
                  ? s['diffPercent'] as num?
                  : null;
              thumbs.add(
                _Thumb(
                  pct: c.toDouble(),
                  screenPct: screen?.toDouble(),
                  title: title,
                  id: id,
                  story: '${e.key}',
                  storyName: storyNames['${e.key}'] ?? '${e.key}',
                  base: '${s['baseImage']}',
                  diff: '${s['diffImage']}',
                  head: '${s['headImage']}',
                ),
              );
            }
          }
        } else if (status == 'added') {
          if (change == ComponentChange.added) {
            final storyNames = {
              for (final s in (comp['stories'] as List?) ?? const [])
                if (s is Map) '${s['id']}': '${s['name'] ?? s['id']}',
            };
            for (final entry in ((cd['stories'] as Map?) ?? const {}).entries) {
              final story = entry.value;
              if (story is Map &&
                  story['headImage'] is String &&
                  (story['headImage'] as String).isNotEmpty) {
                newThumbs.add((
                  title: title,
                  id: id,
                  story: '${entry.key}',
                  name: storyNames['${entry.key}'] ?? '${entry.key}',
                  image: story['headImage'] as String
                ));
              }
            }
          }
        } else if (status == 'removed') {
          cell = '🗑️ removido';
        } else {
          cell = issues.any((issue) => issue['componentId'] == id)
              ? '⚠️ Verificar captura'
              : '🟢 0.00%';
        }
      }
      final linkCell = links.hasSite
          ? [
              if (change == ComponentChange.added)
                '[Ver componente no Morphix Studio](${links.compare(component: id)})'
              else
                '[Comparar](${links.compare(component: id, diff: cell.startsWith('🔴'))})',
              if (change != ComponentChange.added)
                '[Base](${links.direct(ctx.baseSlug, id, ctx.baseShortSha)})',
              if (change == ComponentChange.modified)
                '[Head](${links.direct(ctx.branchSlug, id, ctx.shortSha)})',
            ].join(' · ')
          : '—';
      final cells = [
        '**$title**',
        switch (change) {
          ComponentChange.added => 'adicionado',
          ComponentChange.modified => 'modificado',
          ComponentChange.removed => 'removido',
        },
        stories,
        cell,
        if (figmaColumn != null) figmaColumn[id] ?? '—',
        if (readingColumn != null) readingColumn[id] ?? '—',
        linkCell,
      ];
      rows.add(
        _Row(pct: maxPct, title: title, line: '| ${cells.join(' | ')} |'),
      );
    }

    // Biggest visual diff first, then by name; only the first
    // [_maxVisibleRows] stay visible, so the comment does not grow with the
    // size of the pull request.
    rows.sort((a, b) {
      final byPct = b.pct.compareTo(a.pct);
      return byPct != 0 ? byPct : a.title.compareTo(b.title);
    });
    out
      ..writeln(tableHeader)
      ..writeln(rows.take(_maxVisibleRows).map((r) => r.line).join('\n'));
    foldedRows = rows.skip(_maxVisibleRows).toList();

    if (newThumbs.isNotEmpty && links.hasSite) {
      thumbsOut
        ..writeln()
        ..writeln('### Novos componentes para conhecer')
        ..writeln()
        ..writeln(
            'Estes componentes ainda não possuem uma versão anterior para comparar.')
        ..writeln()
        ..writeln('| Variação | Prévia |')
        ..writeln('| --- | :---: |');
      for (final t in newThumbs.take(_maxVisibleThumbs)) {
        final url = links.compare(component: t.id, story: t.story);
        thumbsOut.writeln('| [**${t.title}** · ${t.name}]($url) | '
            '<img src="${links.asset(t.image)}" width="200" alt="Prévia ${t.id} ${t.story}" /> |');
      }
      if (newThumbs.length > _maxVisibleThumbs) {
        thumbsOut.writeln(
            '\n+${newThumbs.length - _maxVisibleThumbs} outras variações, veja no Morphix Studio.');
      }
    }

    if (thumbs.isNotEmpty && links.hasSite) {
      thumbs.sort((a, b) => b.pct.compareTo(a.pct));
      thumbsOut
        ..writeln()
        ..writeln('### Comparação visual (Antes · Diferença · Depois)')
        ..writeln()
        ..writeln('| Variação | Diferença | Antes | Diferença | Depois |')
        ..writeln('| --- | :---: | :---: | :---: | :---: |');
      for (final t in thumbs.take(_maxVisibleThumbs)) {
        final url = links.compare(component: t.id, story: t.story, diff: true);
        String img(String p, String alt) =>
            '<img src="${links.asset(p)}" width="200" alt="$alt ${t.id} ${t.story}" />';
        final screen = t.screenPct == null
            ? ''
            : '<br/><sub>(${_pct(t.screenPct!)} da tela)</sub>';
        thumbsOut.writeln(
          '| [**${t.title}** · ${t.storyName}]($url) | **${_pct(t.pct)}**$screen | '
          '${img(t.base, 'Antes')} | ${img(t.diff, 'Diferença')} | ${img(t.head, 'Depois')} |',
        );
      }
      if (thumbs.length > _maxVisibleThumbs) {
        thumbsOut
          ..writeln()
          ..writeln(
            '+${thumbs.length - _maxVisibleThumbs} outras variações alteradas, '
            'veja no Morphix Studio.',
          );
      }
    }
  }

  final tail = StringBuffer();
  if (verdict.state == GateState.blocked ||
      (verdict.state == GateState.pending &&
          ((summary?.captureWarnings ?? 0) == 0 ||
              summary!.exceedsLimit(config.diff.maxAllowedPercent)))) {
    final how = ctx.provider == CiProvider.github
        ? 'comente `/morphix approve` ou adicione a etiqueta `${config.diff.approvalLabel}`'
        : 'adicione a etiqueta `${config.diff.approvalLabel}`';
    final figma = axes?.figma;
    final figmaBlocks = figma != null &&
        figma.enabled &&
        figma.count(FigmaAxisKeys.blocking) > 0;
    final fuzz = axes?.fuzz;
    final fuzzBlocks =
        fuzz != null && fuzz.enabled && fuzz.count(FuzzAxisKeys.blocking) > 0;
    final a11y = axes?.a11y;
    final a11yBlocks =
        a11y != null && a11y.enabled && a11y.count(A11yAxisKeys.blocking) > 0;
    final also = [
      if (figmaBlocks) 'as divergências do Figma',
      if (fuzzBlocks) 'os problemas do teste de propriedades',
      if (a11yBlocks) 'os problemas de VoiceOver',
    ];
    tail
      ..writeln()
      ..writeln(
        also.isNotEmpty
            ? 'Para aprovar estas alterações, $how. '
                'A aprovação também aceita ${also.join(' e ')}.'
            : 'Para aprovar estas alterações visuais, $how.',
      );
  }
  if (verdict.state == GateState.failed) {
    tail
      ..writeln()
      ..writeln('**Correção:** ${verdict.summary}');
  }
  for (final note in notes) {
    tail
      ..writeln()
      ..writeln('> $note');
  }
  if (ctx.runUrl.isNotEmpty) {
    tail
      ..writeln()
      ..writeln('<sub>Publicado por [esta execução](${ctx.runUrl}).</sub>');
  }

  // Budget: what is always shown first, then the folded components, then
  // each axis block in [CommentBlock] order. A block that does not fit
  // becomes a stub pointing to the Studio.
  final blocks = [...details]
    ..sort((a, b) => a.block.index.compareTo(b.block.index));
  final stubs = [for (final d in blocks) _detailsStub(d)];
  var budget = maxLength -
      out.length -
      thumbsOut.length -
      tail.length -
      stubs.fold<int>(0, (sum, s) => sum + s.length);

  final folded = _foldedRows(foldedRows, tableHeader, budget);
  budget -= folded.length;
  out.write(folded);
  out.write(thumbsOut);
  for (var i = 0; i < blocks.length; i++) {
    final d = blocks[i];
    // This block's stub is already reserved in [budget].
    final room = budget + stubs[i].length - _detailsBlock(d.summary, '').length;
    final body = room > 0 ? d.render(room) : '';
    final text = room > 0 && body.length <= room
        ? _detailsBlock(d.summary, body)
        : stubs[i];
    budget -= text.length - stubs[i].length;
    out.write(text);
  }
  out.write(tail);
  return out.toString();
}

/// `<details>` with the components past [_maxVisibleRows], cut to [budget]
/// characters with a pointer to the Studio for the rest.
String _foldedRows(List<_Row> rest, String tableHeader, int budget) {
  if (rest.isEmpty) return '';
  String block(List<_Row> rows, int hidden) =>
      '\n<details>\n<summary>+${rest.length} outros componentes</summary>\n\n'
      '${rows.isEmpty ? '' : '$tableHeader\n${rows.map((r) => r.line).join('\n')}\n'}'
      '${hidden == 0 ? '' : '\n+$hidden outros componentes, veja no Morphix Studio.\n'}'
      '\n</details>\n';
  final full = block(rest, 0);
  if (full.length <= budget) return full;
  var kept = 0;
  while (kept < rest.length &&
      block(rest.take(kept + 1).toList(), rest.length - kept - 1).length <=
          budget) {
    kept++;
  }
  return block(rest.take(kept).toList(), rest.length - kept);
}

/// Diff result stored in the PR comment, so approving (a label or
/// `/morphix approve`) re-evaluates the gate without rebuilding anything.
///
/// [axes] is written only when an axis other than the visual one ran, so a
/// comment without new axes is the same as before; comments written before
/// [axes] existed still parse (with [axes] null).
class CommentState {
  const CommentState({
    required this.sha,
    this.summary,
    this.studioUrl = '',
    this.axes,
  });

  final String sha;
  final DiffSummary? summary;
  final String studioUrl;
  final ReviewAxes? axes;

  static const _prefix = '<!-- morphix-state ';

  String encode() {
    final json = jsonEncode({
      'sha': sha,
      'studioUrl': studioUrl,
      if (summary != null)
        'summary': {
          'changedComponents': summary!.changedComponents,
          'changedStories': summary!.changedStories,
          'totalStories': summary!.totalStories,
          'maxContentDiffPercent': summary!.maxPercent,
          if (summary!.captureFailures > 0)
            'captureFailures': summary!.captureFailures,
          if (summary!.captureWarnings > 0)
            'captureWarnings': summary!.captureWarnings,
        },
      if (axes != null && axes!.hasExtraAxes) 'axes': axes!.toJson(),
    });
    // `\u003e` never ends the HTML comment early (JSON reads it back as `>`).
    return '$_prefix${json.replaceAll('>', r'\u003e')} -->';
  }

  static CommentState? parse(String body) {
    final start = body.indexOf(_prefix);
    if (start < 0) return null;
    final end = body.indexOf(' -->', start);
    if (end < 0) return null;
    try {
      final json = jsonDecode(body.substring(start + _prefix.length, end));
      if (json is! Map<String, Object?>) return null;
      return CommentState(
        sha: '${json['sha'] ?? ''}',
        studioUrl: '${json['studioUrl'] ?? ''}',
        summary: json['summary'] is Map
            ? DiffSummary.fromReport({'summary': json['summary']})
            : null,
        axes: json['axes'] is Map ? ReviewAxes.fromJson(json['axes']) : null,
      );
    } on FormatException {
      return null;
    }
  }
}

class _Row {
  _Row({required this.pct, required this.title, required this.line});

  final double pct;
  final String title;
  final String line;
}

class _Thumb {
  _Thumb({
    required this.pct,
    this.screenPct,
    required this.title,
    required this.id,
    required this.story,
    required this.storyName,
    required this.base,
    required this.diff,
    required this.head,
  });

  final double pct;
  final double? screenPct;
  final String title;
  final String id;
  final String story;
  final String storyName;
  final String base;
  final String diff;
  final String head;
}

/// Comment shown when the pipeline stops with an MX error.
String buildErrorComment(CiContext ctx, MorphixCiError error) {
  final out = StringBuffer()
    ..writeln(prCommentMarker)
    ..write(ciScope.isEmpty ? '' : '**Escopo** `$ciScope`\n\n')
    ..writeln('## Revisão visual do Morphix')
    ..writeln()
    ..writeln('⛔ **${error.message}**')
    ..writeln()
    ..writeln('**Correção:** ${error.code.fix}');
  if (ctx.runUrl.isNotEmpty) {
    out
      ..writeln()
      ..writeln('<sub>Veja [o log da execução](${ctx.runUrl}).</sub>');
  }
  return out.toString();
}

/// Appends [markdown] to the CI's job summary when the CI has one.
void writeJobSummary(
  String markdown, {
  Map<String, String>? env,
  String azureFileName = 'morphix-summary.md',
}) {
  final e = env ?? Platform.environment;
  final gh = e['GITHUB_STEP_SUMMARY'];
  if (gh != null && gh.isNotEmpty) {
    File(gh).writeAsStringSync('$markdown\n', mode: FileMode.append);
    return;
  }
  if (e['TF_BUILD'] != null) {
    final dir = e['AGENT_TEMPDIRECTORY'] ?? Directory.systemTemp.path;
    final file = File('$dir/$azureFileName')..writeAsStringSync(markdown);
    stdout.writeln('##vso[task.uploadsummary]${file.path}');
  }
}
