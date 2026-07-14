# ============================================================
# 剧情管理器（autoload单例，全局可访问 StoryManager.xxx）
# 职责：主线/支线进度状态机、特殊NPC触发判定、剧情序列与选项分支
# 主线：INTRO → 厨艺≥10 程海登场 → CHENGHAI_MET → QIANLAO_INVITED（庆和楼为钱老做菜）
#       → 双结局（真/厨艺/失败） → MAIN_DONE
# 支线2·李师傅：常客（经营≥3天）→ 来访≥3次且社交≥3 → 请求剁椒鱼头 → 赠菜谱+味觉退化提示
# 剧情节点：普通 {speaker,text} / 选项 {type:"choice",speaker,text,options:[{text,action}]}
# 管理器只管"进度+触发+序列数据"，展示由 Main 监听 EventBus 信号驱动
# ============================================================
extends Node

# === 主线阶段 ===
enum MainStage {
	ACT0,             # 归乡前序（开场）
	ACT1,             # 归乡（父母迎接）
	INTRO,            # 自由经营（两支线在此阶段触发）
	CHENGHAI_MET,     # 已结识程海并同意前往
	ACT25,            # 程海备礼（桂花糕·退化暗示）
	ACT3A,            # 赴庆和楼（环境暗示）
	ACT3B,            # 钱老尝徒（退化暗示）
	QIANLAO_INVITED,  # 为钱老做菜（可重试）
	MAIN_DONE,        # 主线结束
}
var main_stage: int = MainStage.ACT0
var chenghai_attempts: int = 0
var qianlao_attempts: int = 0
var pending_action: String = ""   # 剧情序列播完后要执行的动作（如生成钱老）

# === 顺序锁Flags（交接指南3.4）===
var flag_contest_done: bool = false      # 支线1厨艺大赛已了结（完成或婉拒）
var flag_lishifu_done: bool = false      # 支线2李师傅已了结（完成或婉拒）
# === 厨艺大赛探针 ===
var probe_r1: bool = false   # R1深聊周岚
var probe_r2: bool = false   # R2偷师老白
var probe_r3: bool = false   # R3赛前再聊周岚
var flag_zhoulan_friend: bool = false  # 结交周岚
var flag_contest_confident: bool = false  # 支线1·名望≥15 自信线：决赛终局额外名望+1 + HOST引荐词（P2新增）
# === 日常事件一次性Flags ===
var evt_B_done: bool = false  # 逃单事件已触发（★仅一次）
var evt_F_done: bool = false  # 老友求助已触发（★仅一次）
var pending_foodie_mode: String = ""   # 博主做菜结算模式：""/"warm"/"normal"（C事件接做菜后由 Main._show_payment 拦截结算）
# === 老友归还后续（M2）===
var flag_friend_lent: bool = false  # 借钱后待归还（窗口内30%触发归还）
var friend_lent_day: int = 0        # 借钱发生的天数
var evt_F_repaid: bool = false      # 已归还（一次性，归还后永久置位）
# === 厨艺大赛进度 ===
var contest_stage: int = 0  # 0未开始 1邀约 2R1完 3R2完 4R3完 5了结
var contest_result: String = ""  # 支线1·R3决赛做菜满意度档位（"high"/"mid"/"low"），供 P1 名望分档读取

# === 日常事件 ===
var daily_event_last_day: int = -10  # 上次日常事件天数（频率门禁用，初始负值让前几天可触发）
# 每事件上次触发天数（7天冷却用，键="A"~"H"，初始-100表示从未触发）
var daily_event_last_days: Dictionary = {}

# === 支线2·李师傅进度 ===
var lishifu_visits: int = 0          # 李师傅已来店次数
var lishifu_quest_done: bool = false # 李师傅支线是否完成
var _lishifu_last_dish: String = ""  # 本次李师傅点的菜（用于离开时判定）
# 心结累积 / OPEN / 婉拒 状态（支线2 改写为可玩链）
var lishifu_clue_count: int = 0          # 心结信号累计（达阈值触发 OPEN）
var flag_lishifu_open_played: bool = false  # OPEN 仅播一次守卫
var flag_lishifu_opened: bool = false      # OPEN 接受后允许点鱼头（_lishifu_def 改点条件）
var flag_lishifu_declined: bool = false    # 婉拒后置位：跳过鱼头改点，继续来访（不置 lishifu_quest_done）
var flag_lishifu_help: bool = false        # OPEN 选「社交≥4 帮约」置位（帮约线缓和台词钩子）

# === 说话人 → 立绘（characters/ 下角色图）===
# 剧情播放时按当前节点的 speaker 动态切换左侧立绘，使所有剧情人物都用上对应美术
const SPEAKER_PORTRAIT = {
	"林望": "characters/character-linwang.png",
	"何笙": "characters/character-hesheng.png",
	"林建业": "characters/character-linjianye.png",
	"程海": "characters/character-chenghai.png",
	"钱老": "characters/character-qianlao.png",
	"李师傅": "characters/character-lishifu.png",
	"李雯": "customers/customer-young-female.png",
	"周岚": "characters/character-zhoulan.png",
	"老白": "characters/character-laobai.png",
	"阿岩": "characters/character-ayan.png",
	"小福": "characters/character-xiaofu.png",
}
# 店内默认背景（经营/对话/结果阶段）；其余场景图按剧情序列的 bg 字段切换
const BG_RESTAURANT = "scenes/scene-restaurant-interior.png"
# 当前剧情背景（由 Main 在剧情开始时读取并设置 Background 纹理）
var current_bg: String = "scenes/scene-restaurant-interior.png"

# === 特殊NPC预设 ===
# 程海：庆和楼主厨钱老的徒弟，主线触发者
const NPC_CHENGHAI = {
	"name": "程海",
	"gender": "male",
	"age": "middle",
	"patience": "mid",
	"wealth": "mid",
	"preferences": {"sweet": 0, "salty": 0, "spicy": 0, "heat": 0},
	"dish": "红烧肉",
	"portrait": "characters/character-chenghai.png",
	"description": "一位衣着讲究的外地食客，气度不凡，像是见过大场面的人",
	"greet": "老板好！听说你这儿的红烧肉不错，来一份尝尝。",
	"is_npc": true,
	"npc_id": "chenghai",
}
# 钱老：庆和楼主厨，味觉退化
# 理想口味 = 红烧肉标准[甜4,咸6,辣2,火8] + 偏好[甜+1,咸+1,辣0,火候0] = [甜5,咸7,辣2,火8]
const NPC_QIANLAO = {
	"name": "钱老",
	"gender": "male",
	"age": "elderly",
	"patience": "mid",
	"wealth": "high",
	"preferences": {"sweet": 1, "salty": 1, "spicy": 0, "heat": 0},
	"dish": "红烧肉",
	"portrait": "characters/character-qianlao.png",
	"description": "庆和楼主厨，精神矍铄的老人，目光锐利",
	"greet": "（程海引你来到庆和楼后厨，一位老者正在等你。）我就是钱老。听说你会做红烧肉？做一份最正宗的给我尝尝。",
	"is_npc": true,
	"npc_id": "qianlao",
}
# 李师傅：退休的老商人（早年在外经商），常客，咸度+1（味觉退化），为钱老主线铺垫
# dish/greet 由 _lishifu_def() 动态覆盖（第3次起请求剁椒鱼头）
const NPC_LISHIFU = {
	"name": "李师傅",
	"gender": "male",
	"age": "elderly",
	"patience": "high",
	"wealth": "low",
	"preferences": {"sweet": 0, "salty": 1, "spicy": 0, "heat": 0},
	"dish": "辣椒炒肉",
	"portrait": "characters/character-lishifu.png",
	"description": "退休的老商人，餐馆常客，话多念旧",
	"greet": "小李啊，又来你这儿蹭饭了。",
	"is_npc": true,
	"npc_id": "lishifu",
}
# 美食博主：C 日常事件「热情/正常接待」后作为特殊顾客登场，玩家为其做一道菜，做菜满意度决定名望结算
const NPC_FOODIE_BLOGGER = {
	"npc_id": "foodie_blogger",
	"name": "博主",
	"gender": "male",
	"age": "young",
	"patience": "high",
	"wealth": "mid",
	"preferences": {"sweet": 0, "salty": 0, "spicy": 0, "heat": 0},
	"dish": "红烧肉",   # 招牌菜（RecipeManager.get_recipe("红烧肉") 可取；与程海/钱老同款招牌）
	"portrait": "customers/customer-young-male.png",  # 立绘：年轻人（assets/images/customers/ 无更贴合的博主专用图，用此）
	"description": "一位打扮时髦的年轻人，手机举得老高，随时准备拍。",
	"greet": "老板，听说您这儿的菜在兰城小有名气，能让我尝尝您拿手的？",
	"is_npc": true,
}

