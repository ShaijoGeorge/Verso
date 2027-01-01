import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verso/data/local/app_database.dart';

void main() {
  group('AppDatabase', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    test('uses schema version 2 and creates all tables', () async {
      expect(db.schemaVersion, 2);

      final rows = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table'",
          )
          .get();
      final tableNames = rows.map((r) => r.read<String>('name')).toSet();

      expect(tableNames, contains('cached_progress'));
      expect(tableNames, contains('offline_write_queue'));
      expect(tableNames, contains('user_settings'));
    });

    test('round-trips local canon updates', () async {
      expect(await db.getLocalCanon(), isNull);

      await db.updateLocalCanon('protestant');
      expect(await db.getLocalCanon(), 'protestant');

      await db.updateLocalCanon('orthodox');
      expect(await db.getLocalCanon(), 'orthodox');
    });

    test('round-trips cached_progress rows including null readAt', () async {
      final readTime = DateTime(2026, 12, 31, 6, 30);

      await db.into(db.cachedProgress).insert(
            CachedProgressCompanion.insert(
              userId: 'user-1',
              bookId: 1,
              chapterNumber: 1,
              isRead: const Value(true),
              readAt: Value(readTime),
            ),
          );
      await db.into(db.cachedProgress).insert(
            CachedProgressCompanion.insert(
              userId: 'user-1',
              bookId: 1,
              chapterNumber: 2,
            ),
          );

      final rows = await (db.select(db.cachedProgress)
            ..orderBy([(t) => OrderingTerm.asc(t.chapterNumber)]))
          .get();

      expect(rows, hasLength(2));
      expect(rows[0].userId, 'user-1');
      expect(rows[0].isRead, isTrue);
      expect(rows[0].readAt, readTime);

      expect(rows[1].chapterNumber, 2);
      expect(rows[1].isRead, isFalse);
      expect(rows[1].readAt, isNull);
    });

    test('preserves FIFO autoincrement order in offline_write_queue', () async {
      await db.into(db.offlineWriteQueue).insert(
            OfflineWriteQueueCompanion.insert(
              type: 'toggle',
              bookId: 1,
              chapterNumber: const Value(1),
              isRead: const Value(true),
            ),
          );
      await db.into(db.offlineWriteQueue).insert(
            OfflineWriteQueueCompanion.insert(
              type: 'mark_book',
              bookId: 2,
              totalChapters: const Value(40),
            ),
          );

      final rows = await (db.select(db.offlineWriteQueue)
            ..orderBy([(t) => OrderingTerm.asc(t.id)]))
          .get();

      expect(rows, hasLength(2));
      expect(rows[0].id, lessThan(rows[1].id));
      expect(rows[0].type, 'toggle');
      expect(rows[0].totalChapters, isNull);
      expect(rows[1].type, 'mark_book');
      expect(rows[1].chapterNumber, isNull);
      expect(rows[1].isRead, isNull);
      expect(rows[1].totalChapters, 40);
    });
  });

  group('AppDatabase migrations', () {
    test('upgrades schema v1 user_settings table by adding canon_type',
        () async {
      final legacyDb = AppDatabase(
        NativeDatabase.memory(
          setup: (rawDb) {
            rawDb.execute(
              'CREATE TABLE user_settings (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT);',
            );
            rawDb.execute('INSERT INTO user_settings (id) VALUES (1);');
            rawDb.execute('PRAGMA user_version = 1;');
          },
        ),
      );
      addTearDown(legacyDb.close);

      expect(await legacyDb.getLocalCanon(), 'catholic');

      await legacyDb.updateLocalCanon('protestant');
      expect(await legacyDb.getLocalCanon(), 'protestant');
    });

    test('upgrades schema v1 when user_settings table is missing', () async {
      final legacyDb = AppDatabase(
        NativeDatabase.memory(
          setup: (rawDb) {
            rawDb.execute('PRAGMA user_version = 1;');
          },
        ),
      );
      addTearDown(legacyDb.close);

      expect(await legacyDb.getLocalCanon(), isNull);

      await legacyDb.updateLocalCanon('orthodox');
      expect(await legacyDb.getLocalCanon(), 'orthodox');
    });
  });
}
