import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';
import 'dart:typed_data';

import 'package:package_info_plus/package_info_plus.dart';
import 'package:pub_semver/pub_semver.dart';

class UpdateService {
  UpdateService._();

  static const repo = 'Shubhamf4x/Auvia';
  static const playEdition = bool.fromEnvironment('AUVIA_PLAY');
  static const _maxResponseBytes = 512 * 1024;

  static bool get isSupported => Platform.isAndroid && !playEdition;

  static Future<UpdateCheckResult> checkForUpdate() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final installed = await PackageInfo.fromPlatform();
      return await _fetch(client, installed)
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      return const UpdateCheckError(UpdateFailure.network);
    } on IOException {
      return const UpdateCheckError(UpdateFailure.network);
    } catch (_) {
      return const UpdateCheckError(UpdateFailure.unreadable);
    } finally {
      client.close(force: true);
    }
  }

  static Future<UpdateCheckResult> _fetch(
      HttpClient client, PackageInfo installed) async {
    final request = await client
        .getUrl(Uri.https('api.github.com', '/repos/$repo/releases/latest'));
    request.headers
      ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
      ..set(HttpHeaders.userAgentHeader, 'Auvia-App');
    final response = await request.close();

    if (response.statusCode == 429 ||
        (response.statusCode == 403 &&
            response.headers.value('x-ratelimit-remaining') == '0')) {
      return const UpdateCheckError(UpdateFailure.rateLimited);
    }
    if (response.statusCode != 200) {
      return const UpdateCheckError(UpdateFailure.unreadable);
    }

    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (bytes.length + chunk.length > _maxResponseBytes) {
        return const UpdateCheckError(UpdateFailure.unreadable);
      }
      bytes.add(chunk);
    }
    return evaluateRelease(
      jsonDecode(utf8.decode(bytes.takeBytes())) as Map<String, dynamic>,
      installed.version,
      installed.buildNumber,
    );
  }

  static UpdateCheckResult evaluateRelease(
    Map<String, dynamic> release,
    String localVersion,
    String localBuild, {
    String? abi,
  }) {
    final tag = release['tag_name'];
    if (tag is! String) {
      return const UpdateCheckError(UpdateFailure.unreadable);
    }
    final remote = tag.trim().replaceFirst(RegExp('^[vV]'), '');
    try {
      Version.parse(remote);
      final comparison = Version.parse(remote.split('+').first)
          .compareTo(Version.parse(localVersion.split('+').first));
      final build =
          remote.contains('+') ? int.tryParse(remote.split('+').last) : null;
      if (comparison < 0 ||
          (comparison == 0 &&
              (build == null || build <= (int.tryParse(localBuild) ?? 0)))) {
        return UpdateUpToDate(currentVersion: localVersion);
      }
    } on FormatException {
      return const UpdateCheckError(UpdateFailure.unreadable);
    }

    final apk = _findApk(release['assets'], tag, abi ?? _phoneAbi);
    return UpdateAvailable(
      currentVersion: localVersion,
      latestVersion: remote,
      releaseNotes: release['body'] as String? ?? '',
      isApk: apk != null,
      downloadUrl: apk ??
          'https://github.com/$repo/releases/tag/${Uri.encodeComponent(tag)}',
    );
  }

  static String get _phoneAbi => switch (Abi.current()) {
    Abi.androidArm64 => 'arm64-v8a',
    Abi.androidArm => 'armeabi-v7a',
    Abi.androidX64 => 'x86_64',
    _ => 'universal',
  };

  static String? _findApk(Object? assets, String tag, String abi) {
    if (assets is! List) return null;
    String? universal;
    String? matching;
    final generic = <String>[];
    for (final item in assets) {
      if (item is! Map) continue;
      final name = item['name'];
      final url = Uri.tryParse('${item['browser_download_url']}');
      if (name is! String ||
          !name.toLowerCase().endsWith('.apk') ||
          name.contains('/') ||
          name.contains('\\') ||
          url !=
              Uri.https('github.com', '/$repo/releases/download/$tag/$name')) {
        continue;
      }
      if (name.contains(abi)) {
        matching = url.toString();
      } else if (name.toLowerCase().contains('universal')) {
        universal = url.toString();
      } else if (!RegExp('arm|x86|mips|aarch', caseSensitive: false)
          .hasMatch(name)) {
        generic.add(url.toString());
      }
    }
    return matching ??
        universal ?? (generic.length == 1 ? generic.single : null);
  }
}

enum UpdateFailure { network, rateLimited, unreadable }

sealed class UpdateCheckResult {
  const UpdateCheckResult();
}

class UpdateAvailable extends UpdateCheckResult {
  final String currentVersion;
  final String latestVersion;
  final String releaseNotes;
  final String downloadUrl;
  final bool isApk;

  const UpdateAvailable({
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.isApk,
  });
}

class UpdateUpToDate extends UpdateCheckResult {
  final String currentVersion;
  const UpdateUpToDate({required this.currentVersion});
}

class UpdateCheckError extends UpdateCheckResult {
  final UpdateFailure failure;
  const UpdateCheckError(this.failure);
}
