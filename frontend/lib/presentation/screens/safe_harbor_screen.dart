// 安全港湾页面
//
// 心理支持与自助资源入口，采用「澄澈湖蓝 + Liquid Glass + 无卡片开放水面」设计语言。

import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/datasources/psych_support_service.dart';
import '../../data/datasources/social_payload_normalizer.dart';
import '../../di/service_locator.dart';
import '../../utils/app_error.dart';
import '../../utils/app_theme.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';

/// 安全港湾页面
///
/// 为处于心理困境的用户提供即时支持资源：
/// - 心理援助热线（一键拨打）
/// - 自助放松练习（呼吸训练、正念引导）
/// - 暖心支持资源与匿名访问保护
class SafeHarborScreen extends StatefulWidget {
  const SafeHarborScreen({super.key});

  @override
  State<SafeHarborScreen> createState() => _SafeHarborScreenState();
}

class _SafeHarborScreenState extends State<SafeHarborScreen>
    with SingleTickerProviderStateMixin {
  final _service = sl<PsychSupportService>();
  late AnimationController _animController;
  late Animation<double> _fadeAnim;

  bool _loading = true;
  String? _error;

  String _promptText = '';
  List<Map<String, dynamic>> _hotlines = [];
  List<Map<String, dynamic>> _tools = [];
  List<Map<String, dynamic>> _resources = [];

  final Set<int> _expandedTools = {};

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      duration: const Duration(milliseconds: 520),
      vsync: this,
    );
    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
    );
    _loadAll();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _recordAccess(
    String resourceId, {
    bool notifyOnFailure = true,
  }) async {
    try {
      final result = await _service.recordAccess(resourceId: resourceId);
      if (result['success'] == true) {
        return;
      }
      throw StateError(result['message']?.toString() ?? '记录安全港湾访问失败');
    } catch (error, stackTrace) {
      reportAppError(
        error,
        stackTrace,
        'SafeHarborScreen._recordAccess($resourceId)',
      );
      if (notifyOnFailure && mounted) {
        _showMessage('访问记录同步失败，请稍后重试');
      }
    }
  }

  void _recordAccessLater(
    String resourceId, {
    bool notifyOnFailure = true,
  }) {
    unawaited(() async {
      await _recordAccess(resourceId, notifyOnFailure: notifyOnFailure);
    }());
  }

  List<Map<String, dynamic>> _extractSupportItems(
    Map<String, dynamic> payload, {
    required String primaryKey,
  }) {
    return extractNormalizedList(
      payload,
      itemNormalizer: (item) => Map<String, dynamic>.from(item),
      listKeys: [primaryKey],
    );
  }

  String _promptFromPayload(dynamic payload) {
    if (payload is! Map) {
      return '你不是一个人，这里永远是你的安全港湾';
    }
    final text = payload['text'] ?? payload['message'] ?? payload['title'];
    return text?.toString().trim().isNotEmpty == true
        ? text.toString().trim()
        : '你不是一个人，这里永远是你的安全港湾';
  }

  String _toolStyleKey(String name) {
    if (name.contains('深呼吸')) return '深呼吸';
    if (name.contains('五感着陆')) return '五感着陆';
    if (name.contains('情绪日记')) return '情绪日记';
    if (name.contains('正念')) return '正念冥想';
    if (name.contains('身体扫描')) return '身体扫描';
    if (name.contains('安全空间')) return '安全空间';
    return name;
  }

  /// 并行加载所有支持资源，完成后记录匿名访问并播放淡入动画
  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final results = await Future.wait([
        _service.getPrompt(),
        _service.getHotlines(),
        _service.getTools(),
        _service.getResources(),
      ]);

      _recordAccessLater('page_view', notifyOnFailure: false);

      if (mounted) {
        final promptSuccess =
            results[0]['success'] == true && results[0]['data'] != null;
        final hotlinesSuccess =
            results[1]['success'] == true && results[1]['data'] != null;
        final toolsSuccess =
            results[2]['success'] == true && results[2]['data'] != null;
        final resourcesSuccess =
            results[3]['success'] == true && results[3]['data'] != null;
        final failures = <String>[
          if (!promptSuccess) results[0]['message']?.toString() ?? '关怀提示加载失败',
          if (!hotlinesSuccess) results[1]['message']?.toString() ?? '心理热线加载失败',
          if (!toolsSuccess) results[2]['message']?.toString() ?? '自助工具加载失败',
          if (!resourcesSuccess)
            results[3]['message']?.toString() ?? '支持资源加载失败',
        ];
        final promptPayload = promptSuccess && results[0]['data'] is Map
            ? Map<String, dynamic>.from(
                (results[0]['data'] as Map).cast<String, dynamic>(),
              )
            : results[0];
        final hotlines = hotlinesSuccess
            ? _extractSupportItems(
                results[1],
                primaryKey: 'hotlines',
              )
            : _hotlines;
        final tools = toolsSuccess
            ? _extractSupportItems(
                results[2],
                primaryKey: 'tools',
              )
            : _tools;
        final resources = resourcesSuccess
            ? _extractSupportItems(
                results[3],
                primaryKey: 'resources',
              )
            : _resources;
        final nextPrompt = promptSuccess
            ? _promptFromPayload(promptPayload)
            : (_promptText.isNotEmpty ? _promptText : '你不是一个人，这里永远是你的安全港湾');
        final hadVisibleData = _promptText.isNotEmpty ||
            _hotlines.isNotEmpty ||
            _tools.isNotEmpty ||
            _resources.isNotEmpty;
        setState(() {
          _promptText = nextPrompt;
          _hotlines = hotlines;
          _tools = tools;
          _resources = resources;
          _loading = false;
          _error =
              failures.length == 4 && !hadVisibleData ? '加载失败，请下拉刷新重试' : null;
        });
        _animController.forward(from: 0);
        if (failures.isNotEmpty) {
          _showMessage(failures.join('；'));
        }
      }
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'SafeHarborScreen._loadAll');
      if (mounted) {
        setState(() {
          _loading = false;
          _error = _promptText.isEmpty &&
                  _hotlines.isEmpty &&
                  _tools.isEmpty &&
                  _resources.isEmpty
              ? '加载失败，请下拉刷新重试'
              : null;
        });
        _showMessage('安全港湾加载失败，请稍后重试');
      }
    }
  }

  /// 确认后拨打心理热线，通过 url_launcher 调起系统拨号
  Future<void> _callHotline(String phone, String name) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            Icon(Icons.phone_in_talk_rounded, color: accent, size: 22),
            const SizedBox(width: 10),
            const Text('拨打心理热线'),
          ],
        ),
        content: Text('即将拨打 $name\n号码：$phone'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('拨打'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      _recordAccessLater(
        'hotline_${phone.replaceAll(RegExp(r'\D'), '')}',
      );
      final uri = Uri(scheme: 'tel', path: phone);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('无法拨打 $phone')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final topInset =
        MediaQuery.of(context).padding.top + kLakeTopDockHeight + 12;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: Colors.transparent,
      appBar: LakeTopDock(
        title: '安全港湾',
        showBack: true,
        actions: [
          LakeDockActionButton(
            icon: Icons.refresh_rounded,
            tooltip: '刷新支持资源',
            onPressed: _loadAll,
          ),
        ],
      ),
      body: Stack(
        children: [
          const Positioned.fill(child: WaterBackground(showHorizon: false)),
          if (_loading)
            Center(
              child: CircularProgressIndicator(color: accent, strokeWidth: 2.4),
            )
          else if (_error != null)
            _buildErrorView(context)
          else
            FadeTransition(
              opacity: _fadeAnim,
              child: RefreshIndicator(
                onRefresh: _loadAll,
                color: accent,
                displacement: topInset + 16,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    topInset + 6,
                    20,
                    bottomInset + 32,
                  ),
                  children: [
                    _buildPromptHeader(context, isDark),
                    const SizedBox(height: 22),
                    _buildWaterHairline(isDark),
                    const SizedBox(height: 22),
                    _buildHotlinesSection(context, isDark),
                    const SizedBox(height: 24),
                    _buildWaterHairline(isDark),
                    const SizedBox(height: 22),
                    _buildToolsSection(context, isDark),
                    if (_resources.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      _buildWaterHairline(isDark),
                      const SizedBox(height: 22),
                      _buildResourcesSection(context, isDark),
                    ],
                    const SizedBox(height: 26),
                    _buildWaterHairline(isDark),
                    const SizedBox(height: 16),
                    _buildPrivacyNote(context),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildErrorView(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 46,
              color: subtitleColor.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 12),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: titleColor, fontSize: 15),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _loadAll,
              style: FilledButton.styleFrom(
                backgroundColor: accent,
                foregroundColor:
                    isDark ? const Color(0xFF0A192F) : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }

  /// 开放水面关怀导语（无重卡片）
  Widget _buildPromptHeader(BuildContext context, bool isDark) {
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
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
                children: [
                  Icon(Icons.shield_outlined, size: 14, color: accent),
                  const SizedBox(width: 6),
                  Text(
                    '即时支持 · 匿名守护',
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
        ),
        const SizedBox(height: 14),
        Text(
          _promptText,
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w700,
            height: 1.48,
            letterSpacing: 0.2,
            color: titleColor,
          ),
        ),
      ],
    );
  }

  /// 心理热线区（开放水面列表行）
  Widget _buildHotlinesSection(BuildContext context, bool isDark) {
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle(
          context,
          '心理援助热线',
          Icons.phone_in_talk_rounded,
          isDark,
        ),
        const SizedBox(height: 10),
        if (_hotlines.isEmpty)
          _buildEmptyHint(context, '暂无热线信息')
        else
          ...List<Widget>.generate(_hotlines.length, (int index) {
            final h = _hotlines[index];
            final name = h['name']?.toString() ?? '热线';
            final phone = h['phone']?.toString() ?? '';
            final desc = h['description']?.toString() ?? '';

            return Column(
              children: [
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: phone.isNotEmpty
                        ? () => _callHotline(phone, name)
                        : null,
                    borderRadius: BorderRadius.circular(18),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: accent.withValues(
                                alpha: isDark ? 0.16 : 0.11,
                              ),
                              border: Border.all(
                                color: accent.withValues(
                                  alpha: isDark ? 0.28 : 0.20,
                                ),
                              ),
                            ),
                            child: Icon(
                              Icons.phone_in_talk_rounded,
                              color: accent,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w600,
                                    color: titleColor,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  desc.isNotEmpty ? '$phone · $desc' : phone,
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.4,
                                    color: subtitleColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (phone.isNotEmpty) ...[
                            const SizedBox(width: 10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: BackdropFilter(
                                filter:
                                    ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                                child: Container(
                                  height: 36,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF16253D)
                                            .withValues(alpha: 0.56)
                                        : Colors.white.withValues(alpha: 0.52),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: isDark
                                          ? const Color(0xFFBFDBFE)
                                              .withValues(alpha: 0.18)
                                          : Colors.white
                                              .withValues(alpha: 0.78),
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    '拨打',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: accent,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                if (index < _hotlines.length - 1) _buildWaterHairline(isDark),
              ],
            );
          }),
      ],
    );
  }

  /// 自助练习区（展开后显示轻盈毛玻璃引导）
  Widget _buildToolsSection(BuildContext context, bool isDark) {
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    final toolIcons = <String, IconData>{
      '深呼吸': Icons.air_rounded,
      '五感着陆': Icons.self_improvement_rounded,
      '情绪日记': Icons.edit_note_rounded,
      '正念冥想': Icons.spa_outlined,
      '身体扫描': Icons.accessibility_new_rounded,
      '安全空间': Icons.shield_outlined,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle(context, '自助放松练习', Icons.spa_outlined, isDark),
        const SizedBox(height: 10),
        if (_tools.isEmpty)
          _buildEmptyHint(context, '暂无自助练习')
        else
          ...List<Widget>.generate(_tools.length, (int i) {
            final tool = _tools[i];
            final name = tool['name']?.toString() ?? '练习';
            final styleKey = _toolStyleKey(name);
            final desc = tool['description']?.toString() ?? '';
            final guide = (tool['guide'] ?? tool['content'] ?? '').toString();
            final toolId = tool['id']?.toString().trim().isNotEmpty == true
                ? tool['id'].toString().trim()
                : 'tool_${i + 1}';
            final isExpanded = _expandedTools.contains(i);
            final icon = toolIcons[styleKey] ?? Icons.water_drop_outlined;

            return Column(
              children: [
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: guide.isNotEmpty
                        ? () {
                            setState(() {
                              if (isExpanded) {
                                _expandedTools.remove(i);
                              } else {
                                _expandedTools.add(i);
                              }
                            });
                            _recordAccessLater(toolId);
                          }
                        : null,
                    borderRadius: BorderRadius.circular(18),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 14,
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: accent.withValues(
                                    alpha: isDark ? 0.16 : 0.11,
                                  ),
                                  border: Border.all(
                                    color: accent.withValues(
                                      alpha: isDark ? 0.28 : 0.20,
                                    ),
                                  ),
                                ),
                                child: Icon(icon, color: accent, size: 20),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      style: TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w600,
                                        color: titleColor,
                                      ),
                                    ),
                                    if (desc.isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        desc,
                                        style: TextStyle(
                                          fontSize: 13,
                                          height: 1.45,
                                          color: subtitleColor,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              if (guide.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                SizedBox(
                                  width: 36,
                                  height: 36,
                                  child: Icon(
                                    isExpanded
                                        ? Icons.keyboard_arrow_up_rounded
                                        : Icons.keyboard_arrow_down_rounded,
                                    color: subtitleColor,
                                    size: 22,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          AnimatedCrossFade(
                            firstChild: const SizedBox.shrink(),
                            secondChild: Padding(
                              padding: const EdgeInsets.only(top: 14),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(
                                    sigmaX: 16,
                                    sigmaY: 16,
                                  ),
                                  child: Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? const Color(0xFF16253D)
                                              .withValues(alpha: 0.56)
                                          : Colors.white
                                              .withValues(alpha: 0.45),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: isDark
                                            ? const Color(0xFFBFDBFE)
                                                .withValues(alpha: 0.14)
                                            : Colors.white
                                                .withValues(alpha: 0.72),
                                        width: 0.9,
                                      ),
                                    ),
                                    child: Text(
                                      guide,
                                      style: TextStyle(
                                        fontSize: 14,
                                        height: 1.65,
                                        color: titleColor,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            crossFadeState: isExpanded
                                ? CrossFadeState.showSecond
                                : CrossFadeState.showFirst,
                            duration: const Duration(milliseconds: 240),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (i < _tools.length - 1) _buildWaterHairline(isDark),
              ],
            );
          }),
      ],
    );
  }

  /// 暖心资源区（开放水面行）
  Widget _buildResourcesSection(BuildContext context, bool isDark) {
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle(
          context,
          '阅读与支持',
          Icons.auto_stories_outlined,
          isDark,
        ),
        const SizedBox(height: 10),
        ...List<Widget>.generate(_resources.length, (int index) {
          final r = _resources[index];
          final title = (r['title'] ?? r['name'] ?? '资源').toString();
          final desc = (r['description'] ?? '').toString();
          final url = (r['url'] ?? '').toString();
          final resourceId = r['id']?.toString().trim().isNotEmpty == true
              ? r['id'].toString().trim()
              : 'resource_${title.hashCode.abs()}';

          return Column(
            children: [
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: url.isNotEmpty
                      ? () async {
                          _recordAccessLater(resourceId);
                          final uri = Uri.tryParse(url);
                          if (uri != null && await canLaunchUrl(uri)) {
                            await launchUrl(
                              uri,
                              mode: LaunchMode.externalApplication,
                            );
                          }
                        }
                      : null,
                  borderRadius: BorderRadius.circular(18),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: accent.withValues(
                              alpha: isDark ? 0.16 : 0.11,
                            ),
                            border: Border.all(
                              color: accent.withValues(
                                alpha: isDark ? 0.28 : 0.20,
                              ),
                            ),
                          ),
                          child: Icon(
                            Icons.article_outlined,
                            color: accent,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w600,
                                  color: titleColor,
                                ),
                              ),
                              if (desc.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  desc,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.45,
                                    color: subtitleColor,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (url.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Icon(
                            Icons.open_in_new_rounded,
                            size: 18,
                            color: subtitleColor,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              if (index < _resources.length - 1) _buildWaterHairline(isDark),
            ],
          );
        }),
      ],
    );
  }

  Widget _buildPrivacyNote(BuildContext context) {
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    return Row(
      children: [
        Icon(
          Icons.lock_outline_rounded,
          size: 15,
          color: subtitleColor.withValues(alpha: 0.8),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '访问记录完全匿名，不关联个人身份',
            style: TextStyle(
              fontSize: 12.5,
              color: subtitleColor.withValues(alpha: 0.85),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSectionTitle(
    BuildContext context,
    String title,
    IconData icon,
    bool isDark,
  ) {
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);

    return Row(
      children: [
        Icon(icon, size: 19, color: accent),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w700,
            color: titleColor,
            letterSpacing: 0.3,
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyHint(BuildContext context, String text) {
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 14,
          color: subtitleColor,
        ),
      ),
    );
  }

  Widget _buildWaterHairline(bool isDark) {
    return Container(
      height: 0.8,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.transparent,
            (isDark ? const Color(0xFFBFDBFE) : AppTheme.primaryColor)
                .withValues(alpha: isDark ? 0.16 : 0.13),
            Colors.transparent,
          ],
        ),
      ),
    );
  }
}
