<!--
  敏感词（敏感词管理）页面

  功能：
  - 敏感词列表展示，支持按关键词搜索和分页
  - 新增敏感词：填写词条、风险等级（low/medium/high/critical）、处置策略
  - 编辑敏感词：弹窗修改词条属性
  - 删除敏感词：二次确认后删除
  - 风险等级以不同颜色 tag 区分，便于快速识别
-->

<template>
  <div class="sensitive-words-page ops-page ops-page--compact">
    <el-card shadow="never" class="table-card ops-table-card">
      <div class="ops-soft-toolbar">
        <div class="ops-soft-actions">
          <el-form :model="filters" inline aria-label="敏感词筛选" @submit.prevent="handleSearch">
            <el-form-item label="关键词">
              <el-input v-model="filters.keyword" placeholder="搜索敏感词" clearable />
            </el-form-item>
            <el-form-item label="级别">
              <el-select v-model="filters.level" placeholder="全部" clearable>
                <el-option label="低" value="low" />
                <el-option label="中" value="medium" />
                <el-option label="高" value="high" />
              </el-select>
            </el-form-item>
            <el-form-item>
              <el-button type="primary" @click="handleSearch"> 搜索 </el-button>
              <el-button @click="handleReset"> 重置 </el-button>
            </el-form-item>
          </el-form>
          <el-button type="primary" @click="showAddDialog"> 添加敏感词 </el-button>
        </div>
      </div>

      <el-alert v-if="wordsError" class="ops-inline-alert" type="error" :closable="false" show-icon>
        <template #title>敏感词加载失败</template>
        <template #default>
          <div class="ops-inline-alert__body">
            <span>{{ wordsError }}</span>
            <el-button type="danger" link @click="fetchWords">重新加载</el-button>
          </div>
        </template>
      </el-alert>

      <div v-if="selectedWords.length > 0" class="batch-bar">
        <span>已选 {{ selectedWords.length }} 项</span>
        <el-popconfirm title="确定批量删除选中的敏感词？" @confirm="handleBatchDelete">
          <template #reference>
            <el-button type="danger" size="small"> 批量删除 </el-button>
          </template>
        </el-popconfirm>
      </div>

      <el-table
        ref="tableRef"
        v-loading="loading"
        :data="wordList"
        aria-label="敏感词列表"
        @selection-change="handleSelectionChange"
      >
        <el-table-column type="selection" width="45" :selectable="canSelect" />
        <el-table-column prop="id" label="ID" width="80" />
        <el-table-column prop="word" label="敏感词" min-width="150" />
        <el-table-column label="级别" width="100">
          <template #default="{ row }">
            <el-tag :type="getLevelType(row.level)" size="small">
              {{ getLevelLabel(row.level) }}
            </el-tag>
          </template>
        </el-table-column>
        <el-table-column prop="action" label="处置策略" width="120">
          <template #default="{ row }">
            {{ getActionLabel(row.action) }}
          </template>
        </el-table-column>
        <el-table-column prop="created_at" :formatter="dateColumn" label="添加时间" width="180" />
        <el-table-column label="操作" width="150" fixed="right">
          <template #default="{ row }">
            <el-button type="primary" link @click="showEditDialog(row)"> 编辑 </el-button>
            <el-popconfirm title="确定删除此敏感词？" @confirm="handleDelete(row)">
              <template #reference>
                <el-button type="danger" link> 删除 </el-button>
              </template>
            </el-popconfirm>
          </template>
        </el-table-column>
        <template #empty>
          <el-empty :description="emptyDescription" :image-size="88" />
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

    <!-- 添加/编辑弹窗 -->
    <el-dialog
      v-model="dialogVisible"
      :title="isEdit ? '编辑敏感词' : '添加敏感词'"
      width="450px"
      aria-labelledby="sensitive-word-dialog-title"
    >
      <el-form ref="formRef" :model="form" :rules="rules" label-width="80px">
        <el-form-item label="敏感词" prop="word">
          <el-input v-model="form.word" placeholder="请输入敏感词" maxlength="50" show-word-limit />
        </el-form-item>
        <el-form-item label="级别" prop="level">
          <el-select v-model="form.level" style="width: 100%">
            <el-option label="低 - 仅记录" value="low" />
            <el-option label="中 - 审慎处理" value="medium" />
            <el-option label="高 - 拦截发布" value="high" />
          </el-select>
        </el-form-item>
        <el-form-item label="处置" prop="action">
          <el-select v-model="form.action" style="width: 100%">
            <el-option label="拦截" value="block" />
            <el-option label="放行" value="allow" />
          </el-select>
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="dialogVisible = false"> 取消 </el-button>
        <el-button
          type="primary"
          :loading="submitting"
          :disabled="!hasFormChanged"
          @click="handleSubmit"
        >
          确定
        </el-button>
      </template>
    </el-dialog>
  </div>
