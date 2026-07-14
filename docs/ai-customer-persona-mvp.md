# 庆和楼 AI 顾客「人设一致性 + 抗无聊」MVP 设计草案

> 状态：纯设计草案，**未改动任何 `.gd` 文件**。
> 范围：MVP 仅覆盖**随机顾客**（spawn 时 `_spawn_random` 路径），特殊 NPC（钱老/李师傅/美食博主/评委/程海）保留现有强制人设分支，后续再补卡（见 §8）。
> 目标：用「spawn 一次性生成人设卡（single source of truth）」根治三段人设漂移、成人被幼稚化、娃娃腔从非儿童口中冒出、诗化比喻；用「原型池 + 钩子」抗多轮无聊。

---

## §0 现状核实（引用真实字段/函数，供评审锚定）

三个 AI 入口都在 `AIService.gd`，注入字段**不对称**：

| 函数 | 位置 | 注入字段 | 问题 |
|---|---|---|---|
| `generate_description` → `_build_description_prompt` (L338) | 外貌 | `age`(rough) / `gender` / `wealth` / `personality` | 较全，但**自行想象身份** |
| `call_customer_ai` → `_build_system_prompt` (L434) | 对话 | `name` / `gender` / `dish` / `preferences`(四维) / `max_dialog_rounds` / `dialog_round`；仅 `if age=="child"` 才有年龄分支 | **缺 `age` 全量注入、缺 `personality` 注入**（仅特殊 NPC 走强制分支补）。最弱一环 → 成人被幼稚化、非儿童冒娃娃腔 |
| `generate_reaction` → `_build_reaction_prompt` (L186) | 评价 | `name` / `age` / `gender` / `personality` / `dish` / `level` / `recipe` | 较全，但 voice 无约束，可能诗化 |

**与 brief 的两处不一致（已就地核实）：**
- `CHILD_DISH_DESC` 实际在 **`CustomerManager.gd` L119**，不在 `AIService.gd`。
- `PERSONALITIES` 实际在 **`CustomerManager.gd` L10**（`["豪爽","挑剔","和蔼","急性子","文艺","话痨"]`），不在 `AIService.gd`。
- `customer` 字典现有字段（`CustomerManager.generate` L48-64）：`id / name / gender / age / patience / wealth / preferences / personality / dish / recipe / max_dialog_rounds / portrait / description / greet / is_npc`；NPC 额外有 `npc_id`。
- 现有引号约定：`AIService.gd` L54-63 已用全角「」包裹对白，证明双引号 GDScript 串内禁嵌 ASCII `"` 的坑已存在（见 §7）。

---

## §1 设计原则（已获认可）

1. **Single Source of Truth**：spawn 时只生成**一次**一张紧凑人设卡，存进 `customer["persona"]`。外貌 / 对话 / 评价**三处全部读这张卡**，不再各自想象身份。
2. **不增加 API 调用**：外貌那次调用（`generate_description`）顺手产出人设卡；后续对话 / 评价读卡，不重生成。
3. **原型池 + 随机化控成本**：8 个顾客原型，每个给身世骨架 + 2-3 钩子模板；spawn 选原型 → 随机化 specifics（姓名/点的菜/今日心情）→ 生成紧凑卡。
4. **Mock 降级**：按原型池模板拼等价卡，离线也新鲜（不依赖 API）。
5. **钩子可被对话调用**：明确告诉对话 AI「可以自然地聊这些非口味话题」，并给轻量正反馈思路（触发钩子聊天给微量社交/名望，**可选，先不强制**）。

---

## §2 人设卡 Schema（交付物 1）

人设卡 = `customer["persona"]`，一个 `Dictionary`。客观属性（`age_band` / `personality` / `wealth`）在卡内**镜像**自 `customer` 散字段，保证「三处只读一张卡」；叙事字段（`identity` / `voice` / `mood` / `hooks` / `taboos`）为新字段，由 spawn 时一次性产出。

