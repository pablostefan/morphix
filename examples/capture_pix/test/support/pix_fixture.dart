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

class PixFixture implements CaptureFixture {
  static const screens = [
    recipientScreen,
    amountScreen,
    reviewScreen,
    authorizeScreen,
    receiptScreen,
    deniedScreen,
  ];
  static bool _inUse = false;
  bool missingRegistration = false;
  bool repositoryFails = false;
  bool _prepared = false;
  String? _currentScreen;
  ReviewCubit? _review;
  AmountCubit? _amount;
  PixRepository? _repository;
  @override
  String? get currentScreen => _currentScreen;

  @override
  Future<void> prepare() async {
    final di = GetIt.I;
    if (_inUse ||
        di.isRegistered<PixRepository>() ||
        di.isRegistered<AmountCubit>() ||
        di.isRegistered<ReviewCubit>() ||
        di.isRegistered<AuthorizationSimulation>()) {
      throw StateError(
        'Pix fixture requires a clean, exclusive GetIt environment',
      );
    }
    _inUse = true;
    di.pushNewScope(scopeName: 'capture_pix');
    try {
      _repository = PixRepository(fail: repositoryFails);
      di.registerSingleton<PixRepository>(_repository!);
      di.registerSingleton<AuthorizationSimulation>(AuthorizationSimulation());
      if (!missingRegistration) {
        di.registerFactory<AmountCubit>(
          () => _amount = AmountCubit(di<PixRepository>()),
        );
        di.registerFactoryParam<ReviewCubit, String, void>(
          (id, _) => ReviewCubit(di<PixRepository>(), id),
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
    Route<dynamic> route(RouteSettings settings) {
      final name = settings.name!;
      late Widget page;
      switch (name) {
        case recipientScreen:
          page = const RecipientPage();
        case amountScreen:
          page = const AmountPage();
        case reviewScreen:
          page = buildReviewRoute(
            settings.arguments as String? ?? 'demo_01',
            onCreate: (bloc) => _review = bloc,
          );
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
        colorSchemeSeed: const Color(0xff4055b5),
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
    if (screen == reviewScreen)
      return _review?.id == 'demo_01' &&
          _review?.state == _repository!.cents &&
          _review?.starts == 1 &&
          _review?.error == null &&
          !(_review?.isClosed ?? true);
    final result = GetIt.I<AuthorizationSimulation>().result;
    if (screen == authorizeScreen) return result == AuthorizationResult.ready;
    if (screen == deniedScreen) return result == AuthorizationResult.denied;
    if (screen == receiptScreen)
      return result == AuthorizationResult.approved && _repository!.cents > 0;
    return screen == recipientScreen && _repository!.cents > 0;
  }

  @override
  List<Finder> markers(String screen) {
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
    _prepared = false;
    _inUse = false;
    _currentScreen = null;
    _review = null;
    _amount = null;
    _repository = null;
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
