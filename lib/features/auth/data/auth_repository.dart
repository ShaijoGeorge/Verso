import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:verso/core/constants.dart';
import 'package:verso/features/auth/services/saved_accounts_service.dart';

/// Normalized credential payload obtained from Google Sign-In.
class GoogleIdCredentials {
  const GoogleIdCredentials({
    required this.idToken,
    this.email,
    this.displayName,
  });

  final String idToken;
  final String? email;
  final String? displayName;
}

/// Typed exception representing user cancellation, configuration issues, or
/// safe identity-linking rejections during Google Sign-In.
class GoogleAuthFlowException implements Exception {
  const GoogleAuthFlowException(
    this.message, {
    this.isCancellation = false,
    this.isConfigurationError = false,
    this.isAccountConflict = false,
  });

  final String message;
  final bool isCancellation;
  final bool isConfigurationError;
  final bool isAccountConflict;

  @override
  String toString() => message;
}

typedef GoogleCredentialProvider = Future<GoogleIdCredentials?> Function({
  bool forceAccountSelection,
});

class AuthRepository {
  AuthRepository(
    this._supabase, {
    SavedAccountsService? savedAccountsService,
    GoogleCredentialProvider? googleCredentialProvider,
    Future<void> Function()? googleSignOutHandler,
    Future<bool> Function()? googleInitHandler,
  })  : _savedAccountsService = savedAccountsService,
        _googleCredentialProvider = googleCredentialProvider,
        _googleSignOutHandler = googleSignOutHandler,
        _googleInitHandler = googleInitHandler {
    _initPendingEmail();
  }

  final SupabaseClient _supabase;
  final SavedAccountsService? _savedAccountsService;
  final GoogleCredentialProvider? _googleCredentialProvider;
  final Future<void> Function()? _googleSignOutHandler;
  final Future<bool> Function()? _googleInitHandler;