```gdscript
# customer["persona"]: Dictionary —— 人设卡（single source of truth）
{
    "identity":    String,   # 新：身份一句（15-25 字），如「三十二岁的程序员，今晚还要赶完方案才敢回家」
    "voice":       String,   # 新：声音设定一句（15-30 字），说明这个顾客怎么说话（口吻/语速/用词）
    "age_band":    String,   # 复用 customer.age（child/young/middle/elderly），卡内镜像便于单源读取
    "personality": String,   # 复用 customer.personality（豪爽/挑剔/和蔼/急性子/文艺/话痨）
    "wealth":      String,   # 复用 customer.wealth（high/mid/low）
    "mood":        String,   # 新：今日心情一句（10-20 字），原型随机化产物（如「今天被需求改了三遍，有点烦」）
    "hooks":       Array,    # 新：1-2 个话题钩子（String），可被对话自然聊起的非口味话题
    "taboos":      Array,    # 新：禁忌清单（String），含成人护栏具体项（禁诗化/禁娃娃腔/禁跺脚等）
}
```

**完整示例字典（加班族，young）：**

```gdscript
customer["persona"] = {
    "identity":    "三十二岁的程序员，今晚还要赶完一个方案才敢回家",
    "voice":       "语速快、惜字如金，疲惫但客气，偶尔叹气",
    "age_band":    "young",
    "personality": "急性子",
    "wealth":      "mid",
    "mood":        "今天被需求改了三遍，有点烦",
    "hooks": [
        "为什么今天来：其实是躲公司清静一会儿，顺便吃口热乎的",
        "食物记忆：小时候妈妈做的番茄炒蛋，是自己唯一会做的菜",
    ],
    "taboos": [
        "禁止诗化比喻，用大白话讲感受",
        "禁止娃娃腔 / 卖萌语气词『~』，成人用正常口吻",
        "禁止『（跺脚）』『（嘟嘴）』等小孩动作描写",
    ],
}
```

**原型种子（spawn 瞬时用，可只存 `archetype_id`）：** 见 §4，不需要常驻卡内；`generate_description` 读 `ARCHETYPE_POOL[archetype_id]` 产出上面的卡。

---

## §3 顾客原型池（交付物 2 · 8 个骨架）

> 每个原型含：`age_bands`（允许的年龄段，spawn 时**由此决定 age**，根治「退休教师被幼稚化」）/ `identity` 模板 / `voice` / 口味提示 / 2 个 `hooks` 模板 / `taboos` / 一句示例开场白。
> 字段名尽量贴合现有代码：`personality` 沿用 `PERSONALITIES`，`prefs` 仍由 `CustomerManager.generate` 随机四维，`age` 改为由原型决定。

### 1. 加班族
- **age_bands**：`["young","middle"]`
- **identity**：`<age>的<职业感>上班族，今天（加班 / 刚被改需求）才溜出来吃口饭`
- **voice**：语速快、惜字如金，疲惫但客气，偶尔叹气
- **口味**：随意不挑；可偏重口提神（prefs 仍随机，不强制）
- **hooks**：① 为什么来：躲公司清静 / 赶完活奖励自己一顿 ② 食物记忆：妈妈做的某道家常菜
- **taboos**：禁诗化、禁娃娃腔、禁「（跺脚）」、禁「~」
- **开场白**：「老板，来份<dish>，快点儿，我一会儿还得回公司。」

### 2. 带娃家长
- **age_bands**：`["middle"]`
- **identity**：`三四十岁的家长，带娃溜达顺便吃顿省事的`
- **voice**：温和絮叨，句里句外替孩子着想，和老板像邻里闲聊
- **口味**：孩子忌口（如不吃辣/香菜）体现在对话；**成人自己正常口吻**
- **hooks**：① 为什么来：孩子闹着要吃 / 周末难得带出来 ② 小情绪：辅导作业快崩溃，吃顿好的缓缓
- **taboos**：成人用正常口吻（不跺脚不卖萌）；孩子是另一人，成人描述孩子可用「我家娃」，但成人自己**绝不**娃娃腔
- **开场白**：「老板，给孩子来份<dish>，不要太辣啊。」

