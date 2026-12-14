/// Impact Center contracts, deterministic risk evaluation, builders and
/// pluggable persistence (`static` under `_morphix/impact/` or `api` backend).
///
/// See `docs/plans/impact-center.md`. Every JSON payload stays at
/// `schemaVersion: 1` with additive optional fields only.
library;

import 'dart:convert';
import 'dart:io';

import 'ci_config.dart';
import 'ci_context.dart';
import 'ci_cross.dart';
import 'ci_diff.dart';
import 'ci_errors.dart';
import 'ci_impact.dart';
import 'ci_review.dart';
import 'ci_scopes.dart';

/// Shared schema version across all Impact Center JSON files.
const impactCenterSchemaVersion = 1;

/// Folder relative to the published site root in `storage: static` mode.
const impactCenterDir = '_morphix/impact';

/// File names inside [impactCenterDir].
const impactIndexFileName = 'index.json';
const impactInventoryFileName = 'inventory.json';
const impactPrsDirName = 'prs';
const impactCutsDirName = 'cuts';
const impactCutsDiffsDirName = 'diffs';

/// Risk levels assigned deterministically to PRs and RC cuts.
abstract final class ImpactRiskLevels {
  static const low = 'low';
  static const medium = 'medium';
  static const high = 'high';
}

/// Lifecycle states of a pull request tracked in the Impact Center.
abstract final class ImpactPrStates {
  static const open = 'open';
  static const merged = 'merged';
  static const closed = 'closed';
}

/// Deterministic risk classification plus human/machine-readable reason codes.
class ImpactRiskResult {
  const ImpactRiskResult({required this.level, this.reasons = const []});

  factory ImpactRiskResult.fromJson(Object? json) {
    if (json is! Map) {
      return const ImpactRiskResult(level: ImpactRiskLevels.low);
    }
    return ImpactRiskResult(
      level: '${json['level'] ?? ImpactRiskLevels.low}',
      reasons: _strings(json['reasons']),
    );
  }

  final String level;
  final List<String> reasons;

  Map<String, Object?> toJson() => {'level': level, 'reasons': reasons};
}

/// Pure, explainable risk classifier shared across PRs and RC cuts.
ImpactRiskResult evaluateImpactRisk({
  required ImpactRiskConfig config,
  bool globalChange = false,
  int removedComponents = 0,
  int internalImpacted = 0,
  int unexpectedVisual = 0,
  int blockingA11y = 0,
  int blockingFuzz = 0,
  int changedComponents = 0,
  int tokensChanged = 0,
  int visuallyChanged = 0,
}) {
  final highReasons = <String>[
    if (globalChange) 'global_change',
    if (removedComponents > 0) 'removed_components',
    if (internalImpacted >= config.highImpacted) 'impacted_high_threshold',
    if (unexpectedVisual > 0) 'unexpected_visual',
    if (blockingA11y > 0) 'blocking_a11y',
    if (blockingFuzz > 0) 'blocking_fuzz',
  ];
  if (highReasons.isNotEmpty) {
    return ImpactRiskResult(level: ImpactRiskLevels.high, reasons: highReasons);
  }

  final mediumReasons = <String>[
    if (internalImpacted >= config.mediumImpacted) 'impacted_medium_threshold',
    if (changedComponents > 0) 'changed_components',
    if (tokensChanged > 0) 'tokens_changed',
    if (visuallyChanged > 0) 'visual_changes',
  ];
  if (mediumReasons.isNotEmpty) {
    return ImpactRiskResult(
      level: ImpactRiskLevels.medium,
      reasons: mediumReasons,
    );
  }

  return const ImpactRiskResult(level: ImpactRiskLevels.low);
}

// ---------------------------------------------------------------------------
// Inventory models (`inventory.json`)
// ---------------------------------------------------------------------------

class ImpactInventoryCounts {
  const ImpactInventoryCounts({
    this.components = 0,
    this.tokens = 0,
    this.pages = 0,
    this.consumers = 0,
  });

  factory ImpactInventoryCounts.fromJson(Object? json) {
    if (json is! Map) return const ImpactInventoryCounts();
    return ImpactInventoryCounts(
      components: _int(json['components']),
      tokens: _int(json['tokens']),
      pages: _int(json['pages']),
      consumers: _int(json['consumers']),
    );
  }

  final int components;
  final int tokens;
  final int pages;
  final int consumers;

  Map<String, Object?> toJson() => {
        'components': components,
        'tokens': tokens,
        'pages': pages,
        'consumers': consumers,
      };
}

class ImpactInventoryItem {
  const ImpactInventoryItem({
    required this.id,
    required this.title,
    this.package = '',
    this.kind = 'component',
    this.category = '',
    this.documented = false,
    this.hasPreview = false,
    this.storyCount = 0,
    this.dependentsCount = 0,
    this.graphNodeId,
  });

  factory ImpactInventoryItem.fromJson(Map<String, Object?> json) =>
      ImpactInventoryItem(
        id: '${json['id'] ?? ''}',
        title: '${json['title'] ?? json['id'] ?? ''}',
        package: '${json['package'] ?? ''}',
        kind: '${json['kind'] ?? 'component'}',
        category: '${json['category'] ?? ''}',
        documented: json['documented'] == true,
        hasPreview: json['hasPreview'] == true,
        storyCount: _int(json['storyCount']),
        dependentsCount: _int(json['dependentsCount']),
        graphNodeId: json['graphNodeId'] as String?,
      );

  final String id;
  final String title;
  final String package;
  final String kind;
  final String category;
  final bool documented;
  final bool hasPreview;
  final int storyCount;
  final int dependentsCount;
  final String? graphNodeId;

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'package': package,
        'kind': kind,
        'category': category,
        'documented': documented,
        'hasPreview': hasPreview,
        'storyCount': storyCount,
        'dependentsCount': dependentsCount,
        if (graphNodeId != null && graphNodeId!.isNotEmpty)
          'graphNodeId': graphNodeId,
      };
}

class ImpactInventoryToken {
  const ImpactInventoryToken({
    required this.id,
    required this.name,
    this.package = '',
    this.file = '',
    this.dependentsCount = 0,
  });

  factory ImpactInventoryToken.fromJson(Map<String, Object?> json) =>
      ImpactInventoryToken(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? json['id'] ?? ''}',
        package: '${json['package'] ?? ''}',
        file: '${json['file'] ?? ''}',
        dependentsCount: _int(json['dependentsCount']),
      );

  final String id;
  final String name;
  final String package;
  final String file;
  final int dependentsCount;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'package': package,
        'file': file,
        'dependentsCount': dependentsCount,
      };
}

class ImpactInventory {
  const ImpactInventory({
    required this.generatedAt,
    required this.branch,
    required this.sha,
    required this.counts,
    this.items = const [],
    this.tokens = const [],
  });

  factory ImpactInventory.fromJson(Map<String, Object?> json) {
    if (json['schemaVersion'] != impactCenterSchemaVersion) {
      throw FormatException(
        'Unsupported Impact Center inventory schemaVersion: '
        '${json['schemaVersion']}',
      );
    }
    return ImpactInventory(
      generatedAt: '${json['generatedAt'] ?? ''}',
      branch: '${json['branch'] ?? ''}',
      sha: '${json['sha'] ?? ''}',
      counts: ImpactInventoryCounts.fromJson(json['counts']),
      items: [
        for (final m in _maps(json['items'])) ImpactInventoryItem.fromJson(m),
      ],
      tokens: [
        for (final m in _maps(json['tokens'])) ImpactInventoryToken.fromJson(m),
      ],
    );
  }

  final String generatedAt;
  final String branch;
  final String sha;
  final ImpactInventoryCounts counts;
  final List<ImpactInventoryItem> items;
  final List<ImpactInventoryToken> tokens;

  Map<String, Object?> toJson() => {
        'schemaVersion': impactCenterSchemaVersion,
        'generatedAt': generatedAt,
        'branch': branch,
        'sha': sha,
        'counts': counts.toJson(),
        'items': [for (final i in items) i.toJson()],
        'tokens': [for (final t in tokens) t.toJson()],
      };
}

