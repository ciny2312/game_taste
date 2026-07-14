# ADR-003: 存档方案

| 字段 | 值 |
|------|-----|
| 状态 | 提议（待用户审批） |
| 日期 | 2026-07-11 |
| 决策者 | 程基岩（engineering-lead） |
| 影响 | 存档系统、核心循环、状态管理 |

## 上下文

游戏需要持久化以下数据（已敲定的存档内容）：
- 玩家属性（厨艺、名望、社交、金钱）
- 已解锁菜谱
- 剧情进度（主线/支线）
- 成就
- 当日轮次（当前天数、已用轮次）

纯前端 Web 应用，无后端数据库，须在浏览器本地存储。

## 备选方案

| 维度 | localStorage | IndexedDB |
|------|-------------|-----------|
| **容量** | 5~10 MB（足够） | 50 MB+（远超需求） |
| **API** | 同步，简单 `getItem/setItem` | 异步，事务式，API 复杂 |
| **数据类型** | 仅字符串（需 JSON 序列化） | 支持对象、Blob、File |
| **性能** | 同步阻塞主线程（小数据无感） | 异步非阻塞 |
| **浏览器兼容** | 全兼容 | 全兼容（IE 部分支持，本项目不考虑 IE） |
| **多存档槽** | 需手动管理多个 key | 天然支持多记录 |
| **学习成本** | 极低 | 中等 |
| **依赖库** | 无 | 建议 dexie.js 简化（但增加依赖） |

### 方案 A：localStorage（推荐）

单个 JSON 对象序列化存储，key = `qinghelou_save_v1`。

- 优点：零依赖、API 极简、同步读写无异步陷阱、5~10MB 远超存档需求
- 缺点：单存档槽（如需多存档需多个 key）、同步阻塞（存档<10KB 无感）

### 方案 B：IndexedDB

使用 IndexedDB（或 dexie.js 封装）存储存档对象。

- 优点：支持多存档槽、异步不阻塞、容量大
- 缺点：API 复杂、需引入 dexie.js 或手写 Promise 封装、对本项目存档规模 overkill

### 方案 C：localStorage 主 + IndexedDB 备

localStorage 存主存档，IndexedDB 存历史快照（自动备份）。

- 优点：兼具简单与安全
- 缺点：双系统维护复杂度翻倍，Hackathon 周期不值得

## 决策：方案 A — localStorage

### 理由

1. **存档数据量极小**：玩家属性(4字段) + 菜谱列表(最多7个) + 剧情进度 + 成就 + 当日轮次，总计 < 5KB，localStorage 5MB 绰绰有余
2. **零依赖**：无需引入 dexie.js 或其他库，符合 Hackathon 轻量化原则
3. **API 极简**：`JSON.stringify` / `JSON.parse` + `localStorage.setItem/getItem`，实现成本最低
4. **同步读写**：存档/读档时无需处理异步 Promise，核心循环逻辑更简单
5. **单存档足够**：本游戏为线性剧情经营，无需多存档槽（一个存档 + 自动覆盖即可）

### 存档结构 Schema