# === 剧情序列 ===
# 每个序列包裹为 {"nodes":[节点...], "bg":"场景图路径"}，Main 据此切换背景
# ACT0 归乡前序（开场过场：失败回声 + 庆和楼初见）
const SEQ_ACT0 = {"nodes": [
	{"speaker": "", "text": "我叫林望，二十四岁，大学念的餐饮管理。毕业那年，投出去的简历像石子丢进河——连个响都没有。", "bg": "black"},
	{"speaker": "", "text": "后来凑了笔钱，开了家外卖档口，想做'年轻人爱吃的家常菜'。撑了七个月，月底算账，倒欠房东三千二。", "bg": "black"},
	{"speaker": "林望", "text": "（看着手机里催租的短信）……回吧。至少家里，灶台还热着。接了爸妈的小餐馆，也能混口饭吃。", "bg": "black"},
], "bg": "scenes/scene-qinghelou-old.png"}
# ACT1 归乡（父母迎接，解锁日常经营）
const SEQ_ACT1 = {"nodes": [
	{"speaker": "", "text": "车停在熟悉的那条巷口。帘子一掀，母亲何笙探出头；父亲林建业站在灶台后，手里还攥着锅铲。", "bgm": true},
	{"speaker": "何笙", "text": "回来了？行李放屋里，饭马上好。"},
	{"speaker": "林建业", "text": "外面……转得不顺？"},
	{"type": "choice", "speaker": "林望", "text": "", "options": [
		{"text": "顺不顺的，回家了。", "action": "act1_soft", "reply": [
			{"speaker": "何笙", "text": "（夹一筷子菜）多吃。瘦成这样。"},
		]},
		{"text": "本来想闯出点名堂再回。", "action": "act1_low", "reply": [
			{"speaker": "林建业", "text": "名堂不名堂的，灶台一直给你留着呢。"},
		]},
	]},
], "bg": "scenes/scene-home-kitchen.png"}
# ACT2.5 程海备礼（桂花糕·退化暗示·赴楼前家常中埋线索）
const SEQ_ACT25 = {"nodes": [
	{"speaker": "林望", "text": "今天见钱老，需要注意点什么？带点什么见面礼？"},
	{"speaker": "程海", "text": "师父是个老古板，你掌勺时喜欢试菜、问客人忌口，见了他可别提这个，当心他发火。"},
	{"speaker": "程海", "text": "说到见面礼，我知道个好地方。街角老糕点铺，师父近年来总点名要吃这家的糕点。"},
	{"speaker": "程海", "text": "师父从前不爱吃零嘴，总说吃这些甜腻腻的东西做什么，不如省下肚子多吃口饭。近年来胃口变了，我这当徒弟的倒成了跑腿的。"},
	{"type": "choice", "speaker": "林望", "text": "", "options": [
		{"text": "师父口味变了，您倒记挂着。", "action": "act25_care", "reply": [
			{"speaker": "程海", "text": "（笑）徒弟嘛，不记这个记什么。他爱吃的，我跑断腿也乐意。"},
		]},
		{"text": "钱老这是年纪到了，嘴也馋了？", "action": "act25_sharp", "req": {"attr": "fame", "min": 5}, "reply": [
			{"speaker": "程海", "text": "（叹）您懂行。人老了，舌头先老——他自个儿还不认呢。"},
		]},
	]},
], "bg": "scenes/scene-pastry-shop.png"}
# ACT2.5 收尾（备礼完成后程海送行，再赴庆和楼）
const SEQ_ACT25_END = {"nodes": [
	{"speaker": "程海", "text": "走吧，别让师父等。今儿，他盼了许久。"},
], "bg": "scenes/scene-pastry-shop.png"}
# ACT3a 赴庆和楼（环境暗示·白粥·匾·老照片）
const SEQ_ACT3A = {"nodes": [
	{"speaker": "", "text": "次日，庆和楼大堂。空旷、安静、斜光。钱老独坐主位，手边一碗白粥。"},
	{"speaker": "程海", "text": "（低声）老师傅年事高了，您多担待。他越说'按谱来'，您越得品出'他尝不出'的那点。"},
	{"speaker": "", "text": "（白粥是用来'打底'尝味的——可若舌头不灵了，这碗粥，反而成了最后的尺。）"},
	{"speaker": "", "text": "（照片里，年轻钱老与一位微笑长者并肩。长者眉眼，竟有几分像林望。）"},
	{"speaker": "", "text": "（正堂那块「庆和」匾，笔锋开阔有力——听说是你太爷爷林鹤年亲手题的，几十年没换过，漆色新旧不均也舍不得动。）"},
	{"speaker": "钱老", "text": "程海，人带来了？"},
	{"speaker": "程海", "text": "师父，林望。林鹤年老掌柜的曾孙。"},
	{"speaker": "钱老", "text": "（抬眼打量）……血脉不顶用。舌头顶用。"},
], "bg": "scenes/scene-qinghelou-hall.png"}
# ACT3b 钱老尝徒（退化暗示·小福被训·林望观察）
const SEQ_ACT3B = {"nodes": [
	{"speaker": "", "text": "庆和楼后厨。徒弟小福刚好做完红烧肉，钱老点评。"},
	{"speaker": "小福", "text": "（紧张）师父，我的红烧肉烧好了。"},
	{"speaker": "钱老", "text": "（皱眉）不对。糖色差一口气，咸鲜没托住。你们哪，练了千遍，还是这德行。"},
	{"type": "choice", "speaker": "林望", "text": "", "options": [
		{"text": "（轻声安慰小福）我看你这碗，颜色香味，都挑不出错。", "action": "act3b_comfort", "reply": [
			{"speaker": "小福", "text": "（眼眶一红）谢、谢谢……头回有人这么说。"},
		]},
		{"text": "（自己尝了小福那碗做比对）", "action": "act3b_verify", "reply": [
			{"speaker": "林望", "text": "（舀一勺尝）咸度、糖色，都按谱。钱老还不满意，是怎么回事呢？"},
		]},
		{"text": "师父，我看差的那口，是火候收汁急了。", "action": "act3b_expert", "reply": [
			{"speaker": "钱老", "text": "（意外看你）……倒是有几分本事。可惜，差的不只是那半秒，是这碗里没魂。"},
		]},
	]},
], "bg": "scenes/scene-qinghelou-kitchen.png"}
# ACT3b 收尾（钱老点将后请求林望做菜）
const SEQ_ACT3B_END = {"nodes": [
	{"speaker": "钱老", "text": "（转向林望）现在，轮到你了。做一碗来。"},
], "bg": "scenes/scene-qinghelou-kitchen.png"}
# 程海高满意度后：震惊 + 林望「怎么接」4 选项（均收敛到 cheng_reveal 自报家门）
const SEQ_CHENGHAI_SHOCK = {"nodes": [
	{"speaker": "程海", "text": "（筷子顿住，半晌）……这味儿，不对，是太对了。"},
	{"speaker": "程海", "text": "这……这红烧肉的味道！"},
	{"speaker": "程海", "text": "和庆和楼老式红烧肉的味道，简直如出一辙！"},
	{"speaker": "程海", "text": "在下程海，是庆和楼主厨钱老的徒弟。"},
	{"speaker": "程海", "text": "师父年事已高，即将退休，正在寻找能继承庆和楼的人。"},
	{"speaker": "程海", "text": "选拔的方法——做出让师父满意的红烧肉。不知阁下可愿前往庆和楼一试？"},
	{"type": "choice", "speaker": "林望", "text": "", "options": [
		{"text": "您这话，我听不懂。", "action": "cheng_how_doubt", "reply": [
			{"speaker": "程海", "text": "甜头收在舌根，咸鲜托着不抢戏。这口，我只在一个人手里吃过。"},
		]},
		{"text": "您吃出什么了？", "action": "cheng_how_curiosity", "reply": [
			{"speaker": "程海", "text": "吃出一个人。庆和楼老掌柜的手艺——我师父的师父。"},
		]},
		{"text": "红烧肉不都一个味？", "action": "cheng_how_honest", "reply": [
			{"speaker": "程海", "text": "（笑）外行才这么想。你这碗，有魂。"},
		]},
		{"text": "您吃出的，是'火候不到家'的遗憾吧？我懂。", "action": "cheng_how_expert", "req": {"attr": "cooking", "min": 15}, "reply": [
			{"speaker": "程海", "text": "（挑眉）行家口吻！这碗你没糊弄。"},
		]},
	]},
], "bg": "scenes/scene-restaurant-interior.png"}
# 程海自报家门（ACT2 · cheng_reveal）：林望道出庆和楼渊源，再给「同意/婉拒」
const SEQ_CHENGHAI_REVEAL = {"nodes": [
	{"speaker": "程海", "text": "小老板，你贵姓？"},
	{"speaker": "林望", "text": "我姓林，林望。我太爷爷林鹤年，早年是庆和楼老掌柜——您说的那口'老味'，没准就是他传下来的。"},
	{"speaker": "程海", "text": "（拍桌）好嘛！踏破铁鞋！林鹤年——我师父钱老，念叨了一辈子的名字！"},
	{"speaker": "程海", "text": "我师父钱老，庆和楼当代掌厨，快退了。他正急着给庆和楼找个合格的接班人。谁能做出他记忆里那口红烧肉——他年轻时吃他师父，也就是你太爷爷做的，谁就能接他的班。"},
	{"speaker": "程海", "text": "我们这些徒弟，照谱练了千百遍，没一个让他点头。可你这碗……我觉着，你有戏。"},
	{"speaker": "程海", "text": "跟我回庆和楼，给他做一碗？"},
	{"type": "choice", "speaker": "", "text": "", "options": [
		{"text": "同意前往庆和楼", "action": "chenghai_accept"},
		{"text": "婉拒这次邀请", "action": "chenghai_reject"},
	]},
], "bg": "scenes/scene-restaurant-interior.png"}
const SEQ_CHENGHAI_FAIL = {"nodes": [
	{"speaker": "程海", "text": "嗯……味道还可以，但离庆和楼的水准还差了些火候。"},
	{"speaker": "程海", "text": "我还会再来的。希望下次能尝到让我惊喜的味道。"},
], "bg": "scenes/scene-restaurant-interior.png"}
const SEQ_CHENGHAI_ACCEPT = {"nodes": [
	{"speaker": "林望", "text": "我愿意。庆和楼是祖上的基业，我想去看看。"},
	{"speaker": "程海", "text": "痛快！明早我来接你。"},
], "bg": "scenes/scene-restaurant-interior.png"}
const SEQ_CHENGHAI_REJECT = {"nodes": [
	{"speaker": "林望", "text": "算了，庆和楼已经是过去的事，我就守着这小餐馆。"},
	{"speaker": "程海", "text": "（怔了怔）……行。味道不等人，但人能等自己。保重，林老板。"},
], "bg": "scenes/scene-restaurant-interior.png"}
# 前往庆和楼
const SEQ_GO_TO_QINGHELOU = {"nodes": [
	{"speaker": "", "text": "次日，你如约来到庆和楼。这座百年老字号比你想象中更加恢宏。"},
	{"speaker": "", "text": "程海在门口等候，领你穿过大堂，来到后厨。"},
	{"speaker": "程海", "text": "师父就在里面。记住，他老人家脾气倔，问多了会不高兴。做出你最拿手的红烧肉就好。"},
	{"speaker": "", "text": "你深吸一口气，推门而入。"},
], "bg": "scenes/scene-qinghelou-hall.png"}
# === 钱老双结局序列 ===
# 分支A 正确解（甜5/咸7/辣2/火8）：钱老尝味 → 林望「道破/不居功」2 选项（收敛到 reveal）
const SEQ_QIANLAO_TRUE = {"nodes": [
	{"speaker": "钱老", "text": "（尝了一口，筷子顿住，半晌没动）……"},
	{"speaker": "钱老", "text": "这味……对。"},
	{"speaker": "钱老", "text": "（眼眶一热）是我师父——你太爷爷——当年的味。几十年了，我一口就认得。"},
	{"type": "choice", "speaker": "林望", "text": "", "options": [
		{"text": "钱老，其实我……没全照谱。", "action": "true_reveal"},
		{"text": "您尝着对，就成了。", "action": "true_doubt"},
	]},
], "bg": "scenes/scene-qinghelou-kitchen.png"}
# 分支A·不居功支线：点出"那口早已不在谱上"，再收敛到 reveal
const SEQ_QIANLAO_TRUE_DOUBT = {"nodes": [
	{"speaker": "钱老", "text": "对，太对了。可这'对'，我那些徒弟照谱千遍都没对上……怪。"},
	{"speaker": "林望", "text": "您品得出'对'，却想不通徒弟为何总不对——因为您要的那口，早就不在谱上了。"},
], "bg": "scenes/scene-qinghelou-kitchen.png"}
# 分支A·道破+醒悟+反思长段（对齐对话文档 L293-310）；末尾「郑重/沉默」2 选项 → END_继承圆满
const SEQ_QIANLAO_TRUE_REVEAL = {"nodes": [
	{"speaker": "林望", "text": "我是在菜谱基础上，多放了一分甜、一分咸。"},
	{"speaker": "钱老", "text": "（愣住）多放？可我尝着，分毫不差，正是当年。"},
	{"speaker": "林望", "text": "钱老，您这几年……是不是尝东西，比别人淡了些？"},
	{"speaker": "钱老", "text": "（手指微颤，良久）淡了？我……我竟半点没察觉。"},
	{"speaker": "钱老", "text": "（猛地醒悟）所以那些孩子——他们照谱做的，我总嫌'差一口气'。原来不是谱错，是我这把老舌头，尝不准了！"},
	{"speaker": "钱老", "text": "这座庆和楼，是你太爷爷林鹤年一勺一勺炒出来的。我替他守了一辈子，守到连自己都骗了。"},
	{"speaker": "钱老", "text": "我守了一辈子的'不变'，守的竟是自己退化的舌头。"},
	{"speaker": "钱老", "text": "我拿'唯一正宗'压了他们一辈子，到头来，是我自己尝不出'正宗'了……孩子，你说得对，味道该为人调，不该为纸调。我教错了，也活错了。"},
	{"speaker": "钱老", "text": "这庆和楼，该回来姓林了。你太爷爷若在，也会点头。"},
	{"speaker": "钱老", "text": "后厨那道锁了三十年的门，今儿给你开。里头是佛跳墙的封谱——我师父没教会我，我也一直没教给我的徒弟们。"},
	{"speaker": "", "text": "【你获得了隐藏菜谱「佛跳墙」，并继承了庆和楼。】"},
	{"type": "choice", "speaker": "林望", "text": "", "options": [
		{"text": "（郑重）我不会辜负您的信任，也不会辜负庆和楼。", "action": "true_grave"},
		{"text": "（不语，把围裙系得更紧）", "action": "true_silent"},
	]},
], "bg": "scenes/scene-qinghelou-kitchen.png"}
# 分支B 高厨艺蒙混（错值但厨艺高 → 满意度高）：认可手艺、交楼，但"那口味"未解；不解锁佛跳墙
const SEQ_QIANLAO_COOK = {"nodes": [
	{"speaker": "钱老", "text": "（尝了一口，摇头）……不是那个味。"},
	{"speaker": "钱老", "text": "可这火候，这刀工，确是真本事。我那些徒弟，没一个及得上你。"},
	{"speaker": "程海", "text": "师父，这位林师傅的手艺已经相当了得，容差之内算高满意度了。"},
	{"speaker": "钱老", "text": "（叹气）也罢。谱我守不住了，楼……交给手艺最高的人，总不算辱了招牌。"},
	{"speaker": "林望", "text": "（低头）……差的那一口，我会找回来。"},
	{"type": "choice", "speaker": "林望", "text": "", "options": [
		{"text": "（郑重点头）这楼，我接得住。", "action": "cook_grave"},
		{"text": "（默默记住这'差的一口'）", "action": "cook_silent"},
	]},
], "bg": "scenes/scene-qinghelou-kitchen.png"}
# 分支C 失败（满意度中/低，可重试）：钱老失望 + 程海鼓励 + 林望「鞠躬/拍肩」2 选项 → END_试炼未过
const SEQ_QIANLAO_FAIL_RETRY = {"nodes": [
	{"speaker": "钱老", "text": "（放下筷子）……差一口气。和程海他们一样，差那一口气。"},
	{"speaker": "林望", "text": "（攥紧围裙）我……"},
	{"speaker": "钱老", "text": "回去吧。灶台不会骗人，你再练练。"},
	{"speaker": "程海", "text": "（送你出门）老师傅嘴硬心软。他越失望，越说明他真把你当苗子。别灰心。"},
	{"type": "choice", "speaker": "林望", "text": "", "options": [
		{"text": "（鞠躬）我再来。", "action": "fail_bow"},
		{"text": "（拍拍程海肩）让您费心了。", "action": "fail_pat"},
	]},
], "bg": "scenes/scene-qinghelou-kitchen.png"}
# 分支C 失败（最终，第3次）：与 FAIL_RETRY 同文案，但本幕后主线结束（main_stage=MAIN_DONE）
const SEQ_QIANLAO_FAIL_FINAL = {"nodes": [
	{"speaker": "钱老", "text": "（放下筷子）……差一口气。和程海他们一样，差那一口气。"},
	{"speaker": "林望", "text": "（攥紧围裙）我……"},
	{"speaker": "钱老", "text": "回去吧。灶台不会骗人，你再练练。"},
	{"speaker": "程海", "text": "（送你出门）老师傅嘴硬心软。他越失望，越说明他真把你当苗子。别灰心。"},
	{"type": "choice", "speaker": "林望", "text": "", "options": [
		{"text": "（鞠躬）我再来。", "action": "fail_bow"},
		{"text": "（拍拍程海肩）让您费心了。", "action": "fail_pat"},
	]},
], "bg": "scenes/scene-qinghelou-kitchen.png"}
# === 主线四种结局 NARR（对齐对话文档 END 段 L361–376）===
# END_继承圆满：分支A 正确解，双成就 + 佛跳墙（佛跳墙在 _on_qianlao_left exact 分支已 unlock）
const SEQ_END_INHERIT_FULL = {"nodes": [
	{"speaker": "", "text": "接回的不是一座楼，而是一个被记住了一辈子的味道。"},
], "bg": "scenes/scene-qinghelou-kitchen.png"}
# END_继承未竟：分支B 高厨艺蒙混，仅「重回庆和」成就
const SEQ_END_INHERIT_HALF = {"nodes": [
	{"speaker": "", "text": "赢了招牌，却没赢那一口。记住了这种不甘——好厨师，都该有点不甘。"},
], "bg": "scenes/scene-qinghelou-kitchen.png"}
# END_试炼未过：分支C 失败（可重试），无成就
const SEQ_END_TRIAL_FAIL = {"nodes": [
	{"speaker": "", "text": "有些认可，急不得。味道会等，人也会等。"},
], "bg": "scenes/scene-qinghelou-kitchen.png"}
# END_守着小馆：拒绝主线，平静收束，无成就、无惩罚
const SEQ_END_KEEP_SHOP = {"nodes": [
	{"speaker": "", "text": "没去庆和楼，也没管别人的故事。可每天傍晚，小馆的灯都亮着，照着几张熟脸。"},
], "bg": "scenes/scene-restaurant-interior.png"}
# === 李师傅支线序列 ===
# 剁椒鱼头高满意度：赠菜谱 + 明确味觉退化提示（帮玩家推断钱老需加重甜咸）
# 修正（04 文档）：仅保留奖励 NARR 节点；解锁/名望/社交统一在 li_reconcile 结算点发放，
# 前置「我教女儿做的那道剁椒鱼头 / 菜谱送给你了」LI 节点与 li_reconcile 结算重复，已裁剪（见规格 §4.4）。
const SEQ_LISHIFU_REWARD = {"nodes": [
	{"speaker": "", "text": "【获得隐藏菜谱：剁椒鱼头】名望+1、社交+1。你学到了「老人味觉退化需加重调味」。"},
], "bg": "scenes/scene-restaurant-interior.png"}
# 剁椒鱼头未达高满意度：李师傅失望，可再试
const SEQ_LISHIFU_FAIL = {"nodes": [
	{"speaker": "李师傅", "text": "嗯……味道不太对，不是当年那个味儿了。"},
	{"speaker": "李师傅", "text": "算了，下次再说吧。"},
], "bg": "scenes/scene-restaurant-interior.png"}
# === 支线2·李师傅阶段二：开启过场（5 选项）===
# 依据 04 L242–L262；选项 reply 为选中后先播放的响应节点（见 Main._show_story_node 的回复模式）
const SEQ_LISHIFU_OPEN = {"nodes": [
	{"speaker": "", "text": "你渐渐听出，李师傅每次来，点的不是菜，是'有人陪着吃顿饭'。"},
	{"speaker": "李师傅", "text": "林老板，跟你投缘，我才说……我闺女李雯，怕是早不认我这个爹了。"},
	{"type": "choice", "speaker": "", "text": "（林望，你打算怎么接这句话？）", "options": [
		{"text": "您想她，就去找她。", "action": "li_plan", "reply": [
			{"speaker": "李师傅", "text": "（搓手）我这张老脸……当年忙生意，把她的童年忙没了。现在去，算啥。"},
		]},
		{"text": "要不，我做桌她爱吃的，您请她来？", "action": "li_plan", "reply": [
			{"speaker": "李师傅", "text": "（眼一亮又暗）她爱吃……她妈做的剁椒鱼头。那方子，我倒有一份。"},
		]},
		{"text": "有些伤，得您自己迈步。", "action": "li_plan", "reply": [
			{"speaker": "李师傅", "text": "你说得对。可我这腿，迈不动喽。"},
		]},
		{"text": "我帮您约她，话我来说。", "action": "li_plan_help", "req": {"attr": "social", "min": 4}, "reply": [
			{"speaker": "李师傅", "text": "（眼一热）林老板，你这嘴，比我这老脸管用。"},
		]},
		{"text": "您的事，我帮不上。", "action": "li_declined", "reply": [
			{"speaker": "李师傅", "text": "（怔了怔，摆摆手）……是我强求了。林老板你是个明白人，不该被我这些陈年烂账绊住。"},
			{"speaker": "李师傅", "text": "没事，往后我来，您照旧做我的辣口菜就行。"},
		]},
	]},
], "bg": "scenes/scene-restaurant-interior.png"}
# === 支线2·李师傅阶段三：父女和解（3 选项，李雯登场）===
# 依据 04 L267–L289；选项 reply 同上。结算节点（#4–#6）在 SEQ_LISHIFU_RECONCILE_RESOLVE。
const SEQ_LISHIFU_RECONCILE = {"nodes": [
	{"speaker": "", "text": "周末，李雯被您'骗'来了。父女俩对着一桌菜，谁先动筷都不自在。"},
	{"speaker": "李师傅", "text": "雯雯……爸，爸对不起你。那些年，爸不该总说'忙完这阵'。"},
	{"speaker": "李雯", "text": "（停顿）……'这阵'走了我整个中学。您知道吗，我学会热剩饭前，以为饭本来就是凉的。"},
	{"type": "choice", "speaker": "", "text": "（林望，你打算怎么圆场？）", "options": [
		{"text": "李师傅，把您那剁椒鱼头的方子，亲手做给她。", "action": "li_reconcile_1", "reply": [
			{"speaker": "李师傅", "text": "（起身进厨房，手抖却认真）鱼头我腌，辣酱我调。闺女，你尝尝……爸的。"},
			{"speaker": "李雯", "text": "（尝了一口，红了眼）……是妈的味道。爸，你记了这么多年。"},
		]},
		{"text": "（不动，让沉默自己说话）", "action": "li_reconcile_2", "reply": [
			{"speaker": "李雯", "text": "（良久，夹了一筷子）……咸了点。但，也挺好。"},
		]},
		{"text": "李师傅，您口述，辣酱我替您调。", "action": "li_reconcile_3", "req": {"attr": "cooking", "min": 15}, "reply": [
			{"speaker": "李师傅", "text": "（把勺递你）成，你手稳，比我有准头。"},
		]},
	]},
], "bg": "scenes/scene-restaurant-interior.png"}
# 父女和解结算节点（依据 04 L284–L289，选项解析后共享；李雯已登场）
const SEQ_LISHIFU_RECONCILE_RESOLVE = {"nodes": [
	{"speaker": "李师傅", "text": "（抹眼）这剁椒鱼头方子，还是早年雯雯她妈在庆和楼帮厨时，跟一位老师傅讨来的。庆和楼的老师傅走了，雯雯她妈也走了，我以为再吃不到了——没想到今天，我又尝到了当年的味道。"},
	{"speaker": "李师傅", "text": "今儿物归原主——不，归你。你让这道菜，又有了人吃。"},
	{"speaker": "李雯", "text": "林哥，谢了。我爸这人嘴硬，可心里……您比我们俩都懂。"},
], "bg": "scenes/scene-restaurant-interior.png"}
# 婉拒（依据 04 L291–L296）；进入即置 flag_lishifu_done（顺序锁），李师傅转普通常客，不发菜谱、不给奖励
const SEQ_LISHIFU_DECLINED = {"nodes": [
	{"speaker": "李师傅", "text": "（沉默片刻）……也好。林老板，你是个明白人，不该被我这些陈年烂账绊住。"},
	{"speaker": "李师傅", "text": "是我多话了。往后我来，您照旧做我的菜就行。我这人，想通了就痛快。"},
], "bg": "scenes/scene-restaurant-interior.png"}
# 收尾 NARR（婉拒 / 和解共用）：老食客的故事，不急着一个答案。
const SEQ_LISHIFU_END = {"nodes": [
	{"speaker": "", "text": "老食客的故事，不急着一个答案。"},
], "bg": "scenes/scene-restaurant-interior.png"}
# === 日常事件序列（打烊后随机触发，含选项）===
const SEQ_DAILY_FOODIE = {"nodes": [
	{"speaker": "", "text": "一位打扮时髦的年轻人自称本地美食公众号博主，要写你餐馆的评测。"},
	{"speaker": "博主", "text": "老板，听说您这儿的菜在兰城小有名气，能采访您一下吗？"},
	{"type": "choice", "speaker": "", "text": "", "options": [
		{"text": "把人往里头请，给他推荐最拿手的招牌菜", "action": "daily_foodie_warm", "req": {"attr": "social", "min": 3}},
		{"text": "客气归客气，照平常待客的规矩来，不特殊照顾", "action": "daily_foodie_normal"},
		{"text": "趁没人的空当，悄悄往他兜里塞了个红包，求个好评", "action": "daily_foodie_redpacket", "req": {"attr": "money", "min": 200}},
		{"text": "摆摆手，婉言谢绝了拍摄，照常做生意", "action": "daily_foodie_decline"},
	]},
], "bg": "scenes/scene-restaurant-interior.png"}
const SEQ_DAILY_DINE_DASH = {"nodes": [
	{"speaker": "", "text": "一位衣着不太体面的客人偷偷摸摸想要逃单。"},
	{"type": "choice", "speaker": "", "text": "", "options": [
		{"text": "把他揪出来", "action": "daily_dash_chase"},
		{"text": "算了，不必管他", "action": "daily_dash_let"},
		{"text": "偷偷叫住他询问", "action": "daily_dash_whisper"},
	]},
], "bg": "scenes/scene-restaurant-interior.png"}
const SEQ_DAILY_SHORTAGE = {"nodes": [
	{"speaker": "", "text": "今日食材供应商通知，最近食材涨价，进货要多花一笔。"},
	{"type": "choice", "speaker": "", "text": "", "options": [
		{"text": "狠狠心高价把缺的料买来", "action": "daily_shortage_buy"},
		{"text": "翻翻库房，琢磨用别的料顶上", "action": "daily_shortage_substitute", "req": {"attr": "cooking", "min": 8}},
		{"text": "把缺料的几道菜先撤下，今儿不卖", "action": "daily_shortage_change"},
	]},
], "bg": "scenes/scene-restaurant-interior.png"}
const SEQ_DAILY_END = {"nodes": [
	{"speaker": "", "text": "（事件告一段落，你继续经营餐馆。）"},
], "bg": "scenes/scene-restaurant-interior.png"}

