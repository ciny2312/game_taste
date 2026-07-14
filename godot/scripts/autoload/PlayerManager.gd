# 玩家属性管理器（autoload单例，全局可访问 PlayerManager.xxx）
# 管理厨艺/名望/社交/金钱，以及金钱转化功能
# 属性变化通过 EventBus.stats_changed 广播，UI 监听 EventBus 即可自动刷新
extends Node

var cooking: int = 5        # 厨艺（初始5）
var fame: int = 0            # 名望
var social: int = 0          # 社交
var money: int = 0           # 金钱
var cooking_gain_today: int = 0  # 今日厨艺已增长量（每日上限1）
var fame_gain_today: int = 0     # 今日「做菜来源」名望已增长量（受每日上限约束，见下）
var granted_fame: Dictionary = {} # 已发放首次名望的NPC记录（按 npc_id），跨天持久（接存档时需序列化）
const FAME_GAIN_DAILY_CAP: int = 2  # [PLACEHOLDER] 做菜高满意度每日最多贡献名望数；试玩微调

# 内部统一广播：所有公开改动后调用一次，通过 EventBus 通知 UI 刷新
func _emit_stats() -> void:
	EventBus.stats_changed.emit(cooking, fame, social, money)

# 厨艺+1（仅做菜获得，每日上限1）
func add_cooking_from_dish() -> bool:
	if cooking_gain_today >= 1:
		return false
	cooking += 1
	cooking_gain_today += 1
	_emit_stats()
	EventBus.stat_gained.emit("cooking", 1)
	return true

# 剧情/事件发放的厨艺奖励：绕过「每日+1上限」（修复静默失效）
# 普通做菜请用 add_cooking_from_dish()
func add_cooking_scripted(amount: int = 1) -> void:
	cooking += amount
	_emit_stats()
	EventBus.stat_gained.emit("cooking", amount)

func add_fame(n: int) -> void:
	fame += n
	_emit_stats()
	if n > 0:
		EventBus.stat_gained.emit("fame", n)

# 名望主引擎（决策A）：首次高满意度服务 → 名望+1
# - 随机顾客（is_npc=false）：每次高满意都+1，但受「每日做菜名望上限」约束（决策B）
# - NPC（is_npc=true）：按 npc_id 仅首次+1，且豁免每日上限（防被随机额度吞掉后永久丢失）
func grant_fame_for_customer(customer: Dictionary) -> void:
	if customer.get("is_npc", false):
		var key: String = str(customer.get("npc_id", ""))
		if granted_fame.has(key):
			return
		granted_fame[key] = true
		add_fame(1)
	else:
		if fame_gain_today >= FAME_GAIN_DAILY_CAP:
			return
		fame_gain_today += 1
		add_fame(1)

func add_social(n: int) -> void:
	social += n
	_emit_stats()
	if n > 0:
		EventBus.stat_gained.emit("social", n)

func add_money(n: int) -> void:
	money += n
	_emit_stats()

func spend_money(n: int) -> bool:
	if money < n:
		return false
	money -= n
	_emit_stats()
	return true

func reset_daily_gain() -> void:
	cooking_gain_today = 0
	fame_gain_today = 0

# === 金钱转化 ===
# 买食材试菜 100金→厨艺+1（无每日上限）
func buy_cooking_practice() -> bool:
	if not spend_money(100):
		return false
	cooking += 1
	_emit_stats()
	EventBus.stat_gained.emit("cooking", 1)
	return true

# 去外地采风 500金→厨艺+5
func buy_cooking_trip() -> bool:
	if not spend_money(500):
		return false
	cooking += 5
	_emit_stats()
	EventBus.stat_gained.emit("cooking", 5)
	return true

# 打广告 100金→名望+1（名望>10失效）
func buy_ad() -> bool:
	if fame > 10:
		return false
	if not spend_money(100):
		return false
	fame += 1
	_emit_stats()
	return true

# 大型宣传 1000金→名望+5（无限制）
func buy_promotion() -> bool:
	if not spend_money(1000):
		return false
	fame += 5
	_emit_stats()
	return true
