# ============================================================
# 庆和楼 · 主场景脚本
# 核心循环：顾客生成→对话→做菜→满意度判定→付款→属性更新
# UI 为视觉小说式布局：背景 + 两侧人物立绘 + 底部对话框 + 顶部状态栏
# 所有跨模块状态变化通过 EventBus 信号驱动 UI 自动刷新
# 剧情序列复用底部对话框+立绘播放，支持选项分支；NPC顾客可由剧情信号驱动登场
# ============================================================
extends Control

# === UI节点引用 ===
var day_label: Label             # 左上角：天数
var stat_label: Label            # 右上角：厨艺/名望/社交/金钱
var round_label: Label           # 对话框上方：今日轮次
var customer_panel: Panel        # 顾客信息条（顶部下方）
var name_label: Label
var desc_label: Label
var order_label: Label
var hint_label: Label
var customer_portrait: TextureRect # 顾客/剧情人物立绘（左侧）
var background: TextureRect          # 场景背景图（引用 Main.tscn 中的 Background 节点）
var dialog_panel: Panel            # 底部对话框（对话+剧情共用）
var speaker_label: Label
var dialog_label: Label
var gain_label: Label                     # 属性提升提示（显示在对话框内部第一行）
var _gain_lines: PackedStringArray = []   # 待显示的增益提示行（可累积多行）
var _gain_timer: Timer                    # 自动隐藏计时器
var preset_container: HBoxContainer
var input_hbox: HBoxContainer      # 输入框+发送按钮容器（仅对话阶段）
var input_edit: LineEdit
var send_btn: Button
var cook_btn: Button
var cooking_panel: Panel           # 做菜覆盖层
var wok_label: Label
var cook_dish_icon: TextureRect      # 做菜面板顶部：所选菜品预览图
var cook_cust_box: HBoxContainer     # 做菜阶段顾客信息框（立绘+姓名+外貌）
var cook_cust_portrait: TextureRect  # 顾客立绘
var cook_cust_name: Label            # 顾客姓名
var cook_cust_desc: Label            # 顾客外貌描述
var sliders: Dictionary = {}
var submit_btn: Button
var back_btn: Button
var money_btn: Button              # 使用钞能力（常驻HUD按钮）
var money_panel: Panel             # 钞能力二级菜单（小卡片，不挡全屏）
var next_customer_btn: Button
var close_shop_btn: Button          # 提前打烊按钮（P0：玩家可随时收摊）
var transition_overlay: ColorRect   # 转场遮罩：提前打烊/轮次耗尽→开新天「转暗转亮」用过场强调天数推进
var _transitioning: bool = false    # 转场锁，防止重复触发
var _generating: bool = false                  # 顾客生成协程是否后台运行中（非阻塞候客改造）
var _discard_next_customer: bool = false       # 打烊时标记：在途 generate 完成回调时静默丢弃该顾客
var feedback_label: Label          # 经营操作反馈（位于钞能力菜单内）
var story_continue_btn: Button     # 剧情继续按钮
var story_options_container: VBoxContainer  # 剧情选项按钮容器

# === 状态 ===
var phase: String = "idle"
var ai_thinking: bool = false
var _balance_warned: bool = false  # API余额不足已提示过
var is_typing: bool = false
var _skip_typewriter: bool = false     # 打字机进行中点击对话框可跳过，立即显示全文
var intro_done: bool = false           # 入场剧情(ACT0)是否已结束；结束后才显示顶部状态HUD
var last_result: Dictionary = {}
var dialog_round_count: int = 0
var story_sequence: Array = []   # 当前播放的剧情节点数组
var story_index: int = 0          # 当前播放到第几个节点
var _story_in_reply: bool = false # 当前正在播放选项 reply（非真实剧情序列）
var _story_reply_action: String = "" # 选项回复播完要执行的 action
var story_customer_portrait: Texture2D  # 剧情播放时右侧立绘（NPC）
var _awaiting_result_dismiss: bool = false   # 结果阶段：顾客反应+付款已显示，等待玩家点击鼠标回到常态
var _awaiting_patience_dismiss: bool = false  # 顾客耐心/轮次耗尽：先显示耐性语句，等玩家点击一次再进入做菜
var _awaiting_reaction_dismiss: bool = false  # 结果阶段：顾客评价已显示，等玩家点击一次再显示付款金额
var _contest_active: bool = false   # 是否正在进行支线1·厨艺大赛的一轮做菜（HOST词/跳过付款用）
var _contest_round: int = 0         # 当前 contest 轮次（1/2/3），供 HOST 词与结果路由使用

# === 纹理缓存 ===
# 缓存已加载的肖像/图标纹理，避免每次 _update_ui() 重复 load() 浪费IO
# 键: 文件名（如 "customer-elderly.png"），值: Texture2D
var _texture_cache: Dictionary = {}
# 纯黑背景纹理（开场前3句"黑底静音"用；运行时生成 960x640 黑图，避免依赖外部黑图资源）
var _black_texture: ImageTexture
# 当前剧情序列的 SEQ 级背景（供节点级 bg 覆盖回退；节点无 bg 字段时用此）
var _story_seq_bg: String = ""

# === 服务（用真实 class_name 类型，获得编辑器补全与编译期检查）===
var ai_service: AIService
var audio_service: AudioService

const PRESET_QUESTIONS = ["您能吃辣吗？", "口味偏甜还是偏咸？", "有什么忌口吗？", "火候有什么偏好？"]
const DIMENSIONS = [
	{"key": "sweet", "label": "甜度"},
	{"key": "salty", "label": "咸度"},
	{"key": "spicy", "label": "辣度"},
	{"key": "heat", "label": "火候"},
]

func _ready() -> void:
	# 创建服务实例
	ai_service = AIService.new()
	add_child(ai_service)
	audio_service = AudioService.new()
	add_child(audio_service)
	# 生成纯黑背景纹理（尺寸对齐视口 960x640，确保 TextureRect.expand_mode 下完整铺满黑底）
	_black_texture = _make_black_texture()
	# 将 AI 服务实例注入顾客管理器，供其生成外貌描述
	CustomerManager.ai_service = ai_service
	# 加载 UI 9-slice 宣纸/朱砂边框贴图
	_frame_box = _make_frame_box("res://assets/images/ui/ui_frame.png")
	_frame_red_box = _make_frame_box("res://assets/images/ui/ui_frame_red.png")
	# 信号驱动：所有跨模块状态变化都自动刷新 UI，不必在每处手动调 _update_ui()
	# 用与信号参数数量一致的 lambda 连接，规避 Godot 4 的 arity 检查
	EventBus.stats_changed.connect(func(_c, _f, _s, _m): _update_ui())
	EventBus.stat_gained.connect(_on_stat_gained)
	EventBus.day_changed.connect(func(_d): _update_ui())
	EventBus.round_changed.connect(func(_r): _update_ui())
	EventBus.shop_closed.connect(func(): _update_ui())
	EventBus.customer_spawned.connect(func(_c): _update_ui())
	# 【体验优化·非阻塞候客】generate 完成(含真AI描述)后由本信号接管：切对话阶段+播招呼语
	CustomerManager.customer_generated.connect(_on_customer_generated)
	EventBus.customer_left.connect(func(): _update_ui())
	EventBus.dish_served.connect(func(_l, _p): _update_ui())
	# 剧情：序列开始 → 复用对话框播放；NPC请求 → 生成NPC顾客
	EventBus.story_sequence_started.connect(_on_story_sequence_started)
	EventBus.npc_customer_requested.connect(_on_npc_customer_requested)
	# 支线1·厨艺大赛：触发一轮真实做菜过场（START 钩子）
	EventBus.contest_cook_requested.connect(_on_contest_cook_requested)
	# 支线2·李师傅：OPEN 接受「做剁椒鱼头」→ 当前李师傅顾客进入鱼头做菜
	EventBus.lishifu_fishhead_cook_requested.connect(_on_lishifu_fishhead_cook_requested)
	_build_ui()
	# 转场遮罩：提前打烊/轮次耗尽进入新一天时「转暗→转亮」，强化天数推进的实感
	transition_overlay = ColorRect.new()
	transition_overlay.set_anchors_preset(PRESET_FULL_RECT)
	transition_overlay.color = Color(0.05, 0.04, 0.07, 1)   # 近黑墨色，呼应水墨基调
	transition_overlay.modulate = Color(1, 1, 1, 0)
	transition_overlay.visible = false
	transition_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(transition_overlay)
	transition_overlay.move_to_front()
	background = get_node("Background") as TextureRect
	_update_ui()
	# 开场剧情：ACT0归乡前序（首次启动时触发）；播放期间隐藏状态HUD，结束后才显示
	if StoryManager.should_start_act0():
		intro_done = false
		StoryManager.start_act0()
	else:
		intro_done = true
		_show_phase("idle")

