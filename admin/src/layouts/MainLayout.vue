<template>
  <div class="shell" :class="{ compact, open }" @keydown.esc="open = false">
    <button v-if="open" class="shade" aria-label="关闭导航" @click="open = false" />
    <aside>
      <router-link class="brand" to="/dashboard" @click="open = false">
        <img src="@/assets/logo.svg" alt="心湖" />
        <div class="brand-text">
          <span>心湖</span>
          <small>运营中枢</small>
        </div>
      </router-link>
      <nav aria-label="管理导航">
        <div v-for="group in groups" :key="group.title" class="group">
          <div class="group-title">{{ group.title }}</div>
          <router-link
            v-for="item in group.items"
            :key="item.path"
            :to="item.path"
            :title="item.name"
            @click="open = false"
          >
            <el-icon><component :is="item.icon" /></el-icon>
            <span>{{ item.name }}</span>
          </router-link>
        </div>
      </nav>
      <button class="collapse" aria-label="折叠导航" @click="compact = !compact">
        <el-icon><Expand v-if="compact" /><Fold v-else /></el-icon>
        <span>收起侧栏</span>
      </button>
    </aside>
    <div class="work">
      <header>
        <button class="hamburger" aria-label="打开导航" @click="open = true">
          <el-icon><Expand /></el-icon>
        </button>
        <div class="header-title">
          <h1>{{ route.meta.title }}</h1>
        </div>

        <span
          class="ws-pill"
          :class="`is-${wsState}`"
          :title="wsTooltip"
          aria-live="polite"
        >
          <i class="ws-dot" />
          <span class="ws-label">{{ wsLabel }}</span>
        </span>

        <el-select
          v-model="destination"
          class="jump"
          filterable
          placeholder="快速跳转页面"
          aria-label="查找页面"
          @change="jump"
        >
          <el-option
            v-for="item in flatItems"
            :key="item.path"
            :label="item.name"
            :value="item.path"
          />
        </el-select>

        <button
          class="icon-btn"
          :title="store.isDark ? '切换到浅色模式' : '切换到深色模式'"
          :aria-label="store.isDark ? '浅色模式' : '深色模式'"
          @click="store.toggleDark()"
        >
          <el-icon><Sunny v-if="store.isDark" /><Moon v-else /></el-icon>
        </button>

        <el-dropdown trigger="click" @command="logout">
          <button class="account">
            <b>{{ name.slice(0, 1) }}</b>
            <div class="account-meta">
              <span>{{ name }}</span>
              <small>{{ roleLabel }}</small>
            </div>
            <el-icon><ArrowDown /></el-icon>
          </button>
          <template #dropdown>
            <el-dropdown-menu>
              <el-dropdown-item command="logout">退出登录</el-dropdown-item>
            </el-dropdown-menu>
          </template>
        </el-dropdown>
      </header>
      <main><router-view /></main>
    </div>
  </div>
</template>
<script setup lang="ts">
import { computed, ref, onMounted, onUnmounted } from 'vue'
import { useRouter, useRoute } from 'vue-router'
import {
  ArrowDown,
  Expand,
  Fold,
  Sunny,
  Moon,
  Grid,
  User,
  Document,
  Finished,
  Tickets,
  Collection,
  Cpu,
  Clock,
  Setting,
} from '@element-plus/icons-vue'
import { ElMessageBox } from 'element-plus'
import { hasRequiredRole } from '@/router'
import websocket from '@/services/websocket'
import { useAppStore } from '@/stores'
import { ADMIN_LOGIN_PATH } from '@/utils/adminRoutes'

const router = useRouter()
const route = useRoute()
const store = useAppStore()
const compact = ref(false)
const open = ref(false)
const destination = ref('')
const wsState = ref<'connecting' | 'connected' | 'offline'>('connecting')

const name = computed(() =>
  String(store.userInfo?.nickname || store.userInfo?.username || '管理员'),
)

const roleLabel = computed(() => {
  const role = String(store.userInfo?.role || '').toLowerCase()
  if (role === 'super_admin') return '超级管理员'
  if (role === 'admin') return '运营管理员'
  if (role === 'moderator') return '审核员'
  return '管理员'
})

const wsLabel = computed(() => {
  if (wsState.value === 'connected') return '实时已连接'
  if (wsState.value === 'connecting') return '连接中'
  return '轮询兜底'
})

