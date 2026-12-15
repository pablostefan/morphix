/// RC / Release Cut snapshots, Git PR range extraction, and pairwise cut diffing
/// (docs/plans/impact-center.md, IC3).
///
/// By default, creating a new RC compares the previous RC cut up to the current
/// RC (`previousRC -> currentRC`), consolidating all PRs, component changes,
/// token changes, and transitive blast radius into `schemaVersion: 1` JSON.
library;

import 'dart:convert';

import 'ci_config.dart';
import 'ci_cut_fuzz.dart';
import 'ci_fuzz.dart';
import 'ci_impact_center.dart';
import 'ci_process.dart';

/// Matches a Git ref name (tag or branch) against configured glob patterns
/// (e.g. `v*-rc.*`, `rc/*`, `release/*`).
bool matchesCutRefPattern(String ref, List<String> patterns) {
  final normalized = ref
      .replaceFirst(RegExp(r'^refs/tags/'), '')
      .replaceFirst(RegExp(r'^refs/heads/'), '')
      .trim();
  if (normalized.isEmpty) return false;
  for (final pattern in patterns) {
    final p = pattern.trim();
    if (p.isEmpty) continue;
    final regex = _globToRegExp(p);
    if (regex.hasMatch(normalized)) return true;
  }
  return false;
}

RegExp _globToRegExp(String pattern) {
  final buf = StringBuffer('^');
  for (var i = 0; i < pattern.length; i++) {
    final ch = pattern[i];
    if (ch == '*') {
      buf.write('.*');
    } else if (ch == '?') {
      buf.write('.');
    } else if (r'\.+^$()[]{}|'.contains(ch)) {
      buf.write('\\$ch');
    } else {
      buf.write(ch);
    }
  }
  buf.write(r'$');
  return RegExp(buf.toString());
}

/// Safe slug for an RC cut ref (`v1.4.0-rc.2` -> `v1-4-0-rc-2`).
String cutSlugify(String ref) => ref
    .replaceFirst(RegExp(r'^refs/tags/'), '')
    .replaceFirst(RegExp(r'^refs/heads/'), '')
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');

// ---------------------------------------------------------------------------
// Snapshot models (`_morphix/impact/cuts/<cutSlug>.json`)
// ---------------------------------------------------------------------------

class ImpactCutComponentSnapshot {
  const ImpactCutComponentSnapshot({
    required this.id,
    required this.title,
    this.kind = 'component',
    this.category = '',
    this.documented = false,
    this.storyCount = 0,
    this.sourcePaths = const [],
    this.symbolHashes = const {},
  });

  factory ImpactCutComponentSnapshot.fromJson(Map<String, Object?> json) =>
      ImpactCutComponentSnapshot(
        id: '${json['id'] ?? ''}',
        title: '${json['title'] ?? json['id'] ?? ''}',
        kind: '${json['kind'] ?? 'component'}',
        category: '${json['category'] ?? ''}',
        documented: json['documented'] == true,
        storyCount: _int(json['storyCount']),
        sourcePaths: _strings(json['sourcePaths']),
        symbolHashes: json['symbolHashes'] is Map
            ? {
                for (final e in (json['symbolHashes'] as Map).entries)
                  '${e.key}': '${e.value ?? ''}',
              }
            : const {},
      );

  final String id;
  final String title;
  final String kind;
  final String category;
  final bool documented;
  final int storyCount;
  final List<String> sourcePaths;
  final Map<String, String> symbolHashes;

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'kind': kind,
        'category': category,
        'documented': documented,
        'storyCount': storyCount,
        'sourcePaths': sourcePaths,
        'symbolHashes': symbolHashes,
      };
}

class ImpactCutTokenSnapshot {
  const ImpactCutTokenSnapshot({
    required this.id,
    required this.name,
    this.file = '',
    this.hash = '',
  });

  factory ImpactCutTokenSnapshot.fromJson(Map<String, Object?> json) =>
      ImpactCutTokenSnapshot(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? json['id'] ?? ''}',
        file: '${json['file'] ?? ''}',
        hash: '${json['hash'] ?? ''}',
      );

  final String id;
  final String name;
  final String file;
  final String hash;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'file': file,
        'hash': hash,
      };
}

class ImpactCutEdgeSnapshot {
  const ImpactCutEdgeSnapshot({
    required this.from,
    required this.to,
    required this.kind,
  });

  factory ImpactCutEdgeSnapshot.fromJson(Map<String, Object?> json) =>
      ImpactCutEdgeSnapshot(
        from: '${json['from'] ?? ''}',
        to: '${json['to'] ?? ''}',
        kind: '${json['kind'] ?? 'uses'}',
      );

  final String from;
  final String to;
  final String kind;

  Map<String, Object?> toJson() => {'from': from, 'to': to, 'kind': kind};
}

class ImpactCutSnapshot {
  const ImpactCutSnapshot({
    this.fuzz,
    required this.id,
    required this.label,
    required this.ref,
    required this.refKind,
    required this.sha,
    required this.createdAt,
    this.package = '',
    this.components = const [],
    this.tokens = const [],
    this.edges = const [],
  });

