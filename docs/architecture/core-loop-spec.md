# 核心循环技术规格

| 字段 | 值 |
|------|-----|
| 版本 | 1.0.0 |
| 日期 | 2026-07-11 |
| 作者 | 程基岩（engineering-lead） |
| 关联 | ADR-001（AI对话）、ADR-002（轮次预算）、ADR-003（存档） |

## 概述

本文档定义游戏核心循环的完整数据流、模块接口、状态转换。核心循环是游戏最频繁执行的最小可玩单元：

```
顾客生成 → 展示 → 对话(调AI) → 做菜(消耗1轮) → 满意度判定 → 付款 → 属性更新 → 下一顾客/打烊
```

## 状态转换图

```mermaid
stateDiagram-v2
    [*] --> DayStart: 新一天开始

    DayStart --> CheckRounds: 轮次重置完成
    CheckRounds --> CustomerArrive: 还有剩余轮次
    CheckRounds --> DayEnd: 轮次耗尽(=0)

    CustomerArrive --> CustomerDisplay: 生成顾客属性\n设置对话上限
    CustomerDisplay --> DialogueChoice: 展示描述+剪影+点的菜

    DialogueChoice --> Dialogue: 玩家选择对话
    DialogueChoice --> Cooking: 玩家选择直接做菜

    Dialogue --> Dialogue: 继续对话(消耗1轮)
    Dialogue --> Cooking: 玩家选择做菜
    Dialogue --> Cooking: 顾客轮次耗尽\n输出耐心耗尽语句
    Dialogue --> Cooking: AI超时5s\n输出思考中断+耐心耗尽语句

    Cooking --> SatisfactionJudge: 玩家选定菜品属性\n消耗1轮
    SatisfactionJudge --> Payment: 计算满意度等级
    Payment --> AttrUpdate: 计算付款金额
    AttrUpdate --> SaveCheckpoint: 更新厨艺/名望/金钱
    SaveCheckpoint --> CheckRounds: 自动存档

    DayEnd --> NightEvent: 检查夜间事件(每2-3天)
    NightEvent --> DayStart: 跨天重置\nadvanceDay()
```

## 完整数据流

### 阶段 1：顾客生成（CustomerArrive）

```javascript
// 输入：无（随机生成）
// 输出：Customer 对象

Customer = {
  id: "cust_001",
  name: "王芳",                    // 随机姓名
  gender: "female",                // 随机性别
  patience: "medium",              // 随机耐心: high | medium | low
  wealth: "medium",                // 随机富裕: high | medium | low
  preferences: {
    sweet: -1,                     // 随机 -2~+2
    salty: 0,                      // 随机 -2~+2
    spicy: -2,                     // 随机 -2~+2
    heat: 1,                       // 随机 -2~+2
  },
  dishOrder: "chili_fried_meat",   // 随机点菜（从玩家已解锁菜谱中选）
  description: "一位穿着整洁的中年女士...",  // 外貌描述（暗示富裕程度）
  specialPref: null,               // 特殊偏好（如"辣椒炒肉辣度+1"），多数为 null
  dialogueHistory: [],             // 对话历史（初始空）
}
```

```javascript
// modules/customer-generator.js

const CustomerGenerator = {
  /**
   * 生成新顾客
   * @param {string[]} unlockedRecipes - 玩家已解锁菜谱ID列表
   * @returns {Customer}
   */
  generate(unlockedRecipes) {
    const name = randomFrom(NAME_POOL);
    const gender = randomFrom(['male', 'female']);
    const patience = weightedRandom({
      high: 0.3, medium: 0.5, low: 0.2
    });
    const wealth = weightedRandom({
      high: 0.2, medium: 0.5, low: 0.3
    });
    const preferences = {
      sweet: randomInt(-2, 2),
      salty: randomInt(-2, 2),
      spicy: randomInt(-2, 2),
      heat: randomInt(-2, 2),
    };
    const dishOrder = randomFrom(unlockedRecipes);
    const description = generateDescription(wealth, gender);

    return { id: genId(), name, gender, patience, wealth,
             preferences, dishOrder, description,
             specialPref: null, dialogueHistory: [] };
  },
};
```

### 阶段 2：顾客展示（CustomerDisplay）

