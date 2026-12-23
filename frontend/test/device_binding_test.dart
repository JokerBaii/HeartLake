import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heart_lake/utils/storage_util.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('旧安装并发迁移、退出重登和换机恢复', () async {
    const legacy = '4587ed59-b496-4bd7-88dd-4502e0ecd6f6';
    SharedPreferences.setMockInitialValues({'device_id': legacy});
    FlutterSecureStorage.setMockInitialValues({});
    final bindings = await Future.wait(
        [StorageUtil.deviceBinding(), StorageUtil.deviceBinding()]);
    expect(bindings.first, bindings.last);
    expect(bindings.first['device_id'], legacy);
    expect(bindings.first['device_secret'], matches(RegExp('^[a-f0-9]{64}\$')));
    expect((await SharedPreferences.getInstance()).containsKey('device_id'),
        isFalse);
    await StorageUtil.saveToken('test');
    await StorageUtil.clearAll();
    expect(await StorageUtil.getToken(), isNull);
    expect(await StorageUtil.deviceBinding(), bindings.first);
    final fresh = StorageUtil.newBinding();
    await StorageUtil.saveBinding(fresh);
    expect(await StorageUtil.deviceBinding(), fresh);
    expect(fresh['device_secret'], isNot(bindings.first['device_secret']));
  });
}
