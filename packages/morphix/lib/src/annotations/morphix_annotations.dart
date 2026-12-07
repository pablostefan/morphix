/// Marks a widget class or preview builder function for discovery by
/// `dart run morphix generate`.
///
/// Multiple `@MorphixPreview` entries with the same [id] are grouped into
/// stories under a single component in the catalog and PR Compare Studio.
class MorphixPreview {
  const MorphixPreview({
    this.id,
    this.title,
    this.description = '',
    this.category = 'General',
    this.story = 'Default',
    this.sourcePaths = const <String>[],
    this.tags = const <String>[],
    this.defaultDark = false,
    this.figmaUrl,
  });

  /// Canonical component ID (snake_case). When omitted, derived from the
  /// annotated target name.
  final String? id;

  /// Human-readable display title in the catalog and PR Compare Studio.
  final String? title;

  /// Optional short description shown in the catalog header.
  final String description;

  /// Sidebar grouping category (e.g., `Actions`, `Feedback`, `Inputs`).
  final String category;

  /// Story/variant name (e.g., `Primary`, `Disabled`, `Loading`).
  final String story;

  /// Source file paths (relative to repo root or catalog root) whose git diffs
  /// should flag this component in PR Compare comments.
  final List<String> sourcePaths;

  /// Searchable tags for catalog filtering.
  final List<String> tags;

  /// Whether this story prefers dark mode when no explicit theme override is set.
  final bool defaultDark;

  /// Optional Figma frame/file URL linked in Morphix Studio and local catalog.
  final String? figmaUrl;
}
