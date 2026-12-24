import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:heart_lake/presentation/providers/theme_provider.dart';
import 'package:heart_lake/utils/app_theme.dart';
import 'package:heart_lake/utils/chat_media_codec.dart';

void main() {
  group('ChatMediaCodec natural dimensions', () {
    test('encodes and decodes image with natural portrait dimensions', () {
      final encoded = ChatMediaCodec.encode(
        type: ChatMediaType.image,
        url: '/heartlake/api/media/photo.jpg',
        fileName: 'photo.jpg',
        width: 900,
        height: 1600,
      );
      final decoded = ChatMediaCodec.decode(encoded);
      expect(decoded.type, ChatMediaType.image);
      expect(decoded.url, '/heartlake/api/media/photo.jpg');
      expect(decoded.fileName, 'photo.jpg');
      expect(decoded.width, 900);
      expect(decoded.height, 1600);
      expect(decoded.hasDimensions, isTrue);
      expect(decoded.aspectRatio, closeTo(900 / 1600, 0.0001));
    });

    test('remains backwards compatible with 4-part media strings', () {
      final legacy = ChatMediaCodec.encode(
        type: ChatMediaType.image,
        url: '/heartlake/api/media/legacy.jpg',
        fileName: 'legacy.jpg',
      );
      final decoded = ChatMediaCodec.decode(legacy);
      expect(decoded.type, ChatMediaType.image);
      expect(decoded.url, '/heartlake/api/media/legacy.jpg');
      expect(decoded.hasDimensions, isFalse);
      expect(decoded.aspectRatio, isNull);
    });
  });

  group('ThemeProvider Day/Night presets and 24 backdrops', () {
    test('exposes 5 day themes, 5 night themes, and 24 non-auto scenes', () {
      expect(DayThemePreset.values.length, 5);
      expect(NightThemePreset.values.length, 5);
      final scenes = LakeBackdropStyle.values
          .where((s) => s != LakeBackdropStyle.auto)
          .toList();
      expect(scenes.length, 24);
      expect(LakeBackdropStyle.dayScenes.length, 17);
      expect(LakeBackdropStyle.nightScenes.length, 7);
    });

    test('builds distinct ThemeData per DayThemePreset and NightThemePreset',
        () {
      final t1 = AppTheme.buildLightTheme(DayThemePreset.qinglan);
      final t2 = AppTheme.buildLightTheme(DayThemePreset.fenglin);
      expect(t1.colorScheme.primary, DayThemePreset.qinglan.primary);
      expect(t2.colorScheme.primary, DayThemePreset.fenglin.primary);
      expect(t1.colorScheme.primary, isNot(t2.colorScheme.primary));

      final n1 = AppTheme.buildDarkTheme(NightThemePreset.yueying);
      final n2 = AppTheme.buildDarkTheme(NightThemePreset.ziwei);
      expect(n1.colorScheme.primary, NightThemePreset.yueying.primary);
      expect(n2.colorScheme.primary, NightThemePreset.ziwei.primary);
      expect(n1.colorScheme.primary, isNot(n2.colorScheme.primary));
    });

    test('persists day/night theme and mode switches', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = ThemeProvider();
      await provider.setNightTheme(NightThemePreset.ziwei);
      expect(provider.isDarkMode, isTrue);
      expect(provider.nightTheme, NightThemePreset.ziwei);

      await provider.setDayTheme(DayThemePreset.songyan);
      expect(provider.isDarkMode, isFalse);
      expect(provider.dayTheme, DayThemePreset.songyan);
    });
  });
}
