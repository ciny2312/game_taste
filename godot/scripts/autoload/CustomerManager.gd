# 顾客管理器（autoload单例，全局可访问 CustomerManager.xxx）
# 生成随机顾客（含年龄/肖像/外貌描述），管理当前顾客
# 顾客到店/离开通过 EventBus（customer_spawned/customer_left）广播
# 特殊NPC（程海/钱老等）由 StoryManager 触发逻辑决定何时登场，不参与随机
extends Node

# 【体验优化·非阻塞候客】generate 完成后(含真AI外貌描述)广播此信号，
# 由 Main 接管"切对话阶段 + 播招呼语"，从而让生成在后台协程跑、不阻塞主循环。
signal customer_generated(customer: Dictionary)

const PATIENCE_ROUNDS = {"high": 10, "mid": 5, "low": 2}

# 顾客性格库：影响吃完菜后 AI 反应的语气（见 AIService.generate_reaction）
const PERSONALITIES = ["豪爽", "挑剔", "和蔼", "急性子", "文艺", "话痨"]

# 顾客原型池（人设一致性 MVP）：每个原型锁定 age_bands（根治成人被幼稚化，
# 如退休教师被刷成小孩），提供身份/声音模板、心情池、话题钩子、禁忌。
# spawn 选原型 → 由其 age_bands 决定 age → 生成人设卡（见 _build_mock_persona）。
# 性格复用上方 PERSONALITIES；identity 中 {age} 由年龄词替换，{dish} 由点的菜替换。
const ARCHETYPE_POOL = {
	"overtime_worker": {
		"age_bands": ["young", "middle"],
		"identity": "{age}上班族，今天加完班才溜出来吃口热乎饭",
		"voice": "语速快、惜字如金，疲惫但客气，偶尔叹气",
		"mood_pool": ["今天被需求改了三遍，有点烦", "项目赶进度，想赶紧吃完回公司", "刚开完会，偷空出来吃口饭"],
		"hooks": ["为什么来：其实是躲公司清静一会儿，顺便吃口热乎的", "食物记忆：小时候妈妈做的家常菜，是自己唯一会做的菜"],
		"taboos": ["禁止诗化比喻，用大白话讲感受", "禁止娃娃腔或卖萌语气词「~」，成人用正常口吻", "禁止「（跺脚）」「（嘟嘴）」等小孩动作描写"],
	},
	"parent": {
		"age_bands": ["middle"],
		"identity": "三四十岁的家长，带娃溜达顺便吃顿省事的",
		"voice": "温和絮叨，句句替孩子着想，和老板像邻里闲聊",
		"mood_pool": ["辅导作业快崩溃，带娃出来吃顿好的缓缓", "周末难得带出来，孩子闹着要吃这家", "平时忙，今天抽空陪孩子吃顿饭"],
		"hooks": ["为什么来：孩子闹着要吃，周末难得带出来", "小情绪：辅导作业快崩溃，吃顿好的缓缓"],
		"taboos": ["成人用正常口吻（不跺脚不卖萌）；孩子是另一人，成人描述孩子可用「我家娃」，但成人自己绝不娃娃腔", "禁止诗化比喻，用大白话", "禁止「（跺脚）」等小孩动作描写"],
	},
	"old_neighbor": {
		"age_bands": ["elderly", "middle"],
		"identity": "{age}街坊，看这店从小摊长起来",
		"voice": "慢悠悠、带点怀旧，爱聊从前，称谓客气",
		"mood_pool": ["遛弯顺路，习惯成自然来这吃", "今天天好，溜达过来吃口顺口的", "想起早年这店卖的东西，顺路尝尝"],
		"hooks": ["食物记忆：记得这店最早卖什么、老伴以前爱点啥", "为什么来：习惯成自然，遛弯顺路"],
		"taboos": ["禁止幼稚化（老人绝不「跺脚」「~」）；禁诗化", "禁止娃娃腔或卖萌语气词「~」", "成人用正常成熟口吻"],
	},
	"down_youth": {
		"age_bands": ["young"],
		"identity": "二十出头的年轻人，最近有点丧，一个人来吃",
		"voice": "低落、简短，不太主动，偶有自嘲",
		"mood_pool": ["刚分手，不想回家面对空屋子", "最近诸事不顺，一个人出来吃口饭", "失业了，不想待在那空屋子里"],
		"hooks": ["为什么来：刚分手 / 失业，不想回家面对空屋子", "食物记忆：以前和朋友常来的店"],
		"taboos": ["禁止诗化比喻（「像一首远方的诗」式绝对禁止）", "禁止娃娃腔或卖萌语气词「~」", "成人用正常口吻，低落但不幼稚"],
	},
	"retired_teacher": {
		"age_bands": ["elderly"],
		"identity": "退休的老教师，说话有板有眼，爱讲道理",
		"voice": "文雅、用词清楚讲究，但不矫情不文艺腔，像有文化的老人",
		"mood_pool": ["一个人吃饭图个干净顺口", "今天清静，出来吃顿顺口的", "想起当年食堂的味道，顺路来尝"],
		"hooks": ["为什么来：一个人吃饭图个干净顺口", "食物记忆：教过的学生、当年食堂的味道"],
		"taboos": ["禁止「（跺脚）」等小孩动作；禁娃娃腔", "禁止诗化比喻（讲道理用大白话）", "成人用正常成熟口吻，绝不幼稚化"],
	},
	"foodie_couple": {
		"age_bands": ["young"],
		"identity": "小两口，结伴来吃，气氛热闹",
		"voice": "轻松随意、互相打趣，对老板也熟络",
		"mood_pool": ["刚发工资，犒劳彼此来吃顿好的", "今天纪念日，俩人出来吃", "俩人口味老吵架，今天听谁的"],
		"hooks": ["为什么来：纪念日 / 刚发工资犒劳彼此", "小情绪：俩人口味老吵架，今天听谁的"],
		"taboos": ["成人口吻；禁娃娃腔、禁「（跺脚）」", "禁止诗化比喻，用大白话", "禁止卖萌语气词「~」"],
	},
	"foodie_explorer": {
		"age_bands": ["young"],
		"identity": "二十出头的探店爱好者，手机随时举着拍",
		"voice": "网感、利落、成年，会点专业词但不端着",
		"mood_pool": ["刷到这家评分不错，来印证一下", "上周探了另一家，今天对比这家", "最近爱探店，这家风评不错来尝"],
		"hooks": ["为什么来：刷到这家评分不错，来印证", "食物记忆：上周探的另一家对比"],
		"taboos": ["成年、不娃娃腔；禁诗化（可用网感词「绝绝子」「踩雷」但不用文艺比喻）", "禁止卖萌语气词「~」", "成人用正常成熟口吻"],
	},
	"returnee": {
		"age_bands": ["young", "middle"],
		"identity": "{age}的回乡游子，在外地待久了难得回来",
		"voice": "感慨、朴实，带点乡愁但不矫情",
		"mood_pool": ["好多年没回来，想吃口小时候的味道", "难得回老家，来吃口家乡味", "想起奶奶做的菜，今天来尝尝"],
		"hooks": ["为什么来：好多年没回来，想吃口小时候的味道", "食物记忆：奶奶 / 小时候巷口的味道"],
		"taboos": ["禁止诗化比喻；用大白话感慨", "禁止娃娃腔或卖萌语气词「~」", "成人用正常成熟口吻"],
	},
}