```javascript
// 展示内容：
//   - 顾客描述（外貌描述，暗示富裕程度）
//   - 顾客剪影（视觉占位）
//   - 顾客点的菜
//   - 行动按钮：[开始对话] [直接做菜]

// 同时执行：
RoundManager.resetCustomerRounds(customer.patience);
// → 设置 currentCustomerRoundsLimit: high=10 / medium=5 / low=2
```

### 阶段 3：对话（Dialogue）

```javascript
// modules/dialogue-engine.js

const DialogueEngine = {
  /**
   * 发送消息（预设问题或自由输入）
   * @param {Customer} customer - 当前顾客
   * @param {string} message - 玩家消息
   * @returns {Promise<DialogueResult>}
   */
  async sendMessage(customer, message) {
    // 1. 检查轮次
    if (!RoundManager.canDialogueWithCurrentCustomer()) {
      return { type: 'exhausted', reply: getRandomStatement('patience_exhausted') };
    }

    // 2. 消耗 1 轮对话
    const { remaining, dayExhausted, customerExhausted } =
      RoundManager.consumeDialogueRound();

    // 3. 记录对话历史
    customer.dialogueHistory.push({ role: 'user', content: message });

    // 4. 调用 AI API（带5s超时）
    const result = await AIApi.chat(
      buildMessages(customer),
      { timeout: 5000 }
    );

    // 5. 处理结果
    if (result.timeout) {
      // 超时 → 思考中断 + 耐心耗尽
      const interrupt = getRandomStatement('thinking_interrupted');
      const exhausted = getRandomStatement('patience_exhausted');
      customer.dialogueHistory.push({ role: 'assistant', content: interrupt });
      return { type: 'timeout', reply: interrupt, followUp: exhausted,
               endDialogue: true };
    }

    if (result.error) {
      // API错误 → 降级回复
      const fallback = getFallbackReply(customer.preferences, message);
      customer.dialogueHistory.push({ role: 'assistant', content: fallback });
      return { type: 'fallback', reply: fallback,
               endDialogue: customerExhausted };
    }

    // 6. 正常回复
    customer.dialogueHistory.push({ role: 'assistant', content: result.reply });

    // 7. 检查顾客轮次是否耗尽
    if (customerExhausted) {
      const exhausted = getRandomStatement('patience_exhausted');
      return { type: 'normal', reply: result.reply, followUp: exhausted,
               endDialogue: true };
    }

    // 8. 检查每日轮次是否耗尽
    if (dayExhausted) {
      return { type: 'normal', reply: result.reply, endDialogue: true,
               dayExhausted: true };
    }

    return { type: 'normal', reply: result.reply, endDialogue: false };
  },
};
```

### 阶段 4：做菜（Cooking）

```javascript
// 做菜阶段：玩家选定菜品 + 四维属性值

// 输入：
cookingInput = {
  dishId: "chili_fried_meat",     // 选择的菜品
  attributes: {
    sweet: 4,                      // 玩家设定的甜度 (0~10)
    salty: 6,                      // 玩家设定的咸度 (0~10)
    spicy: 0,                      // 玩家设定的辣度 (0~10)
    heat: 8,                       // 玩家设定的火候 (0~10)
  },
};

// 做菜消耗 1 轮
const { remaining, dayExhausted } = RoundManager.consumeCookingRound();
```

### 阶段 5：满意度判定（SatisfactionJudge）

