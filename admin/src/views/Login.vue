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
    <section class="login-card">
      <div class="logo-area">
        <img src="@/assets/logo.svg" alt="HeartLake" class="logo-icon" />
        <h1 class="title">心湖管理后台</h1>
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
        class="login-form"
        aria-label="管理员登录"
      >
        <el-form-item prop="username">
          <el-input v-model="form.username" placeholder="用户名" size="large" aria-label="用户名" />
        </el-form-item>

        <el-form-item prop="password">
          <el-input
            v-model="form.password"
            type="password"
            placeholder="密码"
            size="large"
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
          aria-label="登录"
          @click="handleLogin"
        >
          {{ loading ? '登录中...' : '登 录' }}
        </el-button>
      </el-form>
    </section>
  </div>
</template>

<script setup lang="ts">
import { ref, reactive, onMounted } from 'vue'
import { useRouter } from 'vue-router'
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
  cooldownTimer = setInterval(() => {
    cooldownSeconds.value--
    if (cooldownSeconds.value <= 0) {
      clearInterval(cooldownTimer!)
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
</script>

<style scoped>
.login-page {
  display: grid;
  place-items: center;
  min-height: 100dvh;
  background: radial-gradient(ellipse at top, #d0f2eb, transparent 70%), #f6f8fc;
  padding: 20px;
}
.login-card {
  background: var(--hl-panel);
  padding: 40px;
  width: min(100%, 390px);
  border-radius: 20px;
  box-shadow: 0 16px 60px #27487714;
}
.logo-area {
  text-align: center;
  margin-bottom: 28px;
}
.logo-icon {
  width: 50px;
}
.title {
  font-size: 22px;
  margin: 12px 0;
}
.login-btn {
  width: 100%;
}
.login-alert {
  margin-bottom: 18px;
}
</style>
