import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verso/core/services/offline_cache_service.dart';
import 'package:verso/data/local/app_database.dart';
import 'package:verso/data/local/entities/reading_progress.dart';

void main() {
  group('OfflineCacheService', () {
    late AppDatabase db;
    late OfflineCacheService cache;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      cache = OfflineCacheService(db);
    });

    tearDown(() async {
      await db.close();
    });

    group('cached progress & user isolation', () {
      test('caches and isolates reading progress per userId', () async {
        final t1 = DateTime(2026, 12, 30, 8);
        final t2 = DateTime(2026, 12, 31, 9);

        await cache.cacheProgress(
          [
            ReadingProgress(
              userId: 'user-a',
              bookId: 1,
              chapterNumber: 1,
              isRead: true,
              readAt: t1,
            ),
            ReadingProgress(
              userId: 'user-a',
              bookId: 1,
              chapterNumber: 2,
            ),
          ],
          userId: 'user-a',
        );
        await cache.cacheProgress(
          [
            ReadingProgress(
              userId: 'user-b',
              bookId: 1,
              chapterNumber: 1,
              isRead: true,
              readAt: t2,
            ),
          ],
          userId: 'user-b',
        );

        final userA = await cache.getCachedProgress('user-a');
        final userB = await cache.getCachedProgress('user-b');
        final allUsers = await cache.getCachedProgress('');

        expect(userA, hasLength(2));
        expect(userA.every((p) => p.userId == 'user-a'), isTrue);
        expect(userA.firstWhere((p) => p.chapterNumber == 2).readAt, isNull);
        expect(userB, hasLength(1));
        expect(userB.first.readAt, t2);
        expect(allUsers, hasLength(3));
      });

      test('replacing cache for one user does not delete another user cache',
          () async {
        await cache.cacheProgress(
          [
            ReadingProgress(
              userId: 'user-a',
              bookId: 1,
              chapterNumber: 1,
              isRead: true,
            ),
          ],
          userId: 'user-a',
        );
        await cache.cacheProgress(
          [
            ReadingProgress(
              userId: 'user-b',
              bookId: 2,
              chapterNumber: 3,
              isRead: true,
            ),
          ],
          userId: 'user-b',
        );

        await cache.cacheProgress(
          [
            ReadingProgress(
              userId: 'user-a',
              bookId: 5,
              chapterNumber: 1,
              isRead: true,
            ),
          ],
          userId: 'user-a',
        );

        final userA = await cache.getCachedProgress('user-a');
        final userB = await cache.getCachedProgress('user-b');

        expect(userA.single.bookId, 5);
        expect(userB.single.bookId, 2);
      });

      test('handles chunked batch caching beyond 200 rows', () async {
        final items = List.generate(
          250,
          (i) => ReadingProgress(
            userId: 'user-chunk',
            bookId: 19,
            chapterNumber: i + 1,
            isRead: true,
          ),
        );

        await cache.cacheProgress(items, userId: 'user-chunk');
        final stored = await cache.getCachedProgress('user-chunk');

        expect(stored, hasLength(250));
      });

      test('clearUserCache removes only target user and ignores empty userId',
          () async {
        await cache.cacheProgress(
          [
            ReadingProgress(
              userId: 'user-a',
              bookId: 1,
              chapterNumber: 1,
              isRead: true,
            ),
            ReadingProgress(
              userId: 'user-b',
              bookId: 1,
              chapterNumber: 2,
              isRead: true,
            ),
          ],
        );

        await cache.clearUserCache('');
        expect(await cache.getCachedProgress(), hasLength(2));

        await cache.clearUserCache('user-a');
        expect(await cache.getCachedProgress('user-a'), isEmpty);
        expect(await cache.getCachedProgress('user-b'), hasLength(1));
      });
    });

    group('write queue & deduplication', () {
      test('deduplicates rapid toggles for the same chapter and keeps order',
          () async {
        final t1 = DateTime(2026, 12, 31, 10);
        final t2 = DateTime(2026, 12, 31, 10, 1);
        final t3 = DateTime(2026, 12, 31, 10, 2);

        expect(cache.mutationEpoch, 0);

        await cache.enqueueWrite({
          'type': 'toggle',
          'book_id': 1,
          'chapter_number': 4,
          'is_read': true,
          'created_at': t1,
        });
        await cache.enqueueWrite({
          'type': 'toggle',
          'book_id': 1,
          'chapter_number': 5,
          'is_read': true,
          'created_at': t2,
        });
        await cache.enqueueWrite({
          'type': 'toggle',
          'book_id': 1,
          'chapter_number': 4,
          'is_read': false,
          'created_at': t3,
        });

        expect(cache.mutationEpoch, 3);
        expect(await cache.pendingWriteCount(), 2);

        final queue = await cache.getWriteQueue();
        expect(queue[0]['chapter_number'], 5);
        expect(queue[0]['is_read'], isTrue);
        expect(queue[1]['chapter_number'], 4);
        expect(queue[1]['is_read'], isFalse);
        expect(queue[1]['created_at'], t3);
      });

      test('keeps mark_book operations distinct from toggles', () async {
        await cache.enqueueWrite({
          'type': 'mark_book',
          'book_id': 3,
          'total_chapters': 27,
        });
        await cache.enqueueWrite({
          'type': 'mark_book',
          'book_id': 3,
          'total_chapters': 27,
        });
        await cache.enqueueWrite({
          'type': 'toggle',
          'book_id': 3,
          'chapter_number': 1,
          'is_read': false,
        });

        final queue = await cache.getWriteQueue();
        expect(queue, hasLength(3));
        expect(queue[0]['type'], 'mark_book');
        expect(queue[0]['total_chapters'], 27);
        expect(queue[1]['type'], 'mark_book');
        expect(queue[2]['type'], 'toggle');
      });

      test('removes queue actions by id, by FIFO index, and clears queue',
          () async {
        await cache.enqueueWrite({
          'type': 'toggle',
          'book_id': 1,
          'chapter_number': 1,
          'is_read': true,
        });
        await cache.enqueueWrite({
          'type': 'toggle',
          'book_id': 1,
          'chapter_number': 2,
          'is_read': true,
        });
        await cache.enqueueWrite({
          'type': 'toggle',
          'book_id': 1,
          'chapter_number': 3,
          'is_read': true,
        });

        final initial = await cache.getWriteQueue();
        await cache.removeQueueActionById(initial[1]['id'] as int);
        expect(await cache.pendingWriteCount(), 2);

        await cache.removeQueueAction(0);
        final remaining = await cache.getWriteQueue();
        expect(remaining, hasLength(1));
        expect(remaining.single['chapter_number'], 3);

        await cache.removeQueueAction(5);
        expect(await cache.pendingWriteCount(), 1);

        await cache.clearWriteQueue();
        expect(await cache.pendingWriteCount(), 0);
      });

      test('clearAll clears both cache and queue and bumps mutationEpoch',
          () async {
        await cache.applyCachedToggle('user-a', 1, 1, true);
        await cache.enqueueWrite({
          'type': 'toggle',
          'book_id': 1,
          'chapter_number': 2,
          'is_read': true,
        });
        final epochBefore = cache.mutationEpoch;

        await cache.clearAll();

        expect(cache.mutationEpoch, epochBefore + 1);
        expect(await cache.getCachedProgress(), isEmpty);
        expect(await cache.pendingWriteCount(), 0);
      });
    });

    group('optimistic cache mutations', () {
      test('applyCachedToggle inserts, removes, and isolates per userId',
          () async {
        final readTime = DateTime(2026, 12, 31, 7, 15);

        await cache.applyCachedToggle(
          'user-a',
          23,
          41,
          true,
          readAt: readTime,
        );
        await cache.applyCachedToggle(
          'user-b',
          23,
          41,
          true,
          readAt: readTime,
        );
        final epochAfterInserts = cache.mutationEpoch;

        await cache.applyCachedToggle('user-a', 23, 41, false);

        expect(cache.mutationEpoch, epochAfterInserts + 1);
        expect(await cache.getCachedProgress('user-a'), isEmpty);
        final userB = await cache.getCachedProgress('user-b');
        expect(userB, hasLength(1));
        expect(userB.single.readAt, readTime);
      });

      test('applyCachedMarkBook inserts chapters 1..N for target user',
          () async {
        final readTime = DateTime(2026, 12, 31, 9);
        final epochBefore = cache.mutationEpoch;

        await cache.applyCachedMarkBook('user-a', 57, 4, readAt: readTime);

        expect(cache.mutationEpoch, epochBefore + 1);
        final stored = await cache.getCachedProgress('user-a');
        expect(stored.map((p) => p.chapterNumber).toSet(), {1, 2, 3, 4});
        expect(stored.every((p) => p.isRead && p.readAt == readTime), isTrue);
      });
    });

    group('mergeWithPendingWrites', () {
      test('returns serverData unchanged when queue is empty', () {
        final server = [
          ReadingProgress(
            userId: 'user-a',
            bookId: 1,
            chapterNumber: 1,
            isRead: true,
          ),
        ];

        final merged = cache.mergeWithPendingWrites(server, const [], 'user-a');
        expect(identical(merged, server), isTrue);
      });

      test('overlays newer pending toggle read/unread over stale server state',
          () {
        final staleTime = DateTime(2026, 12, 30, 8);
        final newerTime = DateTime(2026, 12, 31, 12);
        final server = [
          ReadingProgress(
            userId: 'user-a',
            bookId: 1,
            chapterNumber: 1,
            isRead: true,
            readAt: staleTime,
          ),
          ReadingProgress(
            userId: 'user-a',
            bookId: 1,
            chapterNumber: 2,
            isRead: true,
            readAt: staleTime,
          ),
        ];
        final queue = <Map<String, dynamic>>[
          {
            'type': 'toggle',
            'book_id': 1,
            'chapter_number': 1,
            'is_read': false,
            'created_at': newerTime,
          },
          {
            'type': 'toggle',
            'book_id': 1,
            'chapter_number': 3,
            'is_read': true,
            'created_at': newerTime,
          },
        ];

        final merged = cache.mergeWithPendingWrites(server, queue, 'user-a');
        final byChapter = {for (final p in merged) p.chapterNumber: p};

        expect(byChapter.keys, {2, 3});
        expect(byChapter[2]!.readAt, staleTime);
        expect(byChapter[3]!.readAt, newerTime);
        expect(byChapter[3]!.userId, 'user-a');
      });

      test('applies mark_book followed by toggle unread in queue order', () {
        final markTime = DateTime(2026, 12, 31, 10);
        final toggleTime = DateTime(2026, 12, 31, 10, 5);
        final queue = <Map<String, dynamic>>[
          {
            'type': 'mark_book',
            'book_id': 65,
            'total_chapters': 3,
            'created_at': markTime,
          },
          {
            'type': 'toggle',
            'book_id': 65,
            'chapter_number': 2,
            'is_read': false,
            'created_at': toggleTime,
          },
        ];

        final merged = cache.mergeWithPendingWrites(const [], queue, 'user-a');
        final byChapter = {for (final p in merged) p.chapterNumber: p};

        expect(byChapter.keys, {1, 3});
        expect(byChapter[1]!.readAt, markTime);
        expect(byChapter[3]!.readAt, markTime);
      });
    });
  });
}
