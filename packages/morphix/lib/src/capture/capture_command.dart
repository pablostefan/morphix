import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../ci/ci_errors.dart';
import '../ci/ci_process.dart';
import 'capture_setup.dart';
import 'flow_html.dart';
import 'flow_map.dart';

typedef _Record = Map<String, dynamic>;

Future<int> runCaptureCommand(String command, List<String> args) async {
  try {
    final capture = command == 'capture';
    final setup = capture && args.isNotEmpty && args.first == 'setup';
    if (setup) args = args.sublist(1);
    final options = <String, String>{};
    final allowed = {
      '--dir',
      if (!setup) ...['--flow', '--brand'],
      if (!setup && capture) ...['--step', '--profile'],
      if (!capture) '--from',
    };
    for (var i = 0; i < args.length; i += 2) {
      if (!allowed.contains(args[i]) ||
          options.containsKey(args[i]) ||
          i + 1 == args.length ||
          args[i + 1].startsWith('--')) {
        throw const FormatException(
            'Argumentos inválidos. Consulte morphix --help.');
      }
      options[args[i]] = args[i + 1];
    }
    final root = Directory(options['--dir'] ?? Directory.current.path).absolute;
    if (setup) {
      final config = loadCaptureFactories(root);
      if (config == null) {
        throw const FormatException(
            'Configure capture.factories em morphix.yaml.');
      }
      await setupCaptureFactories(root, config);
      stdout.writeln(
          'Fábricas geradas em .dart_tool/morphix/capture/factories.g.dart.');
      return 0;
    }
    final brand = options['--brand'];
    if (brand != null) {
      _code(brand);
      if (!capture && !options.containsKey('--from')) {
        throw const FormatException(
            'Use --brand com --from para conferir a origem.');
      }
    }
    final flows = loadFlowMaps(root);
    final flow = flows[options['--flow']];
    if (flow == null) {
      throw const FormatException('Fluxo ausente ou desconhecido em flows/.');
    }
    final configuredBrands = loadCaptureBrandConfig(root);
    if (brand != null &&
        configuredBrands.isNotEmpty &&
        !configuredBrands.containsKey(brand)) {
      throw const FormatException('Marca ausente em capture.brands.');
    }
    final variants = loadCaptureVariants(root);
    final defaults = flow.steps.values.map((s) => s.screen).toSet();
    variants.removeWhere((screen, _) => !defaults.contains(screen));
    Iterable<String> expand(String screen) =>
        [screen, ...?variants[screen]?.keys];
    final allScreens = defaults.expand(expand).toSet();
    final step = options['--step'];
    if (step != null && !flow.steps.containsKey(step)) {
      throw const FormatException('Etapa desconhecida.');
    }
    final profile = options['--profile'];
    if (capture &&
        (profile == null || !RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(profile))) {
      throw const FormatException('Informe --profile <id>.');
    }
    if (capture) {
      final config = loadCaptureFactories(root);
      if (config != null) await setupCaptureFactories(root, config);
    }
    final screens =
        (step == null ? allScreens : expand(flow.steps[step]!.screen)).toList();
    final base = Directory('${root.path}/.morphix/captures')
      ..createSync(recursive: true);
    final out = base.createTempSync('${flow.id}-');
    final timer = Stopwatch()..start();
    final records = <String, _Record>{};
    final from = options['--from'];
    if (capture) {
      await _capture(
          root, out, profile!, screens, records, brand, configuredBrands);
    } else if (from != null) {
      _reuse(Directory(from), out, screens, records, brand, configuredBrands);
    }

    final identities = records.values
        .where((r) => r['status'] == 'captured')
        .map((r) => (r['brand'], r['resourceId']))
        .toSet();
    if (identities.length > 1) {
      throw const FormatException(
          'Marcas ou recursos diferentes na mesma execução.');
    }
    final count = records.values.where((r) => r['status'] == 'captured').length;
    final complete = count == allScreens.length;
    final index = {
      ...flow.toJson(),
      'mode': command,
      if (brand != null) 'requestedBrand': brand,
      if (identities.isNotEmpty && identities.single.$1 != null) ...{
        'brand': identities.single.$1,
        'resourceId': identities.single.$2,
      },
      'complete': complete,
      'elapsedMs': timer.elapsedMilliseconds,
      'captures': records,
      if (variants.isNotEmpty) 'variants': variants,
    };
    File('${out.path}/index.html')
        .writeAsStringSync(renderFlowHtml(flow, records, variants: variants));
    File('${out.path}/index.json')
        .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(index));
    for (final id in flow.order) {
      for (final screen in expand(flow.steps[id]!.screen)) {
        final item = records[screen];
        if (item != null && item['status'] != 'captured') {
          final hint = switch (item['reason']) {
            'prepare' => 'Confira os registros e o prazo de inicialização.',
            'state' => 'Confira a rota e o estado de negócio esperado.',
            'unstable' => 'Confira animações e o instante de captura.',
            'visibility' =>
              'Confira os marcadores, a área segura e as sobreposições.',
            'unregistered' => 'Registre o ID da tela na fixture.',
            'resources' => 'Confira fontes e recursos locais.',
            'brand' =>
              'Confira a marca registrada, os serviços e o tema aplicado.',
            'profile' => 'Confira o perfil declarado e o tema renderizado.',
            'runner' =>
              'Execute flutter test test/morphix_capture_test.dart no pacote.',
            _ => 'Revise a fixture e o descarte da sessão.',
          };
          stderr.writeln(
              '${flow.id}/$id · $screen · ${item['status']} · ${item['reason']} · $hint');
        }
      }
    }
    stdout.writeln('$count/${screens.length} imagens · ${out.path}/index.html');
    return capture && count != screens.length ? 1 : 0;
  } on FormatException catch (error) {
    stderr.writeln('Morphix $command · ${error.message}');
    return 64;
  } on MorphixCiError catch (error) {
    stderr.writeln(
        'Morphix $command · falha ao preparar as fábricas. ${error.detail}');
    return 1;
  } on FileSystemException {
    stderr.writeln(
        'Morphix $command · verifique os arquivos de entrada e saída.');
    return 1;
  }
}