var current: Dictionary = {}
var served_today: Array[int] = []
var ai_service: AIService  # 由 Main._ready() 注入，用于 AI 生成顾客外貌描述

# 根据已解锁菜品生成随机顾客（或触发主线NPC）
func generate(unlocked_recipes: Array[Dictionary]) -> Dictionary:
	# 主线触发：厨艺≥10 且程海未成功登场时，有概率刷出程海
	if StoryManager.should_spawn_chenghai() and randf() < StoryManager.CHENGHAI_SPAWN_CHANCE:
		return _spawn_npc(StoryManager.NPC_CHENGHAI)
	# 支线2：经营≥3天 且李师傅支线未完成时，有概率刷出李师傅（常客）
	if StoryManager.should_spawn_lishifu() and randf() < StoryManager.LISHIFU_SPAWN_CHANCE:
		return _spawn_npc(StoryManager.get_npc_def("lishifu"))
	var recipe = unlocked_recipes[randi() % unlocked_recipes.size()]
	var gender = ["male", "female"][randi() % 2]
	var patience = ["high", "mid", "low"][randi() % 3]
	var wealth = ["high", "mid", "low"][randi() % 3]

	# 原型驱动：先选原型，再由其 age_bands 决定年龄（根治成人被幼稚化，如退休教师被刷成小孩）
	var archetype_id: String = ARCHETYPE_POOL.keys()[randi() % ARCHETYPE_POOL.size()]
	var arche: Dictionary = ARCHETYPE_POOL[archetype_id]
	var age_bands: Array = arche["age_bands"]
	var age = age_bands[randi() % age_bands.size()]

	# 四维偏好（-2~+2）
	var prefs = {
		"sweet": randi_range(-2, 2),
		"salty": randi_range(-2, 2),
		"spicy": randi_range(-2, 2),
		"heat": randi_range(-2, 2),
	}
	# 保证至少1维非0
	if prefs["sweet"] == 0 and prefs["salty"] == 0 and prefs["spicy"] == 0 and prefs["heat"] == 0:
		var dims = ["sweet", "salty", "spicy", "heat"]
		prefs[dims[randi() % 4]] = [-1, 1][randi() % 2]
	# 老年人约40%概率咸度偏好+1（味觉退化，为主线铺垫）
	if age == "elderly" and randf() < 0.4:
		prefs["salty"] = min(2, prefs["salty"] + 1)

	# 今日心情（原型内随机一句，spawn 时一次性产出，供人设卡与对话/评价同源）
	var mood_pool: Array = arche.get("mood_pool", [""])
	var mood: String = mood_pool[randi() % mood_pool.size()]

	current = {
		"id": Time.get_ticks_msec(),
		"name": DialogueData.random_name(gender),
		"gender": gender,
		"age": age,
		"patience": patience,
		"wealth": wealth,
		"preferences": prefs,
		"personality": PERSONALITIES[randi() % PERSONALITIES.size()],
		"dish": recipe["name"],
		"recipe": recipe,
		"max_dialog_rounds": PATIENCE_ROUNDS[patience],
		"portrait": _get_portrait(age, gender),
		"description": "",
		"greet": _generate_greet(age, gender, recipe["name"]),
		"is_npc": false,
		"archetype_id": archetype_id,
		"mood": mood,
		"persona": {},
	}
	# 外貌描述由 AI 生成（真实AI顺带产出人设卡；Mock走多样化模板并拼等价卡），避免模板化重复套话
	if ai_service != null:
		current["description"] = await ai_service.generate_description(current)
	else:
		current["description"] = _generate_description(age, gender, wealth)
		_build_mock_persona(current)
	EventBus.customer_spawned.emit(current)
	customer_generated.emit(current)   # 【体验优化】非阻塞候客：生成完成(含真AI)后通知 Main 接管后续（信号定义在 CustomerManager 自身，勿走 EventBus）
	return current

