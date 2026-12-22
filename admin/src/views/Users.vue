<!--
  用户关怀（用户管理）页面

  功能：
  - 按用户ID、昵称（300ms 防抖）、状态筛选用户列表
  - 用户详情弹窗展示完整信息
  - 封禁操作需输入原因，解封需二次确认
  - 输入校验：用户ID 最长 64 字符，昵称最长 50 字符
-->

<template>
  <div class="users-page ops-page ops-page--compact">
    <el-card shadow="never" class="table-card ops-table-card">
      <el-alert
        v-if="usersError"
        :title="usersError"
        type="warning"
        :closable="false"
        show-icon
        class="ops-inline-alert"
      />

      <div class="ops-soft-toolbar">
        <el-form :model="filters" inline aria-label="用户筛选" @submit.prevent="handleSearch">
          <el-form-item label="用户ID">
            <el-input v-model="filters.userId" placeholder="请输入用户ID" clearable />
          </el-form-item>
          <el-form-item label="昵称">
            <el-input
              v-model="filters.nickname"
              placeholder="请输入昵称"
              clearable
              @input="onSearchInput"
            />
          </el-form-item>
          <el-form-item label="状态">
            <el-select v-model="filters.status" placeholder="全部" clearable>
              <el-option label="正常" value="active" />
              <el-option label="已封禁" value="banned" />
            </el-select>
          </el-form-item>
          <el-form-item>
            <el-button type="primary" @click="handleSearch">
              <el-icon><Search /></el-icon>
              搜索
            </el-button>
            <el-button @click="handleReset">
              <el-icon><Refresh /></el-icon>
              重置
            </el-button>
          </el-form-item>
        </el-form>
      </div>

      <el-table v-loading="loading" :data="users" style="width: 100%" aria-label="用户列表">
        <el-table-column label="用户" min-width="200">
          <template #default="{ row }"
            ><div class="identity">
              <b>{{ getTravelerInitial(row) }}</b>
              <div>
                <strong>{{ row.nickname || '匿名用户' }}</strong
                ><small>{{ row.username || row.user_id }}</small>
              </div>
            </div></template
          >
        </el-table-column>
        <el-table-column label="石头" width="78" align="center"
          ><template #default="{ row }">{{ row.stones_count ?? 0 }}</template></el-table-column
        >
        <el-table-column label="纸船" width="78" align="center"
          ><template #default="{ row }">{{ row.boat_count ?? 0 }}</template></el-table-column
        >
        <el-table-column
          label="最近活跃"
          prop="last_active_at"
          :formatter="dateColumn"
          width="166"
        />
        <el-table-column label="注册时间" prop="created_at" :formatter="dateColumn" width="166" />
        <el-table-column label="状态" width="100">
          <template #default="{ row }">
            <el-tag :type="row.status === 'active' ? 'success' : 'danger'">
              {{ row.status === 'active' ? '正常' : '已封禁' }}
            </el-tag>
          </template>
        </el-table-column>
        <el-table-column label="操作" fixed="right" width="128">
          <template #default="{ row }">
            <el-button type="primary" link @click="handleViewDetail(row)"> 详情 </el-button>
            <el-button v-if="row.status === 'active'" type="danger" link @click="handleBan(row)">
              封禁
            </el-button>
            <el-button v-else type="success" link @click="handleUnban(row)"> 解封 </el-button>
          </template>
        </el-table-column>
        <template #empty>
          <el-empty
            :description="usersError ? '用户列表暂未刷新出来' : '当前没有符合条件的用户'"
            :image-size="88"
          />
        </template>
      </el-table>

      <div class="pagination-wrapper">
        <TablePagination
          :pagination="pagination"
          :sizes="[10, 20, 50, 100]"
          jumper
          @size-change="handleSizeChange"
          @current-change="handleCurrentChange"
        />
      </div>
    </el-card>

    <!-- 用户详情弹窗 -->
    <el-dialog
      v-model="detailVisible"
      title="用户详情"
      width="600px"
      aria-labelledby="user-detail-title"
    >
      <el-descriptions v-if="currentUser" :column="2" border>
        <el-descriptions-item label="用户ID">
          {{ currentUser.user_id }}
        </el-descriptions-item>
        <el-descriptions-item label="昵称">
          {{ currentUser.nickname }}
        </el-descriptions-item>
        <el-descriptions-item label="账号">
          {{ currentUser.username }}
        </el-descriptions-item>
        <el-descriptions-item label="状态">
          <el-tag :type="currentUser.status === 'active' ? 'success' : 'danger'">
            {{ currentUser.status === 'active' ? '正常' : '已封禁' }}
          </el-tag>
        </el-descriptions-item>
        <el-descriptions-item label="投石数">
          {{ currentUser.stones_count }}
        </el-descriptions-item>
        <el-descriptions-item label="纸船数">
          {{ currentUser.boat_count }}
        </el-descriptions-item>
        <el-descriptions-item label="注册时间">
          {{ currentUser.created_at }}
        </el-descriptions-item>
        <el-descriptions-item label="最后活跃">
          {{ currentUser.last_active_at }}
        </el-descriptions-item>
      </el-descriptions>

      <section
        v-if="currentUser"
        v-loading="advancedRecommendationsLoading"
        class="advanced-preview"
      >
        <div class="advanced-preview__header">
          <div>
            <strong>高级推荐链路预览</strong>
            <p>管理端直连高级推荐接口，核对真实算法产出与参考石头，不混入普通推荐结果。</p>
          </div>
          <el-button
            size="small"
            :loading="advancedRecommendationsLoading"
            @click="loadAdvancedRecommendations(currentUser.user_id, true)"
          >
            刷新推荐
          </el-button>
        </div>

        <div
          v-if="advancedChainMode || advancedReferenceStoneId || advancedReferenceSource"
          class="advanced-preview__meta"
        >
          <span v-if="advancedChainMode">{{ advancedChainMode }}</span>
          <span v-if="advancedReferenceStoneId">参考石头 {{ advancedReferenceStoneId }}</span>
          <span v-if="advancedReferenceSource">{{ advancedReferenceSource }}</span>
        </div>

        <el-alert
          v-if="advancedRecommendationsError"
          :title="advancedRecommendationsError"
          type="warning"
          :closable="false"
          show-icon
        />

        <el-empty
          v-if="!advancedRecommendationsLoading && !advancedRecommendations.length"
          :description="
            advancedRecommendationsError
              ? '高级推荐链路未返回可核对结果'
              : '当前高级算法没有产出可展示结果'
          "
        />

        <div v-else class="advanced-preview__list">
          <article
            v-for="item in advancedRecommendations"
            :key="item.stone_id"
            class="advanced-preview__item"
          >
            <div class="advanced-preview__item-head">
              <div class="advanced-preview__chips">
                <span class="advanced-preview__chip is-algorithm">
                  {{ formatAlgorithmLabel(item.algorithm) }}
                </span>
                <span class="advanced-preview__chip is-score">
                  {{ formatRecommendationScore(item.score) }}
                </span>
              </div>
              <small>{{ item.author_name || item.author_id || '未知作者' }}</small>
            </div>

            <p class="advanced-preview__content">{{ item.content || '暂无内容预览' }}</p>
            <p v-if="item.reason" class="advanced-preview__reason">{{ item.reason }}</p>

            <div class="advanced-preview__metrics">
              <span v-if="item.semantic_score != null"
                >语义 {{ formatMetricScore(item.semantic_score) }}</span
              >
              <span v-if="item.trajectory_score != null"
                >轨迹 {{ formatMetricScore(item.trajectory_score) }}</span
              >
              <span v-if="item.temporal_score != null"
                >时序 {{ formatMetricScore(item.temporal_score) }}</span
              >
              <span v-if="item.diversity_score != null"
                >多样 {{ formatMetricScore(item.diversity_score) }}</span
              >
              <span>涟漪 {{ Number(item.ripple_count || 0) }}</span>
            </div>
          </article>
        </div>
      </section>
    </el-dialog>
  </div>