Future<bool> _flutter(Directory root, File request) async {
  try {
    final process = await Process.start(
        'flutter',
        [
          'test',
          '--no-pub',
          '--reporter',
          'expanded',
          'test/morphix_capture_test.dart'
        ],
        workingDirectory: root.path,
        runInShell: Platform.isWindows,
        includeParentEnvironment: false,
        environment: {
          for (final key in [
            'PATH',
            'HOME',
            'USERPROFILE',
            'SYSTEMROOT',
            'TEMP',
            'TMP',
            'TMPDIR',
            'PUB_CACHE',
            'FLUTTER_ROOT',
            'LANG'
          ])
            if (Platform.environment[key] != null)
              key: Platform.environment[key]!,
          'FLUTTER_SUPPRESS_ANALYTICS': 'true',
          'DART_SUPPRESS_ANALYTICS': 'true',
          'MORPHIX_CAPTURE_REQUEST': request.path,
        });
    // Test output may contain fixture values. Only export structured results.
    process.stdout.drain<void>();
    process.stderr.drain<void>();
    return await process.exitCode.timeout(const Duration(minutes: 3),
            onTimeout: () {
          process.kill(ProcessSignal.sigkill);
          return -1;
        }) ==
        0;
  } on ProcessException {
    return false;
  }
}

Future<void> _capture(
    Directory root,
    Directory out,
    String profile,
    List<String> screens,
    Map<String, _Record> records,
    String? brand,
    Map<String, String> configuredBrands) async {
  final run = out.uri.pathSegments.where((s) => s.isNotEmpty).last;
  final commit =
      runCapture('git', ['rev-parse', 'HEAD'], workingDirectory: root.path);
  final dirty = runCapture('git', ['status', '--porcelain'],
          workingDirectory: root.path) !=
      '';
  final version = runCapture('flutter', ['--version', '--machine'],
      workingDirectory: root.path);
  final sdk = version == null ? null : jsonDecode(version) as Map;
  final temp = Directory.systemTemp.createTempSync('morphix-capture-');
  try {
    final request = File('${temp.path}/request.json')
      ..writeAsStringSync(jsonEncode({
        'run': run,
        'profile': profile,
        'screens': screens,
        if (brand != null) 'brand': brand,
        if (brand != null && configuredBrands.containsKey(brand))
          'resourceId': configuredBrands[brand],
      }));
    final ok = await _flutter(root, request);
    for (final (i, screen) in screens.indexed) {
      final prefix = '${temp.path}/$i';
      final record = <String, dynamic>{
        'run': run,
        'screen': screen,
        'profile': profile,
        'commit': commit ?? 'unknown',
        'dirty': dirty,
        'origin': 'flutter_test',
        'engine': sdk?['engineRevision'] ?? 'unknown',
        'flutter': sdk?['frameworkVersion'] ?? 'unknown',
        'simulation': false,
        'status': 'failed',
        'reason': 'runner',
      };
      records[screen] = record;
      final file = File('$prefix.json');
      if (!file.existsSync()) continue;
      try {
        final data = jsonDecode(file.readAsStringSync());
        if (data is! _Record ||
            data['run'] != run ||
            data['screen'] != screen) {
          throw const FormatException('identity');
        }
        if (data['status'] != 'captured') {
          if (!{'failed', 'blocked', 'unsupported'}.contains(data['status'])) {
            throw const FormatException('status');
          }
          record['status'] = data['status'];
          record['reason'] = _code(data['reason']);
          continue;
        }
        if (!ok) continue;
        if (data['profile'] != profile) throw const FormatException('profile');
        if (brand != null &&
            (data['brand'] != brand ||
                (configuredBrands.containsKey(brand) &&
                    data['resourceId'] != configuredBrands[brand]))) {
          record['reason'] = 'brand';
          continue;
        }
        record.addAll(_metadata(data));
        _copyPng(File('$prefix.png'), out, record);
        record.remove('reason');
        record['status'] = 'captured';
      } on FormatException {
        record['reason'] = 'invalid-result';
      } on FileSystemException {
        record['reason'] = 'missing-image';
      }
    }
  } finally {
    temp.deleteSync(recursive: true);
  }
}

