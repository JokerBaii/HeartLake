import 'package:flutter/material.dart';
import '../../utils/app_error.dart';
import '../../data/datasources/recommendation_service.dart';
import '../../data/datasources/ai_recommendation_service.dart';
import '../../di/service_locator.dart';
import '../../domain/entities/stone.dart';
import '../providers/theme_provider.dart';
import '../widgets/stone_card/stone_card.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';
import '../widgets/deep_dive_layer.dart';
import '../../utils/app_theme.dart';
import 'personalized_screen.dart';
import 'stone_detail_screen.dart';

/// 共鸣发现页面
///
/// 三个 Tab 组成的内容发现入口：
/// - 热门：按热度排序的石头列表，使用 [DeepDiveSpace] 深潜式布局
/// - 找心声：关键词搜索石头（语义搜索仅管理端可用，前端返回空）
/// - 湖神陪伴：个性化推荐与高级共鸣推荐分区展示，失败按分区显式暴露
///
/// 切换 Tab 时自动加载对应数据，支持下拉刷新。
/// 点击推荐石头会上报 click 交互事件，用于推荐引擎在线学习。
class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen>
    with SingleTickerProviderStateMixin {
  final RecommendationService _service = sl<RecommendationService>();
  final AIRecommendationService _aiService = sl<AIRecommendationService>();
  final TextEditingController _searchController = TextEditingController();
  late TabController _tabController;

  List<Stone> _stones = [];
  List<Stone> _keywordResults = [];
  List<Stone> _semanticResults = [];
  List<Stone> _personalizedAIStones = [];
  List<Stone> _advancedAIStones = [];
  bool _trendingLoading = false;
  bool _searchLoading = false;
  bool _aiLoading = false;
  bool _hasSearched = false;
  String? _trendingErrorMessage;
  String? _personalizedAIErrorMessage;
  String? _advancedAIErrorMessage;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(_onTabChanged);
    _loadTrending();
  }

  /// Tab 切换回调，热门和湖神陪伴 Tab 自动加载数据
  void _onTabChanged() {
    if (_tabController.indexIsChanging) return;
    if (_tabController.index == 0) {
      _loadTrending();
    } else if (_tabController.index == 2) {
      _loadAIRecommendations();
    }
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _resolveErrorMessage(Object error, String fallback) {
    final message = error.toString().trim();
    if (message.isEmpty) return fallback;
    if (message.startsWith('Bad state: ')) {
      return message.substring('Bad state: '.length).trim();
    }
    if (message.startsWith('Exception: ')) {
      return message.substring('Exception: '.length).trim();
    }
    return message;
  }

  Future<_AIRecommendationLoadResult> _loadAIBranch(
    Future<List<Map<String, dynamic>>> Function() request,
    String context,
    String fallbackMessage,
  ) async {
    try {
      final payload = await request();
      return _AIRecommendationLoadResult.success(
        payload.map((item) => Stone.fromJson(item)).toList(),
      );
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, context);
      return _AIRecommendationLoadResult.failure(
        _resolveErrorMessage(error, fallbackMessage),
      );
    }
  }

  /// 加载热门石头列表
  Future<void> _loadTrending({bool showFeedback = false}) async {
    final hadData = _stones.isNotEmpty;
    if (!hadData && mounted) {
      setState(() => _trendingLoading = true);
    }
    try {
      final items = await _service.getTrending();
      if (mounted) {
        setState(() {
          _stones = items.map((e) => Stone.fromJson(e)).toList();
          _trendingErrorMessage = null;
        });
      }
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'DiscoverScreen._loadTrending');
      final message = _resolveErrorMessage(error, '加载热门内容失败，请稍后再试');
      if (mounted) {
        setState(() => _trendingErrorMessage = message);
        if (showFeedback || !hadData) {
          _showMessage(message);
        }
      }
    } finally {
      if (mounted) setState(() => _trendingLoading = false);
    }
  }

  /// 执行心声查找（深层语义匹配端点当前仅在管理端使用）
  Future<void> _searchStones(String query) async {
    if (query.isEmpty) return;
    if (mounted) {
      setState(() => _searchLoading = true);
    }
    try {
      final results = await _service.search(query);

      if (mounted) {
        setState(() {
          _keywordResults = results.map((e) => Stone.fromJson(e)).toList();
          // 向量搜索为admin端点(/api/admin/edge-ai/vector-search)，前端返回空
          _semanticResults = [];
          _hasSearched = true;
        });
      }
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'DiscoverScreen._searchStones');
      final message = _resolveErrorMessage(error, '暂时没接住你的心声，请稍后再试');
      if (mounted) {
        _showMessage(message);
      }
    } finally {
      if (mounted) setState(() => _searchLoading = false);
    }
  }

  /// 加载湖神个性化推荐
  Future<void> _loadAIRecommendations({bool showFeedback = false}) async {
    final hadVisibleData =
        _personalizedAIStones.isNotEmpty || _advancedAIStones.isNotEmpty;
    if (!hadVisibleData && mounted) {
      setState(() => _aiLoading = true);
    }

    final results = await Future.wait<_AIRecommendationLoadResult>([
      _loadAIBranch(
        () => _aiService.getPersonalizedRecommendations(limit: 10),
        'DiscoverScreen._loadAIRecommendations.personalized',
        '加载个性化推荐失败',
      ),
      _loadAIBranch(
        () => _aiService.getAdvancedRecommendations(limit: 10),
        'DiscoverScreen._loadAIRecommendations.advanced',
        '加载高级共鸣推荐失败',
      ),
    ]);

    if (!mounted) return;

    final personalized = results[0];
    final advanced = results[1];

    setState(() {
      _personalizedAIStones = personalized.items ?? _personalizedAIStones;
      _advancedAIStones = advanced.items ?? _advancedAIStones;
      _personalizedAIErrorMessage = personalized.errorMessage;
      _advancedAIErrorMessage = advanced.errorMessage;
      _aiLoading = false;
    });

    if (!showFeedback) return;

    final failureCount =
        results.where((item) => item.errorMessage != null).length;
    if (failureCount == 2) {
      _showMessage('湖神陪伴内容刷新失败，请稍后再试');
      return;
    }
    if (failureCount == 1) {
      _showMessage('部分湖神陪伴内容加载失败');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: Colors.transparent,
      appBar: LakeTopDock(
        title: '共鸣',
        actions: [
          LakeDockActionButton(
            icon: Icons.auto_awesome_rounded,
            iconColor: colorScheme.primary,
            tooltip: '贴心内容',
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const PersonalizedScreen())),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(54),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
            child: Container(
              height: 42,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF0D1B30).withValues(alpha: 0.70)
                    : const Color(0xFFFAFBFD).withValues(alpha: 0.76),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFFA8CCF0).withValues(alpha: 0.16)
                      : Colors.white.withValues(alpha: 0.58),
                  width: 0.9,
                ),
              ),
              child: TabBar(
                controller: _tabController,
                dividerColor: Colors.transparent,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: isDark
                      ? AppTheme.primaryLightColor
                      : AppTheme.primaryColor,
                  borderRadius: BorderRadius.circular(13),
                ),
                labelColor: isDark ? const Color(0xFF0A1525) : Colors.white,
                unselectedLabelColor: subtitleColor,
                labelStyle: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                ),
                tabs: const [
                  Tab(text: '热门'),
                  Tab(text: '找心声'),
                  Tab(text: '湖神陪伴'),
                ],
              ),
            ),
          ),
        ),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const WaterBackground(
            showHorizon: true,
            horizonRatio: 0.18,
            scene: LakeBackdropStyle.zhuying,
          ),
          SafeArea(
            child: TabBarView(
              controller: _tabController,
              children: [
                RefreshIndicator(
                  onRefresh: () => _loadTrending(showFeedback: true),
                  color: colorScheme.primary,
                  child: _buildStoneList(
                    _stones,
                    isLoading: _trendingLoading,
                    errorMessage: _trendingErrorMessage,
                  ),
                ),
                _buildSearchTab(),
                RefreshIndicator(
                  onRefresh: () => _loadAIRecommendations(showFeedback: true),
                  color: colorScheme.primary,
                  child: _buildAITab(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
          child: Container(
            height: 46,
            padding: const EdgeInsets.only(left: 16, right: 6),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF0D1B30).withValues(alpha: 0.70)
                  : const Color(0xFFFAFBFD).withValues(alpha: 0.76),
              borderRadius: BorderRadius.circular(23),
              border: Border.all(
                color: isDark
                    ? const Color(0xFFA8CCF0).withValues(alpha: 0.16)
                    : Colors.white.withValues(alpha: 0.58),
                width: 0.9,
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.search_rounded, size: 19, color: subtitleColor),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: _searchStones,
                    style: TextStyle(fontSize: 14.5, color: titleColor),
                    decoration: InputDecoration(
                      hintText: '写下你想找的心声…',
                      hintStyle: TextStyle(
                        fontSize: 14,
                        color: subtitleColor.withValues(alpha: 0.72),
                      ),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => _searchStones(_searchController.text),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    foregroundColor: colorScheme.primary,
                  ),
                  child: const Text(
                    '寻觅',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: _searchLoading
              ? _buildLoadingIndicator()
              : _hasSearched
                  ? _buildSearchResults()
                  : _buildStoneList(
                      _stones,
                      isLoading: _trendingLoading,
                      errorMessage: _trendingErrorMessage,
                    ),
        ),
      ],
    );
  }

  /// 构建搜索结果区域，区分文字相近和心意相近两个分组
  Widget _buildSearchResults() {
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    if (_keywordResults.isEmpty && _semanticResults.isEmpty) {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 28),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          decoration: BoxDecoration(
            color: AppTheme.adaptiveCardColor(context, opacity: 0.68),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppTheme.adaptiveBorderColor(context)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.search_off_rounded, size: 48, color: subtitleColor),
              const SizedBox(height: 12),
              Text(
                '还没找到相近的心声',
                style: TextStyle(
                  color: titleColor,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '换个关键词试试',
                style: TextStyle(color: subtitleColor, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      physics:
          const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      children: [
        if (_keywordResults.isNotEmpty) ...[
          _buildResultSectionHeader(
            '文字相近',
            Icons.text_fields,
            '${_keywordResults.length}条',
          ),
          ..._keywordResults.map(
            (s) => Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: StoneCard(stone: s),
            ),
          ),
        ],
        if (_semanticResults.isNotEmpty) ...[
          const SizedBox(height: 8),
          _buildResultSectionHeader(
            '心意相近',
            Icons.psychology,
            '${_semanticResults.length}条',
          ),
          ..._semanticResults.map(
            (s) => Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: StoneCard(stone: s),
            ),
          ),
        ],
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildResultSectionHeader(
      String title, IconData icon, String subtitle) {
    final colorScheme = Theme.of(context).colorScheme;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: colorScheme.primary),
          ),
          const SizedBox(width: 9),
          Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: titleColor,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 12,
              color: subtitleColor,
            ),
          ),
        ],
      ),
    );
  }

  /// 湖神推荐Tab
  Widget _buildAITab() {
    final warningMessages = [
      _personalizedAIErrorMessage,
      _advancedAIErrorMessage,
    ].whereType<String>().toList();
    final hasVisibleResults =
        _personalizedAIStones.isNotEmpty || _advancedAIStones.isNotEmpty;
    if (_aiLoading) return _buildLoadingIndicator();
    if (!hasVisibleResults) {
      if (warningMessages.isNotEmpty) {
        return _buildAIHardFailureState(warningMessages);
      }
      return _buildAIEmptyState();
    }

    return ListView(
      physics:
          const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      children: [
        _buildResultSectionHeader(
          '湖神为你准备',
          Icons.auto_awesome,
          '${_personalizedAIStones.length + _advancedAIStones.length}条',
        ),
        if (warningMessages.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 12),
            child: _buildWarningCard(warningMessages.join('；')),
          ),
        _buildAISection(
          title: '为你推荐',
          subtitle: '${_personalizedAIStones.length}条',
          stones: _personalizedAIStones,
          errorMessage: _personalizedAIErrorMessage,
        ),
        _buildAISection(
          title: '深度共鸣',
          subtitle: '${_advancedAIStones.length}条',
          stones: _advancedAIStones,
          errorMessage: _advancedAIErrorMessage,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 28),
          child: OutlinedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PersonalizedScreen()),
            ),
            icon: const Icon(Icons.arrow_forward_rounded, size: 16),
            label: const Text('查看更多贴心内容'),
          ),
        ),
      ],
    );
  }

  Widget _buildAISection({
    required String title,
    required String subtitle,
    required List<Stone> stones,
    required String? errorMessage,
  }) {
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildResultSectionHeader(title, Icons.water_drop_outlined, subtitle),
        if (errorMessage != null)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 12),
            child: _buildWarningCard(errorMessage),
          ),
        if (stones.isEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 4, right: 4, top: 4, bottom: 20),
            child: Text(
              errorMessage == null ? '此刻湖面暂无新的共鸣' : '暂时未能刷新，下拉试试看',
              style: TextStyle(color: subtitleColor, fontSize: 13),
            ),
          )
        else
          ...stones.map(
            (stone) => Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: GestureDetector(
                onTap: () {
                  _aiService.trackInteraction(
                      stoneId: stone.stoneId, interactionType: 'click');
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => StoneDetailScreen(stone: stone)),
                  );
                },
                child: StoneCard(stone: stone),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildAIHardFailureState(List<String> warningMessages) {
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final colorScheme = Theme.of(context).colorScheme;
    return ListView(
      physics:
          const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      children: [
        const SizedBox(height: 96),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppTheme.adaptiveCardColor(context, opacity: 0.68),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppTheme.adaptiveBorderColor(context)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.auto_awesome_outlined,
                      size: 48, color: colorScheme.primary),
                  const SizedBox(height: 14),
                  Text(
                    '湖神陪伴加载失败',
                    style: TextStyle(
                      color: titleColor,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildWarningCard(warningMessages.join('；')),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => _loadAIRecommendations(showFeedback: true),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('重试加载'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAIEmptyState() {
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final colorScheme = Theme.of(context).colorScheme;
    return ListView(
      physics:
          const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      children: [
        const SizedBox(height: 96),
        Center(
          child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 24),
          padding: const EdgeInsets.all(26),
          decoration: AppTheme.adaptiveCardDecoration(context, radius: 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.auto_awesome_outlined,
                    size: 48, color: colorScheme.primary),
                const SizedBox(height: 14),
                Text(
                  '暂时还没有更贴合你的内容',
                  style: TextStyle(
                    color: titleColor,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '投石互动后为你推荐',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: subtitleColor, fontSize: 13),
                ),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const PersonalizedScreen()),
                  ),
                  icon: const Icon(Icons.explore_outlined, size: 18),
                  label: const Text('看看为你准备的内容'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLoadingIndicator() {
    final colorScheme = Theme.of(context).colorScheme;
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 22),
        decoration: BoxDecoration(
          color: AppTheme.adaptiveCardColor(context, opacity: 0.68),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppTheme.adaptiveBorderColor(context)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.6,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              '加载中…',
              style: TextStyle(color: subtitleColor, fontSize: 13.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWarningCard(String message) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.warningColor.withValues(alpha: isDark ? 0.16 : 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppTheme.warningColor.withValues(alpha: 0.34),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded,
              size: 18, color: AppTheme.warningColor),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: AppTheme.adaptiveTitleColor(context),
                fontSize: 13,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStoneList(
    List<Stone> stones, {
    required bool isLoading,
    String? errorMessage,
  }) {
    if (isLoading) return _buildLoadingIndicator();
    if (stones.isEmpty) {
      final titleColor = AppTheme.adaptiveTitleColor(context);
      final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics()),
        children: [
          const SizedBox(height: 96),
          Center(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 24),
              padding: const EdgeInsets.all(26),
              decoration: AppTheme.adaptiveCardDecoration(context, radius: 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.explore_off_outlined,
                      size: 48, color: subtitleColor),
                  const SizedBox(height: 14),
                  Text(
                    errorMessage ?? '暂无热门内容',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: titleColor,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (errorMessage == null) ...[
                    const SizedBox(height: 6),
                    Text(
                      '去搜一搜或看看湖神陪伴',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: subtitleColor, fontSize: 13),
                    ),
                  ],
                  if (errorMessage != null) ...[
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: () => _loadTrending(showFeedback: true),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('重新加载'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      );
    }
    return DeepDiveSpace(
      stones: stones,
      itemBuilder: (stone, layer) => StoneCard(stone: stone),
    );
  }
}

class _AIRecommendationLoadResult {
  final List<Stone>? items;
  final String? errorMessage;

  const _AIRecommendationLoadResult._({
    this.items,
    this.errorMessage,
  });

  factory _AIRecommendationLoadResult.success(List<Stone> items) {
    return _AIRecommendationLoadResult._(items: items);
  }

  factory _AIRecommendationLoadResult.failure(String message) {
    return _AIRecommendationLoadResult._(errorMessage: message);
  }
}
