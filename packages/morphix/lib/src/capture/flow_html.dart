import 'dart:convert';
import 'flow_map.dart';

/// Renders an offline illustration; links do not execute the app.
String renderFlowHtml(FlowMap flow, Map<String, Map<String, dynamic>> captures,
    {Map<String, Map<String, String>> variants = const {}}) {
  String esc(Object? value) => const HtmlEscape().convert('$value');
  const statuses = {
    'captured': 'Capturada',
    'pending': 'Pendente',
    'unsupported': 'Indisponível',
    'blocked': 'Bloqueada',
    'failed': 'Falhou',
  };
  final cards = StringBuffer();
  final styles = <String>{};
  for (var i = 0; i < flow.order.length; i++) {
    final id = flow.order[i];
    final step = flow.steps[id]!;
    final alternatives = variants[step.screen] ?? const <String, String>{};
    final screens = [step.screen, ...alternatives.keys];
    final labels = ['Padrão', ...alternatives.values];
    final ids = [
      id,
      for (var j = 1; j < screens.length; j++)
        'morphix:variant:$id:${screens[j]}'
    ];
    cards.write('<article id="${esc(id)}" class="card" tabindex="-1">');
    if (alternatives.isNotEmpty) {
      cards.write(
          '<nav class="variants" aria-label="Estados de ${esc(step.title)}">');
      for (var j = 0; j < screens.length; j++) {
        final selector = j == 0
            ? ':not(:has(.variant:target))'
            : ':has(> .variant:nth-of-type(${j + 1}):target)';
        styles.add(
            '.card$selector > .variants a:nth-child(${j + 1}){background:#075e53;color:white}');
        cards.write('<a href="#${esc(ids[j])}">${esc(labels[j])}</a>');
      }
      cards.write('</nav>');
    }
    for (var j = 0; j < screens.length; j++) {
      final screen = screens[j];
      final capture = captures[screen];
      var status = 'pending';
      String? file;
      if (capture != null) {
        final value = capture['status'];
        if (value is! String ||
            (!statuses.containsKey(value) || value == 'pending') ||
            capture['commit'] is! String ||
            capture['profile'] is! String ||
            capture['origin'] is! String ||
            capture['simulation'] is! bool) {
          throw FormatException('Invalid capture for $screen');
        }
        captureMotion(capture);
        status = value;
        if (status == 'captured') {
          final path = capture['file'];
          if (path is! String ||
              !RegExp(r'^images/[a-f0-9]{64}\.png$').hasMatch(path)) {
            throw FormatException('Invalid image path for $screen');
          }
          file = path;
        }
      }
      cards.write(
          '<section${j == 0 ? '' : ' id="${esc(ids[j])}"'} class="variant${j == 0 ? ' default' : ''}" aria-label="${esc(step.title)} · ${esc(labels[j])}"><div class="visual">');
      if (file != null) {
        cards.write(
            '<a class="preview" href="${esc(file)}" aria-label="Ampliar captura de ${esc(step.title)} · ${esc(labels[j])}"><img src="${esc(file)}" alt="Captura de ${esc(step.title)} · ${esc(labels[j])}"></a>');
      } else {
        cards.write(
            '<div class="placeholder"><span aria-hidden="true">◇</span><p>${esc(screen)}</p></div>');
      }
      cards.write(
          '</div><div class="content"><div class="eyebrow">${i + 1} / ${flow.order.length} <span class="status ${esc(status)}">${statuses[status]}</span></div><h2>${esc(step.title)}</h2>${alternatives.isNotEmpty ? '<p>Estado: ${esc(labels[j])}</p>' : ''}<p class="screen">${esc(screen)}</p>');
      if (capture == null) {
        cards.write('<p>Captura ainda não gerada.</p>');
      } else {
        if (status != 'captured') {
          cards.write(
              '<p>Motivo: ${esc(capture['reason'] ?? 'não informado')}</p>');
        }
        cards.write('<details><summary>Dados da captura</summary><dl>'
            '<dt>Commit</dt><dd>${esc(capture['commit'])}${capture['dirty'] == true ? ' (com alterações locais)' : ''}</dd>'
            '<dt>Perfil</dt><dd>${esc(capture['profile'])}</dd>'
            '<dt>Origem</dt><dd>${esc(capture['origin'])}</dd>');
        if (capture['brand'] != null) {
          cards.write('<dt>Marca</dt><dd>${esc(capture['brand'])}</dd>'
              '<dt>Recursos</dt><dd>${esc(capture['resourceId'])}</dd>');
        }
        if (capture['sampleAfterMs'] != null) {
          cards.write(
              '<dt>Instante</dt><dd>${esc(capture['sampleAfterMs'])} ms após aparecer</dd>');
        } else if (capture['motion'] == 'settled') {
          cards.write('<dt>Movimento</dt><dd>Transição concluída</dd>');
        }
        cards.write('</dl></details>');
        if (capture['simulation'] == true) cards.write('<p>Simulação</p>');
      }
      if (j == 0) {
        if (step.end) {
          cards.write('<p class="end">Fim do caminho</p>');
        } else {
          cards.write('<nav aria-label="Ações de ${esc(step.title)}"><ul>');
          for (final action in step.actions.values) {
            cards.write(
                '<li><a href="#${esc(action.to)}">${esc(action.label)} <span aria-hidden="true">→</span><span class="destination">${esc(flow.steps[action.to]!.title)}</span></a></li>');
          }
          cards.write('</ul></nav>');
        }
      }
      cards.write('</div></section>');
    }
    cards.write('</article>');
  }
  return '''<!doctype html>
<html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src 'self'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'"><title>${esc(flow.title)} · Mapa de fluxo</title><style>
:root{font-family:system-ui,sans-serif;color:#182635;background:#f3f6f6;line-height:1.5}*{box-sizing:border-box}body{margin:0}
header,main{max-width:1200px;margin:auto;padding:2rem}
header{padding-bottom:1rem}
.brand,.eyebrow{font-size:.8rem;font-weight:700;letter-spacing:.08em;text-transform:uppercase;color:#42635e}
h1{font-size:clamp(2rem,5vw,3.5rem);line-height:1.1;margin:.7rem 0}
header p{max-width:65ch;color:#405654}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,300px),1fr));gap:1.25rem}
.card{background:white;border:1px solid #d6e1df;border-radius:16px;overflow:hidden;scroll-margin:1rem}
.card:target,.card:has(.variant:target){outline:4px solid #087c6d;outline-offset:3px}
${styles.join()}
.variant{display:none;scroll-margin-top:6rem}.variant.default{display:block}.card:has(.variant:target) .variant.default{display:none}.variant:target{display:block}
.variants{display:flex;flex-wrap:wrap;gap:.4rem;padding:1rem 1rem 0}.variants a{padding:.35rem .6rem;font-size:.85rem}
.visual{background:#e7efed;min-height:220px;display:grid;place-items:center;padding:1rem}summary{cursor:pointer;font-size:.85rem;color:#42635e}
.preview{padding:0;border:0;cursor:zoom-in}
.visual img{display:block;max-width:100%;max-height:420px;object-fit:contain}
.placeholder{text-align:center;color:#526b67;overflow-wrap:anywhere}
.placeholder span{font-size:3rem}
.content{padding:1.2rem}
.eyebrow{display:flex;justify-content:space-between;align-items:center}
.status{border-radius:99px;background:#e7efed;padding:.2rem .6rem;letter-spacing:0}
.status.failed,.status.blocked{background:#fff0e9;color:#873a1a}
h2{margin:.65rem 0 .2rem}
.screen{font-size:.85rem;color:#526b67;overflow-wrap:anywhere}dl{display:grid;grid-template-columns:auto 1fr;gap:.2rem .7rem;font-size:.8rem}dt{font-weight:700}dd{margin:0;overflow-wrap:anywhere}ul{list-style:none;padding:0;margin:1rem 0 0}li+li{margin-top:.5rem}a{display:block;padding:.65rem .8rem;border:1px solid #bed1cd;border-radius:8px;color:#075e53;text-decoration:none;font-weight:650}a:hover,a:focus-visible{background:#e7f5f1;outline:2px solid #087c6d}
.destination{display:block;font-size:.75rem;font-weight:400;color:#526b67}
.end{font-weight:700;color:#42635e}</style></head>
<body><header><div class="brand">Morphix / Mapa de fluxo</div><h1>${esc(flow.title)}</h1><p>As ações percorrem o mapa salvo. Elas não executam nem validam a navegação no aplicativo. Selecione uma imagem para ampliá-la.</p></header><main><div class="grid">$cards</div></main></body></html>''';
}

/// Legacy captures carry neither field.
Map<String, dynamic> captureMotion(Map<String, dynamic> data) {
  if (!data.containsKey('motion') && !data.containsKey('sampleAfterMs')) {
    return {};
  }
  final delay = data['sampleAfterMs'];
  if (data['motion'] == 'settled' && !data.containsKey('sampleAfterMs')) {
    return {'motion': 'settled'};
  }
  if (data['motion'] == 'sampled' &&
      delay is int &&
      delay >= 0 &&
      delay <= 5000) {
    return {'motion': 'sampled', 'sampleAfterMs': delay};
  }
  throw const FormatException('Movimento ou instante de captura inválido.');
}