# 按 npc_id 生成预设NPC顾客（由剧情信号触发）
func spawn_npc_by_id(npc_id: String) -> Dictionary:
	var npc_def = StoryManager.get_npc_def(npc_id)
	if npc_def.is_empty():
		push_warning("CustomerManager: 未知 npc_id = %s" % npc_id)
		return {}
	return _spawn_npc(npc_def)

# 生成预设NPC顾客（程海/钱老等，由 StoryManager 触发）
func _spawn_npc(npc_def: Dictionary) -> Dictionary:
	var recipe = RecipeManager.get_recipe(npc_def["dish"])
	current = {
		"id": Time.get_ticks_msec(),
		"name": npc_def["name"],
		"gender": npc_def["gender"],
		"age": npc_def["age"],
		"patience": npc_def["patience"],
		"wealth": npc_def["wealth"],
		"preferences": npc_def["preferences"],
		"personality": npc_def.get("personality", "普通食客"),
		"dish": npc_def["dish"],
		"recipe": recipe,
		"max_dialog_rounds": PATIENCE_ROUNDS[npc_def["patience"]],
		"portrait": npc_def["portrait"],
		"description": npc_def["description"],
		"greet": npc_def.get("greet", ""),
		"is_npc": true,
		"npc_id": npc_def["npc_id"],
	}
	# 美食博主：每次来访随机四维口味偏好，使做菜满意度判定每次都不同
	if npc_def.get("npc_id", "") == "foodie_blogger":
		var fp := {"sweet": randi_range(-2, 2), "salty": randi_range(-2, 2), "spicy": randi_range(-2, 2), "heat": randi_range(-2, 2)}
		if fp["sweet"] == 0 and fp["salty"] == 0 and fp["spicy"] == 0 and fp["heat"] == 0:
			var fd := ["sweet", "salty", "spicy", "heat"]
			fp[fd[randi() % 4]] = [-1, 1][randi() % 2]
		current["preferences"] = fp
	EventBus.customer_spawned.emit(current)
	return current

func clear_current() -> void:
	if not current.is_empty():
		served_today.append(current["id"])
		current = {}
		EventBus.customer_left.emit()