```javascript
// modules/dish-judge.js

const DishJudge = {
  /**
   * 判定满意度
   * @param {object} actualAttr - 玩家做的菜品属性 {sweet, salty, spicy, heat}
   * @param {Customer} customer - 顾客对象（含偏好）
   * @param {number} cookingSkill - 玩家厨艺值
   * @returns {{ level: string, deviation: number, adjustedDeviation: number, details: object }}
   */
  judge(actualAttr, customer, cookingSkill) {
    // 1. 计算顾客期望值 = 菜品标准值 + 顾客偏好（钳制到0~10）
    const dish = DISHES[customer.dishOrder];
    const expected = {
      sweet:  clamp(dish.sweet  + customer.preferences.sweet,  0, 10),
      salty:  clamp(dish.salty  + customer.preferences.salty,  0, 10),
      spicy:  clamp(dish.spicy  + customer.preferences.spicy,  0, 10),
      heat:   clamp(dish.heat   + customer.preferences.heat,   0, 10),
    };

    // 2. 计算偏差 D = Σ|Δ|
    const delta = {
      sweet:  Math.abs(actualAttr.sweet  - expected.sweet),
      salty:  Math.abs(actualAttr.salty  - expected.salty),
      spicy:  Math.abs(actualAttr.spicy  - expected.spicy),
      heat:   Math.abs(actualAttr.heat   - expected.heat),
    };
    const D = delta.sweet + delta.salty + delta.spicy + delta.heat; // 0~8（每维0~2）

    // ⚠️ 注意：D的理论最大值是8（四维各偏2），但实际玩家可能偏更多
    //         按设计文档，D取值0~8，超出8按8计
    const deviation = Math.min(D, 8);

    // 3. 厨艺容差 T = floor(厨艺 / 5)
    const tolerance = Math.floor(cookingSkill / 5);

    // 4. 调整偏差 D' = max(0, D - T)
    const adjustedDeviation = Math.max(0, deviation - tolerance);

    // 5. 满意度等级
    let level;
    if (adjustedDeviation <= 1) level = 'high';      // 高：D'≤1
    else if (adjustedDeviation <= 3) level = 'medium'; // 中：D'=2~3
    else level = 'low';                                // 低：D'≥4

    return {
      level,                // 'high' | 'medium' | 'low'
      deviation,            // D：原始偏差
      adjustedDeviation,    // D'：调整后偏差
      tolerance,            // T：厨艺容差
      expected,             // 顾客期望值
      delta,                // 各维偏差
      details: { D, T: tolerance, D_prime: adjustedDeviation },
    };
  },
};

// 工具函数
function clamp(val, min, max) {
  return Math.max(min, Math.min(max, val));
}
```

**满意度计算示例**：

```
菜品：辣椒炒肉（标准值：甜4/咸6/辣2/火候8）
顾客偏好：甜+1/咸0/辣-2/火候0
顾客期望：甜5/咸6/辣0/火候8
玩家厨艺：5 → 容差 T = floor(5/5) = 1

玩家做菜：甜5/咸6/辣0/火候8（完美匹配）
  D = |5-5| + |6-6| + |0-0| + |8-8| = 0
  D' = max(0, 0-1) = 0 → 满意度「高」✓

玩家做菜：甜4/咸6/辣2/火候8（标准值，未调口味）
  D = |4-5| + |6-6| + |2-0| + |8-8| = 1 + 0 + 2 + 0 = 3
  D' = max(0, 3-1) = 2 → 满意度「中」

玩家做菜：甜4/咸6/辣2/火候8，厨艺=10 → T=2
  D = 3（同上）
  D' = max(0, 3-2) = 1 → 满意度「高」（厨艺提升后容差更大）
```

### 阶段 6：付款（Payment）

```javascript
// modules/payment.js

const PaymentCalculator = {
  /**
   * 计算付款金额
   * @param {string} dishId - 菜品ID
   * @param {string} satisfaction - 满意度等级: 'high' | 'medium' | 'low'
   * @param {string} wealth - 顾客富裕程度: 'high' | 'medium' | 'low'
   * @returns {number} 付款金额
   */
  calculate(dishId, satisfaction, wealth) {
    const dish = DISHES[dishId];
    const basePrice = dish.price;  // 麻婆豆腐30/辣椒炒肉35/红烧肉80/宫保鸡丁60

    // 富裕额外款 x
    const wealthBonus = { high: 500, medium: 100, low: 0 };
    const x = wealthBonus[wealth];

    let payment;
    switch (satisfaction) {
      case 'high':
        // 单价 + 随机 [x/2, x]
        payment = basePrice + randomFloat(x / 2, x);
        break;
      case 'medium':
        // 单价 + 随机 [0, x/2]
        payment = basePrice + randomFloat(0, x / 2);
        break;
      case 'low':
        // 单价
        payment = basePrice;
        break;
    }

    return Math.round(payment);
  },
};
```

### 阶段 7：属性更新（AttrUpdate）

