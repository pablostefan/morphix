import 'sanitize.dart';

/// A prioritized suggestion derived only from published Impact Center data.
class TestPlanRecommendation {
  const TestPlanRecommendation({
    required this.id,
    required this.priority,
    required this.title,
    required this.action,
    required this.risk,
    this.via = const [],
    this.chain = const [],
    this.historyScenarios = const [],
  });

  final String id;
  final String priority;
  final String title;
  final String action;
  final String risk;
  final List<String> via;
  final List<String> chain;
  final List<String> historyScenarios;
}

/// Pure recommendation builder for a PR detail or a cut diff.
///
/// Inputs are untrusted published JSON. Unsupported shapes are ignored, while
/// every rendered value is escaped as inline Markdown.
List<TestPlanRecommendation> buildTestPlan(
  Map<String, Object?> data, {
  Map<String, Object?>? support,
}) {
  final history = <String, Set<String>>{};
  if (support?['schemaVersion'] == 1 && support?['issues'] is List) {
    for (final value in support!['issues'] as List) {
      if (value is! Map) continue;
      final issue = _map(value);
      final componentId = _text(issue['componentId']);
      final scenario = _text(issue['scenario']);
      if (componentId.isEmpty ||
          scenario.isEmpty ||
          issue['status'] != 'confirmed') {
        continue;
      }
      history.putIfAbsent(componentId, () => <String>{}).add(scenario);
    }
  }

  final dependencies = {
    for (final item in _objects(data['impacted'])) _text(item['id']): item,
  };
  final direct = {
    for (final item in _objects(
      data['changedComponents'] ?? data['components'],
    ))
      _text(item['id']): item,
  };
  final plan = <TestPlanRecommendation>[];
  for (final id in {...dependencies.keys, ...direct.keys}) {
    if (id.isEmpty) continue;
    final dependency = dependencies[id];
    final target = direct[id] ?? dependency!;
    final title = _text(target['title']);
    final kind = _text(target['kind']).toLowerCase();
    final change = _text(direct[id]?['change']);
    final scenarios = history[id]?.toList() ?? const <String>[];
    final uncertain = dependency?['uncertain'] == true;
    final depth = dependency?['depth'];
    final indirect = depth is num && depth > 1;
    final journey = const {'page', 'screen', 'flow'}.contains(kind);
    final high = scenarios.isNotEmpty || change == 'removed' || journey;
    final low = !direct.containsKey(id) && (uncertain || indirect);
    plan.add(
      TestPlanRecommendation(
        id: id,
        priority: high
            ? 'high'
            : low
            ? 'low'
            : 'medium',
        title: title.isEmpty ? id : title,
        action: switch (change) {
          'removed' => 'Confira a substituição nas telas que usavam o item.',
          _ when kind == 'flow' =>
            'Complete a jornada, volte uma etapa e tente novamente.',
          _ when journey =>
            'Abra a tela, execute a ação principal e confira a navegação de volta.',
          'added' =>
            'Confira o estado inicial, as interações e o nome acessível.',
          _ when direct.containsKey(id) =>
            'Compare os estados antes e depois da alteração e confira as interações.',
          _ => 'Confira o layout e as interações no contexto de uso.',
        },
        risk: switch (change) {
          _ when scenarios.isNotEmpty =>
            'Há chamados confirmados para este item.',
          'removed' => 'A remoção pode afetar referências ainda existentes.',
          _ when journey => 'A mudança pode afetar uma jornada completa.',
          'added' =>
            'Um item novo ainda não tem uma versão anterior para comparação.',
          _ when direct.containsKey(id) =>
            'A alteração direta pode afetar outros estados do componente.',
          _ when uncertain => 'O grafo indica uma possível dependência.',
          _ when indirect =>
            'O impacto pode se propagar por uma dependência indireta.',
          _ => 'O item depende diretamente de um componente alterado.',
        },
        via: _strings(dependency?['via']),
        chain: _strings(dependency?['chain']),
        historyScenarios: scenarios,
      ),
    );
  }

  final names = {
    for (final key in ['globals', 'tokens'])
      for (final item in _objects(data[key])) _text(item['name']),
  };
  for (final name in names) {
    if (name.isEmpty) continue;
    plan.add(
      TestPlanRecommendation(
        id: 'global:$name',
        priority: 'high',
        title: name,
        action:
            'Compare as telas que usam esse estilo nos temas claro e escuro.',
        risk: 'Um estilo compartilhado pode alterar vários componentes.',
      ),
    );
  }

  const rank = {'high': 0, 'medium': 1, 'low': 2};
  return plan..sort((a, b) {
    final priority = rank[a.priority]!.compareTo(rank[b.priority]!);
    return priority != 0 ? priority : a.id.compareTo(b.id);
  });
}

/// Markdown renderer for [buildTestPlan]. All external values are sanitized.
String renderTestPlan(List<TestPlanRecommendation> plan) {
  if (plan.isEmpty) {
    return '# Plano de testes\n\nNenhuma recomendação encontrada nos dados publicados.\n';
  }
  final out = StringBuffer('# Plano de testes\n');
  const labels = {'high': 'Alta', 'medium': 'Média', 'low': 'Baixa'};
  for (final item in plan) {
    out
      ..writeln(
        '\n## ${labels[item.priority]} · ${mdInline(item.title)} (${mdCode(item.id)})',
      )
      ..writeln('- Ação: ${mdInline(item.action)}')
      ..writeln('- Risco potencial: ${mdInline(item.risk)}');
    if (item.via.isNotEmpty) {
      out.writeln('- Via: ${item.via.map(mdCode).join(', ')}');
    }
    if (item.chain.isNotEmpty) {
      out.writeln('- Cadeia: ${item.chain.map(mdCode).join(' → ')}');
    }
    if (item.historyScenarios.isNotEmpty) {
      out.writeln(
        '- Cenários com chamado confirmado: ${item.historyScenarios.map((s) => mdInline(s)).join('; ')}',
      );
    }
  }
  out.writeln('\nNenhuma falha foi reproduzida por esta ferramenta.');
  return out.toString();
}

Map<String, Object?> _map(Map value) => {
  for (final entry in value.entries)
    if (entry.key is String) entry.key as String: entry.value,
};

List<Map<String, Object?>> _objects(Object? value) => [
  if (value is List)
    for (final item in value)
      if (item is Map) _map(item),
];

List<String> _strings(Object? value) => [
  if (value is List)
    for (final item in value)
      if (item is String && item.isNotEmpty) item,
];

String _text(Object? value) => value is String ? value.trim() : '';
