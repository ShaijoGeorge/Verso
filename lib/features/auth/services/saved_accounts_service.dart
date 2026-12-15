import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:verso/features/auth/models/saved_account.dart';

part 'saved_accounts_service.g.dart';

class SavedAccountsService {
  SavedAccountsService({FlutterSecureStorage? secureStorage})
      : _secureStorage = secureStorage ??
            const FlutterSecureStorage(
              iOptions:
                  IOSOptions(accessibility: KeychainAccessibility.first_unlock),
            );

  final FlutterSecureStorage _secureStorage;

  // Auth events can arrive while a manual save is still in progress. Refresh
  // tokens rotate on every use, so allowing those writes to overlap can let an
  // older event overwrite the freshly rotated token. Keep all saved-account
  // storage operations in their invocation order.
  Future<void> _operationTail = Future<void>.value();

  static const _kSavedAccountsKey = 'verso_saved_accounts_list';
  static const _kTokenKeyPrefix = 'verso_refresh_token_';

  String _tokenKey(String userId) => '$_kTokenKeyPrefix$userId';

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final result = _operationTail.then((_) => operation());
    _operationTail = result.then<void>(
      (_) {},
      onError: (_, __) {},
    );
    return result;
  }

  /// Retrieves all saved accounts stored on this device.
  ///
  /// Profile metadata is read from SharedPreferences, while sensitive
  /// refresh tokens are loaded from hardware-backed secure storage.
  /// If any legacy plaintext tokens exist in SharedPreferences, they are
  /// automatically migrated to secure storage and stripped from SharedPreferences.
  Future<List<SavedAccount>> getSavedAccounts() => _enqueue(_getSavedAccounts);

  Future<List<SavedAccount>> _getSavedAccounts() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kSavedAccountsKey);
    if (raw == null || raw.isEmpty) return [];

    try {
      final list = json.decode(raw) as List<dynamic>;
      final accounts = <SavedAccount>[];
      var needsSanitization = false;

      for (final item in list) {
        final acc = SavedAccount.fromJson(item as Map<String, dynamic>);
        if (acc.userId.isEmpty) continue;

        // 1. Fetch token from hardware-backed secure storage
        String? token;
        try {
          token = await _secureStorage.read(key: _tokenKey(acc.userId));
        } catch (_) {
          token = null;
        }

        // 2. Backward compatibility & migration:
        // If secure storage doesn't have it yet, check if legacy SharedPreferences JSON had it.
        if ((token == null || token.isEmpty) && acc.refreshToken.isNotEmpty) {
          token = acc.refreshToken;
          try {
            await _secureStorage.write(
              key: _tokenKey(acc.userId),
              value: token,
            );
            needsSanitization = true;
          } catch (_) {
            // Keep legacy token usable if hardware keystore fails on this device
          }
        } else if (acc.refreshToken.isNotEmpty) {
          // If SharedPreferences still has plaintext token even though secure storage has it,
          // mark for sanitization to strip it from SharedPreferences.
          needsSanitization = true;
        }

        if (token != null && token.isNotEmpty) {
          accounts.add(acc.copyWith(refreshToken: token));
        }
      }

      // If any accounts had plaintext tokens in SharedPreferences, rewrite SharedPreferences
      // without tokens (toJson() excludes refreshToken by default).
      if (needsSanitization) {
        final sanitizedRaw =
            json.encode(accounts.map((a) => a.toJson()).toList());
        await prefs.setString(_kSavedAccountsKey, sanitizedRaw);
      }

      return accounts;
    } catch (_) {
      return [];
    }
  }

  /// Saves or updates a saved account on this device.
  Future<void> saveOrUpdateAccount(SavedAccount account) =>
      _enqueue(() => _saveOrUpdateAccount(account));

  Future<void> _saveOrUpdateAccount(SavedAccount account) async {
    if (account.userId.isEmpty || account.refreshToken.isEmpty) return;

    // 1. Save sensitive refresh token to hardware-backed secure storage
    try {
      await _secureStorage.write(
        key: _tokenKey(account.userId),
        value: account.refreshToken,
      );
    } catch (_) {
      return;
    }

    // 2. Save profile metadata to SharedPreferences (toJson() excludes refreshToken)
    final prefs = await SharedPreferences.getInstance();
    final existing = await _getSavedAccounts();
    final updated = <SavedAccount>[];
    var found = false;

    for (final acc in existing) {
      if (acc.userId == account.userId) {
        // Update with new tokens and profile metadata
        updated.add(account);
        found = true;
      } else {
        updated.add(acc);
      }
    }

    if (!found) {
      updated.add(account);
    }

    final raw = json.encode(updated.map((a) => a.toJson()).toList());
    await prefs.setString(_kSavedAccountsKey, raw);
  }

  /// Convenience method to sync from a Supabase [Session].
  Future<void> syncCurrentSession(Session session) {
    final user = session.user;
    final refreshToken = session.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) return Future.value();

    return _enqueue(() async {
      final existing = await _getSavedAccounts();
      SavedAccount? existingAccount;
      for (final acc in existing) {
        if (acc.userId == user.id) {
          existingAccount = acc;
          break;
        }
      }

      final preferredName =
          (user.userMetadata?['preferred_name'] as String?)?.trim();
      final metadataName = (user.userMetadata?['full_name'] as String? ??
              user.userMetadata?['name'] as String?)
          ?.trim();
      final emailPrefix = user.email?.split('@').first;
      final existingDisplayName = existingAccount?.displayName.trim();

      String displayName;
      if (preferredName != null && preferredName.isNotEmpty) {
        displayName = preferredName;
      } else if (existingDisplayName != null &&
          existingDisplayName.isNotEmpty &&
          existingDisplayName != emailPrefix) {
        // Preserve a previously stored name until preferred_name is synced,
        // preventing Google OAuth claims on AuthChangeEvent.signedIn from
        // overwriting an existing user's saved display name.
        displayName = existingDisplayName;
      } else if (metadataName != null && metadataName.isNotEmpty) {
        displayName = metadataName;
      } else {
        displayName = emailPrefix ?? 'User';
      }

      final account = SavedAccount(
        userId: user.id,
        email: user.email ?? '',
        displayName: displayName,
        avatarUrl: user.userMetadata?['avatar_url'] as String?,
        refreshToken: refreshToken,
        lastActive: DateTime.now(),
      );

      await _saveOrUpdateAccount(account);
    });
  }

  /// Removes an account completely from this device.
  Future<void> removeAccount(String userId) =>
      _enqueue(() => _removeAccount(userId));

  Future<void> _removeAccount(String userId) async {
    if (userId.isEmpty) return;

    // 1. Delete token from secure storage
    try {
      await _secureStorage.delete(key: _tokenKey(userId));
    } catch (_) {
      // Ignore secure storage deletion errors and still remove from SharedPreferences
    }

    // 2. Remove from SharedPreferences
    final prefs = await SharedPreferences.getInstance();
    final existing = await _getSavedAccounts();
    final updated = existing.where((acc) => acc.userId != userId).toList();
    final raw = json.encode(updated.map((a) => a.toJson()).toList());
    await prefs.setString(_kSavedAccountsKey, raw);
  }

  /// Updates the last active timestamp for an account.
  Future<void> touchAccount(String userId) =>
      _enqueue(() => _touchAccount(userId));

  Future<void> _touchAccount(String userId) async {
    final existing = await _getSavedAccounts();
    final index = existing.indexWhere((acc) => acc.userId == userId);
    if (index != -1) {
      existing[index] = existing[index].copyWith(lastActive: DateTime.now());
      final prefs = await SharedPreferences.getInstance();
      final raw = json.encode(existing.map((a) => a.toJson()).toList());
      await prefs.setString(_kSavedAccountsKey, raw);
    }
  }
}

