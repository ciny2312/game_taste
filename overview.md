# 本次修复概览：菜谱界面 Bug 修复

## 完成内容
- 修复点击菜品图标时的运行时报错：`corner_radius_all` 属性赋值错误。
- 修复菜谱网格卡片中图片/名称不显示的问题。
- 修复菜谱网格卡片中部分菜品图片/名称溢出边界的问题。

## 关键改动
- `godot/scripts/Main.gd` 的 `_show_recipe_detail`：
  - 将 `paper.corner_radius_all = 12` 改为 `paper.set_corner_radius_all(12)`（Godot 4 中 `corner_radius_all` 是方法而非属性）。
- `godot/scripts/Main.gd` 的 `_populate_recipe_panel`：
  - 方格卡片 `Button` 增加 `clip_contents = true`，强制裁剪溢出内容。
  - 内部 `VBoxContainer` 使用 `set_anchors_preset(PRESET_FULL_RECT)` 并设置 8px 四边 offset，使其填满卡片内容区（Button 是 Control 不是 Container，size_flags 对其子节点无效，会导致 VBox 尺寸为 0，从而把所有内容裁掉）。
  - 菜品图 `TextureRect` 改为 `EXPAND_KEEP_SIZE + STRETCH_KEEP_ASPECT_CENTERED + SIZE_SHRINK_CENTER`，限定在 120×120 区域内按比例缩放，不撑破卡片。
  - 菜名 `Label` 增加 `max_lines_visible = 2` 和 `clip_text = true`，防止长名称溢出。

## 待验证
- 在 Godot 编辑器中运行（F5），确认：
  1. 点击任意菜品图标不再报错，详情弹窗正常弹出。
  2. 网格中所有菜品图片与名称均完整显示在卡片内，无缺失、无溢出。
  3. 未解锁菜品、长菜名、非正方形图片等边界情况表现正常。
