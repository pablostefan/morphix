// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:get_it/get_it.dart';
import 'package:capture_common/capture_common.dart';
export 'package:capture_common/capture_common.dart';

class RecipientPage extends StatelessWidget {
  const RecipientPage({super.key});
  @override
  Widget build(BuildContext context) => PixShell(
    title: 'Quem vai receber?',
    subtitle: 'Confira os dados antes de continuar.',
    action: 'Informar valor',
    onAction: () => Navigator.pushNamed(context, amountScreen),
    body: detailCard([
      const CircleAvatar(
        radius: 26,
        backgroundColor: Color(0xffe7ebfa),
        child: Icon(Icons.person_outline, color: Color(0xff4055b5)),
      ),
      const SizedBox(height: 16),
      const Text(
        'Alex Pessoa',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 12),
      detail('Chave', 'alex@exemplo.test', valueKey: const ValueKey('value')),
      detail('Instituição', 'Banco Exemplo'),
    ]),
  );
}

class AmountPage extends StatefulWidget {
  const AmountPage({super.key});
  @override
  State<AmountPage> createState() => _AmountPageState();
}

class _AmountPageState extends State<AmountPage> {
  late final AmountCubit bloc;
  @override
  void initState() {
    super.initState();
    bloc = GetIt.I<AmountCubit>();
  }

  @override
  Widget build(BuildContext context) => BlocProvider.value(
    value: bloc,
    child: BlocBuilder<AmountCubit, int>(
      builder: (context, cents) => PixShell(
        title: 'Qual é o valor?',
        subtitle: 'Você está enviando um Pix para Alex Pessoa.',
        action: 'Revisar Pix',
        onAction: () =>
            Navigator.pushNamed(context, reviewScreen, arguments: 'demo_01'),
        body: detailCard([
          const Text(
            'Valor da transferência',
            style: TextStyle(color: Color(0xff737d95)),
          ),
          const SizedBox(height: 12),
          Text(
            money(cents),
            key: const ValueKey('value'),
            style: const TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: Color(0xff172344),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('amount_input'),
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Alterar valor em reais',
              hintText: 'Ex.: 80',
            ),
            onChanged: (value) {
              final parsed = int.tryParse(value);
              if (parsed != null && parsed >= 0) bloc.change(parsed * 100);
            },
          ),
        ]),
      ),
    ),
  );
  @override
  void dispose() {
    bloc.close();
    super.dispose();
  }
}
