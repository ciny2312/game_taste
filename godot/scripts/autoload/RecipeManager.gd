# 菜谱管理器（autoload单例，全局可访问 RecipeManager.xxx）
# 管理菜品数据与解锁状态
extends Node

var recipes: Array[Dictionary] = []
var unlocked_names: Array[String] = ["麻婆豆腐", "辣椒炒肉"]

func _ready() -> void:
	# RecipeData.RECIPES 是未类型化的 const Array，duplicate() 也返回未类型化 Array，
	# 无法直接赋给 Array[Dictionary]（Godot 4 不自动 coerce）。
	# 用 assign() 逐元素拷贝并做类型校验，是未类型化→类型化数组的标准转换方式。
	recipes.assign(RecipeData.RECIPES.duplicate(true))

# 获取已解锁菜品列表
var unlocked_recipes: Array[Dictionary]:
	get:
		var result: Array[Dictionary] = []
		for r in recipes:
			if unlocked_names.has(r["name"]):
				result.append(r)
		return result

# 可见菜品：初始+厨艺解锁菜品始终可见（未解锁灰色），隐藏菜品仅解锁后显示
var visible_recipes: Array[Dictionary]:
	get:
		var result: Array[Dictionary] = []
		for r in recipes:
			var ut: String = r["unlock"]
			# 隐藏菜品（支线/主线）未解锁时不显示
			if ut == "side1" or ut == "side2" or ut == "main":
				if not unlocked_names.has(r["name"]):
					continue
			result.append(r)
		return result

# 菜品是否未解锁（用于菜谱界面灰色显示）
func is_locked(recipe_name: String) -> bool:
	return not unlocked_names.has(recipe_name)

func get_recipe(recipe_name: String) -> Dictionary:
	for r in recipes:
		if r["name"] == recipe_name:
			return r
	return {}

func unlock(name: String) -> void:
	if not unlocked_names.has(name):
		unlocked_names.append(name)

# 检查厨艺解锁条件：≥10红烧肉，≥20宫保鸡丁
func check_unlock(cooking: int) -> void:
	if cooking >= 10:
		unlock("红烧肉")
	if cooking >= 20:
		unlock("宫保鸡丁")
