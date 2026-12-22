import { test } from 'node:test'
import assert from 'node:assert/strict'
import { normalizeCollectionResponse } from '../.cache/tests/utils/collectionPayload.js'

test('嵌套列表保留分页总数并兼容数字字符串', () => {
  const result = normalizeCollectionResponse(
    { data: { data: { users: [1], pagination: { total: '9' } } } },
    ['users'],
    { requireExplicitTotal: true },
  )
  assert.equal(result.total, 9)
  assert.deepEqual(result.items, [1])
})

test('需要分页总数时拒绝用本页长度代替总数', () => {
  assert.throws(
    () => normalizeCollectionResponse({ items: [1] }, [], { requireExplicitTotal: true }),
    /total/,
  )
})