# === 支线1·厨艺大赛序列（三轮制：R1周岚/R2老白/R3阿岩）===
const SEQ_CONTEST_INVITE = {"nodes": [
	{"speaker": "", "text": "小馆打烊，邮差塞来一封烫金帖。"},
	# 邀约文案随奖金冠军制（T-支线1-奖金冠军制）同步：夺冠五千，未夺冠 500 安慰奖
	{"speaker": "", "text": "兰城餐饮商会邀您参加'厨艺大赛'。夺冠即得五千，未夺冠也有 500 元安慰奖。"},
	{"type": "choice", "speaker": "林望", "text": "", "options": [
		{"text": "去。练了这么久，该见见真章。", "action": "contest_go"},
		{"text": "万一丢人呢……", "action": "contest_go_timid"},
		{"text": "没空，店里离不开。", "action": "contest_decline"},
		{"text": "拿过些小奖，正好借这场合露脸。", "action": "contest_go_confident"},
	]},
], "bg": "scenes/scene-restaurant-interior.png"}
# P2·MOM 画外音（何笙半透明立绘，见 Main._show_story_node 的 offscreen 处理）：
# 玩家在邀约选「万一丢人」后播放一句回忆/内心声音，播完由 contest_start 收尾分支进 R1
const SEQ_CONTEST_INVITE_MOM = {"nodes": [
	{"speaker": "何笙", "text": "你太爷爷当年，也是从一口锅闯出来的。", "offscreen": true},
], "bg": "scenes/scene-restaurant-interior.png"}
const SEQ_CONTEST_R1 = {"nodes": [
	{"speaker": "", "text": "赛前夜，选手休息区。"},
	{"speaker": "周岚", "text": "林老板？您就是那间小馆的林望吧？我吃过您帖子上的红烧肉照片——馋了。"},
	{"type": "choice", "speaker": "林望", "text": "", "options": [
		{"text": "照片哪有现场香，明天尝尝？", "action": "r1_warm"},
		{"text": "您也是选手？您擅什么？", "action": "r1_ask"},
		{"text": "（埋头练刀工，没多话）", "action": "r1_neutral"},
		{"text": "周岚姐，您那创新菜，带我开开眼？", "action": "r1_warm_social"},
		{"text": "（赛前夜，跟周岚多聊了聊她的野路子）", "action": "r1_probe"},
	]},
], "bg": "scenes/scene-contest-stage.png"}
# P2·R1 各选项后的周岚回应（决策 D 还原）。均不含选项节点，播完由 r1_cook 收尾分支进 R1 做菜。
const SEQ_CONTEST_R1_WARM = {"nodes": [
	{"speaker": "周岚", "text": "哈，爽快！我这道走了野路，您别嫌。"},
	{"speaker": "周岚", "text": "林哥，跟您投缘。明天不论输赢，比完咱约饭——我请。"},
], "bg": "scenes/scene-contest-stage.png"}
const SEQ_CONTEST_R1_ASK = {"nodes": [
	{"speaker": "周岚", "text": "创新菜。家里方子底子，我往上加小心思。庆和楼那套'祖宗之法不可变'，我可学不来——好吃就完了。"},
	{"speaker": "周岚", "text": "林哥，跟您投缘。明天不论输赢，比完咱约饭——我请。"},
], "bg": "scenes/scene-contest-stage.png"}
const SEQ_CONTEST_R1_PROBE = {"nodes": [
	{"speaker": "周岚", "text": "（眼睛一亮）你真想听？我这'野路'，讲究一个'不守谱'——食材不对味，当场就改。"},
	{"speaker": "周岚", "text": "（拍肩）行，你这人，懂行。决赛前我找你。"},
], "bg": "scenes/scene-contest-stage.png"}
const SEQ_CONTEST_R1_NEUTRAL = {"nodes": [
	{"speaker": "周岚", "text": "（笑）狠人。行，明天灶上见真章。"},
], "bg": "scenes/scene-contest-stage.png"}
const SEQ_CONTEST_R1_WARM_SOCIAL = {"nodes": [
	{"speaker": "周岚", "text": "（笑）行啊，明天赛上让你尝尝我的'野路子'。"},
	{"speaker": "周岚", "text": "林哥，跟您投缘。明天不论输赢，比完咱约饭——我请。"},
], "bg": "scenes/scene-contest-stage.png"}
const SEQ_CONTEST_R1_DONE = {"nodes": [
	{"speaker": "主持", "text": "本轮赛事由庆和楼协办。林望选手已完成比赛！"},
	# 【T-支线1-奖金冠军制】R1 完赛不得提前宣称得奖：奖金改在决赛按夺冠与否发放（冠军5000/安慰奖500）
	{"speaker": "", "text": "【第一轮比试结束】"},
], "bg": "scenes/scene-contest-stage.png"}
const SEQ_CONTEST_R2 = {"nodes": [
	{"speaker": "", "text": "R2前，候场区。一位沉默的老者擦着刀。"},
	{"speaker": "老白", "text": "（抬眼）你，就是那个林望？刀工不错。有几分底子。师承哪门？"},
	{"type": "choice", "speaker": "林望", "text": "", "options": [
		{"text": "白师傅，您这刀工，才是真功夫。", "action": "r2_praise"},
		{"text": "默默看老白片笋，记在心里。", "action": "r2_watch"},
		{"text": "白师傅，教我两招？", "action": "r2_probe"},
	]},
], "bg": "scenes/scene-contest-stage.png"}
const SEQ_CONTEST_R2_DONE = {"nodes": [
	{"speaker": "主持", "text": "第二轮，林望晋级！"},
], "bg": "scenes/scene-contest-stage.png"}
const SEQ_CONTEST_R3 = {"nodes": [
	{"speaker": "", "text": "决赛前夜。年轻选手阿岩在摆盘，镜前练笑容。"},
	{"speaker": "阿岩", "text": "哟，林老板？我粉丝可比你多——不过味道嘛，各凭本事咯。"},
	{"speaker": "林望", "text": "你的名头我确实听过。那么大的网红，想来不缺比赛的这点名气，也不缺这5000元奖金，干嘛还来参赛。"},
	{"speaker": "阿岩", "text": "（笑）我呀，就指望这比赛被庆和楼看中，上他们家台面——那才叫出息。"},
	{"type": "choice", "speaker": "林望", "text": "", "options": [
		{"text": "粉丝是粉丝，锅是锅。", "action": "r3_ayan_plain"},
		{"text": "你摆盘是真讲究。", "action": "r3_ayan_plating"},
		{"text": "白师傅刚才夸我刀工，我倒更有底了。", "action": "r3_ayan_confident"},
	]},
], "bg": "scenes/scene-contest-stage.png"}
# P2·赛前准备段（从原 R3 单屏拆出）：沿用现有 r3_probe/r3_bai/r3_practice handler（不改），播完直接进 R3 决赛做菜
const SEQ_CONTEST_R3_PREP = {"nodes": [
	{"speaker": "", "text": "决赛当晨。"},
	{"type": "choice", "speaker": "林望", "text": "", "options": [
		{"text": "周岚姐，决赛前想再跟你聊句。", "action": "r3_probe"},
		{"text": "白师傅，想跟您讨教刀工。", "action": "r3_bai"},
		{"text": "再练一遍收汁，求个稳。", "action": "r3_practice"},
	]},
], "bg": "scenes/scene-contest-stage.png"}
# P2·阿岩段各选项后的阿岩回应（决策 D 还原）。r3_ayan_confident 在 04 文档未给独立回应，故无对应 SEQ，直接进准备段。
const SEQ_CONTEST_R3_AYAN_PLAIN = {"nodes": [
	{"speaker": "阿岩", "text": "（撇嘴）老派腔。等着瞧。"},
], "bg": "scenes/scene-contest-stage.png"}
const SEQ_CONTEST_R3_AYAN_PLATING = {"nodes": [
	{"speaker": "阿岩", "text": "（得意）那当然，我这叫'五感料理'。"},
], "bg": "scenes/scene-contest-stage.png"}
# P1·名望分档：决赛结果文案拆为冠军词（high）/ 完赛词（非 high）两条
const SEQ_CONTEST_END_CHAMPION = {"nodes": [
	{"speaker": "主持", "text": "冠军——林家小馆，林望！奖金五千已入账！"},
	{"speaker": "", "text": "【名望+2。厨艺大赛圆满结束。】"},
], "bg": "scenes/scene-contest-stage.png"}
const SEQ_CONTEST_END_FINISH = {"nodes": [
	{"speaker": "主持", "text": "虽未夺冠，林家小馆的名号，今儿算立住了。"},
	# 【T-支线1-奖金冠军制】未夺冠补 500 元安慰奖台词（与逻辑 add_money(500) 对应）
	{"speaker": "", "text": "【名望+1。虽未夺冠，但拿到500元安慰奖。厨艺大赛圆满结束。】"},
], "bg": "scenes/scene-contest-stage.png"}
# P2·名望≥15 自信线专属终局：仅在 flag_contest_confident 时由 _contest_after_r3 选择播放，
# 最前插入 HOST 引荐词；名望增量随自信线额外+1 已在本序列文案体现（夺冠+3 / 完赛+2）
const SEQ_CONTEST_END_CHAMPION_CONFIDENT = {"nodes": [
	{"speaker": "主持", "text": "（这位林望选手，兰城餐饮商会早有留意——几回民间小赛都拿了名次，今日势必是一位劲敌！）"},
	{"speaker": "主持", "text": "冠军——林家小馆，林望！奖金五千已入账！"},
	{"speaker": "", "text": "【名望+3。厨艺大赛圆满结束。】"},
], "bg": "scenes/scene-contest-stage.png"}
const SEQ_CONTEST_END_FINISH_CONFIDENT = {"nodes": [
	{"speaker": "主持", "text": "（这位林望选手，兰城餐饮商会早有留意——几回民间小赛都拿了名次，今日势必是一位劲敌！）"},
	{"speaker": "主持", "text": "虽未夺冠，林家小馆的名号，今儿算立住了。"},
	# 【T-支线1-奖金冠军制】未夺冠补 500 元安慰奖台词（与逻辑 add_money(500) 对应）
	{"speaker": "", "text": "【名望+2。虽未夺冠，但拿到500元安慰奖。厨艺大赛圆满结束。】"},
], "bg": "scenes/scene-contest-stage.png"}

