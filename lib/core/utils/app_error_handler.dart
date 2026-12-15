import 'dart:io';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:verso/features/auth/data/auth_repository.dart';

abstract class CrashReporter {
  Future<void> init();
  Future<void> recordError(
    Object error,
    StackTrace? stack, {
    String? reason,
    bool fatal = false,
    Map<String, dynamic>? extra,
  });
  void logBreadcrumb(String message, {String? category});
  void setUserContext({required String id, String? email});
}

class AppErrorHandler {
  static String getMessage(Object error) {
    if (error is GoogleAuthFlowException) {
      return error.message;
    }

    if (error is GoogleSignInException) {
      return switch (error.code) {
        GoogleSignInExceptionCode.canceled ||
        GoogleSignInExceptionCode.interrupted =>
          'Google sign-in was canceled.',
        GoogleSignInExceptionCode.clientConfigurationError ||
        GoogleSignInExceptionCode.providerConfigurationError =>
          'Google Sign-In is not configured for this build yet.',
        GoogleSignInExceptionCode.uiUnavailable =>
          'Unable to open Google Sign-In right now. Please try again.',
        _ => error.description?.trim().isNotEmpty ?? false
            ? error.description!.trim()
            : 'Google Sign-In failed. Please try again.',
      };
    }

    if (error is AuthException) {
      final msgLower = error.message.toLowerCase();
      final code = error.code?.toLowerCase();
      if (error is AuthRetryableFetchException ||
          msgLower.contains('failed host lookup') ||
          msgLower.contains('network')) {
        return 'No internet connection. Please check your network.';
      }
      // Supabase specific Auth errors
      if (error.message.contains('Invalid login credentials')) {
        return 'Incorrect email or password. Please try again.';
      }
      if (error.message.contains('User already registered')) {
        return 'This email is already in use. Try logging in.';
      }
      if (code == 'identity_already_exists' ||
          code == 'email_conflict_identity_not_deletable' ||
          code == 'email_exists' ||
          code == 'manual_linking_disabled' ||
          msgLower.contains('identity is already linked') ||
          msgLower.contains('email_exists') ||
          msgLower.contains('manual linking')) {
        return 'This Google account could not be automatically linked to your '
            'existing Verso account. Please sign in with your email and '
            'password instead.';
      }
      if (code == 'provider_disabled' ||
          msgLower.contains('provider is not enabled')) {
        return 'Google Sign-In is not enabled in the authentication server settings.';
      }
      return error.message; // Fallback to Supabase's message (usually readable)
    }

    if (error is SocketException ||
        error.toString().contains('SocketException') ||
        error.toString().contains('AuthRetryableFetchException')) {
      return 'No internet connection. Please check your network.';
    }

    if (error is FormatException) {
      return 'Invalid data format received.';
    }

    // Default cleanup for generic Dart exceptions
    var msg = error.toString();
    if (msg.startsWith('Exception: ')) {
      msg = msg.replaceAll('Exception: ', '');
    }
    return msg;
  }
}
