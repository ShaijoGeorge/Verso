import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// Holds the result of a remote release update check.
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersion,
    required this.currentBuildNumber,
    required this.latestVersion,
    required this.isUpdateAvailable,
    required this.releaseTitle,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.htmlUrl,
    this.latestBuildNumber,
    this.publishedAt,
  });

  final String currentVersion;
  final String currentBuildNumber;
  final String latestVersion;
  final String? latestBuildNumber;
  final bool isUpdateAvailable;
  final String releaseTitle;
  final String releaseNotes;
  final String downloadUrl;
  final String htmlUrl;
  final DateTime? publishedAt;
}

class UpdateService {
  UpdateService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const String _baseUrl = 'https://versobibletracker.netlify.app';
  static const String _releasesApiUrl = '$_baseUrl/api/releases';
  static const String releasesPageUrl = '$_baseUrl/releases';
  static const String _kLastPromptTimeKey = 'verso_update_last_prompt_time';
  static const String _kDismissedVersionKey = 'verso_update_dismissed_version';
  static const String fallbackDownloadUrl = '$_baseUrl/#download';

  /// Queries the hosted releases endpoint for the latest version and compares it with the local app version.
  Future<AppUpdateInfo?> checkForUpdate({
    required String currentVersion,
    required String currentBuildNumber,
  }) async {
    try {
      final uri = Uri.parse(_releasesApiUrl);

      final response = await _client.get(
        uri,
        headers: {
          'Accept': 'application/json',
          'User-Agent': 'Verso-App',
        },
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) {
        debugPrint(
          'Update check received status ${response.statusCode}: ${response.body}',
        );
        return null;
      }

      final payload = jsonDecode(response.body) as Map<String, dynamic>;
      final items = payload['items'] as List<dynamic>?;
      if (items == null || items.isEmpty) return null;

      final latest = items.first as Map<String, dynamic>;
      final rawTag = (latest['tag'] as String?)?.trim() ?? '';
      if (rawTag.isEmpty) return null;

      final rawTitle = (latest['title'] as String?)?.trim() ?? '';
      final releaseTitle = rawTitle.isNotEmpty ? rawTitle : rawTag;
      final releaseNotes = (latest['body'] as String?)?.trim() ?? '';

      DateTime? publishedAt;
      final publishedStr = latest['publishedAt'] as String?;
      if (publishedStr != null) {
        publishedAt = DateTime.tryParse(publishedStr);
      }

      var downloadUrl = fallbackDownloadUrl;
      final rawApkUrl = (latest['apkUrl'] as String?)?.trim() ?? '';
      if (rawApkUrl.isNotEmpty) {
        downloadUrl = Uri.parse(_baseUrl).resolve(rawApkUrl).toString();
      }

      // Extract remote semver & build number
      final cleanTag = rawTag.replaceFirst(RegExp('^[vV]'), '');
      final tagParts = cleanTag.split('+');
      final remoteSemver = tagParts.first;
      final remoteBuild = tagParts.length > 1 ? tagParts[1] : null;

      final isAvailable = isNewerVersion(
        currentVersion: currentVersion,
        currentBuild: currentBuildNumber,
        remoteTag: rawTag,
      );

      return AppUpdateInfo(
        currentVersion: currentVersion,
        currentBuildNumber: currentBuildNumber,
        latestVersion: remoteSemver,
        latestBuildNumber: remoteBuild,
        isUpdateAvailable: isAvailable,
        releaseTitle: releaseTitle,
        releaseNotes: releaseNotes,
        downloadUrl: downloadUrl,
        htmlUrl: releasesPageUrl,
        publishedAt: publishedAt,
      );
    } catch (e) {
      debugPrint('Update check failed: $e');
      return null;
    }
  }

  /// Compares local and remote version semantics accurately.
  static bool isNewerVersion({
    required String currentVersion,
    required String currentBuild,
    required String remoteTag,
  }) {
    final cleanRemote = remoteTag.trim().replaceFirst(RegExp('^[vV]'), '');
    final remoteParts = cleanRemote.split('+');
    final remoteSemver = remoteParts.first;
    final remoteBuildNum =
        remoteParts.length > 1 ? int.tryParse(remoteParts[1]) ?? 0 : 0;

    final currentSemver = currentVersion.trim().split('+').first;
    final currentBuildNum = int.tryParse(currentBuild.trim()) ?? 0;

    final remoteSegments =
        remoteSemver.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final currentSegments =
        currentSemver.split('.').map((e) => int.tryParse(e) ?? 0).toList();

    while (remoteSegments.length < 3) {
      remoteSegments.add(0);
    }
    while (currentSegments.length < 3) {
      currentSegments.add(0);
    }

    for (var i = 0; i < 3; i++) {
      if (remoteSegments[i] > currentSegments[i]) return true;
      if (remoteSegments[i] < currentSegments[i]) return false;
    }

    // Semver segments are identical: check build number if remote provides it
    if (remoteBuildNum > 0 && currentBuildNum > 0) {
      return remoteBuildNum > currentBuildNum;
    }

    return false;
  }

  /// Determines if an automatic popup should be shown to the user.
  /// Prevents spamming users who already dismissed or were notified recently.
  Future<bool> shouldPromptUser(AppUpdateInfo info) async {
    if (!info.isUpdateAvailable) return false;

    final prefs = await SharedPreferences.getInstance();
    final lastPromptMs = prefs.getInt(_kLastPromptTimeKey) ?? 0;
    final dismissedVersion = prefs.getString(_kDismissedVersionKey);

    final now = DateTime.now().millisecondsSinceEpoch;
    final elapsedHours = (now - lastPromptMs) / (1000 * 60 * 60);

    // If dismissed this exact version less than 24h ago, do not nag
    if (dismissedVersion == info.latestVersion && elapsedHours < 24) {
      return false;
    }

    // Minimum cooldown between automatic prompts is 12 hours
    if (elapsedHours < 12) {
      return false;
    }

    return true;
  }

  /// Records that the user dismissed or was shown the update prompt.
  Future<void> recordPromptDismissed(String version) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      _kLastPromptTimeKey,
      DateTime.now().millisecondsSinceEpoch,
    );
    await prefs.setString(_kDismissedVersionKey, version);
  }

  /// Launches the update download link or landing page.
  static Future<bool> launchDownload(String url) async {
    final uri = Uri.parse(url);
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      try {
        return await launchUrl(uri);
      } catch (e) {
        debugPrint('Could not launch update URL: $e');
        return false;
      }
    }
  }
}
