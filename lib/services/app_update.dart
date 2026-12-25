import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'native_bridge.dart';
import 'resumable_download.dart';

enum UpdateState { idle, checking, upToDate, downloading, ready, failed }

/// The newest APK on the GitHub Releases page.
class ReleaseApk {
  final int build;
  final Uri url;
  final int size;
  final String sha256;
  const ReleaseApk(this.build, this.url, this.size, this.sha256);

  /// Reads GitHub's "latest release" answer; null when it has no usable APK.
  static ReleaseApk? fromJson(Map<String, dynamic> j) {
    final build = int.tryParse(RegExp(r'^build-(\d+)$').firstMatch('${j['tag_name']}')?[1] ?? '');
    if (build == null) return null;
    for (final a in (j['assets'] as List? ?? const []).whereType<Map<String, dynamic>>()) {
      final digest = '${a['digest']}';
      final url = Uri.tryParse('${a['browser_download_url']}');
      if ('${a['name']}'.endsWith('.apk') && url != null && url.scheme == 'https' && digest.startsWith('sha256:') && a['size'] is int) {
        return ReleaseApk(build, url, a['size'] as int, digest.substring(7));
      }
    }
    return null;
  }
}

/// Updates the Android app from its GitHub releases: checks, downloads,
/// verifies, then hands the APK to Android's own installer, which asks the
/// learner to confirm and accepts only a copy signed with the same key.
class AppUpdate extends ChangeNotifier {
  AppUpdate._();
  static final instance = AppUpdate._();

  static final _latest = Uri.parse('https://api.github.com/repos/TAKIGOKUL/GateBuster/releases/latest');

  UpdateState state = UpdateState.idle;
  double progress = 0;
  String? error;

  /// Build number of the installed app, once known.
  int? installed;
  ReleaseApk? _found;
  File? _apk;

  int? get newBuild => _found?.build;

  bool get busy => state == UpdateState.checking || state == UpdateState.downloading;

  void _set(UpdateState s, {String? error}) {
    state = s;
    this.error = error;
    notifyListeners();
  }

  Future<void> loadInstalled() async {
    if (installed != null) return;
    installed = await NativeBridge.appBuild();
    notifyListeners();
  }

  /// One tap does it all: check, download if newer, open the installer.
  Future<void> run() async {
    if (busy) return;
    if (state == UpdateState.ready) return _install();
    _set(UpdateState.checking);
    try {
      await loadInstalled();
      final res = await http.get(_latest, headers: {'Accept': 'application/vnd.github+json'}).timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
      final found = _found = ReleaseApk.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
      if (found == null || installed == null) throw const FormatException('no build number');
      if (found.build <= installed!) return _set(UpdateState.upToDate);
      progress = 0;
      _set(UpdateState.downloading);
      _apk = await _download(found);
    } catch (_) {
      return _set(UpdateState.failed, error: 'The update stopped. Check the connection and tap to carry on.');
    }
    _set(UpdateState.ready);
    await _install();
  }

  Future<File> _download(ReleaseApk r) async {
    final dir = Directory('${(await getTemporaryDirectory()).path}/updates')..createSync(recursive: true);
    final file = File('${dir.path}/gate-blaster-${r.build}.apk');
    for (final old in dir.listSync()) {
      if (old.path != file.path) old.deleteSync(recursive: true);
    }
    await resumableDownload(r.url, file, size: r.size, onProgress: (p) {
      if (p - progress < 0.01 && p < 1) return;
      progress = p;
      notifyListeners();
    });
    if ((await sha256.bind(file.openRead()).first).toString() != r.sha256) {
      file.deleteSync();
      throw const FormatException('damaged download');
    }
    return file;
  }

  Future<void> _install() async {
    final apk = _apk;
    if (apk == null || !apk.existsSync()) return _set(UpdateState.idle);
    if (!await NativeBridge.installApk(apk.path)) {
      _set(UpdateState.ready, error: 'Allow Gate Blaster to install apps, then come back and tap again.');
    }
  }
}