// ---------------------------------------------------------------------------
// Pull request detail models (`prs/<prNumber>.json`)
// ---------------------------------------------------------------------------

class ImpactPrSummary {
  const ImpactPrSummary({
    this.changedComponents = 0,
    this.internalImpacted = 0,
    this.pagesImpacted = 0,
    this.tokensChanged = 0,
    this.nonComponentFiles = 0,
    this.visuallyChanged = 0,
    this.a11yFindings = 0,
    this.fuzzFindings = 0,
    this.globalChange = false,
  });

  factory ImpactPrSummary.fromJson(Object? json) {
    if (json is! Map) return const ImpactPrSummary();
    return ImpactPrSummary(
      changedComponents: _int(json['changedComponents']),
      internalImpacted: _int(json['internalImpacted']),
      pagesImpacted: _int(json['pagesImpacted']),
      tokensChanged: _int(json['tokensChanged']),
      nonComponentFiles: _int(json['nonComponentFiles']),
      visuallyChanged: _int(json['visuallyChanged']),
      a11yFindings: _int(json['a11yFindings']),
      fuzzFindings: _int(json['fuzzFindings']),
      globalChange: json['globalChange'] == true,
    );
  }

  final int changedComponents;
  final int internalImpacted;
  final int pagesImpacted;
  final int tokensChanged;
  final int nonComponentFiles;
  final int visuallyChanged;
  final int a11yFindings;
  final int fuzzFindings;
  final bool globalChange;

  Map<String, Object?> toJson() => {
        'changedComponents': changedComponents,
        'internalImpacted': internalImpacted,
        'pagesImpacted': pagesImpacted,
        'tokensChanged': tokensChanged,
        'nonComponentFiles': nonComponentFiles,
        'visuallyChanged': visuallyChanged,
        'a11yFindings': a11yFindings,
        'fuzzFindings': fuzzFindings,
        'globalChange': globalChange,
      };
}

class ImpactPrChangedComponent {
  const ImpactPrChangedComponent({
    required this.id,
    required this.title,
    this.kind = 'component',
    this.category = '',
    required this.change,
    this.impactedCount = 0,
    this.visualStatus,
    this.maxVisualDiffPercent,
    this.explainHeadline,
    this.graphNodeId,
  });

  factory ImpactPrChangedComponent.fromJson(Map<String, Object?> json) =>
      ImpactPrChangedComponent(
        id: '${json['id'] ?? ''}',
        title: '${json['title'] ?? json['id'] ?? ''}',
        kind: '${json['kind'] ?? 'component'}',
        category: '${json['category'] ?? ''}',
        change: '${json['change'] ?? 'modified'}',
        impactedCount: _int(json['impactedCount']),
        visualStatus: json['visualStatus'] as String?,
        maxVisualDiffPercent: _doubleOrNull(json['maxVisualDiffPercent']),
        explainHeadline: json['explainHeadline'] as String?,
        graphNodeId: json['graphNodeId'] as String?,
      );

  final String id;
  final String title;
  final String kind;
  final String category;
  final String change;
  final int impactedCount;
  final String? visualStatus;
  final double? maxVisualDiffPercent;
  final String? explainHeadline;
  final String? graphNodeId;

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'kind': kind,
        'category': category,
        'change': change,
        'impactedCount': impactedCount,
        if (visualStatus != null) 'visualStatus': visualStatus,
        if (maxVisualDiffPercent != null)
          'maxVisualDiffPercent': maxVisualDiffPercent,
        if (explainHeadline != null && explainHeadline!.isNotEmpty)
          'explainHeadline': explainHeadline,
        if (graphNodeId != null && graphNodeId!.isNotEmpty)
          'graphNodeId': graphNodeId,
      };
}

class ImpactPrDependent {
  const ImpactPrDependent({
    required this.id,
    required this.title,
    this.kind = 'widget',
    required this.depth,
    this.via = const [],
    this.chain = const [],
    this.visualStatus,
    this.uncertain = false,
  });

  factory ImpactPrDependent.fromJson(Map<String, Object?> json) =>
      ImpactPrDependent(
        id: '${json['id'] ?? ''}',
        title: '${json['title'] ?? json['id'] ?? ''}',
        kind: '${json['kind'] ?? 'widget'}',
        depth: _int(json['depth']),
        via: _strings(json['via']),
        chain: _strings(json['chain']),
        visualStatus: json['visualStatus'] as String?,
        uncertain: json['uncertain'] == true,
      );

  final String id;
  final String title;
  final String kind;
  final int depth;
  final List<String> via;
  final List<String> chain;
  final String? visualStatus;
  final bool uncertain;

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'kind': kind,
        'depth': depth,
        'via': via,
        'chain': chain,
        if (visualStatus != null) 'visualStatus': visualStatus,
        'uncertain': uncertain,
      };
}

class ImpactPrGlobal {
  const ImpactPrGlobal({
    required this.id,
    required this.name,
    required this.reason,
    this.components = const [],
    this.feeders = const [],
  });

  factory ImpactPrGlobal.fromJson(Map<String, Object?> json) => ImpactPrGlobal(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? json['id'] ?? ''}',
        reason: '${json['reason'] ?? ''}',
        components: _strings(json['components']),
        feeders: _strings(json['feeders']),
      );

  final String id;
  final String name;
  final String reason;
  final List<String> components;
  final List<String> feeders;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'reason': reason,
        'components': components,
        if (feeders.isNotEmpty) 'feeders': feeders,
      };
}

class ImpactPrDetail {
  const ImpactPrDetail({
    required this.number,
    this.title = '',
    required this.branch,
    required this.branchSlug,
    required this.baseBranch,
    this.author = '',
    required this.state,
    required this.sha,
    this.baseSha = '',
    this.prUrl = '',
    required this.updatedAt,
    this.closedAt,
    this.previewAvailable = true,
    required this.risk,
    required this.summary,
    this.changedComponents = const [],
    this.impacted = const [],
    this.globals = const [],
    this.nonComponentFiles = const [],
    this.externalImpact,
  });

  factory ImpactPrDetail.fromJson(Map<String, Object?> json) {
    if (json['schemaVersion'] != impactCenterSchemaVersion) {
      throw FormatException(
        'Unsupported Impact Center PR schemaVersion: ${json['schemaVersion']}',
      );
    }
    return ImpactPrDetail(
      number: '${json['number'] ?? ''}',
      title: '${json['title'] ?? ''}',
      branch: '${json['branch'] ?? ''}',
      branchSlug: '${json['branchSlug'] ?? ''}',
      baseBranch: '${json['baseBranch'] ?? ''}',
      author: '${json['author'] ?? ''}',
      state: '${json['state'] ?? ImpactPrStates.open}',
      sha: '${json['sha'] ?? ''}',
      baseSha: '${json['baseSha'] ?? ''}',
      prUrl: '${json['prUrl'] ?? ''}',
      updatedAt: '${json['updatedAt'] ?? ''}',
      closedAt: json['closedAt'] as String?,
      previewAvailable: json['previewAvailable'] == true,
      risk: ImpactRiskResult.fromJson(json['risk']),
      summary: ImpactPrSummary.fromJson(json['summary']),
      changedComponents: [
        for (final m in _maps(json['changedComponents']))
          ImpactPrChangedComponent.fromJson(m),
      ],
      impacted: [
        for (final m in _maps(json['impacted'])) ImpactPrDependent.fromJson(m),
      ],
      globals: [
        for (final m in _maps(json['globals'])) ImpactPrGlobal.fromJson(m),
      ],
      nonComponentFiles: _strings(json['nonComponentFiles']),
      externalImpact:
          json['externalImpact'] is Map ? _map(json['externalImpact'] as Map) : null,
    );
  }

