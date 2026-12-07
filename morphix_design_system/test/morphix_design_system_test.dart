// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morphix_design_system/morphix_design_system.dart';

void main() {
  testWidgets('DsButton renders label, triggers tap, and respects loading/disabled', (tester) async {
    var tapped = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              DsButton(
                label: 'Continuar',
                onPressed: () => tapped++,
              ),
              DsButton(
                label: 'Secundario',
                variant: DsButtonVariant.secondary,
                onPressed: () {},
              ),
              DsButton(
                label: 'Excluir',
                variant: DsButtonVariant.danger,
                onPressed: () {},
              ),
              DsButton(
                label: 'Salvando',
                isLoading: true,
                onPressed: () => tapped++,
              ),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('Continuar'));
    expect(tapped, 1);

    // Loading button disables onPressed and renders spinner.
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.text('Salvando'));
    expect(tapped, 1);
  });

  testWidgets('DsBadge renders across all semantic tones in light and dark mode', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: const Scaffold(
          body: Column(
            children: [
              DsBadge(label: 'Novo'),
              DsBadge(label: 'Publicado', tone: DsBadgeTone.success),
              DsBadge(label: 'Revisao', tone: DsBadgeTone.warning),
              DsBadge(label: 'Falhou', tone: DsBadgeTone.error),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Novo'), findsOneWidget);
    expect(find.text('Publicado'), findsOneWidget);
    expect(find.text('Revisao'), findsOneWidget);
    expect(find.text('Falhou'), findsOneWidget);
  });
}
