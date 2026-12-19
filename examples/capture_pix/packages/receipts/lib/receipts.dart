// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:capture_common/capture_common.dart';

class ReceiptPage extends StatelessWidget {
  const ReceiptPage({super.key});
  @override
  Widget build(BuildContext context) => PixShell(
    title: 'Pix concluído',
    subtitle: 'Sua transferência foi realizada.',
    icon: Icons.check_circle_outline,
    action: 'Concluir',
    onAction: () => Navigator.pushNamed(context, recipientScreen),
    body: detailCard([
      const Text(
        'Transferência realizada',
        style: TextStyle(color: Color(0xff388568), fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 16),
      Text(
        money(GetIt.I<PixRepository>().cents),
        key: const ValueKey('value'),
        style: const TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.bold,
          color: Color(0xff172344),
        ),
      ),
      const SizedBox(height: 12),
      const Divider(),
      detail('Para', 'Alex Pessoa'),
      detail('Data', '18 dez 2026'),
      detail('Horário', '10:30'),
      detail('Identificador', 'DEMO-01'),
    ]),
  );
}
