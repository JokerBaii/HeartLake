// 心绪印记统一入口（日历 / 趋势 / 热力图）
//
// 将原先在倒影页并列的三个情绪分析入口收束为一处轻盈导航页，
// 既减轻倒影主页负担，又完整保留情绪日历、趋势与热力图深度体验。

import 'package:flutter/material.dart';

import '../../utils/app_theme.dart';
import '../providers/theme_provider.dart';
import '../widgets/lake_icon_badge.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';
import 'emotion_calendar_screen.dart';
import 'emotion_heatmap_screen.dart';
import 'emotion_trends_screen.dart';

class EmotionHubScreen extends StatelessWidget {
  const EmotionHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final mediaPadding = MediaQuery.of(context).padding;

    final entries = [
      (
        icon: Icons.calendar_month_rounded,
        color: LakeGlyphColors.indigo,
        title: '情绪日历',
        subtitle: '按月回看每日心绪与投石片段',
        tag: '日历',
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const EmotionCalendarScreen()),
        ),
      ),
      (
        icon: Icons.auto_graph_rounded,
        color: LakeGlyphColors.celadon,
        title: '情绪趋势',
        subtitle: '观察近期心情起伏与主调变化',
        tag: '曲线',
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const EmotionTrendsScreen()),
        ),
      ),
      (
        icon: Icons.grid_view_rounded,
        color: LakeGlyphColors.jade,
        title: '情绪热力图',
        subtitle: '以全年格阵看见情绪的疏密节奏',
        tag: '全年',
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const EmotionHeatmapScreen()),
        ),
      ),
    ];

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const LakeTopDock(title: '心绪印记', showBack: true),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: WaterBackground(
              showHorizon: true,
              scene: LakeBackdropStyle.hefeng,
            ),
          ),
          ListView(
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              20,
              mediaPadding.top + kLakeTopDockHeight + 18,
              20,
              mediaPadding.bottom + 36,
            ),
            children: [
              AppTheme.sectionLabelPill(
                context,
                '情绪观察',
                icon: Icons.water_drop_rounded,
              ),
              for (var i = 0; i < entries.length; i++) ...[
                _buildEntryCard(
                  context,
                  isDark: isDark,
                  accent: entries[i].color,
                  titleColor: titleColor,
                  subtitleColor: subtitleColor,
                  icon: entries[i].icon,
                  title: entries[i].title,
                  subtitle: entries[i].subtitle,
                  tag: entries[i].tag,
                  onTap: entries[i].onTap,
                ),
                if (i < entries.length - 1) const SizedBox(height: 12),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEntryCard(
    BuildContext context, {
    required bool isDark,
    required Color accent,
    required Color titleColor,
    required Color subtitleColor,
    required IconData icon,
    required String title,
    required String subtitle,
    required String tag,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppTheme.adaptiveCardColor(context),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: AppTheme.adaptiveBorderColor(context),
              width: 0.85,
            ),
          ),
          child: Row(
            children: [
              LakeIconBadge(
                icon: icon,
                color: accent,
                size: 46,
                iconSize: 30,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: titleColor,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color:
                                accent.withValues(alpha: isDark ? 0.18 : 0.10),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            tag,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 13,
                        color: subtitleColor,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: subtitleColor.withValues(alpha: 0.72),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
