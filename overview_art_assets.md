# 庆和楼 · AI生成美术资产清单

> 生成日期：2026-07-12  
> 风格：国风水彩（Chinese Traditional Watercolor）  
> 工具：ImageGen (AI)  
> 状态：待审核 — 用户拍板后修改代码接入

---

## 一、菜品图片（7张）

| 文件名 | 菜品 | 尺寸 | 用途 |
|--------|------|------|------|
| dish-mapo-tofu.png | 麻婆豆腐 | 1024×1024 | 菜谱选择界面图标 |
| dish-pepper-pork.png | 辣椒炒肉 | 1024×1024 | 菜谱选择界面图标 |
| dish-braised-pork.png | 红烧肉 | 1024×1024 | 菜谱选择界面图标 |
| dish-kung-pao.png | 宫保鸡丁 | 1024×1024 | 菜谱选择界面图标 |
| dish-boiled-meat.png | 水煮肉片 | 1024×1024 | 菜谱选择界面图标 |
| dish-fish-head.png | 剁椒鱼头 | 1024×1024 | 菜谱选择界面图标 |
| dish-buddha-jumps.png | 佛跳墙 | 1024×1024 | 菜谱选择界面图标（真结局） |

**目录**：`godot/assets/images/dishes/`

---

## 二、主要剧情人物肖像（10张）

| 文件名 | 角色 | 描述 | 尺寸 |
|--------|------|------|------|
| character-linwang.png | 林望 | 24岁主角，年轻厨师 | 1024×1536 |
| character-qianlao.png | 钱老 | 庆和楼主厨，白发锐眼 | 1024×1536 |
| character-chenghai.png | 程海 | 钱老徒弟，中年儒雅 | 1024×1536 |
| character-lishifu.png | 李师傅 | 退休老厨师，慈祥念旧 | 1024×1536 |
| character-hesheng.png | 何笙 | 林望母亲，温柔担忧 | 1024×1536 |
| character-linjianye.png | 林建业 | 林望父亲，沉默灶前 | 1024×1536 |
| character-xiaofu.png | 小福 | 庆和楼学徒，紧张拘谨 | 1024×1536 |
| character-zhoulan.png | 周岚 | 厨艺大赛R1选手，开朗 | 1024×1536 |
| character-laobai.png | 老白 | 厨艺大赛R2选手，沉默刀工 | 1024×1536 |
| character-ayan.png | 阿岩 | 厨艺大赛R3选手，自信张扬 | 1024×1536 |

**目录**：`godot/assets/images/characters/`

---

## 三、主线与支线剧情场景（7张）

| 文件名 | 场景 | 对应剧情 | 尺寸 |
|--------|------|----------|------|
| scene-restaurant-interior.png | 小餐馆内景 | 主经营背景 | 1536×1024 |
| scene-qinghelou-old.png | 庆和楼旧楼外观 | ACT0 归乡前序 | 1536×1024 |
| scene-home-kitchen.png | 家中厨房 | ACT1 归乡 | 1536×1024 |
| scene-pastry-shop.png | 糕点铺 | ACT2.5 桂花糕 | 1536×1024 |
| scene-qinghelou-hall.png | 庆和楼大堂 | ACT3a 赴庆和楼 | 1536×1024 |
| scene-qinghelou-kitchen.png | 庆和楼后厨 | ACT3b 钱老尝徒 | 1536×1024 |
| scene-contest-stage.png | 厨艺大赛赛场 | 支线1 厨艺大赛 | 1536×1024 |

**目录**：`godot/assets/images/scenes/`

---

## 四、随机顾客肖像（6张）

| 文件名 | 类型 | 描述 | 尺寸 |
|--------|------|------|------|
| customer-child.png | 小孩 | 8岁左右，活泼好奇 | 1024×1536 |
| customer-young-male.png | 年轻男 | 25岁，精神小伙 | 1024×1536 |
| customer-young-female.png | 年轻女 | 25岁，温柔礼貌 | 1024×1536 |
| customer-middle-male.png | 中年男 | 45岁，普通工薪 | 1024×1536 |
| customer-middle-female.png | 中年女 | 45岁，邻里阿姨 | 1024×1536 |
| customer-elderly.png | 老年 | 70岁，慈祥老人 | 1024×1536 |

**目录**：`godot/assets/images/customers/`

---

## 五、代码接入说明（待用户拍板后执行）

### 需要修改的文件

1. **recipes.gd** — 菜品 icon 路径从 `res://assets/images/` 改为 `res://assets/images/dishes/`
2. **CustomerManager.gd** — `_get_portrait()` 路径从 `res://assets/images/` 改为 `res://assets/images/customers/`
3. **StoryManager.gd** — NPC预设 portrait 字段改为 `res://assets/images/characters/character-xxx.png`
4. **Main.gd** — 剧情序列播放时根据场景切换背景图

### 文件名映射

**NPC → 角色肖像**
- 程海: `customer-middle-male.png` → `character-chenghai.png`
- 钱老: `customer-elderly.png` → `character-qianlao.png`
- 李师傅: `customer-elderly.png` → `character-lishifu.png`

**场景 → 剧情节点**
- ACT0 → `scene-qinghelou-old.png`
- ACT1 → `scene-home-kitchen.png`
- ACT2.5 → `scene-pastry-shop.png`
- ACT3a → `scene-qinghelou-hall.png`
- ACT3b → `scene-qinghelou-kitchen.png`
- 经营 → `scene-restaurant-interior.png`
- 支线1 → `scene-contest-stage.png`

---

## 六、注意事项

- 所有图片为 AI 生成，可能存在细节瑕疵（如手部、文字等）
- 图片分辨率较高（1.5-2MB/张），Godot 导入后建议使用 VRAM 压缩（BC1/BC7）
- 风格统一性依赖 AI 生成一致性，如需调整可单独重新生成某张图
- 原有5张图片保留在 `godot/assets/images/` 根目录，新图在子目录中