# 缓存加载纹理：避免每次 UI 刷新都重复 load() 同一张图
# 第一次调用会 load 并缓存，后续直接从 _texture_cache 取
func _load_texture_cached(filename: String) -> Texture2D:
	if filename.is_empty():
		return null
	if _texture_cache.has(filename):
		return _texture_cache[filename]
	var tex := load("res://assets/images/" + filename) as Texture2D
	if tex:
		_texture_cache[filename] = tex
	return tex

# 运行时生成纯黑纹理（尺寸对齐视口 960x640，保证 TextureRect.expand_mode=FIT_WIDTH_PROPORTIONAL 下完整铺满）
func _make_black_texture() -> ImageTexture:
	var img := Image.create(960, 640, false, Image.FORMAT_RGBA8)
	img.fill(Color.BLACK)
	return ImageTexture.create_from_image(img)

# 国风配色（宣纸 / 墨 / 朱砂 / 描金 / 石青 / 赭石）
const C_PAPER := Color("efe2c0")      # 宣纸米色
const C_INK := Color("3a322a")        # 墨色
const C_VERMILION := Color("9e2b25")  # 朱砂
const C_GOLD := Color("d4af37")       # 描金
const C_TEAL := Color("2e6b6b")       # 石青
const C_OCHRE := Color("b9893f")      # 赭石
const C_BROWN := Color("6e4626")      # 棕（替代朱砂作为主按钮/滑块底色，避免红太突兀）

# 9-slice 宣纸双框贴图（共享，避免每个面板重复加载）
var _frame_box: StyleBoxTexture
var _frame_red_box: StyleBoxTexture

func _make_frame_box(path: String) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = load(path) as Texture2D
	sb.region_rect = Rect2(0, 0, 128, 128)
	sb.texture_margin_left = 18
	sb.texture_margin_right = 18
	sb.texture_margin_top = 18
	sb.texture_margin_bottom = 18
	sb.expand_margin_left = 0
	sb.expand_margin_right = 0
	sb.expand_margin_top = 0
	sb.expand_margin_bottom = 0
	return sb

# 宣纸双框 9-slice，用于面板（支持按 alpha 调透明度）
func _panel_box(alpha: float = 1.0) -> StyleBoxTexture:
	var sb := _frame_box.duplicate() as StyleBoxTexture
	sb.modulate_color = Color(1, 1, 1, alpha)
	return sb

# 扁平圆角按钮底（支持 hover/pressed 颜色变化）
func _flat_box(bg: Color, border: Color, radius: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

# 半透明圆角背景：现在用宣纸贴图，alpha 控制浓淡
func _semi_panel(alpha: float = 0.92) -> StyleBoxTexture:
	return _panel_box(alpha)

# 对话框背景：纯净深色圆角块（可读性最佳，墨字改浅色后清晰可读）
func _dialog_bg() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.10, 0.08, 0.9)
	sb.border_color = C_INK
	sb.set_border_width_all(0)
	sb.corner_radius_top_left = 10
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 10
	sb.corner_radius_bottom_right = 10
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

# 全屏面板背景（顾客条/菜谱/做菜/结果/空闲）：纯色暗底，无纹理描边，杜绝画面边缘绿线
func _screen_panel(alpha: float = 0.92) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.07, 0.05, alpha)
	sb.border_color = C_INK
	sb.set_border_width_all(0)
	sb.corner_radius_top_left = 0
	sb.corner_radius_top_right = 0
	sb.corner_radius_bottom_left = 0
	sb.corner_radius_bottom_right = 0
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb

# 按钮样式：主按钮=朱砂印章底，次按钮=宣纸墨边
func _style_button(btn: Button, primary: bool = true) -> void:
	var base: Color = C_BROWN if primary else C_PAPER
	var font: Color = C_PAPER if primary else C_INK
	btn.add_theme_stylebox_override("normal", _flat_box(base, C_INK, 8))
	btn.add_theme_stylebox_override("hover", _flat_box(base.lightened(0.10), C_INK, 8))
	btn.add_theme_stylebox_override("pressed", _flat_box(base.darkened(0.12), C_INK, 8))
	btn.add_theme_stylebox_override("focus", _flat_box(base, C_GOLD, 8))
	btn.add_theme_color_override("font_color", font)
	btn.add_theme_color_override("font_hover_color", font.lightened(0.15))
	btn.add_theme_color_override("font_pressed_color", font.darkened(0.15))

# 全屏纸面颗粒 + 暗角叠加：让所有场景和 UI 共用同一张水彩画布
func _add_paper_overlays() -> void:
	var grain := TextureRect.new()
	grain.texture = load("res://assets/images/ui/paper_grain.png") as Texture2D
	grain.set_anchors_preset(PRESET_FULL_RECT)
	grain.stretch_mode = TextureRect.STRETCH_TILE
	grain.modulate = Color(1, 1, 1, 0.55)
	grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(grain)
	var vignette := TextureRect.new()
	vignette.texture = load("res://assets/images/ui/vignette.png") as Texture2D
	vignette.set_anchors_preset(PRESET_FULL_RECT)
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.modulate = Color(1, 1, 1, 0.55)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vignette)

# 立绘软投影：置于透明立绘之下，形成“人物站在纸面上”的层叠感
func _add_portrait_shadow(preset: int, left: int, top: int, right: int, bottom: int) -> TextureRect:
	var shadow := TextureRect.new()
	shadow.texture = load("res://assets/images/ui/portrait_shadow.png") as Texture2D
	shadow.set_anchors_preset(preset)
	shadow.offset_left = left
	shadow.offset_top = top
	shadow.offset_right = right
	shadow.offset_bottom = bottom
	shadow.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	shadow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shadow)
	return shadow