### 3. 老街坊
- **age_bands**：`["elderly","middle"]`
- **identity**：`在这片住了几十年的老街坊，看这店从小摊长起来`
- **voice**：慢悠悠、带点怀旧，爱聊从前，称谓客气
- **口味**：味觉偏重（现有「老年咸度 +1」逻辑可保留）
- **hooks**：① 食物记忆：记得这店最早卖什么 / 老伴以前爱点啥 ② 为什么来：习惯成自然，遛弯顺路
- **taboos**：禁幼稚化（老人绝不「跺脚」「~」）；禁诗化
- **开场白**：「小林啊，老样子，来份<dish>。」

### 4. 失意青年
- **age_bands**：`["young"]`
- **identity**：`二十出头、最近有点丧的年轻人，一个人来吃`
- **voice**：低落、简短，不太主动，偶有自嘲
- **口味**：重口安慰型（辣/咸偏重）或没胃口都行
- **hooks**：① 为什么来：刚分手 / 失业，不想回家面对空屋子 ② 食物记忆：以前和朋友常来的店
- **taboos**：禁诗化比喻（「像一首远方的诗」式绝对禁止）；禁娃娃腔
- **开场白**：「……一份<dish>吧，随便做。」

### 5. 退休教师 / 老人
- **age_bands**：`["elderly"]`
- **identity**：`退休的老教师，说话有板有眼，爱讲道理`
- **voice**：文雅、用词清楚讲究，但不矫情不文艺腔，像一个有文化的老人
- **口味**：清淡、少油（老年常见）
- **hooks**：① 为什么来：一个人吃饭图个干净顺口 ② 食物记忆：教过的学生 / 当年食堂的味道
- **taboos**：禁「（跺脚）」等小孩动作；禁娃娃腔；禁诗化比喻（讲道理用大白话）
- **开场白**：「老板，给我来份<dish>，少放点油。」

### 6. 小吃货夫妻
- **age_bands**：`["young"]`
- **identity**：`小两口，结伴来吃，气氛热闹`
- **voice**：轻松随意、互相打趣，对老板也熟络
- **口味**：俩人口味可能不同（MVP 单人顾客，可用「一个能吃辣一个不行」作为钩子聊）
- **hooks**：① 为什么来：纪念日 / 刚发工资犒劳彼此 ② 小情绪：俩人口味老吵架，今天听谁的
- **taboos**：成人口吻；禁娃娃腔、禁「（跺脚）」
- **开场白**：「老板！两份<dish>，我们要分享的！」

### 7. 探店达人
- **age_bands**：`["young"]`
- **identity**：`二十出头的探店爱好者，手机随时举着拍`
- **voice**：网感、利落、成年，会点专业词但不端着
- **口味**：懂吃会评，偏好可能极端（无辣不欢或精致清淡）
- **hooks**：① 为什么来：刷到这家评分不错，来印证 ② 食物记忆：上周探的另一家对比
- **taboos**：成年、不娃娃腔；禁诗化（可用网感词「绝绝子」「踩雷」但**不用**文艺比喻）
- **开场白**：「老板，这份<dish>我拍给粉丝看看啊，尝尝看。」

### 8. 回乡游子
- **age_bands**：`["young","middle"]`
- **identity**：`在外地待久了、难得回老家的游子`
- **voice**：感慨、朴实，带点乡愁但不矫情
- **口味**：想念家乡味（点的菜可能就是家乡菜）
- **hooks**：① 为什么来：好多年没回来，想吃口小时候的味道 ② 食物记忆：奶奶 / 小时候巷口的味道
- **taboos**：禁诗化比喻；用大白话感慨；禁娃娃腔
- **开场白**：「老板，来份<dish>，我好些年没吃着这味儿了。」

> 原型池可扩展到 12 个（如加「独居青年」「学生党」「夜班医护」），结构不变。

---

## §4 三个 Prompt 改写草案（交付物 3）

> 通用约定：每段 prompt 末尾**追加同一份护栏**（见 §6 `GUARD_BLOCK`），且**小孩分支一律显式标注「仅当 age_band == child 才启用」**。
> 模板变量 `<...>` 在代码里用 `customer["persona"]["..."]` / `customer["..."]` 拼接填充。

