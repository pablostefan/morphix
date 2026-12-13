import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_diff.dart';

void main() {
  const component = <String, Object?>{
    'id': 'new_widget',
    'previewFiles': ['lib/new_widget.dart'],
  };

  test('an available empty Base marks every Head component as added', () {
    final changes = detectChangedComponents(
      head: [component],
      base: const [],
      changedFiles: const [],
      baseAvailable: true,
    );

    expect(changes, {'new_widget': ComponentChange.added});
  });

  test('an unavailable Base does not classify components as added', () {
    final changes = detectChangedComponents(
      head: [component],
      base: const [],
      changedFiles: const [],
      baseAvailable: false,
    );

    expect(changes, isEmpty);
  });
}
