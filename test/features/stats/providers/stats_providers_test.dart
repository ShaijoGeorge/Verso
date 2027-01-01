import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verso/data/bible_data.dart';
import 'package:verso/data/local/entities/reading_progress.dart';
import 'package:verso/features/reading/providers/reading_providers.dart';
import 'package:verso/features/stats/providers/stats_providers.dart';

ReadingProgress _entry({
  required DateTime readAt,
  int bookId = 47,
  int chapter = 1,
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
  group('formatDateKey', () {
    test('zero-pads month and day values', () {
      expect(formatDateKey(DateTime(2027, 1, 5)), '2027-01-05');
      expect(formatDateKey(DateTime(2026, 12, 31)), '2026-12-31');
    });
  });

  group('calculateStreakWithFreezes', () {
    final now = DateTime(2027, 1, 10, 12);

    test('returns 0 and preserves freezes for empty history', () {
      final result = calculateStreakWithFreezes(
        const [],
        initialFreezes: 2,
        existingFrozenDates: const {'2027-01-01'},
        nowOverride: now,
      );

      expect(result.streak, 0);
      expect(result.availableFreezes, 2);
      expect(result.frozenDates, {'2027-01-01'});
      expect(result.isFrozenTodayOrYesterday, isFalse);
      expect(result.newlyFrozenDate, isNull);
    });

    test('returns 0 when history has only unread or null readAt rows', () {
      final result = calculateStreakWithFreezes(
        [
          _entry(readAt: now, isRead: false),
          ReadingProgress(
            userId: 'user-1',
            bookId: 47,
            chapterNumber: 2,
            isRead: true,
          ),
        ],
        initialFreezes: 1,
        existingFrozenDates: const {},
        nowOverride: now,
      );

      expect(result.streak, 0);
      expect(result.availableFreezes, 1);
    });

    test('counts consecutive days and deduplicates same-day chapters', () {
      final history = [
        _entry(readAt: DateTime(2027, 1, 8, 9)),
        _entry(readAt: DateTime(2027, 1, 10, 7), chapter: 4),
        _entry(readAt: DateTime(2027, 1, 10, 21), chapter: 5),
        _entry(readAt: DateTime(2027, 1, 9, 14), chapter: 2),
        _entry(readAt: DateTime(2027, 1, 9, 15), chapter: 3),
      ];

      final result = calculateStreakWithFreezes(
        history,
        initialFreezes: 0,
        existingFrozenDates: const {},
        nowOverride: now,
      );

      expect(result.streak, 3);
      expect(result.isFrozenTodayOrYesterday, isFalse);
      expect(result.newlyFrozenDate, isNull);
    });

    test('keeps streak alive when most recent read was yesterday', () {
      final history = [
        _entry(readAt: DateTime(2027, 1, 9, 8)),
        _entry(readAt: DateTime(2027, 1, 8, 8), chapter: 2),
      ];

      final result = calculateStreakWithFreezes(
        history,
        initialFreezes: 0,
        existingFrozenDates: const {},
        nowOverride: now,
      );

      expect(result.streak, 2);
      expect(result.isFrozenTodayOrYesterday, isFalse);
    });

    test('breaks streak without consuming freezes when gap is too large', () {
      final history = [
        _entry(readAt: DateTime(2027, 1, 6, 8)),
      ];

      final result = calculateStreakWithFreezes(
        history,
        initialFreezes: 1,
        existingFrozenDates: const {},
        nowOverride: now,
      );

      expect(result.streak, 0);
      expect(result.availableFreezes, 1);
      expect(result.frozenDates, isEmpty);
      expect(result.newlyFrozenDate, isNull);
    });

    test('auto-consumes a freeze to bridge a single missed day (yesterday)',
        () {
      final history = [
        _entry(readAt: DateTime(2027, 1, 8, 20)),
        _entry(readAt: DateTime(2027, 1, 7, 20), chapter: 2),
      ];

      final result = calculateStreakWithFreezes(
        history,
        initialFreezes: 1,
        existingFrozenDates: const {},
        nowOverride: now,
      );

      expect(result.streak, 2);
      expect(result.availableFreezes, 0);
      expect(result.frozenDates, {'2027-01-09'});
      expect(result.newlyFrozenDate, '2027-01-09');
      expect(result.isFrozenTodayOrYesterday, isTrue);
    });

    test('preserves existing frozen dates without consuming extra freezes', () {
      final history = [
        _entry(readAt: DateTime(2027, 1, 10, 8), chapter: 3),
        _entry(readAt: DateTime(2027, 1, 8, 8), chapter: 2),
        _entry(readAt: DateTime(2027, 1, 7, 8)),
      ];

      final result = calculateStreakWithFreezes(
        history,
        initialFreezes: 2,
        existingFrozenDates: const {'2027-01-09'},
        nowOverride: now,
      );

      expect(result.streak, 3);
      expect(result.availableFreezes, 2);
      expect(result.frozenDates, {'2027-01-09'});
      expect(result.newlyFrozenDate, isNull);
      expect(result.isFrozenTodayOrYesterday, isFalse);
    });

    test('evaluates UTC readAt near midnight in local time', () {
      final localEarlyToday = DateTime(now.year, now.month, now.day, 0, 30);
      final localLateYesterday =
          DateTime(now.year, now.month, now.day - 1, 23, 30);

      final result = calculateStreakWithFreezes(
        [
          _entry(readAt: localEarlyToday.toUtc(), chapter: 2),
          _entry(readAt: localLateYesterday.toUtc()),
        ],
        initialFreezes: 0,
        existingFrozenDates: const {},
        nowOverride: now,
      );

      expect(result.streak, 2);
    });

    test('clamps future-dated readAt to today', () {
      final futureDate = DateTime(2027, 1, 15, 10);
      final result = calculateStreakWithFreezes(
        [
          _entry(readAt: futureDate, chapter: 2),
          _entry(readAt: DateTime(2027, 1, 9, 10)),
        ],
        initialFreezes: 0,
        existingFrozenDates: const {},
        nowOverride: now,
      );

      expect(result.streak, 2);
    });
  });

  group('chart offset and stats providers', () {
    test('offset notifiers increment, clamp at 0, and reset', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(weeklyOffsetProvider), 0);
      container.read(weeklyOffsetProvider.notifier).goBack();
      container.read(weeklyOffsetProvider.notifier).goBack();
      expect(container.read(weeklyOffsetProvider), 2);
      container.read(weeklyOffsetProvider.notifier).goForward();
      expect(container.read(weeklyOffsetProvider), 1);
      container.read(weeklyOffsetProvider.notifier).reset();
      container.read(weeklyOffsetProvider.notifier).goForward();
      expect(container.read(weeklyOffsetProvider), 0);

      container.read(monthlyOffsetProvider.notifier).goBack();
      expect(container.read(monthlyOffsetProvider), 1);
      container.read(monthlyOffsetProvider.notifier).reset();
      expect(container.read(monthlyOffsetProvider), 0);

      container.read(yearlyOffsetProvider.notifier).goBack();
      expect(container.read(yearlyOffsetProvider), 1);
      container.read(yearlyOffsetProvider.notifier).goForward();
      container.read(yearlyOffsetProvider.notifier).goForward();
      expect(container.read(yearlyOffsetProvider), 0);
    });

    test('weekly, monthly, and yearly chart providers filter valid local dates',
        () async {
      final today = DateTime.now();
      final localTodayEarly =
          DateTime(today.year, today.month, today.day, 0, 15).toUtc();

      final container = ProviderContainer(
        overrides: [
          activeCanonBooksProvider.overrideWithValue(BibleData.protestantCanon),
          globalProgressProvider.overrideWithValue(
            AsyncData([
              _entry(readAt: localTodayEarly),
              _entry(readAt: today, chapter: 2),
              // Out of canon (book 17 Tobit is Catholic/Orthodox only)
              _entry(readAt: today, bookId: 17),
              // Unread entry ignored
              _entry(readAt: today, chapter: 3, isRead: false),
            ]),
          ),
        ],
      );
      addTearDown(container.dispose);

      final weekly = await container.read(weeklyChartStatsProvider(0).future);
      expect(weekly.dates, hasLength(7));
      expect(weekly.totalRead, 2);
      expect(weekly.counts.last, 2);

      final monthly = await container.read(monthlyChartStatsProvider(0).future);
      expect(monthly.year, today.year);
      expect(monthly.month, today.month);
      expect(monthly.totalRead, 2);
      expect(monthly.dailyCounts[today.day], 2);

      final yearly = await container.read(yearlyChartStatsProvider(0).future);
      expect(yearly.year, today.year);
      expect(yearly.totalRead, 2);
      expect(yearly.monthlyCounts[today.month], 2);
    });

    test('monthlyChartStats wraps year cleanly across January', () async {
      final now = DateTime.now();
      final monthsBackToPrevDec = now.month;

      final container = ProviderContainer(
        overrides: [
          activeCanonBooksProvider.overrideWithValue(BibleData.catholicCanon),
          globalProgressProvider.overrideWithValue(const AsyncData([])),
        ],
      );
      addTearDown(container.dispose);

      final monthly = await container
          .read(monthlyChartStatsProvider(monthsBackToPrevDec).future);
      expect(monthly.year, now.year - 1);
      expect(monthly.month, 12);
      expect(monthly.totalRead, 0);
    });
  });
}
