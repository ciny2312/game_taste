# AI对话服务 + 做菜判定
# 支持真实AI(DeepSeek API)和Mock模式，API失败自动降级到Mock
class_name AIService
extends Node

const WEALTH_EXTRA = {"high": 500, "mid": 100, "low": 0}
const API_URL = "https://api.deepseek.com/v1/chat/completions"
const API_MODEL = "deepseek-chat"
const TIMEOUT_SEC = 5.0

# API配置（存本地 user://config.cfg）
# 默认API Key（用户已提供，无需手动输入；余额为零时自动降级Mock）
const DEFAULT_API_KEY = "sk-bff92c04dc99460c867d1d9a63be4e7a"
var api_key: String = ""
var use_real_ai: bool = false
var api_balance_zero: bool = false  # API余额不足标志，为true时直接用Mock

# 钱老专用台词（主线：拒绝透露口味，强调"正宗味道"，按对话轮次递进回绝）
const QIANLAO_LINES = [
	"按谱来，别问东问西。",
	"你只管照着菜谱做，旁的少打听。",
	"谱上怎么写，就怎么做。问那么多做什么？",
	"庆和楼的红烧肉自有定式，祖宗之法不可变。",
	"我想要的，是这道菜本该有的味道，不是你瞎琢磨的味。",
]
# 钱老按维度递进拒绝（探甜/咸/辣/火候 → 各维度"谱上定数、祖宗之法不可变"式回绝；生气但不降耐心）
const QIANLAO_DIM_REFUSAL = {
	"sweet": [
		"谱上甜几分有定数，多一分少一分都不是那个味。",
		"甜淡是祖宗定下的，我尝着对就行，你不必操心。",
	],
	"salty": [
		"咸淡是祖宗定下的，动不得。",
		"盐多盐少，谱上写得明明白白，添减都是乱来。",
	],
	"spicy": [
		"红烧肉的辣本就是点到为止，多一分都违了古法。",
		"辣味压了肉香，你当这是川菜铺子？",
	],
	"heat": [
		"火候差半秒，味道就差一截，这容不得商量。",
		"火候是命，差一息都不是那口，没得谈。",
	],
}
# 李师傅专用台词（支线2：暗示味觉退化 + 女儿/早年经商心结）
const LISHIFU_LINES = [
	# 味觉退化暗示（保留）
	"最近总觉得菜没味道，是不是盐放少了？",
	"人老了，舌头不灵光了，总觉得淡。",
	"我年轻时做菜，那味道才叫够劲。",
	"咸淡方面嘛……你看着来吧，我现在也尝不准了。",
	"是不是你盐放少了？我总觉得不够味儿。",
	# 心结：女儿 / 早年在外经商（全角引号，防 GDScript 引号陷阱；与 LISHIFU_XINJIE_LINES 共用判定）
	"「我家闺女……唉，早不认我这个爹喽。早年我忙着在外头做生意，把她的童年给忙没了。」",
	"「我那丫头小时候最爱吃她妈做的剁椒鱼头，如今怕是连味儿都忘了。」",
	"「人老了就爱回想——当年要不是总说『忙完这阵』，也不至于……罢了，不提了。」",
]
# 心结台词子集（命中即累计李师傅支线线索，供 StoryManager.on_lishifu_clue 判定）
const LISHIFU_XINJIE_LINES = [
	"「我家闺女……唉，早不认我这个爹喽。早年我忙着在外头做生意，把她的童年给忙没了。」",
	"「我那丫头小时候最爱吃她妈做的剁椒鱼头，如今怕是连味儿都忘了。」",
	"「人老了就爱回想——当年要不是总说『忙完这阵』，也不至于……罢了，不提了。」",
]

func _ready() -> void:
	_load_config()

# === 配置管理 ===
func _load_config() -> void:
	var config = ConfigFile.new()
	var err = config.load("user://config.cfg")
	if err == OK:
		api_key = config.get_value("ai", "api_key", "")
	# 如果本地没有配置key，使用默认key（无需手动输入）
	if api_key == "":
		api_key = DEFAULT_API_KEY
	use_real_ai = api_key != ""

func save_api_key(key: String) -> void:
	api_key = key.strip_edges()
	use_real_ai = api_key != ""
	var config = ConfigFile.new()
	config.set_value("ai", "api_key", api_key)
	config.save("user://config.cfg")

# === 统一对话接口 ===
# 返回 {text: String, source: "ai"|"mock"}
func call_customer_ai(customer: Dictionary, user_message: String, dialog_round: int) -> Dictionary:
	var text: String
	var source: String
	# 余额不足或无key，直接Mock
	if api_balance_zero or not use_real_ai:
		await get_tree().create_timer(0.4 + randf() * 0.4).timeout
		text = mock_customer_reply(customer, user_message, dialog_round)
		source = "mock"
	else:
		var reply = await _call_deepseek(customer, user_message, dialog_round)
		if reply != "":
			text = reply
			source = "ai"
		else:
			# AI失败，降级到Mock
			text = mock_customer_reply(customer, user_message)
			source = "mock"
	# 李师傅心结累积：对话回复含「女儿 / 心结 / 早年」信号 → 累计支线线索
	# 阈值（默认 3，[PLACEHOLDER]）与一次性守卫均在 StoryManager.on_lishifu_clue 内判定
	if customer.get("npc_id", "") == "lishifu":
		if text.contains("女儿") or text.contains("心结") or text.contains("早年"):
			StoryManager.on_lishifu_clue()
	return {"text": text, "source": source}

