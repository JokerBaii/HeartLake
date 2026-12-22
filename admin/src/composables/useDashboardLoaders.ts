/**
 * Dashboard 数据拉取函数集合，统一处理接口兼容与异常状态。
 *
 * 每个 loader 负责一个 API 端点，内部做了两层兼容：
 * 1. 响应结构兼容 -- 同时支持 { data: { data: ... } } 和 { data: ... } 两种后端格式
 * 2. 字段名兼容 -- 同时支持 snake_case 和 camelCase（后端迭代过程中两种都出现过）
 *
 * 异常策略：单个 loader 失败不影响其他数据加载，但必须留下显式失败状态，
 * 页面继续展示最近一次成功数据，同时提示哪些模块已经过期。
 */
import { sharedRequest } from '@/utils/sharedRequest'
import { pickNumber as readNumber, pickString } from '@/utils/adminPayload'
import { ElMessage } from 'element-plus'
import type { Ref } from 'vue'
import api, { isRequestCanceled } from '@/api'
import type {
  GrowthDataItem,
  MoodDistributionItem,
  MoodTrendItem,
  ActiveTimeItem,
  TrendingTopic,
  TrendingContentItem,
  PrivacyStats,
  ResonanceStats,
} from '@/types'
import { moodNames, moodGradients } from './useChartOptions'
import { normalizeCollectionResponse, normalizePayloadRecord } from '@/utils/collectionPayload'

/** Dashboard 核心统计数据（前端 camelCase 版本） */
interface DashboardStats {
  totalUsers: number
  todayStones: number
  onlineCount: number
  pendingReports: number
}

/** ECharts 图表最小结构，仅保留 loader 会访问的字段，避免引入完整 ECharts 类型 */
interface ChartOptionWithAxisAndSeries {
  xAxis: { data: string[] }
  series: Array<{
    data: (number | string)[]
    markPoint?: { data: Array<Record<string, unknown>> }
    markLine?: { data: Array<Record<string, unknown>> }
  }>
}

/** 仅含 series 的图表（如活跃时段柱状图，x 轴固定不变） */
interface SeriesOnlyChartOption {
  series: Array<{ data: (number | string)[] }>
}

/** 饼图 option 最小结构 */
interface PieChartOption {
  series: Array<{ data: Array<{ name: string; value: number; itemStyle: unknown }> }>
}

/**
 * useDashboardLoaders 的依赖注入接口。
 * 所有字段均由 useDashboardData 创建后传入，loader 直接修改这些响应式引用。
 */
interface LoaderDeps {
  stats: DashboardStats
  chartRange: Ref<number>
  moodTrendRange: Ref<number>
  trendingTopics: Ref<TrendingTopic[]>
  aiTrendingContent: Ref<TrendingContentItem[]>
  loaderIssues: Record<string, string>
  privacyStats: PrivacyStats
  resonanceStats: ResonanceStats
  userGrowthOption: Ref<ChartOptionWithAxisAndSeries>
  moodDistributionOption: Ref<PieChartOption>
  moodTrendOption: Ref<ChartOptionWithAxisAndSeries>
  activeTimeOption: Ref<SeriesOnlyChartOption>
  temperature: Ref<number | null>
}

