<template>
  <div class="shell" :class="{ compact, open }" @keydown.esc="open = false">
    <button v-if="open" class="shade" aria-label="关闭导航" @click="open = false" />
    <aside>
      <router-link class="brand" to="/dashboard" @click="open = false"
        ><img src="@/assets/logo.svg" alt="心湖" /><span>心湖</span></router-link
      >
      <nav aria-label="管理导航">
        <div v-for="group in groups" :key="group[0]?.path" class="group">
          <router-link
            v-for="item in group"
            :key="item.path"
            :to="item.path"
            :title="item.name"
            @click="open = false"
          >
            <el-icon><component :is="item.icon" /></el-icon><span>{{ item.name }}</span>
          </router-link>
        </div>
      </nav>
      <button class="collapse" aria-label="折叠导航" @click="compact = !compact">
        <el-icon><Expand v-if="compact" /><Fold v-else /></el-icon><span>收起</span>
      </button>
    </aside>
    <div class="work">
      <header>
        <button class="hamburger" aria-label="打开导航" @click="open = true">
          <el-icon><Expand /></el-icon>
        </button>
        <h1>{{ route.meta.title }}</h1>
        <el-select
          v-model="destination"
          class="jump"
          filterable
          placeholder="查找页面"
          aria-label="查找页面"
          @change="jump"
        >
          <el-option
            v-for="item in groups.flat()"
            :key="item.path"
            :label="item.name"
            :value="item.path"
          />
        </el-select>
        <button :aria-label="store.isDark ? '浅色模式' : '深色模式'" @click="store.toggleDark()">
          <el-icon><Sunny v-if="store.isDark" /><Moon v-else /></el-icon>
        </button>
        <el-dropdown trigger="click" @command="logout">
          <button class="account">
            <b>{{ name.slice(0, 1) }}</b
            ><span>{{ name }}</span
            ><el-icon><ArrowDown /></el-icon>
          </button>
          <template #dropdown
            ><el-dropdown-menu
              ><el-dropdown-item command="logout">退出登录</el-dropdown-item></el-dropdown-menu
            ></template
          >
        </el-dropdown>
      </header>
      <main><router-view /></main>
    </div>
  </div>
</template>
<script setup lang="ts">
import { computed, ref, onMounted } from 'vue'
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
const name = computed(() =>
  String(store.userInfo?.nickname || store.userInfo?.username || '管理员'),
)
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
const sections: (keyof typeof icons)[][] = [
  ['dashboard', 'users', 'content'],
  ['moderation', 'reports', 'sensitive-words'],
  ['edge-ai', 'logs', 'settings'],
]
const groups = computed(() =>
  sections
    .map((group) =>
      group.flatMap((key) => {
        const { path, meta } = router.resolve('/' + key)
        if (meta.requiredRole && !hasRequiredRole(store.userInfo?.role, meta.requiredRole))
          return []
        return [{ path, icon: icons[key], name: String(meta.title) }]
      }),
    )
    .filter((group) => group.length),
)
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
onMounted(() => websocket.connect())
</script>
<style scoped lang="scss">
.shell {
  --rail: 214px;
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
}
.work {
  margin-left: var(--rail);
}
a,
button {
  display: flex;
  align-items: center;
  gap: 12px;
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
  font-size: 21px;
  font-weight: 700;
  color: var(--hl-ink);
  height: 82px;
  padding-left: 12px;
  letter-spacing: 3px;
}
.brand img {
  width: 35px;
}
.group {
  padding: 18px 0;
  display: grid;
  gap: 6px;
  border-top: 1px solid var(--hl-line);
}
.group a,
.collapse {
  height: 45px;
  border-radius: 9px;
  padding: 0 14px;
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
  margin: auto 0 18px;
}
header {
  height: 72px;
  display: flex;
  align-items: center;
  gap: 18px;
  background: var(--hl-panel);
  border-bottom: 1px solid var(--hl-line);
  padding: 0 30px;
}
h1 {
  margin: 0 auto 0 0;
  font-size: 21px;
}
.jump {
  width: 170px;
}
.account {
  gap: 8px;
  padding: 0;
}
.account b {
  border-radius: 50%;
  width: 32px;
  line-height: 32px;
  color: #11615d;
  background: #d8f4ed;
}
.account .el-icon {
  font-size: 12px;
}
main {
  max-width: 1680px;
  margin: auto;
  padding: 26px 30px;
}
.hamburger,
.shade {
  display: none;
}
@media (min-width: 901px) {
  .compact {
    --rail: 76px;
    aside span {
      display: none;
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
@media (max-width: 580px) {
  .jump,
  .account span {
    display: none;
  }
}
</style>
