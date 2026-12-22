<!--
  求助处理（举报管理）页面

  功能：
  - 举报列表展示：举报人、目标类型（石头/纸船/用户）、原因、内容预览、状态
  - 处理操作：approve（确认违规）/ reject（驳回举报）/ dismiss（忽略）
  - 处理时可附加备注说明
  - 支持按状态筛选和分页浏览
-->

<template>
  <div class="reports-page ops-page ops-page--compact">
    <el-card shadow="never" class="table-card ops-table-card">
      <el-alert
        v-if="reportsError"
        :title="reportsError"
        type="warning"
        :closable="false"
        show-icon
        class="ops-inline-alert"
      />

      <div class="ops-soft-toolbar">
        <el-form :model="filters" inline aria-label="举报筛选" @submit.prevent="handleSearch">
          <el-form-item label="状态">
            <el-select v-model="filters.status" placeholder="全部" clearable>
              <el-option label="待处理" value="pending" />
              <el-option label="已处理" value="handled" />
              <el-option label="已忽略" value="ignored" />
            </el-select>
          </el-form-item>
          <el-form-item label="类型">
            <el-select v-model="filters.type" placeholder="全部" clearable>
              <el-option label="垃圾信息" value="spam" />
              <el-option label="骚扰辱骂" value="harassment" />
              <el-option label="不当内容" value="inappropriate" />
              <el-option label="暴力内容" value="violence" />
              <el-option label="其他" value="other" />
            </el-select>
          </el-form-item>
          <el-form-item>
            <el-button type="primary" @click="handleSearch"> 搜索 </el-button>
            <el-button @click="handleReset"> 重置 </el-button>
          </el-form-item>
        </el-form>
      </div>

      <el-table v-loading="loading" :data="reportList" aria-label="举报列表">
        <el-table-column prop="id" label="ID" width="100" />
        <el-table-column label="举报类型" width="100">
          <template #default="{ row }">
            <el-tag size="small" :color="getTypeColor(row.type)" style="border: none; color: #fff">
              {{ getTypeLabel(row.type) }}
            </el-tag>
          </template>
        </el-table-column>
        <el-table-column label="举报原因" min-width="200">
          <template #default="{ row }">
            {{ row.reason }}
          </template>
        </el-table-column>
        <el-table-column label="被举报内容" min-width="200">
          <template #default="{ row }">
            {{ row.target_content?.substring(0, 50)
            }}{{ row.target_content?.length > 50 ? '...' : '' }}
          </template>
        </el-table-column>
        <el-table-column label="状态" width="100">
          <template #default="{ row }">
            <el-tag :type="getStatusType(row.status)" size="small">
              {{ getStatusLabel(row.status) }}
            </el-tag>
          </template>
        </el-table-column>
        <el-table-column prop="created_at" :formatter="dateColumn" label="举报时间" width="180" />
        <el-table-column label="操作" width="200" fixed="right">
          <template #default="{ row }">
            <template v-if="row.status === 'pending'">
              <el-button type="success" link @click="handleReport(row, 'handled')">
                处理
              </el-button>
              <el-button type="info" link @click="handleReport(row, 'ignored')"> 忽略 </el-button>
            </template>
            <span v-else class="handled-text">—</span>
          </template>
        </el-table-column>
        <template #empty>
          <el-empty
            :description="reportsError ? '举报列表暂未刷新出来' : '暂无举报数据'"
            :image-size="88"
          />
        </template>
      </el-table>

      <div class="pagination-wrapper">
        <TablePagination
          :pagination="pagination"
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
import { ElMessage, ElMessageBox } from 'element-plus'
import api, { isRequestCanceled } from '@/api'
import { normalizeCollectionResponse } from '@/utils/collectionPayload'
import { getErrorMessage } from '@/utils/errorHelper'
import { useTablePagination } from '@/composables/useTablePagination'
import type { Report } from '@/types'

const loading = ref(false)
const reportList = ref<Report[]>([])
const reportsError = ref('')

const filters = reactive({
  status: '',
  type: '',
})

const {
  pagination,
  buildParams,
  handleSizeChange,
  handleCurrentChange,
  handleSearch,
  handleReset,
} = useTablePagination(fetchReports, {
  filters,
  defaultFilters: { status: '', type: '' },
})

const getTypeLabel = (type: string) => {
  const map: Record<string, string> = {
    spam: '垃圾信息',
    harassment: '骚扰辱骂',
    inappropriate: '不当内容',
    violence: '暴力内容',
    other: '其他',
  }
  return map[type] || type
}

const getTypeColor = (type: string) => {
  const map: Record<string, string> = {
    spam: '#909399',
    harassment: '#E07A5F',
    inappropriate: '#F2CC8F',
    violence: '#E6A23C',
    other: '#81B29A',
  }
  return map[type] || '#909399'
}

const getStatusType = (status: string) => {
  const map: Record<string, string> = { pending: 'warning', handled: 'success', ignored: 'info' }
  return map[status] || 'info'
}

const getStatusLabel = (status: string) => {
  const map: Record<string, string> = { pending: '待处理', handled: '已处理', ignored: '已忽略' }
  return map[status] || status
}

async function fetchReports() {
  loading.value = true
  try {
    const res = await api.getReports(buildParams(filters))
    const { items, total } = normalizeCollectionResponse<Report>(res.data, ['reports'], {
      requireExplicitTotal: true,
    })
    reportList.value = items
    pagination.total = total
    reportsError.value = ''
  } catch (e) {
    if (isRequestCanceled(e)) return
    const message = getErrorMessage(e, '获取举报列表失败')
    reportsError.value = message
    ElMessage.error(message)
  } finally {
    loading.value = false
  }
}

const handleReport = async (row: { id: string; status: string }, action: string) => {
  const actionText = action === 'handled' ? '处理' : '忽略'

  try {
    await ElMessageBox.confirm(`确定要${actionText}此举报吗？`, '确认', {
      confirmButtonText: '确定',
      cancelButtonText: '取消',
      type: 'warning',
    })
  } catch {
    return // 用户取消
  }

  try {
    await api.handleReport(row.id, { action, note: `管理员${actionText}` })
    ElMessage.success(actionText + '成功')
    fetchReports()
  } catch (e) {
    ElMessage.error(getErrorMessage(e, `${actionText}失败`))
  }
}

onMounted(() => {
  fetchReports()
})
</script>
