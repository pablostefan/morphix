/// Annotations read by `dart run morphix generate`.
///
/// This library is pure Dart on purpose: a design system package can depend on
/// it without depending on the Morphix SDK or on Flutter.
library;

/// Registers a widget class as a Morphix component.
///
/// Put it on the widget class itself. The generator reads the class and its
/// unnamed constructor and derives everything else:
///
/// * `id` and `title` come from the class name (`DsButton` becomes
///   `ds_button` and `Ds Button`).
/// * `description` comes from the class `///` doc comment.
/// * `category` comes from the folder that holds the file
///   (`widgets/actions/ds_button.dart` becomes `Actions`).
/// * The source path used to flag the component in pull requests is the file
///   that declares the class.
/// * Stories are generated from the constructor: one per value of the first
///   enum parameter, one per `bool` parameter that defaults to `false` (up to
///   [maxBoolStories]), a `Disabled` story when there is a nullable callback,
///   and a `Playground` story with one knob per supported parameter.
///
/// Extra stories are written as top-level functions annotated with [Story].
class Morphix {
  const Morphix({
    this.id,
    this.title,
    this.description,
    this.category,
    this.tags = const <String>[],
    this.figmaUrl,
    this.args = const <String, Object?>{},
    this.auto = true,
    this.playground = true,
    this.maxBoolStories = 3,
    this.skipStories = const <String>[],
    this.defaultDark = false,
  });

  /// Overrides the component id derived from the class name.
  final String? id;

  /// Overrides the display title derived from the class name.
  final String? title;

  /// Overrides the description taken from the class doc comment.
  final String? description;

  /// Overrides the sidebar category derived from the file's folder.
  final String? category;

  /// Searchable tags.
  final List<String> tags;

  /// Optional Figma frame or file URL shown in Morphix Studio.
  final String? figmaUrl;

  /// Values for constructor parameters, keyed by parameter name.
  ///
  /// Needed only for required parameters whose type Morphix cannot fill on its
  /// own (anything that is not a `String`, `bool`, number, enum or callback),
  /// or when you want a nicer value than the generated placeholder. The
  /// expressions are copied as written into the generated catalog.
  final Map<String, Object?> args;

  /// Set to `false` to skip the generated stories and keep only [Story]
  /// functions (and the playground, unless [playground] is `false`).
  final bool auto;

  /// Set to `false` to skip the generated `Playground` story.
  final bool playground;

  /// Maximum number of `bool` parameters that get their own story.
  final int maxBoolStories;

  /// Names of generated stories to drop, e.g. `['Disabled']`.
  ///
  /// Use it for a generated story that violates an `assert` of the
  /// constructor. Morphix already notices those: Studio refuses a knob
  /// combination that fails an `assert` and `morphix ci` reports and skips
  /// stories that throw, so this is only needed to silence the report.
  final List<String> skipStories;

  /// Whether the generated stories prefer dark mode.
  final bool defaultDark;
}

/// Adds a hand-written story to the component of [component].
///
/// Annotate a public top-level function that returns a widget. Supported
/// signatures: `Widget f()`, `Widget f(BuildContext context)` and
/// `Widget f(BuildContext context, MorphixKnobs knobs)`.
///
/// ```dart
/// @Story(DsButton, name: 'Texto longo')
/// Widget dsButtonLongLabel(BuildContext context) => DsButton(...);
/// ```
class Story {
  const Story(this.component, {this.name, this.defaultDark = false});

  /// The widget class annotated with [Morphix] that this story belongs to.
  final Type component;

  /// Story name. Defaults to the function name without the component prefix.
  final String? name;

  /// Whether this story prefers dark mode.
  final bool defaultDark;
}

/// Registers a theme used to render the catalog.
///
/// Annotate a public top-level function that takes no arguments and returns a
/// `ThemeData`. Use it when your components need your own theme (colors,
/// typography, extensions) instead of the default Material theme:
///
/// ```dart
/// @MorphixTheme()
/// ThemeData lightTheme() => buildLightTheme();
///
/// @MorphixTheme(dark: true)
/// ThemeData darkTheme() => buildDarkTheme();
/// ```
///
/// For several brands give each one a [name]; Studio then shows a brand
/// switcher:
///
/// ```dart
/// @MorphixTheme(name: 'Core')
/// ThemeData coreLight() => ...;
/// @MorphixTheme(name: 'Core', dark: true)
/// ThemeData coreDark() => ...;
/// ```
class MorphixTheme {
  const MorphixTheme({this.name, this.dark = false});

  /// Brand name. Leave it out for the default theme of the catalog.
  final String? name;

  /// Whether this is the dark variant. Defaults to the light variant.
  final bool dark;
}
