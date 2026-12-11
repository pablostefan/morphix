import 'package:flutter/widgets.dart';

/// What a generated fake answers (see `provides` in `@MorphixPage`).
enum MorphixScenario {
  /// Example data.
  ok,

  /// No items, null results.
  empty,

  /// Calls fail with a `StateError`.
  error,

  /// Calls never complete.
  loading;

  /// Studio label of the story generated for this scenario.
  String get label => switch (this) {
    MorphixScenario.ok => 'Ok',
    MorphixScenario.empty => 'Vazio',
    MorphixScenario.error => 'Erro',
    MorphixScenario.loading => 'Carregando',
  };
}

/// Creates the fake of a provided type for a scenario.
typedef MorphixMockFactories = Map<Type, Object Function(MorphixScenario)>;

/// Puts the scenario of a story and the generated fakes above the page, so a
/// `@MorphixHarness` can read them with [morphixMock].
class MorphixScenarioScope extends InheritedWidget {
  const MorphixScenarioScope({
    required this.scenario,
    required this.factories,
    required super.child,
    super.key,
  });

  final MorphixScenario scenario;
  final MorphixMockFactories factories;

  static MorphixScenarioScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MorphixScenarioScope>();

  @override
  bool updateShouldNotify(MorphixScenarioScope oldWidget) =>
      scenario != oldWidget.scenario || factories != oldWidget.factories;
}

/// The generated fake of [T] for the scenario of the current story.
///
/// Use it in a `@MorphixHarness` to provide the fake the way the app does:
///
/// ```dart
/// @MorphixHarness()
/// Widget appHarness(BuildContext context, Widget child) =>
///     Provider<CartApi>.value(value: morphixMock<CartApi>(context), child: child);
/// ```
///
/// Throws when the page does not list [T] in `provides`.
T morphixMock<T extends Object>(BuildContext context) {
  final scope = MorphixScenarioScope.maybeOf(context);
  final factory = scope?.factories[T];
  if (scope == null || factory == null) {
    throw StateError(
      'Morphix: no generated mock for $T. Add it to provides: of the page '
      '(@MorphixPage(provides: [\'$T\'])).',
    );
  }
  return factory(scope.scenario) as T;
}
