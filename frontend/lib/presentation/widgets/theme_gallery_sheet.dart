// 主题与二十四境湖景画卷选择器
//
// 遵循 Apple HIG 分段控制 + 宋画宣纸美学：
// - 上半区：白天模式（5套预设主题）与黑夜模式（5套预设主题）双段切换，完整替换主色、辅助色与专属画卷；
// - 下半区：二十四境宋韵湖景画卷（17 昼境 + 7 夜境）自由挑选或随境流转。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../utils/app_theme.dart';
import '../providers/theme_provider.dart';

class ThemeGallerySheet extends StatefulWidget {
  const ThemeGallerySheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const ThemeGallerySheet(),
    );
  }

  @override
  State<ThemeGallerySheet> createState() => _ThemeGallerySheetState();
}

class _ThemeGallerySheetState extends State<ThemeGallerySheet> {
  late bool _viewingNight;
  int _galleryFilter = 0; // 0 = 全部24境, 1 = 昼境17, 2 = 夜境7

  @override
  void initState() {
    super.initState();
    _viewingNight = context.read<ThemeProvider>().isDarkMode;
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final sheetBg =
        isDark ? Theme.of(context).colorScheme.surface : const Color(0xFFFAFBFD);
    final borderColor = isDark
        ? const Color(0xFF9AC5F0).withValues(alpha: 0.16)
        : const Color(0xFFD5E1ED);
    final maxHeight = MediaQuery.of(context).size.height * 0.84;

    final galleryScenes = switch (_galleryFilter) {
      1 => LakeBackdropStyle.dayScenes,
      2 => LakeBackdropStyle.nightScenes,
      _ => LakeBackdropStyle.values
          .where((s) => s != LakeBackdropStyle.auto)
          .toList(),
    };

    return SizedBox(
      width: double.infinity,
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          MediaQuery.of(context).padding.bottom + 18,
        ),
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(top: BorderSide(color: borderColor, width: 1)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: subtitleColor.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text(
                  '主题与画卷',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    themeProvider.setBackdropStyle(LakeBackdropStyle.auto);
                    Navigator.pop(context);
                  },
                  child: Text(
                    themeProvider.backdropStyle == LakeBackdropStyle.auto
                        ? '画卷随境流转'
                        : '恢复随境流转',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: accent,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 白天 / 黑夜模式切换胶囊
            _buildModeSegment(
              isDark: isDark,
              accent: accent,
              titleColor: titleColor,
              subtitleColor: subtitleColor,
              themeProvider: themeProvider,
            ),
            const SizedBox(height: 16),

            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          _viewingNight ? '黑夜主题 · 五境' : '白天主题 · 五境',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: titleColor,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '含配色与专属画卷',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: subtitleColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 122,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        itemCount: _viewingNight
                            ? NightThemePreset.values.length
                            : DayThemePreset.values.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (_, index) {
                          if (_viewingNight) {
                            final preset = NightThemePreset.values[index];
                            final selected = themeProvider.isDarkMode &&
                                themeProvider.nightTheme == preset;
                            return _buildThemePresetCard(
                              label: preset.label,
                              subtitle: preset.subtitle,
                              primary: preset.primary,
                              secondary: preset.secondary,
                              backdrop: preset.defaultBackdrop,
                              selected: selected,
                              onTap: () {
                                themeProvider.setNightTheme(preset);
                                Navigator.pop(context);
                              },
                            );
                          } else {
                            final preset = DayThemePreset.values[index];
                            final selected = !themeProvider.isDarkMode &&
                                themeProvider.dayTheme == preset;
                            return _buildThemePresetCard(
                              label: preset.label,
                              subtitle: preset.subtitle,
                              primary: preset.primary,
                              secondary: preset.secondary,
                              backdrop: preset.defaultBackdrop,
                              selected: selected,
                              onTap: () {
                                themeProvider.setDayTheme(preset);
                                Navigator.pop(context);
                              },
                            );
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: 20),

                    // 二十四境画卷头与筛选
                    Row(
                      children: [
                        Text(
                          '湖景画卷 · 二十四境',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: titleColor,
                          ),
                        ),
                        const Spacer(),
                        _buildFilterChip('全部', 0, accent, isDark),
                        const SizedBox(width: 6),
                        _buildFilterChip('昼境', 1, accent, isDark),
                        const SizedBox(width: 6),
                        _buildFilterChip('夜境', 2, accent, isDark),
                      ],
                    ),
                    const SizedBox(height: 10),

                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 9,
                        crossAxisSpacing: 9,
                        childAspectRatio: 0.78,
                      ),
                      itemCount: galleryScenes.length,
                      itemBuilder: (_, index) {
                        final style = galleryScenes[index];
                        final selected = themeProvider.backdropStyle == style;
                        return GestureDetector(
                          onTap: () {
                            themeProvider.setBackdropStyle(style);
                            Navigator.pop(context);
                          },
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.asset(
                                  style.assetPath,
                                  cacheWidth: 240,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) =>
                                      Container(color: accent),
                                ),
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      stops: const [0.45, 1.0],
                                      colors: [
                                        Colors.transparent,
                                        Colors.black.withValues(alpha: 0.62),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: selected
                                          ? accent
                                          : Colors.white
                                              .withValues(alpha: 0.32),
                                      width: selected ? 2.2 : 0.8,
                                    ),
                                  ),
                                ),
                                if (selected)
                                  Positioned(
                                    top: 6,
                                    right: 6,
                                    child: Container(
                                      width: 20,
                                      height: 20,
                                      decoration: BoxDecoration(
                                        color: accent,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.check_rounded,
                                        size: 13,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                Positioned(
                                  left: 7,
                                  right: 7,
                                  bottom: 7,
                                  child: Text(
                                    style.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeSegment({
    required bool isDark,
    required Color accent,
    required Color titleColor,
    required Color subtitleColor,
    required ThemeProvider themeProvider,
  }) {
    Widget tab(bool night, IconData icon, String label) {
      final selected = _viewingNight == night;
      return Expanded(
        child: GestureDetector(
          onTap: () {
            setState(() => _viewingNight = night);
            themeProvider.setThemeMode(night ? ThemeMode.dark : ThemeMode.light);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 40,
            decoration: BoxDecoration(
              color: selected
                  ? (isDark
                      ? const Color(0xFF213654)
                      : const Color(0xFFFFFFFF))
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              boxShadow: selected && !isDark
                  ? [
                      BoxShadow(
                        color: const Color(0xFF1B3B63).withValues(alpha: 0.08),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected ? accent : subtitleColor,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? titleColor : subtitleColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.06)
            : const Color(0xFFE6EEF6),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          tab(false, Icons.wb_sunny_rounded, '白天模式'),
          tab(true, Icons.nights_stay_rounded, '黑夜模式'),
        ],
      ),
    );
  }

  Widget _buildThemePresetCard({
    required String label,
    required String subtitle,
    required Color primary,
    required Color secondary,
    required LakeBackdropStyle backdrop,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 138,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? primary : Colors.white.withValues(alpha: 0.30),
            width: selected ? 2.4 : 0.9,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                backdrop.assetPath,
                cacheWidth: 240,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(color: primary),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.22, 1.0],
                    colors: [
                      Colors.black.withValues(alpha: 0.08),
                      Colors.black.withValues(alpha: 0.72),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 8,
                left: 8,
                child: Row(
                  children: [
                    _swatchDot(primary),
                    const SizedBox(width: 4),
                    _swatchDot(secondary),
                  ],
                ),
              ),
              if (selected)
                Positioned(
                  top: 7,
                  right: 7,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: primary,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      size: 13,
                      color: Colors.white,
                    ),
                  ),
                ),
              Positioned(
                left: 10,
                right: 10,
                bottom: 9,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.82),
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _swatchDot(Color color) {
    return Container(
      width: 13,
      height: 13,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.85), width: 1.2),
      ),
    );
  }

  Widget _buildFilterChip(String label, int index, Color accent, bool isDark) {
    final active = _galleryFilter == index;
    return GestureDetector(
      onTap: () => setState(() => _galleryFilter = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
        decoration: BoxDecoration(
          color: active
              ? accent.withValues(alpha: isDark ? 0.28 : 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active
                ? accent.withValues(alpha: 0.55)
                : (isDark ? Colors.white24 : const Color(0xFFD0DCE8)),
            width: 0.8,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            color: active
                ? accent
                : AppTheme.adaptiveSubtitleColor(context),
          ),
        ),
      ),
    );
  }
}
