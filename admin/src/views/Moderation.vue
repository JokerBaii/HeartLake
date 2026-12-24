<!--
  温暖守护（内容审核）页面

  功能：
  - 双 Tab 切换：待审核队列 / 审核历史
  - 待审核列表展示 AI 预审分数和触发原因，支持通过/拒绝操作
  - 拒绝操作需输入原因（>=5字），通过操作直接执行
  - 审核历史支持分页浏览
  - AI 风险分以进度条可视化，颜色随分值变化（绿→橙→红）
-->

<template>
  <div class="moderation-page ops-page ops-page--compact">
    <el-card shadow="never" class="table-card ops-table-card">
      <el-tabs v-model="activeTab" @tab-change="handleTabChange">
        <el-tab-pane label="待审核" name="pending">
          <div class="ops-soft-toolbar moderation-toolbar">
            <span class="queue-pill">当前待审核 {{ pagination.total }} 条</span>
            <el-button :loading="loading" @click="fetchPending">刷新队列</el-button>
          </div>
          <el-alert
            v-if="pendingError"
            :title="pendingError"
            type="warning"
            :closable="false"
            show-icon
            class="ops-inline-alert"
          />
          <el-table v-loading="loading" :data="pendingList" aria-label="待审核内容列表">
            <el-table-column prop="moderation_id" label="ID" width="80" />
            <el-table-column label="类型" width="80">
              <template #default="{ row }">
                <el-tag :type="row.content_type === 'stone' ? 'primary' : 'success'" size="small">
                  {{ row.content_type === 'stone' ? '石头' : '纸船' }}
                </el-tag>
              </template>
            </el-table-column>
            <el-table-column label="内容" min-width="250">
              <template #default="{ row }">
                <p class="content-preview">
                  {{ row.content?.substring(0, 80) }}{{ row.content?.length > 80 ? '...' : '' }}
                </p>
              </template>
            </el-table-column>
            <el-table-column label="触发原因" width="150">
              <template #default="{ row }">
                <el-tag type="warning" size="small">
                  {{ row.ai_reason || '系统识别' }}
                </el-tag>
              </template>
            </el-table-column>
            <el-table-column label="风险分" width="180">
              <template #default="{ row }">
                <div class="risk-meter">
                  <div class="risk-meter__meta">
                    <strong>{{ getRiskLabel(row.ai_score) }}</strong>
                    <span>{{ getRiskPercent(row.ai_score) }}%</span>
                  </div>
                  <el-progress
                    :percentage="getRiskPercent(row.ai_score)"
                    :show-text="false"
                    :stroke-width="8"
                    :color="getRiskColor(row.ai_score)"
                  />
                </div>
              </template>
            </el-table-column>
            <el-table-column
              prop="created_at"
              :formatter="dateColumn"
              label="提交时间"
              width="170"
            />
            <el-table-column label="操作" width="180" fixed="right">
              <template #default="{ row }">
                <el-button type="success" link @click="handleApprove(row)"> 通过 </el-button>
                <el-button type="danger" link @click="handleReject(row)"> 拒绝 </el-button>
                <el-button type="primary" link @click="viewDetail(row)"> 详情 </el-button>
              </template>
            </el-table-column>
            <template #empty>
              <el-empty
                :description="pendingError ? '待审核队列暂未刷新出来' : '当前没有待审核内容'"
                :image-size="88"
              />
            </template>
          </el-table>
          <div class="pagination-wrapper">
            <TablePagination
              :pagination="pagination"
              @size-change="handlePendingSizeChange"
              @current-change="handlePendingCurrentChange"
            />
          </div>
        </el-tab-pane>

        <el-tab-pane label="审核历史" name="history">
          <el-alert
            v-if="historyError"
            :title="historyError"
            type="warning"
            :closable="false"
            show-icon
            class="ops-inline-alert"
          />
          <div class="moderation-history-filter">
            <el-form :model="historyFilters" inline aria-label="审核历史筛选">
              <el-form-item label="结果">
                <el-select v-model="historyFilters.result" placeholder="全部" clearable>
                  <el-option label="通过" value="approved" />
                  <el-option label="拒绝" value="rejected" />
                </el-select>
              </el-form-item>
              <el-form-item>
                <el-button type="primary" @click="fetchHistory"> 搜索 </el-button>
              </el-form-item>
            </el-form>
          </div>

          <el-table v-loading="historyLoading" :data="historyList" aria-label="审核历史列表">
            <el-table-column prop="moderation_id" label="ID" width="80" />
            <el-table-column label="内容摘要" min-width="200">
              <template #default="{ row }">
                {{ row.content?.substring(0, 50) }}{{ row.content?.length > 50 ? '...' : '' }}
              </template>
            </el-table-column>
            <el-table-column label="审核结果" width="100">
              <template #default="{ row }">
                <el-tag :type="row.result === 'approved' ? 'success' : 'danger'" size="small">
                  {{ row.result === 'approved' ? '通过' : '拒绝' }}
                </el-tag>
              </template>
            </el-table-column>
            <el-table-column prop="moderator" label="操作人" width="100" />
            <el-table-column
              prop="moderated_at"
              :formatter="dateColumn"
              label="处理时间"
              width="170"
            />
            <template #empty>
              <el-empty
                :description="historyError ? '审核历史暂未刷新出来' : '当前没有审核历史'"
                :image-size="88"
              />
            </template>
          </el-table>
          <div class="pagination-wrapper">
            <TablePagination
              :pagination="historyPagination"
              :sizes="[20, 50]"
              @size-change="handleHistorySizeChange"
              @current-change="handleHistoryCurrentChange"
            />
          </div>
        </el-tab-pane>
      </el-tabs>
    </el-card>

    <!-- 详情弹窗 -->
    <el-dialog
      v-model="detailVisible"
      title="内容详情"
      width="600px"
      aria-labelledby="moderation-detail-title"
    >
      <div v-if="currentItem">
        <el-descriptions :column="2" border>
          <el-descriptions-item label="ID">
            {{ currentItem.moderation_id || currentItem.content_id }}
          </el-descriptions-item>
          <el-descriptions-item label="类型">
            {{ currentItem.content_type === 'stone' ? '石头' : '纸船' }}
          </el-descriptions-item>
          <el-descriptions-item label="触发原因" :span="2">
            {{ currentItem.ai_reason || '自动检测' }}
          </el-descriptions-item>
          <el-descriptions-item label="风险评级">
            {{ getRiskLabel(currentItem.ai_score) }}
          </el-descriptions-item>
          <el-descriptions-item label="风险分">
            {{ getRiskPercent(currentItem.ai_score) }}%
          </el-descriptions-item>
          <el-descriptions-item label="内容" :span="2">
            <div class="detail-content">
              {{ currentItem.content }}
            </div>
          </el-descriptions-item>
        </el-descriptions>
      </div>
    </el-dialog>
  </div>
