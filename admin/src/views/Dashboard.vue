<template>
  <div class="overview">
    <div class="actions">
      <span>{{ loading ? '更新中…' : lastUpdateTime + ' 更新' }}</span>
      <el-button :icon="Refresh" :loading="loading" @click="refreshData">刷新</el-button>
      <el-button :icon="Download" :disabled="loading" @click="exportData">导出</el-button>
    </div>
    <el-alert
      v-for="issue in dashboardWarnings"
      :key="issue.key"
      type="warning"
      :title="issue.message"
      :closable="false"
    />
    <div class="metrics">
      <component
        :is="card.path && canManage ? 'router-link' : 'div'"
        v-for="card in cards"
        :key="card.name"
        :to="card.path"
        class="metric"
      >
        <el-icon :style="{ color: card.color }"><component :is="card.icon" /></el-icon>
        <div>
          {{ card.name }}<strong>{{ loaderIssues.stats ? '—' : formatNumber(card.value) }}</strong>
        </div>
        <el-icon v-if="card.path && canManage" class="arrow"><ArrowRight /></el-icon>
      </component>
    </div>
    <div class="charts">
      <section>
        <h2>
          新增用户<el-select
            v-model="chartRange"
            aria-label="新增用户统计天数"
            @change="loadGrowthData"
            ><el-option v-for="n in ranges" :key="n" :value="n" :label="'近 ' + n + ' 天'"
          /></el-select>
        </h2>
        <v-chart v-if="userGrowthOption.xAxis.data.length" :option="userGrowthOption" autoresize />
        <p v-else>{{ loading ? '加载中…' : '暂无数据' }}</p>
      </section>
      <section>
        <h2>情绪分布</h2>
        <v-chart
          v-if="moodDistributionOption.series[0].data.some((item) => Number(item.value) > 0)"
          :option="moodDistributionOption"
          autoresize
        />
        <p v-else>{{ loading ? '加载中…' : '暂无数据' }}</p>
      </section>
      <section>
        <h2>
          情绪趋势<el-select
            v-model="moodTrendRange"
            aria-label="情绪趋势统计天数"
            @change="loadMoodTrend"
            ><el-option v-for="n in ranges" :key="n" :value="n" :label="'近 ' + n + ' 天'"
          /></el-select>
        </h2>
        <v-chart v-if="moodTrendOption.xAxis.data.length" :option="moodTrendOption" autoresize />
        <p v-else>{{ loading ? '加载中…' : '暂无数据' }}</p>
      </section>
      <section>
        <h2>活跃时段</h2>
        <v-chart
          v-if="activeTimeOption.series[0].data.length"
          :option="activeTimeOption"
          autoresize
        />
        <p v-else>{{ loading ? '加载中…' : '暂无数据' }}</p>
      </section>
    </div>
    <details>
      <summary>更多社区数据</summary>
      <div class="extra">
        <span>共鸣匹配 {{ resonanceStats.todayMatches }}</span
        ><span>隐私预算已用 {{ privacyBudgetPercent.toFixed(1) }}%</span
        ><span>情绪温度 {{ temperature?.toFixed(1) ?? '—' }}</span>
      </div>
      <div class="extra">
        <el-tag v-for="topic in trendingTopics" :key="topic.keyword"
          >{{ topic.keyword }} · {{ topic.count }}</el-tag
        >
      </div>
      <ol>
        <li v-for="item in aiTrendingContent.slice(0, 5)" :key="item.id">{{ item.content }}</li>
      </ol>
    </details>
  </div>