# === 支线1·厨艺大赛内容资产（试玩调参）===
# 每轮"指定菜"：玩家照主循环调四维值，评委按预设理想口味打分
# [PLACEHOLDER] 菜名先用已解锁菜品占位，试玩后由策划定
const CONTEST_DISHES = {
	1: "麻婆豆腐",   # R1·周岚
	2: "辣椒炒肉",   # R2·老白
	3: "水煮肉片",   # R3·决赛（唯一真正决定夺冠/完赛）
}
# 每轮评委"理想口味偏移"：理想值 = 菜品标准值 + 该偏移（见 formula.gd get_ideal_taste）
# 试玩初值，待 F5 精调（R3 是夺冠判定，建议稍难但可达）
const CONTEST_JUDGE_PRESETS = {
	1: {"sweet": 0, "salty": 1, "spicy": 2, "heat": 1},  # 周岚 · 麻婆豆腐 偏移和=4
	2: {"sweet": 0, "salty": 0, "spicy": 1, "heat": 2},  # 老白 · 辣椒炒肉 偏移和=3
	3: {"sweet": 0, "salty": 1, "spicy": 1, "heat": 2},  # 决赛评委 · 水煮肉片 偏移和=4（夺冠判定）
}

# === 日常事件 A/D/F/G/H（补充原有3个凑齐8个）===
const SEQ_DAILY_ARGUE = {"nodes": [
	{"speaker": "", "text": "（碗筷一响）靠门那两桌，话越说越冲，眼看要掀桌子。"},
	{"type": "choice", "speaker": "林望", "text": "", "options": [
		{"text": "劝架，大家要以和为贵嘛", "action": "daily_argue_calm", "req": {"attr": "social", "min": 2}},
		{"text": "店里有新菜请大家免费试吃，打断他们的争吵", "action": "daily_argue_food", "req": {"attr": "cooking", "min": 6}},
		{"text": "不管，这么多菜等着我炒呢", "action": "daily_argue_ignore"},
	]},
], "bg": "scenes/scene-restaurant-interior.png"}
const SEQ_DAILY_STALL = {"nodes": [
	{"speaker": "", "text": "街角新支了个小摊，香味直往门口飘。今儿进来的生脸，比往常少了一半。"},
	{"type": "choice", "speaker": "林望", "text": "", "options": [
		{"text": "在食材质量这块儿下点功夫", "action": "daily_stall_quality", "req": {"attr": "cooking", "min": 10}},
		{"text": "打烊之后，主动过去跟那摊主攀谈两句", "action": "daily_stall_friend", "req": {"attr": "social", "min": 4}},
		{"text": "也跟着把价儿往下压，跟着他抢客", "action": "daily_stall_discount"},
		{"text": "由他去，自己踏踏实实炒好自个儿的菜", "action": "daily_stall_ignore"},
	]},
], "bg": "scenes/scene-restaurant-interior.png"}
const SEQ_DAILY_FRIEND = {"nodes": [
	{"speaker": "", "text": "一位和林望父母熟络的老叔，饭后拉着林望，欲言又止。"},
	{"speaker": "老叔", "text": "小望啊，最近手头紧，想跟你挪点钱周转。"},
	{"type": "choice", "speaker": "林望", "text": "", "options": [
		{"text": "二话不说，从柜里摸出钱递过去", "action": "daily_friend_lend", "req": {"attr": "money", "min": 500}},
		{"text": "店里资金也紧张，但起码有可以消愁的酒菜和可以谈心的朋友", "action": "daily_friend_meal"},
		{"text": "想起店里有个熟客的铺子正缺人，想办法帮他谋份差事", "action": "daily_friend_intro", "req": {"attr": "social", "min": 5}},
		{"text": "实在帮不上这个忙，拱手把他送出门", "action": "daily_friend_refuse"},
	]},
], "bg": "scenes/scene-restaurant-interior.png"}
const SEQ_DAILY_GOURMET = {"nodes": [
	{"speaker": "", "text": "一位懂行的老食客，夹第一筷子就皱了眉，端着碗来找你。"},
	{"speaker": "老饕", "text": "老板，你这红烧肉，糖色差一口气——火候是够的，可魂不对。"},
	{"type": "choice", "speaker": "林望", "text": "", "options": [
		{"text": "虚心地请老饕指点几手", "action": "daily_gourmet_learn", "req": {"attr": "social", "min": 3}},
		{"text": "我家的味，自个儿拿主意，按自己的想法为老饕微调了菜品", "action": "daily_gourmet_stand"},
		{"text": "端出招牌菜相敬，请老饕尝尝", "action": "daily_gourmet_treat", "req": {"attr": "money", "min": 50}},
	]},
], "bg": "scenes/scene-restaurant-interior.png"}
const SEQ_DAILY_BANQUET = {"nodes": [
	{"speaker": "", "text": "几位老街坊来撺掇，说过节了，想请您掌勺一桌，街坊聚聚。"},
	{"type": "choice", "speaker": "林望", "text": "", "options": [
		{"text": "街坊的事就是自家的事，这桌我请了", "action": "daily_banquet_treat", "req": {"attr": "money", "min": 150}},
		{"text": "菜钱大家凑，我亲自掌勺", "action": "daily_banquet_join", "req": {"attr": "social", "min": 4}},
		{"text": "按平日价供些菜，权当捧场", "action": "daily_banquet_normal"},
	]},
], "bg": "scenes/scene-restaurant-interior.png"}
# === 日常事件 F 附录·后续一次性事件（M2 老友归还）===
const SEQ_DAILY_FRIEND_REPAY = {"nodes": [
	{"speaker": "老叔", "text": "小望啊，多亏你那笔钱应急，我这不缓过来了！这是还你的——双倍的，你收好。"},
	{"speaker": "老叔", "text": "我还带了几个老街坊来你这儿捧场，往后常来！"},
	{"speaker": "", "text": "【金钱+1000，名望+1】"},
], "bg": "scenes/scene-restaurant-interior.png"}
const CHENGHAI_SPAWN_CHANCE: float = 0.5
const LISHIFU_SPAWN_CHANCE: float = 0.3
const QIANLAO_MAX_ATTEMPTS: int = 3
const DAILY_EVENT_INTERVAL: int = 2  # 日常事件最小间隔天数（频率门禁）
const DAILY_EVENT_HIT_PROB: float = 0.67  # 日常事件命中概率（均值≈2.5天，落2~3区间）

