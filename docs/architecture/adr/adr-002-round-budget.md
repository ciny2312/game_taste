# ADR-002: 对话/做菜 20 轮预算系统设计

| 字段 | 值 |
|------|-----|
| 状态 | 提议（待用户审批） |
| 日期 | 2026-07-11 |
| 决策者 | 程基岩（engineering-lead） |
| 影响 | 轮次管理器、对话引擎、做菜模块、核心循环、存档系统 |

## 上下文

游戏的核心资源约束是**每日 20 轮预算制**：对话与做菜共享同一资源池。

已敲定的业务规则（不可修改）：
- 每日总预算 **20 轮**，对话和做菜共用
- **做菜消耗 1 轮**（无论满意度高低）
- 每日总对话上限 20 轮（与做菜共享池）
- 单顾客对话上限由耐心决定：**高=10轮 / 中=5轮 / 低=2轮**
- 轮次用完即**打烊**，当天结束
- 跨天重置为 20 轮

## 备选方案

### 方案 A：统一轮次池（推荐）

对话和做菜从同一个 `roundsRemaining` 池中扣减。每次对话 -1，每次做菜 -1。

- 优点：实现简单、逻辑清晰、玩家决策有张力（对话多了做菜就少了）
- 缺点：需确保做菜一定扣减（即使跳过对话直接做菜也扣 1 轮）

### 方案 B：分池管理

对话 20 轮 + 做菜独立计数（不限或另设上限）。

- 优点：做菜不受对话挤压
- 缺点：**与已敲定规则冲突**（规则明确"对话+做菜共享同一资源池"），否决

### 方案 C：双计数器交叉校验

`dialogueRounds` + `cookingRounds`，总和不超过 20。

- 优点：统计更细
- 缺点：增加复杂度，且本质等价于方案 A

## 决策：方案 A — 统一轮次池

### 数据结构

```javascript
// store/game-state.js — 轮次相关状态

const dayState = {
  // ── 每日全局 ──
  currentDay: 1,              // 当前天数
  roundsTotal: 20,            // 每日总预算（常量）
  roundsUsed: 0,              // 今日已用轮次
  // roundsRemaining = roundsTotal - roundsUsed（computed，不存储）

  // ── 当前顾客 ──
  currentCustomerRoundsUsed: 0,   // 当前顾客已对话轮次
  currentCustomerRoundsLimit: 0,  // 当前顾客对话上限（由耐心决定：高10/中5/低2）
};
```

### 扣减逻辑

```javascript
// modules/round-manager.js

const RoundManager = {
  /**
   * 消耗 1 轮对话
   * @returns {{ remaining: number, dayExhausted: boolean, customerExhausted: boolean }}
   */
  consumeDialogueRound() {
    const state = gameState.day;

    // 前置检查：是否还有轮次
    if (state.roundsUsed >= state.roundsTotal) {
      return { remaining: 0, dayExhausted: true, customerExhausted: true };
    }

    // 扣减全局轮次
    state.roundsUsed++;

    // 扣减当前顾客轮次
    state.currentCustomerRoundsUsed++;

    const remaining = state.roundsTotal - state.roundsUsed;
    const dayExhausted = remaining <= 0;
    const customerExhausted =
      state.currentCustomerRoundsUsed >= state.currentCustomerRoundsLimit;

    return { remaining, dayExhausted, customerExhausted };
  },

  /**
   * 消耗 1 轮做菜
   * 做菜一定消耗 1 轮，无论满意度高低、无论是否对话过
   * @returns {{ remaining: number, dayExhausted: boolean }}
   */
  consumeCookingRound() {
    const state = gameState.day;

    state.roundsUsed++;

    const remaining = state.roundsTotal - state.roundsUsed;
    const dayExhausted = remaining <= 0;

    return { remaining, dayExhausted };
  },

  /**
   * 获取剩余轮次（computed）
   */
  getRemaining() {
    return gameState.day.roundsTotal - gameState.day.roundsUsed;
  },

  /**
   * 当前顾客是否还能对话
   */
  canDialogueWithCurrentCustomer() {
    const s = gameState.day;
    return s.roundsUsed < s.roundsTotal
        && s.currentCustomerRoundsUsed < s.currentCustomerRoundsLimit;
  },

  /**
   * 重置当前顾客对话计数（新顾客到来时调用）
   * @param {string} patience - 'high' | 'medium' | 'low'
   */
  resetCustomerRounds(patience) {
    const limits = { high: 10, medium: 5, low: 2 };
    gameState.day.currentCustomerRoundsUsed = 0;
    gameState.day.currentCustomerRoundsLimit = limits[patience] ?? 5;
  },

  /**
   * 跨天重置
   */
  advanceDay() {
    gameState.day.currentDay++;
    gameState.day.roundsUsed = 0;
    gameState.day.currentCustomerRoundsUsed = 0;
    gameState.day.currentCustomerRoundsLimit = 0;
  },
};
```

### 做菜消耗 1 轮的边界处理

