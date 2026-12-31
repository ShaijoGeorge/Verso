import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:verso/core/services/update_service.dart';

void main() {
  group('UpdateService.checkForUpdate', () {
    test('parses latest Netlify release and resolves relative APK URL',
        () async {
      late Uri requestedUri;
      final client = MockClient((request) async {
        requestedUri = request.url;
        return http.Response(
          jsonEncode({
            'items': [
              {
                'title': 'Verso 2.1.1',
                'tag': 'v2.1.1+7',
                'publishedAt': '2027-01-01T00:00:00Z',
                'body': 'Bug fixes and improvements',
                'apkUrl': '/api/download?asset=12345',
                'apkSize': 25000000,
              },
            ],
          }),
          200,
        );
      });

      final service = UpdateService(client: client);
      final info = await service.checkForUpdate(
        currentVersion: '2.1.0',
        currentBuildNumber: '6',
      );

      expect(
        requestedUri.toString(),
        'https://versobibletracker.netlify.app/api/releases',
      );
      expect(info, isNotNull);
      expect(info!.isUpdateAvailable, isTrue);
      expect(info.latestVersion, '2.1.1');
      expect(info.latestBuildNumber, '7');
      expect(info.releaseTitle, 'Verso 2.1.1');
      expect(info.releaseNotes, 'Bug fixes and improvements');
      expect(
        info.downloadUrl,
        'https://versobibletracker.netlify.app/api/download?asset=12345',
      );
      expect(info.htmlUrl, UpdateService.releasesPageUrl);
      expect(info.publishedAt, DateTime.utc(2027));
    });

    test('falls back to download section when apkUrl is empty', () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'items': [
              {
                'title': '',
                'tag': 'v2.1.0',
                'publishedAt': '2026-12-16T00:00:00Z',
                'body': '',
                'apkUrl': '',
              },
            ],
          }),
          200,
        ),
      );

      final service = UpdateService(client: client);
      final info = await service.checkForUpdate(
        currentVersion: '2.1.0',
        currentBuildNumber: '6',
      );

      expect(info, isNotNull);
      expect(info!.isUpdateAvailable, isFalse);
      expect(info.releaseTitle, 'v2.1.0');
      expect(info.downloadUrl, UpdateService.fallbackDownloadUrl);
    });

    test('returns null on empty items, non-200 status, or network error',
        () async {
      final emptyClient = MockClient(
        (_) async => http.Response(jsonEncode({'items': <dynamic>[]}), 200),
      );
      expect(
        await UpdateService(client: emptyClient).checkForUpdate(
          currentVersion: '2.1.0',
          currentBuildNumber: '6',
        ),
        isNull,
      );

      final errorClient = MockClient((_) async => http.Response('error', 502));
      expect(
        await UpdateService(client: errorClient).checkForUpdate(
          currentVersion: '2.1.0',
          currentBuildNumber: '6',
        ),
        isNull,
      );

      final throwingClient =
          MockClient((_) async => throw Exception('offline'));
      expect(
        await UpdateService(client: throwingClient).checkForUpdate(
          currentVersion: '2.1.0',
          currentBuildNumber: '6',
        ),
        isNull,
      );
    });
  });
}
