import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:morphix_capture/morphix_capture.dart';
import 'package:payment_ui/payment_ui.dart';
import 'package:pix/pix.dart';
import 'package:receipts/receipts.dart';
import 'package:security/security.dart';

import '../../.dart_tool/morphix/capture/factories.g.dart';

class PixFixture implements CaptureFixture {
  PixFixture({
    this.createRepository = PixRepository.new,
    this.brand = PixBrand.indigo,
    this.themeBrand,
  });
  final PixRepository Function() createRepository;
  final PixBrand brand;
  final PixBrand? themeBrand;

  static const screens = [
    recipientScreen,
    amountScreen,
    reviewScreen,
    reviewLoadingScreen,
    reviewErrorScreen,
    authorizeScreen,
    receiptScreen,
    deniedScreen,
  ];
  static bool _inUse = false;
  bool missingRegistration = false;
  bool _prepared = false;
  String? _currentScreen;
  ReviewCubit? _review;
  AmountCubit? _amount;
  _ScenarioRepository? _repository;
  @override
  String? get currentScreen => _currentScreen;

  @override
  Future<void> prepare() async {
    final di = GetIt.I;
    if (_inUse) {
      throw StateError(
        'Pix fixture requires a clean, exclusive GetIt environment',
      );
    }
    di.pushNewScope(scopeName: 'capture_pix');
    _inUse = true;
    try {
      if (di.isRegistered<PixBrand>()) {
        throw StateError('A brand was already registered');
      }
      di.registerSingleton<PixBrand>(brand);
      _repository = _ScenarioRepository(createRepository());
      if (!missingRegistration) {
        registerCaptureFactories(
          providedPixRepository: _repository!,
          registerManual: (scope) =>
              scope.registerSingleton<AuthorizationSimulation>(
                AuthorizationSimulation(),
              ),
          onCreate: (instance) {
            if (instance is AmountCubit) _amount = instance;
            if (instance is ReviewCubit) _review = instance;
          },
        );
      }
      _prepared = true;
    } catch (_) {
      await di.popScope();
      _inUse = false;
      rethrow;
    }
  }

