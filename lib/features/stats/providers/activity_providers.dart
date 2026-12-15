import 'package:collection/collection.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:verso/data/bible_data.dart';
import 'package:verso/features/reading/providers/reading_providers.dart';

part 'activity_providers.g.dart';

// Filter State

class ActivityFilter {
  const ActivityFilter({this.bookId, this.startDate, this.endDate});
  final int? bookId; // Null means 'All Books'
  final DateTime? startDate;
  final DateTime? endDate;

  bool get isActive => bookId != null || startDate != null || endDate != null;

  ActivityFilter copyWith({
    int? bookId,
    DateTime? startDate,
    DateTime? endDate,
    bool clearBookId = false,
    bool clearStartDate = false,
    bool clearEndDate = false,
  }) {
    return ActivityFilter(
      bookId: clearBookId ? null : (bookId ?? this.bookId),
      startDate: clearStartDate ? null : (startDate ?? this.startDate),
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
    );
  }
}

@riverpod
class ActivityFilterState extends _$ActivityFilterState {
  @override
  ActivityFilter build() => const ActivityFilter();

  void setBookFilter(int? bookId) {
    state = ActivityFilter(
      bookId: bookId,
      startDate: state.startDate,
      endDate: state.endDate,
    );
  }

  void setDateRange(DateTime? start, DateTime? end) {
    state = ActivityFilter(
      bookId: state.bookId,
      startDate: start,
      endDate: end,
    );
  }

  void clearFilters() {
    state = const ActivityFilter();
  }
}

// Activity Group Model

class ActivityGroup {
  // Did this complete the book?

  ActivityGroup({
    required this.timestamp,
    required this.book,
    required this.chapters,
    this.isBulkAction = false,
    this.isFinish = false,
  });
  final DateTime timestamp;
  final BibleBook book;
  final List<int> chapters;
  bool isBulkAction; // Was this likely a "Mark All Read"?
  bool isFinish;

  String get timeOfDay {
    final hour = timestamp.hour;
    if (hour < 5) return 'Late Night 🌙';
    if (hour < 12) return 'Morning 🌅';
    if (hour < 17) return 'Afternoon ☀️';
    return 'Evening 🌇';
  }

  String get description {
    if (isBulkAction) return 'Marked ${chapters.length} chapters as read';
    if (chapters.length == 1) return 'Read Chapter ${chapters.first}';

    // Sort chapters to handle "1, 2, 3" properly
    chapters.sort();
    // Check if consecutive (simple check)
    var isConsecutive = true;
    for (var i = 0; i < chapters.length - 1; i++) {
      if (chapters[i + 1] != chapters[i] + 1) isConsecutive = false;
    }

    if (isConsecutive) {
      return 'Read Chapters ${chapters.first} - ${chapters.last}';
    }
    return 'Read Chapters ${chapters.join(", ")}';
  }
}

// --- Providers ---

@riverpod
Future<Map<DateTime, List<ActivityGroup>>> activityLog(Ref ref) async {
  // WATCH the filter and active books before any await gaps
  final filter = ref.watch(activityFilterStateProvider);
  final activeBooks = ref.watch(activeCanonBooksProvider);

  // Single source of truth: read from globalProgressProvider so Recent Activity,
  // Reading Journal, Chapters Grid, Streaks, and Analytics always match.
  final rawHistory = await ref.watch(globalProgressProvider.future);
  final allHistory = rawHistory.where((p) => p.isRead).toList();

  // Detect Completed Books
  final bookCompletionTimes = <int, DateTime>{};
  final activeBookMap = {for (final b in activeBooks) b.id: b};

  // Group history by book to check completion status
  final historyByBook = groupBy(allHistory, (p) => p.bookId);

  for (final entry in historyByBook.entries) {
    final bookId = entry.key;
    final progressList = entry.value;

    // Find the book definition in the active canon first to get total chapters
    final book = activeBookMap[bookId] ?? BibleData.findBookById(bookId);
    if (book == null) continue;

    // Get unique read chapters within this canon's chapter bounds
    final readChapterSet = progressList
        .where((p) => p.chapterNumber >= 1 && p.chapterNumber <= book.chapters)
        .map((p) => p.chapterNumber)
        .toSet();

    // If all chapters are read, find the LATEST read time
    if (readChapterSet.length >= book.chapters) {
      final dates = progressList
          .where(
            (p) =>
                p.chapterNumber >= 1 &&
                p.chapterNumber <= book.chapters &&
                p.readAt != null,
          )
          .map((p) => p.readAt!)
          .toList();

      if (dates.isNotEmpty) {
        dates.sort(); // Ascending
        // The last date is when the book was "Finished"
        bookCompletionTimes[bookId] = dates.last;
      }
    }
  }

  // Sort by Time DESC (Newest first)
  allHistory.sort(
    (a, b) => (b.readAt ?? DateTime(0)).compareTo(a.readAt ?? DateTime(0)),
  );

  final groups = <ActivityGroup>[];

  for (final entry in allHistory) {
    if (entry.readAt == null) continue;

    final localReadAt = entry.readAt!.toLocal();

    // Apply Filters
    if (filter.bookId != null && entry.bookId != filter.bookId) {
      continue;
    }
    if (filter.startDate != null && localReadAt.isBefore(filter.startDate!)) {
      continue;
    }
    if (filter.endDate != null &&
        localReadAt.isAfter(filter.endDate!.add(const Duration(days: 1)))) {
      continue;
    }

    final book =
        activeBookMap[entry.bookId] ?? BibleData.findBookById(entry.bookId);
    if (book == null) {
      // Skip this orphan entry gracefully to prevent crashing
      continue;
    }

    // Check finishing
    var isFinisher = false;
    if (bookCompletionTimes.containsKey(book.id)) {
      final finishTime = bookCompletionTimes[book.id];
      if (entry.readAt!.isAtSameMomentAs(finishTime!)) {
        isFinisher = true;
      }
    }

    // Smart Grouping - same book, within 2 minutes = same session
    if (groups.isNotEmpty) {
      final lastGroup = groups.last;
      final timeDiff =
          lastGroup.timestamp.difference(localReadAt).inMinutes.abs();
      if (lastGroup.book.id == book.id &&
          lastGroup.timestamp.year == localReadAt.year &&
          lastGroup.timestamp.month == localReadAt.month &&
          lastGroup.timestamp.day == localReadAt.day &&
          timeDiff < 2) {
        lastGroup.chapters.add(entry.chapterNumber);
        if (isFinisher) lastGroup.isFinish = true;
        if (lastGroup.chapters.length > 5) {
          lastGroup.isBulkAction = true;
        }
        continue;
      }
    }

    groups.add(
      ActivityGroup(
        timestamp: localReadAt,
        book: book,
        chapters: [entry.chapterNumber],
        isFinish: isFinisher,
      ),
    );
  }

  // Group by Date for Sticky Headers
  final grouped = <DateTime, List<ActivityGroup>>{};
  for (final g in groups) {
    final dateKey =
        DateTime(g.timestamp.year, g.timestamp.month, g.timestamp.day);
    grouped.putIfAbsent(dateKey, () => []).add(g);
  }

  return grouped;
}

// Helper: Books that have activity (for filter dropdown)

@riverpod
Future<List<BibleBook>> booksWithActivity(Ref ref) async {
  final activeBooks = ref.watch(activeCanonBooksProvider);
  final rawHistory = await ref.watch(globalProgressProvider.future);
  final bookIds =
      rawHistory.where((p) => p.isRead).map((p) => p.bookId).toSet();

  return activeBooks.where((b) => bookIds.contains(b.id)).toList();
}