const wsTooltip = computed(() => {
  if (wsState.value === 'connected') return 'WebSocket 实时事件通道在线'
  if (wsState.value === 'connecting') return '正在建立 WebSocket 实时通道'
  return '实时通道暂未连接，页面通过定时轮询保持同步'
})

const icons = {
  dashboard: Grid,
  users: User,
  content: Document,
  moderation: Finished,
  reports: Tickets,
  'sensitive-words': Collection,
  'edge-ai': Cpu,
  logs: Clock,
  settings: Setting,
}

const sections: { title: string; keys: (keyof typeof icons)[] }[] = [
  { title: '概览与社区', keys: ['dashboard', 'users', 'content'] },
  { title: '守护与治理', keys: ['moderation', 'reports', 'sensitive-words'] },
  { title: '智能与系统', keys: ['edge-ai', 'logs', 'settings'] },
]

const groups = computed(() =>
  sections
    .map((section) => ({
      title: section.title,
      items: section.keys.flatMap((key) => {
        const { path, meta } = router.resolve('/' + key)
        if (meta.requiredRole && !hasRequiredRole(store.userInfo?.role, meta.requiredRole))
          return []
        return [{ path, icon: icons[key], name: String(meta.title) }]
      }),
    }))
    .filter((group) => group.items.length),
)

const flatItems = computed(() => groups.value.flatMap((g) => g.items))

function jump(path: string) {
  destination.value = ''
  void router.push(path)
}

async function logout() {
  try {
    await ElMessageBox.confirm('确定退出登录？', '退出登录', {
      confirmButtonText: '退出',
      cancelButtonText: '取消',
    })
  } catch {
    return
  }
  websocket.disconnect()
  store.clearToken()
  await router.replace(ADMIN_LOGIN_PATH)
}

function handleSocketStatus(payload: unknown) {
  const status =
    payload && typeof payload === 'object' && 'status' in payload
      ? String((payload as { status?: unknown }).status ?? '')
      : ''
  if (status === 'connected') {
    wsState.value = 'connected'
  } else {
    wsState.value = 'offline'
  }
}

onMounted(() => {
  websocket.on('socket_status', handleSocketStatus)
  websocket.connect()
})