  factory ImpactCutSnapshot.fromJson(Map<String, Object?> json) {
    if (json['schemaVersion'] != impactCenterSchemaVersion) {
      throw FormatException(
        'Unsupported cut snapshot schemaVersion: ${json['schemaVersion']}',
      );
    }
    return ImpactCutSnapshot(
      fuzz: CutFuzzSnapshot.read(json['fuzz']),
      id: '${json['id'] ?? ''}',
      label: '${json['label'] ?? ''}',
      ref: '${json['ref'] ?? ''}',
      refKind: '${json['refKind'] ?? 'tag'}',
      sha: '${json['sha'] ?? ''}',
      createdAt: '${json['createdAt'] ?? ''}',
      package: '${json['package'] ?? ''}',
      components: [
        for (final m in _maps(json['components']))
          ImpactCutComponentSnapshot.fromJson(m),
      ],
      tokens: [
        for (final m in _maps(json['tokens']))
          ImpactCutTokenSnapshot.fromJson(m),
      ],
      edges: [
        for (final m in _maps(json['edges'])) ImpactCutEdgeSnapshot.fromJson(m),
      ],
    );
  }

  final CutFuzzSnapshot? fuzz;
  final String id;
  final String label;
  final String ref;
  final String refKind;
  final String sha;
  final String createdAt;
  final String package;
  final List<ImpactCutComponentSnapshot> components;
  final List<ImpactCutTokenSnapshot> tokens;
  final List<ImpactCutEdgeSnapshot> edges;

  Map<String, Object?> toJson() => {
        'schemaVersion': impactCenterSchemaVersion,
        if (fuzz != null) 'fuzz': fuzz!.toJson(),
        'id': id,
        'label': label,
        'ref': ref,
        'refKind': refKind,
        'sha': sha,
        'createdAt': createdAt,
        'package': package,
        'components': [for (final c in components) c.toJson()],
        'tokens': [for (final t in tokens) t.toJson()],
        'edges': [for (final e in edges) e.toJson()],
      };
}

// ---------------------------------------------------------------------------
// Cut Diff models (`_morphix/impact/cuts/diffs/<from>__<to>.json`)
// ---------------------------------------------------------------------------

class ImpactCutRefMeta {
  const ImpactCutRefMeta({
    required this.id,
    required this.label,
    required this.ref,
    required this.sha,
  });

  factory ImpactCutRefMeta.fromJson(Map<String, Object?> json) =>
      ImpactCutRefMeta(
        id: '${json['id'] ?? ''}',
        label: '${json['label'] ?? ''}',
        ref: '${json['ref'] ?? ''}',
        sha: '${json['sha'] ?? ''}',
      );

  final String id;
  final String label;
  final String ref;
  final String sha;

  Map<String, Object?> toJson() => {
        'id': id,
        'label': label,
        'ref': ref,
        'sha': sha,
      };
}

class ImpactCutDiffPr {
  const ImpactCutDiffPr({
    required this.number,
    this.title = '',
    this.author = '',
    this.risk = ImpactRiskLevels.low,
    this.changedCount = 0,
    this.impactedCount = 0,
    this.prUrl = '',
  });

  factory ImpactCutDiffPr.fromJson(Map<String, Object?> json) =>
      ImpactCutDiffPr(
        number: '${json['number'] ?? ''}',
        title: '${json['title'] ?? ''}',
        author: '${json['author'] ?? ''}',
        risk: '${json['risk'] ?? ImpactRiskLevels.low}',
        changedCount: _int(json['changedCount']),
        impactedCount: _int(json['impactedCount']),
        prUrl: '${json['prUrl'] ?? ''}',
      );

  final String number;
  final String title;
  final String author;
  final String risk;
  final int changedCount;
  final int impactedCount;
  final String prUrl;

  Map<String, Object?> toJson() => {
        'number': number,
        'title': title,
        'author': author,
        'risk': risk,
        'changedCount': changedCount,
        'impactedCount': impactedCount,
        if (prUrl.isNotEmpty) 'prUrl': prUrl,
      };
}

class ImpactCutDiffComponent {
  const ImpactCutDiffComponent({
    required this.id,
    required this.title,
    this.kind = 'component',
    required this.change,
    this.impactedCount = 0,
    this.prs = const [],
  });

  factory ImpactCutDiffComponent.fromJson(Map<String, Object?> json) =>
      ImpactCutDiffComponent(
        id: '${json['id'] ?? ''}',
        title: '${json['title'] ?? json['id'] ?? ''}',
        kind: '${json['kind'] ?? 'component'}',
        change: '${json['change'] ?? 'modified'}',
        impactedCount: _int(json['impactedCount']),
        prs: _strings(json['prs']),
      );

  final String id;
  final String title;
  final String kind;
  final String change;
  final int impactedCount;
  final List<String> prs;

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'kind': kind,
        'change': change,
        'impactedCount': impactedCount,
        'prs': prs,
      };
}

class ImpactCutDiffToken {
  const ImpactCutDiffToken({
    required this.name,
    required this.change,
    this.impactedCount = 0,
  });

  factory ImpactCutDiffToken.fromJson(Map<String, Object?> json) =>
      ImpactCutDiffToken(
        name: '${json['name'] ?? ''}',
        change: '${json['change'] ?? 'modified'}',
        impactedCount: _int(json['impactedCount']),
      );

  final String name;
  final String change;
  final int impactedCount;

  Map<String, Object?> toJson() => {
        'name': name,
        'change': change,
        'impactedCount': impactedCount,
      };
}

class ImpactCutDiffDependent {
  const ImpactCutDiffDependent({
    required this.id,
    required this.title,
    this.kind = 'widget',
    required this.depth,
    this.via = const [],
    this.chain = const [],
  });

