import { http } from './http'
import type {
  HandleReportParams,
  AddSensitiveWordParams,
  UpdateSensitiveWordParams,
  BroadcastMessageParams,
  AdminAdvancedRecommendationParams,
  SaveConfigPayload,
  FederatedAggregationParams,
} from '@/types'
export { isRequestCanceled } from './http'

type Params = Record<string, unknown>

const LONG_TIMEOUT = 60000

interface LoginPayload {
  username: string
  password: string
}

interface BanUserParams {
  reason: string
}

export default {
  // Auth
  login: (data: LoginPayload) => http.post('/admin/login', data),
  // Dashboard
  getDashboardStats: () => http.get('/admin/stats/dashboard'),
  getRealtimeStats: (params?: Params) =>
    http.get('/admin/stats/realtime', {
      params,
      skipLoading: true,
    }),
  getUserGrowthStats: (range: string) =>
    http.get(`/admin/stats/user-growth?days=${range}`, {
      skipLoading: true,
    }),
  getMoodDistribution: () => http.get('/admin/stats/mood-distribution', { skipLoading: true }),
  getMoodTrend: (range: string) =>
    http.get(`/admin/stats/mood-trend?days=${range}`, {
      skipLoading: true,
    }),
  getTrendingTopics: () => http.get('/admin/stats/trending-topics', { skipLoading: true }),
  getActiveTimeStats: () => http.get('/admin/stats/active-time', { skipLoading: true }),
  // Users
  getUsers: (params?: Params) => http.get('/admin/users', { params }),
  banUser: (id: string, data: BanUserParams) => http.post(`/admin/users/${id}/ban`, data),
  unbanUser: (id: string) => http.post(`/admin/users/${id}/unban`),
  // Content
  getContents: (params?: Params) => http.get('/admin/content', { params }),
  getStones: (params?: Params) => http.get('/admin/stones', { params }),
  getBoats: (params?: Params) => http.get('/admin/boats', { params }),
  deleteContent: (id: string, reason: string, type: 'stone' | 'boat') =>
    http.delete(`/admin/${type === 'boat' ? 'boats' : 'stones'}/${id}`, { data: { reason } }),
  // Reports
  getReports: (params?: Params) => http.get('/admin/reports', { params }),
  handleReport: (id: string, data: HandleReportParams) =>
    http.post(`/admin/reports/${id}/handle`, data),
  // Moderation
  getPendingModeration: (params?: Params) => http.get('/admin/moderation/pending', { params }),
  getModerationHistory: (params?: Params) => http.get('/admin/moderation/history', { params }),
  approveContent: (id: string) => http.post(`/admin/moderation/${id}/approve`),
  rejectContent: (id: string, reason: string) =>
    http.post(`/admin/moderation/${id}/reject`, { reason }),
  // Sensitive words
  getSensitiveWords: (params?: Params) => http.get('/admin/sensitive-words', { params }),
  addSensitiveWord: (data: AddSensitiveWordParams) => http.post('/admin/sensitive-words', data),
  updateSensitiveWord: (id: string | number, data: UpdateSensitiveWordParams) =>
    http.put(`/admin/sensitive-words/${id}`, data),
  deleteSensitiveWord: (id: string | number) => http.delete(`/admin/sensitive-words/${id}`),
  // Settings
  getSystemConfig: () => http.get('/admin/config'),
  updateSystemConfig: (data: SaveConfigPayload) => http.put('/admin/config', data),
  broadcastMessage: (data: BroadcastMessageParams) =>
    http.post('/admin/broadcast', data, { timeout: LONG_TIMEOUT }),
  // Logs
  getOperationLogs: (params?: Params) => http.get('/admin/logs', { params }),
  // Admin info
  // Edge AI
  getEdgeAIStatus: () => http.get('/admin/edge-ai/status', { skipLoading: true }),
  getEdgeAIMetrics: () => http.get('/admin/edge-ai/metrics', { skipLoading: true }),
  getEmotionPulse: () => http.get('/admin/edge-ai/emotion-pulse', { skipLoading: true }),
  triggerFederatedAggregation: (data: FederatedAggregationParams) =>
    http.post('/admin/edge-ai/federated/aggregate', data, { timeout: LONG_TIMEOUT }),
  getPrivacyBudget: () => http.get('/admin/edge-ai/privacy-budget', { skipLoading: true }),
  getEdgeAIConfig: () => http.get('/admin/edge-ai/config'),
  // Recommendation System
  getTrendingContent: (params?: Params) =>
    http.get('/admin/recommendations/trending', {
      params,
      skipLoading: true,
      skipAuthRedirect: true,
    }),
  getAdminAdvancedRecommendations: (params: AdminAdvancedRecommendationParams) =>
    http.get('/admin/recommendations/advanced', {
      params,
      skipLoading: true,
    }),
}
