// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:morphix_annotations/morphix_annotations.dart';
import '../../tokens/ds_spacing.dart';
import '../actions/ds_button.dart';
import '../feedback/ds_badge.dart';
import '../surfaces/ds_card.dart';

/// Estados da tela de pedido.
enum DsOrderStatus {
  ready,
  loading,
  empty,
  error,
}

/// Tela de resumo do pedido, montada só com componentes do design system.
///
/// Exemplo de `@MorphixPage`: cada valor de [DsOrderStatus] vira uma story
/// (um estado da tela), desenhada num aparelho de 390x844.
@MorphixPage(
  viewport: 'phone',
  tags: ['page', 'checkout', 'order'],
)
class DsOrderPage extends StatelessWidget {
  const DsOrderPage({
    this.status = DsOrderStatus.ready,
    super.key,
  });

  final DsOrderStatus status;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Seu pedido')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(DsSpacing.lg),
          child: switch (status) {
            DsOrderStatus.ready => const _OrderReady(),
            DsOrderStatus.loading => const _OrderMessage(
                icon: null,
                title: 'Carregando seu pedido',
                body: 'Isso leva só alguns segundos.',
              ),
            DsOrderStatus.empty => const _OrderMessage(
                icon: Icons.shopping_bag_outlined,
                title: 'Seu carrinho está vazio',
                body: 'Adicione um produto para continuar.',
                actionLabel: 'Ver produtos',
              ),
            DsOrderStatus.error => const _OrderMessage(
                icon: Icons.error_outline,
                title: 'Não foi possível carregar',
                body: 'Verifique a conexão e tente de novo.',
                actionLabel: 'Tentar de novo',
                tone: DsBadgeTone.error,
              ),
          },
        ),
      ),
    );
  }
}

class _OrderReady extends StatelessWidget {
  const _OrderReady();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          children: [
            DsBadge(label: 'Pago', tone: DsBadgeTone.success),
            SizedBox(width: DsSpacing.sm),
            DsBadge(label: 'Entrega em 2 dias'),
          ],
        ),
        const SizedBox(height: DsSpacing.lg),
        for (final item in const [
          ('Notebook 14"', 'R\$ 4.299,00'),
          ('Mouse sem fio', 'R\$ 149,90'),
          ('Capa de neoprene', 'R\$ 89,90'),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: DsSpacing.md),
            child: Row(
              children: [
                Expanded(child: Text(item.$1, style: text.bodyLarge)),
                Text(item.$2, style: text.bodyLarge),
              ],
            ),
          ),
        const Divider(),
        Row(
          children: [
            Expanded(child: Text('Total', style: text.titleMedium)),
            Text('R\$ 4.538,80', style: text.titleMedium),
          ],
        ),
        const Spacer(),
        DsCard(
          title: 'Pagamento no cartão final 4242',
          actionLabel: 'Confirmar pedido',
          onAction: () {},
        ),
      ],
    );
  }
}

class _OrderMessage extends StatelessWidget {
  const _OrderMessage({
    required this.icon,
    required this.title,
    required this.body,
    this.actionLabel,
    this.tone = DsBadgeTone.neutral,
  });

  final IconData? icon;
  final String title;
  final String body;
  final String? actionLabel;
  final DsBadgeTone tone;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final label = actionLabel;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon == null)
            // Valor fixo: um indicador animado mudaria a cada captura.
            const SizedBox.square(
              dimension: 40,
              child: CircularProgressIndicator(value: 0.65),
            )
          else
            Icon(icon, size: 48),
          const SizedBox(height: DsSpacing.lg),
          Text(title, style: text.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: DsSpacing.sm),
          Text(body, style: text.bodyMedium, textAlign: TextAlign.center),
          if (tone != DsBadgeTone.neutral) ...[
            const SizedBox(height: DsSpacing.md),
            DsBadge(label: 'Erro 503', tone: tone),
          ],
          if (label != null) ...[
            const SizedBox(height: DsSpacing.lg),
            DsButton(label: label, onPressed: () {}),
          ],
        ],
      ),
    );
  }
}
