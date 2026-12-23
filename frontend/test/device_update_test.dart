import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heart_lake/presentation/widgets/app_update_tile.dart';

void main() {
  final source = Uri.parse('http://localhost:3000/api/app/android.json');
  final info = {
    'build': 2,
    'version': '1.0.1',
    'url': 'heartlake-2.apk',
    'size': 3,
    'sha256': sha256.convert([1, 2, 3]).toString(),
  };
  test('HTTP 网关相对路径、文件校验、损坏与截断', () async {
    final release = AndroidRelease.fromJson(info, source);
    expect(release.url, source.resolve('heartlake-2.apk'));
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final apk = File('${dir.path}/test.apk');
    expect(await release.matches(apk), isFalse);
    await apk.writeAsBytes([1, 2, 3]);
    expect(await release.matches(apk), isTrue);
    await apk.writeAsBytes([1, 2, 4]);
    expect(await release.matches(apk), isFalse);
    await apk.writeAsBytes([1, 2]);
    expect(await release.matches(apk), isFalse);
  });
  test('拒绝无效版本、跨域下载和无效摘要', () {
    for (final change in [
      {'build': 0},
      {'url': 'file:///tmp/test'},
      {'url': 'http://example.org/a.apk'},
      {'size': -1},
      {'sha256': 'bad'}
    ]) {
      expect(() => AndroidRelease.fromJson({...info, ...change}, source),
          throwsFormatException);
    }
  });
}