```javascript
// 存档 Schema v1.0.0
{
  // ── 元信息 ──
  version: "1.0.0",                    // 存档版本号（用于版本迁移）
  savedAt: "2026-07-11T14:30:00.000Z", // 保存时间戳（ISO 8601）
  playTime: 3600,                       // 游戏时长（秒，可选统计）

  // ── 玩家属性 ──
  player: {
    cooking: 5,                         // 厨艺（初始5）
    reputation: 0,                      // 名望（初始0）
    social: 0,                          // 社交（初始0）
    money: 0,                           // 金钱（初始0）
    cookingGainedToday: false,          // 今日厨艺是否已增长（每日上限标记）
  },

  // ── 菜谱 ──
  unlockedRecipes: [
    "mapo_tofu",        // 麻婆豆腐（初始）
    "chili_fried_meat", // 辣椒炒肉（初始）
    // "braised_pork",   // 红烧肉（厨艺≥10解锁）
    // "kung_pao_chicken", // 宫保鸡丁（厨艺≥20解锁）
    // "shuizhu_pork",   // 水煮肉片（支线1）
    // "duojiao_fish",   // 剁椒鱼头（支线2）
    // "buddha_jumps",   // 佛跳墙（主线）
  ],

  // ── 剧情进度 ──
  storyProgress: {
    mainQuest: "not_started",           // not_started | chenghai_visited | qian_test | inherited | failed
    sideQuests: {
      cooking_contest: "not_started",   // 厨艺大赛
      master_li: "not_started",         // 李师傅的愿望
    },
    flags: {},                          // 临时剧情标志位（如"程海是否已满意"）
  },

  // ── 成就 ──
  achievements: [],                     // 已获得成就ID列表

  // ── 当日状态 ──
  day: {
    currentDay: 1,                      // 当前天数
    roundsUsed: 0,                      // 今日已用轮次
    customersServedToday: 0,            // 今日已服务顾客数（统计用）
  },

  // ── 设置（可选） ──
  settings: {
    dialogueMode: "preset",             // 默认对话模式：preset | free
    autoSave: true,                     // 自动存档开关
  },
}
```

### 存档系统接口

```javascript
// modules/save-system.js

const SAVE_KEY = 'qinghelou_save';
const SAVE_VERSION = '1.0.0';

const SaveSystem = {
  /**
   * 保存游戏状态
   * @returns {boolean} 是否成功
   */
  save() {
    try {
      const saveData = {
        version: SAVE_VERSION,
        savedAt: new Date().toISOString(),
        ...this.serializeGameState(),
      };
      localStorage.setItem(SAVE_KEY, JSON.stringify(saveData));
      return true;
    } catch (e) {
      console.error('存档失败:', e);
      return false;
    }
  },

  /**
   * 加载存档
   * @returns {object|null} 存档数据，无存档返回 null
   */
  load() {
    try {
      const raw = localStorage.getItem(SAVE_KEY);
      if (!raw) return null;

      const data = JSON.parse(raw);

      // 版本迁移
      if (data.version !== SAVE_VERSION) {
        return this.migrate(data);
      }

      return data;
    } catch (e) {
      console.error('读档失败:', e);
      return null;
    }
  },

  /**
   * 检查是否有存档
   */
  hasSave() {
    return localStorage.getItem(SAVE_KEY) !== null;
  },

  /**
   * 删除存档（新游戏时调用）
   */
  clear() {
    localStorage.removeItem(SAVE_KEY);
  },

  /**
   * 序列化当前游戏状态为存档格式
   */
  serializeGameState() {
    return {
      player: { ...gameState.player },
      unlockedRecipes: [...gameState.unlockedRecipes],
      storyProgress: { ...gameState.storyProgress },
      achievements: [...gameState.achievements],
      day: { ...gameState.day },
      settings: { ...gameState.settings },
    };
  },

  /**
   * 将存档数据反序列化到游戏状态
   */
  deserializeToGameState(saveData) {
    Object.assign(gameState.player, saveData.player);
    gameState.unlockedRecipes = [...saveData.unlockedRecipes];
    Object.assign(gameState.storyProgress, saveData.storyProgress);
    gameState.achievements = [...saveData.achievements];
    Object.assign(gameState.day, saveData.day);
    Object.assign(gameState.settings, saveData.settings);
  },

  /**
   * 版本迁移
   */
  migrate(oldData) {
    // 版本迁移链：v0.9 → v1.0 → v1.1 → ...
    // 每个版本迁移函数处理结构变更
    let data = oldData;

    // if (data.version === '0.9.0') {
    //   data = migrate_0_9_to_1_0(data);
    // }
    // if (data.version === '1.0.0') {
    //   data = migrate_1_0_to_1_1(data);
    // }

    data.version = SAVE_VERSION;
    // 迁移后立即保存
    localStorage.setItem(SAVE_KEY, JSON.stringify(data));
    return data;
  },
};
```

