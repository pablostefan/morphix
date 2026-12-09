import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_errors.dart';

void main() {
  group('MorphixCiCode', () {
    test('codes are unique and well formed', () {
      final codes = MorphixCiCode.values.map((c) => c.code).toList();
      expect(codes.toSet(), hasLength(codes.length));
      for (final c in MorphixCiCode.values) {
        expect(c.code, matches(RegExp(r'^MX-\d{3}$')));
        expect(c.title, isNotEmpty);
        expect(c.fix, isNotEmpty);
      }
    });

    test('maps names to codes', () {
      expect(MorphixCiCode.figmaAccess.code, 'MX-601');
      expect(MorphixCiCode.figmaRateLimited.code, 'MX-602');
      expect(MorphixCiCode.figmaNodeNotFound.code, 'MX-603');
      expect(MorphixCiCode.figmaDivergence.code, 'MX-604');
      expect(MorphixCiCode.aiKeyMissing.code, 'MX-701');
      expect(MorphixCiCode.aiProviderFailed.code, 'MX-702');
      expect(MorphixCiCode.aiOutputInvalid.code, 'MX-703');
      expect(MorphixCiCode.graphFailed.code, 'MX-801');
      expect(MorphixCiCode.graphBaseUnavailable.code, 'MX-802');
      expect(MorphixCiCode.affectedScopeFallback.code, 'MX-803');
      expect(MorphixCiCode.pruneFailed.code, 'MX-305');
      expect(MorphixCiCode.siteSizeWarning.code, 'MX-306');
      expect(MorphixCiCode.fuzzFailed.code, 'MX-251');
      expect(MorphixCiCode.fuzzFindings.code, 'MX-252');
      expect(MorphixCiCode.fuzzTruncated.code, 'MX-253');
      expect(MorphixCiCode.a11yFailed.code, 'MX-901');
      expect(MorphixCiCode.a11yFindings.code, 'MX-902');
      expect(MorphixCiCode.a11yBaseUnavailable.code, 'MX-903');
    });

    test('error message starts with the code', () {
      final error = MorphixCiError.of(MorphixCiCode.graphFailed, detail: 'x');
      expect(error.message, startsWith('MX-801:'));
    });
  });
}
