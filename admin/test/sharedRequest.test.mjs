import { test } from 'node:test'
import assert from 'node:assert/strict'
import { sharedRequest } from '../.cache/tests/utils/sharedRequest.js'

test('并发访问只加载一次，成功后可复用结果', async () => {
  let calls = 0
  const load = sharedRequest(async () => ++calls)
  assert.deepEqual(await Promise.all([load(), load()]), [1, 1])
  assert.equal(await load(), 1)
})

test('失败可重试，缓存到期后重新请求', async () => {
  let calls = 0
  const load = sharedRequest(async () => {
    if (++calls === 1) throw new Error('offline')
    return calls
  }, 0)
  await assert.rejects(load(), /offline/)
  assert.equal(await load(), 2)
  assert.equal(await load(), 3)
})
