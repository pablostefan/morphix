// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:payment_ui/payment_ui.dart';
import 'package:pix/pix.dart';
import '../.dart_tool/morphix/capture/factories.g.dart';
import 'support/pix_fixture.dart';

void main() {
  testWidgets('direct review and navigation are isolated and close blocs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 32, bottom: 24);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var fixture = PixFixture();
    await fixture.prepare();
    await tester.pumpWidget(fixture.build(reviewScreen));
    await tester.pumpAndSettle();
    expect(fixture.ready(reviewScreen), isTrue);
    expect(find.text('R\$ 125,00'), findsOneWidget);
    final firstReview = tester
        .element(find.byType(ReviewPage))
        .read<ReviewCubit>();
    await tester.tap(find.text('Editar valor'));
    await tester.pumpAndSettle();
    expect(fixture.ready(amountScreen), isTrue);
    final amount = tester.element(find.byType(PixShell)).read<AmountCubit>();
    expect(amount.starts, 1);
    await tester.enterText(find.byKey(const ValueKey('amount_input')), '80');
    tester.testTextInput.hide();
    await tester.tap(find.text('Revisar Pix'));
    await tester.pumpAndSettle();
    expect(fixture.ready(reviewScreen), isTrue);
    expect(find.text('R\$ 80,00'), findsOneWidget);
    final secondReview = tester
        .element(find.byType(ReviewPage).last)
        .read<ReviewCubit>();
    expect(secondReview, isNot(same(firstReview)));
    expect(secondReview.starts, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(amount.isClosed, isTrue);
    expect(firstReview.isClosed, isTrue);
    expect(secondReview.isClosed, isTrue);
    await fixture.dispose();
    expect(GetIt.I.isRegistered<PixRepository>(), isFalse);
    fixture = PixFixture();
    await fixture.prepare();
    await tester.pumpWidget(fixture.build(reviewScreen));
    await tester.pumpAndSettle();
    expect(fixture.ready(reviewScreen), isTrue);
    expect(find.text('R\$ 125,00'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await fixture.dispose();
  });

  testWidgets('a repository override stays local to the capture session', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final alternate = PixFixture(
      createRepository: () => PixRepository()..cents = 8000,
    );
    for (final fixture in [alternate, PixFixture()]) {
      await fixture.prepare();
      try {
        await tester.pumpWidget(fixture.build(reviewScreen));
        await tester.pumpAndSettle();
        expect(fixture.ready(reviewScreen), isTrue);
        expect(
          find.text(identical(fixture, alternate) ? 'R\$ 80,00' : 'R\$ 125,00'),
          findsOneWidget,
        );
      } finally {
        await tester.pumpWidget(const SizedBox());
        await fixture.dispose();
      }
      expect(GetIt.I.isRegistered<ReviewCubit>(), isFalse);
    }
  });

  test(
    'inherited registrations are preserved and block setup before registration',
    () async {
      final di = GetIt.I;
      di.pushNewScope();
      try {
        di.registerFactory<ReviewCubit>(() => throw StateError('must not run'));
        await expectLater(PixFixture().prepare(), throwsStateError);
        expect(di.isRegistered<ReviewCubit>(), isTrue);
        expect(di.isRegistered<AmountCubit>(), isFalse);
        expect(di.isRegistered<PixRepository>(), isFalse);
      } finally {
        await di.popScope();
      }
      final next = PixFixture();
      await next.prepare();
      await next.dispose();
    },
  );

  test(
    'a missing manual binding stops setup before Cubits are registered',
    () async {
      final di = GetIt.I;
      di.pushNewScope();
      try {
        expect(
          () => registerCaptureFactories(
            providedPixRepository: PixRepository(),
            registerManual: (_) {},
          ),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'missing',
              contains('AuthorizationSimulation'),
            ),
          ),
        );
        expect(di.isRegistered<AmountCubit>(), isFalse);
        expect(di.isRegistered<ReviewCubit>(), isFalse);
      } finally {
        await di.popScope();
      }
      expect(di.isRegistered<PixRepository>(), isFalse);
    },
  );

  testWidgets('all states show critical markers', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 32, bottom: 24);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final screen in PixFixture.screens) {
      final fixture = PixFixture();
      await fixture.prepare();
      await tester.pumpWidget(fixture.build(screen));
      if (screen == reviewLoadingScreen) {
        await tester.pump(const Duration(milliseconds: 400));
      } else {
        await tester.pumpAndSettle();
      }
      expect(fixture.currentScreen, screen);
      expect(fixture.ready(screen), isTrue, reason: screen);
      for (final marker in fixture.markers(screen)) {
        expect(marker, findsOneWidget, reason: screen);
        expect(marker.hitTestable(), findsOneWidget, reason: screen);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await fixture.dispose();
    }
  });

  testWidgets('review error retries once and recovers', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fixture = PixFixture();
    await fixture.prepare();
    await tester.pumpWidget(fixture.build(reviewErrorScreen));
    await tester.pumpAndSettle();
    expect(fixture.ready(reviewErrorScreen), isTrue);
    final cubit = tester.element(find.byType(ReviewPage)).read<ReviewCubit>();
    expect(cubit.starts, 1);
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(find.text('R\$ 125,00'), findsOneWidget);
    expect(cubit.starts, 2);
    expect(cubit.state, isA<ReviewReady>());
    await tester.pumpWidget(const SizedBox());
    expect(cubit.isClosed, isTrue);
    await fixture.dispose();
  });

  testWidgets('pending review is disposed without emitting after close', (
    tester,
  ) async {
    final fixture = PixFixture();
    await fixture.prepare();
    await tester.pumpWidget(fixture.build(reviewLoadingScreen));
    await tester.pump(const Duration(milliseconds: 800));
    expect(fixture.ready(reviewLoadingScreen), isTrue);
    final cubit = tester.element(find.byType(ReviewPage)).read<ReviewCubit>();
    await cubit.load();
    expect(cubit.starts, 1);
    await tester.pumpWidget(const SizedBox());
    expect(cubit.isClosed, isTrue);
    await fixture.dispose();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('review waits for delayed data', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final delay in [300, 900]) {
      final fixture = PixFixture(
        createRepository: () =>
            _DelayedRepository(Duration(milliseconds: delay)),
      );
      await fixture.prepare();
      await tester.pumpWidget(fixture.build(reviewScreen));
      await tester.pump(const Duration(milliseconds: 200));
      expect(fixture.ready(reviewScreen), isFalse);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.pump(Duration(milliseconds: delay));
      await tester.pump();
      expect(fixture.ready(reviewScreen), isTrue);
      expect(find.text('R\$ 125,00'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await fixture.dispose();
    }
  });

  testWidgets(
    'missing registration and repository failure never become ready',
    (tester) async {
      final missing = PixFixture()..missingRegistration = true;
      await missing.prepare();
      await tester.pumpWidget(missing.build(amountScreen));
      expect(tester.takeException(), isA<StateError>());
      expect(missing.ready(amountScreen), isFalse);
      await tester.pumpWidget(const SizedBox());
      await missing.dispose();
      final failing = PixFixture(
        createRepository: () => PixRepository(fail: true),
      );
      await failing.prepare();
      await tester.pumpWidget(failing.build(reviewScreen));
      await tester.pump();
      expect(failing.ready(reviewScreen), isFalse);
      expect(find.text('Autorização recusada'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await failing.dispose();
      expect(GetIt.I.isRegistered<PixRepository>(), isFalse);
    },
  );
  testWidgets('simulated rejection and retry follow business state', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.padding = const FakeViewPadding(top: 32, bottom: 24);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetPadding);
    final fixture = PixFixture();
    await fixture.prepare();
    await tester.pumpWidget(fixture.build(authorizeScreen));
    await tester.pumpAndSettle();
    expect(fixture.ready(authorizeScreen), isTrue);
    await tester.tap(find.text('Simular recusa'));
    await tester.pumpAndSettle();
    expect(fixture.ready(deniedScreen), isTrue);
    expect(fixture.ready(authorizeScreen), isFalse);
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(fixture.ready(authorizeScreen), isTrue);
    await tester.pumpWidget(const SizedBox());
    await fixture.dispose();
  });

  test('sessions are exclusive and reject unknown screens', () async {
    final first = PixFixture();
    final second = PixFixture();
    await first.prepare();
    expect(second.prepare(), throwsStateError);
    expect(() => first.build('unknown'), throwsArgumentError);
    await first.dispose();
    await second.prepare();
    await second.dispose();
  });
}

class _DelayedRepository extends PixRepository {
  _DelayedRepository(this.delay);
  final Duration delay;
  @override
  Future<int> load(String id) async {
    await Future<void>.delayed(delay);
    return super.load(id);
  }
}