  static String? _nonEmpty(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Resolves the user's display name, prioritizing `preferred_name` so
  /// third-party OAuth claims never override an existing Verso profile name.
  static String resolveDisplayName(User? user, {String fallback = ''}) {
    final meta = user?.userMetadata;
    return _nonEmpty(meta?['preferred_name']) ??
        _nonEmpty(meta?['full_name']) ??
        _nonEmpty(meta?['name']) ??
        fallback;
  }

  static Future<bool>? _googleInitFuture;
  static bool _googleInitialized = false;

  static const _pendingEmailKey = 'pending_email_change';
  String? _pendingEmail;

  /// Cached pending email change for synchronous access in router guards
  String? get pendingEmail => _pendingEmail;

  Future<void> _initPendingEmail() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _pendingEmail = prefs.getString(_pendingEmailKey);
    } catch (_) {}
  }

  Future<void> savePendingEmailChange(String newEmail) async {
    _pendingEmail = newEmail;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_pendingEmailKey, newEmail);
    } catch (_) {}
  }

  Future<String?> getPendingEmailChange() async {
    if (_pendingEmail != null) return _pendingEmail;
    try {
      final prefs = await SharedPreferences.getInstance();
      return _pendingEmail = prefs.getString(_pendingEmailKey);
    } catch (_) {
      return null;
    }
  }

  Future<void> clearPendingEmailChange() async {
    _pendingEmail = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_pendingEmailKey);
    } catch (_) {}
  }

  // Get the current user (if logged in)
  User? get currentUser => _supabase.auth.currentUser;

  // Listen to auth changes (Logged In <-> Logged Out)
  Stream<AuthState> get authStateChanges => _supabase.auth.onAuthStateChange;

  // Sign Up
  Future<void> signUp(String email, String password, String username) async {
    try {
      final trimmedName = username.trim();
      await _supabase.auth.signUp(
        email: email,
        password: password,
        data: {
          'full_name': trimmedName,
          'preferred_name': trimmedName,
        }, // We store the name in metadata
      );
    } catch (e) {
      rethrow;
    }
  }

  // Sign In (This was missing before)
  Future<void> signIn(String email, String password) async {
    try {
      final response = await _supabase.auth.signInWithPassword(
        email: email,
        password: password,
      );
      await _backfillPreferredNameIfMissing(response.user);
    } catch (e) {
      rethrow;
    }
  }

  Future<void> _backfillPreferredNameIfMissing(User? user) async {
    if (user == null) return;
    final meta = user.userMetadata;
    if (_nonEmpty(meta?['preferred_name']) != null) return;
    final existingName =
        _nonEmpty(meta?['full_name']) ?? _nonEmpty(meta?['name']);
    if (existingName == null) return;

    try {
      await _supabase.auth.updateUser(
        UserAttributes(data: {'preferred_name': existingName}),
      );
    } catch (_) {
      // Non-fatal backfill; never block password sign-in
    }
  }

  /// Ensures `GoogleSignIn.instance` is initialized once with platform-safe
  /// client identifiers. Returns `true` when ready, or `false` if Web client
  /// configuration is missing.
  Future<bool> ensureGoogleInitialized() {
    final handler = _googleInitHandler;
    if (handler != null) {
      return handler();
    }
    return _googleInitFuture ??= _initializeGoogleSignIn();
  }

  Future<bool> _initializeGoogleSignIn() async {
    try {
      final webClientId = AppConstants.googleWebClientId.trim();
      final iosClientId = AppConstants.googleIosClientId.trim();

      if (kIsWeb) {
        // `serverClientId` is unsupported on Web; `clientId` comes from env or
        // `<meta name="google-signin-client_id" ...>` in web/index.html.
        await GoogleSignIn.instance.initialize(
          clientId: webClientId.isNotEmpty ? webClientId : null,
        );
      } else if (defaultTargetPlatform == TargetPlatform.android) {
        // Android uses `serverClientId` (from env or google-services.json).
        await GoogleSignIn.instance.initialize(
          serverClientId: webClientId.isNotEmpty ? webClientId : null,
        );
      } else {
        await GoogleSignIn.instance.initialize(
          clientId: iosClientId.isNotEmpty ? iosClientId : null,
          serverClientId: webClientId.isNotEmpty ? webClientId : null,
        );
      }
      _googleInitialized = true;
      return true;
    } catch (_) {
      if (!kIsWeb) {
        _googleInitFuture = null;
      }
      _googleInitialized = false;
      return false;
    }
  }

  /// Signs in (or links/creates a user via Supabase Auth's native ID token
  /// flow) using the official `google_sign_in` plugin on Android and iOS.
  Future<AuthResponse> signInWithGoogle({
    bool forceAccountSelection = false,
  }) async {
    final GoogleIdCredentials credentials;
    final customProvider = _googleCredentialProvider;

    if (customProvider != null) {
      final provided = await customProvider(
        forceAccountSelection: forceAccountSelection,
      );
      if (provided == null) {
        throw const GoogleAuthFlowException(
          'Google sign-in was canceled.',
          isCancellation: true,
        );
      }
      credentials = provided;
    } else {
      final initialized = await ensureGoogleInitialized();
      if (!initialized) {
        throw const GoogleAuthFlowException(
          'Google Sign-In is not configured for this build yet.',
          isConfigurationError: true,
        );
      }

      if (!GoogleSignIn.instance.supportsAuthenticate()) {
        throw const GoogleAuthFlowException(
          'Please use the Google Sign-In button shown on screen.',
          isConfigurationError: true,
        );
      }

      if (forceAccountSelection) {
        await _signOutGoogleSafely();
      }

      final GoogleSignInAccount googleUser;
      try {
        googleUser = await GoogleSignIn.instance.authenticate();
      } on GoogleSignInException catch (e) {
        throw _mapGooglePluginException(e);
      }

      final idToken = googleUser.authentication.idToken;
      if (idToken == null || idToken.trim().isEmpty) {
        throw const GoogleAuthFlowException(
          'Google did not return an ID token. Check that your Web Client ID is configured.',
          isConfigurationError: true,
        );
      }

      credentials = GoogleIdCredentials(
        idToken: idToken,
        email: googleUser.email,
        displayName: googleUser.displayName,
      );
    }

    return signInWithGoogleIdToken(
      credentials.idToken,
      googleDisplayName: credentials.displayName,
    );
  }

  /// Completes Supabase authentication with a verified Google [idToken].
  ///
  /// Uses Supabase Auth's `signInWithIdToken` so existing email/password users
  /// sharing a verified Google email retain their original `user.id`,
  /// profile name, metadata, and progress via automatic identity linking.
  Future<AuthResponse> signInWithGoogleIdToken(
    String idToken, {
    String? googleDisplayName,
  }) async {
    final trimmedToken = idToken.trim();
    if (trimmedToken.isEmpty) {
      throw const GoogleAuthFlowException(
        'Google did not return an ID token.',
        isConfigurationError: true,
      );
    }

    final preAuthUser = _supabase.auth.currentUser;
    final preLoginSavedNames = await _loadSavedDisplayNames();

    try {
      final response = await _supabase.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: trimmedToken,
      );
      final user = response.user;
      if (response.session == null || user == null) {
        throw const GoogleAuthFlowException(
          'Could not complete sign-in with Google. Please try again.',
        );
      }
      return await _preserveOrInitializeDisplayName(
        response,
        preAuthUser: preAuthUser,
        preLoginSavedNames: preLoginSavedNames,
        googleDisplayName: googleDisplayName,
      );
    } on AuthException catch (e) {
      final code = e.code?.toLowerCase();
      final msgLower = e.message.toLowerCase();

      if (e is AuthRetryableFetchException ||
          msgLower.contains('failed host lookup') ||
          msgLower.contains('socketexception')) {
        rethrow;
      }

      if (code == 'identity_already_exists' ||
          code == 'email_conflict_identity_not_deletable' ||
          code == 'email_exists' ||
          code == 'manual_linking_disabled' ||
          msgLower.contains('identity is already linked') ||
          msgLower.contains('email_exists') ||
          msgLower.contains('manual linking')) {
        throw const GoogleAuthFlowException(
          'This Google account could not be automatically linked to your '
          'existing Verso account. Please sign in with your email and '
          'password instead so your existing account stays safe.',
          isAccountConflict: true,
        );
      }

      if (code == 'provider_disabled' ||
          msgLower.contains('provider is not enabled')) {
        throw const GoogleAuthFlowException(
          'Google Sign-In is not enabled on the authentication server.',
          isConfigurationError: true,
        );
      }

      rethrow;
    }
  }

  GoogleAuthFlowException _mapGooglePluginException(GoogleSignInException e) {
    return switch (e.code) {
      GoogleSignInExceptionCode.canceled ||
      GoogleSignInExceptionCode.interrupted =>
        const GoogleAuthFlowException(
          'Google sign-in was canceled.',
          isCancellation: true,
        ),
      GoogleSignInExceptionCode.clientConfigurationError ||
      GoogleSignInExceptionCode.providerConfigurationError =>
        const GoogleAuthFlowException(
          'Google Sign-In is not configured properly for this build yet.',
          isConfigurationError: true,
        ),
      GoogleSignInExceptionCode.uiUnavailable => const GoogleAuthFlowException(
          'Unable to open Google Sign-In right now. Please try again.',
        ),
      _ => GoogleAuthFlowException(
          e.description?.trim().isNotEmpty ?? false
              ? e.description!.trim()
              : 'Google Sign-In failed. Please try again.',
        ),
    };
  }

  Future<void> _signOutGoogleSafely() async {
    try {
      final handler = _googleSignOutHandler;
      if (handler != null) {
        await handler();
        return;
      }
      if (_googleInitialized) {
        await GoogleSignIn.instance.signOut();
      }
    } catch (_) {
      // Best-effort cleanup only; never block Supabase sign-out or switch-account
    }
  }

  // Sign Out
  Future<void> signOut({SignOutScope scope = SignOutScope.global}) async {
    try {
      await _supabase.auth.signOut(scope: scope);
    } finally {
      await _signOutGoogleSafely();
    }
  }

  // --- NEW METHODS FOR PROFESSIONAL AUTH ---

  Future<void> resetPassword(String email) async {
    try {
      // This sends the email with a link like: verso://reset-callback
      await _supabase.auth.resetPasswordForEmail(
        email,
        redirectTo: AppConstants.resetCallbackUrl,
      );
    } catch (e) {
      rethrow;
    }
  }

  // Update Email
  Future<void> updateEmail(String newEmail) async {
    try {
      await savePendingEmailChange(newEmail);
      await _supabase.auth.updateUser(
        UserAttributes(email: newEmail),
        emailRedirectTo: AppConstants.resetCallbackUrl,
      );
    } catch (e) {
      await clearPendingEmailChange();
      rethrow;
    }
  }

  // Update Password
  Future<void> updatePassword(String newPassword) async {
    try {
      await _supabase.auth.updateUser(UserAttributes(password: newPassword));
    } catch (e) {
      rethrow;
    }
  }

  Future<Map<String, String>> _loadSavedDisplayNames() async {
    final service = _savedAccountsService;
    if (service == null) return const {};
    try {
      final accounts = await service.getSavedAccounts();
      return {
        for (final acc in accounts)
          if (acc.userId.isNotEmpty && acc.displayName.trim().isNotEmpty)
            acc.userId: acc.displayName.trim(),
      };
    } catch (_) {
      return const {};
    }
  }

  Future<AuthResponse> _preserveOrInitializeDisplayName(
    AuthResponse response, {
    required User? preAuthUser,
    required Map<String, String> preLoginSavedNames,
    required String? googleDisplayName,
  }) async {
    final user = response.user;
    if (user == null) return response;

    final meta = user.userMetadata;
    final cleanGoogleName = _nonEmpty(googleDisplayName);

    var existingName = _nonEmpty(meta?['preferred_name']);

    if (existingName == null &&
        preAuthUser != null &&
        preAuthUser.id == user.id) {
      existingName = _nonEmpty(preAuthUser.userMetadata?['preferred_name']) ??
          _nonEmpty(preAuthUser.userMetadata?['full_name']) ??
          _nonEmpty(preAuthUser.userMetadata?['name']);
    }

    if (existingName == null) {
      for (final identity in user.identities ?? const <UserIdentity>[]) {
        if (identity.provider.toLowerCase() == 'google') continue;
        final data = identity.identityData;
        final nonGoogleName = _nonEmpty(data?['preferred_name']) ??
            _nonEmpty(data?['full_name']) ??
            _nonEmpty(data?['name']);
        if (nonGoogleName != null) {
          existingName = nonGoogleName;
          break;
        }
      }
    }

    if (existingName == null) {
      final savedName = _nonEmpty(preLoginSavedNames[user.id]);
      final emailPrefix = user.email?.split('@').first;
      if (savedName != null && savedName != emailPrefix) {
        existingName = savedName;
      }
    }

    // If the server preserved a full_name distinct from Google's display name,
    // keep that existing name rather than letting Google overwrite it.
    if (existingName == null) {
      final serverFullName = _nonEmpty(meta?['full_name']);
      if (cleanGoogleName != null &&
          serverFullName != null &&
          serverFullName != cleanGoogleName) {
        existingName = serverFullName;
      }
    }

    final targetName = existingName ??
        cleanGoogleName ??
        _nonEmpty(meta?['full_name']) ??
        _nonEmpty(meta?['name']);

    if (targetName == null) return response;

    final needsSync = meta?['full_name'] != targetName ||
        meta?['preferred_name'] != targetName;
    if (!needsSync) return response;

    try {
      final updated = await _supabase.auth.updateUser(
        UserAttributes(
          data: {
            'full_name': targetName,
            'preferred_name': targetName,
          },
        ),
      );
      return AuthResponse(
        session: _supabase.auth.currentSession ?? response.session,
        user: updated.user ?? _supabase.auth.currentUser ?? response.user,
      );
    } catch (_) {
      // Never block sign-in if metadata sync transiently fails.
      return response;
    }
  }

  /// Merges [data] into the current user's metadata without overwriting
  /// existing fields (e.g. full_name set during sign-up is preserved).
  /// Safe to call even if the user isn't logged in - it's a no-op then.
  Future<void> updateUserMetadata(Map<String, dynamic> data) async {
    if (_supabase.auth.currentUser == null) return;

    final payload = Map<String, dynamic>.from(data);
    if (payload.containsKey('full_name') &&
        !payload.containsKey('preferred_name')) {
      final explicitName = _nonEmpty(payload['full_name']);
      if (explicitName != null) {
        payload['preferred_name'] = explicitName;
      }
    }

    try {
      // Supabase merges the new map into existing metadata - safe, non-destructive
      await _supabase.auth.updateUser(UserAttributes(data: payload));
    } catch (e) {
      rethrow;
    }
  }

  /// Syncs the user's selected Bible canon ('catholic', 'protestant', 'orthodox')
  /// to Supabase cloud. Updates user_metadata and attempts updating 'profiles'
  /// table if one exists.
  Future<void> syncCanonToCloud(String canonType) async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    // 1. Sync to Supabase Auth user_metadata (default for Verso)
    await updateUserMetadata({'canon_type': canonType});

    // 2. Also attempt updating 'profiles' table if it exists in Supabase
    try {
      await _supabase
          .from('profiles')
          .update({'canon_type': canonType}).eq('id', user.id);
    } catch (_) {
      // Ignore if profiles table does not exist
    }
  }

  // Verify user identity before sensitive changes ---
  Future<void> reauthenticate(String currentPassword) async {
    final email = _supabase.auth.currentUser?.email;
    if (email == null) throw Exception('User not logged in');

    try {
      // Attempt to sign in. If it throws, the password is wrong.
      await _supabase.auth.signInWithPassword(
        email: email,
        password: currentPassword,
      );
    } catch (e) {
      rethrow;
    }
  }

  /// Permanently deletes the current user's account and all associated records
  /// by calling the Supabase `delete_user_account` RPC function, then clears
  /// local session credentials.
  Future<void> deleteAccount() async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('User not logged in');

    try {
      // 1. Invoke the database RPC function to delete user and cascade records
      await _supabase.rpc<void>('delete_user_account');

      // 2. Clear any pending email change state
      await clearPendingEmailChange();

      // 3. Clear local session tokens
      await _supabase.auth.signOut();
    } catch (e) {
      rethrow;
    }
  }
}
