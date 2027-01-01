import 'package:flutter_test/flutter_test.dart';
import 'package:verso/data/bible_data.dart';

void main() {
  group('BibleData canon definitions', () {
    test('each canon has unique IDs, non-empty names, and positive chapters',
        () {
      for (final canon in CanonType.values) {
        final books = BibleData.getBooksForCanon(canon);
        final ids = books.map((b) => b.id).toSet();

        expect(books, isNotEmpty);
        expect(ids.length, books.length, reason: 'Duplicate IDs in $canon');
        expect(BibleData.getBookCountForCanon(canon), books.length);
        expect(
          BibleData.getChapterCountForCanon(canon),
          books.fold<int>(0, (sum, b) => sum + b.chapters),
        );

        for (final book in books) {
          expect(book.name.trim(), isNotEmpty);
          expect(book.chapters, greaterThan(0));
        }
      }
    });

    test('matches expected book counts per canon', () {
      expect(BibleData.getBookCountForCanon(CanonType.protestant), 66);
      expect(BibleData.getBookCountForCanon(CanonType.catholic), 73);
      expect(BibleData.getBookCountForCanon(CanonType.orthodox), 77);
    });

    test('findBookById resolves valid IDs and returns null for invalid IDs',
        () {
      final matthew = BibleData.findBookById(47);
      expect(matthew, isNotNull);
      expect(matthew!.name, 'Matthew');
      expect(matthew.chapters, 28);

      final orthodoxLetter = BibleData.findBookById(
        77,
        canon: CanonType.orthodox,
      );
      expect(orthodoxLetter, isNotNull);

      expect(BibleData.findBookById(0), isNull);
      expect(BibleData.findBookById(-1), isNull);
      expect(BibleData.findBookById(999), isNull);
    });

    test('prefers canon-specific chapter counts when canon is passed', () {
      final catholicEsther = BibleData.findBookById(
        19,
        canon: CanonType.catholic,
      );
      final protestantEsther = BibleData.findBookById(
        19,
        canon: CanonType.protestant,
      );

      expect(catholicEsther, isNotNull);
      expect(protestantEsther, isNotNull);
      expect(protestantEsther!.chapters, 10);
      expect(catholicEsther!.chapters, greaterThan(protestantEsther.chapters));
    });

    test('backward-compatibility aliases match the Catholic canon', () {
      expect(kBibleBooks, BibleData.catholicCanon);
      expect(
        oldTestamentBooks.length + newTestamentBooks.length,
        BibleData.catholicCanon.length,
      );
      expect(newTestamentBooks, hasLength(27));
    });

    test('BookCategory.displayName is non-empty for every category', () {
      for (final category in BookCategory.values) {
        expect(category.displayName.trim(), isNotEmpty);
      }
    });
  });
}
