# 主架构文档 · 庆和楼游戏

## 文档信息
- 版本：1.0
- 日期：2026-07-10
- 架构师：程基岩（主理人代补）
- 关联文档：ADR-001/002/003、core-loop-spec.md、prompt-engineering.md、design/gdd/GDD.md

---

## 1. 技术栈选型

### 1.1 选型结论

| 层级 | 选型 | 版本 |
|------|------|------|
| 框架 | Vue 3（Composition API） | 3.4+ |
| 构建工具 | Vite | 5+ |
| 状态管理 | Pinia | 2+ |
| 路由 | Vue Router | 4+ |
| AI 对话 | 云端大模型 API | 详见 ADR-001 |
| 持久化 | localStorage | 详见 ADR-003 |
| 语言 | JavaScript（可选 TypeScript） | — |

### 1.2 选型理由

1. **响应式状态管理**：本游戏状态密集（玩家属性、20轮预算、顾客口味、满意度判定、剧情进度），Vue 3 的 `ref`/`reactive` 让数据变化自动驱动 UI 更新，无需手动操作 DOM。
2. **计算属性匹配核心玩法**：满意度判定（D=Σ|Δ|, T=floor(厨艺/5), D'=max(0,D-T)）、理想口味计算等派生数据，用 `computed` 天然表达。
3. **SFC 组件化**：对话/做菜/经营/剧情四类界面拆成独立 `.vue` 单文件组件，互不干扰。
4. **轻量不折腾**：Pinia 开箱即用，不像 Redux 需要大量样板代码；Vite 热更新开发体验好。

### 1.3 依赖清单

```json
{
  "dependencies": {
    "vue": "^3.4.0",
    "vue-router": "^4.3.0",
    "pinia": "^2.1.0"
  },
  "devDependencies": {
    "vite": "^5.0.0",
    "@vitejs/plugin-vue": "^5.0.0"
  }
}
```

---

## 2. 目录结构

```
src/
├── main.js                        # 应用入口，挂载 Pinia + Router
├── App.vue                        # 根组件
├── router/
│   └── index.js                   # 路由（主界面/对话/做菜/剧情/成就）
├── stores/                        # Pinia 状态管理
│   ├── playerStore.js             # 玩家属性（厨艺/名望/社交/金钱）
│   ├── gameStore.js               # 游戏状态（日期/轮次预算/阶段）
│   ├── customerStore.js           # 当前顾客
│   ├── dialogStore.js             # 对话记录
│   ├── recipeStore.js             # 菜谱数据与解锁状态
│   ├── progressStore.js           # 剧情进度（主线/支线/事件）
│   └── achievementStore.js        # 成就系统
├── components/                    # UI 组件
│   ├── layout/                    # 布局（Header/Sidebar/主区域）
│   ├── dialog/                    # 对话界面（聊天记录/输入框/预设问题）
│   ├── cooking/                   # 做菜界面（四维滑块/提交按钮）
│   ├── management/                # 经营面板（属性/金钱/菜谱/转化）
│   ├── story/                     # 剧情界面（对话/选项分支）
│   └── common/                    # 通用组件（按钮/弹窗/通知）
├── services/                      # 服务层（与外部交互）
│   ├── aiService.js               # AI 对话 API 调用（详见 ADR-001）
│   ├── saveService.js             # 存档服务（详见 ADR-003）
│   └── customerService.js         # 顾客生成服务
├── composables/                   # 可复用业务逻辑
│   ├── useSatisfaction.js         # 满意度计算（D/T/D'/档位）
│   ├── useRoundBudget.js          # 轮次预算管理（扣减/检查/打烊）
│   ├── usePayment.js              # 付款金额计算
│   └── useStoryTrigger.js         # 剧情/事件触发判定
├── data/                          # 静态数据
│   ├── recipes.js                 # 菜品标准值表（7道菜）
│   ├── npcs.js                    # 特殊 NPC 预设（程海/钱老/李师傅等）
│   ├── events.js                  # 日常事件定义（6个）
│   ├── achievements.js            # 成就定义（12个）
│   └── dialogue/                  # 语句库
│       ├── patienceLines.js       # 耐性耗尽语句（10句）
│       ├── interruptLines.js      # 思考中断语句（6句）
│       └── customerTemplates.js   # 顾客背景故事模板
├── utils/                         # 工具函数
│   ├── formula.js                 # 满意度公式、钳制函数
│   └── random.js                  # 随机数工具（range/choice）
└── assets/                        # 静态资源
    ├── styles/
    └── images/                    # 顾客剪影/菜品图等
```