```javascript
// modules/player-state.js

const PlayerState = {
  /**
   * 顾客服务完成后更新玩家属性
   * @param {string} satisfaction - 满意度等级
   * @param {number} payment - 付款金额
   * @param {boolean} isFirstSuccess - 是否首次令该顾客满意
   */
  updateAfterServing(satisfaction, payment, isFirstSuccess) {
    const p = gameState.player;

    // 1. 金钱 += 付款
    p.money += payment;

    // 2. 厨艺增长：仅满意度高时 +1，每日上限 +1
    if (satisfaction === 'high' && !p.cookingGainedToday) {
      p.cooking++;
      p.cookingGainedToday = true;
      // 检查是否解锁新菜谱
      this.checkRecipeUnlock(p.cooking);
    }

    // 3. 名望增长：首次令某顾客满意时 +1
    if (satisfaction === 'high' && isFirstSuccess) {
      p.reputation++;
    }

    // 4. 检查成就
    this.checkAchievements();
  },

  /**
   * 检查厨艺解锁菜谱
   */
  checkRecipeUnlock(cooking) {
    if (cooking >= 10 && !gameState.unlockedRecipes.includes('braised_pork')) {
      gameState.unlockedRecipes.push('braised_pork');
      // 触发解锁通知 UI
    }
    if (cooking >= 20 && !gameState.unlockedRecipes.includes('kung_pao_chicken')) {
      gameState.unlockedRecipes.push('kung_pao_chicken');
    }
  },

  checkAchievements() {
    const p = gameState.player;
    // 好店与好人：10 < 名望 < 20
    // 誉满兰城：20 < 名望 < 50
    // 名震江湖：名望 > 50
    // ... 其他成就判定
  },
};
```

### 阶段 8：下一顾客 / 打烊

```javascript
// modules/core-loop.js

const CoreLoop = {
  /**
   * 顾客服务完成后，决定下一步
   */
  onCustomerServed() {
    // 1. 自动存档
    SaveSystem.save();

    // 2. 检查轮次
    if (RoundManager.getRemaining() <= 0) {
      // 轮次耗尽 → 打烊
      this.closeShop();
    } else {
      // 还有轮次 → 下一位顾客
      this.nextCustomer();
    }
  },

  nextCustomer() {
    // 检查是否触发剧情（主线/支线/日常事件）
    const storyEvent = StorySystem.checkTrigger();
    if (storyEvent) {
      // 触发剧情，剧情完成后继续
      StorySystem.startEvent(storyEvent, () => this.serveNewCustomer());
    } else {
      this.serveNewCustomer();
    }
  },

  serveNewCustomer() {
    const customer = CustomerGenerator.generate(gameState.unlockedRecipes);
    gameState.currentCustomer = customer;
    RoundManager.resetCustomerRounds(customer.patience);
    // UI 切换到顾客展示界面
  },

  closeShop() {
    // 1. 打烊存档
    SaveSystem.save();
    // 2. 打烊过渡 UI
    // 3. 检查夜间事件（日常事件每2-3天触发）
    const nightEvent = StorySystem.checkNightEvent();
    if (nightEvent) {
      StorySystem.startEvent(nightEvent, () => this.advanceDay());
    } else {
      this.advanceDay();
    }
  },

  advanceDay() {
    RoundManager.advanceDay();
    // 重置每日厨艺增长标记
    gameState.player.cookingGainedToday = false;
    // 新一天开始
  },
};
```

## 模块接口总览

```
┌─────────────────────────────────────────────────────────────┐
│                      CoreLoop (核心循环协调器)                │
│  onCustomerServed() → nextCustomer() / closeShop()           │
└──────┬──────────┬──────────┬──────────┬──────────┬──────────┘
       │          │          │          │          │
       ▼          ▼          ▼          ▼          ▼
┌──────────┐ ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌──────────┐
│Customer  │ │Dialogue  │ │DishJudge │ │Payment   │ │Player    │
│Generator │ │Engine    │ │          │ │Calculator│ │State     │
├──────────┤ ├──────────┤ ├──────────┤ ├──────────┤ ├──────────┤
│generate()│ │sendMsg() │ │judge()   │ │calc()    │ │update()  │
│          │ │          │ │          │ │          │ │unlock()  │
└──────────┘ └────┬─────┘ └──────────┘ └──────────┘ └──────────┘
                  │
                  ▼
            ┌──────────┐     ┌──────────────┐
            │AI Api    │────→│Round Manager │
            │(云函数/  │     │consumeDialog │
            │ 直连)    │     │consumeCook   │
            └──────────┘     │getRemaining  │
                             └──────────────┘
                  │
                  ▼
            ┌──────────┐
            │SaveSystem│
            │save/load │
            └──────────┘
```