String _version(Object? value) {
  if (value is String && RegExp(r'^[0-9A-Za-z.+-]{1,80}$').hasMatch(value)) {
    return value;
  }
  throw const FormatException('Versão inválida.');
}

String _code(Object? value) {
  if (value is! String || !RegExp(r'^[a-zA-Z0-9_-]{1,100}$').hasMatch(value)) {
    throw const FormatException('Identificador inválido na captura.');
  }
  return value;
}

_Record _metadata(_Record data) {
  if (data['width'] is! int ||
      data['height'] is! int ||
      data['simulation'] is! bool ||
      data['elapsedMs'] is! int ||
      data['peakRss'] is! int ||
      data['dpr'] != 1 ||
      data['textScale'] != 1 ||
      data['safeArea'] is! List ||
      data['safeArea'].length != 4 ||
      !(data['safeArea'] as List).every((v) => v is num && v >= 0)) {
    throw const FormatException('Perfil de captura inválido.');
  }
  return {
    ...captureMotion(data),
    if (data.containsKey('brand') || data.containsKey('resourceId')) ...{
      'brand': _code(data['brand']),
      'resourceId': _code(data['resourceId']),
    },
    for (final key in ['scenario', 'profile', 'locale', 'theme', 'font'])
      key: _code(data[key]),
    for (final key in [
      'width',
      'height',
      'dpr',
      'textScale',
      'safeArea',
      'simulation',
      'elapsedMs',
      'peakRss'
    ])
      key: data[key],
  };
}

void _copyPng(File file, Directory out, _Record record) {
  if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
      FileSystemEntityType.file) {
    throw const FormatException('PNG ausente.');
  }
  final bytes = file.readAsBytesSync();
  final header = ByteData.sublistView(bytes);
  if (bytes.length < 45 ||
      header.getUint32(0) != 0x89504e47 ||
      header.getUint32(4) != 0x0d0a1a0a ||
      header.getUint32(12) != 0x49484452 ||
      header.getUint32(16) != record['width'] ||
      header.getUint32(20) != record['height'] ||
      header.getUint32(bytes.length - 8) != 0x49454e44) {
    throw const FormatException(
        'PNG inválido ou resolução diferente do perfil.');
  }
  final hash = sha256.convert(bytes).toString();
  if (record['sha256'] != null && hash != record['sha256']) {
    throw const FormatException('Imagem alterada desde a captura.');
  }
  final path = 'images/$hash.png';
  File('${out.path}/$path')
    ..createSync(recursive: true)
    ..writeAsBytesSync(bytes);
  record.addAll({'sha256': hash, 'file': path, 'bytes': bytes.length});
}

// A map may quote a previous run. Keep its provenance and never label it as a
// capture from the current checkout.
void _reuse(
    Directory source,
    Directory out,
    List<String> screens,
    Map<String, _Record> records,
    String? brand,
    Map<String, String> configuredBrands) {
  final index =
      jsonDecode(File('${source.path}/index.json').readAsStringSync());
  if (index is! _Record ||
      index['schemaVersion'] != 1 ||
      index['mode'] != 'capture' ||
      index['captures'] is! _Record) {
    throw const FormatException('Informe uma execução de captura válida.');
  }
  const mismatch =
      FormatException('Marca ou recurso incompatível com a captura de origem.');
  if ((brand != null && index['brand'] != brand) ||
      (brand != null &&
          configuredBrands.containsKey(brand) &&
          index['resourceId'] != configuredBrands[brand]) ||
      (index.containsKey('requestedBrand') &&
          index['requestedBrand'] != index['brand'])) {
    throw mismatch;
  }
  for (final screen in screens) {
    final data = index['captures'][screen];
    if (data == null) continue;
    if (data is! _Record ||
        data['screen'] != screen ||
        data['origin'] != 'flutter_test') {
      throw const FormatException('Referência de captura inválida.');
    }
    if (data['status'] != 'captured') continue;
    if (data['brand'] != index['brand'] ||
        data['resourceId'] != index['resourceId']) {
      throw mismatch;
    }
    final hash = _code(data['sha256']);
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(hash) ||
        data['file'] != 'images/$hash.png' ||
        FileSystemEntity.typeSync('${source.path}/images',
                followLinks: false) !=
            FileSystemEntityType.directory) {
      throw const FormatException('Caminho de imagem inválido.');
    }
    final record = records[screen] = {
      ..._metadata(data),
      'engine': _code(data['engine']),
      'flutter': _version(data['flutter']),
      'run': _code(data['run']),
      'screen': screen,
      'commit': _code(data['commit']),
      'dirty': data['dirty'] != false,
      'origin': 'flutter_test',
      'status': 'captured',
      'sha256': hash,
    };
    _copyPng(File('${source.path}/images/$hash.png'), out, record);
  }
}
