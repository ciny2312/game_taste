# 庆和楼 · 美术技术规格文档

> **版本**：v1.0 · 2026-07-12
> **定位**：本文档是 `overview_art.md` 的技术补充，面向美术人员和技术美术。
> 涵盖资产预算、导入设置、命名规范、工作流、验收标准和性能优化记录。

---

## 目录
1. [项目技术环境](#一项目技术环境)
2. [资产预算规格](#二资产预算规格)
3. [Godot 纹理导入设置](#三godot-纹理导入设置)
4. [命名规范](#四命名规范)
5. [美术工作流](#五美术工作流)
6. [验收标准与工具](#六验收标准与工具)
7. [性能优化记录](#七性能优化记录)
8. [代码集成指南](#八代码集成指南)

---

## 一、项目技术环境

| 项 | 值 |
|---|---|
| 引擎 | Godot 4.7 |
| 渲染器 | GL Compatibility（2D 专用，不支持高级 3D 特性） |
| 脚本语言 | GDScript |
| 逻辑分辨率 | 960×640 |
| 拉伸模式 | `canvas_items` + `expand`（自适应不同屏幕比例） |
| 目标平台 | Windows 桌面应用 |
| 美术风格 | 手绘水彩风，温暖色调，温情生活气息 |

**技术约束**：
- 纯 2D 视觉小说式 UI，无 3D 网格、无粒子系统、无实时阴影
- 性能瓶颈在显存占用和加载流畅度，而非帧率
- 所有图片放入 `godot/assets/images/` 后 Godot 自动导入

---

## 二、资产预算规格

> 完整规格表见 [asset-budget-spec.md](./asset-budget-spec.md)

### 资产类型速查

| 类型 | 尺寸 | 格式 | 压缩 | Mipmap | 单张显存 | 命名前缀 |
|------|------|------|------|--------|---------|---------|
| 场景背景 | 1536×1024 | PNG 不透明 | VRAM(BC1) | ✅ | ≤1.2MB | `scene-` |
| 角色立绘 | 1024×1536 | PNG 透明 | VRAM(BC7) | ❌ | ≤1.5MB | `character-` / `npc-` |
| 顾客肖像 | **256×256** | PNG 不透明 | VRAM(BC1) | ✅ | ≤32KB | `customer-` |
| 菜品图标 | 256×256 | PNG 透明 | VRAM(BC1) | ❌ | ≤32KB | `dish-` |
| UI 图标 | 64×64 或 128×128 | PNG 透明 | 无损 | ❌ | ≤16KB | `icon-` |

**⚠️ 关键提醒**：
- 顾客肖像当前是 1024×1024，但 UI 中只显示 72px 圆形 —— **必须降至 256×256**
- 背景和立绘当前尺寸低于规格，替换时需提升到标准尺寸

---

## 三、Godot 纹理导入设置

### 3.1 导入参数对照

Godot 4.7 的 `.import` 文件中 `[params]` 段关键参数：

| 参数 | 值 | 说明 |
|------|---|------|
| `compress/mode` | `0` = 无损 / `1` = VRAM压缩 / `2` = VRAM未压缩 | VRAM压缩节省显存 |
| `compress/high_quality` | `false` = BC1(DXT1) / `true` = BC7 | BC7 适合带透明通道的图 |
| `mipmaps/generate` | `true` / `false` | 缩放显示的图需要 mipmap |

### 3.2 各类资产的推荐设置

| 资产类型 | compress/mode | compress/high_quality | mipmaps/generate | 理由 |
|----------|:---:|:---:|:---:|------|
| 场景背景 | 1 | false | true | 不透明，会缩放 → BC1 + mipmap |
| 角色立绘 | 1 | true | false | 带透明，固定尺寸 → BC7 |
| 顾客肖像 | 1 | false | true | 不透明，UI缩放 → BC1 + mipmap |
| 菜品图标 | 1 | false | false | 带透明，固定尺寸 → BC1 |
| UI 图标 | 0 | - | false | 小尺寸，无损更清晰 |

### 3.3 批量优化工具

已提供自动化脚本批量修正导入设置：

```bash
# 在项目根目录运行
python tools/apply_texture_import_presets.py
```

脚本会：
- 扫描 `godot/assets/images/*.import`
- 按文件名前缀匹配资产类型
- 应用对应的压缩和 mipmap 设置
- 生成报告 `tools/import_preset_report.md`

**运行后需在 Godot 编辑器中重新导入**：
- 方法1：菜单 → 项目 → 重新加载当前项目
- 方法2：删除 `godot/.godot/imported/` 目录后重新打开项目

---

## 四、命名规范

### 4.1 文件命名规则

- 全小写，单词用连字符 `-` 分隔
- 前缀表示类型，后缀表示具体对象
- 拼音或英文均可，但同一类型保持一致

### 4.2 完整文件清单

```
godot/assets/images/
├── scene-restaurant.png          # 店铺背景（林家小馆）
├── scene-qinghelou.png           # 庆和楼大堂
├── scene-old-city.png            # 兰城老城区
├── scene-bus.png                 # 长途车上（ACT0）
├── scene-kitchen.png             # 庆和楼后厨
├── character-linwang.png         # 主角林望
├── npc-chenghai.png              # 程海
├── npc-qianlao.png               # 钱老
├── npc-lishifu.png               # 李师傅
├── customer-child.png            # 小孩顾客
├── customer-young-male.png       # 年轻男性
├── customer-young-female.png     # 年轻女性
├── customer-middle-male.png      # 中年男性
├── customer-middle-female.png    # 中年女性
├── customer-elderly.png          # 老年顾客
├── dish-mapo-tofu.png            # 麻婆豆腐
├── dish-pepper-pork.png          # 辣椒炒肉
├── dish-braised-pork.png         # 红烧肉
├── dish-kung-pao.png             # 宫保鸡丁
├── dish-boiled-meat.png          # 水煮肉片
├── dish-fish-head.png            # 剁椒鱼头
├── dish-buddha-jumps.png         # 佛跳墙
├── icon-coin.png                 # 金币图标
├── icon-cooking.png              # 厨艺图标
├── icon-fame.png                 # 名望图标
└── icon-social.png               # 社交图标
```

### 4.3 当前文件名兼容

当前部分文件名与规范不一致，代码已做兼容处理：

| 当前文件名 | 规范文件名 | 状态 |
|-----------|-----------|------|
| `restaurant-bg.png` | `scene-restaurant.png` | 建议替换时重命名 |
| `chef-linwang.png` | `character-linwang.png` | 建议替换时重命名 |

> ⚠️ 重命名时需同步修改 `Main.gd` 中的 `load()` 路径。

---

## 五、美术工作流

### 5.1 交付前自检

美术人员交付资产前，运行验证脚本：

```bash
python tools/validate_art_assets.py
```

脚本会检查：
- 尺寸是否符合预算
- 格式是否为 PNG
- 透明通道是否符合要求
- 文件大小是否在预算内
- 必需资产是否齐全

### 5.2 资产交付流程

```
美术制作（DCC软件）
    ↓ 导出 PNG 到 godot/assets/images/
运行验证脚本（validate_art_assets.py）
    ↓ 全部通过
在 Godot 编辑器中打开项目（自动导入）
    ↓ 按 F5 运行测试
交付完成
```

### 5.3 替换现有资产

替换图片时 **保持文件名不变**，代码中的引用路径无需修改。

### 5.4 新增资产

新增图片时（如小孩肖像、菜品图标），需要同步修改代码：

| 新增资产 | 需修改的代码 |
|---------|------------|
| 顾客肖像 | `CustomerManager.gd` 的 `_get_portrait()`（已配置好，直接放图即可） |
| 菜品图标 | `recipes.gd` 的 `icon` 字段（已配置好，直接放图即可） |
| 剧情背景 | `Main.gd` 中剧情序列数据里的背景引用 |
| NPC立绘 | `StoryManager.gd` 中 NPC 定义里的 `portrait` 字段 |

---

## 六、验收标准与工具

### 6.1 验收检查清单

每张美术资产交付时必须通过：

- [ ] **尺寸**：实际像素尺寸符合预算表（允许 ±5%，肖像类 ±10%）
- [ ] **格式**：PNG（立绘/图标带 alpha，背景/肖像不带 alpha）
- [ ] **命名**：符合命名规范
- [ ] **构图**：符合该类型构图要求（立绘留白、肖像头部居中等）
- [ ] **风格**：水彩风、暖色调，与现有资产风格统一
- [ ] **导入**：在 Godot 编辑器中自动导入无报错
- [ ] **运行**：按 F5 运行，显示正常，无拉伸/变形/错位

### 6.2 自动化工具

| 工具 | 用途 | 命令 |
|------|------|------|
| `tools/validate_art_assets.py` | 校验资产规格 | `python tools/validate_art_assets.py` |
| `tools/apply_texture_import_presets.py` | 优化导入设置 | `python tools/apply_texture_import_presets.py` |

---

## 七、性能优化记录

### 7.1 纹理导入优化（2026-07-12）

**问题**：所有纹理使用 `compress/mode=0`（无损），显存占用 6.4MB

**优化**：按资产类型应用 VRAM 压缩
- 背景图：BC1 + mipmap
- 立绘图：BC7（保透明质量）
- 肖像图：BC1 + mipmap

**效果**：预期显存从 6.4MB 降至约 2.5-3MB（节省 50-60%）

### 7.2 图片加载缓存优化（2026-07-12）

**问题**：`Main.gd` 的 `_update_ui()` 每次刷新都 `load()` 顾客肖像，频繁切换顾客时有 IO 开销

**优化**：新增 `_texture_cache` 字典 + `_load_texture_cached()` 函数，首次加载后缓存

**效果**：同一张肖像只 load 一次，后续直接从内存取

### 7.3 肖像图尺寸优化（待执行）

**问题**：顾客肖像 1024×1024，UI 仅显示 72px 圆形，显存浪费 14 倍

**建议**：美术替换时降至 256×256

**预期效果**：单张肖像显存从 1.2MB 降至 32KB，3张肖像共节省 3.5MB

---

## 八、代码集成指南

### 8.1 图片加载方式

所有图片通过缓存函数加载：

```gdscript
# Main.gd 中的缓存加载函数
func _load_texture_cached(filename: String) -> Texture2D:
    if filename.is_empty():
        return null
    if _texture_cache.has(filename):
        return _texture_cache[filename]
    var tex := load("res://assets/images/" + filename) as Texture2D
    if tex:
        _texture_cache[filename] = tex
    return tex
```

### 8.2 顾客肖像系统

`CustomerManager.gd` 的 `_get_portrait(age, gender)` 支持6种肖像 + 自动降级：

```
age="child"   + gender="male"/"female"  → customer-child.png
age="young"   + gender="male"           → customer-young-male.png
age="young"   + gender="female"         → customer-young-female.png
age="middle"  + gender="male"           → customer-middle-male.png
age="middle"  + gender="female"         → customer-middle-female.png
age="elderly" + gender="male"/"female"  → customer-elderly.png
```

**降级机制**：如果首选肖像文件不存在，自动降级到同龄异性 → 相近年龄 → 老年兜底，避免 UI 空白。

### 8.3 菜品图标系统

`recipes.gd` 每条菜品数据包含 `icon` 字段：

```gdscript
{"name": "麻婆豆腐", ..., "icon": "dish-mapo-tofu.png"}
```

`Main.gd` 的 `_populate_recipe_panel()` 自动加载图标显示在按钮左侧。图标文件不存在时降级为纯文字按钮。

### 8.4 修改图片引用的代码位置

| 代码文件 | 涉及图片的部分 |
|---------|--------------|
| `godot/scripts/Main.gd` | `_build_ui()` 背景图、`_populate_recipe_panel()` 菜谱图标 |
| `godot/scripts/autoload/CustomerManager.gd` | `_get_portrait()` 顾客肖像映射 |
| `godot/scripts/data/recipes.gd` | 菜品 `icon` 字段 |
| `godot/scripts/autoload/StoryManager.gd` | NPC 定义中的 `portrait` 字段 |

---

## 附录：相关文档

- [asset-budget-spec.md](./asset-budget-spec.md) — 详细资产预算规格表
- [../../../overview_art.md](../../overview_art.md) — 美术交接文档（原始版）
- [../../../overview.md](../../overview.md) — 项目总览