</template>

<script setup lang="ts">
import { dateColumn } from '@/utils/tableDate'
import TablePagination from '@/components/TablePagination.vue'
import { promptReason } from '@/utils/promptReason'
import { ref, reactive, onMounted, onUnmounted } from 'vue'
import { ElMessage, ElMessageBox } from 'element-plus'
import { Refresh, Search } from '@element-plus/icons-vue'
import api, { isRequestCanceled } from '@/api'
import { normalizeCollectionResponse, normalizePayloadRecord } from '@/utils/collectionPayload'
import { getErrorMessage } from '@/utils/errorHelper'
import { useTablePagination } from '@/composables/useTablePagination'
import type { AdvancedRecommendationItem, User } from '@/types'

const loading = ref(false)
const users = ref<User[]>([])
const detailVisible = ref(false)
const currentUser = ref<User | null>(null)
const usersError = ref('')
const advancedRecommendationsLoading = ref(false)
const advancedRecommendations = ref<AdvancedRecommendationItem[]>([])
const advancedRecommendationsError = ref('')
const advancedChainMode = ref('')
const advancedReferenceStoneId = ref('')
const advancedReferenceSource = ref('')

const advancedResponseAlgorithms = new Set(['emotion_resonance_hybrid', 'multi_armed_bandit_mmr'])

