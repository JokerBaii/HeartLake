import 'package:flutter_test/flutter_test.dart';
import 'package:heart_lake/data/datasources/alert_history.dart';
import 'package:heart_lake/presentation/widgets/background_receiving.dart';

void main() {
  Map<String, dynamic> item(int n, {bool read = false}) =>
      {'notification_id': 'n$n', if (read) 'is_read': true};

  test('第一次开启只记录基线，重连后仅提醒最新一条新消息', () {
    final history = AlertHistory();
    expect(history.reconcile([item(1)]), isNull);
    expect(history.reconcile([item(4, read: true), item(3), item(2), item(1)]),
        'n4');
    final restored = AlertHistory(history.snapshot);
    expect(restored.reconcile([item(4, read: true), item(3), item(2)]), isNull);
    expect(restored.reconcile([item(5, read: true)]), 'n5');
  });

  test('空基线可发现首条离线通知，实时推送和历史拉取按编号去重', () {
    final history = AlertHistory();
    expect(history.reconcile([]), isNull);
    expect(history.reconcile([item(1)]), 'n1');
    expect(history.record('n1'), isFalse);
    expect(history.record('n2'), isTrue);
    expect(history.reconcile([item(2), item(1)]), isNull);
    for (int i = 3; i <= 200; i++) {
      history.record('n$i');
    }
    expect(history.snapshot.length, 128);
    expect(history.snapshot.last, 'n200');
  });

  test('按品牌显示对应的后台权限提示，未知品牌使用默认路径', () {
    expect(backgroundHint('Redmi'), contains('省电策略'));
    expect(backgroundHint('HONOR'), contains('启动管理'));
    expect(backgroundHint('OnePlus'), contains('耗电管理'));
    expect(backgroundHint('iQOO'), contains('后台耗电'));
    expect(backgroundHint('unknown'), contains('应用信息'));
  });
}
