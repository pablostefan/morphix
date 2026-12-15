import 'dart:convert';
import 'dart:io';

String clean(Object? value) => value is String ? value.trim() : '';

Map metadata(String name) {
  try {
    final data = jsonDecode(File('.dart_tool/$name.json').readAsStringSync());
    if (data is Map) return data;
  } on IOException {
    // Metadata is optional.
  } on FormatException {
    // Incomplete resolution must not block support.
  }
  return const {};
}

String figmaLink(String value) {
  final uri = Uri.tryParse(value);
  if (uri == null ||
      uri.scheme != 'https' ||
      !const {'figma.com', 'www.figma.com'}.contains(uri.host) ||
      uri.userInfo.isNotEmpty ||
      uri.port != 443 ||
      !RegExp(r'^/(design|file|proto|board|slides)/[a-zA-Z0-9]+(/|$)')
          .hasMatch(uri.path)) {
    return '';
  }
  String? node;
  try {
    node = uri.queryParameters['node-id'];
  } on FormatException {
    return '';
  }
  if (node != null && !RegExp(r'^[0-9]+[:-][0-9]+$').hasMatch(node)) {
    return '';
  }
  return Uri(
    scheme: 'https',
    host: uri.host,
    path: uri.path,
    queryParameters: node == null ? null : {'node-id': node},
  ).toString();
}

Map<String, Object> draft(Map input) {
  final fields = {
    'component': 'Componente ou tela',
    'problem': 'O que aconteceu',
    'expected': 'Resultado esperado',
    'steps': 'Como reproduzir',
    'platform': 'Plataforma afetada',
    'evidence': 'Evidência',
    'code': 'Trecho de código',
  };
  final missing = [
    for (final key in ['component', 'problem', 'expected', 'steps'])
      if (clean(input[key]).isEmpty &&
          !(key == 'steps' && input['reproducible'] == false))
        key,
  ];
  final warnings = <String>[];
  final body = StringBuffer('Solicitação de suporte · aguardando triagem\n');
  void section(String label, String value) {
    if (value.isEmpty) return;
    // Indented blocks keep pasted Markdown, HTML and mentions literal.
    body.writeln('\n### $label\n');
    for (final line in const LineSplitter().convert(value)) {
      body.writeln('    $line');
    }
  }

  for (final entry in fields.entries) {
    final value = clean(input[entry.key]);
    if (entry.key == 'steps' &&
        value.isEmpty &&
        input['reproducible'] == false) {
      section(entry.value, 'Sem reprodução consistente.');
    } else {
      section(entry.value, value);
    }
  }
  final figma = clean(input['figma']);
  if (figma.isNotEmpty) {
    final link = figmaLink(figma);
    if (link.isEmpty) {
      warnings.add('Link do Figma inválido ou não reconhecido. Foi omitido.');
    } else {
      body.writeln('\n[Referência no Figma](<$link>)');
    }
  }

  final config = metadata('package_config');
  final versions = <String>[];
  void version(String label, Object? value) {
    final number = clean(value);
    if (RegExp(r'^[0-9][0-9a-zA-Z.+-]*$').hasMatch(number)) {
      versions.add('$label $number');
    }
  }

  version('Flutter', config['flutterVersion']);
  version('Dart', config['generatorVersion']);
  final package = clean(input['dsPackage']);
  if (RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(package)) {
    final packages = metadata('package_graph')['packages'];
    if (packages is List) {
      for (final item in packages.whereType<Map>()) {
        if (item['name'] == package) {
          version(package, item['version']);
          break;
        }
      }
    }
  }
  section('Versões da resolução local', versions.join('\n'));
  final component = clean(input['component']).replaceAll(RegExp(r'\s+'), ' ');
  final problem = clean(input['problem']).replaceAll(RegExp(r'\s+'), ' ');
  final title = '[Suporte] $component — $problem';
  return {
    'title': String.fromCharCodes(title.runes.take(140)),
    'body': body.toString().trimRight(),
    'ready': missing.isEmpty,
    'missing': missing,
    'warnings': warnings,
  };
}

Future<void> main() async {
  try {
    final input = jsonDecode(await stdin.transform(utf8.decoder).join());
    if (input is! Map) throw const FormatException();
    stdout.writeln(jsonEncode(draft(input)));
  } on FormatException {
    stderr.writeln('Forneça um objeto JSON válido pela entrada padrão.');
    exitCode = 64;
  }
}