</template>

<script setup lang="ts">
import { dateColumn } from '@/utils/tableDate'
import TablePagination from '@/components/TablePagination.vue'
import { promptReason } from '@/utils/promptReason'
import { ref, reactive, onMounted } from 'vue'
import { ElMessage, ElMessageBox } from 'element-plus'
import api, { isRequestCanceled } from '@/api'
import { normalizeCollectionResponse } from '@/utils/collectionPayload'
import { getErrorMessage } from '@/utils/errorHelper'
import { useTablePagination } from '@/composables/useTablePagination'
import type { ModerationItem } from '@/types'

const activeTab = ref('pending')
const loading = ref(false)
const historyLoading = ref(false)
const pendingList = ref<ModerationItem[]>([])
const historyList = ref<ModerationItem[]>([])
const detailVisible = ref(false)
const currentItem = ref<ModerationItem | null>(null)
const pendingError = ref('')
const historyError = ref('')

const historyFilters = reactive({ result: '' })

const {
  pagination,
  buildParams: buildPendingParams,
  handleSizeChange: handlePendingSizeChange,
  handleCurrentChange: handlePendingCurrentChange,
} = useTablePagination(fetchPending)
const {
  pagination: historyPagination,
  buildParams: buildHistoryParams,
  handleSizeChange: handleHistorySizeChange,
  handleCurrentChange: handleHistoryCurrentChange,
} = useTablePagination(fetchHistory, {
  filters: historyFilters,
  defaultFilters: { result: '' },
})

const getRiskPercent = (score?: number) =>
  Math.min(100, Math.max(0, Math.round(Number(score || 0) * 100)))

const getRiskLabel = (score?: number) => {
  const percent = getRiskPercent(score)
  if (percent >= 85) return '高危'
  if (percent >= 60) return '重点复核'
  if (percent >= 30) return '需要留意'
  return '低危'
}

