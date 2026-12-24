<template>
  <div class="overview">
    <div class="actions">
      <div class="status-meta">
        <span class="pulse-badge">
          <i />
          {{ loading ? '数据同步中…' : '工作台运行正常' }}
        </span>
        <span class="update-time">{{
          lastUpdateTime ? `上次更新 ${lastUpdateTime}` : '等待首次同步'
        }}</span>
      </div>
      <div class="action-buttons">
        <el-button :icon="Refresh" :loading="loading" @click="refreshData">刷新数据</el-button>
        <el-button :icon="Download" :disabled="loading" @click="exportData">导出报告</el-button>
      </div>
    </div>

    <el-alert
      v-for="issue in dashboardWarnings"
      :key="issue.key"
      type="warning"
      :title="issue.message"
      :closable="false"
      show-icon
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
        <div class="metric-body">
          <span class="metric-label">{{ card.name }}</span>
          <strong>{{ loaderIssues.stats ? '—' : formatNumber(card.value) }}</strong>
        </div>
        <el-icon v-if="card.path && canManage" class="arrow"><ArrowRight /></el-icon>
      </component>
    </div>

    <div class="charts">
      <section class="panel-card">
        <h2>
          <span>新增用户</span>
          <el-select
            v-model="chartRange"
            size="small"
            aria-label="新增用户统计天数"
            @change="loadGrowthData"
          >
            <el-option v-for="n in ranges" :key="n" :value="n" :label="'近 ' + n + ' 天'" />
          </el-select>
        </h2>
        <v-chart v-if="userGrowthOption.xAxis.data.length" :option="userGrowthOption" autoresize />
        <p v-else>{{ loading ? '加载中…' : '暂无数据' }}</p>
      </section>

      <section class="panel-card">
        <h2><span>情绪分布</span></h2>
        <v-chart
          v-if="moodDistributionOption.series[0].data.some((item) => Number(item.value) > 0)"
          :option="moodDistributionOption"
          autoresize
        />
        <p v-else>{{ loading ? '加载中…' : '暂无数据' }}</p>
      </section>

      <section class="panel-card">
        <h2>
          <span>情绪趋势</span>
          <el-select
            v-model="moodTrendRange"
            size="small"
            aria-label="情绪趋势统计天数"
            @change="loadMoodTrend"
          >
            <el-option v-for="n in ranges" :key="n" :value="n" :label="'近 ' + n + ' 天'" />
          </el-select>
        </h2>
        <v-chart v-if="moodTrendOption.xAxis.data.length" :option="moodTrendOption" autoresize />
        <p v-else>{{ loading ? '加载中…' : '暂无数据' }}</p>
      </section>

      <section class="panel-card">
        <h2><span>活跃时段</span></h2>
        <v-chart
          v-if="activeTimeOption.series[0].data.length"
          :option="activeTimeOption"
          autoresize
        />
        <p v-else>{{ loading ? '加载中…' : '暂无数据' }}</p>
      </section>
    </div>

    <div class="insights-grid">
      <section class="panel-card insight-pulse">
        <h2><span>社区情绪脉搏与隐私治理</span></h2>
        <div class="pulse-stats">
          <div class="pulse-item">
            <span>今日共鸣匹配</span>
            <strong>{{ formatNumber(resonanceStats.todayMatches) }}</strong>
          </div>
          <div class="pulse-item">
            <span>社区情绪温度</span>
            <strong>{{ temperature != null ? `${temperature.toFixed(1)}°` : '—' }}</strong>
          </div>
          <div class="pulse-item pulse-item--wide">
            <div class="pulse-item__head">
              <span>差分隐私预算已用</span>
              <strong>{{ privacyBudgetPercent.toFixed(1) }}%</strong>
            </div>
            <el-progress
              :percentage="Math.max(0, Math.min(100, privacyBudgetPercent))"
              :stroke-width="8"
              :show-text="false"
              color="#2f72d4"
            />
          </div>
        </div>
        <div v-if="trendingTopics.length" class="topic-row">
          <span class="topic-label">热门情绪词</span>
          <div class="topic-tags">
            <el-tag
              v-for="topic in trendingTopics"
              :key="topic.keyword"
              effect="plain"
              size="small"
            >
              # {{ topic.keyword }} · {{ topic.count }}
            </el-tag>
          </div>
        </div>
      </section>

      <section class="panel-card insight-feed">
        <h2>
          <span>AI 推荐热点心声</span>
          <small class="section-sub">Top {{ Math.min(aiTrendingContent.length, 5) }}</small>
        </h2>
        <ol v-if="aiTrendingContent.length" class="trending-list">
          <li v-for="(item, idx) in aiTrendingContent.slice(0, 5)" :key="item.id">
            <span class="rank">{{ idx + 1 }}</span>
            <span class="snippet">{{ item.content }}</span>
          </li>
        </ol>
        <p v-else class="empty-hint">{{ loading ? '加载中…' : '暂无热门心声摘要' }}</p>
      </section>
    </div>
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
  { name: '当前在线', value: stats.onlineCount, icon: Monitor, color: '#2f72d4' },
  { name: '今日投石', value: stats.todayStones, path: '/content', icon: ChatDotRound, color: '#5694e8' },
  { name: '待处理举报', value: stats.pendingReports, path: '/reports', icon: Tickets, color: '#d99034' },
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
.charts,
.insights-grid {
  display: grid;
  gap: 18px;
  min-width: 0;
  grid-template-columns: minmax(0, 1fr);
}
.actions {
  display: flex;
  align-items: center;
  justify-content: space-between;
  flex-wrap: wrap;
  gap: 12px;
}
.status-meta,
.action-buttons,
.metric,
h2 {
  display: flex;
  align-items: center;
}
.status-meta {
  gap: 12px;
  flex-wrap: wrap;
}
.action-buttons {
  gap: 10px;
}
.pulse-badge {
  display: inline-flex;
  align-items: center;
  gap: 7px;
  padding: 5px 12px;
  border-radius: 999px;
  font-size: 12.5px;
  font-weight: 600;
  color: var(--hl-accent);
  background: var(--hl-accent-wash);
}
.pulse-badge i {
  width: 7px;
  height: 7px;
  border-radius: 50%;
  background: var(--hl-accent);
}
.update-time {
  font-size: 13px;
  color: var(--hl-ink-soft);
}
.metrics {
  grid-template-columns: repeat(4, minmax(0, 1fr));
}
.metric,
.panel-card {
  padding: 20px 22px;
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
  transition:
    transform 0.16s ease,
    border-color 0.16s ease,
    box-shadow 0.16s ease;
}
a.metric:hover {
  transform: translateY(-2px);
  border-color: var(--hl-accent);
  box-shadow: var(--hl-shadow-medium);
}
.metric > .el-icon:first-child {
  font-size: 22px;
  width: 46px;
  height: 46px;
  background: color-mix(in srgb, currentColor 12%, transparent);
  border-radius: 13px;
  flex: none;
}
.metric-body {
  min-width: 0;
}
.metric-label {
  display: block;
  font-size: 13px;
  font-weight: 500;
}
.metric-hint {
  display: block;
  margin-top: 3px;
  font-size: 11.5px;
  color: var(--hl-ink-soft);
  opacity: 0.85;
}
.metric:first-child {
  position: relative;
  overflow: hidden;
  background: linear-gradient(125deg, #1b4382, #2962ba 58%, #3c7ee0);
  color: #e6f0ff;
  border-color: transparent;
}
.metric:first-child strong,
.metric:first-child .metric-label {
  color: #ffffff;
}
.metric:first-child .metric-hint {
  color: rgba(230, 240, 255, 0.80);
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
    0 0 0 1px #bfdbfe50,
    0 0 0 12px #bfdbfe16,
    0 0 0 13px #bfdbfe40,
    0 0 0 26px #bfdbfe14,
    0 0 0 27px #bfdbfe32,
    0 0 0 43px #bfdbfe10,
    0 0 0 44px #bfdbfe24;
}
.arrow {
  margin-left: auto;
  flex: none;
}
strong {
  display: block;
  color: var(--hl-ink);
  font-size: 28px;
  line-height: 1.2;
  margin-top: 4px;
  font-variant-numeric: tabular-nums;
}
.charts {
  grid-template-columns: minmax(0, 1.55fr) minmax(0, 1fr);
}
.insights-grid {
  grid-template-columns: minmax(0, 1.15fr) minmax(0, 1fr);
}
h2 {
  margin: 0 0 14px;
  font-size: 15.5px;
  font-weight: 700;
  color: var(--hl-ink);
  min-height: 30px;
  justify-content: space-between;
}
.section-sub {
  font-size: 12px;
  font-weight: 500;
  color: var(--hl-ink-soft);
}
.el-select {
  width: 108px;
}
.echarts,
.panel-card > p {
  height: 235px;
}
.panel-card > p,
.empty-hint {
  display: grid;
  place-items: center;
  color: var(--hl-ink-soft);
  margin: 0;
  font-size: 13.5px;
}
.pulse-stats {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 12px;
}
.pulse-item {
  padding: 14px 16px;
  border-radius: 12px;
  background: var(--hl-panel-muted);
  border: 1px solid var(--hl-line);
}
.pulse-item span {
  font-size: 12.5px;
  color: var(--hl-ink-soft);
}
.pulse-item strong {
  font-size: 22px;
  margin-top: 6px;
}
.pulse-item--wide {
  grid-column: 1 / -1;
}
.pulse-item__head {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  margin-bottom: 10px;
}
.pulse-item__head strong {
  font-size: 16px;
  margin-top: 0;
}
.topic-row {
  margin-top: 16px;
  display: grid;
  gap: 8px;
}
.topic-label {
  font-size: 12.5px;
  font-weight: 600;
  color: var(--hl-ink-soft);
}
.topic-tags {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}
.trending-list {
  list-style: none;
  margin: 0;
  padding: 0;
  display: grid;
  gap: 10px;
}
.trending-list li {
  display: flex;
  align-items: flex-start;
  gap: 10px;
  padding: 10px 12px;
  border-radius: 12px;
  background: var(--hl-panel-muted);
  border: 1px solid var(--hl-line);
  font-size: 13.5px;
  line-height: 1.5;
  color: var(--hl-ink);
}
.rank {
  width: 22px;
  height: 22px;
  border-radius: 7px;
  display: grid;
  place-items: center;
  flex: none;
  font-size: 12px;
  font-weight: 700;
  background: var(--hl-accent-wash);
  color: var(--hl-accent);
}
.snippet {
  overflow-wrap: anywhere;
  display: -webkit-box;
  -webkit-line-clamp: 2;
  -webkit-box-orient: vertical;
  overflow: hidden;
}
.empty-hint {
  min-height: 160px;
}
@media (max-width: 1160px) {
  .metrics {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
  .insights-grid {
    grid-template-columns: minmax(0, 1fr);
  }
}
@media (max-width: 760px) {
  .charts {
    grid-template-columns: minmax(0, 1fr);
  }
  .overview,
  .charts,
  .metrics,
  .insights-grid {
    gap: 12px;
  }
  .metric,
  .panel-card {
    padding: 14px;
  }
  .metric {
    font-size: 13px;
    gap: 10px;
  }
  .metric > .el-icon:first-child {
    width: 34px;
    height: 34px;
    font-size: 18px;
  }
  .arrow,
  .metric-hint {
    display: none;
  }
  strong {
    font-size: 22px;
  }
}
</style>