  factory ImpactCutDiffDependent.fromJson(Map<String, Object?> json) =>
      ImpactCutDiffDependent(
        id: '${json['id'] ?? ''}',
        title: '${json['title'] ?? json['id'] ?? ''}',
        kind: '${json['kind'] ?? 'widget'}',
        depth: _int(json['depth']),
        via: _strings(json['via']),
        chain: _strings(json['chain']),
      );

  final String id;
  final String title;
  final String kind;
  final int depth;
  final List<String> via;
  final List<String> chain;

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'kind': kind,
        'depth': depth,
        'via': via,
        'chain': chain,
      };
}

class ImpactCutDiffSummary {
  const ImpactCutDiffSummary({
    this.commitsCount = 0,
    this.prsCount = 0,
    this.authorsCount = 0,
    this.componentsAdded = 0,
    this.componentsModified = 0,
    this.componentsRemoved = 0,
    this.tokensChanged = 0,
    this.internalImpacted = 0,
    this.pagesImpacted = 0,
    this.globalChange = false,
  });

  factory ImpactCutDiffSummary.fromJson(Object? json) {
    if (json is! Map) return const ImpactCutDiffSummary();
    return ImpactCutDiffSummary(
      commitsCount: _int(json['commitsCount']),
      prsCount: _int(json['prsCount']),
      authorsCount: _int(json['authorsCount']),
      componentsAdded: _int(json['componentsAdded']),
      componentsModified: _int(json['componentsModified']),
      componentsRemoved: _int(json['componentsRemoved']),
      tokensChanged: _int(json['tokensChanged']),
      internalImpacted: _int(json['internalImpacted']),
      pagesImpacted: _int(json['pagesImpacted']),
      globalChange: json['globalChange'] == true,
    );
  }

  final int commitsCount;
  final int prsCount;
  final int authorsCount;
  final int componentsAdded;
  final int componentsModified;
  final int componentsRemoved;
  final int tokensChanged;
  final int internalImpacted;
  final int pagesImpacted;
  final bool globalChange;

  Map<String, Object?> toJson() => {
        'commitsCount': commitsCount,
        'prsCount': prsCount,
        'authorsCount': authorsCount,
        'componentsAdded': componentsAdded,
        'componentsModified': componentsModified,
        'componentsRemoved': componentsRemoved,
        'tokensChanged': tokensChanged,
        'internalImpacted': internalImpacted,
        'pagesImpacted': pagesImpacted,
        'globalChange': globalChange,
      };
}

class ImpactCutDiff {
  const ImpactCutDiff({
    this.fuzz,
    required this.generatedAt,
    this.from,
    required this.to,
    required this.risk,
    required this.summary,
    this.prs = const [],
    this.components = const [],
    this.tokens = const [],
    this.impacted = const [],
    this.globals = const [],
    this.nonComponentFilesCount = 0,
    this.historyAvailable = false,
  });

  factory ImpactCutDiff.fromJson(Map<String, Object?> json) {
    if (json['schemaVersion'] != impactCenterSchemaVersion) {
      throw FormatException(
        'Unsupported cut diff schemaVersion: ${json['schemaVersion']}',
      );
    }
    return ImpactCutDiff(
      fuzz: CutFuzzDiff.read(json['fuzz']),
      generatedAt: '${json['generatedAt'] ?? ''}',
      from: json['from'] is Map
          ? ImpactCutRefMeta.fromJson(_map(json['from'] as Map))
          : null,
      historyAvailable: json['historyAvailable'] is bool
          ? json['historyAvailable'] as bool
          : json['from'] is Map,
      to: ImpactCutRefMeta.fromJson(_map((json['to'] as Map?) ?? const {})),
      risk: ImpactRiskResult.fromJson(json['risk']),
      summary: ImpactCutDiffSummary.fromJson(json['summary']),
      prs: [
        for (final m in _maps(json['prs'])) ImpactCutDiffPr.fromJson(m),
      ],
      components: [
        for (final m in _maps(json['components']))
          ImpactCutDiffComponent.fromJson(m),
      ],
      tokens: [
        for (final m in _maps(json['tokens'])) ImpactCutDiffToken.fromJson(m),
      ],
      impacted: [
        for (final m in _maps(json['impacted']))
          ImpactCutDiffDependent.fromJson(m),
      ],
      globals: [
        for (final m in _maps(json['globals'])) ImpactPrGlobal.fromJson(m),
      ],
      nonComponentFilesCount: _int(json['nonComponentFilesCount']),
    );
  }

  final CutFuzzDiff? fuzz;
  final String generatedAt;
  final ImpactCutRefMeta? from;
  final ImpactCutRefMeta to;
  final ImpactRiskResult risk;
  final ImpactCutDiffSummary summary;
  final List<ImpactCutDiffPr> prs;
  final List<ImpactCutDiffComponent> components;
  final List<ImpactCutDiffToken> tokens;
  final List<ImpactCutDiffDependent> impacted;
  final List<ImpactPrGlobal> globals;
  final int nonComponentFilesCount;
  final bool historyAvailable;