func should_spawn_chenghai() -> bool:
	if main_stage != MainStage.INTRO:
		return false
	if PlayerManager.cooking < 10:
		return false
	# 顺序锁：两支线了结（完成或婉拒均置位flag）
	if not flag_contest_done or not flag_lishifu_done:
		# 兜底：经营≥20天 且 厨艺≥10 → 放宽锁
		if GameManager.day < 20:
			return false
	return true

# 厨艺大赛触发：名望≥10、未开始、INTRO阶段
func should_spawn_contest() -> bool:
	if flag_contest_done or contest_stage > 0:
		return false
	if PlayerManager.fame < 10:
		return false
	return main_stage == MainStage.INTRO

# 李师傅常客登场条件：经营≥3天、支线未完成、不与钱老阶段冲突
func should_spawn_lishifu() -> bool:
	if lishifu_quest_done:
		return false
	if GameManager.day < 3:
		return false
	if main_stage != MainStage.INTRO and main_stage != MainStage.CHENGHAI_MET:
		return false
	return true

# 是否该触发钱老剧情（首次前往庆和楼，或失败后重试）
func should_go_to_qinghelou() -> bool:
	if main_stage == MainStage.CHENGHAI_MET:
		return true
	if main_stage == MainStage.QIANLAO_INVITED and qianlao_attempts < QIANLAO_MAX_ATTEMPTS:
		return true
	return false

# NPC 预设查询（供 CustomerManager.spawn_npc_by_id 使用）
func get_npc_def(npc_id: String) -> Dictionary:
	match npc_id:
		"chenghai": return NPC_CHENGHAI
		"qianlao": return NPC_QIANLAO
		"lishifu": return _lishifu_def()
		"foodie_blogger": return NPC_FOODIE_BLOGGER
		_: return {}

# 李师傅动态预设：第3次起（已来≥2次）且社交≥3 → 请求剁椒鱼头；否则辣椒炒肉
func _lishifu_def() -> Dictionary:
	var def: Dictionary = NPC_LISHIFU.duplicate(true)
	# 鱼头改点条件（支线2 改写）：OPEN 接受后（flag_lishifu_opened）且未婉拒（flag_lishifu_declined）才点鱼头。
	# 兜底：若 on_lishifu_clue 的 AI 累积未接好，仍可用「来访≥2 且 社交≥3」作为开启条件，避免旧行为完全失效。
	var want_fishhead: bool = (flag_lishifu_opened and not flag_lishifu_declined) \
		or (lishifu_visits >= 2 and PlayerManager.social >= 3 and not lishifu_quest_done and not flag_lishifu_declined)
	if want_fishhead:
		def["dish"] = "剁椒鱼头"
		def["greet"] = "小李啊，今天给我做个剁椒鱼头吧。这道菜是雯雯她妈的拿手菜，雯雯小时候最爱吃。"
		_lishifu_last_dish = "剁椒鱼头"
	else:
		def["dish"] = "辣椒炒肉"
		def["greet"] = "小李啊，又来你这儿蹭饭了。老规矩，辣椒炒肉。"
		_lishifu_last_dish = "辣椒炒肉"
	return def

# === 支线1·厨艺大赛临时顾客构造（β桥接用）===
# 构造一轮 contest 做菜的临时顾客：npc_id=contest_N，dish=该轮指定菜（与所做菜同名，避免"上错菜"），
# preferences=该轮评委理想口味预设（仅供后端 get_ideal_taste 算分用）。Main 用它与主循环 submit_dish 同款数学判定满意度。
# 设计决定：支线比赛刻意（deliberately）不向玩家展示评委理想口味。
#   原因——靠 r1_probe / r3_probe 探针对话探出口味方向 + 玩家自行微调，符合"厨艺大赛靠洞察力"的调性。
#   因此做菜面板的滑块初值只取"菜品标准口味"（见 Main._select_recipe 设 slider.value = recipe[k]），
#   玩家需自行按本预设偏移方向微调四维；此处切勿新增任何"理想值/偏好"UI 显示代码。
func make_contest_customer(round: int) -> Dictionary:
	var dish_name: String = CONTEST_DISHES.get(round, "麻婆豆腐")
	var recipe: Dictionary = RecipeManager.get_recipe(dish_name)
	var preset: Dictionary = CONTEST_JUDGE_PRESETS.get(round, {"sweet": 0, "salty": 0, "spicy": 0, "heat": 0})
	# 评委：随机中年男女顾客（用通用顾客立绘 customers/customer-middle-*，不占用剧情人物立绘）；
	# 姓名随机、立绘随机（中年男/女），人设=美食评委；四维口味取本论预设，玩家可经自由对话试探。
	var gender: String = ["male", "female"][randi() % 2]
	var portrait: String = "customers/customer-middle-male.png" if gender == "male" else "customers/customer-middle-female.png"
	var judge_name: String = DialogueData.random_name(gender)
	return {
		"id": Time.get_ticks_msec(),
		"name": judge_name,
		"gender": gender,
		"age": "middle",
		"patience": "high",
		"wealth": "mid",
		"preferences": preset,   # 评委理想口味预设（后端算分用；玩家可经对话试探，AI 被问到时自然透露）
		"personality": "美食评委",
		"dish": dish_name,
		"recipe": recipe,
		"max_dialog_rounds": 5,
		"portrait": portrait,
		"description": "本届厨艺大赛的评委，神情专注，筷子尖似的眼光扫过每一道菜。",
		"greet": "老板，我是本轮评委。上菜吧，让我尝尝你的真功夫。",
		"is_npc": true,
		"npc_id": "contest_%d" % round,
		"is_judge": true,   # 供 AIService 注入评委人设 / Mock 走评委台词
	}

# HOST 裁判词（按满意度分档，替代 AI 顾客口吻）
# [PLACEHOLDER] 文案先占位，试玩后由策划定
func get_contest_judge_words(round: int, level: String) -> String:
	match level:
		"high":
			return "【主持】本轮表现惊艳！火候与调味都拿捏得精准，评委一致点头！"
		"mid":
			return "【主持】味道中规中矩，几分功底，但还差一口气。"
		"low":
			return "【主持】这一道……差强人意，评委皱了皱眉。"
		_:
			return "【主持】本道菜品未能达到评审标准。"