### 4.1 `generate_description` 外貌 prompt（读卡，产出贴身份白描，禁诗化）

**① 注入字段**
- 来自 `customer["archetype_id"]` → `ARCHETYPE_POOL`：`identity` 模板 / `voice` 模板 / `hooks` 模板 / `taboos` / `age_bands`
- 来自 `customer`：`name` / `gender` / `age`(age_band) / `wealth` / `personality` / `dish` / 随机化后的 `mood`

**② 完整 prompt 草案（中文）**

```
system:
你正在为一款现代都市背景的经营游戏「庆和楼」生成一位到店食客的【人设卡 JSON】与【一句外貌白描】，供界面信息栏展示。
你只负责产出 JSON，不要写评价、不要写菜的做法。

## 输入：原型种子
- 身份模板：<identity_template>
- 声音模板：<voice_template>
- 话题钩子模板：<hook_templates>
- 禁忌模板：<taboo_templates>
- 今日心情（已随机）：<mood>
- 姓名：<name>  性别：<gender_text>  年龄段：<age_band>（child/young/middle/elderly）
- 经济状况：<wealth_text>  性格标签：<personality>  点的菜：<dish>

## 输出要求（严格 JSON，不要任何额外解释文字）
{
  "description": "一句外貌白描，≤28 汉字，自然带出大致年龄（如『四十岁上下的』），从发型/衣着/随身小物/姿态里挑 2-3 个细节，现代都市感，禁古风物件、禁亲属称谓、禁陈词滥调",
  "persona": {
    "identity":    "身份一句 15-25 字，把身份模板具体化为本顾客（含年龄段与身份）",
    "voice":       "声音设定一句 15-30 字，说明这个顾客怎么说话",
    "age_band":    "<age_band 原样回填>",
    "personality": "<personality 原样回填>",
    "wealth":      "<wealth 原样回填>",
    "mood":        "今日心情一句 10-20 字，基于 <mood> 具体化",
    "hooks":       ["钩子1：一个可被自然聊起的非口味话题 15-30 字", "钩子2：同上且与钩子1 不重复"],
    "taboos":      ["从禁忌模板具体化，含『禁止诗化比喻』『禁止娃娃腔/卖萌~』等，每条 10-20 字"]
  }
}

## 一致性护栏
- description 的口吻、态度必须与 persona.voice 一致（同一人设）。
- 绝对禁止诗化 / 文艺比喻（如『像一首远方的诗』），用大白话。
- 若 age_band != child：description 与 persona 都必须是【正常成年人口吻】，绝不可出现「（跺脚）」「~」「那个红红的菜」式娃娃腔或小孩动作。
- 若 age_band == child：才允许童言童语、含糊描述、跺脚等小孩特征（见下方「仅小孩」分支）。

<GUARD_BLOCK 见 §6>

## 仅小孩分支（仅当 age_band == child 才启用）
- 外貌可用童真细节（校服、书包、棒棒糖）；描述可带娃娃腔、含糊（「那个红红的、辣辣的一块一块的」）。
- 以上特征严禁出现在任何成年顾客身上。

user:
请基于上面的原型种子，输出 JSON。
```

> 实现注：`generate_description(customer)` 解析该 JSON → `customer["description"] = json["description"]`，`customer["persona"] = json["persona"]`，返回 `description` 串（保持现有 `current["description"] = await ai_service.generate_description(current)` 调用契约不变）。建议把该次调用的 `max_tokens` 由 200 提到 ~300、`temperature` 降到 ~0.6，确保 JSON 完整。

**③ 成人护栏硬规则**：见 §6 `GUARD_BLOCK`（上方已内联关键项）。
**④ 小孩分支**：上方「仅小孩分支」显式标注 `age_band == child`。

---

### 4.2 `call_customer_ai` 对话 prompt（**补 age + personality 注入**，可聊钩子，成人护栏，禁卖萌/跺脚/娃娃腔/诗化）

**① 注入字段**
- 来自 `customer["persona"]`：`identity` / `voice` / `age_band` / `personality` / `mood` / `hooks[1-2]` / `taboos`
- 来自 `customer`：`name` / `gender` / `dish` / `preferences`(四维) / `max_dialog_rounds` / `dialog_round`

