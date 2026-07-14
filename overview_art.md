# 庆和楼 · 美术交接文档

> 本文档供美术人员接手优化使用。包含当前美术资源清单、需要优化的地方、规格要求和技术约束。

---

## 一、项目概况

- **游戏名**：庆和楼（烹饪主题AI对话经营游戏）
- **风格定位**：温情、生活气息、手绘水彩风
- **引擎**：Godot 4.7 + GDScript
- **目标平台**：Windows 桌面应用
- **主题**：厨师在烹饪中通过对话了解客人喜好，建立情感联结，参与他们的故事

---

## 二、当前美术资源清单

路径：`godot/assets/images/`（已裁剪去除右下角 AI 水印，实际尺寸在原始高度基础上下调 60~105 像素）

### 菜品插图（7 张）
位于 `godot/assets/images/dishes/`，尺寸 1024×1024，**RGBA 透明背景**（已抠除绿色幕布背景）：

| 文件 | 用途 | 说明 |
|------|------|------|
| `dish-mapo-tofu.png` | 麻婆豆腐 | 初始可做菜 |
| `dish-pepper-pork.png` | 辣椒炒肉 | 初始可做菜 |
| `dish-braised-pork.png` | 红烧肉 | 厨艺≥10 解锁，主线关键 |
| `dish-kung-pao.png` | 宫保鸡丁 | 厨艺≥20 解锁 |
| `dish-boiled-meat.png` | 水煮肉片 | 支线 1 厨艺大赛获取 |
| `dish-fish-head.png` | 剁椒鱼头 | 支线 2 李师傅赠送 |
| `dish-buddha-jumps.png` | 佛跳墙 | 主线真结局赠菜 |

### 人物肖像（10 张）
位于 `godot/assets/images/characters/`，尺寸 1024×1024，**RGBA 透明背景**（已抠除绿色幕布背景，仅保留人物主体）：

| 文件 | 角色 | 定位 |
|------|------|------|
| `character-linwang.png` | 林望 | 主角 |
| `character-chenghai.png` | 程海 | 主线/对手 |
| `character-qianlao.png` | 钱老 | 主线关键人物 |
| `character-lishifu.png` | 李师傅 | 支线 S4 |
| `character-zhoulan.png` | 周岚 | 厨艺大赛 R1 |
| `character-laobai.png` | 老白 | 厨艺大赛 R2 |
| `character-ayan.png` | 阿岩 | 厨艺大赛 R3 |
| `character-hesheng.png` | 何笙 | 备用 NPC（林望母亲） |
| `character-linjianye.png` | 林建业 | 备用 NPC（林望父亲） |
| `character-xiaofu.png` | 小福 | 备用 NPC |

### 剧情场景（7 张）
位于 `godot/assets/images/scenes/`，尺寸 1024×1024：

| 文件 | 场景 |
|------|------|
| `scene-restaurant-interior.png` | 庆和楼内景 |
| `scene-qinghelou-old.png` | 旧庆和楼外观（归乡/回忆） |
| `scene-home-kitchen.png` | 家庭/家乡厨房 |
| `scene-pastry-shop.png` | 糕点铺/桂花糕场景 |
| `scene-qinghelou-hall.png` | 庆和楼大厅 |
| `scene-qinghelou-kitchen.png` | 庆和楼后厨 |
| `scene-contest-stage.png` | 厨艺大赛舞台 |

### 顾客肖像（6 张）
位于 `godot/assets/images/customers/`，尺寸 1024×1024，**RGBA 透明背景**（已抠除绿色幕布背景）：

| 文件 | 类型 |
|------|------|
| `customer-child.png` | 儿童 |
| `customer-young-male.png` | 年轻男性 |
| `customer-young-female.png` | 年轻女性 |
| `customer-middle-male.png` | 中年男性 |
| `customer-middle-female.png` | 中年女性 |
| `customer-elderly.png` | 老年 |

### 旧图（根目录）
| 文件 | 用途 | 尺寸 | 说明 |
|------|------|------|------|
| `restaurant-bg.png` | 店铺背景（小餐馆内景） | 1216×832 | 早期 AI 生成，可由 `scene-restaurant-interior.png` 替代 |
| `chef-linwang.png` | 主角林望立绘 | 832×1216 | 早期 AI 生成，可由 `character-linwang.png` 替代 |
| `customer-*.png` | 旧版顾客肖像 | 1024×1024 | 已迁移至 `customers/` 子目录 |

---

## 三、已知问题与后续建议

1. **AI 水印**：已统一裁剪底部 60~105 像素去除。当前人物/菜品/场景/顾客图片均不再显示“图片由AI生成”水印。原图备份在 `godot/assets/images_backup_before_crop/`。
2. **绿色色边**：自动抠绿后人物/菜品边缘可能有极轻微绿色残留，在深色游戏背景下可能隐约可见。可在 Godot 材质中轻微压暗边缘，或使用更专业的抠图流程二次精修。
3. **图片尺寸**：人物/顾客/菜品肖像当前约 1024×944，场景当前约 1024×752~944。后续可按 UI 用途在 Godot 导入设置中覆盖尺寸：
   - 菜品图标：256×256
   - 顾客肖像：256×256 即可（UI 中仅显示 72px 圆形）
   - 人物肖像/场景：保持现状或按需缩放
