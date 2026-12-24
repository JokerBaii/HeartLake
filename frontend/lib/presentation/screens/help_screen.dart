// 帮助页面
//
// 展示常见问题和使用指南。

import 'package:flutter/material.dart';
import '../../utils/app_theme.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';
import '../providers/theme_provider.dart';

/// 帮助与反馈页面
///
/// 提供常见问题解答（FAQ）、安全须知和联系方式，
/// 帮助用户了解心湖的核心功能和使用方式。
/// 纯展示型 StatelessWidget，无状态管理。
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  static const List<(String, String)> _faqs = [
    ('如何发布石头？', '点击首页底部的「投石」按钮，选择心情并写下内容即可发布。'),
    ('什么是涟漪？', '涟漪是对石头的共鸣反馈，代表你听见了这份心情。'),
    ('什么是纸船？', '纸船是匿名私信，可向石头作者寄去温暖的私密回应。'),
    ('如何添加好友？', '纸船互动后可在联系人中私聊，随时可自行管理或移除。'),
    ('灯是什么？', '灯是免费的温暖陪伴，系统感知到你需要关怀时会自动点亮。'),
    ('如何举报不当内容？', '长按石头或纸船并选择「举报」，我们会在 24 小时内处理。'),
    ('什么是守护者？', '心湖的温暖守护系统，在你需要陪伴时为你点亮灯光并提供支持。'),
    ('灯有什么特权？', '点亮灯后可享有更多灯火关怀、心理咨询预约与深度情感分析。'),
    ('如何保护我的隐私？', '心湖采用端到端加密与隐私保护机制，可在隐私设置中管理权限与导出数据。'),
    ('情感日历是什么？', '以日历与热力图记录每日心情起伏，帮你看见自己的情绪变化。'),
    ('如何注销账号？', '在隐私与安全中可停用或永久删除账号；停用后 30 天内可恢复。'),
  ];

  Widget _buildWaterDivider(bool isDark) {
    return Container(
      height: 1,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.transparent,
            (isDark ? const Color(0xFF93C5FD) : AppTheme.primaryColor)
                .withValues(alpha: isDark ? 0.16 : 0.14),
            Colors.transparent,
          ],
        ),
      ),
    );
  }

  /// 构建内容分区标题
  Widget _buildSectionHeader(BuildContext context, String title, bool isDark) {
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: accent,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  /// 构建可展开的 FAQ 条目，直接铺展于开放湖面之上
  Widget _buildFAQ(
    BuildContext context,
    String question,
    String answer,
    bool isDark,
  ) {
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;

    return Column(
      children: [
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            childrenPadding: const EdgeInsets.fromLTRB(6, 0, 6, 14),
            iconColor: accent,
            collapsedIconColor: subtitleColor,
            title: Text(
              question,
              style: TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 15,
                color: titleColor,
              ),
            ),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  answer,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: subtitleColor,
                    height: 1.58,
                  ),
                ),
              ),
            ],
          ),
        ),
        _buildWaterDivider(isDark),
      ],
    );
  }

  /// 构建安全须知条目
  Widget _buildSafetyTip(
    BuildContext context,
    IconData icon,
    String text,
    bool isDark,
  ) {
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final glassFill = isDark
        ? const Color(0xFF16253D).withValues(alpha: 0.56)
        : Colors.white.withValues(alpha: 0.44);
    final glassBorder = isDark
        ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.72);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: glassFill,
                  border: Border.all(color: glassBorder, width: 1),
                ),
                child: Icon(icon, color: accent, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    text,
                    style: TextStyle(
                      color: titleColor.withValues(alpha: 0.90),
                      fontSize: 14,
                      height: 1.55,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        _buildWaterDivider(isDark),
      ],
    );
  }

  /// 以 SnackBar 形式展示联系方式
  void _showContactInfo(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.primaryColor,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final mediaPadding = MediaQuery.of(context).padding;
    final topClearance = mediaPadding.top + kLakeTopDockHeight + 12;
    final bottomClearance = mediaPadding.bottom + 32;
    final glassFill = isDark
        ? const Color(0xFF16253D).withValues(alpha: 0.56)
        : Colors.white.withValues(alpha: 0.44);
    final glassBorder = isDark
        ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.72);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const LakeTopDock(
        title: '帮助与反馈',
        showBack: true,
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: WaterBackground(showHorizon: true, scene: LakeBackdropStyle.xiaowu),
          ),
          ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              topClearance,
              16,
              bottomClearance,
            ),
            children: [
              _buildSectionHeader(context, '常见问题', isDark),
              for (final (q, a) in _faqs) _buildFAQ(context, q, a, isDark),
              const SizedBox(height: 24),
              _buildSectionHeader(context, '安全须知', isDark),
              _buildSafetyTip(
                context,
                Icons.visibility_off_outlined,
                '心湖是匿名社区，请不要在石头中透露个人真实信息。',
                isDark,
              ),
              _buildSafetyTip(
                context,
                Icons.flag_outlined,
                '如遇到骚扰或不当内容，请及时长按举报。',
                isDark,
              ),
              _buildSafetyTip(
                context,
                Icons.phone_in_talk_outlined,
                '若正经历心理困扰，请拨打心理援助热线：400-161-9995',
                isDark,
              ),
              const SizedBox(height: 24),
              _buildSectionHeader(context, '联系我们', isDark),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _showContactInfo(
                    context,
                    '请发送邮件至 support@heartlake.app',
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: glassFill,
                            border: Border.all(color: glassBorder, width: 1),
                          ),
                          child: Icon(
                            Icons.mail_outline_rounded,
                            color: accent,
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '邮箱反馈',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                  color: titleColor,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'support@heartlake.app',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: subtitleColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: subtitleColor,
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              _buildWaterDivider(isDark),
            ],
          ),
        ],
      ),
    );
  }
}