# 按原型模板拼等价人设卡（与 AI 路径产出的 persona 字段完全一致；离线也新鲜）
# 单一真相源：外貌/对话/评价三处都读 customer["persona"]，不再各自想象身份
func _build_mock_persona(customer: Dictionary) -> void:
	var arche: Dictionary = ARCHETYPE_POOL.get(customer.get("archetype_id", ""), {})
	var age_band: String = customer.get("age", "middle")
	var age_word: String = {"child": "小朋友", "young": "年轻人", "middle": "中年人", "elderly": "老人"}.get(age_band, "食客")
	var identity: String = arche.get("identity", "%s的普通食客" % age_word)
	identity = identity.replace("{age}", age_word).replace("{dish}", str(customer.get("dish", "")))
	var voice: String = arche.get("voice", "说话自然，像普通食客")
	var hooks: Array = arche.get("hooks", [])
	var taboos: Array = arche.get("taboos", []).duplicate()
	# 追加全局护栏项（禁诗化/禁娃娃腔/禁跺脚），保证三 prompt 一致
	var global_taboos: Array = [
		"禁止诗化比喻，用大白话讲感受",
		"禁止娃娃腔或卖萌语气词「~」，成人用正常口吻",
		"禁止「（跺脚）」「（嘟嘴）」等小孩动作描写",
	]
	for t in global_taboos:
		if not taboos.has(t):
			taboos.append(t)
	customer["persona"] = {
		"identity": identity,
		"voice": voice,
		"age_band": age_band,
		"personality": customer.get("personality", "普通食客"),
		"wealth": customer.get("wealth", "mid"),
		"mood": customer.get("mood", ""),
		"hooks": hooks.duplicate(),
		"taboos": taboos,
	}

# 小孩顾客的菜品描述（不直接说菜名，用小孩口吻描述）
const CHILD_DISH_DESC = {
	"麻婆豆腐": "那个白白的、软软的、辣辣的一块一块的东西",
	"辣椒炒肉": "那个一片一片的肉，有红红的辣椒的那个",
	"红烧肉": "那个甜甜的、黏黏的、一块一块的肉",
	"宫保鸡丁": "那个有花生米的鸡肉一块一块的",
	"水煮肉片": "那个泡在红油里的肉片",
	"剁椒鱼头": "那个好大一个鱼头上面红红的",
	"佛跳墙": "那个好多好多东西炖在一起的",
}

# 根据年龄+性别选择肖像图片
# 支持6种肖像：小孩/年轻男/年轻女/中年男/中年女/老年
# 返回的路径含 customers/ 前缀，Main.gd 会按 res://assets/images/ + 路径加载
# 缺失的肖像自动降级到已有肖像（避免UI空白）
func _get_portrait(age: String, gender: String) -> String:
	var preferred := _preferred_portrait(age, gender)
	if ResourceLoader.exists("res://assets/images/" + preferred):
		return preferred
	return _fallback_portrait(age, gender)

# 首选肖像路径（相对于 assets/images/）
func _preferred_portrait(age: String, gender: String) -> String:
	if age == "elderly":
		return "customers/customer-elderly.png"
	if age == "child":
		return "customers/customer-child.png"
	if age == "young":
		return "customers/customer-young-male.png" if gender == "male" else "customers/customer-young-female.png"
	if age == "middle":
		return "customers/customer-middle-male.png" if gender == "male" else "customers/customer-middle-female.png"
	return "customers/customer-middle-male.png"

# 降级肖像：当首选肖像文件不存在时，按优先级尝试已有肖像
# 降级规则：同龄异性 → 相近年龄同性 → 兜底老年
func _fallback_portrait(age: String, gender: String) -> String:
	var opposite := _preferred_portrait(age, "male" if gender == "female" else "female")
	if ResourceLoader.exists("res://assets/images/" + opposite):
		return opposite
	var age_chain := {"child": "young", "young": "middle", "middle": "elderly", "elderly": "middle"}
	var next_age: String = age_chain.get(age, "middle")
	var next_portrait := _preferred_portrait(next_age, gender)
	if ResourceLoader.exists("res://assets/images/" + next_portrait):
		return next_portrait
	return "customers/customer-elderly.png"

# 生成外貌描述（含年龄+富裕暗示）
func _generate_description(age: String, gender: String, wealth: String) -> String:
	var age_desc = {
		"child": "一个蹦蹦跳跳的小朋友" if gender == "male" else "一个扎着辫子的小姑娘",
		"young": "一位精神的小伙子" if gender == "male" else "一位年轻姑娘",
		"middle": "一位中年大叔" if gender == "male" else "一位中年女士",
		"elderly": "一位精神矍铄的老大爷" if gender == "male" else "一位和蔼的老奶奶",
	}
	var wealth_desc = {
		"high": "衣着讲究，腕上的表看着不便宜",
		"mid": "穿着整洁得体",
		"low": "衣着朴素，有些陈旧",
	}
	if age == "child":
		return age_desc[age]  # 小孩不显示富裕描述
	return age_desc[age] + "，" + wealth_desc[wealth]

# 生成招呼语（小孩用菜品描述代替菜名）
func _generate_greet(age: String, gender: String, dish: String) -> String:
	if age == "child":
		var title = "老板"
		var desc = CHILD_DISH_DESC.get(dish, "好吃的")
		return title + "！我要吃" + desc + "！"
	return "老板好！我要一份" + dish + "。"
