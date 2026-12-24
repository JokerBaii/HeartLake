// 心理咨询预约与陪伴演示页
//
// 采用「澄澈湖蓝 + Apple HIG Liquid Glass + 无卡片开放水面」设计语言。
// 该页面仅用于本地展示与交互体验，不连接真实预约或后台链路。

import 'dart:ui';

import 'package:flutter/material.dart';

import '../../utils/app_theme.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';

const List<String> _demoSlots = <String>[
  '09:30',
  '11:00',
  '14:30',
  '16:00',
  '19:30',
];

const List<String> _autoReplies = <String>[
  '已收到你的预约意向。当前为本地预览模式，你的文字只停留在当前页面。',
  '可以慢慢补充最近的作息、压力来源，或此刻最想放下的念头。',
  '这里保留了完整的对话节奏，后续接入真实服务时可直接无缝衔接。',
];

const List<_DemoCounselor> _demoCounselors = <_DemoCounselor>[
  _DemoCounselor(
    name: '林雾',
    title: '情绪减压顾问',
    focus: '适合疲惫、失眠、生活节奏被打乱的时刻',
    shift: '上午与夜间',
    icon: Icons.air_rounded,
  ),
  _DemoCounselor(
    name: '安屿',
    title: '关系沟通陪伴师',
    focus: '适合关系拉扯、难以表达或反复内耗的时刻',
    shift: '下午与晚间',
    icon: Icons.waves_rounded,
  ),
  _DemoCounselor(
    name: '知夏',
    title: '压力与节奏支持',
    focus: '适合学业工作压力、焦虑或目标失衡的时刻',
    shift: '工作日晚间',
    icon: Icons.wb_sunny_outlined,
  ),
];

class ConsultationScreen extends StatefulWidget {
  const ConsultationScreen({super.key});

  @override
  State<ConsultationScreen> createState() => _ConsultationScreenState();
}

class _ConsultationScreenState extends State<ConsultationScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final List<_DemoSession> _sessions;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _sessions = <_DemoSession>[
      _DemoSession(
        id: 'demo-upcoming',
        counselor: _demoCounselors[0],
        scheduledAt: _demoDayAt(2, '19:30'),
        statusLabel: '待回访',
        preview: '这周情绪起伏比较大，想先留一个夜间时段做预沟通。',
        sourceLabel: '演示预约',
      ),
      _DemoSession(
        id: 'demo-checkin',
        counselor: _demoCounselors[1],
        scheduledAt: _demoDayAt(1, '14:30'),
        statusLabel: '已建档',
        preview: '希望练习更稳定地表达感受，不再总是把话咽回去。',
        sourceLabel: '演示会话',
      ),
    ];
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _savePreviewSession(_DemoSession session) {
    setState(() {
      _sessions.removeWhere((item) => item.id == session.id);
      _sessions.insert(0, session);
    });
    _tabController.animateTo(1);
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('预约已保存在本地预览，不会提交至后台')),
      );
  }

  void _openSession(_DemoSession session) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _DemoConsultationChatScreen(session: session),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top + kLakeTopDockHeight + 12;

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: Colors.transparent,
      appBar: const LakeTopDock(
        title: '心理咨询',
        showBack: true,
      ),
      body: Stack(
        children: <Widget>[
          const Positioned.fill(
            child: WaterBackground(showHorizon: false),
          ),
          Column(
            children: <Widget>[
              SizedBox(height: topInset),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _GlassSegmentedSwitcher(
                  controller: _tabController,
                  labels: const <String>['预约咨询', '我的预约'],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: <Widget>[
                    _DemoBookingTab(onCreateSession: _savePreviewSession),
                    _DemoSessionTab(
                      sessions: _sessions,
                      onOpenSession: _openSession,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 悬浮感液态玻璃分段切换胶囊
class _GlassSegmentedSwitcher extends StatelessWidget {
  const _GlassSegmentedSwitcher({
    required this.controller,
    required this.labels,
  });

  final TabController controller;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final borderColor = isDark
        ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.72);

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: Container(
          height: 44,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF16253D).withValues(alpha: 0.56)
                : Colors.white.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: TabBar(
            controller: controller,
            dividerColor: Colors.transparent,
            indicatorSize: TabBarIndicatorSize.tab,
            splashBorderRadius: BorderRadius.circular(18),
            indicator: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? <Color>[
                        AppTheme.primaryLightColor.withValues(alpha: 0.28),
                        AppTheme.primaryColor.withValues(alpha: 0.40),
                      ]
                    : const <Color>[
                        Color(0xFF3B82E0),
                        AppTheme.primaryColor,
                      ],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isDark
                    ? AppTheme.primaryLightColor.withValues(alpha: 0.32)
                    : Colors.white.withValues(alpha: 0.28),
                width: 0.8,
              ),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: (isDark ? Colors.black : AppTheme.primaryColor)
                      .withValues(alpha: isDark ? 0.28 : 0.22),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            labelColor: isDark ? AppTheme.darkTextPrimary : Colors.white,
            unselectedLabelColor: subtitleColor,
            labelStyle: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
            ),
            unselectedLabelStyle: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
            ),
            tabs: labels.map((String label) => Tab(text: label)).toList(),
          ),
        ),
      ),
    );
  }
}