  Map<String, Object?> toIndexEntry({
    required String refKind,
    required String createdAt,
    String? diffFile,
  }) =>
      {
        'id': to.id,
        'label': to.label,
        'ref': to.ref,
        'refKind': refKind,
        'sha': to.sha,
        'createdAt': createdAt,
        'previousCutId': from?.id,
        'historyAvailable': historyAvailable,
        'diffFile': diffFile,
        'summary': {
          'prsCount': summary.prsCount,
          'risk': risk.level,
          'componentsAdded': summary.componentsAdded,
          'componentsModified': summary.componentsModified,
          'componentsRemoved': summary.componentsRemoved,
          'tokensChanged': summary.tokensChanged,
          'impactedCount': summary.internalImpacted,
        },
      };

  Map<String, Object?> toJson() => {
        'schemaVersion': impactCenterSchemaVersion,
        if (fuzz != null) 'fuzz': fuzz!.toJson(),
        'generatedAt': generatedAt,
        'from': from?.toJson(),
        'to': to.toJson(),
        'risk': risk.toJson(),
        'summary': summary.toJson(),
        'prs': [for (final p in prs) p.toJson()],
        'components': [for (final c in components) c.toJson()],
        'tokens': [for (final t in tokens) t.toJson()],
        'impacted': [for (final d in impacted) d.toJson()],
        'globals': [for (final g in globals) g.toJson()],
        'nonComponentFilesCount': nonComponentFilesCount,
        'historyAvailable': historyAvailable,
      };
}

/// Renders a bounded, deterministic Markdown summary for a published cut.
///
/// A first cut has no historical baseline. Its snapshot contents must not be
/// presented as changes, and its impact coverage is therefore unavailable.
String buildCutMarkdownReport(
  ImpactCutDiff diff, {
  int maxItems = 20,
}) {
  final limit = maxItems < 0 ? 0 : maxItems;
  final out = StringBuffer()
    ..writeln('# ${_markdownText(diff.to.label)}')
    ..writeln()
    ..writeln('Gerado em: ${_markdownText(diff.generatedAt)}')
    ..writeln(diff.from == null || !diff.historyAvailable
        ? 'Risco: indisponível'
        : 'Risco: **${_markdownText(diff.risk.level)}**');

  final from = diff.from;
  out
    ..writeln()
    ..writeln('## Cobertura')
    ..writeln();
  if (from == null) {
    out
      ..writeln('- Histórico: indisponível; este é o primeiro corte registrado.')
      ..writeln('- Comparação de mudanças: indisponível; este corte define a linha de base.')
      ..writeln('- Impacto: indisponível sem um corte anterior.');
  } else if (!diff.historyAvailable) {
    out
      ..writeln('- Histórico: indisponível; não foi possível ler o log ou diff do Git.')
      ..writeln('- Comparação de mudanças: parcial; há diferenças entre snapshots, mas a cobertura de arquivos e pull requests está incompleta.')
      ..writeln('- Impacto: parcial; mudanças que não puderam ser lidas do Git não entram no impacto de dependências.');
  } else {
    out
      ..writeln('- Histórico: disponível.')
      ..writeln('- Comparação de mudanças: disponível em relação a **${_markdownText(from.label)}**.')
      ..writeln('- Impacto: disponível para o grafo de dependências registrado.');
  }

  out
    ..writeln()
    ..writeln('## Versões')
    ..writeln()
    ..writeln('- Base: ${from == null ? 'indisponível' : _cutRefMarkdown(from)}')
    ..writeln('- Alvo: ${_cutRefMarkdown(diff.to)}');

  if (from != null) {
    final s = diff.summary;
    out
      ..writeln()
      ..writeln('## Resumo das mudanças')
      ..writeln()
      ..writeln('- Commits: ${diff.historyAvailable ? s.commitsCount : 'indisponível'}')
      ..writeln('- Pull requests: ${diff.historyAvailable ? s.prsCount : 'indisponível'}')
      ..writeln('- Autores: ${diff.historyAvailable ? s.authorsCount : 'indisponível'}')
      ..writeln('- Componentes: ${s.componentsAdded} adicionados, ${s.componentsModified} alterados, ${s.componentsRemoved} removidos')
      ..writeln('- Tokens alterados: ${s.tokensChanged}')
      ..writeln('- Dependentes impactados: ${s.internalImpacted}')
      ..writeln('- Páginas impactadas: ${s.pagesImpacted}')
      ..writeln('- Arquivos fora dos componentes: ${diff.historyAvailable ? diff.nonComponentFilesCount : 'indisponível'}')
      ..writeln('- Mudança global: ${s.globalChange ? 'sim' : 'não'}');
  }

  final fuzz = diff.fuzz;
  if (fuzz != null) {
    out
      ..writeln()
      ..writeln('## Limites visuais')
      ..writeln();
    if (fuzz.casesRun > 0) {
      out.writeln(
          '- Alvo: ${fuzz.storiesRun} variações, ${fuzz.casesRun} casos');
    }
    const labels = {
      'new': 'Novos',
      'existing': 'Preexistentes',
      'resolved': 'Resolvidos',
      'unknown': 'Sem classificação'
    };
    if (fuzz.comparison == 'available') {
      for (final status in ['new', 'existing', 'resolved']) {
        out.writeln(
            '- ${labels[status]}: ${fuzz.findings.where((f) => f.status == status).length}');
      }
    } else {
      out.writeln(fuzz.comparison == 'partial'
          ? '- Cobertura parcial. Não é possível classificar mudanças.'
          : '- Comparação indisponível.');
    }
    for (final f in fuzz.findings.take(limit)) {
      out.writeln(
          '- ${labels[f.status]} · ${_markdownText(f.component)} / ${_markdownText(f.story)} · ${_markdownText(f.kind)}');
    }
    if (fuzz.findings.length > limit) {
      out.writeln('- Mais ${fuzz.findings.length - limit} achados.');
    }
  }

  if (diff.risk.reasons.isNotEmpty) {
    out
      ..writeln()
      ..writeln('## Motivos do risco')
      ..writeln();
    for (final reason in diff.risk.reasons) {
      out.writeln('- ${_markdownText(reason)}');
    }
  }

  if (from != null) {
    if (diff.historyAvailable) {
      _writeMarkdownList(
        out,
        title: 'Pull requests',
        items: diff.prs,
        limit: limit,
        label: (pr) => pr.prUrl.startsWith('https://')
            ? '[#${_markdownText(pr.number)}](${_markdownLink(pr.prUrl)}) ${_markdownText(pr.title)}'
            : '#${_markdownText(pr.number)} ${_markdownText(pr.title)}',
        detail: (pr) => '${pr.risk} de risco, ${pr.changedCount} alterados, ${pr.impactedCount} impactados',
      );
    } else {
      out
        ..writeln()
        ..writeln('## Pull requests')
        ..writeln()
        ..writeln('- Histórico Git indisponível.');
    }
    _writeMarkdownList(
      out,
      title: 'Componentes',
      items: diff.components,
      limit: limit,
      label: (component) => '${_markdownText(component.title)} (${_markdownText(component.change)})',
      detail: (component) => '${component.kind}; ${component.impactedCount} impactados',
    );
    _writeMarkdownList(
      out,
      title: 'Tokens',
      items: diff.tokens,
      limit: limit,
      label: (token) => '${_markdownText(token.name)} (${_markdownText(token.change)})',
      detail: (token) => '${token.impactedCount} impactados',
    );
    _writeMarkdownList(
      out,
      title: 'Dependentes impactados',
      items: diff.impacted,
      limit: limit,
      label: (dependent) => _markdownText(dependent.title),
      detail: (dependent) => '${dependent.kind}, profundidade ${dependent.depth}; via ${dependent.via.map(_markdownText).join(', ')}',
    );
  }

  return out.toString();
}