  @override
  Widget build(String screen) {
    if (!_prepared) throw StateError('Prepare Pix fixture before building');
    if (!screens.contains(screen))
      throw ArgumentError.value(screen, 'screen', 'Unknown Pix screen');
    _repository!.scenario = screen;
    Route<dynamic> route(RouteSettings settings) {
      final name = settings.name!;
      late Widget page;
      switch (name) {
        case recipientScreen:
          page = const RecipientPage();
        case amountScreen:
          page = const AmountPage();
        case reviewScreen:
        case reviewLoadingScreen:
        case reviewErrorScreen:
          page = buildReviewRoute(settings.arguments as String? ?? 'demo_01');
        case authorizeScreen:
          page = const AuthorizationPage();
        case receiptScreen:
          page = const ReceiptPage();
        case deniedScreen:
          page = const AuthorizationPage(denied: true);
        default:
          throw ArgumentError.value(name, 'screen', 'Unknown Pix screen');
      }
      return MaterialPageRoute<void>(settings: settings, builder: (_) => page);
    }

    return MaterialApp(
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      // ignore: deprecated_member_use
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        fontFamily: 'DemoRoboto',
        colorSchemeSeed: (themeBrand ?? brand).buttonColor,
        extensions: [themeBrand ?? brand],
      ),
      navigatorObservers: [_RouteObserver((name) => _currentScreen = name)],
      onGenerateInitialRoutes: (_) {
        final simulation = GetIt.I<AuthorizationSimulation>();
        if (screen == deniedScreen) simulation.decide(approved: false);
        if (screen == receiptScreen) simulation.decide(approved: true);
        return [route(RouteSettings(name: screen))];
      },
      onGenerateRoute: route,
    );
  }

  @override
  bool ready(String screen) {
    if (!_prepared || _currentScreen != screen || _repository == null)
      return false;
    if (screen == amountScreen)
      return _amount?.state == _repository!.cents &&
          _amount?.starts == 1 &&
          !(_amount?.isClosed ?? true);
    if (screen == reviewScreen ||
        screen == reviewLoadingScreen ||
        screen == reviewErrorScreen) {
      final state = _review?.state;
      return _review?.id == 'demo_01' &&
          (screen == reviewScreen
              ? state is ReviewReady && state.cents == _repository!.cents
              : screen == reviewLoadingScreen
              ? state is ReviewLoading
              : state is ReviewError) &&
          _review?.starts == 1 &&
          !(_review?.isClosed ?? true);
    }
    final result = GetIt.I<AuthorizationSimulation>().result;
    if (screen == authorizeScreen) return result == AuthorizationResult.ready;
    if (screen == deniedScreen) return result == AuthorizationResult.denied;
    if (screen == receiptScreen)
      return result == AuthorizationResult.approved && _repository!.cents > 0;
    return screen == recipientScreen && _repository!.cents > 0;
  }

  @override
  List<Finder> markers(String screen) {
    if (screen == reviewLoadingScreen) {
      return [find.byType(CircularProgressIndicator)];
    }
    final (title, value, action) = switch (screen) {
      recipientScreen => (
        'Quem vai receber?',
        'alex@exemplo.test',
        'Informar valor',
      ),
      amountScreen => (
        'Qual é o valor?',
        money(_repository!.cents),
        'Revisar Pix',
      ),
      reviewScreen => (
        'Revise seu Pix',
        money(_repository!.cents),
        'Confirmar',
      ),
      reviewErrorScreen => (
        'Não foi possível carregar',
        'Os dados da transferência não estão disponíveis.',
        'Tentar novamente',
      ),
      authorizeScreen => (
        'Autorize seu Pix',
        'Simulação de autorização',
        'Autorizar',
      ),
      receiptScreen => ('Pix concluído', money(_repository!.cents), 'Concluir'),
      deniedScreen => (
        'Não foi possível autorizar',
        'Autorização recusada',
        'Tentar novamente',
      ),
      _ => throw ArgumentError.value(screen, 'screen'),
    };
    return [
      find.text(title),
      find.text(value),
      if (screen == receiptScreen) find.text('10:30'),
      if (screen == recipientScreen) find.text('Alex Pessoa'),
      find.ancestor(
        of: find.text(action),
        matching: find.byWidgetPredicate(
          (widget) => widget is FilledButton && widget.onPressed != null,
        ),
      ),
    ];
  }

  @override
  Future<void> dispose() async {
    if (!_prepared) return;
    await GetIt.I.popScope();
    _repository!.finishPending();
    _prepared = false;
    _inUse = false;
    _currentScreen = null;
    _review = null;
    _amount = null;
    _repository = null;
  }
}

bool matchesPixBrand(BuildContext context, PixBrand expected) {
  if (!GetIt.I.isRegistered<PixBrand>() ||
      !identical(GetIt.I<PixBrand>(), expected) ||
      !identical(Theme.of(context).extension<PixBrand>(), expected) ||
      Theme.of(context).colorScheme !=
          ColorScheme.fromSeed(
            seedColor: expected.buttonColor,
            brightness: Brightness.light,
          ))
    return false;
  if (find.byType(PixShell).evaluate().isEmpty) return true;
  final glyph = find.byKey(const ValueKey('brand_glyph')).evaluate();
  final buttons = find.byKey(const ValueKey('cta')).evaluate();
  return glyph.length == 1 &&
      (expected.glyph == null ||
          (glyph.single.widget as Icon).icon == expected.glyph) &&
      buttons.length == 1 &&
      (buttons.single.widget as FilledButton).style?.backgroundColor?.resolve(
            {},
          ) ==
          expected.buttonColor;
}

class _ScenarioRepository extends PixRepository {
  _ScenarioRepository(this.delegate);
  final PixRepository delegate;
  final _pending = Completer<int>();
  String? scenario;
  int _calls = 0;

  @override
  int get cents => delegate.cents;

  @override
  set cents(int value) => delegate.cents = value;

  @override
  Future<int> load(String id) {
    _calls++;
    if (scenario == reviewLoadingScreen) return _pending.future;
    if (scenario == reviewErrorScreen && _calls == 1) {
      return Future.error(StateError('Synthetic transient failure'));
    }
    return delegate.load(id);
  }

  void finishPending() {
    if (!_pending.isCompleted) _pending.complete(cents);
  }
}

class _RouteObserver extends NavigatorObserver {
  _RouteObserver(this.update);
  final void Function(String?) update;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      update(route.settings.name);
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      update(previousRoute?.settings.name);
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      update(newRoute?.settings.name);
}
