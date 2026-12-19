// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

const recipientScreen = 'pix/recipient/selected';
const amountScreen = 'pix/amount/filled';
const reviewScreen = 'payment_ui/review/pix_ready';
const authorizeScreen = 'security/authorization/ready';
const receiptScreen = 'receipts/receipt/pix_success';
const deniedScreen = 'security/authorization/denied';

String money(int cents) =>
    'R\$ ${cents ~/ 100},${(cents % 100).toString().padLeft(2, '0')}';

class PixRepository {
  PixRepository({this.fail = false});
  final bool fail;
  int cents = 12500;
  Future<int> load(String id) async {
    if (fail) throw StateError('Synthetic repository failure');
    if (id != 'demo_01') throw ArgumentError('Unknown transaction');
    return cents;
  }
}

class AmountCubit extends Cubit<int> {
  AmountCubit(this.repository) : super(repository.cents) {
    starts++;
  }
  final PixRepository repository;
  int starts = 0;
  void change(int cents) {
    repository.cents = cents;
    emit(cents);
  }
}

class ReviewCubit extends Cubit<int?> {
  ReviewCubit(this.repository, this.id) : super(null);
  final PixRepository repository;
  final String id;
  int starts = 0;
  Object? error;
  Future<void> load() async {
    starts++;
    try {
      emit(await repository.load(id));
    } catch (e) {
      error = e;
    }
  }
}

class PixShell extends StatelessWidget {
  const PixShell({
    super.key,
    required this.title,
    required this.subtitle,
    required this.body,
    required this.action,
    required this.onAction,
    this.secondary,
    this.onSecondary,
    this.icon = Icons.pix,
  });
  final String title, subtitle, action;
  final Widget body;
  final VoidCallback onAction;
  final String? secondary;
  final VoidCallback? onSecondary;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xfff7f8fc),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.arrow_back, color: Color(0xff263354)),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xffe7ebfa),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'ÁREA SEGURA',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Color(0xff4053a5),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                const Icon(
                  Icons.lock_outline,
                  size: 19,
                  color: Color(0xff4053a5),
                ),
              ],
            ),
            const SizedBox(height: 38),
            Container(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xffe7ebfa),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: const Color(0xff465bc0), size: 28),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              key: const ValueKey('title'),
              style: const TextStyle(
                fontSize: 28,
                height: 1.12,
                fontWeight: FontWeight.w700,
                color: Color(0xff172344),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 15,
                height: 1.4,
                color: Color(0xff68718a),
              ),
            ),
            const SizedBox(height: 30),
            body,
            const Spacer(),
            if (secondary != null)
              TextButton(onPressed: onSecondary, child: Text(secondary!)),
            SizedBox(
              height: 54,
              child: FilledButton(
                key: const ValueKey('cta'),
                onPressed: onAction,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xff4055b5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  action,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget detailCard(List<Widget> children) => Container(
  padding: const EdgeInsets.all(20),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: const Color(0xffe8ebf2)),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: children,
  ),
);
Widget detail(String label, String value, {Key? valueKey}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 8),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(color: Color(0xff737d95), fontSize: 14),
      ),
      Text(
        value,
        key: valueKey,
        style: const TextStyle(
          color: Color(0xff172344),
          fontWeight: FontWeight.w600,
          fontSize: 15,
        ),
      ),
    ],
  ),
);
