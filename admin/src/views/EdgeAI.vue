<template>
  <div class="monitor">
    <div class="controls">
      <div class="controls-left">
        <el-tag :type="engineStatus.enabled ? 'success' : 'info'" effect="light">
          {{
            !edgeLoaders.status.loaded
              ? '状态未知'
              : engineStatus.enabled
                ? 'Edge AI 引擎在线'
                : 'Edge AI 引擎已停用'
          }}
        </el-tag>
        <span class="update-text">{{
          lastUpdateTime ? `${lastUpdateTime} 更新` : '等待数据同步'
        }}</span>
      </div>
      <div class="controls-right">
        <el-button :loading="loading" @click="refreshAll">刷新状态</el-button>
        <el-button type="primary" :loading="federated.aggregating" @click="triggerAggregation">
          触发联邦聚合
        </el-button>
      </div>
    </div>

    <el-alert
      v-for="issue in edgeIssues"
      :key="issue.summary"
      :title="issue.summary + issue.detail"
      type="warning"
      :closable="false"
      show-icon
    />

    <div class="numbers">
      <div v-for="metric in metrics" :key="metric.label" class="metric-card">
        <span class="metric-label">{{ metric.label }}</span>
        <strong>{{ edgeLoaders.metrics.loaded ? metric.value : '—' }}</strong>
      </div>
    </div>

    <div class="grid">
      <section>
        <h2>
          <span>边缘节点状态</span>
          <el-tag size="small" type="success" effect="plain">
            在线 {{ edgeLoaders.status.loaded ? engineStatus.activeNodes : '—' }}
          </el-tag>
        </h2>
        <el-table :data="edgeNodes" empty-text="暂无节点">
          <el-table-column label="节点" show-overflow-tooltip>
            <template #default="{ row }">{{ row.name ?? row.node_id ?? row.id }}</template>
          </el-table-column>
          <el-table-column label="状态" width="110">
            <template #default="{ row }">
              <el-tag
                size="small"
                :type="isNodeHealthy(row.status) ? 'success' : 'warning'"
              >
                {{ row.status || '未知' }}
              </el-tag>
            </template>
          </el-table-column>
          <el-table-column label="延迟" width="110" align="right">
            <template #default="{ row }">{{
              row.latency == null ? '—' : row.latency + ' ms'
            }}</template>
          </el-table-column>
        </el-table>
      </section>

      <section class="privacy-card">
        <h2>
          <span>差分隐私预算</span>
          <el-button link type="primary" @click="loadConfig({ notify: true })">
            检查配置
          </el-button>
        </h2>
        <template v-if="edgeLoaders.privacy.loaded">
          <div class="epsilon-readout">
            <strong>ε {{ privacy.epsilonRemaining }} / {{ privacy.epsilonTotal }}</strong>
            <span class="epsilon-percent">已用 {{ privacy.epsilonPercent.toFixed(1) }}%</span>
          </div>
          <el-progress
            :percentage="Math.max(0, Math.min(100, privacy.epsilonPercent))"
            :stroke-width="10"
            :show-text="false"
            color="#2f72d4"
          />
          <p class="privacy-meta">
            剩余可安全查询额度：<b>{{ privacy.queriesRemaining }}</b> 次
          </p>
        </template>
        <p v-else class="privacy-meta">暂无预算数据</p>
      </section>
    </div>

    <section>
      <h2>
        <span>实时情绪脉搏曲线</span>
        <small>社区端侧聚合均值</small>
      </h2>
      <v-chart
        v-if="emotionPulse.history.length"
        autoresize
        :option="emotionPulseLineOption"
      />
      <el-empty v-else :image-size="62" description="暂无历史数据" />
    </section>
  </div>
</template>
<script setup lang="ts">
import { computed } from 'vue'
import VChart from 'vue-echarts'
import { useEdgeAIData } from '@/composables/useEdgeAIData'

const {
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
} = useEdgeAIData()

const metrics = computed(() => [
  { label: '平均响应', value: engineStatus.avgLatency + ' ms' },
  { label: '缓存命中率', value: engineStatus.cacheHitRate + '%' },
  { label: '吞吐量', value: engineStatus.throughput + ' req/s' },
  { label: '累计调用', value: engineStatus.inferenceCount.toLocaleString() },
])

