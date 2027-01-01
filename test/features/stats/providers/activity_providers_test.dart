import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verso/data/bible_data.dart';
import 'package:verso/data/local/entities/reading_progress.dart';
import 'package:verso/features/reading/providers/reading_providers.dart';
import 'package:verso/features/stats/providers/activity_providers.dart';

ReadingProgress _progress({
  required int bookId,
  required int chapter,
  required DateTime readAt,
  bool isRead = true,
}) {
  return ReadingProgress(
    userId: 'user-1',
    bookId: bookId,
    chapterNumber: chapter,
    isRead: isRead,
    readAt: readAt,
  );
}

void main() {
  group('ActivityFilter & ActivityFilterState', () {
    test('tracks active state and supports clearing individual fields', () {
      const empty = ActivityFilter();
      expect(empty.isActive, isFalse);

      final start = DateTime(2027);
      final end = DateTime(2027, 1, 5);
      final filtered =
          empty.copyWith(bookId: 47, startDate: start, endDate: end);
      expect(filtered.isActive, isTrue);

      final withoutBook = filtered.copyWith(clearBookId: true);
      expect(withoutBook.bookId, isNull);
      expect(withoutBook.isActive, isTrue);

      final cleared = withoutBook.copyWith(
        clearStartDate: true,
        clearEndDate: true,
      );
      expect(cleared.isActive, isFalse);
    });

    test('ActivityFilterState updates and clears filter values', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(activityFilterStateProvider).isActive, isFalse);

      container.read(activityFilterStateProvider.notifier).setBookFilter(47);
      expect(container.read(activityFilterStateProvider).bookId, 47);

      final start = DateTime(2027);
      final end = DateTime(2027, 1, 3);
      container
          .read(activityFilterStateProvider.notifier)
          .setDateRange(start, end);
      final updated = container.read(activityFilterStateProvider);
      expect(updated.bookId, 47);
      expect(updated.startDate, start);
      expect(updated.endDate, end);

      container.read(activityFilterStateProvider.notifier).clearFilters();
      expect(container.read(activityFilterStateProvider).isActive, isFalse);
    });
  });

  group('ActivityGroup formatting', () {
    final matthew = BibleData.findBookById(47)!;

    test('maps hours to expected timeOfDay labels', () {
      expect(
        ActivityGroup(
          timestamp: DateTime(2027, 1, 1, 2),
          book: matthew,
          chapters: [1],
        ).timeOfDay,
        'Late Night 🌙',
      );
      expect(
        ActivityGroup(
          timestamp: DateTime(2027, 1, 1, 7),
          book: matthew,
          chapters: [1],
        ).timeOfDay,
        'Morning 🌅',
      );
      expect(
        ActivityGroup(
          timestamp: DateTime(2027, 1, 1, 13),
          book: matthew,
          chapters: [1],
        ).timeOfDay,
        'Afternoon ☀️',
      );
      expect(
        ActivityGroup(
          timestamp: DateTime(2027, 1, 1, 19),
          book: matthew,
          chapters: [1],
        ).timeOfDay,
        'Evening 🌇',
      );
    });

    test('formats single, consecutive, non-consecutive, and bulk descriptions',
        () {
      expect(
        ActivityGroup(
          timestamp: DateTime(2027, 1, 1, 8),
          book: matthew,
          chapters: [3],
        ).description,
        'Read Chapter 3',
      );
      expect(
        ActivityGroup(
          timestamp: DateTime(2027, 1, 1, 8),
          book: matthew,
          chapters: [3, 1, 2],
        ).description,
        'Read Chapters 1 - 3',
      );
      expect(
        ActivityGroup(
          timestamp: DateTime(2027, 1, 1, 8),
          book: matthew,
          chapters: [5, 1, 3],
        ).description,
        'Read Chapters 1, 3, 5',
      );
      expect(
        ActivityGroup(
          timestamp: DateTime(2027, 1, 1, 8),
          book: matthew,
          chapters: [1, 2, 3, 4, 5, 6],
          isBulkAction: true,
        ).description,
        'Marked 6 chapters as read',
      );
    });
  });

  group('activityLogProvider & booksWithActivityProvider', () {
    test('groups same-book reads within 2 minutes and splits later sessions',
        () async {
      final tBase = DateTime(2027, 1, 5, 8);
      final container = ProviderContainer(
        overrides: [
          activeCanonBooksProvider.overrideWithValue(BibleData.catholicCanon),
          globalProgressProvider.overrideWithValue(
            AsyncData([
              // Unordered, within 2 min (same session)
              _progress(bookId: 47, chapter: 1, readAt: tBase),
              _progress(
                bookId: 47,
                chapter: 2,
                readAt: tBase.add(const Duration(seconds: 45)),
              ),
              // Separate session (> 2 min later)
              _progress(
                bookId: 47,
                chapter: 3,
                readAt: tBase.add(const Duration(minutes: 5)),
              ),
              // Orphan book ID should be skipped
              _progress(bookId: 999, chapter: 1, readAt: tBase),
              // Null readAt should be skipped
              ReadingProgress(
                userId: 'user-1',
                bookId: 47,
                chapterNumber: 4,
                isRead: true,
              ),
            ]),
          ),
        ],
      );
      addTearDown(container.dispose);

      final grouped = await container.read(activityLogProvider.future);
      final dayKey = DateTime(2027, 1, 5);
      final dayGroups = grouped[dayKey]!;

      expect(dayGroups, hasLength(2));
      expect(dayGroups[0].chapters, [3]);
      expect(dayGroups[1].chapters..sort(), [1, 2]);
      expect(dayGroups[1].isBulkAction, isFalse);
    });

    test('flags bulk action only when session has more than 5 chapters',
        () async {
      final tBase = DateTime(2027, 1, 6, 9);
      final entries = [
        // 5 chapters in book 47 -> not bulk
        for (var i = 1; i <= 5; i++)
          _progress(
            bookId: 47,
            chapter: i,
            readAt: tBase.add(Duration(seconds: i)),
          ),
        // 6 chapters in book 48 -> bulk
        for (var i = 1; i <= 6; i++)
          _progress(
            bookId: 48,
            chapter: i,
            readAt: tBase.add(Duration(minutes: 10, seconds: i)),
          ),
      ];

      final container = ProviderContainer(
        overrides: [
          activeCanonBooksProvider.overrideWithValue(BibleData.catholicCanon),
          globalProgressProvider.overrideWithValue(AsyncData(entries)),
        ],
      );
      addTearDown(container.dispose);

      final grouped = await container.read(activityLogProvider.future);
      final dayGroups = grouped[DateTime(2027, 1, 6)]!;

      final markGroup = dayGroups.firstWhere((g) => g.book.id == 48);
      final matthewGroup = dayGroups.firstWhere((g) => g.book.id == 47);

      expect(markGroup.chapters, hasLength(6));
      expect(markGroup.isBulkAction, isTrue);
      expect(matthewGroup.chapters, hasLength(5));
      expect(matthewGroup.isBulkAction, isFalse);
    });

    test('detects book finisher on the latest read timestamp', () async {
      // Titus (id 63) has 3 chapters
      final t1 = DateTime(2027, 1, 1, 8);
      final t2 = DateTime(2027, 1, 2, 8);
      final t3 = DateTime(2027, 1, 3, 8);

      final container = ProviderContainer(
        overrides: [
          activeCanonBooksProvider.overrideWithValue(BibleData.catholicCanon),
          globalProgressProvider.overrideWithValue(
            AsyncData([
              _progress(bookId: 63, chapter: 1, readAt: t1),
              _progress(bookId: 63, chapter: 2, readAt: t2),
              _progress(bookId: 63, chapter: 3, readAt: t3),
            ]),
          ),
        ],
      );
      addTearDown(container.dispose);

      final grouped = await container.read(activityLogProvider.future);

      expect(grouped[DateTime(2027, 1, 3)]!.single.isFinish, isTrue);
      expect(grouped[DateTime(2027, 1, 2)]!.single.isFinish, isFalse);
      expect(grouped[DateTime(2027)]!.single.isFinish, isFalse);
    });

    test('groups UTC readAt near midnight under the local calendar date',
        () async {
      final localEarly = DateTime(2027, 1, 4, 0, 20);

      final container = ProviderContainer(
        overrides: [
          activeCanonBooksProvider.overrideWithValue(BibleData.catholicCanon),
          globalProgressProvider.overrideWithValue(
            AsyncData([
              _progress(bookId: 64, chapter: 1, readAt: localEarly.toUtc()),
            ]),
          ),
        ],
      );
      addTearDown(container.dispose);

      final grouped = await container.read(activityLogProvider.future);
      expect(grouped.keys, {DateTime(2027, 1, 4)});
    });

    test('applies book and date filters and lists booksWithActivity', () async {
      final container = ProviderContainer(
        overrides: [
          activeCanonBooksProvider.overrideWithValue(BibleData.catholicCanon),
          globalProgressProvider.overrideWithValue(
            AsyncData([
              _progress(
                bookId: 47,
                chapter: 1,
                readAt: DateTime(2027, 1, 1, 9),
              ),
              _progress(
                bookId: 48,
                chapter: 1,
                readAt: DateTime(2027, 1, 5, 9),
              ),
              _progress(
                bookId: 49,
                chapter: 1,
                readAt: DateTime(2027, 1, 5, 9),
                isRead: false,
              ),
            ]),
          ),
        ],
      );
      addTearDown(container.dispose);

      final books = await container.read(booksWithActivityProvider.future);
      expect(books.map((b) => b.id).toSet(), {47, 48});

      container.read(activityFilterStateProvider.notifier).setBookFilter(48);
      final byBook = await container.read(activityLogProvider.future);
      expect(
        byBook.values.expand((g) => g).every((g) => g.book.id == 48),
        isTrue,
      );

      container.read(activityFilterStateProvider.notifier).clearFilters();
      container.read(activityFilterStateProvider.notifier).setDateRange(
            DateTime(2027),
            DateTime(2027, 1, 2),
          );
      final byDate = await container.read(activityLogProvider.future);
      expect(byDate.keys, {DateTime(2027)});
    });
  });
}
