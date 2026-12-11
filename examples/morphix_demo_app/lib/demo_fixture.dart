/// Fixed initial states, neither dependent on a clock nor on network I/O.
enum CatalogState { success, loading, empty, error }

/// Deliberate changes for checking that a scenario fails for the right reason.
/// The default does not inject any defect. Never used by production SDK code.
enum DemoRegression {
  none,
  padding,
  clippedButton,
  brokenRoute,
  missingSelector,
  emptyData,
  eternalLoading,
  wrongModal,
  missingFont,
}

class DemoFixture {
  const DemoFixture({
    this.state = CatalogState.success,
    this.failFirstReservation = false,
    this.dark = false,
    this.textScale = 1,
    this.alternateBrand = false,
    this.regression = DemoRegression.none,
  });

  factory DemoFixture.fromUri(Uri uri) {
    final query = uri.queryParameters;
    final theme = query['theme'] ?? 'light';
    final brand = query['brand'] ?? 'standard';
    final failFirst = query['failFirst'] ?? 'false';
    final scale = double.parse(query['textScale'] ?? '1');
    if (!['light', 'dark'].contains(theme) ||
        !['standard', 'plum'].contains(brand) ||
        !['true', 'false'].contains(failFirst) ||
        !scale.isFinite ||
        scale < 1 ||
        scale > 2) {
      throw ArgumentError('Invalid demo fixture profile.');
    }
    return DemoFixture(
      state: CatalogState.values.byName(query['state'] ?? 'success'),
      failFirstReservation: failFirst == 'true',
      dark: theme == 'dark',
      textScale: scale,
      alternateBrand: brand == 'plum',
      regression: DemoRegression.values.byName(query['regression'] ?? 'none'),
    );
  }

  final CatalogState state;
  final bool failFirstReservation;
  final bool dark;
  final double textScale;
  final bool alternateBrand;
  final DemoRegression regression;
}

class DemoProduct {
  const DemoProduct(this.id, this.title);
  final String id;
  final String title;
}

/// Owned by a single screen instance so reopening/resetting starts clean.
/// All items and outcomes are synthetic and synchronous.
class DemoRepository {
  DemoRepository(this.fixture);

  final DemoFixture fixture;
  int _attempts = 0;

  List<DemoProduct> get products =>
      fixture.regression == DemoRegression.emptyData
      ? const []
      : const [
          DemoProduct('notebook', 'Notebook'),
          DemoProduct('pencil_case', 'Pencil case'),
          DemoProduct('sketchbook', 'Sketchbook'),
          DemoProduct('desk_organizer', 'Desk organizer'),
          DemoProduct('lamp', 'Reading lamp'),
          DemoProduct('bag', 'Canvas bag'),
        ];

  bool reserve() {
    _attempts++;
    return !fixture.failFirstReservation || _attempts > 1;
  }

  void reset() => _attempts = 0;
}