export function useDashboardLoaders({
  stats,
  chartRange,
  moodTrendRange,
  trendingTopics,
  aiTrendingContent,
  loaderIssues,
  privacyStats,
  resonanceStats,
  userGrowthOption,
  moodDistributionOption,
  moodTrendOption,
  activeTimeOption,
  temperature,
}: LoaderDeps) {
  const normalizeDashboardCollection = <T>(payload: unknown, semanticKeys: readonly string[]) =>
    normalizeCollectionResponse<T>(payload, semanticKeys).items
  const moodTrendRequests = new Map<number, Promise<MoodTrendItem[]>>()

  const clearLoaderIssue = (key: string) => {
    delete loaderIssues[key]
  }

  const requireDashboardApi = <T>(fn: T | undefined, name: string): T => {
    if (fn == null) {
      throw new Error(`缺少 ${name} 接口`)
    }
    return fn
  }

  const resolveErrorMessage = (error: unknown, fallback: string) => {
    if (error instanceof Error && error.message.trim()) {
      return error.message.trim()
    }
    return fallback
  }

  const pickNumber = (record: Record<string, unknown> | null, keys: string[], fallback: number) =>
    readNumber(record, keys) ?? fallback

  const normalizeMoodBucket = (value: unknown) => {
    const raw = String(value || '').trim()
    const lowered = raw.toLowerCase()
    if (!lowered) return '其他'
    if (
      ['开心', '高兴', '期待', 'hopeful', 'grateful', 'happy', 'joy', 'joyful', 'positive'].some(
        (key) => lowered.includes(key),
      )
    ) {
      return '开心'
    }
    if (
      ['平静', '平稳', '中性', 'neutral', 'calm', 'peaceful', 'stable'].some((key) =>
        lowered.includes(key),
      )
    ) {
      return '平静'
    }
    if (
      ['难过', '低落', '孤独', 'sad', 'lonely', 'down', 'depressed', 'negative'].some((key) =>
        lowered.includes(key),
      )
    ) {
      return '难过'
    }
    if (
      ['焦虑', '紧张', '担心', 'anxious', 'anxiety', 'worried', 'stress', 'stressed'].some((key) =>
        lowered.includes(key),
      )
    ) {
      return '焦虑'
    }
    return moodNames.includes(raw) ? raw : '其他'
  }

  const markLoaderIssue = (key: string, message: string, notify = false) => {
    loaderIssues[key] = message
    if (notify) {
      ElMessage.error(message)
    }
  }

  const fetchMoodTrendList = async (days: number) => {
    const cached = moodTrendRequests.get(days)
    if (cached) return cached

    const getMoodTrend = requireDashboardApi(api.getMoodTrend, '情绪趋势')
    const request = Promise.resolve(getMoodTrend(String(days)))
      .then((res) => normalizeDashboardCollection<MoodTrendItem>(res.data, ['trends']))
      .finally(() => {
        moodTrendRequests.delete(days)
      })

    moodTrendRequests.set(days, request)
    return request
  }

  const fetchEmotionPulseRecord = sharedRequest(async () =>
    normalizePayloadRecord((await api.getEmotionPulse()).data),
  )

  /** 读取核心统计信息。 */
  const loadStats = async () => {
    try {
      const [dashResult, realtimeResult] = await Promise.allSettled([
        api.getDashboardStats(),
        api.getRealtimeStats(),
      ])

      const dashboardData =
        dashResult.status === 'fulfilled' ? normalizePayloadRecord(dashResult.value.data) : null
      const realtimeData =
        realtimeResult.status === 'fulfilled'
          ? normalizePayloadRecord(realtimeResult.value.data)
          : null

      const dashboardCanceled =
        dashResult.status === 'rejected' && isRequestCanceled(dashResult.reason)
      const realtimeCanceled =
        realtimeResult.status === 'rejected' && isRequestCanceled(realtimeResult.reason)

      if (!dashboardData && !realtimeData) {
        if (dashboardCanceled || realtimeCanceled) {
          clearLoaderIssue('stats')
          return
        }
        throw new Error('统计接口全部请求失败')
      }

      if (realtimeData || dashboardData) {
        stats.totalUsers = pickNumber(
          realtimeData,
          ['total_users', 'totalUsers'],
          pickNumber(dashboardData, ['total_users', 'totalUsers'], stats.totalUsers),
        )
        stats.todayStones = pickNumber(
          dashboardData,
          ['today_stones', 'todayStones'],
          pickNumber(realtimeData, ['today_stones', 'todayStones'], stats.todayStones),
        )
        stats.onlineCount = pickNumber(
          realtimeData,
          ['online_users', 'online_count', 'onlineUsers', 'onlineCount'],
          pickNumber(
            dashboardData,
            ['online_users', 'online_count', 'onlineUsers', 'onlineCount'],
            stats.onlineCount,
          ),
        )
        stats.pendingReports = pickNumber(
          dashboardData,
          ['pending_reports', 'pendingReports'],
          pickNumber(realtimeData, ['pending_reports', 'pendingReports'], stats.pendingReports),
        )
      }

      const hasRealFailure =
        (dashResult.status === 'rejected' && !dashboardCanceled) ||
        (realtimeResult.status === 'rejected' && !realtimeCanceled)

      if (hasRealFailure) {
        markLoaderIssue('stats', '核心统计部分加载失败，当前展示的是最近一次成功结果', true)
        return
      }
      clearLoaderIssue('stats')
    } catch (e: unknown) {
      if (isRequestCanceled(e)) return
      markLoaderIssue('stats', `核心统计加载失败: ${resolveErrorMessage(e, '请稍后重试')}`, true)
    }
  }

  /** 读取用户增长曲线。 */
  const loadGrowthData = async () => {
    try {
      const res = await api.getUserGrowthStats(String(chartRange.value))
      const list = normalizeDashboardCollection<GrowthDataItem>(res.data, ['stats'])
      if (list.length) {
        const counts = list.map((item: GrowthDataItem) => item.count)
        const dates = list.map((item: GrowthDataItem) => item.date)
        const peakValue = Math.max(...counts)
        const peakIndex = counts.indexOf(peakValue)
        const peakDate = dates[peakIndex]
        userGrowthOption.value.xAxis.data = dates
        userGrowthOption.value.series[0].data = counts
        userGrowthOption.value.series[0].markPoint = {
          data: peakDate ? [{ coord: [peakDate, peakValue], value: peakValue }] : [],
        }
        userGrowthOption.value.series[0].markLine = {
          data: peakDate ? [{ xAxis: peakDate }] : [],
        }
      } else {
        userGrowthOption.value.xAxis.data = []
        userGrowthOption.value.series[0].data = []
        userGrowthOption.value.series[0].markPoint = { data: [] }
        userGrowthOption.value.series[0].markLine = { data: [] }
      }
      clearLoaderIssue('growth')
    } catch (e: unknown) {
      if (isRequestCanceled(e)) return
      markLoaderIssue('growth', `增长曲线加载失败: ${resolveErrorMessage(e, '请稍后重试')}`, true)
    }
  }

  /** 读取情绪分布。 */
  const loadMoodDistribution = async () => {
    try {
      const res = await api.getMoodDistribution()
      const list = normalizeDashboardCollection<MoodDistributionItem>(res.data, ['moods'])
      const bucketCounts = new Map(moodNames.map((name) => [name, 0]))
      list.forEach((item: MoodDistributionItem) => {
        const bucket = normalizeMoodBucket(item.mood_type || item.mood)
        bucketCounts.set(bucket, (bucketCounts.get(bucket) || 0) + Number(item.count || 0))
      })
      moodDistributionOption.value.series[0].data = moodNames.map((name, i) => ({
        name,
        value: bucketCounts.get(name) || 0,
        itemStyle: {
          color: {
            type: 'linear',
            x: 0,
            y: 0,
            x2: 1,
            y2: 1,
            colorStops: [
              { offset: 0, color: moodGradients[i % moodGradients.length].start },
              { offset: 1, color: moodGradients[i % moodGradients.length].end },
            ],
          },
        },
      }))
      clearLoaderIssue('moodDistribution')
    } catch (e: unknown) {
      if (isRequestCanceled(e)) return
      markLoaderIssue(
        'moodDistribution',
        `情绪分布加载失败: ${resolveErrorMessage(e, '请稍后重试')}`,
        true,
      )
    }
  }

  /** 读取情绪趋势。 */
  const loadMoodTrend = async () => {
    try {
      const trendList = await fetchMoodTrendList(moodTrendRange.value)
      if (trendList.length) {
        const dates = [...new Set(trendList.map((item) => item.date))].sort()
        moodTrendOption.value.xAxis.data = dates
        moodNames.forEach((name, i) => {
          moodTrendOption.value.series[i].data = dates.map((date) =>
            trendList
              .filter(
                (item) =>
                  item.date === date && normalizeMoodBucket(item.mood_type || item.mood) === name,
              )
              .reduce((sum, item) => sum + Number(item.count || 0), 0),
          )
        })
      } else {
        moodTrendOption.value.xAxis.data = []
        moodNames.forEach((_, i) => {
          moodTrendOption.value.series[i].data = []
        })
      }
      clearLoaderIssue('moodTrend')
    } catch (e: unknown) {
      if (isRequestCanceled(e)) return
      markLoaderIssue('moodTrend', `情绪趋势加载失败: ${resolveErrorMessage(e, '请稍后重试')}`)
    }
  }

  /** 读取热门话题。 */
  const loadTrendingTopics = async () => {
    try {
      const getTrendingTopics = requireDashboardApi(api.getTrendingTopics, '热门话题')
      const res = await getTrendingTopics()
      const sourceList = normalizeDashboardCollection<
        TrendingTopic & { topic?: string; keyword?: string }
      >(res.data, ['topics'])
      trendingTopics.value = sourceList
        .slice(0, 10)
        .map((item: TrendingTopic & { topic?: string; keyword?: string }) => ({
          ...item,
          keyword: item.keyword || item.topic || '',
        }))
      clearLoaderIssue('trendingTopics')
    } catch (e: unknown) {
      if (isRequestCanceled(e)) return
      markLoaderIssue('trendingTopics', `热门话题加载失败: ${resolveErrorMessage(e, '请稍后重试')}`)
    }
  }

  /** 读取活跃时段。 */
  const loadActiveTimeStats = async () => {
    try {
      const getActiveTimeStats = requireDashboardApi(api.getActiveTimeStats, '活跃时段')
      const res = await getActiveTimeStats()
      const list = normalizeDashboardCollection<ActiveTimeItem>(res.data, ['hours'])
      activeTimeOption.value.series[0].data = list.map((item: ActiveTimeItem) => item.count)
      clearLoaderIssue('activeTime')
    } catch (e: unknown) {
      if (isRequestCanceled(e)) return
      markLoaderIssue(
        'activeTime',
        `活跃时段加载失败: ${resolveErrorMessage(e, '请稍后重试')}`,
        true,
      )
    }
  }

  /** 读取隐私预算状态。 */
  const loadPrivacyStats = async () => {
    try {
      const res = await api.getPrivacyBudget()
      const d = normalizePayloadRecord(res.data)
      privacyStats.queryCount = readNumber(d, ['query_count']) ?? 0
      privacyStats.epsilonUsed = readNumber(d, ['epsilon_used', 'epsilonUsed', 'consumed']) ?? 0
      privacyStats.epsilonTotal =
        readNumber(d, ['epsilon_total', 'epsilonTotal', 'total_budget']) ?? 1.0
      privacyStats.protectedUsers = readNumber(d, ['protected_users', 'protectedUsers']) ?? 0
      clearLoaderIssue('privacyStats')
    } catch (e: unknown) {
      if (isRequestCanceled(e)) return
      markLoaderIssue('privacyStats', `隐私预算加载失败: ${resolveErrorMessage(e, '请稍后重试')}`)
    }
  }

  /** 读取共鸣统计。 */
  const loadResonanceStats = async () => {
    try {
      const d = await fetchEmotionPulseRecord()
      resonanceStats.todayMatches = readNumber(d, ['today_matches', 'sample_count']) ?? 0
      resonanceStats.avgScore = readNumber(d, ['avg_score', 'avgScore']) ?? 0
      resonanceStats.topMood = pickString(d, ['top_mood', 'dominant_mood']) ?? ''
      resonanceStats.successRate = readNumber(d, ['top_mood_share_percent', 'success_rate']) ?? 0
      clearLoaderIssue('resonanceStats')
    } catch (e: unknown) {
      if (isRequestCanceled(e)) return
      markLoaderIssue('resonanceStats', `共鸣统计加载失败: ${resolveErrorMessage(e, '请稍后重试')}`)
    }
  }

  /** 读取情绪温度。 */
  const loadEmotionPulse = async () => {
    try {
      const d = await fetchEmotionPulseRecord()
      const score = readNumber(d, ['normalized_score'])
      temperature.value = readNumber(d, ['temperature']) ?? (score == null ? null : score * 100)
      clearLoaderIssue('emotionPulse')
    } catch (e: unknown) {
      if (isRequestCanceled(e)) return
      markLoaderIssue('emotionPulse', `情绪温度加载失败: ${resolveErrorMessage(e, '请稍后重试')}`)
    }
  }

  /** 读取热门内容清单。 */
  const loadAITrendingContent = async () => {
    try {
      type TrendingStonePayload = {
        stone_id?: string
        content?: string
        mood_type?: string
        ripple_count?: number
        boat_count?: number
      }

      const getTrendingContent = requireDashboardApi(api.getTrendingContent, '高级热门内容')
      const res = await getTrendingContent({ limit: 6 })
      const list = normalizeDashboardCollection<TrendingStonePayload>(res.data, ['trending_stones'])

      const maxScore = Math.max(
        1,
        ...list.map((item: { ripple_count?: number }) => Number(item.ripple_count ?? 0)),
      )

      aiTrendingContent.value = list.slice(0, 6).map((item: TrendingStonePayload) => {
        if (!item.stone_id || typeof item.content !== 'string')
          throw new Error('热门内容缺少 ID 或正文')
        const score = Number(item.ripple_count ?? 0)
        return {
          id: item.stone_id,
          content: item.content,
          mood: item.mood_type,
          score: maxScore > 0 ? score / maxScore : 0,
        }
      })
      clearLoaderIssue('aiTrendingContent')
    } catch (e: unknown) {
      if (isRequestCanceled(e)) return
      markLoaderIssue(
        'aiTrendingContent',
        `高级热门内容加载失败: ${resolveErrorMessage(e, '请稍后重试')}`,
      )
    }
  }

  return {
    loadStats,
    loadGrowthData,
    loadMoodDistribution,
    loadMoodTrend,
    loadTrendingTopics,
    loadActiveTimeStats,
    loadPrivacyStats,
    loadResonanceStats,
    loadEmotionPulse,
    loadAITrendingContent,
  }
}