---

## 3. 模块划分

### 3.1 模块总览

| 模块 | 职责 | 核心文件 |
|------|------|---------|
| 对话引擎 | 管理对话流程、调用 AI API、处理超时与降级 | services/aiService.js, composables/useDialog |
| 轮次管理 | 20轮预算扣减、打烊判定、跨天重置 | composables/useRoundBudget.js, gameStore |
| 菜品判定 | 满意度计算(D/T/D')、付款计算 | composables/useSatisfaction.js, usePayment.js |
| 存档系统 | 自动/手动存档、版本迁移 | services/saveService.js（详见 ADR-003） |
| 剧情系统 | 主线/支线/日常事件触发与推进 | composables/useStoryTrigger.js, progressStore |
| 顾客生成 | 随机生成顾客属性、加载特殊 NPC | services/customerService.js, customerStore |
| UI 层 | 对话/做菜/经营/剧情四类界面渲染 | components/* |

### 3.2 模块间数据流

```
顾客生成 ──→ customerStore ──→ 对话引擎 ──→ dialogStore
                                    │
                                    ↓ (玩家点击做菜)
                              做菜界面(四维值)
                                    │
                                    ↓
                         菜品判定(useSatisfaction)
                                    │
                          ┌─────────┴─────────┐
                          ↓                   ↓
                    付款计算            属性更新(playerStore)
                          │                   │
                          ↓                   ↓
                    gameStore.金钱      厨艺/名望/社交
                          │                   │
                          └─────────┬─────────┘
                                    ↓
                            轮次管理(扣1轮)
                                    │
                          ┌─────────┴─────────┐
                          ↓                   ↓
                    剩余>0: 下一位       剩余=0: 打烊
                                            │
                                            ↓
                                     剧情/事件触发判定
```

---

## 4. 状态管理（Pinia Stores）

### 4.1 playerStore — 玩家属性

```js
{
  state: {
    cooking: 5,      // 厨艺（初始5）
    fame: 0,         // 名望（初始0）
    social: 0,       // 社交（初始0）
    money: 0,        // 金钱
    cookingGainToday: 0,  // 今日厨艺已增长量（每日上限1）
  },
  actions: {
    addCooking(n)        // 厨艺+n（检查每日上限）
    addFame(n)           // 名望+n
    addSocial(n)         // 社交+n
    addMoney(n)          // 金钱+n
    spendMoney(n)        // 花费金钱（返回bool是否足够）
    resetDailyGain()     // 每日开始时重置 cookingGainToday
  }
}
```

### 4.2 gameStore — 游戏状态

```js
{
  state: {
    day: 1,              // 当前天数
    roundBudget: 20,     // 剩余轮次
    maxRound: 20,        // 每日总轮次
    phase: 'open',       // 'open'(营业中) | 'closed'(打烊) | 'story'(剧情)
  },
  actions: {
    startNewDay()        // 新一天：重置 roundBudget=20, phase='open', player.resetDailyGain()
    consumeRound()       // 消耗1轮，返回剩余轮次；若=0则 phase='closed'
    isClosed()           // 是否打烊
  }
}
```

### 4.3 customerStore — 当前顾客

```js
{
  state: {
    current: null,       // 当前顾客对象
    servedToday: [],     // 今日已服务顾客ID列表
  },
  // 顾客对象结构:
  // { id, name, gender, patience: 'high'|'mid'|'low', wealth: 'high'|'mid'|'low',
  //   preferences: { sweet, salty, spicy, heat },  // 各-2~+2
  //   dish: '菜品名', background: '背景故事', isNPC: false }
  actions: {
    generate(dishLevel)  // 生成随机顾客（根据当前可用菜品）
    setCurrent(customer)
    clearCurrent()
    addServed(id)
  }
}
```

### 4.4 dialogStore — 对话记录

```js
{
  state: {
    messages: [],        // {role: 'customer'|'player', text, timestamp}
    roundCount: 0,       // 当前顾客已对话轮次
  },
  actions: {
    addMessage(role, text)
    clearMessages()
    incrementRound()
    resetRound()
  }
}
```

### 4.5 recipeStore — 菜谱

```js
{
  state: {
    recipes: [...],      // 全部菜品标准值表（7道）
    unlocked: ['麻婆豆腐','辣椒炒肉'],  // 已解锁菜品名
  },
  actions: {
    getRecipe(name)      // 获取菜品标准值 {sweet, salty, spicy, heat, price}
    unlock(name)         // 解锁菜品
    checkUnlock()        // 检查厨艺是否达到解锁条件
  }
}
```

### 4.6 progressStore — 剧情进度

```js
{
  state: {
    mainQuest: { stage: 0, status: 'locked' },  // 主线阶段与状态
    sideQuests: { 'cookoff': null, 'masterLi': null },  // 支线状态
    eventCooldown: {},  // 事件冷却记录 {eventName: lastTriggerDay}
  },
  actions: {
    advanceMainQuest(stage)
    startSideQuest(name)
    advanceSideQuest(name, step)
    triggerEvent(name)
    canTriggerEvent(name, currentDay)
  }
}
```

---

## 5. AI API 调用层

详见 **ADR-001**（AI对话接入方案）。核心要点：

```js
// services/aiService.js
async function callCustomerAI(systemPrompt, userMessage, options = {}) {
  const timeout = 5000  // 5秒超时
  try {
    const response = await fetchWithTimeout(API_ENDPOINT, {
      method: 'POST',
      headers: { 'Authorization': `Bearer ${getAPIKey()}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ model, messages: [
        { role: 'system', content: systemPrompt },
        { role: 'user', content: userMessage }
      ]}),
      signal: timeoutSignal(timeout)
    })
    return parseResponse(response)
  } catch (error) {
    if (error instanceof TimeoutError) {
      // 超时：触发思考中断 + 耐性耗尽，详见 prompt-engineering.md
      throw new DialogTimeoutError()
    }
    // API不可用：降级到预设回复池，详见 ADR-001 降级策略
    return getFallbackReply(options.customerContext)
  }
}
```

- **API Key 管理**：通过环境变量 `VITE_AI_API_KEY` 注入（开发期），生产环境通过代理服务器中转（详见 ADR-001）
- **超时处理**：5秒超时触发 `DialogTimeoutError`，由对话引擎捕获后输出思考中断语句 + 耐性耗尽语句
- **降级策略**：API 不可用时从预设回复池随机选取（按顾客性格分类）

---

## 6. 核心循环实现要点

核心循环的完整数据流与接口定义详见 **core-loop-spec.md**。架构层面的关键约束：

1. **做菜消耗1轮**：在 `useRoundBudget` 的 `consumeRound()` 中统一扣减，对话和做菜都调用同一接口
2. **满意度计算**：`useSatisfaction` 的 `computed` 自动响应玩家输入的四维值变化，实时预览满意度档位
3. **厨艺每日上限**：`playerStore.addCooking()` 内部检查 `cookingGainToday < 1`
4. **跨天重置**：`gameStore.startNewDay()` 重置轮次、厨艺日增长计数、检查菜品解锁、触发剧情判定

---

## 7. 构建与部署

### 7.1 Vite 配置要点

```js
// vite.config.js
export default defineConfig({
  plugins: [vue()],
  server: {
    port: 3000,
    proxy: {
      '/api': 'https://ai-proxy.example.com'  // AI API 代理（生产环境）
    }
  },
  build: {
    outDir: 'dist',
    assetsInlineLimit: 4096
  }
})
```

### 7.2 环境变量

```bash
# .env.development
VITE_AI_API_KEY=your_dev_key
VITE_AI_API_ENDPOINT=https://api.example.com/v1/chat

# .env.production
VITE_AI_API_ENDPOINT=/api/ai  # 通过代理服务器
```

### 7.3 部署

- 静态构建产物 `dist/` 部署到任意静态服务器（Nginx/CDN/GitHub Pages）
- AI API 通过反向代理中转，避免前端暴露 API Key
- 存档使用 localStorage，无需后端数据库
