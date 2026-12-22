<!--
  内容管理页面 -- 石头与纸船的查看、筛选、删除

  功能：
  - 按类型（石头/纸船）、状态（已发布/待审核/已删除）、关键词筛选
  - 关键词输入 300ms 防抖，减少无效请求
  - 删除操作强制输入原因（>=5字），根据内容类型调用不同 API
  - 内容详情弹窗展示完整文本
-->

<template>
  <div class="content-page ops-page ops-page--compact">
    <el-card shadow="never" class="table-card ops-table-card">
      <el-alert
        v-if="contentError"
        :title="contentError"
        type="warning"
        :closable="false"
        show-icon
        class="ops-inline-alert"
      />

      <div class="ops-soft-toolbar">
        <el-form :model="filters" inline aria-label="内容筛选" @submit.prevent="handleSearch">
          <el-form-item label="类型">
            <el-select v-model="filters.type" placeholder="全部" clearable>
              <el-option label="石头" value="stone" />
              <el-option label="纸船" value="boat" />
            </el-select>
          </el-form-item>
          <el-form-item label="状态">
            <el-select v-model="filters.status" placeholder="全部" clearable>
              <el-option label="已发布" value="published" />
              <el-option label="待审核" value="pending" />
              <el-option label="已删除" value="deleted" />
            </el-select>
          </el-form-item>
          <el-form-item label="关键词">
            <el-input
              v-model="filters.keyword"
              placeholder="搜索内容"
              clearable
              @input="onKeywordInput"
            />
          </el-form-item>
          <el-form-item>
            <el-button type="primary" @click="handleSearch"> 搜索 </el-button>
            <el-button @click="handleReset"> 重置 </el-button>
          </el-form-item>
        </el-form>
      </div>

      <el-table v-loading="loading" :data="contentList" aria-label="内容列表">
        <el-table-column label="类型" width="80">
          <template #default="{ row }">
            <el-tag :type="row.type === 'stone' ? 'primary' : 'success'" size="small">
              {{ row.type === 'stone' ? '石头' : '纸船' }}
            </el-tag>
          </template>
        </el-table-column>
        <el-table-column label="内容" min-width="255" prop="content" show-overflow-tooltip />
        <el-table-column label="作者" width="138" show-overflow-tooltip
          ><template #default="{ row }">{{
            row.user?.nickname || '匿名'
          }}</template></el-table-column
        >
        <el-table-column label="状态" width="100">
          <template #default="{ row }">
            <el-tag :type="getStatusType(row.status)" size="small">
              {{ getStatusLabel(row.status) }}
            </el-tag>
          </template>
        </el-table-column>
        <el-table-column
          label="发布时间"
          prop="created_at"
          :formatter="dateColumn"
          width="166"
        /><el-table-column label="操作" width="150" fixed="right">
          <template #default="{ row }">
            <el-button type="primary" link @click="viewContent(row)"> 查看 </el-button>
            <el-button type="danger" link @click="deleteContent(row)"> 删除 </el-button>
          </template>
        </el-table-column>
        <template #empty>
          <el-empty
            :description="contentError ? '内容暂未刷新出来' : '暂无内容数据'"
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

    <!-- 内容详情弹窗 -->
    <el-dialog
      v-model="detailVisible"
      title="内容详情"
      width="600px"
      aria-labelledby="content-detail-title"
    >
      <div v-if="currentContent">
        <el-descriptions :column="2" border>
          <el-descriptions-item label="ID">
            {{ currentContent.id }}
          </el-descriptions-item>
          <el-descriptions-item label="类型">
            {{ currentContent.type === 'stone' ? '石头' : '纸船' }}
          </el-descriptions-item>
          <el-descriptions-item label="作者">
            {{ currentContent.user?.nickname || '匿名' }}
          </el-descriptions-item>
          <el-descriptions-item label="状态">
            {{ getStatusLabel(currentContent.status) }}
          </el-descriptions-item>
          <el-descriptions-item label="发布时间" :span="2">
            {{ currentContent.created_at }}
          </el-descriptions-item>
          <el-descriptions-item label="内容" :span="2">
            <div class="detail-content">
              {{ currentContent.content }}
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
import { ref, reactive, onMounted, onUnmounted } from 'vue'
import { ElMessage } from 'element-plus'
import api, { isRequestCanceled } from '@/api'
import { normalizeContentCollection, sortByCreatedAtDesc } from '@/utils/adminPayload'
import { getErrorMessage } from '@/utils/errorHelper'
import { useTablePagination } from '@/composables/useTablePagination'
import type { ContentItem } from '@/types'

