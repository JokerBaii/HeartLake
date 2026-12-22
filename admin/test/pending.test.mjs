import { test } from 'node:test'
import assert from 'node:assert/strict'
import { startRequest, releaseRequest, clearPendingRequests } from '../.cache/tests/api/pending.js'

test('旧请求被取消后，它的清理回调不能删除替代请求', () => {
  const old = startRequest('users')
  const current = startRequest('users')
  assert.equal(old.aborted, true)
  releaseRequest('users', old)
  assert.equal(current.aborted, false)
  clearPendingRequests()
  assert.equal(current.aborted, true)
})

test('已完成的请求不再受路由清理影响', () => {
  const signal = startRequest('logs')
  releaseRequest('logs', signal)
  clearPendingRequests()
  assert.equal(signal.aborted, false)
})
