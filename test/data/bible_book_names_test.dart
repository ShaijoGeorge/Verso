import 'package:flutter_test/flutter_test.dart';
import 'package:verso/data/bible_book_names.dart';
import 'package:verso/data/bible_data.dart';

void main() {
  group('BibleBookLocalization', () {
    test('provides non-empty English and Malayalam names for every book', () {
      final malayalamScript = RegExp(r'[\u0D00-\u0D7F]');

      for (final canon in CanonType.values) {
        for (final book in BibleData.getBooksForCanon(canon)) {
          final en = book.getLocalizedName('en', canon);
          final ml = book.getLocalizedName('ml', canon);

          expect(
            en.trim(),
            isNotEmpty,
            reason: 'Empty en for $canon ${book.id}',
          );
          expect(
            ml.trim(),
            isNotEmpty,
            reason: 'Empty ml for $canon ${book.id}',
          );
          expect(
            malayalamScript.hasMatch(ml),
            isTrue,
            reason:
                'Missing Malayalam translation for $canon ${book.id} (${book.name}): "$ml"',
          );
        }
      }
    });

    test('applies tradition-specific Malayalam variants across canons', () {
      final genesis = BibleData.findBookById(1)!;
      expect(genesis.getLocalizedName('ml', CanonType.catholic), 'ഉൽപത്തി');
      expect(genesis.getLocalizedName('ml', CanonType.protestant), 'ഉല്പത്തി');
      expect(genesis.getLocalizedName('ml', CanonType.orthodox), 'ഉല്പത്തി');

      final letterOfJeremiah = BibleData.findBookById(77)!;
      expect(
        letterOfJeremiah.getLocalizedName('ml', CanonType.orthodox),
        'യിരെമ്യായുടെ ലേഖനം',
      );
      expect(
        letterOfJeremiah.getLocalizedName('ml', CanonType.catholic),
        'ജറെമിയായുടെ ലേഖനം',
      );
    });

    test('matchesQuery handles empty, English, Malayalam, and alias queries',
        () {
      final genesis = BibleData.findBookById(1)!;
      final song = BibleData.findBookById(29)!;

      expect(genesis.matchesQuery('', 'en'), isTrue);
      expect(genesis.matchesQuery('  gen  ', 'en'), isTrue);
      expect(
        genesis.matchesQuery('ഉല്പത്തി', 'ml', CanonType.catholic),
        isTrue,
      );
      expect(
        genesis.matchesQuery('ഉൽപത്തി', 'ml', CanonType.protestant),
        isTrue,
      );
      expect(song.matchesQuery('Song of Songs', 'en'), isTrue);
      expect(genesis.matchesQuery('nonexistent-book-xyz', 'ml'), isFalse);
    });
  });

  group('Category and Testament localization', () {
    test('returns non-empty display names in English and Malayalam', () {
      for (final category in BookCategory.values) {
        expect(category.getLocalizedDisplayName('en').trim(), isNotEmpty);
        expect(category.getLocalizedDisplayName('ml').trim(), isNotEmpty);
      }
      for (final testament in Testament.values) {
        expect(testament.getLocalizedName('en').trim(), isNotEmpty);
        expect(testament.getLocalizedName('ml').trim(), isNotEmpty);
      }
      expect(Testament.old.getLocalizedName('en'), 'Old Testament');
      expect(Testament.newTestament.getLocalizedName('en'), 'New Testament');
    });
  });
}