</template>

<script setup lang="ts">
import { dateColumn } from '@/utils/tableDate'
import TablePagination from '@/components/TablePagination.vue'
import { ref, reactive, computed, onMounted } from 'vue'
import { ElMessage } from 'element-plus'
import type { FormInstance, TableInstance } from 'element-plus'
import api, { isRequestCanceled } from '@/api'
import { normalizeCollectionResponse, normalizePayloadRecord } from '@/utils/collectionPayload'
import { pickBoolean, pickNumber, pickString } from '@/utils/adminPayload'
import { getErrorMessage } from '@/utils/errorHelper'
import { useTablePagination } from '@/composables/useTablePagination'
import type { SensitiveWord } from '@/types'

type SensitiveWordRow = SensitiveWord & {
  action?: string
}

const loading = ref(false)
const submitting = ref(false)
const wordList = ref<SensitiveWordRow[]>([])
const wordsError = ref('')
const dialogVisible = ref(false)
const isEdit = ref(false)
const formRef = ref<FormInstance | null>(null)
const tableRef = ref<TableInstance | null>(null)
const currentId = ref<string | number | null>(null)

// 批量选中，最多100条
const MAX_BATCH_SIZE = 100
const selectedWords = ref<Array<{ id: string | number }>>([])

const handleSelectionChange = (rows: Array<{ id: string | number }>) => {
  if (rows.length > MAX_BATCH_SIZE) {
    ElMessage.warning(`批量操作最多选择 ${MAX_BATCH_SIZE} 条`)
    // 只保留前100条，取消多余的勾选
    const kept = rows.slice(0, MAX_BATCH_SIZE)
    selectedWords.value = kept
    // 通过 tableRef 同步表格勾选状态
    const table = tableRef.value
    if (table) {
      table.clearSelection()
      kept.forEach((row) => table.toggleRowSelection(row, true))
    }
    return
  }
  selectedWords.value = rows
}

// 已达上限时禁止勾选更多行
const canSelect = () => {
  return selectedWords.value.length < MAX_BATCH_SIZE
}

const handleBatchDelete = async () => {
  if (selectedWords.value.length === 0) return
  submitting.value = true
  try {
    await Promise.all(selectedWords.value.map((w) => api.deleteSensitiveWord(w.id)))
    ElMessage.success(`成功删除 ${selectedWords.value.length} 条敏感词`)
    selectedWords.value = []
    fetchWords()
  } catch (e) {
    ElMessage.error(getErrorMessage(e, '批量删除失败'))
  } finally {
    submitting.value = false
  }
}

const filters = reactive({ keyword: '', level: '' })
const {
  pagination,
  buildParams,
  handleSizeChange,
  handleCurrentChange,
  handleSearch,
  handleReset,
} = useTablePagination(fetchWords, {
  filters,
  defaultFilters: { keyword: '', level: '' },
  beforeSearch: () => {
    filters.keyword = filters.keyword.trim()
    if (filters.keyword.length > 50) {
      ElMessage.warning('搜索关键词过长')
      return false
    }
  },
})
const form = reactive({ word: '', level: 'medium', action: 'block' })
// 保存编辑前的原始值，用于变更检测
const originalForm = reactive({ word: '', level: 'medium', action: 'block' })
const hasFormChanged = computed(() => {
  if (!isEdit.value) return true // 新增模式始终允许提交
  return (
    form.word !== originalForm.word ||
    form.level !== originalForm.level ||
    form.action !== originalForm.action
  )
})
const rules = {
  word: [{ required: true, message: '请输入敏感词', trigger: 'blur' }],
  level: [{ required: true, message: '请选择级别', trigger: 'change' }],
  action: [{ required: true, message: '请选择处置策略', trigger: 'change' }],
}

const getLevelType = (level: string) =>
  ({ low: 'info', medium: 'warning', high: 'danger' })[level] || 'info'