const getRiskColor = (score?: number) => {
  const percent = getRiskPercent(score)
  if (percent >= 85) return '#a5483e'
  if (percent >= 60) return '#b07622'
  if (percent >= 30) return '#8c8f52'
  return '#49735a'
}

async function fetchPending() {
  loading.value = true
  try {
    const res = await api.getPendingModeration(buildPendingParams())
    const { items, total } = normalizeCollectionResponse<ModerationItem>(res.data, ['pending'], {
      requireExplicitTotal: true,
    })
    pendingList.value = items
    pagination.total = total
    pendingError.value = ''
  } catch (e) {
    if (isRequestCanceled(e)) return
    const message = getErrorMessage(e, '获取待审核列表失败')
    pendingError.value = message
    ElMessage.error(message)
  } finally {
    loading.value = false
  }
}

async function fetchHistory() {
  historyLoading.value = true
  try {
    const res = await api.getModerationHistory(buildHistoryParams(historyFilters))
    const { items, total } = normalizeCollectionResponse<ModerationItem>(res.data, ['history'], {
      requireExplicitTotal: true,
    })
    historyList.value = items
    historyPagination.total = total
    historyError.value = ''
  } catch (e) {
    if (isRequestCanceled(e)) return
    const message = getErrorMessage(e, '获取审核历史失败')
    historyError.value = message
    ElMessage.error(message)
  } finally {
    historyLoading.value = false
  }
}

const handleTabChange = (tab: string) => {
  if (tab === 'pending') {
    fetchPending()
    return
  }
  fetchHistory()
}

function moderationId(row: ModerationItem) {
  const id = String(row.moderation_id ?? row.content_id ?? '').trim()
  if (!id) ElMessage.error('缺少审核条目 ID')
  return id
}

// 审核通过添加二次确认
const handleApprove = async (row: ModerationItem) => {
  try {
    await ElMessageBox.confirm('确定通过该内容的审核吗？', '审核确认', {
      confirmButtonText: '确定通过',
      cancelButtonText: '取消',
      type: 'info',
    })
  } catch {
    return
  }
  const itemId = moderationId(row)
  if (!itemId) return
  try {
    await api.approveContent(itemId)
    ElMessage.success('已通过')
    fetchPending() // 异步刷新获取最新数据
  } catch (e) {
    ElMessage.error(getErrorMessage(e, '操作失败'))
  }
}

const handleReject = async (row: ModerationItem) => {
  const reason = await promptReason('拒绝内容', '拒绝', 1)
  if (!reason) return
  const itemId = moderationId(row)
  if (!itemId) return
  try {
    await api.rejectContent(itemId, reason)
    ElMessage.success('已拒绝')
    fetchPending()
  } catch (e) {
    ElMessage.error(getErrorMessage(e, '操作失败'))
  }
}

const viewDetail = (row: ModerationItem) => {
  currentItem.value = row
  detailVisible.value = true
}

onMounted(() => fetchPending())
</script>

<style lang="scss" scoped>
.moderation-page {
  .moderation-toolbar {
    display: flex;
    align-items: center;
    justify-content: space-between;
    margin-bottom: 10px;
  }

  .queue-pill {
    display: inline-flex;
    align-items: center;
    padding: 5px 12px;
    border-radius: 999px;
    font-size: 12.5px;
    font-weight: 600;
    color: var(--hl-accent);
    background: var(--hl-accent-wash);
  }

  .moderation-history-filter {
    margin-bottom: 10px;
    padding: 10px 12px;
    border: 1px solid var(--hl-line);
    border-radius: 10px;
    background: var(--hl-panel-muted);
  }

  .content-preview {
    margin: 0;
    color: var(--hl-ink);
    font-size: 12px;
    line-height: 1.5;
  }

  .risk-meter {
    display: grid;
    gap: 5px;
  }

  .risk-meter__meta {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 10px;

    strong {
      color: var(--hl-ink);
      font-size: 12px;
      font-weight: 700;
    }

    span {
      color: var(--hl-ink-soft);
      font-size: 12px;
    }
  }

  .pagination-wrapper {
    margin-top: 8px;
    display: flex;
    justify-content: flex-end;
  }

  .detail-content {
    color: var(--m3-on-surface);
    white-space: pre-wrap;
    line-height: 1.6;
    max-height: 300px;
    overflow-y: auto;
  }
}
</style>
