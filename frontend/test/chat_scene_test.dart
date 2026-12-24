import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:heart_lake/data/datasources/friend_service.dart';
import 'package:heart_lake/data/datasources/media_service.dart';
import 'package:heart_lake/data/datasources/user_service.dart';
import 'package:heart_lake/di/service_locator.dart';
import 'package:heart_lake/presentation/providers/friend_remarks.dart';
import 'package:heart_lake/presentation/providers/theme_provider.dart';
import 'package:heart_lake/presentation/screens/friend_chat_screen.dart';
import 'package:heart_lake/presentation/widgets/theme_gallery_sheet.dart';
import 'package:heart_lake/presentation/widgets/water_background.dart';

class _Friends extends Fake implements FriendService {
  final reply = Completer<Map<String, dynamic>>();
  int calls = 0;
  @override
  Future<Map<String, dynamic>> sendMessage(String friendId, String content,
      {String? clientMessageId, String? mediaId}) {
    calls++;
    return reply.future;
  }
}

class _Media extends Fake implements MediaService {}

class _User extends Fake implements UserService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  test('备注本机持久化，切换账号后不串号，旧会话不能回写', () async {
    final store = FriendRemarks();
    await store.bind('a');
    final original = store.generation;
    expect(await store.save('peer', '  朋友  ', original), isTrue);
    await store.bind('b');
    expect(store['peer'], isNull);
    expect(await store.save('peer', '串号', original), isFalse);
    await store.bind('a');
    expect(store['peer'], '朋友');
    expect(await store.save('peer', '', store.generation), isTrue);
    final restored = FriendRemarks();
    await restored.bind('a');
    expect(restored['peer'], isNull);
  });
  testWidgets('私聊支持修改备注，回车发送时保持焦点，等待回包期间不重复发送', (tester) async {
    final api = _Friends();
    sl.registerSingleton<FriendService>(api);
    sl.registerSingleton<MediaService>(_Media());
    sl.registerSingleton<UserService>(_User());
    addTearDown(() => sl.reset());
    final store = FriendRemarks();
    await store.bind('a');
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(
            home: FriendChatScreen(
                friendId: 'peer', friendName: '原名', initialMessages: []))));
    await tester.tap(find.byTooltip('好友备注'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '小雨');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('小雨'), findsOneWidget);
    final field = find.byType(TextField);
    await tester.enterText(field, '你好');
    final focus = tester.widget<TextField>(field).focusNode!;
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(focus.hasFocus, isTrue);
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.enterText(field, '下一条');
    api.reply.complete({
      'success': true,
      'data': {'message_id': 'm1', 'content': '你好', 'message_type': 'text'}
    });
    await tester.pumpAndSettle();
    expect(api.calls, 1);
    expect(focus.hasFocus, isTrue);
    expect(find.text('下一条'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('从画卷面板点选直接更换页面背景，切换同模式主题时跟随新预设', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final theme = ThemeProvider();
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: theme,
        child: MaterialApp(
            home: Scaffold(
                body: Stack(children: [
          const Positioned.fill(
              child: WaterBackground(scene: LakeBackdropStyle.xiaowu)),
          Builder(
              builder: (context) => Center(
                  child: TextButton(
                      onPressed: () => ThemeGallerySheet.show(context),
                      child: const Text('画卷'))))
        ])))));
    await tester.pumpAndSettle();
    String asset() => (tester
            .widget<Image>(find.descendant(
                of: find.byType(WaterBackground), matching: find.byType(Image)))
            .image as AssetImage)
        .assetName;
    expect(asset(), LakeBackdropStyle.xiaowu.assetPath);
    await tester.tap(find.text('画卷'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('烟波竹岸'));
    await tester.pumpAndSettle();
    expect(find.byType(ThemeGallerySheet), findsNothing);
    expect(asset(), LakeBackdropStyle.songyan.assetPath);
    await theme.setDayTheme(DayThemePreset.fenglin);
    await tester.pumpAndSettle();
    expect(asset(), LakeBackdropStyle.fenglin.assetPath);
    final restored = ThemeProvider();
    await tester.pump();
    expect(restored.backdropStyle, LakeBackdropStyle.fenglin);
    await theme.setBackdropStyle(LakeBackdropStyle.auto);
    await tester.pumpAndSettle();
    expect(asset(), LakeBackdropStyle.xiaowu.assetPath);
  });
}
