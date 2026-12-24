// 心湖主题系统 - 澄澈湖蓝 · Clear Lake Blue

import 'package:flutter/material.dart';
import '../presentation/providers/theme_provider.dart';

/// 心湖全局主题配置
///
/// 采用「澄澈湖蓝」现代极简治愈系配色（纯正湖蓝，零青绿医院感）：
/// - 亮色模式：清透云雾蓝白底（#F5F8FC）+ 纯白纸卡 + 澄澈湖蓝（#2F72D4）
/// - 暗色模式：静谧深空夜湖（#0C111B）+ 夜蓝浮层（#151E2E）+ 月光晴蓝（#60A5FA）
class AppTheme {
  /// Material 3 种子色（宋画青黛墨蓝，与加载页宣纸水墨一脉相承）
  static const Color seedColor = Color(0xFF2B5B8A);

  // 核心色（宋画青黛墨蓝 + 温润宣纸底，全色对通过 WCAG AA >= 4.5:1 对比度校验）
  static const Color primaryColor = Color(0xFF2B5B8A);
  static const Color secondaryColor = Color(0xFF4E7CA6);
  static const Color tertiaryColor = Color(0xFF8BB2D6);
  static const Color accentColor = Color(0xFF2B5B8A);

  /// 东方朱砂微印强调色（克制用于印章、徽标与关键点缀）
  static const Color sealVermilion = Color(0xFFB5493A);

  // 功能色（收敛低饱和度水墨矿彩）
  static const Color successColor = Color(0xFF2F7A5B);
  static const Color warningColor = Color(0xFFB3762D);
  static const Color errorColor = Color(0xFFB84747);

  // 文本色（亮色：高区分度深松烟墨阶，半透宣纸上确保主次层级分明且绝不融入背景）
  static const Color textPrimary = Color(0xFF0C1A29);
  static const Color textSecondary = Color(0xFF344B63);
  static const Color textTertiary = Color(0xFF526B84);

  // 文本色（暗色：清澈月光宣白，主次灰度拉开层次）
  static const Color darkTextPrimary = Color(0xFFF4F8FE);
  static const Color darkTextSecondary = Color(0xFFB3C8E0);

  // 湖面业务色
  static const Color lakeSurface = Color(0xFF8BB2D6);
  static const Color lakeMiddle = Color(0xFF4777A6);
  static const Color lakeDeep = Color(0xFF1F456E);
  static const Color lakeBackground = Color(0xFF2B5B8A);

  // 石头业务色
  static const Color lightStone = Color(0xFFF3F6FA);
  static const Color mediumStone = Color(0xFFDCE7F2);
  static const Color heavyStone = Color(0xFF2B5B8A);

  // VIP灯火色
  static const Color vipGold = Color(0xFFD8A14B);
  static const Color vipGoldDark = Color(0xFFB37E2A);

  // 风格别名（向后兼容全项目页面）
  static const Color warmOrange = Color(0xFFD68553);
  static const Color peachPink = Color(0xFFDFA398);
  static const Color purpleColor = Color(0xFF7B73B5);
  static const Color warmPink = Color(0xFFCE849C);
  static const Color candleGlow = Color(0xFF7BB0E8);
  static const Color spiritBlue = Color(0xFF2B5B8A);
  static const Color cloudPink = Color(0xFFEFF4F9);
  static const Color starPurple = Color(0xFF3E6496);
  static const Color nightDeep = Color(0xFF0A1324);
  static const Color nightSurface = Color(0xFF122036);
  static const Color nightSurfaceElevated = Color(0xFF192B45);
  static const Color backgroundColor = Color(0xFFC8D8E7);
  static const Color skyBlue = Color(0xFF4777A6);
  static const Color gentlePurple = Color(0xFF8880BD);
  static const Color borderCyan = Color(0xFF4777A6);
  static const Color darkBlue = Color(0xFF1F456E);
  static const Color primaryLightColor = Color(0xFF7BB0E8);
  static const Color primaryDarkColor = Color(0xFF1E446B);

  /// 宣纸微边与分割线色
  static const Color lightBorder = Color(0xFFD5E1ED);
  static const Color darkBorder = Color(0x1AC8DCF4);

  static const List<Color> rainbowColors = [
    Color(0xFF3B82D6),
    Color(0xFF5694E8),
    Color(0xFFE8925A),
    Color(0xFF8B7CC8),
    Color(0xFFDFA442),
    Color(0xFF5B7399),
    Color(0xFF6495CE),
  ];

  static const List<Color> warmGradient = [
    Color(0xFF5694E8),
    Color(0xFF2F72D4),
    Color(0xFF1E56B0),
  ];

  static const List<Color> sunsetGradient = [
    Color(0xFFE8925A),
    Color(0xFF8B7CC8),
    Color(0xFF5694E8),
  ];