@Riverpod(keepAlive: true)
SavedAccountsService savedAccountsService(Ref ref) {
  return SavedAccountsService();
}

@riverpod
class SavedAccountsList extends _$SavedAccountsList {
  static int compareAccounts(
    SavedAccount a,
    SavedAccount b,
    String? currentUserId,
  ) {
    if (a.userId == b.userId) return 0;
    if (a.userId == currentUserId) return -1;
    if (b.userId == currentUserId) return 1;
    final dateComp = b.lastActive.compareTo(a.lastActive);
    if (dateComp != 0) return dateComp;
    return a.userId.compareTo(b.userId);
  }

  @override
  Future<List<SavedAccount>> build() async {
    final service = ref.watch(savedAccountsServiceProvider);
    final accounts = await service.getSavedAccounts();

    // Sort: current user first, then by lastActive descending
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
    accounts.sort((a, b) => compareAccounts(a, b, currentUserId));

    return accounts;
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final service = ref.read(savedAccountsServiceProvider);
      final accounts = await service.getSavedAccounts();
      final currentUserId = Supabase.instance.client.auth.currentUser?.id;
      accounts.sort((a, b) => compareAccounts(a, b, currentUserId));
      return accounts;
    });
  }

  Future<void> removeAccount(String userId) async {
    final service = ref.read(savedAccountsServiceProvider);
    await service.removeAccount(userId);
    await refresh();
  }
}