func on_npc_left(npc_id: String, result: Dictionary) -> void:
	match npc_id:
		"chenghai": _on_chenghai_left(result)
		"qianlao": _on_qianlao_left(result)
		"lishifu": _on_lishifu_left(result)
		"contest_1": on_contest_cook_done(1, result)   # 支线1·R1 做菜结果回收（β桥接）
		"contest_2": on_contest_cook_done(2, result)   # 支线1·R2
		"contest_3": on_contest_cook_done(3, result)   # 支线1·R3 决赛
		_: push_warning("StoryManager: 未处理的 npc_id = %s" % npc_id)

func _on_chenghai_left(result: Dictionary) -> void:
	chenghai_attempts += 1
	var level: String = result.get("level", "")
	if level == "high":
		main_stage = MainStage.CHENGHAI_MET
		EventBus.story_sequence_started.emit(SEQ_CHENGHAI_SHOCK)
	else:
		EventBus.story_sequence_started.emit(SEQ_CHENGHAI_FAIL)

func on_story_choice(action: String) -> void:
	match action:
		# === ACT1 归乡（选项后进入自由经营）===
		"act1_soft":
			PlayerManager.add_social(1)
			_finish_act1()
		"act1_low":
			_finish_act1()
		# === ACT2.5 程海备礼（选项后进入ACT3a）===
		"act25_care":
			PlayerManager.add_social(1)
			_finish_act25()
		"act25_sharp":
			PlayerManager.add_fame(1)
			_finish_act25()
		# === ACT3b 钱老尝徒（选项后生成钱老做菜）===
		"act3b_comfort":
			PlayerManager.add_social(1)
			_finish_act3b()
		"act3b_verify":
			PlayerManager.add_cooking_scripted()
			_finish_act3b()
		"act3b_expert":
			PlayerManager.add_cooking_scripted()
			_finish_act3b()
		# === 程海主线 ===
		"chenghai_accept":
			main_stage = MainStage.ACT25
			EventBus.story_sequence_started.emit(SEQ_ACT25)
		"chenghai_reject":
			# END_守着小馆：拒绝主线，平静收束，无成就、无惩罚
			main_stage = MainStage.MAIN_DONE
			pending_action = "reject_to_keep"
			EventBus.story_sequence_started.emit(SEQ_CHENGHAI_REJECT)
		# === ACT2 程海自报家门：4 选项均收敛到 cheng_reveal ===
		"cheng_how_doubt":
			EventBus.story_sequence_started.emit(SEQ_CHENGHAI_REVEAL)
		"cheng_how_curiosity":
			EventBus.story_sequence_started.emit(SEQ_CHENGHAI_REVEAL)
		"cheng_how_honest":
			EventBus.story_sequence_started.emit(SEQ_CHENGHAI_REVEAL)
		"cheng_how_expert":
			EventBus.story_sequence_started.emit(SEQ_CHENGHAI_REVEAL)
		# === ACT4 分支A 正确解 ===
		"true_reveal":
			EventBus.story_sequence_started.emit(SEQ_QIANLAO_TRUE_REVEAL)
		"true_doubt":
			# 不居功 → 点出"那口早已不在谱上"后收敛到 reveal
			pending_action = "true_doubt_to_reveal"
			EventBus.story_sequence_started.emit(SEQ_QIANLAO_TRUE_DOUBT)
		"true_grave":
			EventBus.story_sequence_started.emit(SEQ_END_INHERIT_FULL)
		"true_silent":
			EventBus.story_sequence_started.emit(SEQ_END_INHERIT_FULL)
		# === ACT4 分支B 高厨艺蒙混 ===
		"cook_grave":
			EventBus.story_sequence_started.emit(SEQ_END_INHERIT_HALF)
		"cook_silent":
			EventBus.story_sequence_started.emit(SEQ_END_INHERIT_HALF)
		# === ACT4 分支C 失败 ===
		"fail_bow":
			EventBus.story_sequence_started.emit(SEQ_END_TRIAL_FAIL)
		"fail_pat":
			EventBus.story_sequence_started.emit(SEQ_END_TRIAL_FAIL)
		# === 支线1 厨艺大赛 ===
		"contest_go":
			contest_stage = 1
			EventBus.story_sequence_started.emit(SEQ_CONTEST_R1)
		"contest_go_timid":
			# P2·邀约「万一丢人」：先播 MOM 画外音（何笙半透明立绘），播完由 contest_start 收尾分支进 R1
			pending_action = "contest_start"
			EventBus.story_sequence_started.emit(SEQ_CONTEST_INVITE_MOM)
		"contest_go_confident":
			# P2·名望≥15 自信线：达标才置位 flag_contest_confident（终局额外+1名望+引荐词）
			# 软门禁兜底：未达名望则降级为普通 contest_go 分支（不置位 flag，仍进 R1）
			if PlayerManager.fame >= 15:
				flag_contest_confident = true
			contest_stage = 1
			EventBus.story_sequence_started.emit(SEQ_CONTEST_R1)
		"contest_decline":
			flag_contest_done = true
			contest_stage = 5
			_emit_daily_end()
		"r1_warm":
			# P2·按 D 追加周岚回应：结交周岚（flag 不变），播完回应再由 r1_cook 收尾分支进 R1 做菜
			flag_zhoulan_friend = true
			pending_action = "r1_cook"
			EventBus.story_sequence_started.emit(SEQ_CONTEST_R1_WARM)
		"r1_ask":
			# P2·按 D 追加周岚回应：结交周岚（flag 不变），播完回应再进 R1 做菜
			flag_zhoulan_friend = true
			pending_action = "r1_cook"
			EventBus.story_sequence_started.emit(SEQ_CONTEST_R1_ASK)
		"r1_probe":
			# P2·按 D 追加周岚回应：探针+厨艺不变，播完回应再进 R1 做菜
			probe_r1 = true
			PlayerManager.add_cooking_scripted()
			pending_action = "r1_cook"
			EventBus.story_sequence_started.emit(SEQ_CONTEST_R1_PROBE)
		"r1_neutral":
			# P2·新增中性分支：无 flag 无 stat，仅播一句周岚回应后直接进 R1 做菜
			pending_action = "r1_cook"
			EventBus.story_sequence_started.emit(SEQ_CONTEST_R1_NEUTRAL)
		"r1_warm_social":
			# P2·新增「社交≥4 专属」分支：复用 r1_warm 的结交逻辑（flag 不变）。
			# 设计草案要求选项④复用 r1_warm 同 action，但决策 D 要求该选项有独立周岚回应，
			# 故用独立 action 键 + 共用逻辑（草案 §6.3 允许的兜底方案），以保留专属回应台词。
			# 软门禁兜底：社交<4 时降级为普通 r1_warm 回应，不单独处理。
			flag_zhoulan_friend = true
			pending_action = "r1_cook"
			if PlayerManager.social >= 4:
				EventBus.story_sequence_started.emit(SEQ_CONTEST_R1_WARM_SOCIAL)
			else:
				EventBus.story_sequence_started.emit(SEQ_CONTEST_R1_WARM)
		"r2_praise":
			PlayerManager.add_fame(1)
			_request_contest_cook(2)
		"r2_watch":
			PlayerManager.add_cooking_scripted()
			_request_contest_cook(2)
		"r2_probe":
			probe_r2 = true
			PlayerManager.add_cooking_scripted()
			_request_contest_cook(2)
		"r3_ayan_plain":
			# P2·阿岩段「粉丝是粉丝，锅是锅」：无 stat，播阿岩回应后转赛前准备段
			pending_action = "r3_to_prep"
			EventBus.story_sequence_started.emit(SEQ_CONTEST_R3_AYAN_PLAIN)
		"r3_ayan_plating":
			# P2·阿岩段「摆盘讲究」：社交+1，播阿岩回应后转赛前准备段
			PlayerManager.add_social(1)
			pending_action = "r3_to_prep"
			EventBus.story_sequence_started.emit(SEQ_CONTEST_R3_AYAN_PLATING)
		"r3_ayan_confident":
			# P2·阿岩段「名望≥10 自信」：达标则厨艺+1 直接进准备段（04文档未给独立回应）。
			# 软门禁兜底：名望<10 降级为 r3_ayan_plain（播阿岩回应、不加厨艺）。
			if PlayerManager.fame >= 10:
				PlayerManager.add_cooking_scripted()
				EventBus.story_sequence_started.emit(SEQ_CONTEST_R3_PREP)
			else:
				pending_action = "r3_to_prep"
				EventBus.story_sequence_started.emit(SEQ_CONTEST_R3_AYAN_PLAIN)
		"r3_probe":
			probe_r3 = true
			if probe_r1 and probe_r3:
				RecipeManager.unlock("水煮肉片")
			_request_contest_cook(3)
		"r3_bai":
			PlayerManager.add_cooking_scripted()
			_request_contest_cook(3)
		"r3_practice":
			PlayerManager.add_cooking_scripted()
			_request_contest_cook(3)
		# === 日常事件 A 客人争吵 ===
		"daily_argue_calm":
			if PlayerManager.social > 2:
				PlayerManager.add_fame(1)
				_emit_daily_result('（社交>2时）双方化干戈为玉帛，在场的人都称赞你是个古道热肠的老板，名望+1')
			else:
				_emit_daily_result('（社交等于2时）两人骂骂咧咧地离开了，看样子是想找个地方\u201c切磋\u201d一下')
		"daily_argue_food":
			PlayerManager.add_social(1)
			PlayerManager.spend_money(20)   # 试吃成本（文档：−20金）
			_emit_daily_result('什么都没有吃重要，两个人赶紧坐下了，社交+1')
		"daily_argue_ignore":
			if PlayerManager.fame > 10:
				_emit_daily_result('（名望>10时）其他食客主动维持秩序，无事发生')
			else:
				PlayerManager.spend_money(100)
				_emit_daily_result('（否则）两人直接在店里打起来，砸了好几个碗和碟子，还吓跑了几桌客人，金钱-100')
		# === 日常事件 D 街边摊 ===
		"daily_stall_quality":
			PlayerManager.spend_money(50)
			PlayerManager.add_fame(2)
			_emit_daily_result('你升级了招牌菜的用料，金钱-50，老客们一尝直竖大拇指，回头客更稳了，名望+2')
		"daily_stall_friend":
			PlayerManager.add_social(1)
			PlayerManager.add_fame(1)
			_emit_daily_result('你主动去和摊主攀谈，竟聊成了朋友，遇上亲戚朋友想吃点好的，他还常帮你揽客，社交+1，名望+1')
		"daily_stall_discount":
			PlayerManager.spend_money(100)   # 降价促销保客源（文档：−100金，无额外收益）
			_emit_daily_result('你也跟着降价抢客，销量是稳住了，可利润毕竟摊薄了，金钱-100')
		"daily_stall_ignore":
			# 不管：名望≥10 豁免；否则未来3天每日收入−20%（M3）
			if PlayerManager.fame < 10:
				GameManager.income_penalty_days = max(GameManager.income_penalty_days, 3)
				GameManager.income_modifier = 0.8
				_emit_daily_result('（名望<10时）你没当回事，接下来三天生意冷清，每天收入都打了八折')
			else:
				_emit_daily_result('（名望≥10时）老主顾们替你撑场面，根本不稀罕那摊子，无事发生')
		# === 日常事件 F 老友求助（仅一次）===
		"daily_friend_lend":
			PlayerManager.spend_money(500)
			PlayerManager.add_social(2)
			PlayerManager.add_fame(2)
			evt_F_done = true
			# M2 后续归还：置待归还标志与发生天数
			flag_friend_lent = true
			friend_lent_day = GameManager.day
			_emit_daily_result('你二话不说借出500，社交+2，名望+2；过些日子（约7~14天后，三成几率）他竟带着1000元回来还你，金钱+1000，还领来新客人捧场，名望+1')
		"daily_friend_meal":
			PlayerManager.add_social(1)
			evt_F_done = true
			_emit_daily_result('你拉他进店吃了一顿热乎饭，他眼眶红了，社交+1')
		"daily_friend_intro":
			PlayerManager.add_social(3)
			PlayerManager.add_fame(1)
			evt_F_done = true
			_emit_daily_result('你托关系帮他谋了份差事，他千恩万谢，社交+3，名望+1')
		"daily_friend_refuse":
			evt_F_done = true
			_emit_daily_result('你实在帮不上忙，只能拱手送他出门，无事发生')
		# === 日常事件 G 老饕 ===
		"daily_gourmet_learn":
			PlayerManager.add_cooking_scripted()   # 厨艺+1（无每日上限，与支线1用法一致）
			_emit_daily_result('你恭敬请教，老饕破例指点了几手诀窍，厨艺+1')
		"daily_gourmet_stand":
			if PlayerManager.cooking >= 12:
				PlayerManager.add_fame(1)
				_emit_daily_result('（厨艺≥12时）你按自己想法改了一道，老饕拍案叫绝，名望+1')
			else:
				PlayerManager.add_fame(-1)
				_emit_daily_result('（否则）老饕直摇头，名望-1')
		"daily_gourmet_treat":
			PlayerManager.spend_money(50)
			PlayerManager.add_fame(1)
			_emit_daily_result('你端出招牌菜请他点评，金钱-50，老饕大加赞赏，吃得舒坦，在朋友圈里替你美言了几句，名望+1')
		# === 日常事件 H 百家宴 ===
		"daily_banquet_treat":
			PlayerManager.spend_money(150)
			PlayerManager.add_fame(2)
			PlayerManager.add_social(2)
			_emit_daily_result('你自掏腰包备了席面，金钱-150，街坊们都念你的好，名望+2，社交+2')
		"daily_banquet_join":
			PlayerManager.add_social(2)
			_emit_daily_result('你亲自掌勺，邻居们去帮厨打下手，忙前忙后好不热闹，社交+2')
		"daily_banquet_normal":
			PlayerManager.add_fame(1)
			_emit_daily_result('你只按平日价供了些菜，街坊也记你的情，名望+1')
		# === 日常事件 C 美食博主（满意度联动 M1）===
		"daily_foodie_warm":
			# 热情接待：博主作为特殊顾客登场，玩家为其做一道菜，做菜满意度决定名望结算
			pending_foodie_mode = "warm"
			EventBus.npc_customer_requested.emit("foodie_blogger")
		"daily_foodie_normal":
			# 正常接待：同上，结算幅度较小
			pending_foodie_mode = "normal"
			EventBus.npc_customer_requested.emit("foodie_blogger")
		"daily_foodie_redpacket":
			# 送红包：金钱−200，名望+2（用户已去掉半数风险分支，净+2）
			PlayerManager.spend_money(200)
			PlayerManager.add_fame(2)
			_emit_daily_result('你悄悄塞了个红包求好评，金钱-200，博主果然笔下留情，名望+2')
		"daily_foodie_decline":
			_emit_daily_result('你婉言谢绝了拍摄，一切如常，无事发生')
		# === 日常事件 B 逃单客人（仅一次）===
		"daily_dash_chase":
			# B1 揪出：对方口袋空空，无属性变化（文档：删掉误加的 add_social）
			evt_B_done = true
			_emit_daily_result('怎么能做这样不诚信的行为？你立刻拉住他。（换页）不过起码今天，这位客人确实是口袋里一分钱也没有了，好在他答应留下来洗碗来偿还饭钱')
		"daily_dash_let":
			PlayerManager.spend_money(10)
			evt_B_done = true
			_emit_daily_result('你独自在异乡创业时也曾有过口袋里一分钱也拿不出来的窘境，他让你想起来自己当年窘迫的样子。（换页）总之，那个人涨红着脸从门口出去了，金钱-10')
		"daily_dash_whisper":
			# B3 偷偷叫住：邀其困难时来帮忙洗碗管饭，对方感激
			PlayerManager.add_social(1)
			PlayerManager.add_fame(1)
			evt_B_done = true
			_emit_daily_result('你对他说，如果是遇上什么困难，这几天可以免费在这里吃饭，只要下午来帮忙洗碗就行。（换页）这个人的脸涨得通红，连连道谢，发誓自己过段时间一定会还你饭钱，他也确实没有撒谎，社交+1，名望+1')
		# === 日常事件 E 食材短缺 ===
		"daily_shortage_buy":
			PlayerManager.spend_money(100)
			_emit_daily_result('你托人从别处高价买来食材，金钱-100，总算没耽误营业')
		"daily_shortage_substitute":
			# E1 替代食材：厨艺≥12 完美替代无变化；8~11 部分被察觉名望−1
			if PlayerManager.cooking >= 12:
				_emit_daily_result('（厨艺≥12时）你巧妙用替代品还原了风味，食客毫无察觉，无事发生')
			else:
				PlayerManager.add_fame(-1)
				_emit_daily_result('（厨艺8~11时）味道差了点意思，有熟客嘀咕不如从前，名望-1')
		"daily_shortage_change":
			# E3 调整菜单：当日剩余轮次−2（M4），无金钱损失（替换原误写的 add_cooking_scripted）
			GameManager.reduce_rounds(2)
			_emit_daily_result('你把缺料的菜先撤下，今天的客人少了两拨（今日对话轮次-2）')
		# === 支线2·李师傅开启过场选项 ===
		"li_plan":
			# 直说/出主意/温和：进入剁椒鱼头做菜环节（复用 _lishifu_def 鱼头逻辑）
			_enter_lishifu_fishhead_cook()
		"li_plan_help":
			# 社交≥4 帮约：OPEN 阶段即结算社交+1（04 L256）；随后同样进入鱼头做菜
			PlayerManager.add_social(1)
			flag_lishifu_help = true
			_enter_lishifu_fishhead_cook()
		"li_declined":
			# 婉拒：置顺序锁 + 婉拒标记（跳过鱼头改点、继续来访），转普通常客，不发谱不给奖励
			flag_lishifu_done = true
			flag_lishifu_declined = true
			pending_action = "li_declined_end"
			EventBus.story_sequence_started.emit(SEQ_LISHIFU_DECLINED)
		# === 支线2·李师傅父女和解选项（全部 → li_reconcile 结算）===
		"li_reconcile_1":
			_resolve_li_reconcile(1)   # 递台阶：社交+1
		"li_reconcile_2":
			_resolve_li_reconcile(2)   # 留白：无社交
		"li_reconcile_3":
			_resolve_li_reconcile(3)   # 厨艺≥15 口述辣酱：无社交
		_:
			push_warning("StoryManager: 未处理的 story choice = %s" % action)

