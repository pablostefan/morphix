// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morphix_demo_app/demo_fixture.dart';
import 'package:morphix_demo_app/main.dart';

Finder target(String identifier) => find.bySemanticsIdentifier(identifier);

Future<void> launch(
  WidgetTester tester, {
  DemoFixture fixture = const DemoFixture(),
  Size viewport = const Size(390, 844),
  bool fontReady = true,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = viewport;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    DemoApp(fixture: fixture, fontReady: fontReady, useAssetFont: true),
  );
  await tester.pumpAndSettle();
}

Future<void> fill(WidgetTester tester) async {
  await tester.enterText(target('catalog.email'), 'demo@example.invalid');
  await tester.pump();
}

bool hasSemanticsAction(SemanticsNode node, SemanticsAction action) {
  if (node.getSemanticsData().hasAction(action)) return true;
  var found = false;
  node.visitChildren((child) {
    found = hasSemanticsAction(child, action);
    return !found;
  });
  return found;
}

Future<void> submit(WidgetTester tester) async {
  await tester.tap(target('catalog.submit'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // Use the browser fixture's metrics rather than flutter_test's Ahem font.
    final loader = FontLoader('DemoRoboto')
      ..addFont(rootBundle.load('assets/Roboto-Regular.ttf'));
    await loader.load();
  });
  test('URL selects only supported fixtures and profiles', () {
    final fixture = DemoFixture.fromUri(
      Uri.parse(
        'http://localhost/?state=error&theme=dark&textScale=2&'
        'brand=plum&failFirst=true&regression=padding',
      ),
    );
    expect(fixture.state, CatalogState.error);
    expect(fixture.dark, isTrue);
    expect(fixture.textScale, 2);
    expect(fixture.alternateBrand, isTrue);
    expect(fixture.failFirstReservation, isTrue);
    expect(fixture.regression, DemoRegression.padding);

    for (final invalid in [
      '?state=unknown',
      '?textScale=NaN',
      '?textScale=3',
      '?theme=unknown',
      '?regression=unknown',
    ]) {
      expect(
        () => DemoFixture.fromUri(Uri.parse('http://localhost/$invalid')),
        throwsArgumentError,
      );
    }
  });

  for (final state in [CatalogState.loading, CatalogState.empty]) {
    testWidgets('fixture renders stable ${state.name} independently', (
      tester,
    ) async {
      await launch(tester, fixture: DemoFixture(state: state));
      expect(target('catalog.${state.name}'), findsOneWidget);
      expect(target('catalog.email'), findsNothing);
      final button = find.descendant(
        of: target('catalog.submit'),
        matching: find.byType(ElevatedButton),
      );
      expect(tester.widget<ElevatedButton>(button).onPressed, isNull);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('catalog error recovers on retry', (tester) async {
    await launch(tester, fixture: const DemoFixture(state: CatalogState.error));
    expect(target('catalog.error'), findsOneWidget);
    await tester.tap(target('catalog.retry'));
    await tester.pumpAndSettle();
    expect(target('catalog.error'), findsNothing);
    expect(target('catalog.products'), findsOneWidget);
  });

  testWidgets('invalid form, retry, confirm, back and reset', (tester) async {
    await launch(
      tester,
      fixture: const DemoFixture(failFirstReservation: true),
    );
    final email = target('catalog.email');
    final button = target('catalog.submit');

    // The engine exposes setText only while the editable field has focus.
    expect(
      hasSemanticsAction(tester.getSemantics(email), SemanticsAction.tap),
      isTrue,
    );
    await tester.tap(email);
    await tester.pumpAndSettle();
    expect(
      hasSemanticsAction(tester.getSemantics(email), SemanticsAction.setText),
      isTrue,
    );
    expect(
      hasSemanticsAction(tester.getSemantics(button), SemanticsAction.tap),
      isTrue,
    );

    await submit(tester);
    expect(find.text('Enter a valid email'), findsOneWidget);
    expect(target('confirmation.title'), findsNothing);
    await fill(tester);
    await submit(tester);
    expect(target('catalog.reservation_error'), findsOneWidget);
    await tester.tap(target('catalog.retry'));
    await tester.pumpAndSettle();
    expect(target('confirmation.title'), findsOneWidget);

    await tester.tap(target('confirmation.back'));
    await tester.pumpAndSettle();
    expect(find.text('demo@example.invalid'), findsOneWidget);
    await submit(tester);
    expect(target('confirmation.title'), findsOneWidget);

    await tester.tap(target('confirmation.reset'));
    await tester.pumpAndSettle();
    expect(find.text('demo@example.invalid'), findsNothing);
    expect(target('catalog.title'), findsOneWidget);
    await fill(tester);
    await submit(tester);
    // Reset clears the repository's attempt counter too.
    expect(target('catalog.reservation_error'), findsOneWidget);
  });

  testWidgets('large text and narrow viewport can complete the flow', (
    tester,
  ) async {
    await launch(
      tester,
      fixture: const DemoFixture(textScale: 2, failFirstReservation: true),
      viewport: const Size(320, 568),
    );
    final details = target('catalog.details');
    await tester.ensureVisible(details);
    await tester.pumpAndSettle();
    await tester.tap(details);
    await tester.pumpAndSettle();
    expect(target('modal.title'), findsOneWidget);
    await tester.tap(target('modal.close'));
    await tester.pumpAndSettle();
    await submit(tester);
    expect(target('catalog.invalid'), findsOneWidget);
    await tester.ensureVisible(target('catalog.email'));
    await tester.pumpAndSettle();
    await fill(tester);
    await submit(tester);
    expect(target('catalog.reservation_error'), findsOneWidget);
    await tester.tap(target('catalog.retry'));
    await tester.pumpAndSettle();
    expect(target('confirmation.title'), findsOneWidget);
    await tester.tap(target('confirmation.reset'));
    await tester.pumpAndSettle();
    expect(target('catalog.title'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Flutter Semantics actions work without coordinate fallback', (
    tester,
  ) async {
    await launch(tester);
    // A wrapper identifier can live above the actual actionable node.
    // The same rule applies to the Web DOM locator (ID + descendant role).
    void perform(String identifier, SemanticsAction action, [Object? args]) {
      final nodes = <SemanticsNode>[];
      void visit(SemanticsNode node) {
        if (node.getSemanticsData().hasAction(action)) nodes.add(node);
        node.visitChildren((child) {
          visit(child);
          return true;
        });
      }

      visit(tester.getSemantics(target(identifier)));
      expect(nodes, hasLength(1));
      final node = nodes.single;
      node.owner!.performAction(node.id, action, args);
    }

    perform('catalog.email', SemanticsAction.tap);
    await tester.pumpAndSettle();
    perform('catalog.email', SemanticsAction.setText, 'demo@example.invalid');
    await tester.pumpAndSettle();
    perform('catalog.submit', SemanticsAction.tap);
    await tester.pumpAndSettle();
    expect(target('confirmation.title'), findsOneWidget);
    perform('confirmation.reset', SemanticsAction.tap);
    await tester.pumpAndSettle();
    expect(find.text('demo@example.invalid'), findsNothing);
  });

  testWidgets('selects a product after scrolling and still validates', (
    tester,
  ) async {
    await launch(tester, viewport: const Size(320, 568));
    final product = target('catalog.product.bag');
    await tester.scrollUntilVisible(
      product,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    final choose = find.descendant(
      of: product,
      matching: find.byType(ElevatedButton),
    );
    await tester.ensureVisible(choose);
    await tester.pumpAndSettle();
    await tester.tap(choose);
    await tester.pumpAndSettle();
    await submit(tester);
    expect(find.text('Enter a valid email'), findsOneWidget);
    await fill(tester);
    await submit(tester);
    expect(target('confirmation.title'), findsOneWidget);
    expect(find.text('Reserved: Canvas bag'), findsOneWidget);
  });

  testWidgets('dialog is dismissible and returns to the same field state', (
    tester,
  ) async {
    await launch(tester);
    await fill(tester);
    await tester.tap(target('catalog.details'));
    await tester.pumpAndSettle();
    expect(target('modal.title'), findsOneWidget);
    await tester.tap(target('modal.close'));
    await tester.pumpAndSettle();
    expect(target('modal.title'), findsNothing);
    expect(find.text('demo@example.invalid'), findsOneWidget);
  });

  for (final profile in [
    (const DemoFixture(), const Size(390, 844)),
    (const DemoFixture(dark: true, textScale: 2), const Size(320, 568)),
    (const DemoFixture(alternateBrand: true), const Size(800, 1024)),
  ]) {
    testWidgets(
      'footer stays inside viewport while catalog scrolls: $profile',
      (tester) async {
        await launch(tester, fixture: profile.$1, viewport: profile.$2);
        final footer = target('catalog.footer');
        final original = tester.getRect(footer);
        expect(original.bottom, lessThanOrEqualTo(profile.$2.height));
        expect(original.height, greaterThanOrEqualTo(60));
        await tester.drag(find.byType(ListView), const Offset(0, -400));
        await tester.pumpAndSettle();
        expect(tester.getRect(footer), original);
        expect(tester.takeException(), isNull);
      },
    );
  }

  // These checks demonstrate functional or layout evidence independently of
  // screenshots. The browser harness additionally compares captured pixels.
  testWidgets('broken route keeps initial UI but cannot confirm', (
    tester,
  ) async {
    await launch(
      tester,
      fixture: const DemoFixture(regression: DemoRegression.brokenRoute),
    );
    expect(target('catalog.email'), findsOneWidget);
    expect(target('catalog.submit'), findsOneWidget);
    await fill(tester);
    await submit(tester);
    expect(target('confirmation.title'), findsNothing);
    expect(target('catalog.title'), findsOneWidget);
  });

  testWidgets('missing selector cannot silently match translated text', (
    tester,
  ) async {
    await launch(
      tester,
      fixture: const DemoFixture(regression: DemoRegression.missingSelector),
    );
    expect(find.text('Reserve'), findsOneWidget);
    expect(target('catalog.submit'), findsNothing);
  });

  testWidgets('empty-data regression has no products', (tester) async {
    await launch(
      tester,
      fixture: const DemoFixture(regression: DemoRegression.emptyData),
    );
    expect(target('catalog.products'), findsNothing);
    expect(target('catalog.empty'), findsOneWidget);
  });

  testWidgets('endless loading is not a successful confirmation', (
    tester,
  ) async {
    await launch(
      tester,
      fixture: const DemoFixture(regression: DemoRegression.eternalLoading),
    );
    await fill(tester);
    await submit(tester);
    expect(target('catalog.loading'), findsOneWidget);
    expect(target('confirmation.title'), findsNothing);
  });

  testWidgets('wrong dialog does not provide the expected target', (
    tester,
  ) async {
    await launch(
      tester,
      fixture: const DemoFixture(regression: DemoRegression.wrongModal),
    );
    await tester.tap(target('catalog.details'));
    await tester.pumpAndSettle();
    expect(target('modal.title'), findsNothing);
    expect(target('modal.wrong_title'), findsOneWidget);
  });

  testWidgets('planted padding changes the actual form placement', (
    tester,
  ) async {
    await launch(tester);
    final initialRect = tester.getRect(target('catalog.email'));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      const DemoApp(
        fixture: DemoFixture(regression: DemoRegression.padding),
        useAssetFont: true,
      ),
    );
    await tester.pumpAndSettle();
    final modifiedRect = tester.getRect(target('catalog.email'));
    expect(modifiedRect.left, greaterThan(initialRect.left));
    expect(modifiedRect.width, lessThan(initialRect.width));
  });

  testWidgets('clipping is limited to the narrow viewport', (tester) async {
    await launch(
      tester,
      fixture: const DemoFixture(regression: DemoRegression.clippedButton),
      viewport: const Size(320, 568),
    );
    expect(tester.getRect(target('catalog.footer')).height, lessThan(60));
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(target('catalog.footer')).height,
      greaterThanOrEqualTo(60),
    );
  });

  testWidgets('font failure never reports a ready screen', (tester) async {
    await launch(tester, fontReady: false);
    expect(target('fixture.font_error'), findsOneWidget);
    expect(target('catalog.title'), findsNothing);
  });
}
