<!--
  管理员登录页面

  安全机制：
  - 连续登录失败 3 次后启动 30 秒客户端冷却，配合后端 429 速率限制双重防护
  - 非 HTTPS 环境弹出安全警告
  - PASETO token 不可客户端解码，用户信息从登录响应中提取并存入 sessionStorage
  - 密码字段支持 Enter 键提交，提升操作效率
-->

<template>
  <div class="login-page">
    <div class="ambient-ripples" aria-hidden="true">
      <span class="ring ring-1" />
      <span class="ring ring-2" />
      <span class="ring ring-3" />
    </div>

    <section class="login-shell">
      <aside class="login-aside">
        <div class="brand-badge">
          <img src="@/assets/logo.svg" alt="HeartLake" class="logo-icon" />
          <span>HEARTLAKE CONSOLE</span>
        </div>
        <h2>心湖运营中枢</h2>
        <p class="aside-desc">
          面向匿名情绪社区的守护、审核与端云隐私计算管理平台，保持静谧、克制而高效的治理体验。
        </p>
        <ul class="aside-highlights">
          <li><span>●</span> 实时情绪脉搏与社区共鸣态势</li>
          <li><span>●</span> 端侧差分隐私与联邦学习监控</li>
          <li><span>●</span> RBAC 权限隔离与全链路审计日志</li>
        </ul>
      </aside>

      <div class="login-card">
        <div class="card-head">
          <div class="mobile-logo">
            <img src="@/assets/logo.svg" alt="HeartLake" class="logo-icon" />
          </div>
          <h1 class="title">管理员登录</h1>
          <p class="subtitle">请使用授权管理员凭证进入工作台</p>
        </div>

        <el-alert
          v-if="connectionWarning"
          class="login-alert"
          type="warning"
          :closable="false"
          show-icon
          :title="connectionWarning"
        />

        <el-alert
          v-if="loginError"
          class="login-alert"
          type="error"
          :closable="false"
          show-icon
          :title="loginError"
        />

        <el-alert
          v-if="cooldownSeconds > 0"
          class="login-alert"
          type="warning"
          :closable="false"
          show-icon
          :title="`连续登录失败过多，请 ${cooldownSeconds} 秒后再试`"
        />

        <el-form
          ref="formRef"
          :model="form"
          :rules="rules"
          label-position="top"
          class="login-form"
          aria-label="管理员登录"
        >
          <el-form-item label="管理员账号" prop="username">
            <el-input
              v-model="form.username"
              placeholder="请输入用户名"
              size="large"
              :prefix-icon="User"
              aria-label="用户名"
            />
          </el-form-item>

          <el-form-item label="登录密码" prop="password">
            <el-input
              v-model="form.password"
              type="password"
              placeholder="请输入密码"
              size="large"
              :prefix-icon="Lock"
              show-password
              aria-label="密码"
              @keyup.enter="handleLogin"
            />
          </el-form-item>

          <el-button
            type="primary"
            size="large"
            class="login-btn"
            :loading="loading"
            :disabled="cooldownSeconds > 0"
            aria-label="登录"
            @click="handleLogin"
          >
            {{ loading ? '验证中...' : '进入管理后台' }}
          </el-button>
        </el-form>

        <footer class="login-foot">
          <span>PASETO 会话加密</span>
          <span>·</span>
          <span>安全审计已开启</span>
        </footer>
      </div>
    </section>
  </div>
</template>

<script setup lang="ts">
import { ref, reactive, onMounted, onUnmounted } from 'vue'
import { useRouter } from 'vue-router'
import { Lock, User } from '@element-plus/icons-vue'
import api from '@/api'
import { useAppStore } from '@/stores'
import { getErrorMessage } from '@/utils/errorHelper'
import { pickRecord, pickString } from '@/utils/adminPayload'
import { normalizePayloadRecord } from '@/utils/collectionPayload'
import type { FormInstance } from 'element-plus'

const router = useRouter()
const appStore = useAppStore()
const formRef = ref<FormInstance | null>(null)
const loading = ref(false)
const loginError = ref('')
const connectionWarning = ref('')

const form = reactive({
  username: '',
  password: '',
})

const rules = {
  username: [{ required: true, message: '请输入用户名', trigger: 'blur' }],
  password: [{ required: true, message: '请输入密码', trigger: 'blur' }],
}

// 连续登录失败计数与冷却倒计时（防暴力破解的客户端侧限制）
const failCount = ref(0)
const cooldownSeconds = ref(0)
let cooldownTimer: ReturnType<typeof setInterval> | null = null

/** 启动冷却倒计时，每秒递减直到归零 */
function startCooldown(seconds: number) {
  cooldownSeconds.value = seconds
  if (cooldownTimer) clearInterval(cooldownTimer)
  cooldownTimer = setInterval(() => {
    cooldownSeconds.value--
    if (cooldownSeconds.value <= 0) {
      if (cooldownTimer) clearInterval(cooldownTimer)
      cooldownTimer = null
    }
  }, 1000)
}

