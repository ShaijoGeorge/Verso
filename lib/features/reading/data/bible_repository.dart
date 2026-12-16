import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:verso/data/local/entities/reading_progress.dart';

class BibleRepository {
  BibleRepository(this._supabase);
  final SupabaseClient _supabase;

  static const int _pageSize = 1000;

  String get _currentUserId => _supabase.auth.currentUser?.id ?? '';

  /// Streams ALL read chapters for the active user by seeding from the full
  /// paginated snapshot (never truncated at PostgREST's 1,000-row limit) and
  /// applying user-filtered Supabase Realtime updates on top.
  Stream<List<ReadingProgress>> getAllProgressStream() {
    final userId = _currentUserId;
    if (userId.isEmpty) return Stream.value([]);

    late final StreamController<List<ReadingProgress>> controller;
    RealtimeChannel? channel;
    final progressByChapter = <(int, int), ReadingProgress>{};
    final pendingPayloads = <PostgresChangePayload>[];
    var seeded = false;
    var hasSubscribedOnce = false;
    var cancelled = false;

    bool applyDelta(PostgresChangePayload payload) {
      if (payload.eventType == PostgresChangeEvent.delete) {
        final oldRecord = payload.oldRecord;
        final oldUserId = oldRecord['user_id'] as String?;
        if (oldUserId != null && oldUserId != userId) return false;
        final bookId = (oldRecord['book_id'] as num?)?.toInt();
        final chapterNumber = (oldRecord['chapter_number'] as num?)?.toInt();
        if (bookId != null && chapterNumber != null) {
          return progressByChapter.remove((bookId, chapterNumber)) != null;
        }
        return false;
      }

      final record = payload.newRecord;
      if (record.isEmpty || record['user_id'] != userId) return false;

      final item = ReadingProgress.fromJson(record);
      if (item.isRead) {
        progressByChapter[(item.bookId, item.chapterNumber)] = item;
        return true;
      }
      return progressByChapter.remove((item.bookId, item.chapterNumber)) !=
          null;
    }

    Future<void> cleanup() async {
      cancelled = true;
      final ch = channel;
      channel = null;
      if (ch != null) {
        try {
          await _supabase.removeChannel(ch);
        } catch (_) {}
      }
      if (!controller.isClosed) {
        await controller.close();
      }
    }

    Future<void> seedFromServer() async {
      try {
        final snapshot = await getAllProgressSnapshot(userId: userId);
        if (cancelled || controller.isClosed) return;

        progressByChapter.clear();
        for (final item in snapshot) {
          if (item.isRead) {
            progressByChapter[(item.bookId, item.chapterNumber)] = item;
          }
        }
        seeded = true;

        pendingPayloads.forEach(applyDelta);
        pendingPayloads.clear();

        controller.add(progressByChapter.values.toList());
      } catch (e, stack) {
        if (!cancelled && !controller.isClosed) {
          controller.addError(e, stack);
        }
        unawaited(cleanup());
      }
    }

    controller = StreamController<List<ReadingProgress>>(
      onListen: () {
        channel = _supabase
            .channel('user_progress_$userId')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'user_progress',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'user_id',
                value: userId,
              ),
              callback: (payload) {
                if (cancelled || controller.isClosed) return;
                if (!seeded) {
                  pendingPayloads.add(payload);
                  return;
                }
                if (applyDelta(payload)) {
                  controller.add(progressByChapter.values.toList());
                }
              },
            )
            .subscribe((status, [error]) {
          if (cancelled || controller.isClosed) return;
          switch (status) {
            case RealtimeSubscribeStatus.subscribed:
              if (hasSubscribedOnce) {
                unawaited(seedFromServer());
              }
              hasSubscribedOnce = true;
            case RealtimeSubscribeStatus.closed:
              unawaited(cleanup());
            case RealtimeSubscribeStatus.timedOut:
            case RealtimeSubscribeStatus.channelError:
              controller.addError(
                error ?? StateError('Realtime subscription ${status.name}'),
              );
              unawaited(cleanup());
          }
        });

        unawaited(seedFromServer());
      },
      onCancel: cleanup,
    );

    return controller.stream;
  }

  // Get Realtime Stream for a specific Book filtered in Postgres for userId.
  Stream<List<ReadingProgress>> getBookProgressStream(int bookId) {
    final userId = _currentUserId;
    if (userId.isEmpty) return Stream.value([]);

    return _supabase
        .from('user_progress')
        .stream(
          primaryKey: ['user_id', 'book_id', 'chapter_number'],
        )
        .eq('user_id', userId)
        .map((data) {
          return data
              .where(
                (row) => row['user_id'] == userId && row['book_id'] == bookId,
              )
              .map(ReadingProgress.fromJson)
              .toList();
        });
  }

  // 2. Toggle Chapter (Writes directly to Cloud)
  Future<void> toggleChapter(
    int bookId,
    int chapterNumber,
    bool isRead, {
    DateTime? readAt,
  }) async {
    final userId = _currentUserId;
    if (userId.isEmpty) return;

    final timestamp = (readAt ?? DateTime.now()).toUtc();

    await _supabase.from('user_progress').upsert(
      {
        'user_id': userId,
        'book_id': bookId,
        'chapter_number': chapterNumber,
        'is_read': isRead,
        'read_at': isRead ? timestamp.toIso8601String() : null,
      },
      onConflict: 'user_id,book_id,chapter_number',
    );
  }

  // Mark Entire Book as Read (Smart Version)
  // Only inserts chapters that are NOT already marked as read.
  Future<void> markBookAsRead(
    int bookId,
    int totalChapters, {
    DateTime? readAt,
  }) async {
    final userId = _currentUserId;
    if (userId.isEmpty) return;

    final now = (readAt ?? DateTime.now()).toUtc().toIso8601String();

    // Fetch which chapters are ALREADY read
    final existingData = await _supabase
        .from('user_progress')
        .select('chapter_number')
        .eq('user_id', userId)
        .eq('book_id', bookId)
        .eq('is_read', true);

    // Create a Set of chapters that are ALREADY DONE
    final finishedChapters =
        existingData.map((e) => e['chapter_number'] as int).toSet();

    // Identify which chapters need updating (Missing or False)
    final chaptersToUpdate = <int>[];
    final newInserts = <Map<String, dynamic>>[];

    for (var i = 1; i <= totalChapters; i++) {
      if (!finishedChapters.contains(i)) {
        chaptersToUpdate.add(i);
        newInserts.add({
          'user_id': userId,
          'book_id': bookId,
          'chapter_number': i,
          'is_read': true,
          'read_at': now,
        });
      }
    }

    if (chaptersToUpdate.isNotEmpty) {
      // NUCLEAR FIX: Delete the specific "false" rows first
      // This prevents the "Duplicate Key" error because we remove the conflict manually
      await _supabase.from('user_progress').delete().match({
        'user_id': userId,
        'book_id': bookId,
      }).inFilter('chapter_number', chaptersToUpdate);

      // Now we can safely INSERT because we know the slots are empty
      await _supabase.from('user_progress').insert(newInserts);
    }
  }

  // 3. Count Total Read
  Future<int> countTotalRead() async {
    final userId = _currentUserId;
    if (userId.isEmpty) return 0;

    final response = await _supabase
        .from('user_progress')
        .count()
        .eq('user_id', userId)
        .eq('is_read', true);

    return response;
  }

  // 4. Calculate Streak
  Future<int> getCurrentStreak() async {
    final snapshot = await getAllProgressSnapshot();
    if (snapshot.isEmpty) return 0;

    final uniqueDays = snapshot
        .where((p) => p.isRead && p.readAt != null)
        .map((p) => p.readAt!.toLocal())
        .map((dt) => DateTime(dt.year, dt.month, dt.day))
        .toSet()
        .toList()
      ..sort((a, b) => b.compareTo(a));

    if (uniqueDays.isEmpty) return 0;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = DateTime(today.year, today.month, today.day - 1);

    if (uniqueDays.first != today && uniqueDays.first != yesterday) {
      return 0;
    }

    var streak = 0;
    var targetDate = uniqueDays.first;

    for (final day in uniqueDays) {
      if (day == targetDate) {
        streak++;
        targetDate =
            DateTime(targetDate.year, targetDate.month, targetDate.day - 1);
      } else {
        break;
      }
    }
    return streak;
  }

  /// Fetches all read chapters for [userId] (or current user) across paginated
  /// ranges so accounts with >1,000 read chapters are never truncated by
  /// PostgREST's default 1,000-row response limit.
  Future<List<ReadingProgress>> getAllProgressSnapshot({String? userId}) async {
    final effectiveUserId = userId ?? _currentUserId;
    if (effectiveUserId.isEmpty) return [];

    final allRows = <ReadingProgress>[];
    var offset = 0;

    while (true) {
      final response = await _supabase
          .from('user_progress')
          .select()
          .eq('user_id', effectiveUserId)
          .eq('is_read', true)
          .order('book_id', ascending: true)
          .order('chapter_number', ascending: true)
          .range(offset, offset + _pageSize - 1);

      final page = response as List<dynamic>;
      for (final row in page) {
        allRows.add(ReadingProgress.fromJson(row as Map<String, dynamic>));
      }

      if (page.length < _pageSize) break;
      offset += _pageSize;
    }

    return allRows;
  }
}
