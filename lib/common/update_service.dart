// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';
import 'dart:io';

/// Metadata for a newer mobile release from `meta/releases.json`.
class AppUpdateInfo {
  final String version;
  final String tag;
  final String downloadUrl;
  final String releaseUrl;
  final String? sha256;

  const AppUpdateInfo({
    required this.version,
    required this.tag,
    required this.downloadUrl,
    required this.releaseUrl,
    this.sha256,
  });
}

/// Checks `meta/releases.json` on GitHub raw (no GitHub API rate limit).
/// Disabled completely on App Store / Google Play builds (`FLUXPEER_STORE_BUILD=true`
/// or native store flavor).
class UpdateService {
  static const String currentVersion = '0.9.5-beta.1';
  static const String manifestUrl =
      'https://raw.githubusercontent.com/fluxpeer/fluxpeer/next/releases.json';
  static const bool isStoreBuild = bool.fromEnvironment(
    'FLUXPEER_STORE_BUILD',
    defaultValue: false,
  );
  static bool _nativeStoreBuild = false;

  static bool get effectiveStoreBuild => isStoreBuild || _nativeStoreBuild;

  static void setNativeStoreBuild(bool value) {
    _nativeStoreBuild = value;
  }

  static String get defaultChannel =>
      currentVersion.contains('-') ? 'beta' : 'stable';

  /// Returns true iff [candidate] is strictly newer than [current] (SemVer).
  static bool isNewer(String current, String candidate) {
    final a = _parseSemver(current);
    final b = _parseSemver(candidate);
    if (a == null || b == null) return false;
    return b.compareTo(a) > 0;
  }

  static Future<AppUpdateInfo?> check({String? channel}) async {
    if (effectiveStoreBuild) return null;
    final ch = channel ?? defaultChannel;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final req = await client.getUrl(Uri.parse(manifestUrl));
      req.headers.set(HttpHeaders.userAgentHeader, 'fluxpeer-app/$currentVersion');
      final resp = await req.close().timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return null;
      final body = await resp.transform(utf8.decoder).join();
      final root = jsonDecode(body) as Map<String, dynamic>;
      final channels = root['channels'] as Map<String, dynamic>?;
      if (channels == null) return null;
      final entry = (channels[ch] ?? channels['beta'] ?? channels['stable'])
          as Map<String, dynamic>?;
      if (entry == null) return null;
      final compKey = Platform.isIOS ? 'ios' : 'android';
      final comp = (entry[compKey] ?? entry['android']) as Map<String, dynamic>?;
      if (comp == null) return null;
      final ver = comp['version'] as String?;
      if (ver == null || !isNewer(currentVersion, ver)) return null;
      final tag = (comp['tag'] as String?) ?? 'v$ver';
      final releaseUrl = (comp['release_url'] as String?) ??
          'https://github.com/fluxpeer/fluxpeer-app/releases';
      final assets = comp['assets'] as Map<String, dynamic>?;
      final apk = assets?['apk'] as Map<String, dynamic>?;
      final downloadUrl = (apk?['url'] as String?) ?? releaseUrl;
      final sha256 = apk?['sha256'] as String?;
      return AppUpdateInfo(
        version: ver,
        tag: tag,
        downloadUrl: downloadUrl,
        releaseUrl: releaseUrl,
        sha256: sha256,
      );
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}

class _SemVer implements Comparable<_SemVer> {
  final int major;
  final int minor;
  final int patch;
  final bool isStable;
  final List<Object> pre;

  const _SemVer(this.major, this.minor, this.patch, this.isStable, this.pre);

  @override
  int compareTo(_SemVer other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    if (patch != other.patch) return patch.compareTo(other.patch);
    if (isStable != other.isStable) return isStable ? 1 : -1;
    final len = pre.length < other.pre.length ? pre.length : other.pre.length;
    for (var i = 0; i < len; i++) {
      final a = pre[i];
      final b = other.pre[i];
      if (a is int && b is int) {
        if (a != b) return a.compareTo(b);
      } else if (a is int) {
        return -1;
      } else if (b is int) {
        return 1;
      } else {
        final cmp = a.toString().compareTo(b.toString());
        if (cmp != 0) return cmp;
      }
    }
    return pre.length.compareTo(other.pre.length);
  }
}

_SemVer? _parseSemver(String raw) {
  var s = raw.trim();
  if (s.startsWith('v')) s = s.substring(1);
  final dash = s.indexOf('-');
  final core = dash >= 0 ? s.substring(0, dash) : s;
  final preStr = dash >= 0 ? s.substring(dash + 1) : null;
  final parts = core.split('.');
  if (parts.length < 3) return null;
  final maj = int.tryParse(parts[0]);
  final min = int.tryParse(parts[1]);
  final pat = int.tryParse(parts[2]);
  if (maj == null || min == null || pat == null) return null;
  final pre = preStr == null
      ? const <Object>[]
      : preStr.split('.').map<Object>((p) => int.tryParse(p) ?? p).toList();
  return _SemVer(maj, min, pat, preStr == null, pre);
}