| 场景 | 处理 |
|------|------|
| 玩家对话 0 轮直接做菜 | 做菜消耗 1 轮，roundsUsed: 0→1 |
| 玩家对话耗尽后做菜 | 做菜消耗 1 轮，roundsUsed: N→N+1 |
| 剩余 1 轮时做菜 | 做菜消耗最后 1 轮，roundsUsed: 19→20，打烊 |
| 剩余 0 轮时尝试做菜 | 不可能——轮次为 0 时已打烊，无法进入做菜环节 |

**关键约束**：做菜动作一定在对话之后（或跳过对话直接做菜），不会出现"轮次已用完但还能做菜"的情况，因为打烊判定在每次轮次扣减后立即执行。

### 打烊判定

```javascript
/**
 * 打烊判定 — 在每次轮次扣减后调用
 * @returns {boolean} 是否打烊
 */
function checkCloseShop() {
  return RoundManager.getRemaining() <= 0;
}

// 打烊流程
function onCloseShop() {
  // 1. 结算当日收益（可选统计）
  // 2. 自动存档
  SaveSystem.save();
  // 3. 触发打烊过渡（UI 动画/文字）
  // 4. 检查是否触发夜间事件（日常事件每2-3天触发）
  // 5. 跨天重置
  RoundManager.advanceDay();
  // 6. 进入新一天
}
```

### 打烊时序图

```
玩家做菜（消耗最后1轮）
  │
  ▼
consumeCookingRound() → remaining = 0
  │
  ▼
checkCloseShop() → true
  │
  ▼
┌─────────────────────────────┐
│  打烊流程                    │
│  1. 满意度判定 + 付款（已完成）│
│  2. 属性更新（已完成）         │
│  3. 自动存档                  │
│  4. 打烊过渡 UI               │
│  5. 检查夜间事件              │
│  6. advanceDay() 跨天重置     │
│  7. 新一天开始                │
└─────────────────────────────┘
```

### 跨天重置

```javascript
advanceDay() 执行内容：
  currentDay:              1 → 2
  roundsUsed:              N → 0    // 重置为满
  currentCustomerRoundsUsed: N → 0
  currentCustomerRoundsLimit: N → 0  // 等下一位顾客到来时设置
```

**跨天不重置的内容**（持久状态）：
- 玩家属性（厨艺/名望/社交/金钱）
- 已解锁菜谱
- 剧情进度
- 成就
- 厨艺每日增长上限标记（`cookingGainedToday`）→ 重置为 false

### 厨艺每日上限联动

```javascript
// 厨艺增长：仅满意度高时 +1，每日上限 +1
// 跨天重置时一并重置标记

advanceDay() {
  // ... 轮次重置 ...
  gameState.player.cookingGainedToday = false; // 重置每日厨艺增长标记
}

// 厨艺增长检查
function tryGainCooking(satisfactionLevel) {
  if (satisfactionLevel !== 'high') return false;
  if (gameState.player.cookingGainedToday) return false; // 今日已增长

  gameState.player.cooking++;
  gameState.player.cookingGainedToday = true;
  return true;
}
```

## 完整轮次消耗场景示例

```
【第1天，耐心=中的顾客到来，上限5轮】

轮次 1: 玩家问"您能吃辣吗？"        → AI回复"不太能吃辣"      remaining=19
轮次 2: 玩家问"口味偏甜还是偏咸？"    → AI回复"我喜欢偏甜的"     remaining=18
轮次 3: 玩家问"火候有什么要求？"      → AI回复"正常就行"        remaining=17
        → 顾客轮次已用3/5，还能对话2轮
轮次 4: 玩家问"咸度呢？"             → AI回复"清淡一点"        remaining=16
        → 顾客轮次已用4/5，还能对话1轮
轮次 5: 玩家问"还有别的偏好吗？"      → AI回复"就这些了"        remaining=15
        → 顾客轮次用尽(5/5)，顾客耐心耗尽，结束对话

做菜:   玩家做辣椒炒肉                → 消耗1轮                remaining=14
        → 满意度判定 → 付款 → 属性更新
        → 下一位顾客到来，重置顾客轮次

【如此循环，直到 remaining=0 → 打烊】
```

## 后果

**正面**：
- 统一池模型简单直观，玩家易理解"对话和做菜争抢资源"的张力
- `consumeDialogueRound` 和 `consumeCookingRound` 分离，职责清晰
- 打烊判定在每次扣减后即时执行，不会出现越界

**负面**：
- 做菜强制消耗 1 轮意味着"20 轮最多服务 20 位顾客（每人直接做菜不对话）"或"20 轮最少服务 1 位顾客（对话 19 轮 + 做菜 1 轮）"，需在 GDD 中确认此范围符合设计意图
- 低耐心顾客（2 轮上限）对话空间极小，需确保预设问题足够高效

**风险与缓解**：
- 风险：玩家全部跳过对话直接做菜，失去 AI 对话核心体验 → 缓解：GDD 设计上鼓励对话（满意度低时收益低），UI 引导对话选项
- 风险：存档时轮次状态不一致 → 缓解：每次轮次变更后立即触发自动存档（debounce 500ms）