const getLevelLabel = (level: string) => ({ low: '低', medium: '中', high: '高' })[level] || level
const getActionLabel = (action?: string) =>
  ({ allow: '放行', block: '拦截' })[action || 'block'] || '拦截'
const emptyDescription = computed(() =>
  wordsError.value ? '敏感词加载失败，请重试' : '当前筛选下暂无敏感词',
)

const normalizeSensitiveLevel = (payload: Record<string, unknown>) => {
  const level = pickString(payload, ['level'])
  if (level) return level

  const numericLevel = pickNumber(payload, ['level'])
  if ((numericLevel ?? 0) >= 3) return 'high'
  if (numericLevel === 2) return 'medium'
  return 'low'
}

const normalizeSensitiveAction = (payload: Record<string, unknown>) => {
  const action = pickString(payload, ['action'])
  if (action) return action
  const isActive = pickBoolean(payload, ['is_active'])
  return isActive === false ? 'allow' : 'block'
}

const normalizeSensitiveWord = (item: unknown): SensitiveWordRow => {
  const payload = normalizePayloadRecord(item)
  const action = normalizeSensitiveAction(payload)

  return {
    id: pickNumber(payload, ['id']) ?? pickString(payload, ['id']) ?? '',
    word: pickString(payload, ['word']) ?? '',
    level: normalizeSensitiveLevel(payload),
    category: pickString(payload, ['category']) ?? 'general',
    action,
    replacement: getActionLabel(action),
    created_at: pickString(payload, ['created_at', 'createdAt']) ?? '',
    updated_at: pickString(payload, ['updated_at', 'updatedAt']) ?? '',
  }
}

async function fetchWords() {
  loading.value = true
  wordsError.value = ''
  try {
    const res = await api.getSensitiveWords(buildParams(filters))
    const { items, total } = normalizeCollectionResponse<unknown>(res.data, ['words'], {
      requireExplicitTotal: true,
    })
    wordList.value = items.map((item) => normalizeSensitiveWord(item))
    pagination.total = total
  } catch (e) {
    if (isRequestCanceled(e)) return
    const message = getErrorMessage(e, '获取敏感词列表失败')
    wordsError.value = message
    ElMessage.error(message)
  } finally {
    loading.value = false
  }
}

const showAddDialog = () => {
  isEdit.value = false
  currentId.value = null
  Object.assign(form, { word: '', level: 'medium', action: 'block' })
  Object.assign(originalForm, { word: '', level: 'medium', action: 'block' })
  dialogVisible.value = true
}

const showEditDialog = (row: SensitiveWordRow) => {
  isEdit.value = true
  currentId.value = row.id
  const values = { word: row.word, level: row.level, action: row.action || 'block' }
  Object.assign(form, values)
  Object.assign(originalForm, values) // 记录原始值用于变更检测
  dialogVisible.value = true
}

const handleSubmit = async () => {
  const formInstance = formRef.value
  if (!formInstance) return
  const valid = await formInstance.validate().then(
    () => true,
    () => false,
  )
  if (!valid) return
  submitting.value = true
  try {
    const payload = { word: form.word, level: form.level, action: form.action }
    if (isEdit.value) {
      if (currentId.value == null) throw new Error('缺少敏感词 ID')
      await api.updateSensitiveWord(currentId.value, payload)
      ElMessage.success('更新成功')
    } else {
      await api.addSensitiveWord(payload)
      ElMessage.success('添加成功')
    }
    dialogVisible.value = false
    fetchWords()
  } catch (e) {
    ElMessage.error(getErrorMessage(e, '操作失败'))
  } finally {
    submitting.value = false
  }
}

const handleDelete = async (row: { id: number }) => {
  try {
    await api.deleteSensitiveWord(row.id)
    ElMessage.success('删除成功')
    fetchWords()
  } catch (e) {
    ElMessage.error(getErrorMessage(e, '删除失败'))
  }
}

onMounted(() => fetchWords())
</script>

<style lang="scss" scoped>
.sensitive-words-page {
  .batch-bar {
    display: flex;
    align-items: center;
    gap: 12px;
    margin-bottom: 8px;
    padding: 8px 10px;
    border: 1px solid #fed7aa;
    background: #fff7ed;
    border-radius: 6px;
    font-size: 12px;
    color: #9a3412;
  }

  .ops-inline-alert {
    margin-bottom: 8px;
  }

  .ops-inline-alert__body {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 12px;
  }

  .pagination-wrapper {
    display: flex;
    justify-content: flex-end;
  }
}
</style>
