import { ref, reactive, computed, onMounted, onUnmounted } from 'vue'
import { pickString, pickNumber, pickRecord } from '@/utils/adminPayload'
import { ElMessage } from 'element-plus'
import api from '@/api'
import dayjs from 'dayjs'
import { getErrorMessage } from '@/utils/errorHelper'
import { normalizePayloadRecord } from '@/utils/collectionPayload'

export function useEdgeAIData() {
  const loading = ref(false)
  const lastUpdateTime = ref('')

  type EdgeLoaderKey = 'status' | 'metrics' | 'emotion' | 'privacy' | 'config'

  const edgeLoaderLabels: Record<EdgeLoaderKey, string> = {
    status: '引擎状态',
    metrics: '性能指标',
    emotion: '情绪脉搏',
    privacy: '隐私预算',
    config: '引擎配置',
  }

  const edgeLoaders = reactive<Record<EdgeLoaderKey, { loaded: boolean; error: string }>>({
    status: { loaded: false, error: '' },
    metrics: { loaded: false, error: '' },
    emotion: { loaded: false, error: '' },
    privacy: { loaded: false, error: '' },
    config: { loaded: false, error: '' },
  })

  function markLoaderSuccess(key: EdgeLoaderKey) {
    edgeLoaders[key].loaded = true
    edgeLoaders[key].error = ''
  }

  function markLoaderFailure(key: EdgeLoaderKey, error: unknown, fallbackMessage: string) {
    edgeLoaders[key].error = getErrorMessage(error, fallbackMessage)
  }

  const edgeIssues = computed(() =>
    (Object.entries(edgeLoaderLabels) as Array<[EdgeLoaderKey, string]>).flatMap(([key, label]) => {
      const state = edgeLoaders[key]
      if (!state.error) return []
      return [
        {
          key,
          stale: state.loaded,
          summary: state.loaded ? `${label}刷新失败，当前显示上次成功结果。` : `${label}加载失败。`,
          detail: state.error,
        },
      ]
    }),
  )

  const engineStatus = reactive({
    enabled: false,

    inferenceCount: 0,
    cacheHitRate: 0,
    avgLatency: 0,
    throughput: 0,
    activeNodes: 0,
  })

  const emotionPulse = reactive({
    trend: 'stable',
    history: [] as number[],
    timestamps: [] as string[],
  })

  const federated = reactive({ currentRound: 0, aggregating: false })
  const privacy = reactive({
    epsilonTotal: 10,
    epsilonPercent: 0,
    epsilonRemaining: 10,
    noiseLevel: 'medium',
    queriesRemaining: 0,
  })

  const edgeNodes = ref<Array<Record<string, unknown>>>([])

  async function loadStatus() {
    try {
      const { data } = await api.getEdgeAIStatus()
      const s = normalizePayloadRecord(data)
      Object.assign(engineStatus, {
        enabled: s.enabled ?? s.status === 'running',
        inferenceCount: s.inferenceCount ?? s.inference_count ?? 0,
        cacheHitRate: s.cacheHitRate ?? s.cache_hit_rate ?? 0,
        avgLatency: s.avgLatency ?? s.avg_latency ?? 0,
        throughput: s.throughput ?? 0,
        activeNodes: s.activeNodes ?? s.active_nodes ?? 0,
      })
      markLoaderSuccess('status')
      return true
    } catch (error) {
      markLoaderFailure('status', error, '加载引擎状态失败')
      return false
    }
  }

  async function loadMetrics() {
    try {
      const m = normalizePayloadRecord((await api.getEdgeAIMetrics()).data)
      federated.currentRound =
        pickNumber(pickRecord(m, ['federated']), ['currentRound', 'current_round']) ?? 0
      if (m.avgLatency != null || m.avg_latency != null)
        engineStatus.avgLatency = Number(m.avgLatency ?? m.avg_latency) || 0
      if (m.cacheHitRate != null || m.cache_hit_rate != null)
        engineStatus.cacheHitRate = Number(m.cacheHitRate ?? m.cache_hit_rate) || 0
      if (m.throughput != null) engineStatus.throughput = Number(m.throughput) || 0
      if (m.inferenceCount != null || m.inference_count != null)
        engineStatus.inferenceCount = Number(m.inferenceCount ?? m.inference_count) || 0
      edgeNodes.value = Array.isArray(m.nodes) ? m.nodes : []
      markLoaderSuccess('metrics')
      return true
    } catch (error) {
      markLoaderFailure('metrics', error, '加载性能指标失败')
      return false
    }
  }

  async function loadEmotionPulse() {
    try {
      const { data } = await api.getEmotionPulse()
      const ep = normalizePayloadRecord(data)
      emotionPulse.trend = pickString(ep, ['dominant_mood', 'dominantMood', 'trend']) ?? 'stable'

      if (Array.isArray(ep.history)) {
        const history = ep.history as Array<Record<string, unknown> | number | string>
        emotionPulse.history = history.map((item) => {
          if (typeof item === 'object' && item !== null) {
            const entry = item as Record<string, unknown>
            return Number(entry.value ?? item) || 0
          }
          return Number(item) || 0
        })
        emotionPulse.timestamps = history.map((item) => {
          if (typeof item === 'object' && item !== null) {
            const entry = item as Record<string, unknown>
            return String(entry.time ?? entry.timestamp ?? '')
          }
          return ''
        })
      } else if (ep.mood_distribution && typeof ep.mood_distribution === 'object') {
        const values = Object.values(ep.mood_distribution).map((value) => Number(value) || 0)
        const sum = values.reduce((acc, curr) => acc + curr, 0)
        emotionPulse.history = sum > 0 ? values.map((value) => Math.round((value / sum) * 100)) : []
        emotionPulse.timestamps = Object.keys(ep.mood_distribution)
      } else {
        emotionPulse.history = []
        emotionPulse.timestamps = []
      }
      markLoaderSuccess('emotion')
      return true
    } catch (error) {
      markLoaderFailure('emotion', error, '加载情绪脉搏失败')
      return false
    }
  }

  async function loadPrivacyBudget() {
    try {
      const { data } = await api.getPrivacyBudget()
      const p = normalizePayloadRecord(data)
      const epsilonTotal = Number(p.epsilonTotal ?? p.epsilon_total ?? p.total_budget ?? 10) || 10
      const epsilonUsed = Number(p.epsilonUsed ?? p.epsilon_used ?? p.consumed ?? 0) || 0
      const epsilonPercentRaw = p.epsilonPercent ?? p.epsilon_percent ?? p.utilization_percent
      const epsilonPercent =
        epsilonPercentRaw != null
          ? Number(epsilonPercentRaw) || 0
          : Math.min(100, Math.max(0, (epsilonUsed / epsilonTotal) * 100))

      Object.assign(privacy, {
        epsilonTotal,
        epsilonPercent: Number(epsilonPercent.toFixed(2)),
        epsilonRemaining: Number((epsilonTotal - epsilonUsed).toFixed(2)),

        noiseLevel: p.noiseLevel ?? p.noise_level ?? 'medium',
        queriesRemaining: p.queriesRemaining ?? p.queries_remaining ?? p.query_count ?? 0,
      })

      markLoaderSuccess('privacy')
      return true
    } catch (error) {
      markLoaderFailure('privacy', error, '加载隐私预算失败')
      return false
    }
  }

  async function loadConfig(options: { notify?: boolean } = {}) {
    try {
      const { data } = await api.getEdgeAIConfig()
      const payload = normalizePayloadRecord(data)
      if (!pickRecord(payload, ['config'])) throw new Error('缺少引擎配置')
      markLoaderSuccess('config')
      if (options.notify) {
        ElMessage.success('配置已同步')
      }
      return true
    } catch (error) {
      markLoaderFailure('config', error, '加载引擎配置失败')
      if (options.notify) {
        ElMessage.error(getErrorMessage(error, '加载引擎配置失败'))
      }
      return false
    }
  }

  async function triggerAggregation() {
    if (federated.aggregating) return
    federated.aggregating = true
    try {
      await api.triggerFederatedAggregation({ round: federated.currentRound + 1 })
      const refreshed = await loadMetrics()
      if (!refreshed) {
        ElMessage.warning('聚合已触发，但联邦状态刷新失败，页面显示为旧数据')
        return
      }
      ElMessage.success('已触发聚合')
    } catch (error) {
      ElMessage.error(getErrorMessage(error, '触发聚合失败'))
    } finally {
      federated.aggregating = false
    }
  }

  async function refreshAll() {
    if (loading.value) return
    loading.value = true
    try {
      const results = await Promise.all([
        loadStatus(),
        loadMetrics(),
        loadEmotionPulse(),
        loadPrivacyBudget(),
        loadConfig(),
      ])
      if (results.every(Boolean)) {
        lastUpdateTime.value = dayjs().format('HH:mm:ss')
      }
    } finally {
      loading.value = false
    }
  }

  let timer: ReturnType<typeof setInterval>
  onMounted(() => {
    refreshAll()
    timer = setInterval(() => {
      if (loading.value || document.hidden) return
      loadEmotionPulse()
      loadMetrics()
    }, 30000)
  })
  onUnmounted(() => clearInterval(timer))

  return {
    loading,
    lastUpdateTime,
    edgeLoaders,
    edgeIssues,
    engineStatus,
    emotionPulse,
    federated,
    privacy,
    edgeNodes,
    refreshAll,
    loadConfig,
    triggerAggregation,
  }
}