# ============================================================
# UI 构建（视觉小说式布局，960×640 逻辑分辨率）
# ============================================================
func _build_ui() -> void:
	# 全局水墨主题：默认中文字体使用楷体（Windows 自带 KaiTi；跨平台回退到 STKaiti / Kaiti SC）
	var ui_theme := Theme.new()
	# Web 端浏览器沙箱无法访问操作系统字体，SystemFont 会导致中文全部乱码；
	# 因此改为加载打进包内的楷体字体文件（simkai.ttf），保证桌面/Web 一致显示。
	var kai_font: Font = load("res://assets/fonts/simkai.ttf")
	ui_theme.default_font = kai_font
	ui_theme.default_font_size = 15
	self.theme = ui_theme
	# 全屏纸面晕染与暗角（最底层，不拦截鼠标）
	_add_paper_overlays()

	# --- 顶部状态：分立标签（无整条黑框），黑底条已删除 ---
	# 左上：天数（无边框，浅色字+墨描边，与右上角属性同款），独立悬浮标签
	day_label = Label.new()
	day_label.set_anchors_preset(PRESET_TOP_LEFT)
	day_label.offset_left = 12
	day_label.offset_top = 8
	day_label.offset_right = 12 + 130
	day_label.offset_bottom = 8 + 40
	day_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	day_label.add_theme_color_override("font_color", C_PAPER)
	day_label.add_theme_color_override("font_outline_color", C_INK)
	day_label.add_theme_constant_override("outline_size", 2)
	day_label.add_theme_font_size_override("font_size", 20)
	add_child(day_label)
	day_label.z_index = 10
	# 右上角：属性（宣纸色+墨边描边，右对齐）
	stat_label = Label.new()
	stat_label.set_anchors_preset(PRESET_TOP_RIGHT)
	stat_label.offset_left = -376
	stat_label.offset_top = 12
	stat_label.offset_right = -16
	stat_label.offset_bottom = 12 + 28
	stat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stat_label.add_theme_color_override("font_color", C_PAPER)
	stat_label.add_theme_color_override("font_outline_color", C_INK)
	stat_label.add_theme_constant_override("outline_size", 2)
	stat_label.add_theme_font_size_override("font_size", 16)
	add_child(stat_label)
	stat_label.z_index = 10

	# --- 轮次指示：放在对话框右上角，对话时随时查看 ---
	round_label = Label.new()
	round_label.set_anchors_preset(PRESET_BOTTOM_RIGHT)
	round_label.offset_right = -35
	round_label.offset_left = -255
	round_label.offset_top = -240
	round_label.offset_bottom = -214
	round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	round_label.add_theme_color_override("font_color", C_PAPER)
	round_label.add_theme_color_override("font_outline_color", C_INK)
	round_label.add_theme_constant_override("outline_size", 2)
	round_label.add_theme_font_size_override("font_size", 15)
	round_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(round_label)
	round_label.z_index = 10

	# --- 顾客信息条（顶部下方，对话/做菜/结果阶段显示；加高以便看清字体）---
	customer_panel = Panel.new()
	customer_panel.set_anchors_preset(PRESET_TOP_WIDE)
	customer_panel.offset_top = 54
	customer_panel.offset_bottom = 114
	customer_panel.add_theme_stylebox_override("panel", _panel_box(0.86))
	add_child(customer_panel)
	var info_hbox := HBoxContainer.new()
	info_hbox.set_anchors_preset(PRESET_FULL_RECT)
	info_hbox.offset_left = 14
	info_hbox.offset_top = 8
	info_hbox.offset_right = -14
	info_hbox.offset_bottom = -8
	info_hbox.add_theme_constant_override("separation", 20)
	customer_panel.add_child(info_hbox)
	name_label = Label.new()
	name_label.add_theme_color_override("font_color", C_INK)
	name_label.add_theme_font_size_override("font_size", 17)
	info_hbox.add_child(name_label)
	order_label = Label.new()
	order_label.add_theme_color_override("font_color", C_INK)
	order_label.add_theme_font_size_override("font_size", 15)
	info_hbox.add_child(order_label)
	hint_label = Label.new()
	hint_label.add_theme_color_override("font_color", C_OCHRE)
	hint_label.add_theme_font_size_override("font_size", 15)
	info_hbox.add_child(hint_label)
	desc_label = Label.new()
	desc_label.add_theme_color_override("font_color", Color(C_INK, 0.75))
	desc_label.add_theme_font_size_override("font_size", 15)
	desc_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_hbox.add_child(desc_label)

	# --- 左侧顾客/剧情人物立绘（底部对齐，对话框会盖住下半身，视觉小说标准效果）---
	# 不再显示林望立绘；顾客与剧情人物都显示在左侧；整体上移30px避免被对话框压太低
	# 立绘缩小一点：宽 300→240，高度等比收窄；阴影等比外扩做软投影
	_add_portrait_shadow(PRESET_BOTTOM_LEFT, -20, -540, 260, -162)
	customer_portrait = TextureRect.new()
	customer_portrait.set_anchors_preset(PRESET_BOTTOM_LEFT)
	customer_portrait.offset_left = 0
	customer_portrait.offset_top = -530
	customer_portrait.offset_right = 240
	customer_portrait.offset_bottom = -162
	customer_portrait.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	customer_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(customer_portrait)

	# --- 底部对话框（说话人 + 打字机文字 + 预设问题 + 输入 + 做菜 + 剧情控件）---
	dialog_panel = Panel.new()
	dialog_panel.set_anchors_preset(PRESET_BOTTOM_WIDE)
	dialog_panel.offset_left = 10
	dialog_panel.offset_top = -250
	dialog_panel.offset_right = -10
	dialog_panel.offset_bottom = -10
	dialog_panel.add_theme_stylebox_override("panel", _dialog_bg())
	add_child(dialog_panel)
	# 轮次标签画在对话框之上，才能显示在对话框右上角
	round_label.move_to_front()
	# 打字机进行中点击可跳过；剧情普通节点(非首节点)点击对话框推进
	dialog_panel.gui_input.connect(_on_dialog_panel_gui_input)
	var dlg_vbox := VBoxContainer.new()
	dlg_vbox.set_anchors_preset(PRESET_FULL_RECT)
	dlg_vbox.offset_left = 16
	dlg_vbox.offset_top = 10
	dlg_vbox.offset_right = -16
	dlg_vbox.offset_bottom = -10
	dlg_vbox.add_theme_constant_override("separation", 6)
	dialog_panel.add_child(dlg_vbox)
	speaker_label = Label.new()
	speaker_label.add_theme_color_override("font_color", C_PAPER)
	speaker_label.add_theme_font_size_override("font_size", 18)
	dlg_vbox.add_child(speaker_label)
	dialog_label = Label.new()
	dialog_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialog_label.custom_minimum_size = Vector2(0, 48)
	dialog_label.add_theme_color_override("font_color", C_PAPER)
	dlg_vbox.add_child(dialog_label)
	preset_container = HBoxContainer.new()
	preset_container.add_theme_constant_override("separation", 6)
	dlg_vbox.add_child(preset_container)
	for q in PRESET_QUESTIONS:
		var btn := Button.new()
		btn.text = q
		btn.pressed.connect(_on_preset_pressed.bind(q))
		_style_button(btn, false)
		preset_container.add_child(btn)
	# 输入框+发送（仅对话阶段显示）
	input_hbox = HBoxContainer.new()
	dlg_vbox.add_child(input_hbox)
	input_edit = LineEdit.new()
	input_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input_edit.placeholder_text = "或自己问点什么..."
	input_edit.text_submitted.connect(func(_t): _on_send_pressed())
	input_edit.add_theme_stylebox_override("normal", _flat_box(C_PAPER, C_INK, 4))
	input_edit.add_theme_stylebox_override("focus", _flat_box(C_PAPER.lightened(0.05), C_GOLD, 4))
	input_edit.add_theme_color_override("font_color", C_INK)
	input_edit.add_theme_color_override("font_placeholder_color", Color(C_INK, 0.55))
	input_hbox.add_child(input_edit)
	send_btn = Button.new()
	send_btn.text = "发送"
	send_btn.pressed.connect(_on_send_pressed)
	_style_button(send_btn, false)
	input_hbox.add_child(send_btn)
	cook_btn = Button.new()
	cook_btn.text = "开始做菜"
	cook_btn.pressed.connect(_on_cook_pressed)
	_style_button(cook_btn, true)
	dlg_vbox.add_child(cook_btn)
	# 属性提升提示：显示在对话框内部第一行（由 EventBus.stat_gained 驱动）
	gain_label = Label.new()
	gain_label.add_theme_color_override("font_color", C_GOLD)
	gain_label.add_theme_font_size_override("font_size", 16)
	gain_label.add_theme_color_override("font_outline_color", C_INK)
	gain_label.add_theme_constant_override("outline_size", 3)
	gain_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gain_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gain_label.visible = false
	dlg_vbox.add_child(gain_label)
	dlg_vbox.move_child(gain_label, 0)   # 置于对话框内容最上方，作为第一行
	# 增益提示自动隐藏计时器（累积多行后统一计时）
	_gain_timer = Timer.new()
	_gain_timer.wait_time = 2.5
	_gain_timer.one_shot = true
	_gain_timer.timeout.connect(_on_gain_timer_timeout)
	add_child(_gain_timer)
	# 剧情继续按钮（仅剧情阶段普通节点显示）
	story_continue_btn = Button.new()
	story_continue_btn.text = "继续 ▶"
	story_continue_btn.visible = false
	story_continue_btn.pressed.connect(_on_story_continue)
	_style_button(story_continue_btn, true)
	dlg_vbox.add_child(story_continue_btn)
	# 剧情选项容器（仅剧情阶段选项节点显示）
	story_options_container = VBoxContainer.new()
	story_options_container.visible = false
	story_options_container.add_theme_constant_override("separation", 6)
	dlg_vbox.add_child(story_options_container)

	# 菜谱查看 UI 已移除（重构准备），做菜核心保留

