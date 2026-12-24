import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:heart_lake/data/datasources/auth_service.dart';
import 'package:heart_lake/di/service_locator.dart';
import 'package:heart_lake/presentation/screens/auth_screen.dart';
import 'package:heart_lake/presentation/widgets/artistic_lake_cover.dart';

class _Auth extends Fake implements AuthService {}

void main() {
  for (final mode in Brightness.values) {
    testWidgets('登录页加载 $mode 封面并允许点击恢复账号', (tester) async {
      sl.registerSingleton<AuthService>(_Auth());
      addTearDown(() => sl.reset());
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final variant = mode == Brightness.dark ? 'night' : 'day';
      final asset = 'assets/images/cover_art_$variant.jpg';
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      expect(manifest.listAssets(), contains(asset));
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: mode),
        home: const AuthScreen(),
      ));
      await tester.pump(const Duration(seconds: 1));
      final cover = find.byType(ArtisticLakeCover);
      final image = find.descendant(of: cover, matching: find.byType(Image));
      expect(
          (tester.widget<Image>(image).image as AssetImage).assetName, asset);
      final animation = tester
          .widget<AnimatedBuilder>(
            find
                .descendant(of: cover, matching: find.byType(AnimatedBuilder))
                .first,
          )
          .animation as Animation<double>;
      final phase = animation.value;
      await tester.pump(const Duration(milliseconds: 400));
      expect(animation.value, greaterThan(phase));
      expect(find.text('匿名步入心湖').hitTestable(), findsOneWidget);
      await tester.tap(find.text('使用恢复密钥登录'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('请输入你的恢复密钥来找回账号'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
