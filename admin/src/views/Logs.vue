<!--
  服务记录（操作日志）页面

  功能：
  - 管理员操作审计日志列表，支持分页浏览
  - 展示操作人、操作类型、操作目标、详情、IP 地址、时间
  - 用于安全审计追踪，记录所有管理后台的关键操作
-->

<template>
  <div class="logs-page ops-page ops-page--compact">
    <el-card shadow="never" class="table-card ops-table-card">
      <div class="ops-soft-toolbar">
        <el-form :model="filters" inline aria-label="日志筛选" @submit.prevent="handleSearch">
          <el-form-item label="操作人">
            <el-input v-model="filters.operator" placeholder="管理员账号" clearable />
          </el-form-item>
          <el-form-item label="操作类型">
            <el-select v-model="filters.action" placeholder="全部" clearable>
              <el-option label="登录" value="login" />
              <el-option label="封禁用户" value="ban_user" />
              <el-option label="解封用户" value="unban_user" />
              <el-option label="删除内容" value="delete_content" />
              <el-option label="审核通过" value="approve" />
              <el-option label="审核拒绝" value="reject" />
              <el-option label="修改配置" value="config" />
              <el-option label="处理举报" value="handle_report" />
              <el-option label="发送广播" value="broadcast" />
              <el-option label="新增敏感词" value="sensitive_add" />
              <el-option label="更新敏感词" value="sensitive_update" />
              <el-option label="删除敏感词" value="sensitive_delete" />
            </el-select>
          </el-form-item>
          <el-form-item label="时间范围">
            <el-date-picker
              v-model="filters.dateRange"
              type="daterange"
              range-separator="至"
              start-placeholder="开始日期"
              end-placeholder="结束日期"
              value-format="YYYY-MM-DD"
              :disabled-date="disabledDate"
            />
          </el-form-item>
          <el-form-item>
            <el-button type="primary" @click="handleSearch"> 搜索 </el-button>
            <el-button @click="handleReset"> 重置 </el-button>
          </el-form-item>
        </el-form>
      </div>

      <el-alert v-if="logsError" class="ops-inline-alert" type="error" :closable="false" show-icon>
        <template #title>审计记录加载失败</template>
        <template #default>
          <div class="ops-inline-alert__body">
            <span>{{ logsError }}</span>
            <el-button type="danger" link @click="fetchLogs">重新加载</el-button>
          </div>
        </template>
      </el-alert>

      <el-table v-loading="loading" :data="logList" aria-label="操作日志列表">
        <el-table-column prop="id" label="编号" width="88" />
        <el-table-column label="操作人" min-width="180">
          <template #default="{ row }">
            <div class="log-operator">
              <strong>{{ getLogOperator(row) }}</strong>
              <span>{{ getOperatorMeta(row) }}</span>
            </div>
          </template>
        </el-table-column>
        <el-table-column label="操作类型" width="120">
          <template #default="{ row }">
            <el-tag :type="getActionType(row.action)" size="small">
              {{ getActionLabel(row.action) }}
            </el-tag>
          </template>
        </el-table-column>
        <el-table-column label="操作对象" min-width="150" show-overflow-tooltip
          ><template #default="{ row }">{{ getLogTarget(row) }}</template></el-table-column
        >
        <el-table-column label="详情" min-width="220" show-overflow-tooltip
          ><template #default="{ row }">{{ getLogDetail(row) }}</template></el-table-column
        >
        <el-table-column label="操作时间" prop="created_at" :formatter="dateColumn" width="166" />
        <template #empty>
          <el-empty description="暂无操作记录" :image-size="88" />
        </template>
      </el-table>

      <div class="pagination-wrapper">
        <TablePagination
          :pagination="pagination"
          :sizes="[20, 50, 100]"
          @size-change="handleSizeChange"
          @current-change="handleCurrentChange"
        />
      </div>
    </el-card>
  </div>
</template>

<script setup lang="ts">
import { dateColumn } from '@/utils/tableDate'
import TablePagination from '@/components/TablePagination.vue'
import { ref, reactive, onMounted } from 'vue'
import api, { isRequestCanceled } from '@/api'
import { ElMessage } from 'element-plus'
import { normalizeCollectionResponse } from '@/utils/collectionPayload'
import { getErrorMessage } from '@/utils/errorHelper'
import { useTablePagination } from '@/composables/useTablePagination'
import type { OperationLog } from '@/types'