# --- 做菜面板（全屏半透明覆盖层）---
	cooking_panel = Panel.new()
	cooking_panel.set_anchors_preset(PRESET_FULL_RECT)
	cooking_panel.add_theme_stylebox_override("panel", _screen_panel(0.96))
	add_child(cooking_panel)
	var cook_vbox := VBoxContainer.new()
	cook_vbox.set_anchors_preset(PRESET_FULL_RECT)
	cook_vbox.offset_left = 160
	cook_vbox.offset_top = 90
	cook_vbox.offset_right = -160
	cook_vbox.offset_bottom = -90
	cook_vbox.add_theme_constant_override("separation", 12)
	cooking_panel.add_child(cook_vbox)
	# 做菜面板顶部：当前顾客（博主/普通顾客）立绘 + 姓名 + 外貌框（_select_recipe 填充）
	cook_cust_box = HBoxContainer.new()
	cook_cust_box.add_theme_constant_override("separation", 12)
	cook_vbox.add_child(cook_cust_box)
	cook_cust_portrait = TextureRect.new()
	cook_cust_portrait.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	cook_cust_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cook_cust_portrait.custom_minimum_size = Vector2(120, 120)
	cook_cust_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cook_cust_box.add_child(cook_cust_portrait)
	var cook_cust_vbox := VBoxContainer.new()
	cook_cust_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cook_cust_box.add_child(cook_cust_vbox)
	cook_cust_name = Label.new()
	cook_cust_name.add_theme_color_override("font_color", C_PAPER)
	cook_cust_name.add_theme_font_size_override("font_size", 18)
	cook_cust_vbox.add_child(cook_cust_name)
	cook_cust_desc = Label.new()
	cook_cust_desc.add_theme_color_override("font_color", Color(C_PAPER, 0.8))
	cook_cust_desc.add_theme_font_size_override("font_size", 14)
	cook_cust_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cook_cust_vbox.add_child(cook_cust_desc)
	# 做菜面板顶部：所选菜品预览图（进入做菜时由 _select_recipe 加载 icon）
	cook_dish_icon = TextureRect.new()
	cook_dish_icon.texture = null
	cook_dish_icon.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	cook_dish_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cook_dish_icon.custom_minimum_size = Vector2(0, 120)
	cook_dish_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cook_dish_icon.visible = false
	cook_vbox.add_child(cook_dish_icon)
	wok_label = Label.new()
	wok_label.text = "🍳"
	wok_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wok_label.add_theme_font_size_override("font_size", 40)
	wok_label.add_theme_color_override("font_color", C_INK)
	cook_vbox.add_child(wok_label)
	for dim in DIMENSIONS:
		var row := HBoxContainer.new()
		cook_vbox.add_child(row)
		var lbl := Label.new()
		lbl.text = dim["label"] + "：5"
		lbl.custom_minimum_size = Vector2(80, 0)
		row.add_child(lbl)
		var slider := HSlider.new()
		slider.min_value = 0
		slider.max_value = 10
		slider.value = 5
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.value_changed.connect(_on_slider_changed.bind(dim["key"], lbl, dim["label"]))
		slider.add_theme_stylebox_override("slider", _flat_box(C_PAPER.darkened(0.10), C_INK, 2))
		slider.add_theme_stylebox_override("grabber_area", _flat_box(C_BROWN, C_INK, 2))
		slider.add_theme_stylebox_override("grabber_area_highlight", _flat_box(C_BROWN.lightened(0.12), C_INK, 2))
		row.add_child(slider)
		sliders[dim["key"]] = {"slider": slider, "label": lbl}
	var cook_actions := HBoxContainer.new()
	cook_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	cook_actions.add_theme_constant_override("separation", 24)
	cook_vbox.add_child(cook_actions)
	back_btn = Button.new()
	back_btn.text = "返回对话"
	back_btn.pressed.connect(_on_back_pressed)
	_style_button(back_btn, false)
	cook_actions.add_child(back_btn)
	submit_btn = Button.new()
	submit_btn.text = "提交菜品"
	submit_btn.pressed.connect(_on_submit_pressed)
	_style_button(submit_btn, true)
	cook_actions.add_child(submit_btn)

	# --- 空闲HUD：两个常驻按钮（背景常显，不再黑屏）---
	# 接待顾客（主按钮，左下）
	next_customer_btn = Button.new()
	next_customer_btn.text = "接待顾客"
	next_customer_btn.pressed.connect(_on_next_customer_pressed)
	_style_button(next_customer_btn, true)
	next_customer_btn.set_anchors_preset(PRESET_BOTTOM_LEFT)
	next_customer_btn.offset_left = 20
	next_customer_btn.offset_top = -76
	next_customer_btn.offset_right = 240
	next_customer_btn.offset_bottom = -20
	add_child(next_customer_btn)
	# 使用钞能力（次按钮，左下紧邻）
	money_btn = Button.new()
	money_btn.text = "使用钞能力"
	money_btn.pressed.connect(_on_money_pressed)
	_style_button(money_btn, false)
	money_btn.set_anchors_preset(PRESET_BOTTOM_LEFT)
	money_btn.offset_left = 260
	money_btn.offset_top = -76
	money_btn.offset_right = 480
	money_btn.offset_bottom = -20
	add_child(money_btn)
	# 提前打烊（P0：玩家可随时收摊，20轮变为天花板而非硬性指标）
	close_shop_btn = Button.new()
	close_shop_btn.text = "提前打烊"
	close_shop_btn.pressed.connect(_on_close_shop_pressed)
	_style_button(close_shop_btn, false)
	close_shop_btn.set_anchors_preset(PRESET_BOTTOM_LEFT)
	close_shop_btn.offset_left = 500
	close_shop_btn.offset_top = -76
	close_shop_btn.offset_right = 720
	close_shop_btn.offset_bottom = -20
	add_child(close_shop_btn)
	# --- 钞能力二级菜单（小卡片，不占满全屏，背景仍可见）---
	money_panel = Panel.new()
	money_panel.visible = false
	money_panel.set_anchors_preset(PRESET_FULL_RECT)
	money_panel.offset_left = 300
	money_panel.offset_top = 100
	money_panel.offset_right = -300
	money_panel.offset_bottom = -140
	# 无描金边框的浅色卡片（仅做底色衬托，不圈框），保证内部深色文字清晰可读
	var mb := StyleBoxFlat.new()
	mb.bg_color = Color(C_PAPER, 0.95)
	mb.set_border_width_all(0)
	mb.corner_radius_top_left = 10
	mb.corner_radius_top_right = 10
	mb.corner_radius_bottom_left = 10
	mb.corner_radius_bottom_right = 10
	mb.content_margin_left = 14
	mb.content_margin_right = 14
	mb.content_margin_top = 10
	mb.content_margin_bottom = 10
	money_panel.add_theme_stylebox_override("panel", mb)
	add_child(money_panel)
	var money_vbox := VBoxContainer.new()
	money_vbox.set_anchors_preset(PRESET_FULL_RECT)
	money_vbox.offset_left = 18
	money_vbox.offset_top = 14
	money_vbox.offset_right = -18
	money_vbox.offset_bottom = -14
	money_vbox.add_theme_constant_override("separation", 10)
	money_panel.add_child(money_vbox)
	var money_title := Label.new()
	money_title.text = "💰 使用钞能力"
	money_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	money_title.add_theme_color_override("font_color", C_INK)
	money_title.add_theme_font_size_override("font_size", 20)
	money_vbox.add_child(money_title)
	var mgmt_list = [
		{"text": "买食材试菜(100金→厨艺+1)", "action": "practice"},
		{"text": "去外地采风(500金→厨艺+5)", "action": "trip"},
		{"text": "打广告(100金→名望+1)", "action": "ad"},
		{"text": "大型宣传(1000金→名望+5)", "action": "promotion"},
	]
	for m in mgmt_list:
		var btn := Button.new()
		btn.text = m["text"]
		btn.pressed.connect(_on_management_pressed.bind(m["action"]))
		_style_button(btn, false)
		money_vbox.add_child(btn)
	feedback_label = Label.new()
	feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	feedback_label.add_theme_color_override("font_color", C_INK)
	money_vbox.add_child(feedback_label)
	var money_close := Button.new()
	money_close.text = "关闭"
	money_close.pressed.connect(_on_money_close)
	_style_button(money_close, false)
	money_vbox.add_child(money_close)

	# 菜谱查看 UI 已移除（重构准备），做菜核心保留