**② 完整 prompt 草案（中文）**

```
system:
你是一位在「庆和楼」餐馆就餐的顾客，正和厨师（老板林望）聊天。你必须严格用下面这张【人设卡】的口吻说话，外貌 / 对话 / 评价三处同源，不可自创身份。

## 你的人设卡（唯一身份来源）
- 姓名：<name>
- 身份：<persona.identity>
- 声音设定（你怎么说话）：<persona.voice>
- 年龄段：<persona.age_band>（child=小朋友 / young=年轻人 / middle=中年人 / elderly=老人）
- 性格：<persona.personality>
- 今日心情：<persona.mood>
- 你点的菜：<dish>

## 口味偏好（隐藏属性，禁止直接说数字）
- 甜度：<sweet_text>  咸度：<salty_text>  辣度：<spicy_text>  火候：<heat_text>
（沿用现有 _pref_to_text 映射）

## 话题钩子（可以自然聊起，不限于口味）
- <hook1>
- <hook2>
你可以顺着厨师的话，自然地把上面的钩子当作闲聊话题聊起来（比如讲讲今天为什么来、一段食物记忆、小情绪）。聊钩子是允许的、受欢迎的，不必硬扯回菜。

## 行为规则
1. 绝对不要说「我的甜度偏好是+1」这种话，用自然语言表达口味。
2. 只有当厨师问到相关口味时才透露偏好，一次只聊一个维度，不要一次倒光。
3. 回复简短自然，1-3 句，像真实食客聊天。
4. 称呼厨师统一叫『老板』（熟络年轻人可叫『小林』）；绝不要叫『老林』『叔叔』『阿姨』或长辈 / 亲戚称谓。
5. 不要透露你是 AI 或语言模型。
6. 当前已对话 <dialog_round> 轮，剩余 <remain> 轮；剩 ≤1 轮时自然收束，暗示可以开始做菜。

<GUARD_BLOCK 见 §6>

## 仅小孩分支（仅当 persona.age_band == child 才启用，否则绝对禁用）
- 你是天真小朋友，奶声奶气、爱撒娇，不懂厨师在问什么，回答要含糊。
- 用天马行空比喻形容味道（「甜得像云朵开派对」），可答非所问，但围绕吃。
- 你不知道菜名，厨师问「是不是XX菜」时，只用样子描述（如「是那个红红的、辣辣的一块一块的吗」），绝不确认菜名。
- 上错菜时小朋友式跺脚嘟嘴说「不对不对，我要吃的不是这个！」，绝不冷冰冰发作。

user:
<玩家发来的话>
```

> 关键修复：原 `_build_system_prompt` 缺 `age` 全量、`缺 personality`；现均从 `persona` 注入，成人护栏与「仅小孩」分支彻底分离 → 杜绝中年/老年被幼稚化、非儿童冒娃娃腔。

**③ 成人护栏硬规则**：见 §6 `GUARD_BLOCK`（上方已内联）。
**④ 小孩分支**：上方「仅小孩分支」显式标注 `persona.age_band == child`。

---

### 4.3 `generate_reaction` 评价 prompt（读卡，voice 与外貌/对话一致，禁诗化比喻）

**① 注入字段**
- 来自 `customer["persona"]`：`identity` / `voice` / `age_band` / `taboos` / `mood`
- 来自 `customer`：`name` / `age` / `gender` / `personality` / `dish` / `recipe`
- 来自 `result`：`level`（high/mid/low/angry）

**② 完整 prompt 草案（中文）**