function isNodeHealthy(status: unknown): boolean {
  const s = String(status || '').toLowerCase()
  return s === 'online' || s === 'healthy' || s === 'active' || s === 'ok'
}

const emotionPulseLineOption = computed(() => ({
  tooltip: {
    trigger: 'axis',
    backgroundColor: 'rgba(15, 31, 46, 0.94)',
    borderColor: 'rgba(95, 211, 200, 0.22)',
    borderWidth: 1,
    textStyle: { color: '#e6f1f5', fontSize: 12 },
    padding: [10, 12],
    extraCssText: 'box-shadow: 0 14px 30px rgba(10, 22, 34, 0.28); border-radius: 12px;',
  },
  grid: { top: 24, right: 18, bottom: 26, left: 40 },
  xAxis: {
    type: 'category',
    data: emotionPulse.timestamps,
    boundaryGap: false,
    axisLabel: { color: '#7b93a1', fontSize: 11 },
    axisLine: { show: false },
    axisTick: { show: false },
  },
  yAxis: {
    type: 'value',
    min: 0,
    max: 100,
    axisLabel: { color: '#7b93a1', fontSize: 11 },
    axisLine: { show: false },
    axisTick: { show: false },
    splitLine: { lineStyle: { color: 'rgba(123, 147, 161, 0.16)', type: 'dashed' } },
  },
  series: [
    {
      name: '情绪脉搏值',
      type: 'line',
      data: emotionPulse.history,
      smooth: 0.42,
      symbol: 'circle',
      showSymbol: false,
      symbolSize: 7,
      lineStyle: { color: '#2f72d4', width: 3 },
      itemStyle: { color: '#2f72d4' },
      areaStyle: {
        color: {
          type: 'linear',
          x: 0,
          y: 0,
          x2: 0,
          y2: 1,
          colorStops: [
            { offset: 0, color: 'rgba(47, 114, 212, 0.28)' },
            { offset: 1, color: 'rgba(47, 114, 212, 0.03)' },
          ],
        },
      },
    },
  ],
}))
</script>
<style scoped lang="scss">
.monitor,
.grid,
.numbers {
  display: grid;
  gap: 18px;
  grid-template-columns: minmax(0, 1fr);
}
.controls {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  flex-wrap: wrap;
}
.controls-left,
.controls-right {
  display: flex;
  align-items: center;
  gap: 10px;
  flex-wrap: wrap;
}
.update-text {
  color: var(--hl-ink-soft);
  font-size: 13px;
}
.numbers {
  grid-template-columns: repeat(4, minmax(0, 1fr));
}
.metric-card,
section {
  padding: 20px 22px;
  background: var(--hl-panel);
  border-radius: 16px;
  border: 1px solid var(--hl-line);
  box-shadow: var(--hl-shadow-soft);
  min-width: 0;
}
.metric-card {
  display: flex;
  flex-direction: column;
  gap: 4px;
}
.metric-label {
  font-size: 13px;
  color: var(--hl-ink-soft);
}
.metric-card strong {
  font-size: 26px;
  line-height: 1.2;
  color: var(--hl-ink);
  font-variant-numeric: tabular-nums;
}
.metric-card small {
  font-size: 11.5px;
  color: var(--hl-ink-soft);
}
.grid {
  grid-template-columns: minmax(0, 1.55fr) minmax(0, 1fr);
}
h2 {
  display: flex;
  align-items: center;
  justify-content: space-between;
  margin: 0 0 16px;
  font-size: 15.5px;
  font-weight: 700;
  color: var(--hl-ink);
}
h2 small {
  font-size: 12px;
  font-weight: 500;
  color: var(--hl-ink-soft);
}
.privacy-card {
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  gap: 14px;
}
.epsilon-readout {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 8px;
}
.epsilon-readout strong {
  font-size: 24px;
  color: var(--hl-ink);
  font-variant-numeric: tabular-nums;
}
.epsilon-percent {
  font-size: 13px;
  font-weight: 600;
  color: var(--hl-accent);
}
.privacy-meta {
  margin: 0;
  font-size: 13px;
  color: var(--hl-ink-soft);
}
.privacy-meta b {
  color: var(--hl-ink);
}
.echarts {
  height: 250px;
}
@media (max-width: 1080px) {
  .numbers {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
}
@media (max-width: 820px) {
  .grid {
    grid-template-columns: minmax(0, 1fr);
  }
}
</style>