# === ACT流程辅助函数 ===
func _finish_act1() -> void:
	main_stage = MainStage.INTRO
	# 播放收尾旁白，序列结束后Main.gd自动回到idle经营界面
	EventBus.story_sequence_started.emit({"nodes": [
		{"speaker": "林建业", "text": "回家也好，以后家里的餐馆就由你掌勺了。"},
	], "bg": "scenes/scene-home-kitchen.png"})

func _finish_act25() -> void:
	pending_action = "act25_to_act3a"
	main_stage = MainStage.ACT3A
	EventBus.story_sequence_started.emit(SEQ_ACT25_END)

func _finish_act3b() -> void:
	main_stage = MainStage.QIANLAO_INVITED
	pending_action = "act3b_to_qianlao"
	EventBus.story_sequence_started.emit(SEQ_ACT3B_END)

# === 厨艺大赛各轮做菜后 ===
# START 钩子（最小手段）：选项只负责"设状态 + 请求一轮做菜"，
# 真正发序列/推进在 on_contest_cook_done（做菜完成回调）里，杜绝选项旁路跳过做菜。
func _request_contest_cook(round: int) -> void:
	# 经 β 桥接：Main 监听 contest_cook_requested → 用临时 contest 顾客进入做菜，
	# 做菜结果由 Main._finish_customer → on_npc_left("contest_N") 回收。
	EventBus.contest_cook_requested.emit(round)

# 做菜完成回调（由 Main.on_npc_left 经 β 桥接调用，round 对应 contest_1/2/3）
func on_contest_cook_done(round: int, result: Dictionary) -> void:
	match round:
		1:
			# 【T-支线1-奖金冠军制】奖金不再于 R1 发放。
			# 旧逻辑：R1 完赛即 add_money(5000)，对应 04 文档"参赛即得"旧设定；
			# 新需求改为"冠军制"——只有 R3 决赛满意度 high（夺冠）才发 5000，未夺冠发 500 安慰奖。
			# 因此此处删除发钱，奖金改在 on_story_sequence_ended 的 "contest_end" 分支按 contest_result 分档发放。
			contest_stage = 2
			_contest_after_r1()
		2:
			contest_stage = 3
			_contest_after_r2()
		3:
			# R3 决赛：存满意度档位，供 P1 名望分档读取
			contest_result = result.get("level", "")
			contest_stage = 4
			_contest_after_r3()

# 以下三个函数只由 on_contest_cook_done 调用（发序列 + 设 pending_action），
# 不再由选项直接调用，确保"做菜完成"才推进剧情。
func _contest_after_r1() -> void:
	pending_action = "contest_r1_done"
	EventBus.story_sequence_started.emit(SEQ_CONTEST_R1_DONE)

func _contest_after_r2() -> void:
	pending_action = "contest_r2_done"
	EventBus.story_sequence_started.emit(SEQ_CONTEST_R2_DONE)

func _contest_after_r3() -> void:
	pending_action = "contest_end"
	# P1·名望分档 + P2·自信线：按 R3 决赛满意度选冠军词/完赛词；
	# 仅当走名望≥15 自信线（flag_contest_confident）时播带 HOST 引荐词的变体序列
	if contest_result == "high":
		if flag_contest_confident:
			EventBus.story_sequence_started.emit(SEQ_CONTEST_END_CHAMPION_CONFIDENT)
		else:
			EventBus.story_sequence_started.emit(SEQ_CONTEST_END_CHAMPION)
	else:
		if flag_contest_confident:
			EventBus.story_sequence_started.emit(SEQ_CONTEST_END_FINISH_CONFIDENT)
		else:
			EventBus.story_sequence_started.emit(SEQ_CONTEST_END_FINISH)

# 游戏启动时调用（由Main在_ready中检查should_start_act0后调用）
func start_act0() -> void:
	pending_action = "act0_end"
	EventBus.story_sequence_started.emit(SEQ_ACT0)

func should_start_act0() -> bool:
	return main_stage == MainStage.ACT0

# 触发钱老剧情（重试时直接生成钱老）
func request_qianlao_encounter() -> void:
	EventBus.npc_customer_requested.emit("qianlao")

# 钱老做菜后的双结局判定
func _on_qianlao_left(result: Dictionary) -> void:
	qianlao_attempts += 1
	var exact: bool = result.get("exact_match", false)
	var level: String = result.get("level", "")
	if exact:
		# TODO(achievements): 分支A 正确解应解锁成就「重回庆和」+「一个老人的固执」。
		#       当前项目无 AchievementManager 单例（已确认 autoload/ 下无相关脚本），
		#       仅保证佛跳墙解锁与对话文案正确，不阻塞本次提交。接入成就系统后在此补 unlock。
		main_stage = MainStage.MAIN_DONE
		RecipeManager.unlock("佛跳墙")
		EventBus.story_sequence_started.emit(SEQ_QIANLAO_TRUE)
	elif level == "high":
		# TODO(achievements): 分支B 应解锁成就「重回庆和」（不解锁佛跳墙/一个老人的固执）。
		main_stage = MainStage.MAIN_DONE
		EventBus.story_sequence_started.emit(SEQ_QIANLAO_COOK)
	else:
		if qianlao_attempts >= QIANLAO_MAX_ATTEMPTS:
			main_stage = MainStage.MAIN_DONE
			EventBus.story_sequence_started.emit(SEQ_QIANLAO_FAIL_FINAL)
		else:
			EventBus.story_sequence_started.emit(SEQ_QIANLAO_FAIL_RETRY)

