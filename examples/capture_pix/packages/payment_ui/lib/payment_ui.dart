// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:get_it/get_it.dart';
import 'package:capture_common/capture_common.dart';

Widget buildReviewRoute(
  String transactionId, {
  void Function(ReviewCubit)? onCreate,
}) {
  final bloc = GetIt.I<ReviewCubit>(param1: transactionId);
  onCreate?.call(bloc);
  return BlocProvider(create: (_) => bloc..load(), child: const ReviewPage());
}

class ReviewPage extends StatelessWidget {
  const ReviewPage({super.key});
  @override
  Widget build(BuildContext context) => BlocBuilder<ReviewCubit, int?>(
    builder: (context, cents) {
      if (cents == null)
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      return PixShell(
        title: 'Revise seu Pix',
        subtitle: 'Confira os dados da transferência.',
        action: 'Confirmar',
        onAction: () => Navigator.pushNamed(context, authorizeScreen),
        secondary: 'Editar valor',
        onSecondary: () => Navigator.pushNamed(context, amountScreen),
        body: detailCard([
          detail('Valor', money(cents), valueKey: const ValueKey('value')),
          const Divider(),
          detail('Para', 'Alex Pessoa'),
          detail('Chave', 'alex@exemplo.test'),
          detail('Instituição', 'Banco Exemplo'),
        ]),
      );
    },
  );
}