void _writeMarkdownList<T>(
  StringBuffer out, {
  required String title,
  required List<T> items,
  required int limit,
  required String Function(T) label,
  required String Function(T) detail,
}) {
  out
    ..writeln()
    ..writeln('## $title')
    ..writeln();
  if (items.isEmpty) {
    out.writeln('- Nenhum item.');
    return;
  }
  for (final item in items.take(limit)) {
    out.writeln('- ${label(item)} — ${detail(item)}');
  }
  final omitted = items.length - limit;
  if (omitted > 0) {
    out.writeln('- Itens omitidos: $omitted (limite: $limit).');
  }
}

String _cutRefMarkdown(ImpactCutRefMeta ref) {
  final label = _markdownText(ref.label.isNotEmpty ? ref.label : ref.ref);
  final sha = ref.sha.isEmpty ? 'indisponível' : _markdownText(ref.sha);
  return '$label (ref: `${_markdownCode(ref.ref)}`; SHA: `$sha`)';
}

String _markdownText(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('[', r'\[')
    .replaceAll(']', r'\]')
    .replaceAll('|', r'\|')
    .replaceAll('\r', ' ')
    .replaceAll('\n', ' ');

String _markdownCode(String value) => value.replaceAll('`', r'\`').replaceAll('\n', ' ');

String _markdownLink(String value) => value
    .replaceAll('\r', '%0D')
    .replaceAll('\n', '%0A')
    .replaceAll(' ', '%20')
    .replaceAll('(', r'\(')
    .replaceAll(')', r'\)');

// ---------------------------------------------------------------------------
// Git range PR extraction (GitHub, Azure DevOps, GitLab)
// ---------------------------------------------------------------------------

class CutGitRangeInfo {
  const CutGitRangeInfo({
    this.commitsCount = 0,
    this.authors = const [],
    this.prs = const [],
    this.changedFiles = const [],
    this.available = false,
  });

  final int commitsCount;
  final List<String> authors;
  final List<ImpactCutDiffPr> prs;
  final List<String> changedFiles;
  final bool available;
}

/// Extracts commits, authors, PR numbers/titles, and changed files between
/// [fromRef] and [toRef] using local `git log` and `git diff`.
CutGitRangeInfo extractCutGitRange({
  required String repoRoot,
  required String? fromRef,
  required String toRef,
  Map<String, ImpactPrDetail> knownPrs = const {},
}) {
  if (fromRef == null || fromRef.trim().isEmpty) {
    return const CutGitRangeInfo();
  }
  final range = '$fromRef..$toRef';
  final logOut = runCapture(
    'git',
    ['log', '--format=%H%x1f%an%x1f%s%x1e', range],
    workingDirectory: repoRoot,
  );
  final authors = <String>{};
  final prMap = <String, ImpactCutDiffPr>{};
  var commitsCount = 0;

  if (logOut != null && logOut.trim().isNotEmpty) {
    for (final rec in logOut.split('\x1e')) {
      final trimmed = rec.trim();
      if (trimmed.isEmpty) continue;
      final parts = trimmed.split('\x1f');
      if (parts.length < 3) continue;
      commitsCount++;
      final author = parts[1].trim();
      final subject = parts[2].trim();
      if (author.isNotEmpty) authors.add(author);

      final prNum = extractPrNumberFromCommitSubject(subject);
      if (prNum != null && !prMap.containsKey(prNum)) {
        final stored = knownPrs[prNum];
        prMap[prNum] = stored != null
            ? ImpactCutDiffPr(
                number: stored.number,
                title: stored.title.isNotEmpty ? stored.title : subject,
                author: stored.author.isNotEmpty ? stored.author : author,
                risk: stored.risk.level,
                changedCount: stored.summary.changedComponents,
                impactedCount: stored.summary.internalImpacted,
                prUrl: stored.prUrl,
              )
            : ImpactCutDiffPr(
                number: prNum,
                title: subject,
                author: author,
                risk: ImpactRiskLevels.low,
              );
      }
    }
  }

  final diffOut = runCapture(
    'git',
    ['diff', '--name-only', '--diff-filter=ACMRD', '$fromRef..$toRef'],
    workingDirectory: repoRoot,
  );
  final changedFiles = <String>[
    if (diffOut != null)
      for (final l in diffOut.split('\n'))
        if (l.trim().isNotEmpty) l.trim(),
  ];

  final prs = prMap.values.toList()
    ..sort((a, b) => (int.tryParse(b.number) ?? 0).compareTo(
          int.tryParse(a.number) ?? 0,
        ));
  return CutGitRangeInfo(
    commitsCount: commitsCount,
    authors: authors.toList()..sort(),
    prs: prs,
    changedFiles: changedFiles,
    available: logOut != null && diffOut != null,
  );
}

/// Recognizes PR/MR numbers from GitHub, Azure DevOps, and GitLab commit messages.
String? extractPrNumberFromCommitSubject(String subject) {
  final patterns = [
    RegExp(r'Merge pull request #(\d+)'),
    RegExp(r'\(#(\d+)\)\s*$'),
    RegExp(r'Merged PR (\d+):'),
    RegExp(r'See merge request [^!\s]+!(\d+)'),
  ];
  for (final p in patterns) {
    final m = p.firstMatch(subject);
    if (m != null) return m.group(1);
  }
  return null;
}

/// Finds the latest Git tag before [currentRef] matching [patterns], when the
/// Impact Center index does not have a prior cut saved yet.
String? findPreviousMatchingGitTag({
  required String repoRoot,
  required String currentRef,
  required List<String> patterns,
}) {
  final out = runCapture(
    'git',
    ['tag', '--merged=$currentRef', '--sort=-creatordate'],
    workingDirectory: repoRoot,
  );
  if (out == null || out.trim().isEmpty) return null;
  final normalizedCurrent = currentRef
      .replaceFirst(RegExp(r'^refs/tags/'), '')
      .trim();
  for (final line in out.split('\n')) {
    final tag = line.trim();
    if (tag.isEmpty || tag == normalizedCurrent) continue;
    if (matchesCutRefPattern(tag, patterns)) return tag;
  }
  return null;
}

// ---------------------------------------------------------------------------
// Snapshot & Diff builders
// ---------------------------------------------------------------------------

/// Builds a lightweight cut snapshot (`cuts/<cutSlug>.json`) from
/// `morphix_manifest.json` and optional `morphix-graph/graph.json`.
ImpactCutSnapshot buildCutSnapshot({
  FuzzResult? fuzz,
  required String label,
  required String ref,
  required String refKind,
  required String sha,
  required Map<String, Object?> manifestJson,
  Map<String, Object?>? graphJson,
  DateTime? now,
}) {
  final timestamp = _isoUtc(now);
  final id = cutSlugify(label.isNotEmpty ? label : ref);
  var packageName = '';
  final symbolHashesByComponent = <String, Map<String, String>>{};
  final nodeToComponent = <String, String>{};
  final nodeToToken = <String, String>{};
  final tokens = <ImpactCutTokenSnapshot>[];
  final edges = <ImpactCutEdgeSnapshot>[];

  if (graphJson != null && graphJson['schemaVersion'] == 1) {
    packageName = '${graphJson['package'] ?? ''}';
    for (final node in _maps(graphJson['nodes'])) {
      final nodeId = '${node['id'] ?? ''}';
      final kind = '${node['kind'] ?? ''}';
      final name = '${node['name'] ?? nodeId}';
      final hash = '${node['hash'] ?? ''}';
      final comp = node['component'] as String?;
      if (comp != null && comp.isNotEmpty && kind != 'story') {
        nodeToComponent[nodeId] = comp;
        (symbolHashesByComponent[comp] ??= <String, String>{})[name] = hash;
      }
      if (kind == 'token') {
        nodeToToken[nodeId] = name;
        tokens.add(
          ImpactCutTokenSnapshot(
            id: nodeId,
            name: name,
            file: '${node['file'] ?? ''}',
            hash: hash,
          ),
        );
      }
    }
    final seenEdges = <String>{};
    for (final edge in _maps(graphJson['edges'])) {
      final fromNode = '${edge['from'] ?? ''}';
      final toNode = '${edge['to'] ?? ''}';
      final kind = '${edge['kind'] ?? 'uses'}';
      final fromComp = nodeToComponent[fromNode];
      final toTarget = nodeToComponent[toNode] ?? nodeToToken[toNode];
      if (fromComp == null || toTarget == null || fromComp == toTarget) {
        continue;
      }
      final key = '$fromComp->$toTarget:$kind';
      if (seenEdges.add(key)) {
        edges.add(
          ImpactCutEdgeSnapshot(from: fromComp, to: toTarget, kind: kind),
        );
      }
    }
  }

  final components = <ImpactCutComponentSnapshot>[];
  for (final comp in _maps(manifestJson['components'])) {
    final compId = '${comp['id'] ?? ''}';
    if (compId.isEmpty) continue;
    final stories = _maps(comp['stories']);
    final desc = '${comp['description'] ?? ''}'.trim();
    final hashes = symbolHashesByComponent[compId] ?? const <String, String>{};
    final sortedHashes = <String, String>{
      for (final k in hashes.keys.toList()..sort()) k: hashes[k]!,
    };
    components.add(
      ImpactCutComponentSnapshot(
        id: compId,
        title: '${comp['title'] ?? compId}',
        kind: '${comp['kind'] ?? 'component'}',
        category: '${comp['category'] ?? ''}',
        documented: desc.isNotEmpty,
        storyCount: stories.length,
        sourcePaths: _strings(comp['sourcePaths']),
        symbolHashes: sortedHashes,
      ),
    );
  }
  components.sort(
    (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
  );
  tokens.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  return ImpactCutSnapshot(
    fuzz: CutFuzzSnapshot.capture(fuzz),
    id: id,
    label: label.isNotEmpty ? label : ref,
    ref: ref,
    refKind: refKind,
    sha: sha,
    createdAt: timestamp,
    package: packageName,
    components: components,
    tokens: tokens,
    edges: edges,
  );
}

// The graph extractor stores the first 16 hex digits of each declaration's SHA-256.
final _tokenHash = RegExp(r'^[0-9a-fA-F]{16}$');

/// Computes a consolidated diff between [from] (previous RC, or null for the
/// very first cut) and [to] (current RC), combining snapshot deltas, Git PRs,
/// and transitive blast radius.
ImpactCutDiff buildCutDiff({
  required ImpactCutSnapshot? from,
  required ImpactCutSnapshot to,
  required ImpactRiskConfig riskConfig,
  List<ImpactCutDiffPr> prs = const [],
  int commitsCount = 0,
  int authorsCount = 0,
  List<String> changedFiles = const [],
  Map<String, List<String>> prsByComponent = const {},
  bool historyAvailable = true,
  DateTime? now,
}) {
  final timestamp = _isoUtc(now);
  final fromCompById = {
    for (final c in from?.components ?? const <ImpactCutComponentSnapshot>[])
      c.id: c,
  };
  final toCompById = {for (final c in to.components) c.id: c};
  final fromTokByName = {
    for (final t in from?.tokens ?? const <ImpactCutTokenSnapshot>[]) t.name: t,
  };
  final toTokByName = {for (final t in to.tokens) t.name: t};
  final changedFileSet = changedFiles.map(_normPath).toSet();

  // Reverse adjacency in `to`: target (component id or token name) -> dependents.
  final reverseAdj = <String, Set<String>>{};
  for (final e in to.edges) {
    (reverseAdj[e.to] ??= <String>{}).add(e.from);
  }

  // Detect changed components.
  final changedCompMap = <String, String>{};
  final changedCompMeta = <String, ImpactCutComponentSnapshot>{};
  if (from != null) {
    for (final c in to.components) {
      final prev = fromCompById[c.id];
      if (prev == null) {
        changedCompMap[c.id] = 'added';
        changedCompMeta[c.id] = c;
      } else {
        final hashesChanged =
            jsonEncode(prev.symbolHashes) != jsonEncode(c.symbolHashes);
        final fileTouched = c.sourcePaths
            .map(_normPath)
            .any(changedFileSet.contains);
        final prTouched = (prsByComponent[c.id] ?? const []).isNotEmpty;
        if (hashesChanged ||
            fileTouched ||
            prTouched ||
            prev.storyCount != c.storyCount) {
          changedCompMap[c.id] = 'modified';
          changedCompMeta[c.id] = c;
        }
      }
    }
    for (final prev in from.components) {
      if (!toCompById.containsKey(prev.id)) {
        changedCompMap[prev.id] = 'removed';
        changedCompMeta[prev.id] = prev;
      }
    }
  } else {
    for (final c in to.components) {
      changedCompMap[c.id] = 'added';
      changedCompMeta[c.id] = c;
    }
  }

  // Detect changed tokens.
  final changedTokMap = <String, String>{};
  if (from != null) {
    for (final t in to.tokens) {
      final prev = fromTokByName[t.name];
      if (prev == null) {
        changedTokMap[t.name] = 'added';
      } else if (prev.hash != t.hash ||
          // A shared file is only evidence when the equal hashes are unreliable.
          (!_tokenHash.hasMatch(t.hash) &&
              t.file.isNotEmpty &&
              changedFileSet.contains(_normPath(t.file)))) {
        changedTokMap[t.name] = 'modified';
      }
    }
    for (final prev in from.tokens) {
      if (!toTokByName.containsKey(prev.name)) {
        changedTokMap[prev.name] = 'removed';
      }
    }
  }

  // BFS reverse-edge blast radius (up to depth 3) per seed.
  final impactedById = <String, ImpactCutDiffDependent>{};
  final impactedBySeed = <String, Set<String>>{};

  void walkSeed(String seedKey, String seedLabel) {
    final visited = <String>{seedKey};
    final queue = <({String id, int depth, List<String> chain})>[
      (id: seedKey, depth: 0, chain: [seedLabel]),
    ];
    while (queue.isNotEmpty) {
      final curr = queue.removeAt(0);
      if (curr.depth >= 3) continue;
      final incoming = reverseAdj[curr.id];
      if (incoming == null) continue;
      for (final nextId in incoming) {
        if (!visited.add(nextId)) continue;
        final meta = toCompById[nextId];
        final title = meta?.title ?? nextId;
        final nextChain = [title, ...curr.chain];
        final nextDepth = curr.depth + 1;
        if (!changedCompMap.containsKey(nextId)) {
          (impactedBySeed[seedKey] ??= <String>{}).add(nextId);
          final existing = impactedById[nextId];
          if (existing == null || nextDepth < existing.depth) {
            impactedById[nextId] = ImpactCutDiffDependent(
              id: nextId,
              title: title,
              kind: meta?.kind ?? 'widget',
              depth: nextDepth,
              via: [seedKey],
              chain: nextChain,
            );
          } else if (!existing.via.contains(seedKey)) {
            impactedById[nextId] = ImpactCutDiffDependent(
              id: existing.id,
              title: existing.title,
              kind: existing.kind,
              depth: existing.depth,
              via: [...existing.via, seedKey]..sort(),
              chain: existing.chain,
            );
          }
        }
        queue.add((id: nextId, depth: nextDepth, chain: nextChain));
      }
    }
  }

  for (final entry in changedCompMap.entries) {
    if (entry.value == 'removed') continue;
    final meta = changedCompMeta[entry.key];
    walkSeed(entry.key, meta?.title ?? entry.key);
  }
  for (final tokName in changedTokMap.keys) {
    walkSeed(tokName, tokName);
  }

  final diffComponents = <ImpactCutDiffComponent>[
    for (final e in changedCompMap.entries)
      ImpactCutDiffComponent(
        id: e.key,
        title: changedCompMeta[e.key]?.title ?? e.key,
        kind: changedCompMeta[e.key]?.kind ?? 'component',
        change: e.value,
        impactedCount: impactedBySeed[e.key]?.length ?? 0,
        prs: prsByComponent[e.key] ?? const [],
      ),
  ]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

  final diffTokens = <ImpactCutDiffToken>[
    for (final e in changedTokMap.entries)
      ImpactCutDiffToken(
        name: e.key,
        change: e.value,
        impactedCount: impactedBySeed[e.key]?.length ?? 0,
      ),
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  final diffImpacted = impactedById.values.toList()
    ..sort((a, b) {
      final d = a.depth.compareTo(b.depth);
      return d != 0
          ? d
          : a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });

  final knownFiles = <String>{
    for (final c in [...to.components, ...?from?.components])
      for (final p in c.sourcePaths) _normPath(p),
  };
  final nonCompCount = changedFileSet
      .where((f) => !knownFiles.contains(f))
      .length;

  final addedCount = diffComponents.where((c) => c.change == 'added').length;
  final modifiedCount =
      diffComponents.where((c) => c.change == 'modified').length;
  final removedCount =
      diffComponents.where((c) => c.change == 'removed').length;
  final pagesImpacted = {
    for (final c in diffComponents)
      if (c.kind == 'page') c.id,
    for (final d in diffImpacted)
      if (d.kind == 'page') d.id,
  }.length;

  final anyHighPr = prs.any((p) => p.risk == ImpactRiskLevels.high);
  final risk = evaluateImpactRisk(
    config: riskConfig,
    globalChange: anyHighPr && diffTokens.isNotEmpty,
    removedComponents: removedCount,
    internalImpacted: diffImpacted.length,
    changedComponents: diffComponents.length,
    tokensChanged: diffTokens.length,
  );

  return ImpactCutDiff(
    fuzz: CutFuzzDiff.compare(from?.fuzz, to.fuzz),
    generatedAt: timestamp,
    from: from == null
        ? null
        : ImpactCutRefMeta(
            id: from.id,
            label: from.label,
            ref: from.ref,
            sha: from.sha,
          ),
    to: ImpactCutRefMeta(id: to.id, label: to.label, ref: to.ref, sha: to.sha),
    risk: risk,
    summary: ImpactCutDiffSummary(
      commitsCount: commitsCount,
      prsCount: prs.length,
      authorsCount: authorsCount,
      componentsAdded: addedCount,
      componentsModified: modifiedCount,
      componentsRemoved: removedCount,
      tokensChanged: diffTokens.length,
      internalImpacted: diffImpacted.length,
      pagesImpacted: pagesImpacted,
      globalChange: anyHighPr && diffTokens.isNotEmpty,
    ),
    prs: prs,
    components: diffComponents,
    tokens: diffTokens,
    impacted: diffImpacted,
    globals: const [],
    nonComponentFilesCount: nonCompCount,
    historyAvailable: from != null && historyAvailable,
  );
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

String _isoUtc(DateTime? now) {
  final dt = (now ?? DateTime.now().toUtc()).toUtc();
  final base = dt.toIso8601String().split('.').first;
  return base.endsWith('Z') ? base : '${base}Z';
}

String _normPath(String p) =>
    p.replaceAll(r'\', '/').replaceFirst(RegExp(r'^\./'), '').trim();

int _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

List<String> _strings(Object? v) => [
      if (v is List)
        for (final s in v) '$s',
    ];

Map<String, Object?> _map(Map m) => {
      for (final e in m.entries) '${e.key}': e.value,
    };

List<Map<String, Object?>> _maps(Object? v) => [
      if (v is List)
        for (final m in v)
          if (m is Map) _map(m),
    ];
