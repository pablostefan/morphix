// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/morphix.dart';
import 'package:morphix_design_system/morphix_design_system.dart';

import 'package:morphix_ds_catalog/morphix_catalog.g.dart';

void main() {
  testWidgets(
    'navega entre componentes, stories, galeria Todas e Playground com Knobs',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MorphixApp(
          title: 'Morphix DS Catalog',
          components: morphixGeneratedComponents,
          initialUri: Uri.parse('http://localhost:8080/'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('morphix-nav-ds_badge')), findsOneWidget);
      expect(find.byKey(const Key('morphix-nav-ds_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('morphix-nav-ds_button')));
      await tester.pumpAndSettle();
      expect(find.text('Continuar'), findsOneWidget);

      await tester.tap(find.byKey(const Key('morphix-story-danger')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<DsButton>(find.byType(DsButton)).variant,
        DsButtonVariant.danger,
      );

      // Test Playground knobs story
      await tester.tap(find.byKey(const Key('morphix-story-playground')));
      await tester.pumpAndSettle();
      expect(find.text('Knobs (4)'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('local-knob-label')),
        'Finalizar pedido',
      );
      await tester.pumpAndSettle();
      expect(find.text('Finalizar pedido'), findsWidgets);

      // Test Todas (__all__) gallery view (includes Loading spinner which animates indefinitely)
      await tester.tap(find.byKey(const Key('morphix-story-__all__')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.text('Confirmar e continuar para o pagamento'),
        findsOneWidget,
      );
      expect(find.byType(DsButton), findsWidgets);

      await tester.tap(find.byKey(const Key('morphix-nav-ds_badge')));
      await tester.pumpAndSettle();
      expect(find.text('Novo'), findsOneWidget);

      await tester.tap(find.byKey(const Key('morphix-story-success')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<DsBadge>(find.byType(DsBadge)).tone,
        DsBadgeTone.success,
      );
    },
  );
}