const loading = ref(false)
const logList = ref<OperationLog[]>([])
const logsError = ref('')
const filters = reactive({ operator: '', action: '', dateRange: null as string[] | null })

// 日期范围限制最大90天，且不能选择未来日期
const MAX_DATE_RANGE_DAYS = 90
const disabledDate = (date: Date) => {
  // 不能选择未来日期
  if (date.getTime() > Date.now()) return true
  // 如果已选了起始日期，限制结束日期在90天内
  if (filters.dateRange && filters.dateRange[0]) {
    const start = new Date(filters.dateRange[0]).getTime()
    const maxEnd = start + MAX_DATE_RANGE_DAYS * 24 * 3600 * 1000
    return date.getTime() < start || date.getTime() > maxEnd
  }
  return false
}

const {
  pagination,
  buildParams,
  handleSizeChange,
  handleCurrentChange,
  handleSearch,
  handleReset,
} = useTablePagination(fetchLogs, {
  filters,
  defaultFilters: { operator: '', action: '', dateRange: null },
  beforeSearch: () => {
    filters.operator = filters.operator.trim()
    if (filters.operator.length > 50) {
      ElMessage.warning('操作人名称过长')
      return false
    }
  },
})

const actionMap: Record<string, { label: string; type: string }> = {
  login: { label: '登录', type: 'info' },
  ban_user: { label: '封禁用户', type: 'danger' },
  unban_user: { label: '解封用户', type: 'success' },
  delete_content: { label: '删除内容', type: 'danger' },
  approve: { label: '审核通过', type: 'success' },
  reject: { label: '审核拒绝', type: 'warning' },
  config: { label: '修改配置', type: 'primary' },
  handle_report: { label: '处理举报', type: 'warning' },
  broadcast: { label: '发送广播', type: 'primary' },
  sensitive_add: { label: '新增敏感词', type: 'warning' },
  sensitive_update: { label: '更新敏感词', type: 'info' },
  sensitive_delete: { label: '删除敏感词', type: 'danger' },
  user_status: { label: '更新状态', type: 'info' },
}

const getActionLabel = (action: string) => actionMap[action]?.label || action
const getActionType = (action: string) => actionMap[action]?.type || 'info'

const getLogOperator = (row: OperationLog) => String(row.operator || row.admin_id || '系统')

const getOperatorMeta = (row: OperationLog) => {
  const ip = row.ip?.toString().trim()
  return ip ? `来源 ${ip}` : '后台操作员'
}

const getLogTarget = (row: OperationLog) => {
  const target = row.target?.toString().trim()
  if (target) return target

  const targetType = row.target_type?.toString().trim()
  const targetId = row.target_id?.toString().trim()
  if (!targetType) return '系统范围'
  return targetId ? `${targetType} · ${targetId}` : targetType
}

const getLogDetail = (row: OperationLog) => {
  const detail = row.detail?.toString().trim() || row.details?.toString().trim()
  return detail || '未提供额外详情'
}

async function fetchLogs() {
  loading.value = true
  logsError.value = ''
  try {
    const { dateRange, ...rest } = { ...filters }
    const extra: Record<string, unknown> = { ...rest }
    if (typeof filters.operator === 'string' && filters.operator.trim() !== '') {
      extra.admin_id = filters.operator
    }
    if (dateRange?.length === 2) {
      extra.start_date = dateRange[0]
      extra.end_date = dateRange[1]
    }
    const params = buildParams(extra)
    const res = await api.getOperationLogs(params)
    const { items, total } = normalizeCollectionResponse<OperationLog>(res.data, ['logs'], {
      requireExplicitTotal: true,
    })
    logList.value = items
    pagination.total = total
  } catch (e) {
    if (isRequestCanceled(e)) return
    const message = getErrorMessage(e, '获取操作日志失败')
    logsError.value = message
    ElMessage.error(message)
  } finally {
    loading.value = false
  }
}

onMounted(() => fetchLogs())
</script>

<style scoped>
.log-operator span {
  display: block;
  font-size: 12px;
  color: var(--hl-ink-soft);
}
</style>