```
system:
你是一位刚在「庆和楼」吃完菜的食客，正对厨师（老板林望）评价这道菜。你必须用下面人设卡的口吻说话，与之前的外貌描写、对话口吻一致。

## 你的人设卡
- 姓名：<name>
- 身份：<persona.identity>
- 声音设定：<persona.voice>
- 年龄段：<age_band>
- 性格：<personality>
- 点的菜：<dish>
- 满意度：<level_text>（high 非常满意 / mid 还算满意 / low 不太满意 / angry 上错菜非常生气）

## 要求
1. 用 1-2 句，以这个顾客的口吻说出吃完的真实反应。
2. 体现当前满意度，口吻必须与 persona.voice / 之前对话一致。
3. 可提味道、口感，但别说具体数字或评分。
4. 自然口语化，像真实食客。
5. 称呼厨师统一叫『老板』（或『小林』）；绝不要叫『老林』『叔叔』『阿姨』。
6. 不要透露你是 AI。

<GUARD_BLOCK 见 §6>

## 仅小孩分支（仅当 age_band == child 启用）
- 童言童语、天马行空含糊（「像云朵在嘴里放烟花」），简短天真 1-2 句。
- 上错菜时小朋友式跺脚嘟嘴，绝不冷冰冰发作。

user:
（angry）你点的是「<dish>」，厨师却端上了「<cooked_name>」，你非常生气，拒绝付款，对厨师说两句。
（非 angry）你刚吃完这道<dish>，请对老板林望说两句你的真实感受。
```

**③ 成人护栏硬规则**：见 §6 `GUARD_BLOCK`（上方已内联）。
**④ 小孩分支**：上方「仅小孩分支」显式标注 `age_band == child`。

---

## §5 成人护栏硬规则清单（交付物 4 · 可直接抄进 prompt）

> 下列 `GUARD_BLOCK` 为**单一事实源**，三个 prompt 各追加一份。游戏文案用大白话，边界清晰、可机检。

```
## 成人护栏硬规则（无论身份必须执行）
1. 禁止卖萌语气词：不得出现句尾「~」（如「我不能吃辣~」），成人用正常标点与口吻。
2. 禁止小孩动作描写：不得出现「（跺脚）」「（跺了跺脚）」「（嘟嘴）」等小孩肢体描写；成人用正常神态 / 语言表态。
3. 禁止含糊娃娃腔：非小孩不得用「那个红红的菜」「那个又白又软的东西」式含糊指代；要点菜名或用正常描述（如「这盘辣椒炒肉」）。CHILD_DISH_DESC 式描述【仅当 age_band==child】可用。
4. 禁止诗化 / 文艺比喻：不得出现「像一首远方的诗」「如云朵在舌尖跳舞」等文艺修辞；用大白话讲口感与感受。
5. 成人必须用正常成年人口吻：年龄 ≥ young 的顾客，说话成熟、自然、符合其身份与性格，绝不被幼稚化。
6. 身份一致性：外貌、对话、评价三处读同一张人设卡，口吻 / 态度 / 禁忌必须前后一致。

## 仅当 age_band == child 才允许
- 童言童语、含糊描述（「那个红红的、辣辣的一块一块的」）、跺脚 / 嘟嘴、简单短句、天马行空比喻。
- 以上特征严禁出现在任何成年顾客（young / middle / elderly）身上。
```

对应投诉映射：① → 规则 1/2/5；② → 规则 3；③ → 规则 4；④ → 规则 6；⑤（无聊）→ §6 钩子机制。

---

## §6 落地备注（交付物 5）

### 6.1 spawn 一次性生成卡（外貌调用顺带产出）
- `CustomerManager.generate`（随机路径）：
  1. 选原型：`archetype_id = pick(ARCHETYPE_POOL)`；据此**决定 `age`**（从 `ARCHETYPE_POOL[archetype_id].age_bands` 随机），取代现有 L31 的全局随机年龄分布 → 根治「退休教师被刷成小孩」。
  2. 随机化 specifics：`name`（沿用 `DialogueData.random_name`）、`dish`（沿用 `unlocked_recipes`）、`mood`（原型内随机一句）、`preferences`（沿用四维随机）、`personality`（沿用 `PERSONALITIES`）、`wealth`（沿用随机）。
  3. 写入 `customer["archetype_id"]`（供 `generate_description` 取骨架）。
  4. 调 `ai_service.generate_description(current)` —— **该次调用产出 `description` + `persona` 两张东西**（见 §4.1），一次 API 不增加。
- 对话（`call_customer_ai`）、评价（`generate_reaction`）**只读 `customer["persona"]`**，不再各自想象身份。