4. **场景文字**：`scene-qinghelou-old.png` 招牌目前为 "采薇"，如用作庆和楼，建议修图或重新生成带 "庆和楼" 招牌的版本。
5. **代码接入**：所有新图片已按命名规范存放，等你拍板后可直接修改代码引用，无需重命名。

---

## 四、美术资源规格

### 格式
- **图片**：PNG（透明背景用于立绘/肖像/图标，不透明用于背景）
- **音频**：WAV 或 OGG（如需替换合成音效）

### 尺寸要求
| 类型 | 推荐尺寸 | 说明 |
|------|----------|------|
| 场景背景 | 1536×1024 或 1024×1024 | 横版，覆盖整个游戏区域 |
| 角色立绘 | 1024×1024 | 竖版/半身 |
| 顾客肖像 | 256×256（源图） | 方形，UI 中圆形裁切显示（直径72px） |
| 菜品图标 | 256×256 | 方形，菜谱界面显示 |
| UI 图标 | 64×64 或 128×128 | 小图标 |

### 命名规范
```
godot/assets/images/
├── dishes/
│   ├── dish-mapo-tofu.png
│   ├── dish-pepper-pork.png
│   ├── dish-braised-pork.png
│   ├── dish-kung-pao.png
│   ├── dish-boiled-meat.png
│   ├── dish-fish-head.png
│   └── dish-buddha-jumps.png
├── characters/
│   ├── character-linwang.png
│   ├── character-chenghai.png
│   ├── character-qianlao.png
│   ├── character-lishifu.png
│   ├── character-zhoulan.png
│   ├── character-laobai.png
│   ├── character-ayan.png
│   ├── character-hesheng.png
│   ├── character-linjianye.png
│   └── character-xiaofu.png
├── scenes/
│   ├── scene-restaurant-interior.png
│   ├── scene-qinghelou-old.png
│   ├── scene-home-kitchen.png
│   ├── scene-pastry-shop.png
│   ├── scene-qinghelou-hall.png
│   ├── scene-qinghelou-kitchen.png
│   └── scene-contest-stage.png
└── customers/
    ├── customer-child.png
    ├── customer-young-male.png
    ├── customer-young-female.png
    ├── customer-middle-male.png
    ├── customer-middle-female.png
    └── customer-elderly.png
```

---

## 五、技术约束

### 引擎
- **Godot 4.7**，使用 GDScript
- 图片放入 `godot/assets/images/` 后，Godot 编辑器会自动导入

### 代码中的图片引用方式
```gdscript
# 背景图：Main.gd 中 TextureRect 节点
bg_texture = load("res://assets/images/scenes/scene-restaurant-interior.png")

# 顾客肖像：CustomerManager.gd 的 _get_portrait() 函数
func _get_portrait(age: String, gender: String) -> String:
    if age == "elderly":
        return "customers/customer-elderly.png"
    elif age == "child":
        return "customers/customer-child.png"
    # ...

# 菜品图标：recipes.gd 中 icon 字段
icon = "dishes/dish-braised-pork.png"
```

### 顾客肖像映射（已补齐）
```
CustomerManager.gd 的 _get_portrait(age, gender) 函数：
  age="child"    → customers/customer-child.png
  age="young"    → customers/customer-young-{gender}.png
  age="middle"   → customers/customer-middle-{gender}.png
  age="elderly"  → customers/customer-elderly.png
```

### 菜谱界面
- `Main.gd` 的 `_populate_recipe_panel()` 函数构建菜谱列表
- `recipes.gd` 已添加 `icon` 字段指向 `dishes/dish-xxx.png`
- 当前代码支持图标缺失自动降级为纯文字显示

---

## 六、风格参考

### 整体风格
- **手绘水彩风**：柔和的笔触，不追求写实
- **温暖色调**：橙色、琥珀色、暖黄为主色调
- **温情生活气息**：烟火气、人情味、日常感
- **不要**：赛博朋克、暗黑、过于精细/写实

### 角色设计参考
- **林望**：24岁青年，厨师装扮（围裙），温暖笑容，性别中性化
- **顾客**：日常普通人，各年龄段，衣着反映富裕程度
- **NPC**：程海（中年讲究）、钱老（精神矍铄的老人）、李师傅（退休老厨师）

### 场景设计参考
- **林家小馆**：5张木桌，厨房有蒸汽，灯笼暖光，传统中国装饰
- **庆和楼**：空旷大堂，斜光，正堂有「庆和」匾额，后厨有灶台

---

## 七、交接注意事项

1. **替换图片时保持文件名不变**，代码中的引用路径不需要改
2. **新增图片时**（如小孩肖像、菜品图标），需要同步修改对应的 GDScript 代码
3. **Godot 编辑器导入**：放入新图片后，在 Godot 编辑器中打开项目，会自动导入
4. **测试**：替换图片后按 F5 运行，确认显示正常
5. **当前API key硬编码在AIService.gd中**，发布前需移除

---

## 八、代码文件索引（美术可能需要修改的）

| 文件 | 涉及美术的部分 |
|------|---------------|
| `godot/scripts/Main.gd` | `_build_ui()` 背景图、`_populate_recipe_panel()` 菜谱界面 |
| `godot/scripts/autoload/CustomerManager.gd` | `_get_portrait()` 顾客肖像映射 |
| `godot/scripts/data/recipes.gd` | 菜品数据（如需关联菜品图标） |
| `godot/scenes/Main.tscn` | 主场景（背景TextureRect节点） |
