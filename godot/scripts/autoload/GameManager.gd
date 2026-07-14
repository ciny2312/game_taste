# 游戏状态管理器（autoload单例，全局可访问 GameManager.xxx）
# 管理日期/每日轮次预算/游戏阶段
# 进程变化通过 EventBus（day_changed/round_changed/shop_closed）广播
extends Node

var day: int = 1
var round_budget: int = 12  # [PLACEHOLDER] 每日轮次上限，试玩微调（P1：原20→12，缩短单局时长）
var max_round: int = 12  # [PLACEHOLDER] 每日轮次上限，试玩微调（P1）
var phase: String = "open"  # "open" | "closed"
var today_income: int = 0
# === 日常事件新增状态（M1/M3）===
var today_best_cook_level: String = "none"  # M1 博主"做出的菜满意度"判定；每日重置（none=当日未做菜→按中）
var income_penalty_days: int = 0            # M3 街边摊"不管"收入惩罚剩余天数（0=无惩罚）
var income_modifier: float = 1.0            # M3 收入乘数（惩罚期0.8，归零复位1.0）

var is_closed: bool:
	get: return phase == "closed"

var rounds_left: int:
	get: return round_budget

# 开始新一天：重置轮次、厨艺日增长
func start_new_day() -> void:
	day += 1
	round_budget = max_round
	phase = "open"
	today_income = 0
	# M3 收入惩罚按天递减；归零复位乘数（不叠加天数，取当前值递减）
	if income_penalty_days > 0:
		income_penalty_days -= 1
		if income_penalty_days == 0:
			income_modifier = 1.0
	# M1 当日最佳烹饪档位重置
	today_best_cook_level = "none"
	PlayerManager.reset_daily_gain()
	EventBus.day_changed.emit(day)
	EventBus.round_changed.emit(round_budget)

# M1 记录一次做菜满意度档位（high>mid>low>none），取当日最高
func record_cook_level(level: String) -> void:
	var rank: Dictionary = {"none": 0, "low": 1, "mid": 2, "high": 3}
	if not rank.has(level):
		return
	if rank.get(level, 0) > rank.get(today_best_cook_level, 0):
		today_best_cook_level = level

# M4 食材短缺·调整菜单：当日剩余轮次−n（无金钱损失）
func reduce_rounds(n: int) -> void:
	round_budget = max(0, round_budget - n)
	EventBus.round_changed.emit(round_budget)

# 消耗1轮（对话和做菜共用），返回剩余轮次
func consume_round() -> int:
	if round_budget <= 0:
		phase = "closed"
		EventBus.shop_closed.emit()
		return 0
	round_budget -= 1
	EventBus.round_changed.emit(round_budget)
	if round_budget == 0:
		phase = "closed"
		EventBus.shop_closed.emit()
	return round_budget

func add_income(n: int) -> void:
	today_income += n

# 玩家主动提前打烊（P0：把「每日轮次」从硬性指标变成天花板）
# 仅在营业中(open)生效；已打烊则忽略。触发与轮次耗尽相同的收尾流程(shop_closed)
func force_close() -> void:
	if phase == "closed":
		return
	phase = "closed"
	EventBus.shop_closed.emit()