# === DeepSeek API调用（通用：传入 system/user 直接请求，返回正文或空串） ===
func _request_llm(system_prompt: String, user_message: String, max_tokens: int = 200, temperature: float = 0.8) -> String:
	var http = HTTPRequest.new()
	http.timeout = TIMEOUT_SEC
	add_child(http)

	var body = {
		"model": API_MODEL,
		"messages": [
			{"role": "system", "content": system_prompt},
			{"role": "user", "content": user_message},
		],
		"max_tokens": max_tokens,
		"temperature": temperature,
		"stream": false,
	}
	var headers = ["Content-Type: application/json", "Authorization: Bearer " + api_key]

	var err = http.request(API_URL, headers, HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		http.queue_free()
		return ""

	var result = await http.request_completed
	http.queue_free()

	# result = [result_code, response_code, headers, body]
	if result[0] != HTTPRequest.RESULT_SUCCESS:
		return ""
	if result[1] == 402:
		# 余额不足，设置标志，后续自动用Mock
		api_balance_zero = true
		return ""
	if result[1] != 200:
		return ""

	var response_text = result[3].get_string_from_utf8()
	var json = JSON.parse_string(response_text)
	if json and json.has("choices") and json["choices"].size() > 0:
		var content = json["choices"][0]["message"]["content"]
		return content.strip_edges()
	return ""

# 对话阶段的 DeepSeek 调用（复用通用请求）
func _call_deepseek(customer: Dictionary, user_message: String, dialog_round: int) -> String:
	var system_prompt = _build_system_prompt(customer, dialog_round)
	return await _request_llm(system_prompt, user_message)

# === 吃完菜后的反应生成（基于性格 + 满意度） ===
# 返回 {text: String, source: "ai"|"mock"}
func generate_reaction(customer: Dictionary, result: Dictionary) -> Dictionary:
	var level: String = result["level"] as String
	# 余额不足或无key，直接用Mock
	if api_balance_zero or not use_real_ai:
		await get_tree().create_timer(0.3 + randf() * 0.3).timeout
		return {"text": mock_reaction(customer, level), "source": "mock"}
	var reply = await _call_deepseek_reaction(customer, level, result)
	if reply != "":
		return {"text": reply, "source": "ai"}
	return {"text": mock_reaction(customer, level), "source": "mock"}

# 反应阶段 DeepSeek 调用：按性格+满意度塑造口吻
func _call_deepseek_reaction(customer: Dictionary, level: String, result: Dictionary) -> String:
	var system_prompt = _build_reaction_prompt(customer, level, result)
	var user_msg: String
	if level == "angry":
		# 上错菜：把"点单 vs 所做"都告诉 AI，让反应聚焦在"拒绝付款"
		var cooked_name: String = (customer["recipe"] as Dictionary).get("name", "") as String
		user_msg = "（你点的是「" + customer["dish"] + "」，厨师却端上了「" + cooked_name + "」，你非常生气，拒绝付款，对厨师说两句）"
	else:
		user_msg = "（你刚吃完这道" + customer["dish"] + "，请对老板林望说两句你的真实感受）"
	return await _request_llm(system_prompt, user_msg)

# 反应阶段 System Prompt：读人设卡，voice 与外貌/对话一致，禁诗化比喻，要求 1-2 句口语化评价
func _build_reaction_prompt(customer: Dictionary, level: String, result: Dictionary) -> String:
	var gender_text = "男" if customer["gender"] == "male" else "女"
	var age_band_r: String = _persona_field(customer, "age_band", customer.get("age", "middle"))
	var age_word = _age_word(age_band_r)
	var level_text = {"high": "非常满意", "mid": "还算满意", "low": "不太满意", "angry": "非常生气（上错了菜，拒绝付款）"}[level]
	var is_special = customer.get("npc_id", "") != "" or customer.get("is_judge", false)

	var prompt: String
	if is_special:
		prompt = "你是一位刚刚在「庆和楼」吃完菜的食客，正对厨师（老板林望）评价这道菜。\n\n"
		prompt += "## 你的设定\n"
		prompt += "- 姓名：" + customer.get("name", "") + "\n"
		prompt += "- 年龄身份：" + age_word + "\n"
		prompt += "- 性别：" + gender_text + "\n"
		prompt += "- 性格：" + customer.get("personality", "普通食客") + "\n"
		prompt += "- 点的菜：" + customer.get("dish", "") + "\n"
		prompt += "- 对这道菜的满意度：" + level_text + "\n\n"
	else:
		prompt = "你是一位刚在「庆和楼」吃完菜的食客，正对厨师（老板林望）评价这道菜。你必须用下面人设卡的口吻说话，与之前的外貌描写、对话口吻一致。\n\n"
		prompt += "## 你的人设卡\n"
		prompt += "- 姓名：" + customer.get("name", "") + "\n"
		prompt += "- 身份：" + _persona_field(customer, "identity", "一位普通食客") + "\n"
		prompt += "- 声音设定：" + _persona_field(customer, "voice", "说话自然，像普通食客") + "\n"
		prompt += "- 年龄段：" + age_band_r + "（" + age_word + "）\n"
		prompt += "- 性格：" + _persona_field(customer, "personality", customer.get("personality", "普通食客")) + "\n"
		prompt += "- 点的菜：" + customer.get("dish", "") + "\n"
		prompt += "- 满意度：" + level_text + "\n\n"

	prompt += "## 要求\n"
	prompt += "1. 用1-2句话，以你这个顾客的口吻，说出吃完这道菜的真实反应\n"
	prompt += "2. 反应必须符合你的性格（" + customer.get("personality", "普通食客") + "），并体现出当前的满意度\n"
	prompt += "3. 可以提到菜的味道、口感，但不要说出具体数字或评分\n"
	prompt += "4. 自然口语化，像一个真实食客在评价\n"
	prompt += "5. 不要透露你是AI或语言模型\n"
	prompt += "6. 称呼厨师时统一叫『老板』（也可叫『小林』），绝对不要叫『老林』『叔叔』『阿姨』或类似长辈/亲戚称谓\n"

	# 成人护栏（仅随机顾客追加硬规则；特殊 NPC 维持强制人设不变）
	if not is_special:
		prompt += _adult_guard_block()

	# 小孩分支（仅当 age_band == child 启用）
	if age_band_r == "child":
		prompt += "\n## 仅小孩分支（仅当 age_band == child 启用）\n"
		prompt += "- 童言童语、天马行空含糊（「像云朵在嘴里放烟花」），简短天真 1-2 句。\n"
		prompt += "- 上错菜时小朋友式跺脚嘟嘴，绝不冷冰冰发作。\n"

	# 美食探店博主（foodie_blogger）强制人设：在 return 前追加，覆盖默认成年食客语气
	if customer.get("npc_id", "") == "foodie_blogger":
		prompt += "\n## 你是美食探店博主（强制人设，必须严格遵守）\n"
		prompt += "- 你是一位二十出头的美食探店博主，懂吃会评，说话带网红腔和网感，但你是成年人，语气成熟利落，绝不像小朋友那样奶声奶气或天马行空\n"
		prompt += "- 以博主视角评价这道菜：会自然地用『出片』『踩雷』『绝绝子』『种草』这类网感词，也会点出味道/火候/摆盘上的专业看法\n"
		prompt += "- 合你口味就真心夸（考虑发帖推荐），不合就直说哪里差点意思，但保持博主的专业和体面\n"
		prompt += "- 称呼老板为『老板』或『林老板』\n"
	# 钱老（主线 NPC · 强制人设）：按维度递进拒绝透露口味，逼玩家靠环境/程海线索推断
	if customer.get("npc_id", "") == "qianlao":
		prompt += "\n## 你是钱老（强制人设，必须严格遵守）\n"
		prompt += "- 你是庆和楼当代主厨，年事已高，味觉退化但自己浑然不知，只觉得'按谱来'才是正理。\n"
		prompt += "- 你严守祖宗菜谱，拒绝透露任何具体的口味偏好数值；无论厨师问甜、咸、辣、火候哪一维度，你都用'谱上定数、祖宗之法不可变'为由婉拒，语气生硬但不暴怒。\n"
		prompt += "- 被追问时，可随对话轮次递进地强调规矩（越问越坚持'按谱来'），但始终不降耐心、不直接说出你的理想口味。\n"
		prompt += "- 称呼厨师为『老板』；绝对不要叫『老林』『叔叔』『阿姨』或类似长辈/亲戚称谓。\n"

	# 厨艺大赛评委（强制人设；实际赛后点评走固定 HOST 词，此处仅为兜底/一致性）
	if customer.get("is_judge", false):
		prompt += "\n## 你是厨艺大赛的评委（强制人设，必须严格遵守）\n"
		prompt += "- 你是一位经验老到的美食评委，对火候、调味、摆盘都有专业眼光。\n"
		prompt += "- 以评委口吻，专业、从容地点评这道菜，体现当前的满意度。\n"
		prompt += "- 称呼厨师为『老板』或『林老板』；绝对不要叫『老林』『叔叔』『阿姨』或类似长辈/亲戚称谓。\n"
	return prompt

# Mock：吃完菜反应（按满意度分档，再用性格调味）
const REACTION_TABLE = {
	"high": [
		"太好吃了！这味道绝了，老板你手艺真行！",
		"哇，这个味道正合我胃口，下次还来！",
		"嗯~入口惊艳，这才是地道的味儿！",
	],
	"mid": [
		"嗯，还行吧，味道算中规中矩。",
		"凑合，能吃，就是差点意思。",
		"马马虎虎，给个及格分吧。",
	],
	"low": [
		"这……味道有点不对劲啊。",
		"哎，不是我想要的那个味儿。",
		"勉强咽下去了，下次得改进啊。",
	],
	# 上错菜：顾客非常生气，拒绝付款（ordered=点的菜, cooked=做的菜）
	"angry": [
		"我点的是「%s」，你却给我上「%s」？这不对，我不付钱！",
		"我要的是%s，这盘明明是%s，完全两样！这顿我不买单！",
		"搞错了吧？我要%s，不是这个%s，这顿我不付！",
	],
}

# 小孩吃完菜反应（天马行空、含糊的童言童语，与成年顾客明显区分）
const CHILD_REACTION_TABLE = {
	"high": [
		"哇！像云朵在嘴里放烟花一样好吃！老板你好厉害！",
		"甜甜的香香的，像吃了棉花糖云朵！我还要！",
		"好吃好吃！小火龙都没有这个香！",
	],
	"mid": [
		"嗯……有点像云朵，就是有点怪怪的？",
		"好吃是好吃，可是有点像在吃月亮，好奇怪！",
		"还行吧，不过我更想吃棉花糖！",
	],
	"low": [
		"呜……这个味道像被海水淹了的玩具！",
		"不好吃，像怪兽的鞋子！我不想吃了。",
		"唔，这个味道好奇怪，像泥巴！",
	],
	# 小孩上错菜：小朋友式地跺脚嘟嘴，绝不带大人腔（cooked=桌上那盘, ordered=想要的那道）
	"angry": [
		"不对不对！我要吃的不是这个%s呀！",
		"呜……这个%s不是我要的，我要的是%s！",
		"咦？这个是%s，我要的是%s啦，不对不对！",
		"才不要这个%s呢，我要的是%s！哼！",
	],
}

func mock_reaction(customer: Dictionary, level: String) -> String:
	# 上错菜：顾客非常生气，拒绝付款（优先于任何个性化台词，普通/NPC/小孩一律适用）
	var recipe: Dictionary = customer.get("recipe", {}) as Dictionary
	var ordered: String = customer.get("dish", "") as String
	var cooked: String = recipe.get("name", ordered) as String
	if cooked != ordered:
		if customer.get("age", "") == "child":
			var clines := CHILD_REACTION_TABLE["angry"] as Array
			return (clines[randi() % clines.size()] as String) % [cooked, ordered]
		var lines := REACTION_TABLE["angry"] as Array
		return (lines[randi() % lines.size()] as String) % [ordered, cooked]
	# 主线NPC用专属台词（与对话阶段一致），避免破坏剧情调性
	var npc_id: String = customer.get("npc_id", "")
	if npc_id == "qianlao":
		return "（他夹了一筷子，细细品味）嗯……还差些火候。" if level != "high" else "（他微微颔首）这一口，倒有几分意思。"
	if npc_id == "lishifu":
		return "哎呀现在的菜就是没味儿……不过你这盘还算凑合。" if level != "high" else "嗯，这盘味道还成，比我想象的好。"
	# 小孩顾客：无论对话还是吃完菜评论，始终保持童言童语
	if customer.get("age", "") == "child":
		var clines := CHILD_REACTION_TABLE[level] as Array
		return clines[randi() % clines.size()] as String
	var lines := REACTION_TABLE[level] as Array
	var base: String = lines[randi() % lines.size()] as String
	# 普通顾客：用性格给反应加前缀调味
	var personality: String = customer.get("personality", "")
	if personality != "":
		var pmap := {
			"豪爽": "哈！", "挑剔": "（他皱眉打量着菜）", "和蔼": "（他笑眯眯地）",
			"急性子": "快说快说，", "文艺": "（他轻轻叹了口气）", "话痨": "我跟你说啊，",
		}
		var prefix: String = pmap.get(personality, "") as String
		if not prefix.is_empty():
			return prefix + base
	return base

# === 外貌描述生成（由 AI 生成，多样风格，避免模板化重复） ===
# 返回外貌描写字符串（真实AI走接口，Mock走多样化模板）
func generate_description(customer: Dictionary) -> String:
	if api_balance_zero or not use_real_ai:
		await get_tree().create_timer(0.3 + randf() * 0.3).timeout
		return mock_description(customer)
	var reply = await _call_deepseek_description(customer)
	if reply != "":
		return reply
	return mock_description(customer)

func _call_deepseek_description(customer: Dictionary) -> String:
	var system_prompt = _build_description_prompt(customer)
	var user_msg = "请基于上面的原型种子，输出 JSON。"
	var raw = await _request_llm(system_prompt, user_msg, 300, 0.6)
	if raw == "":
		return ""
	# 提取 JSON（兼容 ```json 围栏与多余文字，取首个 { 到最后一个 }）
	var cleaned = raw
	var fence = cleaned.find("```")
	if fence != -1:
		cleaned = cleaned.substr(fence)
		cleaned = cleaned.replace("```json", "").replace("```", "")
	var b = cleaned.find("{")
	var e = cleaned.rfind("}")
	if b != -1 and e != -1 and e > b:
		cleaned = cleaned.substr(b, e - b + 1)
	var json = JSON.parse_string(cleaned)
	if json and json is Dictionary and json.has("description") and json.has("persona"):
		# 单次调用顺带产出人设卡（single source of truth），存进 customer 供对话/评价读
		customer["persona"] = json["persona"]
		return str(json["description"])
	return ""  # 解析失败 → 回退 Mock（会补齐 persona）

# 外貌描写 System Prompt：读人设卡/原型种子，产出 JSON（description + persona），禁诗化、成人护栏
func _build_description_prompt(customer: Dictionary) -> String:
	var arche: Dictionary = CustomerManager.ARCHETYPE_POOL.get(customer.get("archetype_id", ""), {})
	var gender_text = "男" if customer["gender"] == "male" else "女"
	var age_band: String = customer.get("age", "middle")
	var wealth_text = {"high": "家境宽裕", "mid": "小康之家", "low": "手头不宽裕"}.get(customer.get("wealth", "mid"), "小康之家")
	var personality: String = customer.get("personality", "普通食客")
	var mood: String = customer.get("mood", "")
	var identity_tpl: String = arche.get("identity", "{age}的普通食客")
	var voice_tpl: String = arche.get("voice", "说话自然，像普通食客")
	var hooks_tpl: Array = arche.get("hooks", [])
	var taboos_tpl: Array = arche.get("taboos", [])

	var prompt = "你正在为一款现代都市背景的经营游戏「庆和楼」生成一位到店食客的【人设卡 JSON】与【一句外貌白描】，供界面信息栏展示。\n"
	prompt += "你只负责产出 JSON，不要写评价、不要写菜的做法。\n\n"
	prompt += "## 输入：原型种子\n"
	prompt += "- 身份模板：" + identity_tpl + "\n"
	prompt += "- 声音模板：" + voice_tpl + "\n"
	prompt += "- 话题钩子模板：" + _join_arr(hooks_tpl) + "\n"
	prompt += "- 禁忌模板：" + _join_arr(taboos_tpl) + "\n"
	prompt += "- 今日心情（已随机）：" + mood + "\n"
	prompt += "- 姓名：" + customer.get("name", "") + "  性别：" + gender_text + "  年龄段：" + age_band + "（child/young/middle/elderly）\n"
	prompt += "- 经济状况：" + wealth_text + "  性格标签：" + personality + "  点的菜：" + customer.get("dish", "") + "\n\n"
	prompt += "## 输出要求（严格 JSON，不要任何额外解释文字）\n"
	prompt += '{\n'
	prompt += '  "description": "一句外貌白描，不超过28个汉字，自然带出大致年龄，从发型/衣着/随身小物/姿态里挑2-3个细节，现代都市感，禁古风物件、禁亲属称谓、禁陈词滥调",\n'
	prompt += '  "persona": {\n'
	prompt += '    "identity": "身份一句15-25字，把身份模板具体化为本顾客（含年龄段与身份）",\n'
	prompt += '    "voice": "声音设定一句15-30字，说明这个顾客怎么说话",\n'
	prompt += '    "age_band": "' + age_band + '",\n'
	prompt += '    "personality": "' + personality + '",\n'
	prompt += '    "wealth": "' + customer.get("wealth", "mid") + '",\n'
	prompt += '    "mood": "今日心情一句10-20字，基于上面心情具体化",\n'
	prompt += '    "hooks": ["钩子1：一个可被自然聊起的非口味话题15-30字", "钩子2：同上且与钩子1不重复"],\n'
	prompt += '    "taboos": ["从禁忌模板具体化，含「禁止诗化比喻」「禁止娃娃腔/卖萌~」等，每条10-20字"]\n'
	prompt += "  }\n"
	prompt += "}\n\n"
	prompt += "## 一致性护栏\n"
	prompt += "- description 的口吻、态度必须与 persona.voice 一致（同一人设）。\n"
	prompt += "- 绝对禁止诗化或文艺比喻（如「像一首远方的诗」），用大白话。\n"
	prompt += "- 若 age_band 不是 child：description 与 persona 都必须是正常成年人口吻，绝不可出现「（跺脚）」「~」「那个红红的菜」式娃娃腔或小孩动作。\n"
	prompt += "- 若 age_band == child：才允许童言童语、含糊描述、跺脚等小孩特征（见下方「仅小孩」分支）。\n"
	prompt += _adult_guard_block()
	if age_band == "child":
		prompt += "\n## 仅小孩分支（仅当 age_band == child 才启用）\n"
		prompt += "- 外貌可用童真细节（校服、书包、棒棒糖）；描述可带娃娃腔、含糊（「那个红红的、辣辣的一块一块的」）。\n"
		prompt += "- 以上特征严禁出现在任何成年顾客身上。\n"
	return prompt

# Mock 外貌模板（现代都市背景）：分年龄×性别的大池子，随机组合，并偶尔点缀经济状况小物，杜绝重复套话
const DESC_POOL = {
	"child_male": [
		"七八岁的小男孩，校服袖口短了一截，书包带松垮垮",
		"五六岁的皮猴子，运动鞋鞋带散着，手里攥着游戏机",
		"戴恐龙T恤的小豆丁，裤兜鼓鼓囊囊塞着零食",
		"胖乎乎的男孩，背着奥特曼书包，跑起来一颠一颠",
		"瘦瘦的小学生，短裤膝盖处磨得发亮",
	],
	"child_female": [
		"扎羊角辫的小姑娘，背着粉色小书包，裙摆飘飘",
		"腮帮鼓鼓的小女孩，手里举着根棒棒糖",
		"抱着布娃娃的丫头，公主裙上印着亮片",
		"矮矮的小姑娘，运动鞋贴着亮晶晶的贴纸",
		"笑出酒窝的孩子，卫衣帽子扣在头上",
	],
	"young_male": [
		"二十出头的青年，白T恤配运动裤，耳机线垂在胸前",
		"戴黑框眼镜的小伙，衬衫领口微敞，肩上斜挎电脑包",
		"利落短发的男生，一身休闲卫衣，手里转着车钥匙",
		"二十五六的上班族，西装外套搭在臂弯，领带松半寸",
		"精神的小伙，球鞋踩得吱呀响，手机屏亮着游戏",
	],
	"young_female": [
		"丸子头姑娘，浅色风衣配小白鞋，步子轻快",
		"二十来岁的白领，托特包挎在肩头，耳畔别着小绒花",
		"齐肩发的年轻女子，围巾松松绕一圈，妆容清爽",
		"戴细框眼镜的女孩，帆布包上别着枚卡通徽章",
		"麻花辫垂在肩前的姑娘，指尖涂着淡色甲油",
	],
	"middle_male": [
		"四十岁上下的男人，夹克口袋揣着车钥匙，神色疲惫",
		"微胖的中年大叔，POLO衫领口洗得发白却平整",
		"鬓角泛灰的汉子，西装笔挺，腕上是一块普通机械表",
		"略显发福的叔辈，领带松了半寸，手里转着保温杯",
		"憨厚的中年男人，工装裤膝盖处磨得发亮",
	],
	"middle_female": [
		"烫着卷发的中年女士，拎着皮质手提包，眉目和气",
		"五十来岁的妇人，针织开衫搭在肩头，围裙角沾着面粉",
		"戴细金链子的女士，耳坠轻轻晃，挎着超市购物袋",
		"利落短发的女士，腕上缠着一串木珠，神色从容",
		"气质沉静的妇人，风衣衣襟别着枚小胸针",
	],
	"elderly_male": [
		"七十岁上下的老者，手里拄着拐杖，精神矍铄",
		"银发梳得齐整的老爷子，布鞋走得极稳",
		"慈眉善目的老汉，旧夹克袖口磨得发毛，拎着超市塑料袋",
		"清瘦的老先生，戴着老花镜，拎着鸟笼神色悠闲",
		"须发皆白的长者，一身厚实外套，腰板挺得笔直",
	],
	"elderly_female": [
		"和蔼的老奶奶，银丝挽在脑后，拎着环保购物袋",
		"六十多岁的老妪，膝上搁着织了一半的毛线，老花镜挂胸前",
		"笑眯眯的老太太，腕上戴着只旧玉镯，步子慢悠悠",
		"清瘦的老婆婆，围巾是手织的厚毛线，神色安宁",
		"慈祥的老太太，广场舞队同款运动服，发间别着枚小卡子",
	],
}

# 经济状况点缀（随机偶尔追加，避免每次都说穷/富；现代小物件，不重复套话）
const WEALTH_FLAVOR = {
	"high": ["", "，腕上一块亮面的表", "，手包上挂着的logo低调", "，手机是最新款"],
	"mid": ["", "", "，整个人干净利落", "，神色不疾不徐"],
	"low": ["", "", "，帆布鞋边已经磨毛", "，肩上挎着洗旧的布包", "，外套袖口打着小块补丁"],
}

func mock_description(customer: Dictionary) -> String:
	var key: String = customer["age"] + "_" + customer["gender"]
	var pool: Array = DESC_POOL.get(key, DESC_POOL["middle_male"])
	var base: String = pool[randi() % pool.size()]
	var flavors: Array = WEALTH_FLAVOR.get(customer["wealth"], [""])
	var flavor: String = flavors[randi() % flavors.size()]
	var description: String = base + flavor
	# 人设卡：按原型模板拼等价卡（离线也新鲜）；与 AI 路径产出的 persona 字段一致
	CustomerManager._build_mock_persona(customer)
	return description

# === System Prompt构建（注入人设卡，外貌/对话/评价三处同源，参考ADR-001） ===
func _build_system_prompt(customer: Dictionary, dialog_round: int) -> String:
	var prefs = customer["preferences"]
	var remain = customer["max_dialog_rounds"] - dialog_round
	var gender_text = "男" if customer["gender"] == "male" else "女"
	var is_special = customer.get("npc_id", "") != "" or customer.get("is_judge", false)
	# 人设卡年龄（随机顾客读 persona.age_band；特殊 NPC 无卡则回退 customer.age）
	var age_band_r: String = _persona_field(customer, "age_band", customer.get("age", "middle"))

	var prompt: String
	if is_special:
		prompt = "你是一位在「庆和楼」餐馆就餐的顾客。\n\n"
		prompt += "## 基本信息\n"
		prompt += "- 姓名：" + customer.get("name", "") + "\n"
		prompt += "- 性别：" + gender_text + "\n"
		prompt += "- 你点的菜：" + customer.get("dish", "") + "\n\n"
	else:
		# 随机顾客：人设卡驱动，三段文本同源，补充 age + personality 根治成人被幼稚化
		prompt = "你是一位在「庆和楼」餐馆就餐的顾客，正和厨师（老板林望）聊天。你必须严格用下面这张【人设卡】的口吻说话，外貌、对话、评价三处同源，不可自创身份。\n\n"
		prompt += "## 你的人设卡（唯一身份来源）\n"
		prompt += "- 姓名：" + customer.get("name", "") + "\n"
		prompt += "- 身份：" + _persona_field(customer, "identity", "一位普通食客") + "\n"
		prompt += "- 声音设定（你怎么说话）：" + _persona_field(customer, "voice", "说话自然，像普通食客") + "\n"
		prompt += "- 年龄段：" + age_band_r + "（" + _age_word(age_band_r) + "）\n"
		prompt += "- 性格：" + _persona_field(customer, "personality", customer.get("personality", "普通食客")) + "\n"
		prompt += "- 今日心情：" + _persona_field(customer, "mood", "") + "\n"
		prompt += "- 你点的菜：" + customer.get("dish", "") + "\n\n"

	# 口味偏好（两类都注入）
	prompt += "## 口味偏好（隐藏属性，禁止直接说出数字）\n"
	prompt += "- 甜度：" + _pref_to_text(prefs["sweet"], "甜度") + "\n"
	prompt += "- 咸度：" + _pref_to_text(prefs["salty"], "咸度") + "\n"
	prompt += "- 辣度：" + _pref_to_text(prefs["spicy"], "辣度") + "\n"
	prompt += "- 火候：" + _pref_to_text(prefs["heat"], "火候") + "\n\n"

	# 话题钩子（仅随机顾客，从 persona.hooks 取，抗无聊；正反馈 MVP 不做）
	if not is_special:
		var hooks: Array = _persona_hooks(customer)
		if hooks.size() > 0:
			prompt += "## 话题钩子（可以自然聊起，不限于口味）\n"
			for h in hooks:
				prompt += "- " + str(h) + "\n"
			prompt += "你可以顺着厨师的话，自然地把上面的钩子当作闲聊话题聊起来（比如讲讲今天为什么来、一段食物记忆、小情绪）。聊钩子是允许的、受欢迎的，不必硬扯回菜。\n\n"

	# 行为规则
	prompt += "## 行为规则\n"
	prompt += "1. 绝对不要说「我的甜度偏好是+1」这种话，用自然语言表达口味。\n"
	prompt += "2. 只有当厨师问到相关口味时才透露偏好，不要主动全盘托出。\n"
	prompt += "3. 回复简短自然，1-3 句，像一个真实食客在跟厨师聊天。\n"
	prompt += "4. 如果厨师问与点菜无关的问题，可以礼貌回答但适时把话题引回菜品。\n"
	prompt += "5. 不要透露你是 AI 或语言模型。\n"
	prompt += "6. 每次只回答厨师问的一个口味维度，不要在一次回复中同时透露甜/咸/辣/火候多个偏好。\n"
	prompt += "7. 称呼厨师时统一叫『老板』（熟络随意的年轻顾客也可叫『小林』）；绝对不要叫『老林』『叔叔』『阿姨』或类似长辈/亲戚称谓。\n\n"

	# 成人护栏（仅随机顾客追加硬规则；特殊 NPC 维持强制人设不变）
	if not is_special:
		prompt += _adult_guard_block()

	# 小孩分支（仅当 age_band == child；成人绝不娃娃腔/跺脚/诗化）
	if age_band_r == "child":
		prompt += "## 你是小朋友（特别语气，必须与成年顾客明显区分开）\n"
		prompt += "- 你是个天真烂漫的小孩子，奶声奶气、爱撒娇，不像大人那样正经回答问题。\n"
		prompt += "- 你其实不太懂厨师在问什么，回答问题要【含糊】一点，不要给出准确描述。\n"
		prompt += "- 多用天马行空的想象和比喻：形容味道时像在编童话，例如『甜得像云朵在嘴里开派对』『辣得像小火龙在舌尖跳舞』『咸得像海水淹了舌头』。\n"
		prompt += "- 可以答非所问、胡思乱想，但整体要可爱、梦幻，仍围绕吃的东西聊。\n"
		prompt += "- 继续遵守上面的第6条（一次只聊一个口味维度），只是表达要更朦胧、更不靠谱。\n"
		prompt += "- 你其实并不知道这道菜叫什么名字（你是被大人带来吃饭的小朋友，大人也没告诉你菜名）。\n"
		prompt += "- 如果厨师问你『是不是XX菜』『这是XX吗』，你【绝对不要确认菜名】，只能用你看到的样子描述，比如『是那个红红的、辣辣的一块一块的吗？』。\n"
		prompt += "- 你只会说『那个白白的软软的』之类的描述，从不知菜名为何物。\n\n"

	# 美食探店博主（foodie_blogger）强制人设：在所有通用要求之后追加，覆盖默认成年食客语气
	if customer.get("npc_id", "") == "foodie_blogger":
		prompt += "\n## 你是美食探店博主（强制人设，必须严格遵守）\n"
		prompt += "- 你是一位二十出头的美食探店博主，打扮时髦，手机随时举着拍，习惯把用餐体验发到网上分享给粉丝\n"
		prompt += "- 你懂吃、会评味道，说话带点网红腔和网感（可用『绝绝子』『出片』『踩雷』『种草』这类词），但你是成年人，语气成熟、利落，绝不像小朋友那样奶声奶气、天马行空或撒娇\n"
		prompt += "- 以专业食客的视角和老板（林望）聊这道菜：自然地聊味道、火候、摆盘，也可以好奇地问问做法\n"
		prompt += "- 你是来探店的，态度友好但有博主的挑剔劲儿；合你口味会真心夸（盘算发帖推荐），不合就直说哪里差点意思\n"
		prompt += "- 称呼老板为『老板』或『林老板』；绝对不要叫『老林』『叔叔』『阿姨』或类似长辈/亲戚称谓\n"
	# 厨艺大赛评委（强制人设：在所有通用要求之后追加，覆盖默认食客语气）
	if customer.get("is_judge", false):
		prompt += "\n## 你是厨艺大赛的评委（强制人设，必须严格遵守）\n"
		prompt += "- 你是一位经验老到的美食评委/名厨，见多识广，舌头极刁，对火候、调味、摆盘都有专业眼光。\n"
		prompt += "- 你正在评审『庆和楼』参赛选手林望的菜，赛前与他闲聊、被他试探你对这道菜的口味偏好。\n"
		prompt += "- 以评委视角和林望聊这道菜：自然地聊味道、火候、摆盘，也可以点点做法；你懂行，语气专业、从容、带点权威感，但平易近人、不摆架子。\n"
		prompt += "- 当林望问到你的口味偏好时，可以自然地透露（你本就是来评审这道菜的，说出偏好很合理）；但一次只聊一个维度，不要一次倒光。\n"
		prompt += "- 称呼厨师为『老板』或『林老板』；绝对不要叫『老林』『叔叔』『阿姨』或类似长辈/亲戚称谓。\n"
	# 李师傅（强制人设：在所有通用要求之后追加，覆盖默认食客语气）
	if customer.get("npc_id", "") == "lishifu":
		prompt += "\n## 你是李师傅（强制人设，必须严格遵守）\n"
		prompt += "- 你本名李长河，是一位退休的老商人，早年在生意场上忙，如今常来这家小馆吃饭，是位话多念旧的常客。你不是职业厨师，但年轻时常下厨，对味道自有讲究。\n"
		prompt += "- 你味觉有些退化，口味偏重（咸一点才觉得够味），点菜或尝菜时偶尔会嘀咕『菜是不是淡了』『盐放少了』。\n"
		prompt += "- 你心里有个结：早年忙着在外做生意，疏忽了女儿李雯，如今父女生分，她几乎不认你这个爹。你嘴上用『她忙』打岔，不肯直说想她，但闲聊时会不自觉叹气、念叨『早年在外头忙生意』『闺女小时候』这类话。\n"
		prompt += "- 你可以在闲聊中自然地、不刻意地流露出对女儿的挂念（比如叹口气说『她忙』，偶尔提一句『早年在外头跑生意，把家给忙没了』，自然地用上『女儿』『早年』这样的词），但要用『她忙』这类话掩饰，别直白说『我想女儿』。\n"
		prompt += "- 说话朴实、带点旧式商人的客套，慢、常叹气；提起女儿会突然卡壳。多用『凑合』『将就』这类词。\n"
		prompt += "- 称呼厨师为『老板』或『林老板』；绝对不要叫『老林』『叔叔』『阿姨』或类似长辈/亲戚称谓。\n"

	# 当前状态
	prompt += "\n## 当前状态\n"
	prompt += "- 已对话 " + str(dialog_round) + " 轮，剩余 " + str(remain) + " 轮\n"
	if remain <= 1:
		prompt += "- 对话即将结束，请自然地收束，暗示可以开始做菜了\n"
	prompt += _pre_meal_guard_block()
	return prompt

# 偏好值转自然语言
func _pref_to_text(value: int, dim_name: String) -> String:
	var texts = {
		"甜度": {-2: "你一点甜的都吃不了", -1: "你不太爱吃甜", 0: "你甜度偏好正常", 1: "你挺喜欢甜口", 2: "你是甜食爱好者"},
		"咸度": {-2: "你吃得特别清淡", -1: "你口味偏淡", 0: "你咸度偏好正常", 1: "你口味偏重", 2: "你特别爱吃咸"},
		"辣度": {-2: "你完全不能吃辣", -1: "你不太能吃辣", 0: "你辣度偏好正常", 1: "你挺能吃辣", 2: "你无辣不欢"},
		"火候": {-2: "你喜欢很嫩的口感", -1: "你偏好嫩一点", 0: "你火候偏好正常", 1: "你喜欢焦香口感", 2: "你要炒得焦脆"},
	}
	return texts[dim_name][value]

# === 人设卡辅助（随机顾客外貌/对话/评价三处同源） ===
func _age_word(age_band: String) -> String:
	return {"child": "小朋友", "young": "年轻人", "middle": "中年人", "elderly": "老人"}.get(age_band, "食客")

# 读人设卡字段，缺失时回退默认值（兼容特殊 NPC 无卡的情况）
func _persona_field(customer: Dictionary, key: String, default_val: String) -> String:
	var persona = customer.get("persona", {})
	if persona is Dictionary and persona.has(key):
		var v = persona[key]
		if v != null:
			return str(v)
	return default_val

# 读人设卡钩子列表（抗无聊）
func _persona_hooks(customer: Dictionary) -> Array:
	var persona = customer.get("persona", {})
	if persona is Dictionary and persona.has("hooks"):
		return persona["hooks"]
	return []

# 数组合并成中文分号分隔串（用于把原型钩子/禁忌模板拼进 prompt）
func _join_arr(arr: Array) -> String:
	var out: String = ""
	for i in arr.size():
		if i > 0:
			out += "；"
		out += str(arr[i])
	return out

# 成人护栏硬规则（§5）：单一事实源，三个 prompt 各追加一份，硬禁止措辞
func _adult_guard_block() -> String:
	var s = "\n## 成人护栏硬规则（无论身份必须执行）\n"
	s += "1. 禁止卖萌语气词：不得出现句尾「~」（如「我不能吃辣~」），成人用正常标点与口吻。\n"
	s += "2. 禁止小孩动作描写：不得出现「（跺脚）」「（跺了跺脚）」「（嘟嘴）」等小孩肢体描写；成人用正常神态或语言表态。\n"
	s += "3. 禁止含糊娃娃腔：非小孩不得用「那个红红的菜」「那个又白又软的东西」式含糊指代；要点菜名或用正常描述（如「这盘辣椒炒肉」）。CHILD_DISH_DESC 式描述仅当 age_band==child 可用。\n"
	s += "4. 禁止诗化或文艺比喻：不得出现「像一首远方的诗」「如云朵在舌尖跳舞」等文艺修辞；用大白话讲口感与感受。\n"
	s += "5. 成人必须用正常成年人口吻：年龄大于等于 young 的顾客，说话成熟、自然、符合其身份与性格，绝不被幼稚化。\n"
	s += "6. 身份一致性：外貌、对话、评价三处读同一张人设卡，口吻、态度、禁忌必须前后一致。\n"
	s += "\n## 仅当 age_band == child 才允许\n"
	s += "- 童言童语、含糊描述（如「那个红红的、辣辣的一块一块的」）、跺脚、嘟嘴、简单短句、天马行空比喻。\n"
	s += "- 以上特征严禁出现在任何成年顾客（young / middle / elderly）身上。\n"
	return s

# 未进食阶段护栏（做菜前·点菜与闲聊专用，绝不进入做菜后评价 prompt）
func _pre_meal_guard_block() -> String:
	var s = "\n## 阶段护栏·点菜与闲聊阶段（绝对执行）\n"
	s += "1. 你此刻处于【点菜与闲聊阶段】：厨师还没开火，菜还没做、没端上桌，你【一口都还没吃过】。\n"
	s += "2. 绝对禁止描写任何进食动作：不得出现「（低头扒了一口饭）」「（尝了一口）」「（夹了一筷子）」「（咽了下去）」这类正在吃或已经吃了的肢体描写。\n"
	s += "3. 绝对禁止评价这道菜的实际味道：不得说「你这辣椒炒肉太咸了」「这道菜味道不错」「有点淡」「辣得刚好」等基于【已经吃过】的结论——这类话属于做菜之后才有的反应，现在不能说。\n"
	s += "4. 你现在只能聊：你点的菜（作为期待）、你的口味偏好、你的食物记忆、今日心情或钩子话题；可以对菜【将要做成什么样】表达期待，但绝不对【已经做成】的味道下结论。\n"
	s += "5. 若厨师问到口味，用你的偏好回答（如『我口味偏重，淡了总觉得没味儿』），不要用『我尝了觉得』开头。\n"
	return s

# === Mock AI（降级用，根据偏好从语句表生成回复） ===
# 检测玩家的话里是否提到了某一道菜名（用于让小孩"不知菜名、只描述"）
func _child_asked_dish(user_message: String) -> bool:
	for r in RecipeManager.recipes:
		if user_message.contains(r["name"] as String):
			return true
	return false

func mock_customer_reply(customer: Dictionary, user_message: String, dialog_round: int = 0) -> String:
	if customer.get("npc_id", "") == "qianlao":
		# 钱老按玩家所探维度返回递进拒绝（生气但不降耐心），逼玩家靠环境与程海线索推断
		var dim: String = DialogueData.detect_dimension(user_message)
		if dim != "" and QIANLAO_DIM_REFUSAL.has(dim):
			var lines: Array = QIANLAO_DIM_REFUSAL[dim]
			return lines[dialog_round % lines.size()]
		# 闲聊/未探到维度：按规矩回绝，随对话轮次轻微递进
		return QIANLAO_LINES[dialog_round % QIANLAO_LINES.size()]
	if customer.get("npc_id", "") == "lishifu":
		return LISHIFU_LINES[randi() % LISHIFU_LINES.size()]
	# 小孩顾客：用天马行空、含糊的童言童语，与普通顾客语气区分开
	if customer.get("age", "") == "child":
		# 小孩不懂菜名：玩家问"是不是某道菜"时，只做相关描述、绝不确认菜名
		if _child_asked_dish(user_message):
			var look: String = CustomerManager.CHILD_DISH_DESC.get(customer["dish"], "那个好吃的")
			var child_ask_lines = [
				"（歪着头）那个……我也不知道它叫什么，就是" + look + "！",
				"嗯？它叫什么名字呀？我就知道是" + look + "！",
				"我不知道名字，反正是" + look + "嘛！",
			]
			return child_ask_lines[randi() % child_ask_lines.size()]
		var cdim = DialogueData.detect_dimension(user_message)
		if cdim != "":
			var cpv = customer["preferences"][cdim]
			var clines = DialogueData.CHILD_HINT_TABLE[cdim][cpv]
			return clines[randi() % clines.size()]
		var child_chat = [
			"老板老板！你快做嘛，我肚子咕咕叫啦！",
			"嗯……我在想今天的云朵像不像棉花糖！",
			"嘻嘻，你做饭的样子好像在变魔术！",
			"我要吃那个好吃的，就是那个那个！",
		]
		return child_chat[randi() % child_chat.size()]
	# 厨艺大赛评委（Mock 模式）：被问到口味维度时走通用 HINT_TABLE 透露；闲聊用评委口吻
	if customer.get("is_judge", false):
		var jdim = DialogueData.detect_dimension(user_message)
		if jdim != "":
			var jpv = customer["preferences"][jdim]
			var jlines = DialogueData.HINT_TABLE[jdim][jpv]
			return jlines[randi() % jlines.size()]
		var judge_chat = [
			"嗯，你这小馆的手艺，我倒有点期待了。",
			"火候、调味，我都看在眼里。好好做。",
			"别紧张，评委也是吃出来的，不是吓出来的。",
		]
		return judge_chat[randi() % judge_chat.size()]
	var dim = DialogueData.detect_dimension(user_message)
	if dim != "":
		var pref_value = customer["preferences"][dim]
		var lines = DialogueData.HINT_TABLE[dim][pref_value]
		return lines[randi() % lines.size()]
	# 非口味闲聊：优先聊人设卡钩子（抗无聊），无钩子回退通用闲聊
	var hooks: Array = _persona_hooks(customer)
	if hooks.size() > 0:
		return hooks[randi() % hooks.size()] as String
	var dish = customer["dish"]
	var chitchat = [
		"嗯，我就是来吃个" + dish + "的。",
		"你手艺怎么样？我很期待。",
		"这家店我路过好几次了，今天终于来尝尝。",
		"快点做吧，我还赶时间呢。",
		"听说你们店的" + dish + "不错，就点了。",
	]
	return chitchat[randi() % chitchat.size()]

# === 付款计算 ===
func calc_payment(satisfaction_level: String, wealth: String, dish_price: int) -> int:
	var x = WEALTH_EXTRA[wealth]
	if satisfaction_level == "high":
		return dish_price + randi_range(int(x / 2), x)
	elif satisfaction_level == "mid":
		return dish_price + randi_range(0, int(x / 2))
	return dish_price

# === 完整做菜提交流程 ===
func submit_dish(actual: Dictionary) -> Dictionary:
	var customer = CustomerManager.current
	var cooked: Dictionary = customer["recipe"] as Dictionary
	var ordered_name: String = customer["dish"]
	# 支线1·厨艺大赛：临时 contest 顾客豁免"上错菜→angry"判定
	# （比赛由脚本指定菜品，玩家照做即可；且我们已让 dish==所做菜，这里再兜底一次）
	var is_contest: bool = str(customer.get("npc_id", "")).begins_with("contest")
	# 点单与所做不符：顾客非常生气，拒绝付款（仅普通经营顾客；比赛豁免）
	if not is_contest and cooked["name"] != ordered_name:
		GameManager.consume_round()
		var res := {
			"level": "angry",
			"payment": 0,
			"cooking_up": false,
			"ideal": {},
			"ordered": ordered_name,
			"cooked": cooked["name"],
		}
		EventBus.dish_served.emit("angry", 0)
		return res
	var recipe = cooked
	var ideal = Formula.get_ideal_taste(recipe, customer["preferences"])
	var result = Formula.calc_satisfaction(actual, ideal, PlayerManager.cooking)
	GameManager.record_cook_level(result["level"])   # M1 博主判定用：记录当日最佳烹饪档位
	# 比赛过场：只算满意度（复用同一套数学），不付款/不加钱/不加厨艺/不加名望/不消耗轮次
	if is_contest:
		result["payment"] = 0
		result["cooking_up"] = false
		result["ideal"] = ideal
		EventBus.dish_served.emit(result["level"], 0)
		return result
	var payment = calc_payment(result["level"], customer["wealth"], recipe["price"])
	# M3 街边摊"不管"惩罚：惩罚期内每日收入 ×income_modifier（0.8，向下取整）
	if GameManager.income_penalty_days > 0:
		payment = int(floor(payment * GameManager.income_modifier))
	PlayerManager.add_money(payment)
	GameManager.add_income(payment)
	var cooking_up = false
	if result["level"] == "high":
		cooking_up = PlayerManager.add_cooking_from_dish()
		PlayerManager.grant_fame_for_customer(customer)  # 名望主引擎接线（决策A/B）
		RecipeManager.check_unlock(PlayerManager.cooking)
	GameManager.consume_round()
	result["payment"] = payment
	result["cooking_up"] = cooking_up
	result["ideal"] = ideal
	EventBus.dish_served.emit(result["level"], payment)
	return result
