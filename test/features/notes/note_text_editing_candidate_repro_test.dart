import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/notes/domain/note_text_editing.dart';

void main() {
  test('replaceAllTextMatches skips overlapping candidate ranges', () {
    const text = 'aaa';
    final matches = findTextMatches(text, 'aa');
    expect(matches, [(start: 0, end: 2), (start: 1, end: 3)]);
    expect(replaceAllTextMatches(text, matches, 'x').text, 'xa');
  });
}