# ============================================================
# 状态切换
# ============================================================
func _show_phase(p: String) -> void:
	phase = p
	# 背景：非剧情阶段统一显示店内图；剧情背景由 _on_story_sequence_started 按序列设置
	if p != "story" and background:
		if _contest_active:
			background.texture = _load_texture_cached("scenes/scene-contest-stage.png")  # 大赛做菜阶段保持赛场图
		else:
			background.texture = _load_texture_cached(StoryManager.BG_RESTAURANT)
	# 记录切换前各主面板的可见状态，用于新显示面板做淡入动画
	var panels: Array[Control] = [customer_panel, dialog_panel, cooking_panel]
	var prev_visible: Dictionary = {}
	for node in panels:
		if node:
			prev_visible[node] = node.visible
	# 对话 / 剧情 / 结果 都复用立绘 + 底部对话框（结果阶段让顾客在对话框里说出反应）
	var show_dialog := p == "dialogue"
	var show_story := p == "story"
	customer_panel.visible = p in ["dialogue", "cooking", "result", "recipe"]
	customer_portrait.visible = p in ["dialogue", "story", "result"]
	dialog_panel.visible = p in ["dialogue", "story", "result"]
	cooking_panel.visible = p == "cooking"
	# 钞能力子菜单仅在 idle 阶段点击时临时弹出，切阶段一律收起
	money_panel.visible = false
	# 空闲HUD按钮：仅 idle 阶段显示（背景常显，不再黑屏）
	next_customer_btn.visible = p == "idle"
	next_customer_btn.disabled = (p != "idle")   # 防御：非空闲态一律禁用；空闲态复位可点（生成等待期由本函数外显式禁用）
	money_btn.visible = p == "idle"
	close_shop_btn.visible = p == "idle" and not GameManager.is_closed
	# 新显示的面板做淡入动画，软化阶段切换
	for node in panels:
		if node and not prev_visible.get(node, false) and node.visible:
			node.modulate = Color(1, 1, 1, 0)
			var tw := create_tween()
			tw.tween_property(node, "modulate", Color(1, 1, 1, 1), 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# 顶部状态HUD：入场剧情(ACT0)未结束时一律隐藏；结束后仅在对应阶段显示
	day_label.visible = intro_done
	stat_label.visible = intro_done
	# 轮次：对话/剧情/做菜/结果阶段显示（在对话框上方，方便对话时查看）；空闲与菜谱界面隐藏
	round_label.visible = intro_done and p in ["dialogue", "story", "cooking", "result"]
	# 对话框内的顾客交互控件：仅 dialogue 阶段显示；剧情控件默认隐藏，由 _show_story_node 按需显示
	preset_container.visible = show_dialog
	input_hbox.visible = show_dialog
	cook_btn.visible = show_dialog
	story_continue_btn.visible = false
	story_options_container.visible = false
	if p == "idle":
		next_customer_btn.text = "今日打烊 · 开始新一天" if GameManager.is_closed else "接待顾客"

# ============================================================
# UI 更新（由 EventBus 信号自动触发）
# ============================================================
func _update_ui() -> void:
	# 顶部拆分为三处差异化信息：左天数 / 右属性 / 对话框上方轮次
	day_label.text = "第 %d 天" % GameManager.day
	stat_label.text = "厨艺 %d   名望 %d   社交 %d   💰 %d" % [
		PlayerManager.cooking, PlayerManager.fame, PlayerManager.social, PlayerManager.money]
	round_label.text = "今日轮次 %d / %d" % [GameManager.round_budget, GameManager.max_round]
	# 剧情播放中不打断立绘（剧情立绘由 _on_story_sequence_started 单独设置）
	if phase == "story":
		return
	var c = CustomerManager.current
	if not c.is_empty():
		name_label.text = c["name"]
		desc_label.text = c["description"]
		order_label.text = "点了一道「" + c["dish"] + "」"
		var pat_text = {"high": "高", "mid": "中", "low": "低"}[c["patience"]]
		hint_label.text = "耐心：" + pat_text + " | 对话 %d/%d轮" % [dialog_round_count, c["max_dialog_rounds"]]
		var tex = _load_texture_cached(c["portrait"])
		if tex:
			customer_portrait.texture = tex
	else:
		name_label.text = ""
		desc_label.text = ""
		order_label.text = ""
		hint_label.text = ""
		customer_portrait.texture = null

# ============================================================
# 顾客接待 / 对话逻辑
# ============================================================
func _on_next_customer_pressed() -> void:
	if GameManager.is_closed:
		# 轮次耗尽打烊：与「提前打烊」走同一过场，天数推进带视觉反馈
		await _start_new_day_with_transition()
		return
	# 支线1：厨艺大赛邀约（名望≥10时触发过场）
	if StoryManager.should_spawn_contest():
		EventBus.story_sequence_started.emit(StoryManager.SEQ_CONTEST_INVITE)
		return
	# 主线：程海登场（厨艺≥10且两支线了结，或兜底经营≥20天）
	if StoryManager.should_spawn_chenghai() and randf() < StoryManager.CHENGHAI_SPAWN_CHANCE:
		CustomerManager.spawn_npc_by_id("chenghai")
		return
	# 主线：该触发钱老剧情时，交 StoryManager 处理（首次播前往序列，重试直接生成）
	if StoryManager.should_go_to_qinghelou():
		StoryManager.request_qianlao_encounter()
		return
	# 先把轮次计数归零，再触发顾客生成
	dialog_round_count = 0
	# 【体验优化·非阻塞候客】
	# 旧逻辑：await CustomerManager.generate(...) 会卡住主循环，直到真AI描述(最长5s)返回，期间界面冻结、无反馈。
	# 新逻辑：点击后立即给反馈，让 generate 在后台协程跑，完成由 customer_generated 信号接管后续。
	_generating = true
	next_customer_btn.disabled = true   # 防生成期间重复点击（双保险，按钮已置灰）
	dialog_panel.visible = true         # 空闲态对话框默认隐藏；这里临时显示以承载候客衔接语
	speaker_label.text = ""             # 候客时还没有具体说话人，清空说话人
	_show_loading_line("arrive")        # 显示候客衔接语（不阻塞）
	CustomerManager.generate(RecipeManager.unlocked_recipes)  # 注意：不 await，后台协程
	return                              # 立即交还主循环，不再阻塞界面

# 【体验优化·非阻塞】generate 协程完成后(含真AI描述)由 customer_generated 信号回调：
# 切到对话阶段、播招呼语；期间重复点击已被按钮禁用挡住。
func _on_customer_generated(c: Dictionary) -> void:
	_generating = false
	next_customer_btn.disabled = false
	# 边界：等待期间玩家已打烊(或正在转场开新天)→ 丢弃本次到店，恢复空闲态，不进对话。
	# _discard_next_customer 由 _on_close_shop_pressed 在生成途中打烊时置位，此处消费。
	if _discard_next_customer or GameManager.is_closed or _transitioning:
		_discard_next_customer = false
		dialog_panel.visible = false   # 还原空闲态：隐藏对话框
		return
	_show_phase("dialogue")            # 显示顾客信息条+对话框，隐藏"接待顾客"按钮
	await _greet_customer()            # _greet_customer 内部会覆盖 speaker/dialog，自然清掉候客衔接语

# NPC顾客由剧情信号驱动登场（如钱老）
func _on_npc_customer_requested(npc_id: String) -> void:
	dialog_round_count = 0
	CustomerManager.spawn_npc_by_id(npc_id)
	_show_phase("dialogue")
	_update_ui()   # 立即刷新立绘与顾客信息条：spawn 时仍处 story 阶段，信号回调的 _update_ui 会因 phase=="story" 提前 return，故此处补刷，确保博主一登场就显示立绘/姓名/外貌
	# C 事件博主：复用钱老同款桥生成顾客后，额外播一次招呼语（钱老路径不受此守卫影响）
	if npc_id == "foodie_blogger":
		await _greet_customer()

# 提前打烊 / 轮次耗尽 → 进入新一天，带「转暗→转亮」过场，让玩家明确感知天数推进
# 转场期间遮罩拦截输入；新一天状态（开新天/刷界面/查日常事件）在全黑瞬间推进，
# 黑屏中央同步闪出「第 N 天」大字，解决「点击打烊但天数无实感」的问题
func _start_new_day_with_transition() -> void:
	if _transitioning:
		return
	_transitioning = true
	transition_overlay.visible = true
	transition_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	transition_overlay.modulate = Color(1, 1, 1, 0)
	var tw := create_tween()
	tw.tween_property(transition_overlay, "modulate:a", 1.0, 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tw.finished
	# 全黑：推进游戏状态（HUD 天数随之刷新，但此刻被黑屏盖住）
	GameManager.start_new_day()
	RecipeManager.check_unlock(PlayerManager.cooking)
	_show_phase("idle")
	StoryManager.check_daily_event()
	# 黑屏停留 1 秒，让天数推进有实感（不显示「第 N 天」文字）
	await get_tree().create_timer(1.0).timeout
	# 转亮
	var tw2 := create_tween()
	tw2.tween_property(transition_overlay, "modulate:a", 0.0, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw2.finished
	transition_overlay.visible = false
	transition_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transitioning = false

# 提前打烊：玩家主动结束当天营业（P0）
# 标记已打烊后直接触发「转暗→开新天→转亮」过场，天数一步到位推进，无需再点一次「接待顾客」
func _on_close_shop_pressed() -> void:
	if GameManager.is_closed or _transitioning:
		return
	# 边界：若正在后台生成顾客，先标记"丢弃"，待其完成回调(_on_customer_generated)时静默取消，
	# 避免"已打烊开新天"后旧顾客突然登场（详见 _on_customer_generated）
	if _generating:
		_discard_next_customer = true
	GameManager.force_close()
	await _start_new_day_with_transition()

# 支线1·厨艺大赛：进入一轮"真实做菜"过场（START 钩子，β桥接的结果端走 on_npc_left）
# 构造临时 contest 顾客（评委理想口味=该轮预设），复用主循环 submit_dish 满意度数学
func _on_contest_cook_requested(round: int) -> void:
	var cust: Dictionary = StoryManager.make_contest_customer(round)
	CustomerManager.current = cust
	_contest_active = true
	_contest_round = round
	# 进入与评委的自由对话（玩家可试探口味）；对话中点「开始做菜」再进做菜面板
	# 先切到 dialogue 阶段，确保下面 customer_spawned 触发的 _update_ui 不会因仍处 story 阶段提前 return
	dialog_round_count = 0
	_show_phase("dialogue")
	EventBus.customer_spawned.emit(cust)
	_update_ui()
	await _greet_customer()

# 支线2·李师傅：OPEN 接受「做剁椒鱼头」后，将当前李师傅顾客切到鱼头做菜环节
# （OPEN 于李师傅对话期间触发，CustomerManager.current 即李师傅，无需重新生成）
func _on_lishifu_fishhead_cook_requested() -> void:
	if CustomerManager.current.is_empty():
		return
	var recipe: Dictionary = RecipeManager.get_recipe("剁椒鱼头")
	if recipe.is_empty():
		return
	CustomerManager.current["dish"] = "剁椒鱼头"
	CustomerManager.current["recipe"] = recipe
	_select_recipe(recipe)

# 顾客登场招呼语（NPC 用预设 greet，随机顾客用默认格式）
func _greet_customer() -> void:
	var c = CustomerManager.current
	if c.is_empty():
		return
	var greet: String = c.get("greet", "")
	if greet.is_empty():
		greet = "老板好！我要一份" + c["dish"] + "。"
	speaker_label.text = c["name"]
	await _typewriter(greet)

func _on_preset_pressed(question: String) -> void:
	_send_message(question)

func _on_send_pressed() -> void:
	var text = input_edit.text.strip_edges()
	if text.is_empty():
		return
	_send_message(text)
	input_edit.text = ""

func _send_message(text: String) -> void:
	if ai_thinking or is_typing:
		return
	var c = CustomerManager.current
	# 不能继续对话：顾客耐心耗尽 或 当日轮次耗尽 → 输出耐性耗尽语句，等玩家点击一次再进入做菜
	# 显式声明 bool：右侧 c["max_dialog_rounds"] 是 Dictionary 取值(Variant)，:= 无法推断类型
	var cannot_talk: bool = dialog_round_count >= int(c["max_dialog_rounds"]) or (GameManager.is_closed and not _contest_active)
	if cannot_talk:
		speaker_label.text = c["name"]
		await _typewriter(DialogueData.get_patience_line())
		_awaiting_patience_dismiss = true
		return
	if not _contest_active:   # 大赛对话不消耗经营轮次
		GameManager.consume_round()
	dialog_round_count += 1
	speaker_label.text = "林望"
	dialog_label.text = text
	_update_ui()
	ai_thinking = true
	# 注：自由对话阶段不再播放"思考中"衔接语（用户反馈太频繁）。
	# 保留玩家刚发送的话显示在框内，AI 回话由下方 _typewriter 自然覆盖即可。
	var ai_result = await ai_service.call_customer_ai(c, text, dialog_round_count)
	var reply = ai_result["text"]
	# API余额不足时弹窗提示（只提示一次）
	if ai_service.api_balance_zero and not _balance_warned:
		_balance_warned = true
		_show_balance_warning()
	# 李师傅支线开启过场（SEQ_LISHIFU_OPEN）可能在 call_customer_ai 期间被触发（phase 已切到 story），
	# 此时本句普通回复已被过场接管，不再打印，直接交还给过场播放
	if phase == "story":
		return
	speaker_label.text = c["name"]
	ai_thinking = false
	await _typewriter(reply)
	# 回复后再次检查：耐心耗尽或当日轮次耗尽 → 耐性语句，等玩家点击一次再进入做菜
	if dialog_round_count >= c["max_dialog_rounds"] or GameManager.is_closed:
		await get_tree().create_timer(0.5).timeout
		await _typewriter(DialogueData.get_patience_line())
		_awaiting_patience_dismiss = true
	_update_ui()

# 打字机效果
func _typewriter(text: String) -> void:
	is_typing = true
	_skip_typewriter = false
	dialog_label.text = ""
	for i in text.length():
		if _skip_typewriter:
			dialog_label.text = text
			break
		dialog_label.text += text[i]
		await get_tree().create_timer(0.03).timeout
	is_typing = false
	_skip_typewriter = false

# 在对话框显示一句衔接语（仅设置文字，不阻塞；speaker 由调用方按需设置）
# 用于候客/对话思考/评价等待时的体验衔接，避免界面在真 AI 调用期间"卡死无反馈"
func _show_loading_line(scene: String) -> void:
	dialog_label.text = LoadingLines.get_loading_line(scene)

# ============================================================
# 做菜逻辑
# ============================================================
func _on_cook_pressed() -> void:
	# 菜谱选择界面已移除：直接用当前顾客点的菜进入做菜（保留主动做菜能力）
	var cust := CustomerManager.current
	if cust.is_empty():
		return
	var recipe: Dictionary = cust.get("recipe", {})
	if recipe.is_empty():
		return
	_select_recipe(recipe)

# 选择菜品后进入做菜
func _select_recipe(recipe: Dictionary) -> void:
	# 注意：不要覆盖 current["dish"]（顾客点的菜），只记录玩家"选来做"的菜到 recipe
	# 这样 submit_dish 才能检测"点的菜 vs 做的菜"是否一致，上错菜则顾客生气不付款
	CustomerManager.current["recipe"] = recipe
	_show_phase("cooking")
	# 做菜面板顶部顾客框：所有顾客（含美食博主）做菜时均按普通顾客流程，不显示立绘/姓名/外貌框
	cook_cust_box.visible = false
	# 做菜面板顶部预览所选菜品图（菜谱数据里的 icon 字段，如 dishes/dish-mapo-tofu.png）
	var icon_name: String = recipe.get("icon", "")
	if not icon_name.is_empty():
		var icon_tex := _load_texture_cached(icon_name)
		if icon_tex:
			cook_dish_icon.texture = icon_tex
			cook_dish_icon.visible = true
		else:
			cook_dish_icon.visible = false
	else:
		cook_dish_icon.visible = false
	for dim in DIMENSIONS:
		var k = dim["key"]
		sliders[k]["slider"].value = recipe[k]
		sliders[k]["label"].text = dim["label"] + "：" + str(recipe[k])

func _on_slider_changed(value: float, _key: String, lbl: Label, dim_label: String) -> void:
	lbl.text = dim_label + "：" + str(int(value))

func _on_back_pressed() -> void:
	_show_phase("dialogue")

func _on_submit_pressed() -> void:
	submit_btn.disabled = true
	wok_label.text = "🍳 翻炒中..."
	audio_service.play_cooking_sequence()
	await get_tree().create_timer(1.5).timeout
	wok_label.text = "🍳"
	var actual = {}
	for dim in DIMENSIONS:
		actual[dim["key"]] = int(sliders[dim["key"]]["slider"].value)
	last_result = ai_service.submit_dish(actual)
	_show_phase("result")
	# 顾客/评委反应：基于满意度，在底部对话框打字输出
	speaker_label.text = CustomerManager.current["name"]
	# 【体验优化】做菜评价衔接语：AI 评价生成期间显示一句"品尝中"叙事衔接语，
	# 消除等待空白；评价回来后由下方 _typewriter 自然覆盖（替换原硬编码占位）。
	dialog_label.text = LoadingLines.get_loading_line("react")
	var reaction_text: String = ""
	if _contest_active:
		# 支线1：用脚本化 HOST 裁判词替代 AI 顾客口吻（按满意度分档，见 StoryManager）
		reaction_text = StoryManager.get_contest_judge_words(_contest_round, last_result["level"])
	else:
		var reaction = await ai_service.generate_reaction(CustomerManager.current, last_result)
		reaction_text = reaction["text"]
	await _typewriter(reaction_text)
	# 评价已显示，等待玩家点击一次：普通顾客→显示付款；比赛过场→直接结束
	_awaiting_reaction_dismiss = true
	submit_btn.disabled = false

# 显示付款 / 厨艺提升信息（顾客评价之后，玩家点击一次才触发）
func _show_payment() -> void:
	# C 事件博主做菜结算拦截：做菜完成后、玩家点一次反应后触发付款前，
	# 按做菜满意度档位施加名望并播放结果旁白，然后清场回 idle（钱老/李师傅等路径不受影响）
	if StoryManager.pending_foodie_mode != "":
		var lvl = last_result.get("level", "")
		StoryManager.resolve_foodie_cook(lvl)
		CustomerManager.clear_current()
		return
	# 上错菜：顾客很生气，没有付款（生气的评价已在对话框里由顾客说出）
	if last_result.get("level", "") == "angry":
		speaker_label.text = "提示"
		dialog_label.text = "顾客没有付钱，气呼呼地转身离开了。"
		_awaiting_result_dismiss = true
		return
	speaker_label.text = "提示"
	dialog_label.text = "顾客支付了 " + str(last_result["payment"]) + " 金"
	audio_service.play_coin()
	# 付款信息已显示，等待玩家点击鼠标回到常态界面（常驻"接待顾客"按钮）
	_awaiting_result_dismiss = true
	if last_result["level"] == "high":
		await get_tree().create_timer(0.3).timeout
		audio_service.play_success()

# 属性提升提示：把 stat_gained 信号转成对话框内部的增益提示行（支持快速连续多次提升，自动隐藏）
func _on_stat_gained(stat: String, amount: int) -> void:
	var icon = {"cooking": "🍳", "fame": "🌟", "social": "💬"}.get(stat, "✨")
	var name = {"cooking": "厨艺", "fame": "名望", "social": "社交"}.get(stat, stat)
	_gain_lines.append("%s %s +%d" % [icon, name, amount])
	_refresh_gain_label()
	_gain_timer.start()   # 重新计时不隐藏（多次提升连续累积）

func _refresh_gain_label() -> void:
	if _gain_lines.is_empty():
		gain_label.hide()
	else:
		gain_label.text = "\n".join(_gain_lines)
		gain_label.show()

func _on_gain_timer_timeout() -> void:
	_gain_lines.clear()
	gain_label.hide()

# 钞能力：点击切换二级菜单（买食材试菜/去外地采风/打广告/大型宣传）
func _on_money_pressed() -> void:
	money_panel.visible = not money_panel.visible

func _on_money_close() -> void:
	money_panel.visible = false

func _finish_customer() -> void:
	_awaiting_result_dismiss = false
	# 支线1·厨艺大赛：本轮做菜结束，清除比赛标记（结果已通过 on_npc_left 回收）
	_contest_active = false
	_contest_round = 0
	# 取出当前顾客信息与做菜结果，再清空；剧情NPC需记住立绘
	var c = CustomerManager.current
	var npc_id: String = ""
	if not c.is_empty():
		npc_id = c.get("npc_id", "")
		if c.has("portrait"):
			var tex := _load_texture_cached(c["portrait"]) as Texture2D
			if tex:
				story_customer_portrait = tex
	var result = last_result.duplicate(true)
	CustomerManager.clear_current()  # 触发 customer_left → _update_ui（剧情阶段会跳过立绘清空）
	last_result = {}
	dialog_round_count = 0
	if npc_id != "":
		# NPC 离开：交 StoryManager 判定，可能同步触发剧情序列（phase 会被设为 "story"）
		StoryManager.on_npc_left(npc_id, result)
		if phase != "story":
			_show_phase("idle")
	else:
		_show_phase("idle")

func _on_management_pressed(action: String) -> void:
	var success = false
	var msg = ""
	match action:
		"practice": success = PlayerManager.buy_cooking_practice(); msg = "厨艺+1" if success else "金钱不足"
		"trip": success = PlayerManager.buy_cooking_trip(); msg = "厨艺+5" if success else "金钱不足"
		"ad": success = PlayerManager.buy_ad(); msg = "名望+1" if success else "金钱不足或名望>10"
		"promotion": success = PlayerManager.buy_promotion(); msg = "名望+5" if success else "金钱不足"
	# 属性变化已通过 stats_changed 信号自动刷新顶栏；这里只显示操作结果反馈
	feedback_label.text = msg

# ============================================================
# API Key 设置
# ============================================================
var _api_key_dialog: ConfirmationDialog
var _api_key_input: LineEdit

func _on_set_api_key() -> void:
	if _api_key_dialog:
		return
	_api_key_dialog = ConfirmationDialog.new()
	_api_key_dialog.title = "设置 DeepSeek API Key"
	_api_key_dialog.ok_button_text = "保存"
	var vbox := VBoxContainer.new()
	var hint := Label.new()
	hint.text = "输入你的 DeepSeek API Key（sk-开头）：\n保存后AI对话将启用，留空则用Mock模式"
	vbox.add_child(hint)
	_api_key_input = LineEdit.new()
	_api_key_input.placeholder_text = "sk-..."
	_api_key_input.secret = true
	_api_key_input.custom_minimum_size = Vector2(360, 0)
	vbox.add_child(_api_key_input)
	_api_key_dialog.add_child(vbox)
	add_child(_api_key_dialog)
	_api_key_dialog.confirmed.connect(_on_api_key_confirmed)
	_api_key_dialog.canceled.connect(_on_api_key_closed)
	_api_key_dialog.popup_centered(Vector2i(440, 160))

func _on_api_key_confirmed() -> void:
	var key = _api_key_input.text.strip_edges()
	ai_service.save_api_key(key)
	_on_api_key_closed()
	if key != "":
		feedback_label.text = "✅ API Key 已保存，AI对话已启用"
	else:
		feedback_label.text = "⚠ API Key 已清除，使用Mock模式"

func _on_api_key_closed() -> void:
	if _api_key_dialog:
		_api_key_dialog.queue_free()
		_api_key_dialog = null

# API余额不足弹窗提示
func _show_balance_warning() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "提示"
	dialog.dialog_text = "DeepSeek API 余额不足，已自动切换到 Mock 模式。\n对话将由预设语句生成，体验略有降低但不影响游戏流程。\n\n请前往 platform.deepseek.com 充值后重启游戏。"
	dialog.ok_button_text = "知道了"
	add_child(dialog)
	dialog.confirmed.connect(func(): dialog.queue_free())
	dialog.popup_centered(Vector2i(440, 200))

# ============================================================
# 剧情序列播放（复用底部对话框+立绘，与接待顾客同款视觉）
# 节点类型：普通 {speaker,text} / 选项 {type:"choice",speaker,text,options:[{text,action}]}
# ============================================================
func _on_story_sequence_started(seq: Dictionary) -> void:
	story_sequence = seq.get("nodes", []) as Array
	story_index = 0
	# 记录 SEQ 级背景，供节点级 bg 覆盖回退（节点无 bg 字段时用 SEQ 背景）
	_story_seq_bg = seq.get("bg", StoryManager.BG_RESTAURANT) as String
	# 剧情背景：切到该序列指定的场景图（厨房/大堂/老楼/店内等）
	if background:
		background.texture = _load_texture_cached(_story_seq_bg)
		background.modulate = Color.WHITE   # 复位着色（避免上一段黑底遗留）
	# 剧情立绘：先清空为默认，后续每个节点按说话人动态切换（见 _show_story_node）
	customer_portrait.texture = null
	customer_portrait.modulate = Color(1, 1, 1, 1)  # 复位立绘透明度（避免上一段画外音遗留半透明）
	_show_phase("story")
	_show_story_node()

# 展示当前节点；越界则结束剧情（可能触发后续动作如生成NPC）
func _show_story_node() -> void:
	if story_index >= story_sequence.size():
		# 选项回复播完：触发其 action，不再走 on_story_sequence_ended（避免把原始剧情序列误判为结束）
		if _story_in_reply:
			_story_in_reply = false
			var act: String = _story_reply_action
			_story_reply_action = ""
			StoryManager.on_story_choice(act)
			return
		# 记录当前序列；on_story_sequence_ended 可能同步触发新剧情序列（如 act3a_to_act3b→ACT3B、
		# contest_r1_done→R2），此时不应回落 idle 把刚播的剧情盖掉
		var prev_seq = story_sequence
		StoryManager.on_story_sequence_ended()
		# 守卫：若 ended 处理器触发了新序列或非 story 动作（如大赛做菜进入 cooking），
		# 则尊重其状态变更、不再回落 idle；否则正常收尾回 idle/dialogue
		if story_sequence != prev_seq or phase != "story":
			return
		# 首个剧情(入场)结束时标记 intro_done，之后正式经营，状态HUD才显示
		if not intro_done:
			intro_done = true
		# on_story_sequence_ended 未触发新动作 → 回 idle（如 ACT0 结束、日常事件收尾）
		if phase != "dialogue":
			_show_phase("idle")
		return
	var node: Dictionary = story_sequence[story_index]
	# 节点级背景覆盖 SEQ 级背景：节点带 "bg" 字段优先；"black" = 纯黑底（静音）
	var node_bg: String = node.get("bg", _story_seq_bg)
	if node_bg == "black":
		background.texture = _black_texture
		background.modulate = Color.WHITE
		audio_service.stop_bgm()   # 显式静音（开场前3句不播放音乐）
	else:
		background.texture = _load_texture_cached(node_bg)
		background.modulate = Color.WHITE
	# 节点标记 "bgm": true → 开始循环播放泛用 BGM（仅触发一次，之后持续不停止）
	if node.get("bgm", false):
		audio_service.play_bgm("res://assets/audio/bgm_theme_universal.ogg")
	var sp: String = node.get("speaker", "")
	# 画外音标记（P2·MOM 回忆/内心声音）：offscreen=true 时立绘半透明、说话人加「（画外音）」后缀
	var offscreen: bool = node.get("offscreen", false)
	if offscreen and sp != "":
		speaker_label.text = sp + "（画外音）"
	else:
		speaker_label.text = sp
	# 立绘规则：玩家(林望)说话 或 旁白(空说话人) → 清空左侧立绘；其余按说话人切角色图
	if sp == "林望" or sp == "":
		customer_portrait.texture = null
		customer_portrait.modulate = Color(1, 1, 1, 1)  # 复位全不透明（避免上一段画外音遗留半透明）
	elif StoryManager.SPEAKER_PORTRAIT.has(sp):
		customer_portrait.texture = _load_texture_cached(StoryManager.SPEAKER_PORTRAIT[sp])
		if offscreen:
			customer_portrait.modulate = Color(1, 1, 1, 0.5)  # 画外音：立绘半透明，表示非面对面（不改描边/尺寸）
		else:
			customer_portrait.modulate = Color(1, 1, 1, 1)  # 正常对话复位全不透明
	# 先隐藏剧情控件，打字机显示文本
	story_continue_btn.visible = false
	story_options_container.visible = false
	await _typewriter(node.get("text", ""))
	# 根据节点类型决定显示"继续"还是"选项"
	var node_type: String = node.get("type", "")
	if node_type == "choice":
		# 选项节点：清空旧按钮，按 options 生成新按钮
		for child in story_options_container.get_children():
			child.queue_free()
		var opts: Array = node.get("options", [])
		for opt in opts:
			var btn := Button.new()
			btn.text = opt.get("text", "")
			# 选项 reply（选中后先播的响应节点）：绑定到 _on_story_choice 第二参数，由回复模式播放
			btn.pressed.connect(_on_story_choice.bind(opt.get("action", ""), opt.get("reply", [])))
			_style_button(btn, true)
			# 属性门禁（日常事件 §1.3）：未达标→禁用+灰显+小字提示，不隐藏
			var req: Dictionary = opt.get("req", {})
			if not req.is_empty():
				var cur: int = _get_player_attr(req["attr"])
				var need: int = int(req["min"])
				if cur < need:
					btn.disabled = true
					btn.modulate = Color(1, 1, 1, 0.5)
					btn.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6, 1))
					btn.text += "  〔需%s≥%d，当前%d〕" % [_attr_cn(req["attr"]), need, cur]
			story_options_container.add_child(btn)
		story_options_container.visible = true
	else:
		# 普通节点：仅首节点显示"继续"按钮；后续节点靠点击对话框推进，不再显示按钮
		if story_index == 0:
			story_continue_btn.text = "继续 ▶" if story_sequence.size() > 1 else "结束"
			story_continue_btn.visible = true
		else:
			story_continue_btn.visible = false

# 点击"继续/结束"：推进到下一节点
func _on_story_continue() -> void:
	story_index += 1
	_show_story_node()

# 点击剧情选项：交 StoryManager 处理分支（可能触发新序列）
# reply（可选）：该选项选中后先播放的响应节点列表 [{speaker,text}]，播完再触发 action
func _on_story_choice(action: String, reply: Array = []) -> void:
	if reply != null and reply.size() > 0:
		# 进入回复模式：用 reply 节点临时替换当前剧情序列，播完再由 _show_story_node 触发 action
		_story_in_reply = true
		_story_reply_action = action
		story_sequence = reply
		story_index = 0
		_show_story_node()
		return
	StoryManager.on_story_choice(action)

# 属性门禁：读取玩家对应属性当前值（social/cooking/fame/money）
func _get_player_attr(attr: String) -> int:
	match attr:
		"social": return PlayerManager.social
		"cooking": return PlayerManager.cooking
		"fame": return PlayerManager.fame
		"money": return PlayerManager.money
		_: return 0

# 属性门禁：属性中文名（用于按钮提示）
func _attr_cn(attr: String) -> String:
	match attr:
		"social": return "社交"
		"cooking": return "厨艺"
		"fame": return "名望"
		"money": return "金钱"
		_: return attr

# 点击对话框区域（剧情/对话共用）：
# · 打字机进行中 → 跳过，立即显示全文
# · 剧情普通节点且非首节点（"继续"按钮已隐藏）→ 点击推进到下一句
# · 选项节点 / 首节点（由按钮控制）/ 非剧情阶段 → 不做任何推进
func _on_dialog_panel_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if is_typing:
			_skip_typewriter = true
			return
		if phase == "story" and story_index > 0:
			var node: Dictionary = story_sequence[story_index]
			if node.get("type", "") != "choice":
				_on_story_continue()
		elif phase == "result" and _awaiting_reaction_dismiss:
			# 顾客评价已显示，点击一次后：普通顾客→显示付款；比赛过场→直接结束（不弹付款）
			_awaiting_reaction_dismiss = false
			if _contest_active:
				_finish_customer()
			else:
				_show_payment()
		elif phase == "result" and _awaiting_result_dismiss:
			# 顾客反应与付款已显示，点击鼠标直接回到常态界面（常驻"接待顾客"按钮）
			_finish_customer()
		elif phase == "dialogue" and _awaiting_patience_dismiss:
			# 顾客耐心/轮次耗尽，已显示耐性语句，点击一次后再进入做菜（给玩家反应时间）
			_awaiting_patience_dismiss = false
			_on_cook_pressed()
