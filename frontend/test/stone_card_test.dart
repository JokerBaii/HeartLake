import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:heart_lake/di/service_locator.dart';
import 'package:heart_lake/presentation/widgets/stone_card/stone_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heart_lake/data/datasources/interaction_service.dart';
import 'package:heart_lake/data/datasources/websocket_manager.dart';
import 'package:heart_lake/domain/entities/stone.dart';
import 'package:heart_lake/presentation/widgets/stone_card/boat_sheet.dart';
import 'package:heart_lake/presentation/widgets/stone_card/stone_card_controller.dart';
import 'package:heart_lake/utils/mood_colors.dart';

typedef Payload = Map<String, dynamic>;
typedef Listener = void Function(Payload);

class _Socket implements WebSocketClient {
  final listeners = <String, Listener>{};
  @override
  void on(String eventType, Listener listener) =>
      listeners[eventType] = listener;
  @override
  void off(String eventType, [Listener? listener]) {
    expect(listener, listeners[eventType]);
    listeners.remove(eventType);
  }
}

class _Interactions extends Fake implements InteractionService {
  late final ripple = Completer<Payload>();
  late final boat = Completer<Payload>();
  int requests = 0;
  String? target;
  @override
  Future<Payload> createRipple(String stoneId) {
    requests++;
    target = stoneId;
    return ripple.future;
  }

  @override
  Future<Payload> getBoats(String stoneId,
          {int page = 1, int pageSize = 20}) async =>
      {'success': true, 'items': []};

  @override
  Future<Payload> createBoat(
          {required String stoneId,
          required String content,
          bool isAnonymous = true}) =>
      boat.future;
}

Stone _stone({int boats = 0, String id = 'a'}) => Stone(
      stoneId: id,
      userId: 'me',
      content: '湖面',
      stoneType: 'light',
      stoneColor: 'blue',
      createdAt: DateTime(2025),
      boatCount: boats,
    );

void main() {
  late _Socket socket;
  late _Interactions interactions;
  late StoneCardController controller;
  late Completer<String> user;
  int changes = 0;

  setUp(() {
    changes = 0;
    socket = _Socket();
    interactions = _Interactions();
    user = Completer<String>();
    controller = StoneCardController(
      stone: _stone(),
      wsClient: socket,
      interactionService: interactions,
      loadCurrentUserId: () => user.future,
      onStateChanged: () => changes++,
    );
  });
  tearDown(() => controller.dispose());

  test('用户身份读取完成前离开卡片会移除监听，不再刷新', () async {
    final init = controller.init();
    controller.dispose();
    user.complete('me');
    await init;
    expect(socket.listeners, isEmpty);
    expect(changes, 0);
  });

  test('刷新纸船数不覆盖实时涟漪数，支持回到初始值', () async {
    user.complete('me');
    await controller.init();
    socket.listeners['ripple_update']!({'stone_id': 'a', 'ripple_count': 5});
    socket.listeners['ripple_deleted']!({'stone_id': 'b', 'ripple_count': 2});
    controller.syncFromStone(_stone(boats: 4));
    expect(controller.localBoatsCount, 4);
    controller.syncFromStone(_stone());
    expect(controller.localRipplesCount, 5);
    expect(controller.localBoatsCount, 0);
  });

  test('连续点涟漪只发出一次请求，失败后允许重试', () async {
    final first = controller.createRipple();
    await controller.createRipple();
    expect(interactions.requests, 1);
    interactions.ripple.complete({'success': false});
    await first;
    expect(controller.hasRippled, isFalse);
    await controller.createRipple();
    expect(interactions.requests, 2);
  });

  testWidgets('发送后立刻关闭纸船弹窗，回包仍更新卡片且不访问已释放的输入框', (tester) async {
    int sent = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: BoatSheet(
      controller: controller,
      moodConfig: MoodColors.getConfig(MoodType.neutral),
      onSent: () => sent++,
    ))));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '你好');
    await tester.tap(find.text('放出纸船'));
    await tester.pumpWidget(const SizedBox.shrink());
    interactions.boat.complete({
      'success': true,
      'data': {'boat_id': 'b', 'boat_count': 1}
    });
    await tester.pump();
    expect(sent, 1);
    expect(controller.localBoatsCount, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('列表复用卡片时，涟漪发给新的石头', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    sl.registerSingleton<InteractionService>(interactions);
    addTearDown(() => sl.unregister<InteractionService>());
    Widget card(String id) => MaterialApp(
        home: Scaffold(body: Center(child: StoneCard(stone: _stone(id: id)))));
    await tester.pumpWidget(card('a'));
    await tester.pumpWidget(card('b'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byIcon(Icons.water_drop_outlined));
    expect(interactions.target, 'b');
    interactions.ripple.complete({'success': true, 'ripple_count': 1});
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
