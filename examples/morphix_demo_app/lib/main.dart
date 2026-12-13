// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:morphix_ds_playground/morphix_ds_playground.dart';

import 'demo_fixture.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final fixture = DemoFixture.fromUri(Uri.base);

  // Keep semantics enabled throughout each browser run, rather than relying
  // on Flutter Web's optional accessibility activation button.
  SemanticsBinding.instance.ensureSemantics();

  // Flutter renders text on its own canvas; document.fonts.ready alone
  // cannot establish readiness for a Flutter asset font.
  final loader = FontLoader('DemoRoboto');
  loader.addFont(
    rootBundle.load(
      fixture.regression == DemoRegression.missingFont
          ? 'assets/missing-font.ttf'
          : 'assets/Roboto-Regular.ttf',
    ),
  );

  var fontReady = true;
  try {
    await loader.load();
  } catch (_) {
    fontReady = false;
  }
  runApp(DemoApp(fixture: fixture, fontReady: fontReady, useAssetFont: true));
}

class DemoApp extends StatelessWidget {
  const DemoApp({
    super.key,
    this.fixture = const DemoFixture(),
    this.fontReady = true,
    this.useAssetFont = false,
  });

  final DemoFixture fixture;
  final bool fontReady;
  final bool useAssetFont;

  ThemeData _theme() {
    var theme = buildDsTheme(
      fixture.alternateBrand ? DsBrand.ember : DsBrand.aurora,
      brightness: fixture.dark ? Brightness.dark : Brightness.light,
    );
    if (useAssetFont) {
      theme = theme.copyWith(
        textTheme: theme.textTheme.apply(fontFamily: 'DemoRoboto'),
        primaryTextTheme: theme.primaryTextTheme.apply(
          fontFamily: 'DemoRoboto',
        ),
      );
    }
    return theme;
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Morphix Demo App',
    debugShowCheckedModeBanner: false,
    theme: _theme(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(fixture.textScale)),
      child: child!,
    ),
    home: fontReady
        ? CatalogScreen(fixture: fixture)
        : Scaffold(
            body: Center(
              child: Semantics(
                identifier: 'fixture.font_error',
                child: const Text('Fixture font failed to load'),
              ),
            ),
          ),
  );
}

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key, required this.fixture});

  final DemoFixture fixture;

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  var _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _scroll = ScrollController();
  late final DemoRepository _repository = DemoRepository(widget.fixture);
  late CatalogState _state = widget.fixture.state;
  DemoProduct? _selected;
  bool _reservationError = false;
  bool _submitting = false;

  DemoRegression get _regression => widget.fixture.regression;
  bool get _hasProducts => _repository.products.isNotEmpty;
  DemoProduct get _product => _selected ?? _repository.products.first;

  @override
  void dispose() {
    _email.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() => _state = CatalogState.success);
  }

  Future<void> _submit() async {
    // A lazy list may have recycled the form field. Restore its position and
    // wait for it to mount before validating, even after browsing the list.
    if (_scroll.hasClients && _scroll.offset != 0) {
      _scroll.jumpTo(0);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    if (!_formKey.currentState!.validate()) {
      return;
    }
    FocusScope.of(context).unfocus();

    if (_regression == DemoRegression.eternalLoading) {
      setState(() => _submitting = true);
      return;
    }
    if (!_repository.reserve()) {
      setState(() => _reservationError = true);
      return;
    }
    setState(() => _reservationError = false);
    if (_regression == DemoRegression.brokenRoute) return;

    final reset = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ConfirmationScreen(product: _product.title),
      ),
    );
    if (mounted && reset == true) {
      _email.clear();
      _repository.reset();
      setState(() {
        _selected = null;
        _formKey = GlobalKey<FormState>();
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
  }

  void _details() {
    final wrongModal = _regression == DemoRegression.wrongModal;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Semantics(
          identifier: wrongModal ? 'modal.wrong_title' : 'modal.title',
          child: Text(wrongModal ? 'Wrong dialog' : 'About reservations'),
        ),
        content: const Text('No payment is required. This is a demo.'),
        actions: [
          Semantics(
            identifier: 'modal.close',
            child: DsButton(
              label: 'Close',
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ),
        ],
      ),
    );
  }

  String? _validateEmail(String? value) {
    final email = (value ?? '').trim();
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)
        ? null
        : 'Enter a valid email';
  }

  Widget _catalogContent() {
    final theme = Theme.of(context);
    return Form(
      key: _formKey,
      child: ListView(
        controller: _scroll,
        padding: EdgeInsets.all(
          _regression == DemoRegression.padding ? 32 : DsSpacing.lg,
        ),
        children: [
          if (_state == CatalogState.loading || _submitting)
            Semantics(
              identifier: 'catalog.loading',
              child: const Column(
                children: [
                  // Deliberately fixed progress: captures do not depend on a
                  // rotating spinner or an arbitrary delay.
                  CircularProgressIndicator(value: 0.4),
                  Text('Loading catalog'),
                ],
              ),
            )
          else if (_state == CatalogState.error)
            Semantics(
              identifier: 'catalog.error',
              child: const Text('Catalog unavailable'),
            )
          else if (_state == CatalogState.empty || !_hasProducts)
            Semantics(
              identifier: 'catalog.empty',
              child: const Text('No products available'),
            )
          else ...[
            if (_reservationError)
              Semantics(
                identifier: 'catalog.reservation_error',
                child: const Text('Reservation failed. Please retry.'),
              ),
            Text('Reserve a product', style: theme.textTheme.headlineSmall),
            const SizedBox(height: DsSpacing.sm),
            const Text('Choose an item and enter your demo email.'),
            const SizedBox(height: DsSpacing.md),
            Semantics(
              identifier: 'catalog.email',
              child: TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  border: OutlineInputBorder(),
                ),
                validator: _validateEmail,
                errorBuilder: (context, error) => Semantics(
                  identifier: 'catalog.invalid',
                  child: Text(error),
                ),
              ),
            ),
            const SizedBox(height: DsSpacing.md),
            Semantics(
              identifier: 'catalog.details',
              child: DsButton(
                label: 'Details',
                variant: DsButtonVariant.secondary,
                onPressed: _details,
              ),
            ),
            const SizedBox(height: DsSpacing.md),
            Semantics(
              identifier: 'catalog.products',
              child: Text(
                'Available products',
                style: theme.textTheme.titleLarge,
              ),
            ),
            for (final product in _repository.products)
              Semantics(
                identifier: 'catalog.product.${product.id}',
                child: DsCard(
                  title: product.title,
                  child: DsButton(
                    label: _product == product ? 'Chosen' : 'Choose',
                    variant: DsButtonVariant.secondary,
                    onPressed: () => setState(() => _selected = product),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _footer() {
    final (String label, VoidCallback? action, String id) = switch (_state) {
      CatalogState.error => ('Retry', _reload, 'catalog.retry'),
      CatalogState.success when _reservationError => (
        'Retry',
        _submit,
        'catalog.retry',
      ),
      CatalogState.success when _hasProducts => (
        'Reserve',
        _submitting ? null : _submit,
        _regression == DemoRegression.missingSelector
            ? 'catalog.changed_submit'
            : 'catalog.submit',
      ),
      _ => ('Reserve', null, 'catalog.submit'),
    };
    // The key forces a new semantics node when the identifier changes;
    // Flutter Web does not always refresh `flt-semantics-identifier` in place.
    final button = Semantics(
      key: ValueKey(id),
      identifier: id,
      child: DsButton(label: label, onPressed: action),
    );

    // Plant clipping only for narrow profiles; wide captures stay unchanged.
    final narrow = MediaQuery.sizeOf(context).width <= 320;
    return Semantics(
      identifier: 'catalog.footer',
      child: Padding(
        padding: const EdgeInsets.all(DsSpacing.md),
        child: SizedBox(
          width: double.infinity,
          child: _regression == DemoRegression.clippedButton && narrow
              ? ClipRect(
                  child: SizedBox(
                    height: 12,
                    child: OverflowBox(
                      minHeight: 48,
                      maxHeight: 48,
                      child: button,
                    ),
                  ),
                )
              : button,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Semantics(
        identifier: 'catalog.title',
        child: const Text('Catalog'),
      ),
      actions: const [
        Padding(
          padding: EdgeInsets.only(right: DsSpacing.md),
          child: DsBadge(label: 'Demo', tone: DsBadgeTone.success),
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(child: _catalogContent()),
          _footer(),
        ],
      ),
    ),
  );
}

class ConfirmationScreen extends StatelessWidget {
  const ConfirmationScreen({super.key, required this.product});

  final String product;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: Semantics(
        identifier: 'confirmation.back',
        child: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      title: const Text('Confirmation'),
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(DsSpacing.lg),
        children: [
          Semantics(
            identifier: 'confirmation.title',
            child: Text(
              'Reservation confirmed',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          const SizedBox(height: DsSpacing.md),
          const Align(
            alignment: Alignment.centerLeft,
            child: DsBadge(label: 'Success', tone: DsBadgeTone.success),
          ),
          const SizedBox(height: DsSpacing.md),
          Text('Reserved: $product'),
          const SizedBox(height: DsSpacing.lg),
          Semantics(
            identifier: 'confirmation.reset',
            child: DsButton(
              label: 'Reset',
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ),
        ],
      ),
    ),
  );
}