  final String number;
  final String title;
  final String branch;
  final String branchSlug;
  final String baseBranch;
  final String author;
  final String state;
  final String sha;
  final String baseSha;
  final String prUrl;
  final String updatedAt;
  final String? closedAt;
  final bool previewAvailable;
  final ImpactRiskResult risk;
  final ImpactPrSummary summary;
  final List<ImpactPrChangedComponent> changedComponents;
  final List<ImpactPrDependent> impacted;
  final List<ImpactPrGlobal> globals;
  final List<String> nonComponentFiles;
  final Map<String, Object?>? externalImpact;

  ImpactPrDetail copyWith({
    String? state,
    String? updatedAt,
    String? closedAt,
    bool? previewAvailable,
  }) =>
      ImpactPrDetail(
        number: number,
        title: title,
        branch: branch,
        branchSlug: branchSlug,
        baseBranch: baseBranch,
        author: author,
        state: state ?? this.state,
        sha: sha,
        baseSha: baseSha,
        prUrl: prUrl,
        updatedAt: updatedAt ?? this.updatedAt,
        closedAt: closedAt ?? this.closedAt,
        previewAvailable: previewAvailable ?? this.previewAvailable,
        risk: risk,
        summary: summary,
        changedComponents: changedComponents,
        impacted: impacted,
        globals: globals,
        nonComponentFiles: nonComponentFiles,
        externalImpact: externalImpact,
      );

  ImpactPrIndexEntry toIndexEntry() => ImpactPrIndexEntry(
        number: number,
        title: title,
        branch: branch,
        branchSlug: branchSlug,
        baseBranch: baseBranch,
        author: author,
        state: state,
        sha: sha,
        prUrl: prUrl,
        updatedAt: updatedAt,
        closedAt: closedAt,
        previewAvailable: previewAvailable,
        risk: risk.level,
        changedCount: summary.changedComponents,
        impactedCount: summary.internalImpacted,
        pagesImpacted: summary.pagesImpacted,
        visuallyChanged: summary.visuallyChanged,
        globalChange: summary.globalChange,
        componentNames: _uniqueComponentNames(changedComponents),
      );

  Map<String, Object?> toJson() => {
        'schemaVersion': impactCenterSchemaVersion,
        'number': number,
        'title': title,
        'branch': branch,
        'branchSlug': branchSlug,
        'baseBranch': baseBranch,
        'author': author,
        'state': state,
        'sha': sha,
        'baseSha': baseSha,
        'prUrl': prUrl,
        'updatedAt': updatedAt,
        'closedAt': closedAt,
        'previewAvailable': previewAvailable,
        'risk': risk.toJson(),
        'summary': summary.toJson(),
        'changedComponents': [for (final c in changedComponents) c.toJson()],
        'impacted': [for (final d in impacted) d.toJson()],
        'globals': [for (final g in globals) g.toJson()],
        'nonComponentFiles': nonComponentFiles,
        'externalImpact': externalImpact,
      };
}

// ---------------------------------------------------------------------------
// Index models (`index.json`)
// ---------------------------------------------------------------------------

class ImpactInventorySummary {
  const ImpactInventorySummary({
    this.sha = '',
    this.builtAt = '',
    this.components = 0,
    this.tokens = 0,
    this.pages = 0,
    this.consumers = 0,
  });

  factory ImpactInventorySummary.fromJson(Object? json) {
    if (json is! Map) return const ImpactInventorySummary();
    return ImpactInventorySummary(
      sha: '${json['sha'] ?? ''}',
      builtAt: '${json['builtAt'] ?? ''}',
      components: _int(json['components']),
      tokens: _int(json['tokens']),
      pages: _int(json['pages']),
      consumers: _int(json['consumers']),
    );
  }

  final String sha;
  final String builtAt;
  final int components;
  final int tokens;
  final int pages;
  final int consumers;

  Map<String, Object?> toJson() => {
        'sha': sha,
        'builtAt': builtAt,
        'components': components,
        'tokens': tokens,
        'pages': pages,
        'consumers': consumers,
      };
}

class ImpactPrIndexEntry {
  const ImpactPrIndexEntry({
    required this.number,
    this.title = '',
    required this.branch,
    required this.branchSlug,
    required this.baseBranch,
    this.author = '',
    required this.state,
    required this.sha,
    this.prUrl = '',
    required this.updatedAt,
    this.closedAt,
    this.previewAvailable = true,
    required this.risk,
    this.changedCount = 0,
    this.impactedCount = 0,
    this.pagesImpacted = 0,
    this.visuallyChanged = 0,
    this.globalChange = false,
    this.componentNames = const [],
  });

  factory ImpactPrIndexEntry.fromJson(Map<String, Object?> json) =>
      ImpactPrIndexEntry(
        number: '${json['number'] ?? ''}',
        title: '${json['title'] ?? ''}',
        branch: '${json['branch'] ?? ''}',
        branchSlug: '${json['branchSlug'] ?? ''}',
        baseBranch: '${json['baseBranch'] ?? ''}',
        author: '${json['author'] ?? ''}',
        state: '${json['state'] ?? ImpactPrStates.open}',
        sha: '${json['sha'] ?? ''}',
        prUrl: '${json['prUrl'] ?? ''}',
        updatedAt: '${json['updatedAt'] ?? ''}',
        closedAt: json['closedAt'] as String?,
        previewAvailable: json['previewAvailable'] == true,
        risk: '${json['risk'] ?? ImpactRiskLevels.low}',
        changedCount: _int(json['changedCount']),
        impactedCount: _int(json['impactedCount']),
        pagesImpacted: _int(json['pagesImpacted']),
        visuallyChanged: _int(json['visuallyChanged']),
        globalChange: json['globalChange'] == true,
        componentNames: _strings(json['componentNames']),
      );

  final String number;
  final String title;
  final String branch;
  final String branchSlug;
  final String baseBranch;
  final String author;
  final String state;
  final String sha;
  final String prUrl;
  final String updatedAt;
  final String? closedAt;
  final bool previewAvailable;
  final String risk;
  final int changedCount;
  final int impactedCount;
  final int pagesImpacted;
  final int visuallyChanged;
  final bool globalChange;
  final List<String> componentNames;

  ImpactPrIndexEntry copyWith({
    String? state,
    String? updatedAt,
    String? closedAt,
    bool? previewAvailable,
  }) =>
      ImpactPrIndexEntry(
        number: number,
        title: title,
        branch: branch,
        branchSlug: branchSlug,
        baseBranch: baseBranch,
        author: author,
        state: state ?? this.state,
        sha: sha,
        prUrl: prUrl,
        updatedAt: updatedAt ?? this.updatedAt,
        closedAt: closedAt ?? this.closedAt,
        previewAvailable: previewAvailable ?? this.previewAvailable,
        risk: risk,
        changedCount: changedCount,
        impactedCount: impactedCount,
        pagesImpacted: pagesImpacted,
        visuallyChanged: visuallyChanged,
        globalChange: globalChange,
        componentNames: componentNames,
      );

  Map<String, Object?> toJson() => {
        'number': number,
        'title': title,
        'branch': branch,
        'branchSlug': branchSlug,
        'baseBranch': baseBranch,
        'author': author,
        'state': state,
        'sha': sha,
        'prUrl': prUrl,
        'updatedAt': updatedAt,
        'closedAt': closedAt,
        'previewAvailable': previewAvailable,
        'risk': risk,
        'changedCount': changedCount,
        'impactedCount': impactedCount,
        'pagesImpacted': pagesImpacted,
        'visuallyChanged': visuallyChanged,
        'globalChange': globalChange,
        if (componentNames.isNotEmpty) 'componentNames': componentNames,
      };
}

List<String> _uniqueComponentNames(List<ImpactPrChangedComponent> components) {
  final names = <String>{};
  for (final component in components) {
    if (component.id.trim().isNotEmpty) names.add(component.id);
    if (component.title.trim().isNotEmpty) names.add(component.title);
  }
  return names.toList();
}

