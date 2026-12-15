import 'package:drift/drift.dart';
import 'package:verso/data/local/app_database.dart';
import 'package:verso/data/local/entities/reading_progress.dart';

class OfflineCacheService {
  OfflineCacheService(this._db);
  final AppDatabase _db;

  int _mutationEpoch = 0;

  /// Monotonically increments on every local write or cache replacement so
  /// in-flight network fetches can detect concurrent local mutations.
  int get mutationEpoch => _mutationEpoch;

  // --- Read Cache ---

  Future<List<ReadingProgress>> getCachedProgress([String? userId]) async {
    final query = _db.select(_db.cachedProgress);
    if (userId != null && userId.isNotEmpty) {
      query.where((t) => t.userId.equals(userId));
    }
    final rows = await query.get();
    return rows.map(_rowToProgress).toList();
  }

  Future<void> cacheProgress(
    List<ReadingProgress> progress, {
    String? userId,
  }) async {
    // Replace the user's cache inside a single transaction so the
    // table is never in a half-written state.
    await _db.transaction(() async {
      if (userId != null && userId.isNotEmpty) {
        await (_db.delete(_db.cachedProgress)
              ..where((t) => t.userId.equals(userId)))
            .go();
      } else {
        await _db.delete(_db.cachedProgress).go();
      }
      const chunkSize = 200;
      await _db.batch((batch) {
        for (var i = 0; i < progress.length; i += chunkSize) {
          final end = (i + chunkSize).clamp(0, progress.length);
          batch.insertAll(
            _db.cachedProgress,
            progress.sublist(i, end).map(
                  (p) => CachedProgressCompanion.insert(
                    userId: p.userId,
                    bookId: p.bookId,
                    chapterNumber: p.chapterNumber,
                    isRead: Value(p.isRead),
                    readAt: Value(p.readAt),
                  ),
                ),
            mode: InsertMode.insertOrReplace,
          );
        }
      });
    });
  }

  // --- Write Queue ---

