// 每个请求只清理自己的记录，旧请求的取消回调可能晚于新请求注册。
const pending = new Map<string, AbortController>()

export function startRequest(key: string): AbortSignal {
  pending.get(key)?.abort()
  const controller = new AbortController()
  pending.set(key, controller)
  return controller.signal
}

export function releaseRequest(key: string, signal: unknown) {
  if (pending.get(key)?.signal === signal) pending.delete(key)
}

export function clearPendingRequests() {
  pending.forEach((controller) => controller.abort())
  pending.clear()
}
