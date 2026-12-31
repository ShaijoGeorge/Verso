import 'package:flutter_test/flutter_test.dart';
import 'package:verso/data/local/entities/reading_progress.dart';

void main() {
  group('ReadingProgress.fromJson', () {
    test('converts UTC Z timestamp to local time', () {
      final expectedUtc = DateTime.utc(2026, 12, 31, 18, 30);
      final progress = ReadingProgress.fromJson({
        'user_id': 'user-1',
        'book_id': 23,
        'chapter_number': 41,
        'is_read': true,
        'read_at': '2026-12-31T18:30:00Z',
      });

      expect(progress.readAt, isNotNull);
      expect(progress.readAt!.isUtc, isFalse);
      expect(progress.readAt!.isAtSameMomentAs(expectedUtc), isTrue);
      expect(progress.readAt, expectedUtc.toLocal());
    });

    test('converts offset timestamp to local time', () {
      final expectedUtc = DateTime.utc(2027, 1, 1, 0, 30);
      final progress = ReadingProgress.fromJson({
        'user_id': 'user-1',
        'book_id': 23,
        'chapter_number': 41,
        'is_read': true,
        'read_at': '2027-01-01T00:30:00+00:00',
      });

      expect(progress.readAt, isNotNull);
      expect(progress.readAt!.isUtc, isFalse);
      expect(progress.readAt!.isAtSameMomentAs(expectedUtc), isTrue);
      expect(progress.readAt, expectedUtc.toLocal());
    });

    test('keeps readAt null when read_at is null', () {
      final progress = ReadingProgress.fromJson({
        'user_id': 'user-1',
        'book_id': 23,
        'chapter_number': 42,
        'is_read': false,
        'read_at': null,
      });

      expect(progress.readAt, isNull);
    });
  });
}
