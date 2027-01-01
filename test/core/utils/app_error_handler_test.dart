import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:verso/core/utils/app_error_handler.dart';
import 'package:verso/features/auth/data/auth_repository.dart';

void main() {
  group('AppErrorHandler.getMessage', () {
    test('returns GoogleAuthFlowException message directly', () {
      expect(
        AppErrorHandler.getMessage(
          const GoogleAuthFlowException('Custom Google error.'),
        ),
        'Custom Google error.',
      );
    });

    test('maps GoogleSignInException codes to friendly messages', () {
      expect(
        AppErrorHandler.getMessage(
          const GoogleSignInException(code: GoogleSignInExceptionCode.canceled),
        ),
        'Google sign-in was canceled.',
      );
      expect(
        AppErrorHandler.getMessage(
          const GoogleSignInException(
            code: GoogleSignInExceptionCode.interrupted,
          ),
        ),
        'Google sign-in was canceled.',
      );
      expect(
        AppErrorHandler.getMessage(
          const GoogleSignInException(
            code: GoogleSignInExceptionCode.clientConfigurationError,
          ),
        ),
        'Google Sign-In is not configured for this build yet.',
      );
      expect(
        AppErrorHandler.getMessage(
          const GoogleSignInException(
            code: GoogleSignInExceptionCode.providerConfigurationError,
          ),
        ),
        'Google Sign-In is not configured for this build yet.',
      );
      expect(
        AppErrorHandler.getMessage(
          const GoogleSignInException(
            code: GoogleSignInExceptionCode.uiUnavailable,
          ),
        ),
        'Unable to open Google Sign-In right now. Please try again.',
      );
      expect(
        AppErrorHandler.getMessage(
          const GoogleSignInException(
            code: GoogleSignInExceptionCode.unknownError,
            description: '  Detailed reason  ',
          ),
        ),
        'Detailed reason',
      );
      expect(
        AppErrorHandler.getMessage(
          const GoogleSignInException(
            code: GoogleSignInExceptionCode.unknownError,
            description: '   ',
          ),
        ),
        'Google Sign-In failed. Please try again.',
      );
    });

    test('maps Supabase AuthException variants', () {
      expect(
        AppErrorHandler.getMessage(AuthRetryableFetchException()),
        'No internet connection. Please check your network.',
      );
      expect(
        AppErrorHandler.getMessage(const AuthException('Failed host lookup')),
        'No internet connection. Please check your network.',
      );
      expect(
        AppErrorHandler.getMessage(
          const AuthException('Invalid login credentials'),
        ),
        'Incorrect email or password. Please try again.',
      );
      expect(
        AppErrorHandler.getMessage(
          const AuthException('User already registered'),
        ),
        'This email is already in use. Try logging in.',
      );
      expect(
        AppErrorHandler.getMessage(
          const AuthException(
            'already linked',
            code: 'identity_already_exists',
          ),
        ),
        'This Google account could not be automatically linked to your '
        'existing Verso account. Please sign in with your email and '
        'password instead.',
      );
      expect(
        AppErrorHandler.getMessage(
          const AuthException('disabled', code: 'provider_disabled'),
        ),
        'Google Sign-In is not enabled in the authentication server settings.',
      );
      expect(
        AppErrorHandler.getMessage(
          const AuthException('Custom auth error'),
        ),
        'Custom auth error',
      );
    });

    test('maps network, format, generic Exception, and non-Exception errors',
        () {
      expect(
        AppErrorHandler.getMessage(const SocketException('offline')),
        'No internet connection. Please check your network.',
      );
      expect(
        AppErrorHandler.getMessage('wrapped SocketException: timeout'),
        'No internet connection. Please check your network.',
      );
      expect(
        AppErrorHandler.getMessage(const FormatException('bad json')),
        'Invalid data format received.',
      );
      expect(
        AppErrorHandler.getMessage(Exception('Something went wrong')),
        'Something went wrong',
      );
      expect(
        AppErrorHandler.getMessage(404),
        '404',
      );
    });
  });
}
