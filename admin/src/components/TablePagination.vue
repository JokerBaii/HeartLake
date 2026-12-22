<template>
  <el-pagination
    :current-page="pagination.page"
    :page-size="pagination.pageSize"
    :total="pagination.total"
    :page-sizes="sizes"
    :layout="jumper ? 'total, sizes, prev, pager, next, jumper' : 'total, sizes, prev, pager, next'"
    @update:page-size="emit('sizeChange', $event)"
    @update:current-page="emit('currentChange', $event)"
  />
</template>

<script setup lang="ts">
import type { Pagination } from '@/types'

withDefaults(
  defineProps<{
    pagination: Pagination
    sizes?: number[]
    jumper?: boolean
  }>(),
  { sizes: () => [10, 20, 50] },
)

const emit = defineEmits<{ sizeChange: [size: number]; currentChange: [page: number] }>()
</script>