class ImpactIndex {
  const ImpactIndex({
    required this.generatedAt,
    this.teamScope = '',
    this.title = '',
    this.defaultBranch = 'main',
    this.retentionDays = 90,
    this.inventory,
    this.prs = const [],
    this.cuts = const [],
    this.config,
  });

  factory ImpactIndex.fromJson(Map<String, Object?> json) {
    if (json['schemaVersion'] != impactCenterSchemaVersion) {
      throw FormatException(
        'Unsupported Impact Center index schemaVersion: '
        '${json['schemaVersion']}',
      );
    }
    return ImpactIndex(
      teamScope: '${json['teamScope'] ?? ''}',
      generatedAt: '${json['generatedAt'] ?? ''}',
      title: '${json['title'] ?? ''}',
      defaultBranch: '${json['defaultBranch'] ?? 'main'}',
      retentionDays: _int(json['retentionDays'], fallback: 90),
      inventory: json['inventory'] is Map
          ? ImpactInventorySummary.fromJson(json['inventory'])
          : null,
      prs: [
        for (final m in _maps(json['prs'])) ImpactPrIndexEntry.fromJson(m),
      ],
      cuts: _maps(json['cuts']),
      config: json['config'] is Map ? _map(json['config'] as Map) : null,
    );
  }

  final String teamScope;
  final String generatedAt;
  final String title;
  final String defaultBranch;
  final int retentionDays;
  final ImpactInventorySummary? inventory;
  final List<ImpactPrIndexEntry> prs;

  /// Raw cut index entries preserved transparently across PR/inventory updates
  /// and populated by `ci_cuts.dart` (IC3).
  final List<Map<String, Object?>> cuts;

  /// Secret-free summary of active CI configuration (used by Studio Settings).
  final Map<String, Object?>? config;

  Map<String, Object?> toJson() => {
        'schemaVersion': impactCenterSchemaVersion,
        if (teamScope.isNotEmpty) 'teamScope': teamScope,
        'generatedAt': generatedAt,
        'title': title,
        'defaultBranch': defaultBranch,
        'retentionDays': retentionDays,
        if (inventory != null) 'inventory': inventory!.toJson(),
        'prs': [for (final p in prs) p.toJson()],
        'cuts': cuts,
        if (config != null) 'config': config,
      };
}

/// Secret-free summary of the active `morphix.yaml` flags written into
/// `index.json` so Studio Settings (`section=settings`) can mirror the CI.
Map<String, Object?> buildPublicConfigSummary(MorphixCiConfig config) => {
      'defaultBranch': config.defaultBranch,
      'previewsTarget': config.previews.target.name,
      'diffScope': config.diff.scope,
      'axes': {
        'graph': config.graph.enabled,
        'ai': config.ai.enabled,
        'fuzz': config.fuzz.enabled,
        'a11y': config.a11y.enabled,
        'figma': config.figma.enabled,
      },
      'impactCenter': {
        'enabled': config.impactCenter.enabled,
        'storage': config.impactCenter.storage,
        'retentionDays': config.impactCenter.retentionDays,
        'risk': {
          'mediumImpacted': config.impactCenter.risk.mediumImpacted,
          'highImpacted': config.impactCenter.risk.highImpacted,
        },
        'cuts': {
          'enabled': config.impactCenter.cuts.enabled,
          'refPatterns': config.impactCenter.cuts.refPatterns,
          'maxCuts': config.impactCenter.cuts.maxCuts,
        },
        'teams': {
          'enabled': config.impactCenter.teams.enabled,
          'onPr': config.impactCenter.teams.onPr,
          'onCut': config.impactCenter.teams.onCut,
          'maxItems': config.impactCenter.teams.maxItems,
        },
      },
    };

// ---------------------------------------------------------------------------
// Builders (from manifest + graph + review artifacts)
// ---------------------------------------------------------------------------

