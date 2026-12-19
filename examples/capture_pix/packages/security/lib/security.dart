// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:capture_common/capture_common.dart';
import 'package:get_it/get_it.dart';

enum AuthorizationResult { ready, approved, denied }

class AuthorizationSimulation {
  AuthorizationResult result = AuthorizationResult.ready;
  void decide({required bool approved}) {
    result = approved
        ? AuthorizationResult.approved
        : AuthorizationResult.denied;
  }
}

class AuthorizationPage extends StatelessWidget {
  const AuthorizationPage({super.key, this.denied = false});
  final bool denied;
  @override
  Widget build(BuildContext context) => PixShell(
    title: denied ? 'Não foi possível autorizar' : 'Autorize seu Pix',
    subtitle: denied
        ? 'A autorização simulada foi recusada.'
        : 'Confirme para continuar com segurança.',
    icon: denied ? Icons.error_outline : Icons.shield_outlined,
    action: denied ? 'Tentar novamente' : 'Autorizar',
    onAction: () {
      final simulation = GetIt.I<AuthorizationSimulation>();
      if (denied) {
        simulation.result = AuthorizationResult.ready;
      } else {
        simulation.decide(approved: true);
      }
      Navigator.pushNamed(context, denied ? authorizeScreen : receiptScreen);
    },
    secondary: denied ? 'Revisar dados' : 'Simular recusa',
    onSecondary: () {
      final simulation = GetIt.I<AuthorizationSimulation>();
      if (denied) {
        simulation.result = AuthorizationResult.ready;
      } else {
        simulation.decide(approved: false);
      }
      Navigator.pushNamed(
        context,
        denied ? reviewScreen : deniedScreen,
        arguments: denied ? 'demo_01' : null,
      );
    },
    body: detailCard([
      Icon(
        denied ? Icons.info_outline : Icons.verified_user_outlined,
        size: 44,
        color: const Color(0xff4055b5),
      ),
      const SizedBox(height: 18),
      Text(
        denied ? 'Autorização recusada' : 'Simulação de autorização',
        key: const ValueKey('value'),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 10),
      Text(
        denied
            ? 'Nenhuma transferência foi realizada.'
            : 'Nenhum desafio ou autenticação real será iniciado.',
        textAlign: TextAlign.center,
        style: const TextStyle(color: Color(0xff737d95), height: 1.4),
      ),
    ]),
  );
}
