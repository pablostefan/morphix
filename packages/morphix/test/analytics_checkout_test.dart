// Flutter 3.24 still requires the Material import from the Flutter SDK.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/analytics_testing.dart';

void main() {
  for (final scenario in [
    (express: false, fee: 5, total: 45, option: 'Standard delivery · 5'),
    (express: true, fee: 14, total: 54, option: 'Express delivery · 14'),
  ]) {
    testWidgets('checkout with expressDelivery=${scenario.express}',
        (tester) async {
      final collector = AnalyticsCollector([
        ExpectedEvent('cart', 'view', properties: {'itemCount': 2}),
        ExpectedEvent('delivery', 'view',
            properties: {'expressAvailable': scenario.express}),
        ExpectedEvent('delivery', 'select',
            properties: {'express': scenario.express, 'fee': scenario.fee}),
        ExpectedEvent('payment', 'view'),
        ExpectedEvent('payment', 'select', properties: {'method': 'card'}),
        ExpectedEvent('checkout', 'submit',
            properties: {'express': scenario.express, 'total': scenario.total}),
      ]);
      await tester.pumpWidget(MaterialApp(
          home: MiniCheckout(
        expressDelivery: scenario.express,
        onEvent: collector.record,
      )));
      expect(find.text('Express delivery · 14'),
          scenario.express ? findsOneWidget : findsNothing);
      expect(find.text('Total · 40'), findsOneWidget);
      await tester.tap(find.text(scenario.option));
      await tester.pump();
      expect(find.text('Total · ${scenario.total}'), findsOneWidget);
      for (final action in ['Continue to payment', 'Card', 'Place order']) {
        await tester.tap(find.text(action));
        await tester.pumpAndSettle();
      }
      expect(find.text('Order placed · ${scenario.total}'), findsOneWidget);
      expect(collector.issues, isEmpty);
    });
  }
}

class MiniCheckout extends StatefulWidget {
  const MiniCheckout({
    required this.expressDelivery,
    required this.onEvent,
    super.key,
  });

  final bool expressDelivery;
  final void Function(String step, String event,
      {Map<String, Object?> properties}) onEvent;

  @override
  State<MiniCheckout> createState() => _MiniCheckoutState();
}

class _MiniCheckoutState extends State<MiniCheckout> {
  bool _paymentStep = false;
  bool? _expressSelected;
  bool _orderPlaced = false;

  int get _fee =>
      switch (_expressSelected) { true => 14, false => 5, null => 0 };
  int get _total => 40 + _fee;

  @override
  void initState() {
    super.initState();
    widget.onEvent('cart', 'view', properties: {'itemCount': 2});
    widget.onEvent('delivery', 'view',
        properties: {'expressAvailable': widget.expressDelivery});
  }

  void _selectDelivery({required bool express}) {
    setState(() => _expressSelected = express);
    widget.onEvent('delivery', 'select', properties: {
      'express': express,
      'fee': _fee,
    });
  }

  void _continueToPayment() {
    setState(() => _paymentStep = true);
    widget.onEvent('payment', 'view');
  }

  void _placeOrder() {
    setState(() => _orderPlaced = true);
    widget.onEvent('checkout', 'submit', properties: {
      'express': _expressSelected,
      'total': _total,
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_orderPlaced) {
      return Scaffold(body: Center(child: Text('Order placed · $_total')));
    }

    if (_paymentStep) {
      return Scaffold(
        body: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('Payment'),
            TextButton(
              onPressed: () => widget.onEvent(
                'payment',
                'select',
                properties: {'method': 'card'},
              ),
              child: const Text('Card'),
            ),
            TextButton(
                onPressed: _placeOrder, child: const Text('Place order')),
          ],
        ),
      );
    }

    return Scaffold(
      body: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('Your cart'),
          const Text('2 items · 40'),
          if (widget.expressDelivery)
            TextButton(
              onPressed: () => _selectDelivery(express: true),
              child: const Text('Express delivery · 14'),
            ),
          TextButton(
            onPressed: () => _selectDelivery(express: false),
            child: const Text('Standard delivery · 5'),
          ),
          Text('Total · $_total'),
          TextButton(
            onPressed: _expressSelected == null ? null : _continueToPayment,
            child: const Text('Continue to payment'),
          ),
        ],
      ),
    );
  }
}