  Future<List<Map<String, dynamic>>> getWriteQueue() async {
    final rows = await (_db.select(_db.offlineWriteQueue)
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();

    // Convert to the same Map format the rest of the app expects,
    // so ReadingService and mergeWithPendingWrites keep working.
    return rows.map((row) {
      final map = <String, dynamic>{
        'id': row.id,
        'type': row.type,
        'book_id': row.bookId,
        'created_at': row.createdAt,
      };
      if (row.type == 'toggle') {
        map['chapter_number'] = row.chapterNumber;
        map['is_read'] = row.isRead;
      } else if (row.type == 'mark_book') {
        map['total_chapters'] = row.totalChapters;
      }
      return map;
    }).toList();
  }

  /// Enqueue a write operation, deduplicating toggle actions for the same chapter.
  Future<void> enqueueWrite(Map<String, dynamic> operation) async {
    _mutationEpoch++;
    final createdAt = (operation['created_at'] as DateTime?) ?? DateTime.now();
    await _db.transaction(() async {
      // Deduplicate: if toggling the same chapter, remove the old entry
      if (operation['type'] == 'toggle') {
        await (_db.delete(_db.offlineWriteQueue)
              ..where(
                (t) =>
                    t.type.equals('toggle') &
                    t.bookId.equals(operation['book_id'] as int) &
                    t.chapterNumber.equals(operation['chapter_number'] as int),
              ))
            .go();
      }

      await _db.into(_db.offlineWriteQueue).insert(
            OfflineWriteQueueCompanion.insert(
              type: operation['type'] as String,
              bookId: operation['book_id'] as int,
              chapterNumber: Value(operation['chapter_number'] as int?),
              isRead: Value(operation['is_read'] as bool?),
              totalChapters: Value(operation['total_chapters'] as int?),
              createdAt: Value(createdAt),
            ),
          );
    });
  }

  /// Remove a processed action by its exact queue row [id].
  Future<void> removeQueueActionById(int id) async {
    await (_db.delete(_db.offlineWriteQueue)..where((t) => t.id.equals(id)))
        .go();
  }

  /// Remove the first action from the queue after successful sync.
  Future<void> removeQueueAction(int index) async {
    // Grab the row with the lowest id (FIFO front).
    final front = await (_db.select(_db.offlineWriteQueue)
          ..orderBy([(t) => OrderingTerm.asc(t.id)])
          ..limit(1, offset: index))
        .getSingleOrNull();

    if (front != null) {
      await (_db.delete(_db.offlineWriteQueue)
            ..where((t) => t.id.equals(front.id)))
          .go();
    }
  }

  /// Returns the number of pending (unsynced) writes in the offline queue.
  /// This is a lightweight count query - no row deserialization needed.
  Future<int> pendingWriteCount() async {
    final count = await _db.offlineWriteQueue.count().getSingle();
    return count;
  }

  Future<void> clearWriteQueue() async {
    await _db.delete(_db.offlineWriteQueue).go();
  }

  /// Clear all cached data and queued writes (used on logout).
  Future<void> clearAll() async {
    _mutationEpoch++;
    await _db.transaction(() async {
      await _db.delete(_db.cachedProgress).go();
      await _db.delete(_db.offlineWriteQueue).go();
    });
  }

  /// Clear cached progress for a specific user.
  Future<void> clearUserCache(String userId) async {
    if (userId.isEmpty) return;
    await (_db.delete(_db.cachedProgress)
          ..where((t) => t.userId.equals(userId)))
        .go();
  }

  /// Apply a toggle operation to the cached progress optimistically.
  Future<void> applyCachedToggle(
    String userId,
    int bookId,
    int chapterNumber,
    bool isRead, {
    DateTime? readAt,
  }) async {
    _mutationEpoch++;
    if (isRead) {
      // Upsert: insert or update the chapter as read
      await _db.into(_db.cachedProgress).insertOnConflictUpdate(
            CachedProgressCompanion.insert(
              userId: userId,
              bookId: bookId,
              chapterNumber: chapterNumber,
              isRead: const Value(true),
              readAt: Value(readAt ?? DateTime.now()),
            ),
          );
    } else {
      // Remove the chapter entry for this specific user (marking as unread)
      await (_db.delete(_db.cachedProgress)
            ..where(
              (t) =>
                  t.userId.equals(userId) &
                  t.bookId.equals(bookId) &
                  t.chapterNumber.equals(chapterNumber),
            ))
          .go();
    }
  }

  /// Apply a "mark book as read" operation to the cached progress optimistically.
  Future<void> applyCachedMarkBook(
    String userId,
    int bookId,
    int totalChapters, {
    DateTime? readAt,
  }) async {
    _mutationEpoch++;
    final now = readAt ?? DateTime.now();
    await _db.batch((batch) {
      for (var i = 1; i <= totalChapters; i++) {
        batch.insert(
          _db.cachedProgress,
          CachedProgressCompanion.insert(
            userId: userId,
            bookId: bookId,
            chapterNumber: i,
            isRead: const Value(true),
            readAt: Value(now),
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
    });
  }

  /// Merge pending queue writes on top of server data so the UI doesn't
  /// "rubber-band" back to unread before the sync completes.
  List<ReadingProgress> mergeWithPendingWrites(
    List<ReadingProgress> serverData,
    List<Map<String, dynamic>> queue,
    String userId,
  ) {
    if (queue.isEmpty) return serverData;

    // Start with server data as a mutable map keyed by (bookId, chapterNumber)
    final merged = <(int, int), ReadingProgress>{};
    for (final p in serverData) {
      merged[(p.bookId, p.chapterNumber)] = p;
    }

    // Overlay pending writes
    for (final op in queue) {
      final opTime = (op['created_at'] as DateTime?) ?? DateTime.now();
      switch (op['type']) {
        case 'toggle':
          final bookId = op['book_id'] as int;
          final chapter = op['chapter_number'] as int;
          final isRead = op['is_read'] as bool;
          if (isRead) {
            merged[(bookId, chapter)] = ReadingProgress(
              userId: userId,
              bookId: bookId,
              chapterNumber: chapter,
              isRead: true,
              readAt: opTime,
            );
          } else {
            merged.remove((bookId, chapter));
          }
        case 'mark_book':
          final bookId = op['book_id'] as int;
          final totalChapters = op['total_chapters'] as int;
          for (var i = 1; i <= totalChapters; i++) {
            merged[(bookId, i)] = ReadingProgress(
              userId: userId,
              bookId: bookId,
              chapterNumber: i,
              isRead: true,
              readAt: opTime,
            );
          }
      }
    }

    return merged.values.toList();
  }

  // --- Helpers ---

  static ReadingProgress _rowToProgress(CachedProgressData row) {
    return ReadingProgress(
      userId: row.userId,
      bookId: row.bookId,
      chapterNumber: row.chapterNumber,
      isRead: row.isRead,
      readAt: row.readAt,
    );
  }
}
