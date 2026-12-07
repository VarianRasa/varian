import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/notes/domain/note_fuzzy_match.dart';

void main() {
  group('fuzzyMatchScore', () {
    test('empty query matches everything with score 0', () {
      expect(fuzzyMatchScore('', 'anything'), 0);
      expect(fuzzyMatchScore('   ', 'anything'), 0);
    });

    test('subsequence query matches', () {
      expect(fuzzyMatchScore('tgl', 'Toggle left sidebar'), isNotNull);
      // n…w…k: subsequence across the space in "new week".
      expect(fuzzyMatchScore('nwk', 'New week'), isNotNull);
      expect(fuzzyMatchScore('nw', 'New week'), isNotNull);
    });

    test('non-subsequence returns null', () {
      expect(fuzzyMatchScore('xyz', 'Toggle'), isNull);
      expect(fuzzyMatchScore('abc', ''), isNull);
    });

    test('word boundary beats mid-word', () {
      final boundary = fuzzyMatchScore('fl', 'File explorer')!;
      final midword = fuzzyMatchScore('fl', 'xfilex')!;
      expect(boundary, greaterThan(midword));
    });

    test('shorter target beats longer for same query', () {
      final short = fuzzyMatchScore('note', 'Note')!;
      final long = fuzzyMatchScore('note', 'Notes and things about notes')!;
      expect(short, greaterThan(long));
    });
  });

  group('fuzzyTermsScore', () {
    test('every term must match', () {
      expect(fuzzyTermsScore('open graph', 'Open Knowledge Graph'), isNotNull);
      expect(fuzzyTermsScore('open xyz', 'Open Knowledge Graph'), isNull);
    });

    test('empty query scores 0', () {
      expect(fuzzyTermsScore('', 'anything'), 0);
    });
  });
}
