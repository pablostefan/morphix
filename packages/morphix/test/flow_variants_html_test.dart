import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/capture/flow_html.dart';
import 'package:morphix/src/capture/flow_map.dart';

FlowMap flow() => parseFlowMap('''
schemaVersion: 1
id: journey
title: Journey
order: [review, done]
steps:
  review:
    title: Review
    screen: pkg/review/ready
    actions:
      continue: {label: Continue, to: done}
  done:
    title: Done
    screen: pkg/done/ready
    end: true
''');

Map<String, dynamic> capture(String hash, {Map<String, dynamic>? extra}) => {
      'status': 'captured',
      'file': 'images/${hash * 64}.png',
      'commit': 'commit',
      'profile': 'phone',
      'origin': 'flutter_test',
      'simulation': false,
      ...?extra,
    };

void main() {
  const variants = {
    'pkg/review/ready': {
      'pkg/review/loading': 'Carregando <agora>',
      'pkg/review/error': 'Erro',
    },
  };

  test('renders isolated, addressable states and their own evidence', () {
    final html = renderFlowHtml(
        flow(),
        {
          'pkg/review/ready': capture('a', extra: {'motion': 'settled'}),
          'pkg/review/loading':
              capture('b', extra: {'motion': 'sampled', 'sampleAfterMs': 400}),
        },
        variants: variants);
    expect(html, contains('href="#review"'));
    expect(html,
        contains('href="#morphix:variant:review:pkg&#47;review&#47;loading"'));
    expect(html, contains('Carregando &lt;agora&gt;'));
    expect(html, contains('400 ms após aparecer'));
    expect(html, contains('Transição concluída'));
    expect(html, contains('Captura ainda não gerada.'));
    expect(html, contains('href="#done"'));
    expect(html, isNot(contains('<script')));
    expect(html, contains('default-src \'none\''));
    final loading = html
        .split('id="morphix:variant:review:pkg&#47;review&#47;loading"')[1]
        .split('</section>')[0];
    final error = html
        .split('id="morphix:variant:review:pkg&#47;review&#47;error"')[1]
        .split('</section>')[0];
    expect(loading, contains('images&#47;${'b' * 64}.png'));
    expect(loading, isNot(contains('href="#done"')));
    expect(error, contains('Pendente'));
    expect(error, isNot(contains('<img')));
    expect(error, isNot(contains('href="#done"')));
  });

  test('escapes failure reason and rejects unsafe variant metadata', () {
    final failed =
        capture('a', extra: {'status': 'failed', 'reason': '<failed>'});
    final html = renderFlowHtml(flow(), {'pkg/review/error': failed},
        variants: variants);
    expect(html, contains('Motivo: &lt;failed&gt;'));
    for (final bad in [
      capture('a', extra: {'motion': 'sampled', 'sampleAfterMs': -1}),
      capture('a', extra: {'motion': 'sampled', 'sampleAfterMs': '400'}),
      capture('a', extra: {'motion': 'invalid'}),
      capture('a', extra: {'file': '../secret.png'}),
    ]) {
      expect(
          () => renderFlowHtml(flow(), {'pkg/review/loading': bad},
              variants: variants),
          throwsFormatException);
    }
  });
}