onUnmounted(() => {
  websocket.off('socket_status', handleSocketStatus)
})
</script>
<style scoped lang="scss">
.shell {
  --rail: 224px;
  min-height: 100dvh;
}
aside {
  background: var(--hl-panel);
  border-right: 1px solid var(--hl-line);
  color: var(--el-text-color-regular);
  position: fixed;
  inset: 0 auto 0 0;
  width: var(--rail);
  display: flex;
  flex-direction: column;
  z-index: 20;
  overflow: auto;
  padding: 0 14px;
  transition: width 0.2s cubic-bezier(0.2, 0, 0, 1);
}
.work {
  margin-left: var(--rail);
  transition: margin-left 0.2s cubic-bezier(0.2, 0, 0, 1);
}
a,
button {
  display: flex;
  align-items: center;
  gap: 11px;
  color: inherit;
  text-decoration: none;
  border: none;
  background: none;
  cursor: pointer;
  padding: 8px;
  font-size: 14px;
}
.el-icon {
  font-size: 18px;
  flex: none;
}
.brand {
  height: 76px;
  padding-left: 10px;
  color: var(--hl-ink);
}
.brand img {
  width: 34px;
  height: 34px;
  flex: none;
}
.brand-text {
  display: flex;
  flex-direction: column;
  line-height: 1.2;
}
.brand-text span {
  font-size: 19px;
  font-weight: 700;
  letter-spacing: 2px;
}
.brand-text small {
  font-size: 11px;
  color: var(--hl-ink-soft);
  margin-top: 2px;
  letter-spacing: 0.6px;
}
.group {
  padding: 14px 0 12px;
  display: grid;
  gap: 4px;
  border-top: 1px solid var(--hl-line);
}
.group-title {
  padding: 0 12px 6px;
  font-size: 11.5px;
  font-weight: 600;
  color: var(--hl-ink-soft);
  letter-spacing: 0.5px;
}
.group a,
.collapse {
  height: 42px;
  border-radius: 10px;
  padding: 0 13px;
  transition:
    background-color 0.16s ease,
    color 0.16s ease;
}
.group a:hover,
.collapse:hover {
  background: var(--hl-panel-muted);
  color: var(--hl-accent);
}
.group a.router-link-active {
  background: var(--hl-accent-wash);
  color: var(--hl-accent);
  font-weight: 600;
}
.collapse {
  margin: auto 0 16px;
  color: var(--hl-ink-soft);
}
header {
  position: sticky;
  top: 0;
  z-index: 15;
  height: 68px;
  display: flex;
  align-items: center;
  gap: 14px;
  background: color-mix(in srgb, var(--hl-panel) 92%, transparent);
  backdrop-filter: blur(10px);
  border-bottom: 1px solid var(--hl-line);
  padding: 0 28px;
}
.header-title {
  margin-right: auto;
}
h1 {
  margin: 0;
  font-size: 19px;
  font-weight: 700;
  color: var(--hl-ink);
}
.ws-pill {
  display: inline-flex;
  align-items: center;
  gap: 7px;
  height: 30px;
  padding: 0 11px;
  border-radius: 999px;
  border: 1px solid var(--hl-line);
  background: var(--hl-panel-muted);
  font-size: 12px;
  font-weight: 500;
  color: var(--hl-ink-soft);
  white-space: nowrap;
}
.ws-dot {
  width: 7px;
  height: 7px;
  border-radius: 50%;
  background: #94a3b8;
}
.ws-pill.is-connected {
  color: var(--m3-success);
  border-color: color-mix(in srgb, var(--m3-success) 32%, var(--hl-line));
  background: color-mix(in srgb, var(--m3-success) 10%, var(--hl-panel));
}
.ws-pill.is-connected .ws-dot {
  background: var(--m3-success);
  box-shadow: 0 0 0 3px color-mix(in srgb, var(--m3-success) 24%, transparent);
}
.ws-pill.is-connecting .ws-dot {
  background: var(--m3-warning);
}
.jump {
  width: 176px;
}
.icon-btn {
  width: 36px;
  height: 36px;
  justify-content: center;
  border-radius: 10px;
  border: 1px solid var(--hl-line);
  background: var(--hl-panel-muted);
  color: var(--hl-ink);
  transition:
    border-color 0.16s ease,
    color 0.16s ease;
}
.icon-btn:hover {
  border-color: var(--hl-accent);
  color: var(--hl-accent);
}
.account {
  gap: 9px;
  padding: 4px 8px 4px 4px;
  border-radius: 999px;
  border: 1px solid var(--hl-line);
  background: var(--hl-panel-muted);
}
.account:hover {
  border-color: var(--hl-accent);
}
.account b {
  border-radius: 50%;
  width: 30px;
  height: 30px;
  line-height: 30px;
  text-align: center;
  color: var(--hl-accent-strong);
  background: var(--hl-accent-soft);
  font-size: 13px;
}
.account-meta {
  display: flex;
  flex-direction: column;
  align-items: flex-start;
  line-height: 1.15;
}
.account-meta span {
  font-size: 13px;
  font-weight: 600;
  color: var(--hl-ink);
}
.account-meta small {
  font-size: 11px;
  color: var(--hl-ink-soft);
}
.account .el-icon {
  font-size: 12px;
  color: var(--hl-ink-soft);
}
main {
  max-width: 1680px;
  margin: auto;
  padding: 24px 28px;
}
.hamburger,
.shade {
  display: none;
}
@media (min-width: 901px) {
  .compact {
    --rail: 76px;
    aside span,
    .brand-text,
    .group-title {
      display: none;
    }
    .brand {
      justify-content: center;
      padding-left: 0;
    }
    .group a,
    .collapse {
      justify-content: center;
      padding: 0;
    }
  }
}
@media (max-width: 900px) {
  aside {
    display: none;
  }
  .open aside {
    display: flex;
  }
  .work {
    margin: 0;
  }
  .shade {
    display: block;
    position: fixed;
    inset: 0;
    background: #06162d66;
    z-index: 19;
  }
  .hamburger {
    display: flex;
  }
  header {
    padding: 0 14px;
    gap: 10px;
    height: 58px;
  }
  main {
    padding: 14px;
  }
}
@media (max-width: 680px) {
  .jump,
  .ws-label,
  .account-meta {
    display: none;
  }
}
</style>