### 版本迁移策略

```
旧版存档 → 检测 version → 执行迁移链 → 更新 version → 保存 → 返回

迁移链示例：
  v0.9.0 → migrate_0_9_to_1_0() → v1.0.0
  v1.0.0 → migrate_1_0_to_1_1() → v1.1.0
  ...

每个迁移函数职责：
  1. 补充新增字段的默认值
  2. 重命名/重构已变更的字段
  3. 删除废弃字段
  4. 处理数据格式变更
```

**迁移函数示例**（未来新增字段时）：

```javascript
function migrate_1_0_to_1_1(data) {
  // v1.1 新增了 playTime 字段
  if (data.playTime === undefined) {
    data.playTime = 0;
  }
  data.version = '1.1.0';
  return data;
}
```

### 自动存档触发点

```javascript
// 自动存档采用 debounce 策略，500ms 内多次状态变更合并为一次存档

const autoSave = debounce(() => SaveSystem.save(), 500);

// ── 触发点 ──

// 1. 每个顾客服务完成后（满意度判定+付款+属性更新后）
function onCustomerServed() {
  autoSave();
}

// 2. 每天打烊时
function onCloseShop() {
  SaveSystem.save(); // 打烊立即存档（不走 debounce）
}

// 3. 剧情事件完成后
function onStoryEventComplete() {
  SaveSystem.save(); // 剧情关键节点立即存档
}

// 4. 属性变化时（debounce）
watch(() => gameState.player, autoSave, { deep: true });

// 5. 轮次变化时（debounce）
watch(() => gameState.day.roundsUsed, autoSave);

// 6. 页面卸载时（兜底）
window.addEventListener('beforeunload', () => SaveSystem.save());
```

**触发点优先级**：

| 触发点 | 策略 | 理由 |
|--------|------|------|
| 顾客服务完成 | debounce 500ms | 频繁触发，合并存档 |
| 打烊 | 立即 | 关键节点，防止数据丢失 |
| 剧情事件完成 | 立即 | 关键节点 |
| 属性变化 | debounce 500ms | 频繁触发 |
| 轮次变化 | debounce 500ms | 频繁触发 |
| 页面卸载 | 立即 | 兜底保护 |

### 存档损坏处理

```javascript
load() {
  try {
    const raw = localStorage.getItem(SAVE_KEY);
    if (!raw) return null;

    const data = JSON.parse(raw);

    // 数据完整性校验
    if (!this.validate(data)) {
      console.warn('存档数据不完整，尝试恢复...');
      return this.attemptRecovery(data);
    }

    return data;
  } catch (e) {
    console.error('存档损坏:', e);
    // 存档完全损坏 → 提示玩家重新开始
    return null;
  }
}

validate(data) {
  // 校验必需字段
  const required = ['version', 'player', 'unlockedRecipes', 'day'];
  return required.every(key => key in data);
}

attemptRecovery(data) {
  // 尝试用默认值填充缺失字段
  return {
    ...DEFAULT_SAVE_DATA,
    ...data, // 已有字段覆盖默认值
  };
}
```

## 后果

**正面**：
- 零依赖、API 极简，实现成本最低
- 同步读写，核心循环无需处理异步存档
- 5MB 容量远超存档需求（< 5KB）
- 版本迁移链设计支持未来平滑升级

**负面**：
- 单存档槽（不支持多存档），但本游戏线性剧情无需多存档
- 同步阻塞（存档 < 5KB，实际无感知）
- localStorage 可能被用户手动清除（需 UI 提示"清除浏览器数据将丢失存档"）

**风险与缓解**：
- 风险：用户清除浏览器数据丢失存档 → 缓解：UI 提示 + 考虑未来增加导出/导入存档功能
- 风险：存档结构变更导致旧存档不兼容 → 缓解：版本迁移链 + 数据完整性校验 + 恢复机制
- 风险：自动存档频繁影响性能 → 缓解：debounce 500ms 合并存档 + localStorage 写入 < 1ms