  static const List<Color> nightGradient = [
    Color(0xFF0C111B),
    Color(0xFF121C2D),
    Color(0xFF1A2A42),
  ];

  /// 辅助方法：根据当前主题获取高对比度标题文字色
  static Color adaptiveTitleColor(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? darkTextPrimary
        : textPrimary;
  }

  /// 辅助方法：根据当前主题获取次级说明文字色
  static Color adaptiveSubtitleColor(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? darkTextSecondary
        : textSecondary;
  }

  /// 辅助方法：根据当前主题获取半透宣纸卡片底色（兼顾深邃山水透现与高文字对比度）
  static Color adaptiveCardColor(BuildContext context, {double opacity = 0.76}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resolvedOpacity = isDark ? (opacity * 0.90).clamp(0.54, 0.88) : opacity;
    return (isDark ? const Color(0xFF0D1B30) : const Color(0xFFFAFBFD))
        .withValues(alpha: resolvedOpacity);
  }

  /// 辅助方法：根据当前主题获取精致亮边描边色
  static Color adaptiveBorderColor(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFA8CCF0).withValues(alpha: 0.18)
        : Colors.white.withValues(alpha: 0.68);
  }

  /// 辅助方法：给直接浮于水墨背景上的文字提供柔和可读衬底徽章，彻底杜绝文字融入山峰/湖水
  static Widget sectionLabelPill(
    BuildContext context,
    String text, {
    IconData? icon,
    Color? accentColor,
    EdgeInsetsGeometry margin = const EdgeInsets.only(bottom: 10),
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = accentColor ?? Theme.of(context).colorScheme.primary;
    return Padding(
      padding: margin,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4.5),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0B172A).withValues(alpha: 0.74)
                : const Color(0xFFFAFBFD).withValues(alpha: 0.80),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isDark
                  ? const Color(0xFFA8CCF0).withValues(alpha: 0.18)
                  : Colors.white.withValues(alpha: 0.74),
              width: 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 13.5, color: accent),
                const SizedBox(width: 5),
              ],
              Text(
                text,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                  color: isDark ? darkTextPrimary : textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 辅助方法：统一明暗双模式立体湖光阴影（亮色双层澄蓝软影，暗色沉静深影）
  static List<BoxShadow> adaptiveCardShadow(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.30),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ];
    }
    return [
      BoxShadow(
        color: const Color(0xFF1B52A8).withValues(alpha: 0.085),
        blurRadius: 22,
        offset: const Offset(0, 8),
      ),
      BoxShadow(
        color: const Color(0xFF0F294A).withValues(alpha: 0.035),
        blurRadius: 4,
        offset: const Offset(0, 1),
      ),
    ];
  }

  /// 辅助方法：统一瓷白/夜蓝卡片装饰
  static BoxDecoration adaptiveCardDecoration(
    BuildContext context, {
    double radius = 20,
    double opacity = 0.97,
    Color? borderColor,
  }) {
    return BoxDecoration(
      color: adaptiveCardColor(context, opacity: opacity),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: borderColor ?? adaptiveBorderColor(context),
        width: 1,
      ),
      boxShadow: adaptiveCardShadow(context),
    );
  }

  // 兼容层：为仍在迁移中的页面提供一个可用的全局配色对象。
  static const ColorScheme fallbackColorScheme = ColorScheme.light(
    primary: primaryColor,
    onPrimary: Color(0xFFFFFFFF),
    secondary: secondaryColor,
    onSecondary: Color(0xFFFFFFFF),
    tertiary: tertiaryColor,
    onTertiary: Color(0xFF162131),
    error: errorColor,
    onError: Color(0xFFFFFFFF),
    surface: backgroundColor,
    onSurface: textPrimary,
    surfaceContainerLow: Color(0xFFFFFFFF),
    surfaceContainerHighest: Color(0xFFEBF2FC),
    onSurfaceVariant: textSecondary,
    outline: lightBorder,
  );

  static ThemeData buildLightTheme(DayThemePreset preset) {
    final primary = preset.primary;
    final secondary = preset.secondary;
    final tertiary = preset.tertiary;
    final bg = preset.surfaceBase;
    final primaryTint = Color.lerp(Colors.white, primary, 0.12)!;
    final primaryContainerFg = Color.lerp(primary, Colors.black, 0.25)!;

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        brightness: Brightness.light,
        primary: primary,
        secondary: secondary,
        tertiary: tertiary,
        surface: bg,
        error: errorColor,
      ).copyWith(
        onPrimary: const Color(0xFFFFFFFF),
        primaryContainer: primaryTint,
        onPrimaryContainer: primaryContainerFg,
        onSecondary: const Color(0xFFFFFFFF),
        secondaryContainer: Color.lerp(Colors.white, secondary, 0.12)!,
        onSecondaryContainer: Color.lerp(secondary, Colors.black, 0.24)!,
        onSurface: textPrimary,
        onSurfaceVariant: textSecondary,
        onError: const Color(0xFFFFFFFF),
        outline: lightBorder,
        outlineVariant: const Color(0xFFECF2F9),
        surfaceContainerLowest: const Color(0xFFFFFFFF),
        surfaceContainerLow: const Color(0xFFFFFFFF),
        surfaceContainer: const Color(0xFFF3F7FC),
        surfaceContainerHigh: const Color(0xFFECF2FA),
        surfaceContainerHighest: const Color(0xFFE4ECF7),
      ),
      scaffoldBackgroundColor: bg,
      appBarTheme: AppBarTheme(
        backgroundColor: bg.withValues(alpha: 0.90),
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: textPrimary,
          letterSpacing: 0.6,
        ),
        iconTheme: const IconThemeData(color: textPrimary),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: lightBorder, width: 1),
        ),
        shadowColor: primary.withValues(alpha: 0.085),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          side: const BorderSide(color: lightBorder, width: 1.2),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF6F9FD),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: lightBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: lightBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: primary, width: 1.4),
        ),
        hintStyle: const TextStyle(color: textTertiary),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFFFDFEFF),
        surfaceTintColor: Colors.transparent,
        indicatorColor: primaryTint,
        elevation: 0,
        height: 68,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 23,
            color: selected ? primary : textSecondary,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? primary : textSecondary,
          );
        }),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Color(0xFFFCFDFF),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: const Color(0xFFFCFDFF),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: Color.lerp(primary, const Color(0xFF0A1424), 0.55)!,
        contentTextStyle: const TextStyle(
          color: Color(0xFFF4F8FC),
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
          height: 1.4,
        ),
        behavior: SnackBarBehavior.floating,
        elevation: 4,
        insetPadding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xFFECF2F9),
        thickness: 0.8,
      ),
    );
  }

  static final ThemeData lightTheme = buildLightTheme(DayThemePreset.qinglan);

  static ThemeData buildDarkTheme(NightThemePreset preset) {
    final primary = preset.primary;
    final secondary = preset.secondary;
    final tertiary = preset.tertiary;
    final deep = preset.deepBg;
    final surface = preset.surfaceBg;
    final elevated = preset.surfaceElevated;
    final primaryContainer = Color.lerp(surface, primary, 0.22)!;

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        brightness: Brightness.dark,
        primary: primary,
        secondary: secondary,
        tertiary: tertiary,
        surface: surface,
        error: const Color(0xFFF87171),
      ).copyWith(
        onPrimary: deep,
        primaryContainer: primaryContainer,
        onPrimaryContainer: Color.lerp(primary, Colors.white, 0.65)!,
        onSecondary: deep,
        secondaryContainer: Color.lerp(surface, secondary, 0.16)!,
        onSecondaryContainer: Color.lerp(secondary, Colors.white, 0.65)!,
        onSurface: darkTextPrimary,
        onSurfaceVariant: darkTextSecondary,
        onError: const Color(0xFF2B0B0D),
        outline: const Color(0x1CDBEAFF),
        outlineVariant: const Color(0x10DBEAFE),
        surfaceContainerLowest: deep,
        surfaceContainerLow: surface,
        surfaceContainer: Color.lerp(surface, elevated, 0.5)!,
        surfaceContainerHigh: elevated,
        surfaceContainerHighest: Color.lerp(elevated, Colors.white, 0.08)!,
      ),
      scaffoldBackgroundColor: deep,
      appBarTheme: AppBarTheme(
        backgroundColor: deep.withValues(alpha: 0.88),
        foregroundColor: darkTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: darkTextPrimary,
          letterSpacing: 0.6,
        ),
        iconTheme: const IconThemeData(color: darkTextPrimary),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: darkBorder, width: 1),
        ),
        shadowColor: Colors.black.withValues(alpha: 0.35),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: deep,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: deep,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          side: const BorderSide(color: Color(0x22DBEAFE), width: 1),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: elevated,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0x14DBEAFE)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0x14DBEAFE)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: primary, width: 1.4),
        ),
        hintStyle: TextStyle(color: darkTextSecondary.withValues(alpha: 0.7)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: primaryContainer,
        elevation: 0,
        height: 68,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 23,
            color: selected ? primary : darkTextSecondary,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? primary : darkTextSecondary,
          );
        }),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: elevated,
        contentTextStyle: const TextStyle(
          color: darkTextPrimary,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
          height: 1.4,
        ),
        behavior: SnackBarBehavior.floating,
        elevation: 4,
        insetPadding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0x14DBEAFE),
        thickness: 0.8,
      ),
    );
  }

  static final ThemeData darkTheme = buildDarkTheme(NightThemePreset.yueying);
}

// 兼容旧页面中的 `colorScheme.*` 直接访问，避免迁移阶段大面积编译失败。
const ColorScheme colorScheme = AppTheme.fallbackColorScheme;