/// Builds the published default-branch inventory (`inventory.json`) from
/// `morphix_manifest.json` and, when enabled, `morphix-graph/graph.json`.
ImpactInventory buildImpactInventory({
  required Map<String, Object?> manifestJson,
  Map<String, Object?>? graphJson,
  required String branch,
  required String sha,
  DateTime? now,
}) {
  final timestamp = _isoUtc(now);
  final components = _maps(manifestJson['components']);

  var packageName = '';
  final reverseAdj = <String, Set<String>>{};
  final nodeById = <String, Map<String, Object?>>{};
  final widgetNodeByComponent = <String, String>{};
  final tokenNodes = <Map<String, Object?>>[];

  if (graphJson != null && graphJson['schemaVersion'] == 1) {
    packageName = '${graphJson['package'] ?? ''}';
    for (final node in _maps(graphJson['nodes'])) {
      final id = '${node['id'] ?? ''}';
      if (id.isEmpty) continue;
      nodeById[id] = node;
      final kind = '${node['kind'] ?? ''}';
      final comp = node['component'] as String?;
      if (kind == 'widget' &&
          comp != null &&
          comp.isNotEmpty &&
          !widgetNodeByComponent.containsKey(comp)) {
        widgetNodeByComponent[comp] = id;
      }
      if (kind == 'token') {
        tokenNodes.add(node);
      }
    }
    for (final edge in _maps(graphJson['edges'])) {
      final from = '${edge['from'] ?? ''}';
      final to = '${edge['to'] ?? ''}';
      if (from.isEmpty || to.isEmpty) continue;
      (reverseAdj[to] ??= <String>{}).add(from);
    }
  }

  int countDependentComponents(String startNodeId, {String? excludeComponent}) {
    final visited = <String>{startNodeId};
    final queue = <String>[startNodeId];
    final dependentComponents = <String>{};
    while (queue.isNotEmpty) {
      final curr = queue.removeAt(0);
      final incoming = reverseAdj[curr];
      if (incoming == null) continue;
      for (final next in incoming) {
        if (!visited.add(next)) continue;
        final node = nodeById[next];
        if (node == null || node['global'] == true) continue;
        final comp = node['component'] as String?;
        final kind = '${node['kind'] ?? ''}';
        if (comp != null &&
            comp.isNotEmpty &&
            comp != excludeComponent &&
            kind != 'story') {
          dependentComponents.add(comp);
        }
        queue.add(next);
      }
    }
    return dependentComponents.length;
  }

  final items = <ImpactInventoryItem>[];
  var pageCount = 0;
  for (final comp in components) {
    final id = '${comp['id'] ?? ''}';
    if (id.isEmpty) continue;
    final kind = '${comp['kind'] ?? 'component'}';
    if (kind == 'page') pageCount++;
    final stories = _maps(comp['stories']);
    final desc = '${comp['description'] ?? ''}'.trim();
    final nodeId = widgetNodeByComponent[id];
    items.add(
      ImpactInventoryItem(
        id: id,
        title: '${comp['title'] ?? id}',
        package: packageName,
        kind: kind,
        category: '${comp['category'] ?? ''}',
        documented: desc.isNotEmpty,
        hasPreview: stories.isNotEmpty,
        storyCount: stories.length,
        dependentsCount: nodeId == null
            ? 0
            : countDependentComponents(nodeId, excludeComponent: id),
        graphNodeId: nodeId,
      ),
    );
  }
  items.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

  final tokens = <ImpactInventoryToken>[
    for (final t in tokenNodes)
      ImpactInventoryToken(
        id: '${t['id'] ?? ''}',
        name: '${t['name'] ?? t['id'] ?? ''}',
        package: packageName,
        file: '${t['file'] ?? ''}',
        dependentsCount: countDependentComponents('${t['id'] ?? ''}'),
      ),
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  return ImpactInventory(
    generatedAt: timestamp,
    branch: branch,
    sha: sha,
    counts: ImpactInventoryCounts(
      components: items.length - pageCount,
      tokens: tokens.length,
      pages: pageCount,
      consumers: 0,
    ),
    items: items,
    tokens: tokens,
  );
}

/// Builds a PR detail snapshot (`prs/<prNumber>.json`) from the review artifacts
/// already computed during `CiRunner._review`.
ImpactPrDetail buildImpactPrDetail({
  required CiContext ctx,
  required ImpactRiskConfig riskConfig,
  required List<Map<String, Object?>> headComponents,
  List<Map<String, Object?>> baseComponents = const [],
  required Map<String, ComponentChange> changes,
  required List<String> changedFiles,
  GraphImpact? impact,
  Map<String, Object?>? graphJson,
  Map<String, Object?>? diffReport,
  MorphixReview? review,
  bool previewAvailable = true,
  DateTime? now,
}) {
  final timestamp = _isoUtc(now);
  final headById = {for (final c in headComponents) '${c['id']}': c};
  final baseById = {for (final c in baseComponents) '${c['id']}': c};
  final reportComponents = diffReport != null && diffReport['components'] is Map
      ? _map(diffReport['components'] as Map)
      : const <String, Object?>{};

  final widgetNodeByComponent = <String, String>{};
  if (graphJson != null && graphJson['schemaVersion'] == 1) {
    for (final node in _maps(graphJson['nodes'])) {
      final comp = node['component'] as String?;
      final kind = '${node['kind'] ?? ''}';
      final id = '${node['id'] ?? ''}';
      if (kind == 'widget' &&
          comp != null &&
          comp.isNotEmpty &&
          id.isNotEmpty &&
          !widgetNodeByComponent.containsKey(comp)) {
        widgetNodeByComponent[comp] = id;
      }
    }
  }

  // Known files mapped to any catalog component (head or base).
  final knownComponentFiles = <String>{};
  for (final c in [...headComponents, ...baseComponents]) {
    for (final key in ['sourcePaths', 'previewFiles']) {
      if (c[key] case final List list) {
        for (final p in list) {
          knownComponentFiles.add(_normPath('$p'));
        }
      }
    }
  }
  final nonComponentFiles = <String>[
    for (final f in changedFiles)
      if (!knownComponentFiles.contains(_normPath(f))) _normPath(f),
  ]..sort();

  // Map component visual status and max diff % from review / diffReport.
  String? visualStatusOf(String id) {
    final compReview = review?.components[id];
    final impactVis = compReview?.impact?['visual'];
    if (impactVis is String && impactVis.isNotEmpty) return impactVis;
    final visStatus = compReview?.visual?['status'];
    if (visStatus is String && visStatus.isNotEmpty) return visStatus;
    final rep = reportComponents[id];
    if (rep is Map) {
      final status = rep['status'];
      if (status is String && status.isNotEmpty) return status;
    }
    return null;
  }

  double? maxDiffPercentOf(String id) {
    final compReview = review?.components[id];
    final fromReview = _doubleOrNull(
      compReview?.visual?['maxContentDiffPercent'] ??
          compReview?.visual?['maxDiffPercent'],
    );
    if (fromReview != null) return fromReview;
    final rep = reportComponents[id];
    if (rep is Map) {
      return _doubleOrNull(rep['maxContentDiffPercent'] ?? rep['maxDiffPercent']);
    }
    return null;
  }

  String? explainHeadlineOf(String id) {
    final h = review?.components[id]?.explain?['headline'];
    return h is String && h.isNotEmpty ? h : null;
  }

  // Collect dependents per changed component and globally.
  final impactedList = <ImpactPrDependent>[];
  final impactedByCause = <String, Set<String>>{};
  final seenDependents = <String>{};

  if (impact != null) {
    for (final entry in impact.components.entries) {
      if (entry.value.role != ImpactRoles.dependent) continue;
      final id = entry.key;
      final meta = headById[id] ?? baseById[id];
      final kind = '${meta?['kind'] ?? 'widget'}';
      final title = '${meta?['title'] ?? id}';
      seenDependents.add(id);
      for (final cause in entry.value.via) {
        (impactedByCause[cause] ??= <String>{}).add(id);
      }
      impactedList.add(
        ImpactPrDependent(
          id: id,
          title: title,
          kind: kind,
          depth: entry.value.depth,
          via: entry.value.via,
          chain: entry.value.path,
          visualStatus: visualStatusOf(id),
          uncertain: entry.value.uncertain,
        ),
      );
    }
  }
  impactedList.sort((a, b) {
    final d = a.depth.compareTo(b.depth);
    return d != 0 ? d : a.title.toLowerCase().compareTo(b.title.toLowerCase());
  });

  // Changed components: git/manifest changes + graph changed components.
  final changedIds = <String>{
    ...changes.keys,
    if (impact != null)
      for (final e in impact.components.entries)
        if (e.value.role == ImpactRoles.changed) e.key,
  };
  final changedList = <ImpactPrChangedComponent>[];
  var removedCount = 0;
  for (final id in changedIds) {
    final meta = headById[id] ?? baseById[id];
    final change = changes[id]?.name ?? 'modified';
    if (change == 'removed') removedCount++;
    changedList.add(
      ImpactPrChangedComponent(
        id: id,
        title: '${meta?['title'] ?? id}',
        kind: '${meta?['kind'] ?? 'component'}',
        category: '${meta?['category'] ?? ''}',
        change: change,
        impactedCount: impactedByCause[id]?.length ?? 0,
        visualStatus: visualStatusOf(id),
        maxVisualDiffPercent: maxDiffPercentOf(id),
        explainHeadline: explainHeadlineOf(id),
        graphNodeId: widgetNodeByComponent[id],
      ),
    );
  }
  changedList.sort(
    (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
  );

  final globals = <ImpactPrGlobal>[
    if (impact != null)
      for (final g in impact.globals)
        ImpactPrGlobal(
          id: g.id,
          name: g.name,
          reason: g.reason,
          components: g.components,
          feeders: g.feeders,
        ),
  ];

  // Aggregate counts for summary & risk.
  final tokensChanged = impact == null
      ? 0
      : impact.changed.where((s) => s.kind == 'token').length;

  final affectedPages = <String>{
    for (final c in changedList)
      if (c.kind == 'page') c.id,
    for (final d in impactedList)
      if (d.kind == 'page') d.id,
    for (final g in globals)
      for (final id in g.components)
        if ((headById[id] ?? baseById[id])?['kind'] == 'page') id,
  };

  final visuallyChanged = review?.axes.visual?.count('changedComponents') ??
      _int(
        diffReport != null && diffReport['summary'] is Map
            ? (diffReport['summary'] as Map)['changedComponents']
            : 0,
      );
  final unexpectedVisual =
      review?.axes.impact?.count('unexpected') ??
      (review == null
          ? 0
          : review.components.values
              .where((c) => c.impact?['visual'] == ImpactVisuals.unexpected)
              .length);
  final a11yFindings = review?.axes.a11y?.count(A11yAxisKeys.newFindings) ??
      review?.axes.a11y?.count(A11yAxisKeys.findings) ??
      0;
  final blockingA11y = review?.axes.a11y?.count(A11yAxisKeys.blocking) ?? 0;
  final fuzzFindings = review?.axes.fuzz?.count(FuzzAxisKeys.findings) ?? 0;
  final blockingFuzz = review?.axes.fuzz?.count(FuzzAxisKeys.blocking) ?? 0;

  final totalImpactedIds = <String>{
    ...seenDependents,
    for (final g in globals)
      for (final id in g.components)
        if (!changedIds.contains(id)) id,
  };

  final summary = ImpactPrSummary(
    changedComponents: changedList.length,
    internalImpacted: totalImpactedIds.length,
    pagesImpacted: affectedPages.length,
    tokensChanged: tokensChanged,
    nonComponentFiles: nonComponentFiles.length,
    visuallyChanged: visuallyChanged,
    a11yFindings: a11yFindings,
    fuzzFindings: fuzzFindings,
    globalChange: globals.isNotEmpty,
  );

  final risk = evaluateImpactRisk(
    config: riskConfig,
    globalChange: summary.globalChange,
    removedComponents: removedCount,
    internalImpacted: summary.internalImpacted,
    unexpectedVisual: unexpectedVisual,
    blockingA11y: blockingA11y,
    blockingFuzz: blockingFuzz,
    changedComponents: summary.changedComponents,
    tokensChanged: summary.tokensChanged,
    visuallyChanged: summary.visuallyChanged,
  );

  final prNum = ctx.prNumber.isNotEmpty ? ctx.prNumber : ctx.branchSlug;
  return ImpactPrDetail(
    number: prNum,
    title: ctx.prTitle,
    branch: ctx.branch,
    branchSlug: ctx.branchSlug,
    baseBranch: ctx.baseBranch,
    author: ctx.prAuthor,
    state: ImpactPrStates.open,
    sha: ctx.shortSha,
    baseSha: ctx.baseShortSha,
    prUrl: ctx.prUrl,
    updatedAt: timestamp,
    closedAt: null,
    previewAvailable: previewAvailable,
    risk: risk,
    summary: summary,
    changedComponents: changedList,
    impacted: impactedList,
    globals: globals,
    nonComponentFiles: nonComponentFiles,
    externalImpact: null,
  );
}

// ---------------------------------------------------------------------------
// ImpactStore abstraction (`static` + `api` backend)
// ---------------------------------------------------------------------------

/// Storage abstraction decoupling Impact Center data persistence from the
/// transport (`static` files under `_morphix/impact/` or HTTP `api` backend).
abstract interface class ImpactStore {
  Future<ImpactIndex?> readIndex();

  Future<void> writeInventory({
    required String title,
    required String defaultBranch,
    required int retentionDays,
    required ImpactInventory inventory,
    Map<String, Object?>? configSummary,
    DateTime? now,
  });

  Future<void> upsertPr({
    required String title,
    required String defaultBranch,
    required int retentionDays,
    required ImpactPrDetail pr,
    Map<String, Object?>? configSummary,
    DateTime? now,
  });

  Future<void> markPrClosed({
    required String prNumber,
    required bool merged,
    String? branchSlug,
    required int retentionDays,
    DateTime? now,
  });

  Future<void> markPrsClosedBySlugs({
    required Set<String> closedSlugs,
    required int retentionDays,
    DateTime? now,
  });

  Future<void> pruneExpiredPrs({required int retentionDays, DateTime? now});

  Future<Map<String, Object?>?> readCutSnapshotJson(String cutId);

  Future<void> writeCut({
    required String title,
    required String defaultBranch,
    required int retentionDays,
    required int maxCuts,
    required String cutId,
    required Map<String, Object?> snapshotJson,
    required Map<String, Object?> indexEntry,
    Map<String, Object?>? diffJson,
    String? diffFile,
    String? reportMarkdown,
    String? reportFile,
    Map<String, Object?>? configSummary,
    DateTime? now,
  });
}

ImpactIndex _checkedIndex(Map<String, Object?> json, String teamScope) {
  final index = ImpactIndex.fromJson(json);
  if (index.teamScope != teamScope) {
    throw MorphixCiError.of(
      MorphixCiCode.impactCenterFailed,
      detail: 'Impact history belongs to a different team scope. Use a separate destination.',
    );
  }
  return index;
}

/// Static JSON persistence under `<siteRoot>/_morphix/impact/`.
class StaticImpactStore implements ImpactStore {
  StaticImpactStore(this.siteRoot, {String? teamScope})
      : teamScope = teamScope ?? ciScope;

  final String teamScope;

  final Directory siteRoot;

  Directory get impactDir => Directory('${siteRoot.path}/$impactCenterDir');
  File get indexFile => File('${impactDir.path}/$impactIndexFileName');
  File get inventoryFile => File('${impactDir.path}/$impactInventoryFileName');
  File prFile(String prNumber) =>
      File('${impactDir.path}/$impactPrsDirName/${_safeId(prNumber)}.json');
  File cutSnapshotFile(String cutId) =>
      File('${impactDir.path}/$impactCutsDirName/${_safeId(cutId)}.json');
  File cutDiffFile(String fileName) => File(
    '${impactDir.path}/$impactCutsDirName/$impactCutsDiffsDirName/'
    '${_safeId(fileName)}',
  );

  @override
  Future<ImpactIndex?> readIndex() async => readIndexSync();

  ImpactIndex? readIndexSync() {
    if (!indexFile.existsSync()) return null;
    try {
      final decoded = jsonDecode(indexFile.readAsStringSync());
      if (decoded is! Map) throw const FormatException();
      return _checkedIndex(_map(decoded), teamScope);
    } on MorphixCiError {
      rethrow;
    } on Object {
      throw MorphixCiError.of(
        MorphixCiCode.impactCenterFailed,
        detail: 'Cannot verify the existing Impact Center index. Check index.json before publishing.',
      );
    }
  }

  ImpactPrDetail? readPrSync(String prNumber) {
    final file = prFile(prNumber);
    if (!file.existsSync()) return null;
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map) return null;
      return ImpactPrDetail.fromJson(_map(decoded));
    } on Object {
      return null;
    }
  }

  Map<String, ImpactPrDetail> readAllPrDetailsSync() {
    final dir = Directory('${impactDir.path}/$impactPrsDirName');
    if (!dir.existsSync()) return const {};
    final out = <String, ImpactPrDetail>{};
    for (final entity in dir.listSync()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        final decoded = jsonDecode(entity.readAsStringSync());
        if (decoded is! Map) continue;
        final pr = ImpactPrDetail.fromJson(_map(decoded));
        if (pr.number.isNotEmpty) out[pr.number] = pr;
      } on Object {
        // Ignore malformed legacy files.
      }
    }
    return out;
  }

  @override
  Future<Map<String, Object?>?> readCutSnapshotJson(String cutId) async =>
      readCutSnapshotJsonSync(cutId);

  Map<String, Object?>? readCutSnapshotJsonSync(String cutId) {
    final file = cutSnapshotFile(cutId);
    if (!file.existsSync()) return null;
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      return decoded is Map ? _map(decoded) : null;
    } on Object {
      return null;
    }
  }

  @override
  Future<void> writeInventory({
    required String title,
    required String defaultBranch,
    required int retentionDays,
    required ImpactInventory inventory,
    Map<String, Object?>? configSummary,
    DateTime? now,
  }) async {
    final timestamp = _isoUtc(now);
    final existing = readIndexSync();
    _writeJson(inventoryFile, inventory.toJson());

    final prs = _prunePrList(
      existing?.prs ?? const [],
      retentionDays: retentionDays,
      now: now,
    );
    final next = ImpactIndex(
      teamScope: teamScope,
      generatedAt: timestamp,
      title: title,
      defaultBranch: defaultBranch,
      retentionDays: retentionDays,
      inventory: ImpactInventorySummary(
        sha: inventory.sha,
        builtAt: inventory.generatedAt,
        components: inventory.counts.components,
        tokens: inventory.counts.tokens,
        pages: inventory.counts.pages,
        consumers: inventory.counts.consumers,
      ),
      prs: prs,
      cuts: existing?.cuts ?? const [],
      config: configSummary ?? existing?.config,
    );
    _writeJson(indexFile, next.toJson());
  }

  @override
  Future<void> upsertPr({
    required String title,
    required String defaultBranch,
    required int retentionDays,
    required ImpactPrDetail pr,
    Map<String, Object?>? configSummary,
    DateTime? now,
  }) async {
    final timestamp = _isoUtc(now);
    final existing = readIndexSync();
    _writeJson(prFile(pr.number), pr.toJson());

    final prsByNumber = <String, ImpactPrIndexEntry>{
      for (final p in existing?.prs ?? const <ImpactPrIndexEntry>[])
        p.number: p,
    };
    prsByNumber[pr.number] = pr.toIndexEntry();
    final pruned = _prunePrList(
      prsByNumber.values.toList(),
      retentionDays: retentionDays,
      now: now,
    );

    final next = ImpactIndex(
      teamScope: teamScope,
      generatedAt: timestamp,
      title: title.isNotEmpty ? title : (existing?.title ?? ''),
      defaultBranch: defaultBranch.isNotEmpty
          ? defaultBranch
          : (existing?.defaultBranch ?? 'main'),
      retentionDays: retentionDays,
      inventory: existing?.inventory,
      prs: pruned,
      cuts: existing?.cuts ?? const [],
      config: configSummary ?? existing?.config,
    );
    _writeJson(indexFile, next.toJson());
  }

  @override
  Future<void> markPrClosed({
    required String prNumber,
    required bool merged,
    String? branchSlug,
    required int retentionDays,
    DateTime? now,
  }) async {
    final existing = readIndexSync();
    if (existing == null) return;
    final timestamp = _isoUtc(now);
    final targetState = merged ? ImpactPrStates.merged : ImpactPrStates.closed;

    final updated = <ImpactPrIndexEntry>[];
    var touched = false;
    for (final entry in existing.prs) {
      final matchByNumber = prNumber.isNotEmpty && entry.number == prNumber;
      final matchBySlug =
          branchSlug != null &&
          branchSlug.isNotEmpty &&
          entry.branchSlug == branchSlug &&
          entry.state == ImpactPrStates.open;
      if (matchByNumber || matchBySlug) {
        touched = true;
        final nextEntry = entry.copyWith(
          state: targetState,
          updatedAt: timestamp,
          closedAt: entry.closedAt ?? timestamp,
          previewAvailable: false,
        );
        updated.add(nextEntry);
        final detail = readPrSync(entry.number);
        if (detail != null) {
          _writeJson(
            prFile(entry.number),
            detail
                .copyWith(
                  state: targetState,
                  updatedAt: timestamp,
                  closedAt: detail.closedAt ?? timestamp,
                  previewAvailable: false,
                )
                .toJson(),
          );
        }
      } else {
        updated.add(entry);
      }
    }

    final pruned = _prunePrList(
      updated,
      retentionDays: retentionDays,
      now: now,
    );
    if (!touched && pruned.length == existing.prs.length) return;

    _writeJson(
      indexFile,
      ImpactIndex(
        teamScope: teamScope,
        generatedAt: timestamp,
        title: existing.title,
        defaultBranch: existing.defaultBranch,
        retentionDays: retentionDays,
        inventory: existing.inventory,
        prs: pruned,
        cuts: existing.cuts,
        config: existing.config,
      ).toJson(),
    );
  }

  @override
  Future<void> markPrsClosedBySlugs({
    required Set<String> closedSlugs,
    required int retentionDays,
    DateTime? now,
  }) async {
    if (closedSlugs.isEmpty) {
      await pruneExpiredPrs(retentionDays: retentionDays, now: now);
      return;
    }
    final existing = readIndexSync();
    if (existing == null) return;
    final timestamp = _isoUtc(now);

    final updated = <ImpactPrIndexEntry>[];
    var touched = false;
    for (final entry in existing.prs) {
      if (closedSlugs.contains(entry.branchSlug) &&
          (entry.state == ImpactPrStates.open || entry.previewAvailable)) {
        touched = true;
        final nextState = entry.state == ImpactPrStates.open
            ? ImpactPrStates.closed
            : entry.state;
        updated.add(
          entry.copyWith(
            state: nextState,
            updatedAt: timestamp,
            closedAt: entry.closedAt ?? timestamp,
            previewAvailable: false,
          ),
        );
        final detail = readPrSync(entry.number);
        if (detail != null) {
          _writeJson(
            prFile(entry.number),
            detail
                .copyWith(
                  state: nextState,
                  updatedAt: timestamp,
                  closedAt: detail.closedAt ?? timestamp,
                  previewAvailable: false,
                )
                .toJson(),
          );
        }
      } else {
        updated.add(entry);
      }
    }

    final pruned = _prunePrList(
      updated,
      retentionDays: retentionDays,
      now: now,
    );
    if (!touched && pruned.length == existing.prs.length) return;

    _writeJson(
      indexFile,
      ImpactIndex(
        teamScope: teamScope,
        generatedAt: timestamp,
        title: existing.title,
        defaultBranch: existing.defaultBranch,
        retentionDays: retentionDays,
        inventory: existing.inventory,
        prs: pruned,
        cuts: existing.cuts,
        config: existing.config,
      ).toJson(),
    );
  }

  @override
  Future<void> pruneExpiredPrs({
    required int retentionDays,
    DateTime? now,
  }) async {
    final existing = readIndexSync();
    if (existing == null) return;
    final pruned = _prunePrList(
      existing.prs,
      retentionDays: retentionDays,
      now: now,
    );
    if (pruned.length == existing.prs.length) return;
    _writeJson(
      indexFile,
      ImpactIndex(
        teamScope: teamScope,
        generatedAt: _isoUtc(now),
        title: existing.title,
        defaultBranch: existing.defaultBranch,
        retentionDays: retentionDays,
        inventory: existing.inventory,
        prs: pruned,
        cuts: existing.cuts,
        config: existing.config,
      ).toJson(),
    );
  }

  @override
  Future<void> writeCut({
    required String title,
    required String defaultBranch,
    required int retentionDays,
    required int maxCuts,
    required String cutId,
    required Map<String, Object?> snapshotJson,
    required Map<String, Object?> indexEntry,
    Map<String, Object?>? diffJson,
    String? diffFile,
    String? reportMarkdown,
    String? reportFile,
    Map<String, Object?>? configSummary,
    DateTime? now,
  }) async {
    final timestamp = _isoUtc(now);
    final existing = readIndexSync();
    _writeJson(cutSnapshotFile(cutId), snapshotJson);
    if (diffJson != null && diffFile != null && diffFile.isNotEmpty) {
      _writeJson(cutDiffFile(diffFile), diffJson);
    }
    if (reportMarkdown != null && reportFile != null && reportFile.isNotEmpty) {
      final file = cutDiffFile(reportFile);
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(
        reportMarkdown.endsWith('\n') ? reportMarkdown : '$reportMarkdown\n',
      );
    }

    final cutsById = <String, Map<String, Object?>>{
      for (final c in existing?.cuts ?? const <Map<String, Object?>>[])
        if ('${c['id'] ?? ''}'.isNotEmpty) '${c['id']}': c,
    };
    cutsById[cutId] = {
      ...indexEntry,
      if (reportFile != null && reportFile.isNotEmpty) 'reportFile': reportFile,
    };
    final sorted = cutsById.values.toList()
      ..sort((a, b) {
        final dateCmp = '${b['createdAt'] ?? ''}'.compareTo(
          '${a['createdAt'] ?? ''}',
        );
        if (dateCmp != 0) return dateCmp;
        return '${b['id'] ?? ''}'.compareTo('${a['id'] ?? ''}');
      });

    final limit = maxCuts > 0 ? maxCuts : 1;
    final kept = sorted.take(limit).toList();
    for (final dropped in sorted.skip(limit)) {
      final droppedId = '${dropped['id'] ?? ''}';
      if (droppedId.isNotEmpty) {
        final snap = cutSnapshotFile(droppedId);
        if (snap.existsSync()) snap.deleteSync();
      }
      final droppedDiff = dropped['diffFile'] as String?;
      if (droppedDiff != null && droppedDiff.isNotEmpty) {
        final df = cutDiffFile(droppedDiff);
        if (df.existsSync()) df.deleteSync();
      }
      final droppedReport = dropped['reportFile'] as String?;
      if (droppedReport != null && droppedReport.isNotEmpty) {
        final report = cutDiffFile(droppedReport);
        if (report.existsSync()) report.deleteSync();
      }
    }

    final prs = _prunePrList(
      existing?.prs ?? const [],
      retentionDays: retentionDays,
      now: now,
    );

    final next = ImpactIndex(
      teamScope: teamScope,
      generatedAt: timestamp,
      title: title.isNotEmpty ? title : (existing?.title ?? ''),
      defaultBranch: defaultBranch.isNotEmpty
          ? defaultBranch
          : (existing?.defaultBranch ?? 'main'),
      retentionDays: retentionDays,
      inventory: existing?.inventory,
      prs: prs,
      cuts: kept,
      config: configSummary ?? existing?.config,
    );
    _writeJson(indexFile, next.toJson());
  }

  List<ImpactPrIndexEntry> _prunePrList(
    List<ImpactPrIndexEntry> entries, {
    required int retentionDays,
    DateTime? now,
  }) {
    final cutoff = (now ?? DateTime.now().toUtc()).toUtc().subtract(
      Duration(days: retentionDays),
    );
    final kept = <ImpactPrIndexEntry>[];
    for (final entry in entries) {
      if (entry.state != ImpactPrStates.open) {
        final refDate =
            DateTime.tryParse(entry.closedAt ?? entry.updatedAt)?.toUtc();
        if (refDate != null && refDate.isBefore(cutoff)) {
          final file = prFile(entry.number);
          if (file.existsSync()) file.deleteSync();
          continue;
        }
      }
      kept.add(entry);
    }
    kept.sort((a, b) {
      final ao = a.state == ImpactPrStates.open ? 0 : 1;
      final bo = b.state == ImpactPrStates.open ? 0 : 1;
      if (ao != bo) return ao - bo;
      final dateCmp = b.updatedAt.compareTo(a.updatedAt);
      if (dateCmp != 0) return dateCmp;
      return b.number.compareTo(a.number);
    });
    return kept;
  }

  void _writeJson(File file, Map<String, Object?> payload) {
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(payload)}\n',
    );
  }
}