const loading = ref(false)
const contentList = ref<ContentItem[]>([])
const detailVisible = ref(false)
const currentContent = ref<ContentItem | null>(null)
const contentError = ref('')

// 搜索关键词输入防抖，避免每次按键都触发请求
let keywordDebounceTimer: ReturnType<typeof setTimeout> | null = null
const onKeywordInput = () => {
  if (keywordDebounceTimer) clearTimeout(keywordDebounceTimer)
  keywordDebounceTimer = setTimeout(() => {
    handleSearch()
  }, 300)
}
onUnmounted(() => {
  if (keywordDebounceTimer) clearTimeout(keywordDebounceTimer)
})

const filters = reactive({
  type: '',
  status: '',
  keyword: '',
})

const {
  pagination,
  buildParams,
  handleSizeChange,
  handleCurrentChange,
  handleSearch,
  handleReset,
} = useTablePagination(fetchContent, {
  filters,
  defaultFilters: { type: '', status: '', keyword: '' },
  beforeSearch: () => {
    filters.keyword = filters.keyword.trim()
    if (filters.keyword.length > 100) {
      ElMessage.warning('搜索关键词过长，请精简后重试')
      return false
    }
  },
})

/** 内容状态 → el-tag type 映射 */
const getStatusType = (status: string) => {
  const map: Record<string, string> = {
    published: 'success',
    pending: 'warning',
    deleted: 'danger',
  }
  return map[status] || 'info'
}

/** 内容状态 → 中文标签映射 */
const getStatusLabel = (status: string) => {
  const map: Record<string, string> = { published: '已发布', pending: '待审核', deleted: '已删除' }
  return map[status] || status
}

/**
 * 拉取内容列表，兼容后端 stones/boats/list 三种响应字段名。
 * 统一映射为前端 ContentItem 结构。
 */
async function fetchContent() {
  loading.value = true
  try {
    const params = buildParams({
      type: filters.type,
      status: filters.status,
      keyword: filters.keyword,
    })

    if (filters.type === 'boat') {
      const boatParams = { ...params }
      delete boatParams.type
      const res = await api.getBoats(boatParams)
      const { items, total } = normalizeContentCollection(res.data, 'boat', ['boats'])
      contentList.value = sortByCreatedAtDesc(items)
      pagination.total = total
      contentError.value = ''
      return
    }

    if (filters.type === 'stone') {
      const stoneParams = { ...params }
      delete stoneParams.type
      const res = await api.getStones(stoneParams)
      const { items, total } = normalizeContentCollection(res.data, 'stone', ['stones'])
      contentList.value = sortByCreatedAtDesc(items)
      pagination.total = total
      contentError.value = ''
      return
    }

    const res = await api.getContents(params)
    const { items, total } = normalizeContentCollection(res.data, undefined, ['contents'])
    contentList.value = sortByCreatedAtDesc(items)
    pagination.total = total
    contentError.value = ''
  } catch (e) {
    if (isRequestCanceled(e)) return
    const message = getErrorMessage(e, '获取内容列表失败')
    contentError.value = message
    ElMessage.error(message)
  } finally {
    loading.value = false
  }
}

/** 打开内容详情弹窗 */
const viewContent = (row: ContentItem) => {
  currentContent.value = row
  detailVisible.value = true
}

/**
 * 删除内容，需输入原因（>=5字）。
 */
const deleteContent = async (row: { id: string; type: 'boat' | 'stone' }) => {
  const reason = await promptReason('删除内容', '删除', 5)
  if (!reason) return

  try {
    await api.deleteContent(row.id, reason, row.type)
    ElMessage.success('删除成功')
    fetchContent()
  } catch (e) {
    ElMessage.error(getErrorMessage(e, '删除失败'))
  }
}

onMounted(() => {
  fetchContent()
})
</script>

<style lang="scss" scoped>
.content-page {
  .detail-content {
    color: var(--m3-on-surface);
    white-space: pre-wrap;
    line-height: 1.6;
  }
}
</style>