// 搜索输入防抖，昵称输入 300ms 后自动触发搜索
let searchDebounceTimer: ReturnType<typeof setTimeout> | null = null
const onSearchInput = () => {
  if (searchDebounceTimer) clearTimeout(searchDebounceTimer)
  searchDebounceTimer = setTimeout(() => {
    handleSearch()
  }, 300)
}
onUnmounted(() => {
  if (searchDebounceTimer) clearTimeout(searchDebounceTimer)
})

const defaultFilters = {
  userId: '',
  nickname: '',
  status: '',
}

const filters = reactive({ ...defaultFilters })

const getTravelerInitial = (user: User) => {
  const source = (user.nickname || user.username || user.user_id || '旅').trim()
  return source.charAt(0).toUpperCase()
}

const formatAlgorithmLabel = (value?: string) => {
  switch (value) {
    case 'emotion_temporal_resonance':
      return '四维共鸣'
    case 'emotion_resonance_hybrid':
      return '混合共鸣'
    case 'user_cf':
      return '同频用户'
    case 'item_cf':
      return '相似心声'
    case 'content_based':
      return '内容匹配'
    case 'graph_walk':
      return '关系扩散'
    case 'multi_armed_bandit_mmr':
      return '多路融合'
    default:
      return '未知算法'
  }
}

const formatRecommendationScore = (value?: number) => {
  const normalized = Number(value || 0)
  const score = normalized > 1 ? normalized : normalized * 100
  return `${Math.round(score)} 分`
}

const formatMetricScore = (value?: number) => `${Math.round(Number(value || 0) * 100)}`

const formatReferenceSource = (value: unknown) => {
  switch (String(value || '')) {
    case 'auto_latest_context':
      return '自动参考最近上下文'
    case 'explicit':
      return '显式参考石头'
    default:
      return String(value || '')
  }
}

const resetAdvancedRecommendations = () => {
  advancedRecommendations.value = []
  advancedRecommendationsError.value = ''
  advancedChainMode.value = ''
  advancedReferenceStoneId.value = ''
  advancedReferenceSource.value = ''
}

