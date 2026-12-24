// 帮助与反馈页面（宋画半透宣纸分组 + 精简常见问题与关怀指引）

import 'package:flutter/material.dart';

import '../../utils/app_theme.dart';
import '../providers/theme_provider.dart';
import '../widgets/lake_icon_badge.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  static const List<(String, String)> _faqs = [
    ('如何投出心石？', '点击底部「投石」，选定情绪并写下心事即可投入湖面。'),
    ('涟漪与纸船是什么？', '涟漪代表轻轻听见；纸船是寄给作者的私密温暖回应。'),
    ('头像与网名谁能看到？', '设为公开时全平台可见；匿名模式下仅成为好友后私聊可见，互动相遇保持匿名。'),
    ('灯火计划是什么？', '系统感知到你需要陪伴时会自动为你点亮灯火，无需任何费用。'),
    ('如何举报不当内容？', '长按心石或纸船选择「举报」，我们会在 24 小时内处理。'),
    ('如何管理隐私或注销账号？', '前往「设置 → 隐私与安全」即可管理可见性、导出记录或停用账号。'),
  ];

  void _showContactInfo(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final mediaPadding = MediaQuery.of(context).padding;
    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : accent.withValues(alpha: 0.10);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const LakeTopDock(title: '帮助与反馈', showBack: true),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: WaterBackground(
              showHorizon: true,
              scene: LakeBackdropStyle.xiaowu,
            ),
          ),
          ListView(
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              20,
              mediaPadding.top + kLakeTopDockHeight + 14,
              20,
              mediaPadding.bottom + 36,
            ),
            children: [
              AppTheme.sectionLabelPill(
                context,
                '常见问题',
                icon: Icons.help_rounded,
              ),
              _buildCard(
                context,
                Column(
                  children: [
                    for (var i = 0; i < _faqs.length; i++) ...[
                      Theme(
                        data: Theme.of(context)
                            .copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          tilePadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 2),
                          childrenPadding:
                              const EdgeInsets.fromLTRB(16, 0, 16, 14),
                          iconColor: accent,
                          collapsedIconColor: subtitleColor,
                          title: Text(
                            _faqs[i].$1,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14.5,
                              color: titleColor,
                            ),
                          ),
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                _faqs[i].$2,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: subtitleColor,
                                  height: 1.55,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (i < _faqs.length - 1)
                        Divider(
                          height: 1,
                          thickness: 0.6,
                          indent: 16,
                          endIndent: 16,
                          color: dividerColor,
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),

              AppTheme.sectionLabelPill(
                context,
                '湖畔守护',
                icon: Icons.shield_rounded,
              ),
              _buildCard(
                context,
                Column(
                  children: [
                    _buildTipRow(
                      context,
                      icon: Icons.visibility_off_rounded,
                      text: '请避免在公开心石中留下个人真实敏感信息。',
                      accent: LakeGlyphColors.indigo,
                      isDark: isDark,
                    ),
                    Divider(
                      height: 1,
                      thickness: 0.6,
                      indent: 58,
                      endIndent: 16,
                      color: dividerColor,
                    ),
                    _buildTipRow(
                      context,
                      icon: Icons.phone_in_talk_rounded,
                      text: '如正经历情绪困扰，可随时拨打 400-161-9995 寻求专业支持。',
                      accent: LakeGlyphColors.jade,
                      isDark: isDark,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              AppTheme.sectionLabelPill(
                context,
                '联系我们',
                icon: Icons.mail_rounded,
              ),
              _buildCard(
                context,
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => _showContactInfo(
                    context,
                    '反馈邮箱：support@heartlake.app',
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        const LakeIconBadge(
                          icon: Icons.mail_rounded,
                          color: LakeGlyphColors.celadon,
                          size: 36,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '意见反馈',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: titleColor,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'support@heartlake.app',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: subtitleColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: subtitleColor,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCard(BuildContext context, Widget child) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.adaptiveCardColor(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppTheme.adaptiveBorderColor(context),
          width: 0.85,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }

  Widget _buildTipRow(
    BuildContext context, {
    required IconData icon,
    required String text,
    required Color accent,
    required bool isDark,
  }) {
    final titleColor = AppTheme.adaptiveTitleColor(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LakeIconBadge(
            icon: icon,
            color: accent,
            size: 34,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.5,
                  color: titleColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
