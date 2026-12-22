/**
 * Dashboard 数据组合逻辑，聚合图表配置、统计加载与数据导出。
 *
 * 这是 Dashboard 页面的核心 composable，职责包括：
 * 1. 聚合 useChartOptions（图表配置）和 useDashboardLoaders（数据拉取）
 * 2. 维护统计卡片、隐私预算、情绪共鸣等业务状态
 * 3. 提供湖面天气模型（情绪温度 → 天气隐喻的映射）
 * 4. 数据导出（JSON 格式，自动脱敏只保留展示字段）
 * 5. 全量刷新（Promise.allSettled 并行拉取，单个失败不阻塞其他）
 *
 * 返回值直接解构给 Dashboard.vue 使用，子组件通过 props 接收。
 */
import { ref, reactive, computed } from 'vue'
import { ElMessage } from 'element-plus'
import dayjs from 'dayjs'
import type { TrendingTopic, TrendingContentItem } from '@/types'
import { useChartOptions } from './useChartOptions'
import { useDashboardLoaders } from './useDashboardLoaders'

export function useDashboardData() {
  /** 基础状态。 */
  const loading = ref(false)
  const lastUpdateTime = ref(dayjs().format('HH:mm:ss'))
  const chartRange = ref(7)
  const moodTrendRange = ref(7)
  const trendingTopics = ref<TrendingTopic[]>([])
  const aiTrendingContent = ref<TrendingContentItem[]>([])
  const loaderIssues = reactive<Record<string, string>>({})

  const formatNumber = (num: number) =>
    num >= 10000 ? (num / 10000).toFixed(1) + '万' : num.toLocaleString()

  /** 统计卡片基础数据。 */
  const stats = reactive({
    totalUsers: 0,
    todayStones: 0,
    onlineCount: 0,
    pendingReports: 0,
  })
  /** 隐私预算与查询统计。 */
  const privacyStats = reactive({
    queryCount: 0,
    epsilonUsed: 0,
    epsilonTotal: 1.0,
    protectedUsers: 0,
  })
  const privacyBudgetPercent = computed(() => {
    if (privacyStats.epsilonTotal <= 0) return 0
    return Math.min((privacyStats.epsilonUsed / privacyStats.epsilonTotal) * 100, 100)
  })
  /** 情绪共鸣统计。 */
  const resonanceStats = reactive({
    todayMatches: 0,
    avgScore: 0,
    topMood: '',
    successRate: 0,
  })

  /** 图表配置。 */
  const charts = useChartOptions()

  const dashboardWarnings = computed(() =>
    Object.entries(loaderIssues).map(([key, message]) => ({ key, message })),
  )

  const temperature = ref<number | null>(null)
  /** 远程加载器集合。 */
  const loaders = useDashboardLoaders({
    stats,
    chartRange,
    moodTrendRange,
    trendingTopics,
    aiTrendingContent,
    privacyStats,
    resonanceStats,
    loaderIssues,
    temperature,
    ...charts,
  })

  const loadDashboardData = () =>
    Promise.allSettled([
      loaders.loadStats(),
      loaders.loadGrowthData(),
      loaders.loadTrendingTopics(),
      loaders.loadEmotionPulse(),
      loaders.loadAITrendingContent(),
      loaders.loadMoodDistribution(),
      loaders.loadMoodTrend(),
      loaders.loadActiveTimeStats(),
      loaders.loadPrivacyStats(),
      loaders.loadResonanceStats(),
    ])

  let refreshInFlight: Promise<void> | null = null
  let refreshQueued = false

  /**
   * 导出大屏数据为 JSON 文件，只保留展示用的业务字段。
   */
  const exportData = () => {
    if (
      loading.value ||
      loaderIssues.stats ||
      loaderIssues.trendingTopics ||
      loaderIssues.moodDistribution
    ) {
      ElMessage.warning('数据不完整，请刷新后再导出')
      return
    }
    // 清洗统计数据，只保留展示用的业务字段
    const cleanedStats = {
      totalUsers: stats.totalUsers,
      todayStones: stats.todayStones,
      onlineCount: stats.onlineCount,
      pendingReports: stats.pendingReports,
    }

    // 清洗话题数据，只保留关键词和热度
    const cleanedTopics = (trendingTopics.value || []).map(
      (t: { keyword?: string; count?: number }) => ({
        keyword: t.keyword ?? '',
        count: t.count ?? 0,
      }),
    )

    // 清洗情绪分布数据，只保留名称和数值
    const rawMoodData = charts.moodDistributionOption.value.series[0].data || []
    const cleanedMoodDistribution = rawMoodData.map((d: { name?: string; value?: number }) => ({
      name: d.name ?? '',
      value: d.value ?? 0,
    }))

    const data = {
      exportTime: dayjs().format('YYYY-MM-DD HH:mm:ss'),
      stats: cleanedStats,
      trendingTopics: cleanedTopics,
      moodDistribution: cleanedMoodDistribution,
    }
    const blob = new Blob([JSON.stringify(data, null, 2)], { type: 'application/json' })
    const url = URL.createObjectURL(blob)
    const a = document.createElement('a')
    a.href = url
    a.download = `dashboard_${dayjs().format('YYYYMMDD_HHmmss')}.json`
    a.click()
    URL.revokeObjectURL(url)
    ElMessage.success('数据导出成功')
  }

  /** 并行刷新大屏全部数据。 */
  const runDashboardRefresh = async () => {
    loading.value = true
    try {
      await loadDashboardData()
      lastUpdateTime.value = dayjs().format('HH:mm:ss')
    } finally {
      loading.value = false
    }
  }

  const refreshData = async () => {
    if (refreshInFlight) {
      refreshQueued = true
      return refreshInFlight
    }

    refreshInFlight = (async () => {
      do {
        refreshQueued = false
        await runDashboardRefresh()
      } while (refreshQueued)
    })().finally(() => {
      refreshInFlight = null
    })

    return refreshInFlight
  }

  return {
    // 状态
    loading,
    lastUpdateTime,
    chartRange,
    moodTrendRange,
    trendingTopics,
    aiTrendingContent,
    loaderIssues,
    dashboardWarnings,
    formatNumber,
    stats,
    privacyStats,
    privacyBudgetPercent,
    resonanceStats,
    temperature,
    // 图表
    ...charts,
    // 加载
    ...loaders,
    exportData,
    refreshData,
  }
}
