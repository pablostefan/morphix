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
    this.figmaName,
    this.args = const <String, Object?>{},
    this.auto = true,
    this.playground = true,
    this.maxBoolStories = 3,
    this.skipStories = const <String>[],
    this.defaultDark = false,
    this.kind = 'component',
    this.viewport,
    this.harness,
    this.provides = const <String>[],
    this.inject = const <String, String>{},
  });

  /// Class names of the dependencies (repositories, APIs) Morphix writes fakes
  /// for. See [MorphixPage.provides].
  final List<String> provides;

  /// Maps provided type names to public top-level wrapper functions in this
  /// library. Each function takes the fake and a child and returns a widget.
  final Map<String, String> inject;

  /// `'component'` (default) or `'page'`. Prefer [MorphixPage] for pages.
  final String kind;

  /// Device size the stories are rendered at: `'phone'` (390x844),
  /// `'tablet'` (820x1180), `'desktop'` (1280x800) or `'WIDTHxHEIGHT'`.
  /// Pages default to `'phone'`; components keep the size of their content.
  final String? viewport;

  /// Name of the [MorphixHarness] that wraps every story of this widget.
  final String? harness;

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

  /// Optional component name in Figma.
  final String? figmaName;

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

/// Registers a screen (a full page) as a Morphix component.
///
/// Same as [Morphix] with `kind: 'page'`: the stories are the **states** of the
/// page (loading, empty, error, filled), rendered at a device [viewport]
/// (`'phone'` by default) and wrapped by the unnamed [MorphixHarness], if
/// there is one.
///
/// ```dart
/// @MorphixPage(viewport: 'phone', harness: 'checkout')
/// class CheckoutPage extends StatelessWidget { ... }
/// ```
class MorphixPage {
  const MorphixPage({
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
    this.viewport = 'phone',
    this.harness,
    this.provides = const <String>[],
    this.inject = const <String, String>{},
  });

  /// Class names (strings, the generator does not evaluate expressions) of
  /// the dependencies of this page that Morphix writes fakes for, e.g.
  /// `provides: ['CartApi']`. Each fake answers by return type and the page
  /// gets one story per scenario: `ok`, `empty`, `error` and `loading`.
  ///
  /// A constructor parameter of a provided type is filled with the fake; for
  /// anything else, read it in a [MorphixHarness] with `morphixMock<T>(context)`.
  final List<String> provides;

  /// Maps provided type names to public top-level wrapper functions in this
  /// library. Each function takes the fake and a child and returns a widget.
  final Map<String, String> inject;

  final String? id;
  final String? title;
  final String? description;
  final String? category;
  final List<String> tags;
  final String? figmaUrl;
  final Map<String, Object?> args;
  final bool auto;
  final bool playground;
  final int maxBoolStories;
  final List<String> skipStories;
  final bool defaultDark;

  /// `'phone'`, `'tablet'`, `'desktop'` or `'WIDTHxHEIGHT'`.
  final String viewport;

  /// Name of the [MorphixHarness] that wraps this page.
  final String? harness;
}

/// Wraps the stories of pages with what the app provides around them
/// (providers, localization, a fake router, a theme).
///
/// Annotate a public top-level function
/// `Widget f(BuildContext context, Widget child)`. Without [name] it wraps
/// every [MorphixPage]; with a name, only the widgets that ask for it with
/// `harness: 'name'`.
///
/// ```dart
/// @MorphixHarness()
/// Widget appHarness(BuildContext context, Widget child) =>
///     BlocProvider.value(value: FakeCartCubit(), child: child);
/// ```
class MorphixHarness {
  const MorphixHarness({this.name});

  /// Harness name. Leave it out for the one that wraps every page.
  final String? name;
}