</template>
<script setup lang="ts">
import { computed, onMounted, onUnmounted } from 'vue'
import VChart from 'vue-echarts'
import {
  ArrowRight,
  Download,
  Refresh,
  User,
  ChatDotRound,
  Monitor,
  Tickets,
} from '@element-plus/icons-vue'
import { useDashboardData } from '@/composables/useDashboardData'
import websocket from '@/services/websocket'
import { useAppStore } from '@/stores'
import { hasRequiredRole } from '@/router'
const store = useAppStore()
const canManage = computed(() => hasRequiredRole(store.userInfo?.role, 'admin'))
const ranges = [7, 14, 30]
const {
  loading,
  lastUpdateTime,
  chartRange,
  moodTrendRange,
  trendingTopics,
  aiTrendingContent,
  dashboardWarnings,
  loaderIssues,
  formatNumber,
  stats,
  privacyBudgetPercent,
  resonanceStats,
  temperature,
  moodDistributionOption,
  userGrowthOption,
  moodTrendOption,
  activeTimeOption,
  loadGrowthData,
  loadMoodTrend,
  loadStats,
  loadEmotionPulse,
  exportData,
  refreshData,
} = useDashboardData()
const cards = computed(() => [
  { name: '用户总数', value: stats.totalUsers, path: '/users', icon: User, color: '#ffffff' },
  { name: '当前在线', value: stats.onlineCount, icon: Monitor, color: '#0b9481' },
  {
    name: '今日投石',
    value: stats.todayStones,
    path: '/content',
    icon: ChatDotRound,
    color: '#8054ce',
  },
  {
    name: '待处理举报',
    value: stats.pendingReports,
    path: '/reports',
    icon: Tickets,
    color: '#c6670c',
  },
])
const events = [
  'stats_update',
  'new_stone',
  'stone_deleted',
  'ripple_update',
  'ripple_deleted',
  'boat_update',
  'boat_deleted',
  'new_report',
  'new_moderation',
]
let pending: ReturnType<typeof setTimeout> | undefined
let polling: ReturnType<typeof setInterval>
function schedule() {
  if (document.hidden || pending) return
  pending = setTimeout(() => {
    pending = undefined
    void refreshData()
  }, 350)
}
function poll() {
  if (!document.hidden) {
    void loadStats()
    void loadEmotionPulse()
  }
}
onMounted(() => {
  void refreshData()
  polling = setInterval(poll, 30000)
  events.forEach((event) => websocket.on(event, schedule))
  document.addEventListener('visibilitychange', schedule)
})
onUnmounted(() => {
  clearInterval(polling)
  clearTimeout(pending)
  events.forEach((event) => websocket.off(event, schedule))
  document.removeEventListener('visibilitychange', schedule)
})
</script>
<style scoped lang="scss">
.overview,
.metrics,
.charts {
  display: grid;
  gap: 18px;
  min-width: 0;
  grid-template-columns: minmax(0, 1fr);
}
.actions,
.metric,
h2,
.extra {
  display: flex;
  align-items: center;
}
.actions span {
  margin-right: auto;
  font-size: 13px;
  color: var(--hl-ink-soft);
}
.metrics {
  grid-template-columns: repeat(4, minmax(0, 1fr));
}
.metric,
section,
details {
  padding: 22px;
  border-radius: 16px;
  border: 1px solid var(--hl-line);
  background: var(--hl-panel);
  box-shadow: var(--hl-shadow-soft);
  min-width: 0;
}
.metric {
  gap: 14px;
  font-size: 14px;
  color: var(--hl-ink-soft);
  text-decoration: none;
}
a.metric:hover {
  border-color: var(--hl-accent);
}
.metric > .el-icon:first-child {
  font-size: 22px;
  width: 46px;
  height: 46px;
  background: color-mix(in srgb, currentColor 10%, transparent);
  border-radius: 13px;
  flex: none;
}

.metric:first-child {
  position: relative;
  overflow: hidden;
  background: linear-gradient(118deg, #075d62, #11968c);
  color: #d6fffa;
  border-color: transparent;
}
.metric:first-child strong {
  color: #fff;
}
.metric:first-child::after {
  content: '';
  position: absolute;
  width: 190px;
  height: 125px;
  right: -105px;
  bottom: -92px;
  transform: rotate(-26deg);
  border-radius: 50%;
  box-shadow:
    0 0 0 1px #adf5ef50,
    0 0 0 12px #adf5ef16,
    0 0 0 13px #adf5ef44,
    0 0 0 26px #adf5ef15,
    0 0 0 27px #adf5ef38,
    0 0 0 43px #adf5ef10,
    0 0 0 44px #adf5ef28;
}
.arrow {
  margin-left: auto;
}
strong {
  display: block;
  color: var(--hl-ink);
  font-size: 28px;
  line-height: 1.2;
  margin-top: 6px;
  font-variant-numeric: tabular-nums;
}
.charts {
  grid-template-columns: minmax(0, 1.6fr) minmax(0, 1fr);
}
h2 {
  margin: 0 0 12px;
  font-size: 16px;
  height: 32px;
  justify-content: space-between;
}
.el-select {
  width: 110px;
}
.echarts,
p {
  height: 235px;
}
p {
  display: grid;
  place-items: center;
  color: var(--hl-ink-soft);
  margin: 0;
}
summary {
  cursor: pointer;
  font-size: 14px;
}
.extra {
  gap: 14px;
  flex-wrap: wrap;
  margin-top: 18px;
}
li {
  overflow-wrap: anywhere;
  margin: 8px 0;
}
@media (max-width: 1160px) {
  .metrics {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
}
@media (max-width: 760px) {
  .charts {
    grid-template-columns: minmax(0, 1fr);
  }
  .overview,
  .charts,
  .metrics {
    gap: 12px;
  }
  .metric,
  section {
    padding: 14px;
  }
  .metric {
    font-size: 13px;
    gap: 8px;
  }
  .metric > .el-icon:first-child {
    width: 30px;
    height: 30px;
    font-size: 17px;
  }
  .arrow {
    display: none;
  }
  strong {
    font-size: 22px;
  }
}
</style>