const handleLogin = async () => {
  if (cooldownSeconds.value > 0) {
    loginError.value = `操作过于频繁，请 ${cooldownSeconds.value} 秒后重试`
    return
  }

  loginError.value = ''
  const formInstance = formRef.value
  if (!formInstance) return
  const valid = await formInstance.validate().then(
    () => true,
    () => false,
  )
  if (!valid) return

  loading.value = true
  try {
    const res = await api.login(form)
    const resData = normalizePayloadRecord(res?.data)
    const token =
      pickString(resData, ['token']) ?? pickString(normalizePayloadRecord(res), ['token'])
    if (!token) {
      throw new Error('登录返回缺少token')
    }
    const user = pickRecord(resData, ['user', 'admin'])
    const username = pickString(user, ['username', 'admin_name']) ?? form.username
    if (!user) {
      throw new Error('登录返回缺少管理员信息')
    }
    appStore.setToken(token)
    // PASETO token 不可客户端解码，直接存储登录响应中的用户信息
    appStore.setUserInfo({ ...user, username })
    failCount.value = 0
    loginError.value = ''
    router.push('/dashboard')
  } catch (e) {
    failCount.value++
    const message = getErrorMessage(e, '登录失败，请检查用户名和密码')
    // 连续失败3次后启动30秒冷却，配合后端429速率限制
    if (failCount.value >= 3 && cooldownSeconds.value <= 0) {
      startCooldown(30)
      loginError.value = '连续登录失败多次，请 30 秒后重试'
    } else {
      loginError.value = message
    }
  } finally {
    loading.value = false
  }
}

// 非 HTTPS 环境安全警告
onMounted(() => {
  if (
    location.protocol !== 'https:' &&
    location.hostname !== 'localhost' &&
    location.hostname !== '127.0.0.1'
  ) {
    connectionWarning.value =
      '当前不是 HTTPS 连接，登录凭证传输存在风险，请尽快切换到受信任的加密入口。'
  }
})

onUnmounted(() => {
  if (cooldownTimer) clearInterval(cooldownTimer)
})
</script>

<style scoped lang="scss">
.login-page {
  position: relative;
  display: grid;
  place-items: center;
  min-height: 100dvh;
  padding: 24px;
  overflow: hidden;
  background:
    radial-gradient(ellipse at 20% 10%, color-mix(in srgb, var(--hl-accent) 18%, transparent), transparent 56%),
    radial-gradient(ellipse at 85% 90%, rgba(43, 122, 158, 0.14), transparent 52%),
    var(--hl-paper);
}

.ambient-ripples {
  position: absolute;
  inset: 0;
  pointer-events: none;
  overflow: hidden;
}

.ring {
  position: absolute;
  border-radius: 50%;
  border: 1px solid color-mix(in srgb, var(--hl-accent) 16%, transparent);
  right: -120px;
  top: -120px;
}

.ring-1 {
  width: 360px;
  height: 360px;
}

.ring-2 {
  width: 560px;
  height: 560px;
  right: -220px;
  top: -220px;
}

.ring-3 {
  width: 760px;
  height: 760px;
  right: -320px;
  top: -320px;
}

.login-shell {
  position: relative;
  z-index: 1;
  display: grid;
  grid-template-columns: minmax(0, 1fr) minmax(0, 410px);
  width: min(100%, 840px);
  border-radius: 24px;
  overflow: hidden;
  border: 1px solid var(--hl-line);
  background: var(--hl-panel);
  box-shadow: var(--hl-shadow-medium);
}

.login-aside {
  display: flex;
  flex-direction: column;
  justify-content: center;
  padding: 44px 40px;
  background: linear-gradient(145deg, #173664 0%, #2457a8 56%, #3474d6 100%);
  color: #edf4ff;
}

.brand-badge {
  display: inline-flex;
  align-items: center;
  gap: 10px;
  margin-bottom: 24px;
  font-size: 12px;
  font-weight: 600;
  letter-spacing: 1.6px;
  color: #bed9ff;
}

.logo-icon {
  width: 38px;
  height: 38px;
}

.login-aside h2 {
  margin: 0 0 12px;
  font-size: 28px;
  font-weight: 700;
  letter-spacing: 0.8px;
  color: #ffffff;
}

.aside-desc {
  margin: 0 0 28px;
  font-size: 14px;
  line-height: 1.7;
  color: rgba(230, 251, 248, 0.84);
}

.aside-highlights {
  list-style: none;
  margin: 0;
  padding: 0;
  display: grid;
  gap: 12px;
  font-size: 13.5px;
  color: rgba(240, 253, 251, 0.92);
}

.aside-highlights li {
  display: flex;
  align-items: center;
  gap: 10px;
}

.aside-highlights span {
  font-size: 9px;
  color: #93c5fd;
}

.login-card {
  padding: 40px 36px;
  display: flex;
  flex-direction: column;
  justify-content: center;
  background: var(--hl-panel);
}

.mobile-logo {
  display: none;
  margin-bottom: 10px;
}

.card-head {
  margin-bottom: 24px;
}

.title {
  margin: 0;
  font-size: 22px;
  font-weight: 700;
  color: var(--hl-ink);
}

.subtitle {
  margin: 6px 0 0;
  font-size: 13.5px;
  color: var(--hl-ink-soft);
}

.login-alert {
  margin-bottom: 16px;
  border-radius: 12px;
}

.login-form {
  display: grid;
  gap: 4px;
}

.login-btn {
  width: 100%;
  margin-top: 8px;
  height: 44px;
  font-size: 15px;
  border-radius: 12px;
}

.login-foot {
  margin-top: 24px;
  display: flex;
  justify-content: center;
  align-items: center;
  gap: 8px;
  font-size: 12px;
  color: var(--hl-ink-soft);
}

@media (max-width: 780px) {
  .login-shell {
    grid-template-columns: minmax(0, 1fr);
    max-width: 420px;
  }

  .login-aside {
    display: none;
  }

  .mobile-logo {
    display: block;
  }

  .card-head {
    text-align: center;
  }

  .login-card {
    padding: 32px 24px;
  }
}
</style>