### 接口定义汇总

| 模块 | 方法 | 输入 | 输出 |
|------|------|------|------|
| CustomerGenerator | `generate(unlockedRecipes)` | 已解锁菜谱数组 | Customer 对象 |
| DialogueEngine | `sendMessage(customer, message)` | 顾客对象, 玩家消息 | Promise<DialogueResult> |
| AIApi | `chat(messages, options)` | 消息数组, 超时选项 | Promise<{reply, timeout, error}> |
| RoundManager | `consumeDialogueRound()` | 无 | {remaining, dayExhausted, customerExhausted} |
| RoundManager | `consumeCookingRound()` | 无 | {remaining, dayExhausted} |
| RoundManager | `resetCustomerRounds(patience)` | patience: high/medium/low | void |
| RoundManager | `advanceDay()` | 无 | void |
| DishJudge | `judge(actualAttr, customer, cookingSkill)` | 菜品属性, 顾客, 厨艺 | {level, deviation, adjustedDeviation, details} |
| PaymentCalculator | `calculate(dishId, satisfaction, wealth)` | 菜品ID, 满意度, 富裕 | number (付款金额) |
| PlayerState | `updateAfterServing(satisfaction, payment, isFirstSuccess)` | 满意度, 付款, 是否首次 | void |
| SaveSystem | `save()` / `load()` / `hasSave()` | 无 | boolean / object|null / boolean |
| StorySystem | `checkTrigger()` / `startEvent(event, callback)` | 无/事件,回调 | event|null / void |

## 菜品数据定义

```javascript
// data/dishes.js

const DISHES = {
  mapo_tofu: {
    id: 'mapo_tofu',
    name: '麻婆豆腐',
    price: 30,
    unlockCooking: 0,     // 初始解锁
    attributes: { sweet: 2, salty: 6, spicy: 7, heat: 7 },
  },
  chili_fried_meat: {
    id: 'chili_fried_meat',
    name: '辣椒炒肉',
    price: 35,
    unlockCooking: 0,     // 初始解锁
    attributes: { sweet: 4, salty: 6, spicy: 2, heat: 8 },
  },
  braised_pork: {
    id: 'braised_pork',
    name: '红烧肉',
    price: 80,
    unlockCooking: 10,    // 厨艺≥10解锁
    attributes: { sweet: 5, salty: 4, spicy: 1, heat: 6 },
  },
  kung_pao_chicken: {
    id: 'kung_pao_chicken',
    name: '宫保鸡丁',
    price: 60,
    unlockCooking: 20,    // 厨艺≥20解锁
    attributes: { sweet: 3, salty: 5, spicy: 4, heat: 7 },
  },
  // 隐藏菜谱（剧情获得）
  shuizhu_pork: {
    id: 'shuizhu_pork',
    name: '水煮肉片',
    price: 50,
    unlockCooking: null,  // 支线剧情获得
    attributes: { sweet: 1, salty: 7, spicy: 9, heat: 8 },
  },
  duojiao_fish: {
    id: 'duojiao_fish',
    name: '剁椒鱼头',
    price: 70,
    unlockCooking: null,  // 支线剧情获得
    attributes: { sweet: 2, salty: 8, spicy: 8, heat: 7 },
  },
  buddha_jumps: {
    id: 'buddha_jumps',
    name: '佛跳墙',
    price: 200,
    unlockCooking: null,  // 主线剧情获得
    attributes: { sweet: 4, salty: 5, spicy: 0, heat: 6 },
  },
};
```

> ⚠️ **待确认**：菜品标准四维属性值为架构师根据菜名合理预估，需 GDD 确认或微调。当前数值仅用于技术规格验证。