const loadAdvancedRecommendations = async (userId: string, showFeedback = false) => {
  advancedRecommendationsLoading.value = true
  resetAdvancedRecommendations()

  try {
    const res = await api.getAdminAdvancedRecommendations({ user_id: userId, limit: 6 })
    const { data, items } = normalizeCollectionResponse<AdvancedRecommendationItem>(res.data, [
      'recommendations',
    ])
    const normalized = normalizePayloadRecord(data)
    const responseAlgorithm = String(normalized.algorithm || '')
    const responseUserId = String(normalized.user_id || '')
    const referenceStoneId = String(normalized.reference_stone_id || '')
    const referenceSource = String(normalized.reference_source || '')

    if (!advancedResponseAlgorithms.has(responseAlgorithm)) {
      throw new Error('高级推荐响应缺少有效链路算法标识')
    }
    if (responseUserId !== userId) {
      throw new Error('高级推荐响应中的用户标识不匹配')
    }
    if (items.some((item) => !String(item.algorithm || '').trim())) {
      throw new Error('高级推荐条目缺少算法标识')
    }
    if (
      responseAlgorithm === 'emotion_resonance_hybrid' &&
      (!referenceStoneId || !referenceSource)
    ) {
      throw new Error('高级共鸣结果缺少参考石头元数据')
    }

    advancedRecommendations.value = items
    advancedChainMode.value = formatAlgorithmLabel(responseAlgorithm)
    advancedReferenceStoneId.value = referenceStoneId
    advancedReferenceSource.value = formatReferenceSource(referenceSource)
  } catch (e) {
    if (isRequestCanceled(e)) return
    const message = getErrorMessage(e, '加载高级推荐失败')
    advancedRecommendationsError.value = message
    if (showFeedback) {
      ElMessage.warning(message)
    }
  } finally {
    advancedRecommendationsLoading.value = false
  }
}

/**
 * 拉取用户列表，兼容后端两种响应格式：
 * - { data: { users, total } }
 * - { users, total }
 */
const fetchUsers = async () => {
  loading.value = true
  try {
    const extra: Record<string, unknown> = {}
    if (filters.userId) extra.user_id = filters.userId
    if (filters.nickname) extra.nickname = filters.nickname
    if (filters.status) extra.status = filters.status
    const params = buildParams(extra)

    const res = await api.getUsers(params)
    const { items, total } = normalizeCollectionResponse<User>(res.data, ['users'], {
      requireExplicitTotal: true,
    })
    users.value = items
    pagination.total = total
    usersError.value = ''
  } catch (e) {
    if (isRequestCanceled(e)) return
    const message = getErrorMessage(e, '获取用户列表失败')
    usersError.value = message
    ElMessage.error(message)
  } finally {
    loading.value = false
  }
}

const {
  pagination,
  buildParams,
  handleSizeChange,
  handleCurrentChange,
  handleSearch,
  handleReset,
} = useTablePagination(fetchUsers, {
  filters,
  defaultFilters,
  beforeSearch: () => {
    filters.userId = filters.userId.trim()
    filters.nickname = filters.nickname.trim()
    if (filters.userId.length > 64) {
      ElMessage.warning('用户ID过长，请检查输入')
      return false
    }
    if (filters.nickname.length > 50) {
      ElMessage.warning('昵称过长，请检查输入')
      return false
    }
  },
})

/** 查看用户详情 */
const handleViewDetail = (row: User) => {
  currentUser.value = row
  resetAdvancedRecommendations()
  detailVisible.value = true
  void loadAdvancedRecommendations(row.user_id)
}

/** 封禁用户，弹窗输入原因后调用后端接口 */
const handleBan = async (row: User) => {
  const reason = await promptReason('封禁用户', '封禁', 1)
  if (!reason) return

  try {
    await api.banUser(row.user_id, { reason })
    ElMessage.success('封禁成功')
    fetchUsers()
  } catch (e) {
    // 统一错误处理
    ElMessage.error(getErrorMessage(e, '封禁失败'))
  }
}