/// HTTP API persistence adapter (`storage: api`), matching the `/v1/impact/*`
/// contract in `docs/plans/impact-center.md`.
class ApiImpactStore implements ImpactStore {
  ApiImpactStore({
    required this.apiUrl,
    this.token = '',
    HttpClient? client,
  }) : _client = client ?? HttpClient() {
    _client.connectionTimeout = const Duration(seconds: 15);
  }

  final String apiUrl;
  final String token;
  final HttpClient _client;

  Uri _uri(String path) {
    final base = apiUrl.endsWith('/')
        ? apiUrl.substring(0, apiUrl.length - 1)
        : apiUrl;
    return Uri.parse('$base$path');
  }

  Future<Map<String, Object?>?> _request(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    try {
      final uri = _uri(path);
      final req = await _client.openUrl(method, uri);
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (token.isNotEmpty) {
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode({
          ...body,
          if (ciScope.isNotEmpty) 'teamScope': ciScope,
        }));
      }
      final res = await req.close().timeout(const Duration(seconds: 20));
      final text = await res.transform(utf8.decoder).join();
      if (res.statusCode == HttpStatus.notFound && method == 'GET') {
        return null;
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw MorphixCiError.of(
          MorphixCiCode.impactCenterFailed,
          detail: 'Impact API $method $path returned HTTP ${res.statusCode}.',
        );
      }
      if (text.trim().isEmpty) return null;
      final decoded = jsonDecode(text);
      return decoded is Map ? _map(decoded) : null;
    } on MorphixCiError {
      rethrow;
    } on Object catch (e) {
      final safe = token.isEmpty
          ? '$e'
          : '$e'.replaceAll(token, '[REDACTED]');
      throw MorphixCiError.of(
        MorphixCiCode.impactCenterFailed,
        detail: 'Impact API $method $path failed: $safe',
      );
    }
  }

  @override
  Future<ImpactIndex?> readIndex() async {
    final json = await _request('GET', '/v1/impact/index');
    if (json == null) return null;
    return _checkedIndex(json, ciScope);
  }

  @override
  Future<void> writeInventory({
    required String title,
    required String defaultBranch,
    required int retentionDays,
    required ImpactInventory inventory,
    Map<String, Object?>? configSummary,
    DateTime? now,
  }) async {
    await _request('PUT', '/v1/impact/inventory', {
      'title': title,
      'defaultBranch': defaultBranch,
      'retentionDays': retentionDays,
      'inventory': inventory.toJson(),
      if (configSummary != null) 'config': configSummary,
    });
  }

  @override
  Future<void> upsertPr({
    required String title,
    required String defaultBranch,
    required int retentionDays,
    required ImpactPrDetail pr,
    Map<String, Object?>? configSummary,
    DateTime? now,
  }) async {
    await _request(
      'PUT',
      '/v1/impact/prs/${Uri.encodeComponent(pr.number)}',
      {
        'title': title,
        'defaultBranch': defaultBranch,
        'retentionDays': retentionDays,
        'pr': pr.toJson(),
        if (configSummary != null) 'config': configSummary,
      },
    );
  }

  @override
  Future<void> markPrClosed({
    required String prNumber,
    required bool merged,
    String? branchSlug,
    required int retentionDays,
    DateTime? now,
  }) async {
    if (prNumber.isEmpty) return;
    await _request(
      'PUT',
      '/v1/impact/prs/${Uri.encodeComponent(prNumber)}/state',
      {
        'state': merged ? ImpactPrStates.merged : ImpactPrStates.closed,
        'previewAvailable': false,
        if (branchSlug != null && branchSlug.isNotEmpty)
          'branchSlug': branchSlug,
        'closedAt': _isoUtc(now),
      },
    );
  }

  @override
  Future<void> markPrsClosedBySlugs({
    required Set<String> closedSlugs,
    required int retentionDays,
    DateTime? now,
  }) async {
    if (closedSlugs.isEmpty) return;
    await _request('PUT', '/v1/impact/prs/prune', {
      'closedSlugs': closedSlugs.toList()..sort(),
      'retentionDays': retentionDays,
      'timestamp': _isoUtc(now),
    });
  }

  @override
  Future<void> pruneExpiredPrs({
    required int retentionDays,
    DateTime? now,
  }) async {
    await _request('PUT', '/v1/impact/prs/prune', {
      'closedSlugs': const <String>[],
      'retentionDays': retentionDays,
      'timestamp': _isoUtc(now),
    });
  }

  @override
  Future<Map<String, Object?>?> readCutSnapshotJson(String cutId) async =>
      _request('GET', '/v1/impact/cuts/${Uri.encodeComponent(cutId)}');

  @override
  Future<void> writeCut({
    required String title,
    required String defaultBranch,
    required int retentionDays,
    required int maxCuts,
    required String cutId,
    required Map<String, Object?> snapshotJson,
    required Map<String, Object?> indexEntry,
    Map<String, Object?>? diffJson,
    String? diffFile,
    String? reportMarkdown,
    String? reportFile,
    Map<String, Object?>? configSummary,
    DateTime? now,
  }) async {
    await _request('PUT', '/v1/impact/cuts/${Uri.encodeComponent(cutId)}', {
      'title': title,
      'defaultBranch': defaultBranch,
      'retentionDays': retentionDays,
      'maxCuts': maxCuts,
      'snapshot': snapshotJson,
      'indexEntry': indexEntry,
      if (diffJson != null) 'diff': diffJson,
      if (diffFile != null && diffFile.isNotEmpty) 'diffFile': diffFile,
      if (reportMarkdown != null) 'reportMarkdown': reportMarkdown,
      if (reportFile != null && reportFile.isNotEmpty)
        'reportFile': reportFile,
      if (configSummary != null) 'config': configSummary,
    });
  }
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

String _isoUtc(DateTime? now) {
  final dt = (now ?? DateTime.now().toUtc()).toUtc();
  final base = dt.toIso8601String().split('.').first;
  return base.endsWith('Z') ? base : '${base}Z';
}

String _safeId(String raw) =>
    raw.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

String _normPath(String p) =>
    p.replaceAll(r'\', '/').replaceFirst(RegExp(r'^\./'), '').trim();

int _int(Object? v, {int fallback = 0}) =>
    v is num ? v.toInt() : int.tryParse('$v') ?? fallback;

double? _doubleOrNull(Object? v) =>
    v is num ? v.toDouble() : double.tryParse('$v');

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