class _DemoBookingTab extends StatefulWidget {
  const _DemoBookingTab({
    required this.onCreateSession,
  });

  final ValueChanged<_DemoSession> onCreateSession;

  @override
  State<_DemoBookingTab> createState() => _DemoBookingTabState();
}

class _DemoBookingTabState extends State<_DemoBookingTab> {
  final TextEditingController _noteController = TextEditingController();
  int _selectedCounselorIndex = 0;
  int _selectedDayOffset = 1;
  String _selectedSlot = _demoSlots[2];

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  void _submitPreview() {
    final counselor = _demoCounselors[_selectedCounselorIndex];
    final note = _noteController.text.trim();
    final session = _DemoSession(
      id: 'demo-${DateTime.now().millisecondsSinceEpoch}',
      counselor: counselor,
      scheduledAt: _demoDayAt(_selectedDayOffset, _selectedSlot),
      statusLabel: '待确认',
      preview: note.isEmpty ? '想先预约一个时段，聊聊最近的状态。' : note,
      sourceLabel: '本地草稿',
    );
    widget.onCreateSession(session);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final selectedCounselor = _demoCounselors[_selectedCounselorIndex];
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return ListView(
      padding: EdgeInsets.fromLTRB(20, 14, 20, bottomInset + 28),
      children: <Widget>[
        // 开放水面标题区
        Row(
          children: <Widget>[
            _buildGlassBadge(
              context: context,
              icon: Icons.spa_outlined,
              label: '本地预览 · 隐私仅存本机',
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          '放慢呼吸，预约一段安静倾听',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: titleColor,
            height: 1.3,
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '选择贴近此刻状态的陪伴方向与时段，随时体验预约与对话节奏。',
          style: TextStyle(
            fontSize: 13.5,
            height: 1.55,
            color: subtitleColor,
          ),
        ),
        const SizedBox(height: 20),
        _buildWaterHairline(isDark),
        const SizedBox(height: 20),

        // 陪伴师选择（无卡片开放行）
        _buildEditorialSectionHeader(
          context: context,
          icon: Icons.water_drop_outlined,
          title: '选择陪伴方向',
        ),
        const SizedBox(height: 10),
        ...List<Widget>.generate(_demoCounselors.length, (int index) {
          final counselor = _demoCounselors[index];
          final isSelected = index == _selectedCounselorIndex;
          return Column(
            children: <Widget>[
              _CounselorOpenRow(
                counselor: counselor,
                isSelected: isSelected,
                onTap: () {
                  setState(() {
                    _selectedCounselorIndex = index;
                  });
                },
              ),
              if (index < _demoCounselors.length - 1)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: _buildWaterHairline(isDark),
                ),
            ],
          );
        }),
        const SizedBox(height: 22),
        _buildWaterHairline(isDark),
        const SizedBox(height: 20),

        // 日期与时段选择
        _buildEditorialSectionHeader(
          context: context,
          icon: Icons.schedule_rounded,
          title: '预约时段',
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: 5,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (BuildContext context, int index) {
              final offset = index + 1;
              final isSelected = offset == _selectedDayOffset;
              return _GlassOptionPill(
                label: _formatDayChip(offset),
                selected: isSelected,
                onTap: () {
                  setState(() {
                    _selectedDayOffset = offset;
                  });
                },
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _demoSlots.map((String slot) {
            return _GlassOptionPill(
              label: slot,
              selected: slot == _selectedSlot,
              onTap: () {
                setState(() {
                  _selectedSlot = slot;
                });
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 22),
        _buildWaterHairline(isDark),
        const SizedBox(height: 20),

        // 留言输入
        _buildEditorialSectionHeader(
          context: context,
          icon: Icons.edit_note_rounded,
          title: '想先说的话',
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF16253D).withValues(alpha: 0.56)
                    : Colors.white.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
                      : Colors.white.withValues(alpha: 0.72),
                  width: 1,
                ),
              ),
              child: TextField(
                controller: _noteController,
                maxLines: 4,
                minLines: 3,
                style: TextStyle(
                  color: titleColor,
                  fontSize: 14.5,
                  height: 1.6,
                ),
                decoration: InputDecoration(
                  hintText: '写下此刻最想被认真接住的感受（选填）',
                  hintStyle: TextStyle(
                    color: subtitleColor.withValues(alpha: 0.8),
                    fontSize: 14,
                  ),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.all(16),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 22),
        _buildWaterHairline(isDark),
        const SizedBox(height: 18),

        // 简洁确认摘要 + 主按钮
        Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '${selectedCounselor.name} · ${selectedCounselor.title}',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: titleColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _formatDateTime(_demoDayAt(_selectedDayOffset, _selectedSlot)),
                    style: TextStyle(
                      fontSize: 13,
                      color: accent,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              '仅存本机',
              style: TextStyle(
                fontSize: 12,
                color: subtitleColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: FilledButton(
            onPressed: _submitPreview,
            style: FilledButton.styleFrom(
              backgroundColor: accent,
              foregroundColor:
                  isDark ? const Color(0xFF0A192F) : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(25),
              ),
              elevation: 0,
            ),
            child: const Text(
              '保存预约演示',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CounselorOpenRow extends StatelessWidget {
  const _CounselorOpenRow({
    required this.counselor,
    required this.isSelected,
    required this.onTap,
  });

  final _DemoCounselor counselor;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: isSelected
                ? (isDark
                    ? const Color(0xFF16253D).withValues(alpha: 0.56)
                    : Colors.white.withValues(alpha: 0.48))
                : Colors.transparent,
            border: Border.all(
              color: isSelected
                  ? accent.withValues(alpha: isDark ? 0.45 : 0.36)
                  : Colors.transparent,
              width: 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: isDark ? 0.16 : 0.12),
                  border: Border.all(
                    color: accent.withValues(alpha: isDark ? 0.28 : 0.22),
                    width: 0.9,
                  ),
                ),
                child: Icon(counselor.icon, color: accent, size: 21),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text(
                          counselor.name,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: titleColor,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          counselor.title,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: accent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      counselor.focus,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: subtitleColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '常见时段 · ${counselor.shift}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: subtitleColor.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Icon(
                  isSelected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 21,
                  color: isSelected
                      ? accent
                      : subtitleColor.withValues(alpha: 0.45),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GlassOptionPill extends StatelessWidget {
  const _GlassOptionPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            color: selected
                ? accent
                : (isDark
                    ? const Color(0xFF16253D).withValues(alpha: 0.56)
                    : Colors.white.withValues(alpha: 0.45)),
            border: Border.all(
              color: selected
                  ? accent
                  : (isDark
                      ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
                      : Colors.white.withValues(alpha: 0.72)),
              width: 1,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected
                  ? (isDark ? const Color(0xFF0A192F) : Colors.white)
                  : titleColor,
            ),
          ),
        ),
      ),
    );
  }
}

class _DemoSessionTab extends StatelessWidget {
  const _DemoSessionTab({
    required this.sessions,
    required this.onOpenSession,
  });

  final List<_DemoSession> sessions;
  final ValueChanged<_DemoSession> onOpenSession;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return ListView(
      padding: EdgeInsets.fromLTRB(20, 14, 20, bottomInset + 28),
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(Icons.shield_outlined, size: 16, color: accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '轻点任一预约，进入本地对话预览。',
                style: TextStyle(
                  fontSize: 13,
                  color: subtitleColor,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _buildWaterHairline(isDark),
        ...List<Widget>.generate(sessions.length, (int index) {
          final session = sessions[index];
          return Column(
            children: <Widget>[
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => onOpenSession(session),
                  borderRadius: BorderRadius.circular(18),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 18,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: accent.withValues(
                                  alpha: isDark ? 0.16 : 0.12,
                                ),
                                border: Border.all(
                                  color: accent.withValues(
                                    alpha: isDark ? 0.28 : 0.22,
                                  ),
                                ),
                              ),
                              child: Icon(
                                session.counselor.icon,
                                color: accent,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    session.counselor.name,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: titleColor,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    session.counselor.title,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: accent,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(
                                  alpha: isDark ? 0.18 : 0.11,
                                ),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: accent.withValues(alpha: 0.24),
                                  width: 0.8,
                                ),
                              ),
                              child: Text(
                                session.statusLabel,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          session.preview,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.55,
                            color: titleColor.withValues(alpha: 0.88),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: <Widget>[
                            Icon(
                              Icons.schedule_rounded,
                              size: 14,
                              color: subtitleColor,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              _formatDateTime(session.scheduledAt),
                              style: TextStyle(
                                fontSize: 12,
                                color: subtitleColor,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              session.sourceLabel,
                              style: TextStyle(
                                fontSize: 12,
                                color: subtitleColor.withValues(alpha: 0.8),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: subtitleColor,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (index < sessions.length - 1) _buildWaterHairline(isDark),
            ],
          );
        }),
      ],
    );
  }
}

class _DemoConsultationChatScreen extends StatefulWidget {
  const _DemoConsultationChatScreen({
    required this.session,
  });

  final _DemoSession session;

  @override
  State<_DemoConsultationChatScreen> createState() =>
      _DemoConsultationChatScreenState();
}

class _DemoConsultationChatScreenState
    extends State<_DemoConsultationChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late final List<_DemoMessage> _messages;
  bool _isReplying = false;

  @override
  void initState() {
    super.initState();
    _messages = <_DemoMessage>[
      _DemoMessage(
        text: '你好，这里是 ${widget.session.counselor.name} 的本地演示对话，内容不会上传。',
        isMine: false,
        timeLabel: _formatClock(widget.session.scheduledAt),
      ),
      _DemoMessage(
        text: widget.session.preview,
        isMine: true,
        timeLabel: _formatClock(widget.session.scheduledAt),
      ),
      _DemoMessage(
        text: '我已记下这个时段。你也可以继续写下此刻的想法。',
        isMine: false,
        timeLabel: _formatClock(widget.session.scheduledAt),
      ),
    ];
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _isReplying) return;

    setState(() {
      _messages.add(_DemoMessage(
        text: text,
        isMine: true,
        timeLabel: _formatClock(DateTime.now()),
      ));
      _controller.clear();
      _isReplying = true;
    });
    _scrollToBottom();

    await Future<void>.delayed(const Duration(milliseconds: 520));
    if (!mounted) return;

    setState(() {
      _messages.add(
        _DemoMessage(
          text: _autoReplies[_messages.length % _autoReplies.length],
          isMine: false,
          timeLabel: _formatClock(DateTime.now()),
        ),
      );
      _isReplying = false;
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final topInset = MediaQuery.of(context).padding.top + kLakeTopDockHeight + 12;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: Colors.transparent,
      appBar: LakeTopDock(
        title: widget.session.counselor.name,
        showBack: true,
        titleWidget: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              widget.session.counselor.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: titleColor,
                letterSpacing: 0.8,
              ),
            ),
            Text(
              '本地演示对话',
              style: TextStyle(
                fontSize: 11,
                color: subtitleColor,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
      body: Stack(
        children: <Widget>[
          const Positioned.fill(
            child: WaterBackground(showHorizon: false),
          ),
          ListView.builder(
            controller: _scrollController,
            padding: EdgeInsets.fromLTRB(
              18,
              topInset,
              18,
              bottomInset + 96,
            ),
            itemCount: _messages.length + 1,
            itemBuilder: (BuildContext context, int index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Center(
                    child: _buildGlassBadge(
                      context: context,
                      icon: Icons.shield_outlined,
                      label: '本地预览 · 不连接后台',
                    ),
                  ),
                );
              }
              final message = _messages[index - 1];
              return _ChatBubble(
                message: message,
                counselor: widget.session.counselor,
              );
            },
          ),
          // 悬浮液态玻璃底部输入栏
          Positioned(
            left: 14,
            right: 14,
            bottom: bottomInset + 10,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    color: isDark
                        ? const Color(0xFF16253D).withValues(alpha: 0.72)
                        : Colors.white.withValues(alpha: 0.66),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFFBFDBFE).withValues(alpha: 0.18)
                          : Colors.white.withValues(alpha: 0.82),
                      width: 1,
                    ),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: (isDark ? Colors.black : const Color(0xFF1B52A8))
                            .withValues(alpha: isDark ? 0.36 : 0.12),
                        blurRadius: 20,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _sendMessage(),
                          style: TextStyle(
                            color: titleColor,
                            fontSize: 15,
                            height: 1.4,
                          ),
                          decoration: InputDecoration(
                            hintText: '写下此刻想说的话...',
                            hintStyle: TextStyle(
                              color: subtitleColor.withValues(alpha: 0.8),
                              fontSize: 14.5,
                            ),
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 11,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: _isReplying ? null : _sendMessage,
                          customBorder: const CircleBorder(),
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: accent,
                            ),
                            child: Center(
                              child: _isReplying
                                  ? SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: isDark
                                            ? const Color(0xFF0A192F)
                                            : Colors.white,
                                      ),
                                    )
                                  : Icon(
                                      Icons.arrow_upward_rounded,
                                      size: 21,
                                      color: isDark
                                          ? const Color(0xFF0A192F)
                                          : Colors.white,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({
    required this.message,
    required this.counselor,
  });

  final _DemoMessage message;
  final _DemoCounselor counselor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final isMine = message.isMine;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment:
            isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (!isMine) ...<Widget>[
            Container(
              width: 34,
              height: 34,
              margin: const EdgeInsets.only(top: 2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accent.withValues(alpha: isDark ? 0.16 : 0.12),
                border: Border.all(
                  color: accent.withValues(alpha: 0.24),
                  width: 0.8,
                ),
              ),
              child: Icon(counselor.icon, size: 17, color: accent),
            ),
            const SizedBox(width: 10),
          ],
          Flexible(
            child: ClipRRect(
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(20),
                topRight: const Radius.circular(20),
                bottomLeft: Radius.circular(isMine ? 20 : 6),
                bottomRight: Radius.circular(isMine ? 6 : 20),
              ),
              child: BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: isMine ? 0 : 16,
                  sigmaY: isMine ? 0 : 16,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: isMine
                        ? (isDark
                            ? AppTheme.primaryColor.withValues(alpha: 0.92)
                            : AppTheme.primaryColor)
                        : (isDark
                            ? const Color(0xFF16253D).withValues(alpha: 0.56)
                            : Colors.white.withValues(alpha: 0.45)),
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(20),
                      topRight: const Radius.circular(20),
                      bottomLeft: Radius.circular(isMine ? 20 : 6),
                      bottomRight: Radius.circular(isMine ? 6 : 20),
                    ),
                    border: Border.all(
                      color: isMine
                          ? Colors.white.withValues(alpha: isDark ? 0.16 : 0.20)
                          : (isDark
                              ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
                              : Colors.white.withValues(alpha: 0.72)),
                      width: 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        message.text,
                        style: TextStyle(
                          fontSize: 14.5,
                          height: 1.55,
                          color: isMine ? Colors.white : titleColor,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        message.timeLabel,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: isMine
                              ? Colors.white.withValues(alpha: 0.72)
                              : subtitleColor.withValues(alpha: 0.78),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DemoCounselor {
  const _DemoCounselor({
    required this.name,
    required this.title,
    required this.focus,
    required this.shift,
    required this.icon,
  });

  final String name;
  final String title;
  final String focus;
  final String shift;
  final IconData icon;
}

class _DemoSession {
  const _DemoSession({
    required this.id,
    required this.counselor,
    required this.scheduledAt,
    required this.statusLabel,
    required this.preview,
    required this.sourceLabel,
  });

  final String id;
  final _DemoCounselor counselor;
  final DateTime scheduledAt;
  final String statusLabel;
  final String preview;
  final String sourceLabel;
}

class _DemoMessage {
  const _DemoMessage({
    required this.text,
    required this.isMine,
    required this.timeLabel,
  });

  final String text;
  final bool isMine;
  final String timeLabel;
}

Widget _buildGlassBadge({
  required BuildContext context,
  required IconData icon,
  required String label,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
  final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

  return ClipRRect(
    borderRadius: BorderRadius.circular(999),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF16253D).withValues(alpha: 0.56)
              : Colors.white.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isDark
                ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
                : Colors.white.withValues(alpha: 0.72),
            width: 0.9,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 14, color: accent),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: subtitleColor,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget _buildEditorialSectionHeader({
  required BuildContext context,
  required IconData icon,
  required String title,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
  final titleColor = AppTheme.adaptiveTitleColor(context);

  return Row(
    children: <Widget>[
      Icon(icon, size: 18, color: accent),
      const SizedBox(width: 8),
      Text(
        title,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: titleColor,
          letterSpacing: 0.3,
        ),
      ),
    ],
  );
}

Widget _buildWaterHairline(bool isDark) {
  return Container(
    height: 0.8,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: <Color>[
          Colors.transparent,
          (isDark ? const Color(0xFFBFDBFE) : AppTheme.primaryColor)
              .withValues(alpha: isDark ? 0.16 : 0.13),
          Colors.transparent,
        ],
      ),
    ),
  );
}

DateTime _demoDayAt(int dayOffset, String slot) {
  final now = DateTime.now();
  final parts = slot.split(':');
  final hour = int.parse(parts[0]);
  final minute = int.parse(parts[1]);
  return DateTime(
    now.year,
    now.month,
    now.day + dayOffset,
    hour,
    minute,
  );
}

String _formatDayChip(int dayOffset) {
  final date = _demoDayAt(dayOffset, '09:00');
  const weekdays = <String>['一', '二', '三', '四', '五', '六', '日'];
  final weekdayLabel = weekdays[date.weekday - 1];
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$month/$day 周$weekdayLabel';
}

String _formatDateTime(DateTime dateTime) {
  final month = dateTime.month.toString().padLeft(2, '0');
  final day = dateTime.day.toString().padLeft(2, '0');
  return '${dateTime.year}-$month-$day ${_formatClock(dateTime)}';
}

String _formatClock(DateTime dateTime) {
  final hour = dateTime.hour.toString().padLeft(2, '0');
  final minute = dateTime.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}
