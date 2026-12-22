// 同一页面内并行加载的模块共用请求，失败结果不缓存。
export function sharedRequest<T>(load: () => Promise<T>, ttlMs = 1000) {
  let pending: Promise<T> | undefined
  let cached: { value: T; expires: number } | undefined
  return () => {
    if (cached && Date.now() < cached.expires) return Promise.resolve(cached.value)
    if (!pending) {
      pending = load()
        .then((value) => {
          cached = { value, expires: Date.now() + ttlMs }
          return value
        })
        .finally(() => {
          pending = undefined
        })
    }
    return pending
  }
}
