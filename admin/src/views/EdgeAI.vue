<template>
  <div class="monitor">
    <div class="controls">
      <el-tag :type="engineStatus.enabled ? 'success' : 'info'">{{
        !edgeLoaders.status.loaded ? '状态未知' : engineStatus.enabled ? '引擎已启用' : '引擎已停用'
      }}</el-tag>
      <span>{{ lastUpdateTime && lastUpdateTime + ' 更新' }}</span>
      <el-button :loading="loading" @click="refreshAll">刷新</el-button>
      <el-button type="primary" :loading="federated.aggregating" @click="triggerAggregation"
        >触发聚合</el-button
      >
    </div>
    <el-alert
      v-for="issue in edgeIssues"
      :key="issue.summary"
      :title="issue.summary + issue.detail"
      type="warning"
      :closable="false"
    />
    <section class="numbers">
      <div v-for="metric in metrics" :key="metric.label">
        {{ metric.label }}<strong>{{ edgeLoaders.metrics.loaded ? metric.value : '—' }}</strong>
      </div>
    </section>
    <div class="grid">
      <section>
        <h2>
          节点状态
          <small>在线 {{ edgeLoaders.status.loaded ? engineStatus.activeNodes : '—' }}</small>
        </h2>
        <el-table :data="edgeNodes" empty-text="暂无节点">
          <el-table-column label="节点" show-overflow-tooltip
            ><template #default="{ row }">{{
              row.name ?? row.node_id ?? row.id
            }}</template></el-table-column
          >
          <el-table-column prop="status" label="状态" />
          <el-table-column label="延迟"
            ><template #default="{ row }">{{
              row.latency == null ? '—' : row.latency + ' ms'
            }}</template></el-table-column
          >
        </el-table>
      </section>
      <section>
        <h2>隐私预算</h2>
        <template v-if="edgeLoaders.privacy.loaded">
          <strong>ε {{ privacy.epsilonRemaining }} / {{ privacy.epsilonTotal }}</strong>
          <el-progress
            :percentage="Math.max(0, Math.min(100, privacy.epsilonPercent))"
            :stroke-width="10"
            :show-text="false"
          />
          <p>
            已用 {{ privacy.epsilonPercent.toFixed(1) }}% · 剩余
            {{ privacy.queriesRemaining }} 次查询
          </p>
        </template>
        <p v-else>暂无预算数据</p>
        <el-button link type="primary" @click="loadConfig({ notify: true })"
          >检查引擎配置</el-button
        >
      </section>
    </div>
    <section>
      <h2>情绪趋势</h2>
      <v-chart
        v-if="emotionPulse.history.length"
        autoresize
        :option="emotionPulseLineOption"
      /><el-empty v-else :image-size="62" description="暂无历史数据" />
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
const emotionPulseLineOption = computed(() => ({
  tooltip: {
    trigger: 'axis',
    backgroundColor: 'rgba(36, 49, 75, 0.92)',
    borderColor: 'rgba(232, 239, 255, 0.14)',
    borderWidth: 1,
    textStyle: { color: '#f4f7ff', fontSize: 12 },
    padding: [10, 12],
    extraCssText: 'box-shadow: 0 16px 34px rgba(43, 58, 94, 0.24); border-radius: 14px;',
  },
  grid: { top: 24, right: 18, bottom: 26, left: 40 },
  xAxis: {
    type: 'category',
    data: emotionPulse.timestamps,
    boundaryGap: false,
    axisLabel: { color: '#7c8baa', fontSize: 10 },
    axisLine: { show: false, lineStyle: { color: '#d4deef' } },
    axisTick: { show: false },
  },
  yAxis: {
    type: 'value',
    min: 0,
    max: 100,
    axisLabel: { color: '#7c8baa', fontSize: 10 },
    axisLine: { show: false },
    axisTick: { show: false },
    splitLine: { lineStyle: { color: 'rgba(141, 161, 206, 0.16)', type: 'dashed' } },
  },
  series: [
    {
      name: '情绪值',
      type: 'line',
      data: emotionPulse.history,
      smooth: 0.45,
      symbol: 'circle',
      showSymbol: false,
      symbolSize: 7,
      lineStyle: { color: '#8eaefd', width: 3.2 },
      itemStyle: { color: '#8eaefd' },
      areaStyle: {
        color: {
          type: 'linear',
          x: 0,
          y: 0,
          x2: 0,
          y2: 1,
          colorStops: [
            { offset: 0, color: 'rgba(142,174,253,0.38)' },
            { offset: 1, color: 'rgba(142,174,253,0.08)' },
          ],
        },
      },
    },
  ],
}))
</script>
<style scoped>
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
  gap: 10px;
  flex-wrap: wrap;
}
.controls span {
  margin-right: auto;
  color: var(--hl-ink-soft);
  font-size: 13px;
}
.grid {
  grid-template-columns: minmax(0, 1.65fr) minmax(0, 1fr);
}
section {
  padding: 24px;
  background: var(--hl-panel);
  border-radius: 16px;
  border: 1px solid var(--hl-line);
  box-shadow: var(--hl-shadow-soft);
}
.numbers {
  grid-template-columns: repeat(4, 1fr);
  color: var(--hl-ink-soft);
  font-size: 14px;
}
strong {
  display: block;
  margin: 10px 0;
  color: var(--hl-ink);
  font-size: 23px;
}
h2 {
  font-size: 16px;
  margin: 0 0 22px;
}
p,
small {
  font-size: 14px;
  color: var(--hl-ink-soft);
  font-weight: 400;
}
.echarts {
  height: 230px;
}
@media (max-width: 780px) {
  .grid {
    grid-template-columns: minmax(0, 1fr);
  }
  .numbers {
    grid-template-columns: repeat(2, 1fr);
  }
  .controls span {
    display: none;
  }
  section {
    padding: 14px;
  }
}
</style>
