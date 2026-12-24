/**
 * Dashboard 图表配置工厂，提供各类 ECharts option 的响应式引用。
 *
 * 这一版把图表语言统一成“软质金融面板”风格：
 * - 更浅的坐标轴和网格，避免运维大屏感
 * - 主波形 + 陪伴基线的双层曲线
 * - 更柔和的蓝、薄荷、蜜桃色板
 * - tooltip / legend / 数据点的细节统一
 */
import { ref } from 'vue'
import dayjs from 'dayjs'
import type { EChartsTooltipParam } from '@/types'

const escapeHtml = (str: string): string =>
  String(str).replace(
    /[<>&"']/g,
    (c) =>
      ({
        '<': '&lt;',
        '>': '&gt;',
        '&': '&amp;',
        '"': '&quot;',
        "'": '&#39;',
      })[c] ?? c,
  )

export const moodColors = ['#e8925a', '#3b82d6', '#5b7399', '#8b7cc8', '#6495ce']
export const moodNames = ['开心', '平静', '难过', '焦虑', '其他']
export const moodGradients = [
  { start: '#f5b890', end: '#e8925a' },
  { start: '#7cb2f5', end: '#3b82d6' },
  { start: '#8da4c7', end: '#5b7399' },
  { start: '#b3a7e0', end: '#8b7cc8' },
  { start: '#9bc0ec', end: '#6495ce' },
]

const axisLineColor = 'rgba(116, 138, 168, 0.22)'
const splitLineColor = 'rgba(116, 138, 168, 0.14)'
const axisLabelColor = '#748aa8'
const tooltipBase = {
  trigger: 'axis',
  backgroundColor: 'rgba(16, 25, 41, 0.94)',
  borderColor: 'rgba(96, 165, 250, 0.24)',
  borderWidth: 1,
  textStyle: { color: '#f0f5fc', fontSize: 12 },
  padding: [10, 12],
  extraCssText: 'box-shadow: 0 14px 30px rgba(12, 17, 27, 0.30); border-radius: 12px;',
} as const

const softGrid = { left: 38, right: 14, top: 18, bottom: 26 }
const softAxis = {
  axisLine: { show: false, lineStyle: { color: axisLineColor } },
  axisTick: { show: false },
  axisLabel: { color: axisLabelColor, fontSize: 11, margin: 14 },
}

const lineArea = (from: string, to: string) => ({
  color: {
    type: 'linear',
    x: 0,
    y: 0,
    x2: 0,
    y2: 1,
    colorStops: [
      { offset: 0, color: from },
      { offset: 1, color: to },
    ],
  },
})

const formatShortDate = (value: string) => {
  if (!value) return ''
  const parsed = dayjs(value)
  return parsed.isValid() ? parsed.format('M月D') : value
}

const formatAxisValue = (value: number) => {
  if (!Number.isFinite(value)) return ''
  if (Math.abs(value) >= 1000) {
    return `${Math.round(value / 1000)}k`
  }
  return String(Math.round(value))
}

export function useChartOptions() {
  const userGrowthOption = ref({
    animationDuration: 420,
    animationEasing: 'cubicOut' as const,
    animationThreshold: 80,
    progressive: 200,
    tooltip: {
      ...tooltipBase,
      axisPointer: {
        type: 'line',
        lineStyle: {
          color: 'rgba(77, 88, 126, 0.22)',
          width: 1.1,
        },
      },
    },
    grid: softGrid,
    xAxis: {
      type: 'category',
      data: [],
      boundaryGap: false,
      ...softAxis,
      axisLabel: {
        color: axisLabelColor,
        fontSize: 11,
        margin: 12,
        formatter: (value: string) => formatShortDate(value),
      },
    },
    yAxis: {
      type: 'value',
      minInterval: 1,
      splitNumber: 4,
      splitLine: { lineStyle: { color: 'rgba(109, 135, 194, 0.1)', type: 'solid' } },
      axisLine: { show: false },
      axisTick: { show: false },
      axisLabel: {
        color: axisLabelColor,
        fontSize: 11,
        formatter: (value: number) => formatAxisValue(value),
      },
    },
    series: [
      {
        name: '新增用户',
        type: 'line',
        smooth: 0.24,
        symbol: 'circle',
        symbolSize: 9,
        showSymbol: false,
        data: [],
        z: 2,
        itemStyle: {
          color: '#ecf4ff',
          borderColor: '#f8fbff',
          borderWidth: 3,
        },
        lineStyle: { color: '#2f72d4', width: 2.4 },
        areaStyle: lineArea('rgba(47, 114, 212, 0.26)', 'rgba(47, 114, 212, 0.04)'),
        markPoint: {
          symbol: 'circle',
          symbolSize: 16,
          label: { show: false },
          itemStyle: {
            color: '#2f72d4',
            borderColor: '#ffffff',
            borderWidth: 3,
            shadowBlur: 18,
            shadowColor: 'rgba(47, 114, 212, 0.24)',
          },
          data: [],
        },
        markLine: {
          silent: true,
          symbol: 'none',
          label: { show: false },
          lineStyle: {
            color: 'rgba(91, 110, 154, 0.2)',
            width: 1.1,
          },
          data: [],
        },
      },
    ],
  })

  const moodTrendOption = ref({
    tooltip: { ...tooltipBase },
    legend: {
      top: 0,
      itemGap: 18,
      icon: 'circle',
      textStyle: { color: axisLabelColor, fontSize: 12 },
    },
    grid: { left: 48, right: 18, top: 46, bottom: 36 },
    xAxis: {
      type: 'category',
      data: [],
      boundaryGap: false,
      ...softAxis,
      axisLabel: { ...softAxis.axisLabel, formatter: formatShortDate },
    },
    yAxis: {
      type: 'value',
      splitNumber: 4,
      splitLine: { lineStyle: { color: splitLineColor, type: 'dashed' } },
      axisLine: { show: false },
      axisTick: { show: false },
      axisLabel: { color: axisLabelColor, fontSize: 11 },
    },
    series: moodNames.map((name, i) => ({
      name,
      type: 'line',
      smooth: 0.3,
      symbol: 'circle',
      symbolSize: 6,
      showSymbol: false,
      data: [],
      itemStyle: { color: moodColors[i], borderColor: '#f7fbff', borderWidth: 2 },
      lineStyle: { color: moodColors[i], width: 2.6 },
      areaStyle: lineArea(`${moodColors[i]}35`, `${moodColors[i]}06`),
    })),
  })

  const moodDistributionOption = ref({
    tooltip: {
      trigger: 'item',
      backgroundColor: 'rgba(15, 28, 34, 0.92)',
      borderColor: 'rgba(208, 221, 226, 0.16)',
      borderWidth: 1,
      borderRadius: 14,
      padding: [10, 12],
      textStyle: { color: '#edf5f7', fontSize: 12 },
      formatter: (p: EChartsTooltipParam) => {
        const name = escapeHtml(p.name)
        return `<div style="font-weight:600; margin-bottom:4px;">${p.marker} ${name}</div><div style="color:#c7d8de;">${Number(p.value)} 条 · ${Number(p.percent)}%</div>`
      },
    },
    legend: {
      bottom: 2,
      itemGap: 18,
      icon: 'circle',
      textStyle: { color: axisLabelColor, fontSize: 12 },
    },
    series: [
      {
        type: 'pie',
        radius: ['55%', '78%'],
        center: ['50%', '42%'],
        padAngle: 3,
        itemStyle: {
          borderRadius: 8,
          borderColor: 'transparent',
          borderWidth: 0,
        },
        label: { show: false },
        emphasis: {
          scale: true,
          scaleSize: 6,
          label: {
            show: true,
            fontSize: 13,
            fontWeight: '600',
            color: '#2f72d4',
          },
        },
        data: moodNames.map((name, i) => ({
          value: 0,
          name,
          itemStyle: { color: moodColors[i] },
        })),
      },
    ],
  })

  const activeTimeOption = ref({
    tooltip: { ...tooltipBase },
    grid: softGrid,
    xAxis: {
      type: 'category',
      data: Array.from({ length: 24 }, (_, i) => `${i}:00`),
      ...softAxis,
    },
    yAxis: {
      type: 'value',
      splitNumber: 4,
      splitLine: { lineStyle: { color: splitLineColor, type: 'dashed' } },
      axisLine: { show: false },
      axisTick: { show: false },
      axisLabel: { color: axisLabelColor, fontSize: 11 },
    },
    series: [
      {
        type: 'bar',
        barWidth: '48%',
        data: [],
        itemStyle: {
          borderRadius: [18, 18, 6, 6],
          color: '#3b82d6',
        },
      },
    ],
  })

  return {
    userGrowthOption,
    moodTrendOption,
    moodDistributionOption,
    activeTimeOption,
  }
}
