import 'package:flutter_test/flutter_test.dart';
import 'package:verso/features/auth/models/saved_account.dart';

void main() {
  group('SavedAccount', () {
    final lastActive = DateTime.utc(2027, 1, 1, 6, 30);

    test('toJson omits refreshToken by default and includes it when requested',
        () {
      final account = SavedAccount(
        userId: 'user-1',
        email: 'reader@example.com',
        displayName: 'Reader',
        avatarUrl: 'https://example.com/avatar.png',
        refreshToken: 'secret-token',
        lastActive: lastActive,
      );

      final publicJson = account.toJson();
      expect(publicJson.containsKey('refreshToken'), isFalse);
      expect(publicJson['userId'], 'user-1');
      expect(publicJson['avatarUrl'], 'https://example.com/avatar.png');

      final fullJson = account.toJson(includeRefreshToken: true);
      expect(fullJson['refreshToken'], 'secret-token');

      final restored = SavedAccount.fromJson(fullJson);
      expect(restored, account);
      expect(restored.hashCode, account.hashCode);
    });

    test('fromJson handles missing, null, and invalid optional fields', () {
      final before = DateTime.now();
      final fromEmpty = SavedAccount.fromJson(const {});
      final after = DateTime.now();

      expect(fromEmpty.userId, '');
      expect(fromEmpty.email, '');
      expect(fromEmpty.displayName, '');
      expect(fromEmpty.avatarUrl, isNull);
      expect(fromEmpty.refreshToken, '');
      expect(
        fromEmpty.lastActive.isAfter(
          before.subtract(const Duration(seconds: 1)),
        ),
        isTrue,
      );
      expect(
        fromEmpty.lastActive.isBefore(after.add(const Duration(seconds: 1))),
        isTrue,
      );

      final fromInvalidDate = SavedAccount.fromJson(const {
        'userId': 'user-2',
        'email': null,
        'avatarUrl': null,
        'lastActive': 'not-a-date',
      });
      expect(fromInvalidDate.userId, 'user-2');
      expect(fromInvalidDate.email, '');
      expect(fromInvalidDate.avatarUrl, isNull);
    });

    test('copyWith overrides only provided fields', () {
      final original = SavedAccount(
        userId: 'user-1',
        email: 'reader@example.com',
        displayName: 'Reader',
        refreshToken: 'token-1',
        lastActive: lastActive,
      );

      final updated = original.copyWith(
        displayName: 'Updated Reader',
        avatarUrl: 'https://example.com/new.png',
      );

      expect(updated.userId, original.userId);
      expect(updated.email, original.email);
      expect(updated.displayName, 'Updated Reader');
      expect(updated.avatarUrl, 'https://example.com/new.png');
      expect(updated.refreshToken, original.refreshToken);
      expect(updated.lastActive, original.lastActive);
      expect(updated == original, isFalse);
    });
  });
}
