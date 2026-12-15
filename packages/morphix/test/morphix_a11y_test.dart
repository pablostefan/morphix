import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/a11y/a11y_rules.dart';
import 'package:morphix/src/a11y/a11y_runner.dart';
import 'package:morphix/src/ci/ci_errors.dart';
import 'package:morphix/src/generator/morphix_hidden_catalog.dart';

A11yNode button(
  String label, {
  double left = 0,
  double top = 0,
  double width = 120,
  double height = 48,
  Set<String> flags = const {A11yFlags.button},
}) =>
    A11yNode(
      label: label,
      flags: flags,
      actions: const {'tap'},
      left: left,
      top: top,
      width: width,
      height: height,
    );

List<String> kinds(List<A11yFinding> findings) => [
      for (final f in findings) f.kind,
    ];

const phone = A11yViewport(width: 390, height: 844);
const phoneLarge = A11yViewport(width: 390, height: 844, textScale: 2);

void main() {
  group('runA11y', () {
    late Directory catalog;

    setUp(() {
      catalog = Directory.systemTemp.createTempSync('morphix_a11y_test_');
    });

    tearDown(() => catalog.deleteSync(recursive: true));

    test('fails when the test exits unsuccessfully after writing a result',
        () async {
      await expectLater(
        runA11y(
          catalogPath: catalog.path,
          runTest: (path) async {
            final result = File('$path/$a11yResultPath')
              ..parent.createSync(recursive: true)
              ..writeAsStringSync('{"schemaVersion":1,"stories":[]}');
            expect(result.existsSync(), isTrue);
            throw MorphixCiError.of(
              MorphixCiCode.a11yFailed,
              detail: 'flutter test exited with 1',
            );
          },
        ),
        throwsA(
          isA<MorphixCiError>()
              .having((error) => error.code, 'code', MorphixCiCode.a11yFailed)
              .having(
                (error) => error.detail,
                'detail',
                'flutter test exited with 1',
              ),
        ),
      );
    });
  });

  group('checkA11y', () {
    test('a clean story has no findings', () {
      final nodes = [button('Pagar', top: 100), button('Cancelar', top: 160)];
      expect(checkA11y(nodes, viewport: phone), isEmpty);
    });

    test('an empty traversal means nothing is read', () {
      expect(kinds(checkA11y(const [], viewport: phone)), [
        A11yKinds.nothingRead,
      ]);
    });

    test('an interactive node without label or value is flagged', () {
      final findings = checkA11y([button('', top: 100)], viewport: phone);
      expect(kinds(findings), [A11yKinds.missingLabel]);
      expect(findings.single.positions, [1]);
    });

    test('a value alone counts as spoken', () {
      final node = A11yNode(
        label: '',
        value: '42',
        flags: const {A11yFlags.slider},
        actions: const {'increase'},
        width: 200,
        height: 48,
      );
      expect(checkA11y([node], viewport: phone), isEmpty);
    });

    test('an image without a label is its own finding', () {
      const image = A11yNode(
        label: '',
        flags: {A11yFlags.image},
        width: 48,
        height: 48,
      );
      expect(kinds(checkA11y([image], viewport: phone)), [
        A11yKinds.imageUnlabeled,
      ]);
    });

    test('a label that repeats the role is flagged in pt and en', () {
      expect(
        kinds(checkA11y([button('Botão Pagar')], viewport: phone)),
        contains(A11yKinds.redundantRole),
      );
      expect(
        kinds(checkA11y([button('Pay button')], viewport: phone)),
        contains(A11yKinds.redundantRole),
      );
      expect(checkA11y([button('Pagamento')], viewport: phone), isEmpty);
    });

    test('a touch target below 44 points is flagged', () {
      final findings = checkA11y([
        button('Fechar', width: 30, height: 30),
      ], viewport: phone);
      expect(kinds(findings), [A11yKinds.touchTarget]);
      expect(findings.single.message, contains('30x30'));
    });

    test('the same label on two interactive elements is flagged', () {
      final findings = checkA11y([
        button('Editar', top: 100),
        button('editar', top: 160),
      ], viewport: phone);
      expect(kinds(findings), [A11yKinds.duplicateLabel]);
      expect(findings.single.positions, [1, 2]);
      expect(findings.single.message, contains('"Editar"'));
    });

    test('leaving the screen only counts with large text', () {
      final nodes = [button('Pagar', left: 350, top: 100)];
      expect(checkA11y(nodes, viewport: phone), isEmpty);
      expect(kinds(checkA11y(nodes, viewport: phoneLarge)), [
        A11yKinds.offscreen,
      ]);
    });

    test('reading order: a stop above the previous one is flagged', () {
      final findings = checkA11y([
        button('Rodapé', top: 700),
        button('Título', top: 40),
      ], viewport: phone);
      expect(kinds(findings), [A11yKinds.readingOrder]);
      expect(findings.single.positions, [2]);
    });

    test(
        'reading order: left to right in one row is fine, right to left is '
        'flagged unless the layout is RTL', () {
      final ltr = [
        button('A', left: 0, top: 100, width: 100),
        button('B', left: 200, top: 100, width: 100),
      ];
      final rtlOrder = ltr.reversed.toList();
      expect(checkA11y(ltr, viewport: phone), isEmpty);
      expect(kinds(checkA11y(rtlOrder, viewport: phone)), [
        A11yKinds.readingOrder,
      ]);
      const rtl = A11yViewport(width: 390, height: 844, rtl: true);
      expect(checkA11y(rtlOrder, viewport: rtl), isEmpty);
    });
  });

  group('readingLine', () {
    test('speaks label, value, state and role, then the hint', () {
      const field = A11yNode(
        label: 'E-mail',
        value: 'a@b.c',
        hint: 'Digite seu e-mail',
        flags: {A11yFlags.textField},
      );
      expect(
        readingLine(field),
        'E-mail, a@b.c, campo de texto. Digite seu e-mail',
      );
      expect(
        readingLine(field, lang: 'en'),
        'E-mail, a@b.c, text field. Digite seu e-mail',
      );
    });

    test('adds the state before the role', () {
      const node = A11yNode(
        label: 'Ok',
        flags: {A11yFlags.button, A11yFlags.disabled, A11yFlags.selected},
      );
      expect(readingLine(node), 'Ok, selecionado, esmaecido, botão');
    });

    test('an element with nothing to say is shown, not left empty', () {
      const silent = A11yNode(label: '', actions: {'tap'});
      expect(readingLine(silent), '(sem rótulo)');
      expect(readingLine(silent, lang: 'en'), '(no label)');
    });

    test('the script is numbered in traversal order', () {
      expect(readingScript([button('A'), button('B')]), [
        '1. A, botão',
        '2. B, botão',
      ]);
    });
  });

  group('A11yResult.fromTestJson', () {
    test('applies the rules and keeps story errors out of the findings', () {
      final result = A11yResult.fromTestJson({
        'schemaVersion': 1,
        'stories': [
          {
            'component': 'ds_button',
            'story': 'primary',
            'textScale': 1.0,
            'nodes': [
              {
                'label': '',
                'flags': ['button'],
                'actions': ['tap'],
                'rect': [0, 100, 120, 48],
              },
            ],
          },
          {
            'component': 'ds_card',
            'story': 'broken',
            'textScale': 2.0,
            'error': 'Assertion failed',
            'nodes': <Object>[],
          },
        ],
      });
      expect(result.stories, hasLength(2));
      expect(kinds(result.stories.first.findings), [A11yKinds.missingLabel]);
      expect(result.stories.last.findings, isEmpty);
      expect(result.findingCount, 1);
      expect(result.countsByKind, {A11yKinds.missingLabel: 1});
      final json = result.toJson();
      expect(json['readingLocale'], 'pt-BR');
      expect(result.toJson(lang: 'en')['readingLocale'], 'en-US');
      expect((json['summary']! as Map)['findings'], 1);
    });

    test('the report names the story, the script and the finding', () {
      final result = A11yResult.fromTestJson({
        'stories': [
          {
            'component': 'ds_button',
            'story': 'primary',
            'textScale': 2.0,
            'nodes': [
              {
                'label': 'Pagar',
                'flags': ['button'],
                'actions': ['tap'],
                'rect': [0, 100, 120, 48],
              },
            ],
          },
        ],
      });
      final text = formatA11yReport(result);
      expect(text, contains('ds_button / primary · texto 2x'));
      expect(text, contains('1. Pagar, botão'));
      expect(text, contains('1 leitura(s), 0 achado(s).'));
    });
  });
}
