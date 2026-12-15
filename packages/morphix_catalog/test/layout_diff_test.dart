import 'package:morphix_catalog/layout_diff.dart';
import 'package:test/test.dart';

LayoutNode n(
  String label, {
  double l = 0,
  double t = 0,
  double w = 100,
  double h = 40,
  String value = '',
  Set<String> flags = const {},
}) =>
    LayoutNode(
      label: label,
      value: value,
      flags: flags,
      left: l,
      top: t,
      width: w,
      height: h,
    );

void main() {
  test('parses a node of a11y.json', () {
    final node = LayoutNode.fromJson({
      'label': ' Confirmar ',
      'value': '',
      'flags': ['button', 'disabled'],
      'rect': [16, 24.5, 120, 48],
    });
    expect(node.label, 'Confirmar');
    expect(node.flags, {'button', 'disabled'});
    expect([node.left, node.top, node.width, node.height], [16, 24.5, 120, 48]);
  });

  test('same layout has no differences', () {
    final d = diffLayout([n('A'), n('B', t: 40)], [n('A'), n('B', t: 40)]);
    expect(d.isEmpty, isTrue);
    expect(describeLayoutDiff(d), isEmpty);
  });

  test('sub-pixel noise is ignored', () {
    final d = diffLayout([n('A', h: 40)], [n('A', h: 40.3, t: 0.2)]);
    expect(d.isEmpty, isTrue);
  });

  test('resize, and a text that wrapped into more lines', () {
    final d = diffLayout(
      [
        n('Confirmar', h: 48, flags: {'button'}),
        n('Título longo', h: 20)
      ],
      [
        n('Confirmar', h: 56, flags: {'button'}),
        n('Título longo', h: 40)
      ],
    );
    final lines = describeLayoutDiff(d);
    expect(lines, contains('"Confirmar": altura 48 → 56.'));
    expect(
      lines,
      contains(
          '"Título longo": altura 20 → 40 (provável quebra em mais linhas).'),
    );
  });

  test('elements moving together become one shift', () {
    final d = diffLayout(
      [n('Topo', h: 40), n('A', t: 50), n('B', t: 100), n('C', t: 150)],
      [n('Topo', h: 48), n('A', t: 58), n('B', t: 108), n('C', t: 158)],
    );
    expect(d.shifts, hasLength(1));
    expect(d.shifts.single.dy, 8);
    final lines = describeLayoutDiff(d);
    expect(lines.first, '"Topo": altura 40 → 48.');
    expect(lines[1], startsWith('3 elementos moveram 8 px para baixo juntos'));
  });

  test('one element moving alone is described alone', () {
    final d = diffLayout([n('A', l: 0)], [n('A', l: 12)]);
    expect(describeLayoutDiff(d), ['"A" moveu 12 px para a direita.']);
  });

  test('added, removed, value and state changes', () {
    final d = diffLayout(
      [
        n('Salvar', flags: {'button'}),
        n('Quantidade', value: '1'),
        n('Antigo'),
      ],
      [
        n('Salvar', flags: {'button', 'disabled'}),
        n('Quantidade', value: '2'),
        n('Novo', w: 80, h: 20),
      ],
    );
    final lines = describeLayoutDiff(d);
    expect(lines, contains('"Salvar": agora desabilitado.'));
    expect(lines, contains('"Quantidade": valor "1" → "2".'));
    expect(lines, contains('Novo elemento "Novo" (80×20).'));
    expect(lines, contains('Elemento "Antigo" removido.'));
  });

  test('duplicated labels match by occurrence', () {
    final d = diffLayout(
      [n('Item', t: 0), n('Item', t: 40)],
      [n('Item', t: 0), n('Item', t: 40, h: 60)],
    );
    expect(d.changes.single.kind, LayoutChangeKind.resized);
  });

  test('unlabeled elements are named by role', () {
    final d = diffLayout([], [
      n('', flags: {'button'})
    ]);
    expect(describeLayoutDiff(d).single, contains('"botão sem rótulo"'));
  });

  test('reading order change', () {
    final d = diffLayout(
      [n('A'), n('B', t: 40)],
      [n('B', t: 40), n('A')],
    );
    expect(d.orderChanged, isTrue);
    expect(describeLayoutDiff(d), contains('A ordem de leitura mudou.'));
  });

  test('limits the number of lines and lets the caller quote', () {
    final base = [for (var i = 0; i < 20; i++) n('E$i', t: i * 50.0)];
    final head = [for (var i = 0; i < 20; i++) n('E$i', t: i * 50.0, w: 90)];
    final lines = describeLayoutDiff(
      diffLayout(base, head),
      max: 5,
      quote: (s) => '`$s`',
    );
    expect(lines, hasLength(6));
    expect(lines.first, startsWith('`E0`'));
    expect(lines.last, '… mais 15 diferença(s) de layout.');
  });

  test('toJson is compact and stable', () {
    final d = diffLayout([n('A', h: 20)], [n('A', h: 40)]);
    expect(d.toJson(), {
      'changes': [
        {
          'kind': 'resized',
          'name': 'A',
          'before': [0, 0, 100, 20],
          'after': [0, 0, 100, 40],
          'likelyWrapped': true,
        },
      ],
      'shifts': [],
      'orderChanged': false,
    });
  });
}
