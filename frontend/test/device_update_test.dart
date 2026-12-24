import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heart_lake/presentation/widgets/app_update_tile.dart';
import 'package:heart_lake/utils/app_config.dart';

void main() {
  final source = Uri.parse('https://localhost:3000/api/app/android.json');
  final info = {
    'build': 2,
    'version': '1.0.1',
    'url': 'heartlake-2.apk',
    'size': 3,
    'sha256': sha256.convert([1, 2, 3]).toString(),
  };
  test('更新清单兼容普通更新、强制更新和最低构建号', () {
    AndroidRelease parse(Map<String, dynamic> extra) =>
        AndroidRelease.fromJson({...info, 'build': 13, ...extra}, source);
    expect(parse({}).isMandatoryFor(11), isFalse);
    expect(parse({'force': true}).isMandatoryFor(12), isTrue);
    final minimum = parse({'min_build': 12});
    expect(minimum.isMandatoryFor(11), isTrue);
    expect(minimum.isMandatoryFor(12), isFalse);
    expect(parse({'force': true, 'min_build': 12}).isMandatoryFor(11), isTrue);
  });
  test('生产地址使用 HTTPS 和 WSS，更新包跟随网关前缀', () {
    final config = AppConfig();
    final previous = config.environment;
    addTearDown(() => config.initialize(environment: previous));
    config.initialize(environment: AppEnvironment.production);
    expect(config.apiBaseUrl, 'https://121.41.195.165/heartlake/api');
    expect(config.wsUrl, 'wss://121.41.195.165/heartlake/ws/broadcast');
    final manifest = Uri.parse('${config.apiBaseUrl}/app/android.json');
    final release = AndroidRelease.fromJson(info, manifest);
    expect(release.url.toString(), '${config.apiBaseUrl}/app/heartlake-2.apk');
    expect(
        () => AndroidRelease.fromJson(
            {...info, 'url': 'http://121.41.195.165/a.apk'}, manifest),
        throwsFormatException);
  });
  test('HTTPS 网关相对路径、文件校验、损坏与截断', () async {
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
    expect(AndroidRelease.validUrl(Uri.parse('http://localhost/app.json')),
        isFalse);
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
