# UI 美化：纸上水墨主题落地

## 做了什么

按你选中的 4 个方向（纸感面板+墨线边框、楷体字体、朱砂印章、立绘背景融合），把游戏 UI 从“黑底描金漆器”整体改成“宣纸+水墨”风格，以配合此前生成的水彩插画。

### 1. 生成 5 张 UI 贴图（本地合成，不依赖网络）

| 文件 | 用途 | 说明 |
|------|------|------|
| `godot/assets/images/ui/ui_frame.png` | 面板/对话框边框 | 宣纸底色 + 墨线外框 + 赭石内线，128×128 9-slice（margin 18） |
| `godot/assets/images/ui/ui_frame_red.png` | 主按钮/印章 | 朱砂底色 + 墨线外框 + 描金内线，128×128 9-slice |
| `godot/assets/images/ui/paper_grain.png` | 全屏纸面颗粒 | 256×256 可平铺，低透明度叠加 |
| `godot/assets/images/ui/vignette.png` | 暗角晕染 | 512×512 中心透明、边缘加深 |
| `godot/assets/images/ui/portrait_shadow.png` | 立绘软投影 | 256×256 柔和椭圆阴影 |

生成脚本：`tools/generate_ui_textures.py`

### 2. 全局楷体字体主题

在 `Main.gd` 的 `_build_ui` 开头创建 Theme + SystemFont：
- 字体回退：`["KaiTi", "STKaiti", "Kaiti SC", "楷体"]`
- 默认字号：15
- 无需下载字体包，直接调用 Windows 系统楷体（或 macOS/iOS 的 Kaiti 回退）

### 3. 面板与按钮样式重写

旧 `_ink_box` 被拆分为：
- `_panel_box(alpha)`：9-slice 宣纸双框，用于面板（透明度可调）
- `_flat_box(bg, border, radius)`：扁平圆角底，用于按钮（支持 hover/pressed 颜色变化）

面板透明度：
- 顾客信息条：0.86
- 对话框：0.88
- 菜谱/做菜：0.96
- 结果/空闲：0.97

按钮：
- 主按钮：朱砂红底 + 墨边（开始做菜、提交、下一位、继续、菜谱、接待）
- 次按钮：宣纸底 + 墨边（预设问题、发送、返回、经营、设置 API）
- 悬停：底色提亮；按下：底色压暗；焦点：描金边

### 4. 文字颜色与辅助元素

- 顶部天数：朱砂色 + 墨边描边
- 顶部属性/轮次：宣纸色 + 墨边描边
- 顾客信息/对话框正文：墨色
- 说话人姓名：朱砂色
- 输入框：宣纸底 + 墨边 + 墨字
- 滑块：滑轨宣纸底 + 朱砂进度条
- 结果面板：正文字墨色、金额朱砂、厨艺提升石青

### 5. 全屏纸面晕染与暗角

在 `_build_ui` 最底层添加两个 `TextureRect`：
- `paper_grain.png`：平铺（TILE），低透明度，mouse_filter = IGNORE
- `vignette.png`：拉伸铺满（SCALE），中透明度，mouse_filter = IGNORE

让场景和 UI 看起来共用同一张水彩画布。

### 6. 立绘软投影与层叠

- 在林望和顾客立绘下方各加一张 `portrait_shadow.png`，形成“人物站在纸面上”的层叠感
- 立绘仍被对话框压住下半身，保持视觉小说可读性

### 7. 阶段切换过渡

`_show_phase` 现在会记录面板之前的可见状态，对新显示的面板做 0.25s 淡入动画（SINE / EASE_OUT），减少生切感。

### 8. 修复图片路径

| 位置 | 旧路径 | 新路径 |
|------|--------|--------|
| `Main.gd` 玩家立绘 | `chef-linwang.png` | `characters/character-linwang.png` |
| `CustomerManager.gd` 顾客肖像 | `customer-xxx.png` | `customers/customer-xxx.png` |
| `StoryManager.gd` 钱老/李师傅 | `customer-elderly.png` | `customers/customer-elderly.png` |
| `recipes.gd` 菜品图标 | `dish-xxx.png` | `dishes/dish-xxx.png` |

## 需要验证

在 Godot 编辑器中按 F5 运行后请确认：
1. 全局文字是楷体（不是默认无衬线）
2. 对话框/菜单是宣纸色双框，不再是黑底金边
3. 顶部天数/属性带墨边描边，可读
4. 对话框文字是墨色，说话人名字是朱砂色
5. 立绘下方有淡淡的投影
6. 切换阶段（对话→做菜→结果）时有淡入动画
7. 顾客肖像、玩家立绘、菜品图标都能正常加载

## 后续可继续打磨

- 若想更极致：可下载并嵌入「霞鹜文楷」等开源字体，打包时不再依赖系统字体
- 暗角/纸面可改用 shader 做动态水彩晕染，但当前 GL Compatibility 渲染器用贴图叠加更稳
- 主 NPC（程海、钱老、李师傅）可改用 `characters/` 下的专属角色立绘，而非顾客肖像