/** 解封用户，二次确认后调用后端接口 */
const handleUnban = async (row: User) => {
  try {
    await ElMessageBox.confirm('确定要解封该用户吗？', '解封用户', {
      confirmButtonText: '确定',
      cancelButtonText: '取消',
      type: 'warning',
    })
  } catch {
    return
  }

  try {
    await api.unbanUser(row.user_id)
    ElMessage.success('解封成功')
    fetchUsers()
  } catch (e) {
    // 统一错误处理
    ElMessage.error(getErrorMessage(e, '解封失败'))
  }
}

onMounted(() => {
  fetchUsers()
})
</script>

<style lang="scss" scoped>
.users-page {
  .identity {
    display: flex;
    align-items: center;
    gap: 12px;
  }
  .identity b {
    background: var(--hl-accent-soft);
    color: #096764;
    border-radius: 50%;
    width: 36px;
    line-height: 36px;
    text-align: center;
    flex: none;
  }
  .identity div {
    min-width: 0;
  }
  .identity strong,
  .identity small {
    display: block;
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
  }
  .identity strong {
    font-weight: 600;
  }
  .identity small {
    color: var(--hl-ink-soft);
    font-size: 12px;
    margin-top: 3px;
  }
  .advanced-preview {
    margin-top: 14px;
    display: grid;
    gap: 10px;
  }

  .advanced-preview__header {
    display: flex;
    align-items: flex-start;
    justify-content: space-between;
    gap: 10px;

    strong {
      display: block;
      color: var(--hl-ink);
      font-size: 14px;
      font-weight: 760;
    }

    p {
      margin-top: 4px;
      color: var(--hl-ink-soft);
      font-size: 12px;
      line-height: 1.5;
    }
  }

  .advanced-preview__meta {
    display: flex;
    flex-wrap: wrap;
    gap: 8px;

    span {
      display: inline-flex;
      align-items: center;
      min-height: 22px;
      padding: 0 8px;
      border-radius: 4px;
      background: #eff6ff;
      color: #1d4ed8;
      font-size: 11px;
      font-weight: 700;
      font-family: var(--hl-font-mono);
    }
  }

  .advanced-preview__list {
    display: grid;
    gap: 8px;
  }

  .advanced-preview__item {
    display: grid;
    gap: 8px;
    padding: 10px 12px;
    border-radius: 6px;
    background: #f8fafc;
    border: 1px solid #e2e8f0;
  }

  .advanced-preview__item-head {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 12px;

    small {
      color: var(--hl-ink-soft);
      font-size: 11px;
      line-height: 1.4;
    }
  }

  .advanced-preview__chips {
    display: flex;
    flex-wrap: wrap;
    gap: 8px;
  }

  .advanced-preview__chip {
    display: inline-flex;
    align-items: center;
    min-height: 22px;
    padding: 0 8px;
    border-radius: 4px;
    font-size: 11px;
    font-weight: 700;
    letter-spacing: 0;
  }

  .advanced-preview__chip.is-algorithm {
    background: #ccfbf1;
    color: #0f766e;
  }

  .advanced-preview__chip.is-score {
    background: #dbeafe;
    color: #1d4ed8;
  }

  .advanced-preview__content {
    color: var(--hl-ink);
    font-size: 13px;
    line-height: 1.65;
  }

  .advanced-preview__reason {
    color: #4a6a95;
    font-size: 12px;
    line-height: 1.55;
  }

  .advanced-preview__metrics {
    display: flex;
    flex-wrap: wrap;
    gap: 8px;

    span {
      display: inline-flex;
      align-items: center;
      min-height: 22px;
      padding: 0 8px;
      border-radius: 4px;
      background: #ffffff;
      border: 1px solid #e2e8f0;
      color: var(--hl-ink-soft);
      font-size: 11px;
      font-weight: 600;
      font-family: var(--hl-font-mono);
    }
  }
}
</style>
