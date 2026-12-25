import 'package:flutter_test/flutter_test.dart';
import 'package:gate_study/services/app_update.dart';

Map<String, dynamic> release({String tag = 'build-12', String name = 'gate-blaster.apk', Object? digest = 'sha256:ab12'}) => {
      'tag_name': tag,
      'assets': [
        {'name': name, 'size': 5, 'digest': digest, 'browser_download_url': 'https://example.com/a.apk'},
      ],
    };

void main() {
  test('reads the build number and APK from a GitHub release', () {
    final r = ReleaseApk.fromJson(release())!;
    expect(r.build, 12);
    expect(r.size, 5);
    expect(r.sha256, 'ab12');
  });

  test('ignores releases without a build number, an APK or a checksum', () {
    expect(ReleaseApk.fromJson(release(tag: 'voices')), isNull);
    expect(ReleaseApk.fromJson(release(name: 'gate-blaster.ipa')), isNull);
    expect(ReleaseApk.fromJson(release(digest: null)), isNull);
  });
}