# 李师傅做菜后判定
func _on_lishifu_left(result: Dictionary) -> void:
	lishifu_visits += 1
	var level: String = result.get("level", "")
	if _lishifu_last_dish == "剁椒鱼头":
		if level == "high":
			# 鱼头高满意 → 进入阶段三父女和解（奖励在 li_reconcile 结算点统一发放，防重复）
			lishifu_quest_done = true   # 支线完成：停止后续再次改点鱼头，避免循环触发
			EventBus.story_sequence_started.emit(SEQ_LISHIFU_RECONCILE)
		else:
			# 鱼头未达高满意 → 可再试（下次来访 _lishifu_def 仍点鱼头）
			EventBus.story_sequence_started.emit(SEQ_LISHIFU_FAIL)

# 心结信号累计（由 AIService 在李师傅对话命中「女儿/心结」类信号时回调）
# 达阈值且未播过 OPEN → 触发阶段二开启过场（一次性守卫防重复）
func on_lishifu_clue() -> void:
	lishifu_clue_count += 1
	# [PLACEHOLDER] 阈值 3，试玩调参
	if lishifu_clue_count >= 3 and not flag_lishifu_open_played:
		flag_lishifu_open_played = true
		EventBus.story_sequence_started.emit(SEQ_LISHIFU_OPEN)

# OPEN 接受（直说/出主意/温和/帮约）→ 进入剁椒鱼头做菜环节
# 当前顾客即李师傅（OPEN 于其对话期间触发），经 Main 监听信号切到做菜面板
func _enter_lishifu_fishhead_cook() -> void:
	flag_lishifu_opened = true
	_lishifu_last_dish = "剁椒鱼头"
	EventBus.lishifu_fishhead_cook_requested.emit()

# 父女和解结算：解锁菜谱 + 名望+1 + 社交按路径（递台阶+1；帮约+1 已在 OPEN 阶段给过）
# 随后播放父女和解结算节点，再走修正后的奖励 NARR，最后收尾 NARR
func _resolve_li_reconcile(opt: int) -> void:
	RecipeManager.unlock("剁椒鱼头")
	PlayerManager.add_fame(1)
	if opt == 1:
		PlayerManager.add_social(1)   # 递台阶：社交+1（04 L272）
	# 帮约线「多一句缓和」[NARRATIVE_TBD]：04 未给定稿对白，待叙事填词；
	# 若 flag_lishifu_help 为真，应在 SEQ_LISHIFU_RECONCILE_RESOLVE 节点4前插入一句李师傅缓和台词，
	# 当前引擎不擅写对白，故仅留钩子、不插入文本。
	flag_lishifu_done = true   # 置位顺序锁（解锁程海主线条件之一）
	pending_action = "li_reconcile_resolve"
	EventBus.story_sequence_started.emit(SEQ_LISHIFU_RECONCILE_RESOLVE)

# 日常事件触发检查（打烊后由Main调用）：频率门禁 + 7天冷却 + 一次性锁 + M2归还
func check_daily_event() -> void:
	# === M2 老友归还后续（独立于日常事件频率，打烊结算时判定）===
	if flag_friend_lent and not evt_F_repaid:
		var gap: int = GameManager.day - friend_lent_day
		if gap > 14:
			flag_friend_lent = false   # 窗口外静默过期，不再追发
		elif gap >= 7 and randf() < 0.3:
			# M2 老友归还：序列无选项自动播放，故效果在触发点直接应用（原 daily_friend_repay handler 不可达已删）
			PlayerManager.add_money(1000)
			PlayerManager.add_fame(1)
			evt_F_repaid = true
			EventBus.story_sequence_started.emit(SEQ_DAILY_FRIEND_REPAY)
			return
	# === 频率门禁（最小间隔 DAILY_EVENT_INTERVAL 天，命中概率 HIT_PROB）===
	if GameManager.day - daily_event_last_day < DAILY_EVENT_INTERVAL:
		return
	if randf() > DAILY_EVENT_HIT_PROB:
		return
	# === 事件池（候选 + 触发条件 + 7天冷却）===
	# 可重复事件 A/C/D/E/G/H 受7天冷却；B/F 一次性（evt_*_done 锁定，不冷却）
	var cand: Array = [
		{"key": "A", "seq": SEQ_DAILY_ARGUE,    "ok": true},
		{"key": "B", "seq": SEQ_DAILY_DINE_DASH, "ok": not evt_B_done},
		{"key": "C", "seq": SEQ_DAILY_FOODIE,   "ok": PlayerManager.fame >= 5},
		{"key": "D", "seq": SEQ_DAILY_STALL,    "ok": GameManager.day >= 7},
		{"key": "E", "seq": SEQ_DAILY_SHORTAGE, "ok": true},
		{"key": "F", "seq": SEQ_DAILY_FRIEND,   "ok": (not evt_F_done) and PlayerManager.social >= 3},
		{"key": "G", "seq": SEQ_DAILY_GOURMET,  "ok": PlayerManager.fame >= 6},
		{"key": "H", "seq": SEQ_DAILY_BANQUET,  "ok": (PlayerManager.fame >= 6 and PlayerManager.social >= 3) or GameManager.day >= 14},
	]
	var pool: Array = []
	for c in cand:
		if not c["ok"]:
			continue
		var key: String = c["key"]
		# 一次性事件 B/F 跳过冷却；可重复事件查7天冷却（gap<7 跳过，第8天起恢复）
		if key != "B" and key != "F":
			if GameManager.day - daily_event_last_days.get(key, -100) < 7:
				continue
		pool.append(c)
	if pool.is_empty():
		return
	var chosen: Dictionary = pool[randi() % pool.size()]
	daily_event_last_day = GameManager.day
	daily_event_last_days[chosen["key"]] = GameManager.day   # 记录本次触发，供7天冷却
	EventBus.story_sequence_started.emit(chosen["seq"])

# 日常事件选项后收尾
func _emit_daily_end() -> void:
	EventBus.story_sequence_started.emit(SEQ_DAILY_END)

# 日常事件结果文案：移除全角括号（ ）内标注的「代码逻辑/指令」文字（如 厨艺≥12时 / 换页 / 今日对话轮次-2）
# 注意：仅供日常结果文案使用，绝不用于剧情节点旁白（_show_story_node 不受影响）
func _strip_logic(text: String) -> String:
	var s := text
	var changed := true
	while changed:
		changed = false
		var i := s.find("（")
		if i < 0:
			break
		var j := s.find("）", i)
		if j < 0:
			break
		s = s.substr(0, i) + s.substr(j + 1)
		changed = true
	return s

# 日常事件选项后：按专属结果文案播放单节点旁白（speaker="" 旁白，Main 播完回 idle）
func _emit_daily_result(text: String) -> void:
	var segs := text.split("（换页）")
	var nodes := []
	for seg in segs:
		var clean := _strip_logic(seg).strip_edges()
		if clean != "":
			nodes.append({"speaker": "", "text": clean})
	if nodes.is_empty():
		nodes.append({"speaker": "", "text": ""})
	EventBus.story_sequence_started.emit({"nodes": nodes, "bg": "scenes/scene-restaurant-interior.png"})

# 博主事件做菜结算：由 Main._show_payment 拦截后调用，按做菜满意度档位结算名望并播放结果旁白
func resolve_foodie_cook(level: String) -> void:
	var mode: String = pending_foodie_mode
	pending_foodie_mode = ""
	if mode == "warm":
		if level == "high":
			PlayerManager.add_fame(3)
			_emit_daily_result('（转入做菜环节，做的菜顾客很满意时）博主连拍带夸，把你餐馆写成了\u201c隐藏宝藏\u201d，名望+3')
		else:
			PlayerManager.add_fame(-2)
			_emit_daily_result('（否则）博主尝了几口直皱眉，文章里委婉嫌你口味一般，名望-2')
	else:  # normal
		if level == "high":
			PlayerManager.add_fame(1)
			_emit_daily_result('（转入做菜环节，做的菜顾客很满意时）博主低调记了你一笔\u201c踏实好味道\u201d，名望+1')
		else:
			PlayerManager.add_fame(-1)
			_emit_daily_result('（否则）菜不怎么好吃，你这儿被他一笔带过，名望-1')

# 剧情序列播放完毕（由Main调用）
func on_story_sequence_ended() -> void:
	match pending_action:
		"act0_end":
			# 开场前序(无选项)播完 → 自动续接 ACT1 归乡
			pending_action = ""
			EventBus.story_sequence_started.emit(SEQ_ACT1)
		"act25_to_act3a":
			# 备礼收尾（程海送行）播完 → 进入庆和楼入场戏（其末尾 pending_action=act3a_to_act3b 再接 ACT3B）
			pending_action = "act3a_to_act3b"
			EventBus.story_sequence_started.emit(SEQ_ACT3A)
		"act3a_to_act3b":
			pending_action = ""
			main_stage = MainStage.ACT3B
			EventBus.story_sequence_started.emit(SEQ_ACT3B)
		"contest_r1_done":
			pending_action = ""
			contest_stage = 2
			EventBus.story_sequence_started.emit(SEQ_CONTEST_R2)
		"contest_r2_done":
			pending_action = ""
			contest_stage = 3
			EventBus.story_sequence_started.emit(SEQ_CONTEST_R3)
		"contest_end":
			pending_action = ""
			contest_stage = 5
			flag_contest_done = true
			# P1·名望分档（不动）+ 【T-支线1-奖金冠军制】追加奖金分档：
			# high = 夺冠，发 5000 冠军奖金；否则未夺冠（mid/low），发 500 安慰奖（与名望同分支）
			if contest_result == "high":
				PlayerManager.add_fame(2)
				PlayerManager.add_money(5000)   # 冠军奖金（仅在 R3 决赛满意度 high 时发放）
			else:
				PlayerManager.add_fame(1)
				PlayerManager.add_money(500)    # 安慰奖（未夺冠：mid/low 均发 500）
			# P2·自信线额外奖励：名望≥15 走自信线 → 终局再 +1（最终 夺冠+3 / 完赛+2）
			if flag_contest_confident:
				PlayerManager.add_fame(1)
		"contest_start":
			# P2·邀约「万一丢人」播完 MOM 画外音后的收尾：进 R1
			pending_action = ""
			contest_stage = 1
			EventBus.story_sequence_started.emit(SEQ_CONTEST_R1)
		"r1_cook":
			# P2·R1 五个选项（含原有 warm/ask/probe）播完周岚回应后的收尾：进 R1 做菜（沿用 P0 钩子）
			pending_action = ""
			_request_contest_cook(1)
		"r3_to_prep":
			# P2·阿岩段回应播完后的收尾：进赛前准备段
			pending_action = ""
			EventBus.story_sequence_started.emit(SEQ_CONTEST_R3_PREP)
		"spawn_qianlao":
			pending_action = ""
			EventBus.npc_customer_requested.emit("qianlao")
		"act3b_to_qianlao":
			# 钱老点将播完 → 正式请求钱老做菜（进入 cooking 流程）
			pending_action = ""
			EventBus.npc_customer_requested.emit("qianlao")
		"true_doubt_to_reveal":
			# 不居功支线播完 → 进入道破+反思长段
			pending_action = ""
			EventBus.story_sequence_started.emit(SEQ_QIANLAO_TRUE_REVEAL)
		"reject_to_keep":
			# 拒绝主线 → 播放 END_守着小馆 NARR（无成就、无惩罚）
			pending_action = ""
			EventBus.story_sequence_started.emit(SEQ_END_KEEP_SHOP)
		# === 支线2·李师傅链路收尾 ===
		"li_declined_end":
			# 婉拒序列播完 → 收尾 NARR（顺序锁已在 li_declined 置位）
			pending_action = ""
			EventBus.story_sequence_started.emit(SEQ_LISHIFU_END)
		"li_reconcile_resolve":
			# 父女和解结算节点播完 → 播放修正后的奖励 NARR（解锁/名望/社交已在 li_reconcile 发放）
			pending_action = "li_reward_end"
			EventBus.story_sequence_started.emit(SEQ_LISHIFU_REWARD)
		"li_reward_end":
			# 奖励 NARR 播完 → 收尾 NARR（老食客的故事……）
			pending_action = ""
			EventBus.story_sequence_started.emit(SEQ_LISHIFU_END)
		_:
			pending_action = ""
