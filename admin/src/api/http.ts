import axios, { type AxiosResponse, type InternalAxiosRequestConfig } from 'axios'
import { ElMessage } from 'element-plus'
import router from '@/router'
import { useAppStore } from '@/stores'
import { getBusinessMessage } from '@/utils/errorHelper'
import { ADMIN_LOGIN_PATH } from '@/utils/adminRoutes'

import type { BusinessError } from '@/types'
import { startRequest, releaseRequest } from './pending'

declare module 'axios' {
  interface AxiosRequestConfig {
    skipLoading?: boolean
    skipAuthRedirect?: boolean
  }
}

interface CustomInternalConfig extends InternalAxiosRequestConfig {
  requestKey?: string
  _retryCount?: number
}

const RETRYABLE_CODES = new Set([408, 429, 500, 502, 503, 504])
const MAX_RETRIES = 3
export const http = axios.create({
  baseURL: import.meta.env.VITE_API_BASE_URL || '/api',
  timeout: 15000,
  xsrfCookieName: 'csrf_token',
  xsrfHeaderName: 'X-CSRF-Token',
})

let isRedirectingToLogin = false

function handleAuthFailure(msg?: string): void {
  const appStore = useAppStore()
  appStore.clearToken()
  if (!isRedirectingToLogin && router.currentRoute.value.path !== ADMIN_LOGIN_PATH) {
    isRedirectingToLogin = true
    ElMessage.error(msg || '登录已过期，请重新登录')
    router.push(ADMIN_LOGIN_PATH).finally(() => {
      isRedirectingToLogin = false
    })
  }
}

function getRequestKey(config: CustomInternalConfig): string {
  const params = config.params
    ? JSON.stringify(config.params, Object.keys(config.params).sort())
    : ''
  const data = config.data
    ? typeof config.data === 'string'
      ? config.data
      : JSON.stringify(config.data)
    : ''
  return `${config.method}:${config.url}:${params}:${data}`
}

export function isRequestCanceled(error: unknown): boolean {
  if (axios.isCancel(error)) return true
  if (!error || typeof error !== 'object') return false

  const maybeError = error as { code?: string; name?: string; message?: string }
  return (
    maybeError.code === 'ERR_CANCELED' ||
    maybeError.name === 'CanceledError' ||
    maybeError.message === 'canceled'
  )
}

http.interceptors.request.use((config: CustomInternalConfig) => {
  const appStore = useAppStore()
  const token = appStore.getToken()
  if (token) config.headers.Authorization = `Bearer ${token}`

  // 相同 method:url:params 的请求自动取消前一个，防止重复提交
  const key = getRequestKey(config)
  config.requestKey = key
  config.signal = startRequest(key)

  // 全局 loading（可通过 config.skipLoading 跳过）
  if (!config.skipLoading) {
    appStore.startLoading()
  }
  return config
})

// 被替换的旧请求也要结束自己的加载状态，不能删除新请求。
function finishRequest(config: CustomInternalConfig) {
  const key = config.requestKey
  if (!key) return
  releaseRequest(key, config.signal)
  if (!config.skipLoading) useAppStore().stopLoading()
}

http.interceptors.response.use(
  (response: AxiosResponse) => {
    finishRequest(response.config)

    // HTTP 200 但 code 非 0/200 表示业务层失败
    const { code, message } = response.data ?? {}
    if (code != null && code !== 0 && code !== 200) {
      // 认证类业务错误码 (200001-200005)：清 token 跳转登录
      if (code >= 200001 && code <= 200005) {
        handleAuthFailure(getBusinessMessage(code) || '登录已过期，请重新登录')
      }
      const bizError: BusinessError = new Error(message || '操作失败')
      bizError._businessCode = code
      bizError.response = response
      return Promise.reject(bizError)
    }

    return response
  },
  (error: unknown) => {
    const axiosError = error as {
      config?: CustomInternalConfig
      response?: AxiosResponse
      message?: string
    }
    if (axiosError.config) finishRequest(axiosError.config)
    if (axios.isCancel(error)) return Promise.reject(error)

    // GET 请求遇到可重试状态码时自动重试（指数退避，最多3次）

    if (
      axiosError.config &&
      axiosError.response &&
      RETRYABLE_CODES.has(axiosError.response.status) &&
      axiosError.config.method?.toUpperCase() === 'GET'
    ) {
      const retryCount = axiosError.config._retryCount ?? 0
      if (retryCount < MAX_RETRIES) {
        axiosError.config._retryCount = retryCount + 1
        const delay = Math.min(1000 * 2 ** retryCount, 8000)
        return new Promise((resolve) => setTimeout(resolve, delay)).then(() =>
          http.request(axiosError.config!),
        )
      }
    }

    // HTTP 401：token 过期或无效，跳转登录
    if (axiosError.response?.status === 401) {
      const config = axiosError.config as CustomInternalConfig | undefined
      if (!config?.skipAuthRedirect) {
        handleAuthFailure()
      }
    } else {
      ElMessage.error(axiosError.message || '网络请求失败')
    }

    return Promise.reject(error)
  },
)