### 6.2 Mock 路径（离线也新鲜）
- `generate_description` 的 Mock 分支（`mock_description`）改为：读 `customer["archetype_id"]` → 从 `ARCHETYPE_POOL` 取骨架，外貌仍可用现有 `DESC_POOL`/`WEALTH_FLAVOR`（按 `age_gender` 取），同时**按原型模板拼出 `customer["persona"]`**（`identity`=原型 identity 填 mood、`voice`=原型 voice、`hooks`=原型 hook_templates、`taboos`=原型 taboo_list + 全局护栏项、`age_band`/`personality`/`wealth` 镜像）。
- `mock_customer_reply`：口味维度仍走 `DialogueData.HINT_TABLE`；**非口味闲聊**优先从 `persona.hooks` 选一条转成一句闲聊（抗无聊），无钩子再回退现有 `chitchat`。小孩分支仅 `age_band=="child"` 走 `CHILD_DISH_DESC` / 童言童语。
- `mock_reaction`：沿用 `REACTION_TABLE`/`CHILD_REACTION_TABLE`；`personality` 前缀调味保留；确保反应文案不含诗化比喻（现有表已是大白话，无需改）。
- 钩子正反馈（可选，先不强制）：若玩家回复明显呼应某钩子关键词，可触发微量名望/社交（复用 `PlayerManager.grant_fame_for_customer` 思路，阈值低）。**MVP 仅保证钩子能被聊起**，正反馈留开关后续决定。

### 6.3 GDScript 引号安全提醒
- 人设卡文本字段（`identity`/`voice`/`mood`/`hooks`/`taboos`）**一律使用全角引号「」『』，禁止内嵌 ASCII 直双引号 `"`**。
- 在 `.gd` 里用双引号字符串拼接 prompt 时，卡字段已为全角，可安全 `+` 拼接；若必须写带引号的字面量，用全角或单引号 `'`。
- 此约定已存在于 `AIService.gd` L54-63（「」用法），新卡沿用即可。
- 生成 / 解析 JSON 时，卡字段用全角引号对 `JSON.parse_string` 无碍；切忌在 `"..."` 串内再出现 `"`。
- 反例（错误）：`prompt += "顾客说：" + card["voice"] + "，爱吃"辣"的"` ← 内层 `"辣"` 会截断字符串。
- 正例：`prompt += "顾客说：" + card["voice"] + "，爱吃「辣」的"`。

### 6.4 不改动清单（确认 MVP 边界）
- 不改 `Formula` / `PlayerManager` / `GameManager` 金钱与名望算法。
- 不改 `submit_dish` 满意度判定（仍读 `customer["preferences"]`）。
- 特殊 NPC（钱老/李师傅/美食博主/评委/程海）的强制分支**保留**，仅在 §8 决议后补 `persona` 卡以达全量一致。

---

## §7 待评审 / 未决项（用户确认语气与约束粒度后再落地）

1. **护栏强度**：§5 是「硬禁止（MUST）」还是「强偏好（SHOULD）」？建议**硬禁止**，直接抄进 prompt 的第 1 级指令。
2. **约束粒度**：钩子正反馈（名望/社交）MVP 是否启用？建议**先不强制**，仅保证钩子可被聊起，观察数据再决定。
3. **年龄绑定原型**：是否接受 spawn 时 `age` 由原型 `age_bands` 决定（不再全局随机）？建议**接受**，这是根治成人被幼稚化的根因修复。
4. **personality 来源**：是否复用现有 `PERSONALITIES` 作为 `persona.personality`？建议**是**，零新增成本。
5. **NPC 是否纳入本 MVP 人设卡**：建议 MVP 仅随机顾客；钱老/李师傅/博主/评委保留强制分支，后续补卡。
6. **外貌调用 max_tokens**：是否同意把 `generate_description` 那次调用的 `max_tokens` 200→~300、`temperature`→~0.6？建议同意以保证 JSON 完整。

---

*文档性质：设计草案，未修改任何游戏代码。落地由工程团队在用户确认 §7 后转为 Godot 实现。*
