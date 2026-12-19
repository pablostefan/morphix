import 'dart:convert';
import 'flow_map.dart';

/// Renders an offline illustration; links do not execute the app.
String renderFlowHtml(
    FlowMap flow, Map<String, Map<String, dynamic>> captures) {
  String esc(Object? value) => const HtmlEscape().convert('$value');
  const statuses = {
    'captured': 'Capturada',
    'pending': 'Pendente',
    'unsupported': 'Indisponível',
    'blocked': 'Bloqueada',
    'failed': 'Falhou',
  };
  final cards = StringBuffer();
  for (var i = 0; i < flow.order.length; i++) {
    final id = flow.order[i];
    final step = flow.steps[id]!;
    final capture = captures[step.screen];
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
        throw FormatException('Invalid capture for ${step.screen}');
      }
      status = value;
      if (status == 'captured') {
        final path = capture['file'];
        if (path is! String ||
            !RegExp(r'^images/[a-f0-9]{64}\.png$').hasMatch(path)) {
          throw FormatException('Invalid image path for ${step.screen}');
        }
        file = path;
      }
    }
    cards.write(
        '<article id="${esc(id)}" class="card" tabindex="-1"><div class="visual">');
    if (file != null) {
      cards.write(
          '<a class="preview" href="${esc(file)}" aria-label="Ampliar captura de ${esc(step.title)}"><img src="${esc(file)}" alt="Captura de ${esc(step.title)}"></a>');
    } else {
      cards.write(
          '<div class="placeholder"><span aria-hidden="true">◇</span><p>${esc(step.screen)}</p></div>');
    }
    cards.write(
        '</div><div class="content"><div class="eyebrow">${i + 1} / ${flow.order.length} <span class="status ${esc(status)}">${statuses[status]}</span></div><h2>${esc(step.title)}</h2><p class="screen">${esc(step.screen)}</p>');
    if (capture != null) {
      cards.write('<details><summary>Dados da captura</summary><dl>'
          '<dt>Commit</dt><dd>${esc(capture['commit'])}${capture['dirty'] == true ? ' (com alterações locais)' : ''}</dd>'
          '<dt>Perfil</dt><dd>${esc(capture['profile'])}</dd>'
          '<dt>Origem</dt><dd>${esc(capture['origin'])}</dd></dl></details>');
      if (capture['simulation'] == true) cards.write('<p>Simulação</p>');
    }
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
    cards.write('</div></article>');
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
.card:target{outline:4px solid #087c6d;outline-offset:3px}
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
