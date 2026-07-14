# 满意度公式（GDD §5.3）
# D = |Δ甜|+|Δ咸|+|Δ辣|+|Δ火候|
# T = floor(厨艺/5)
# D' = max(0, D-T)
# 高: D'≤1, 中: 2≤D'≤3, 低: D'≥4
class_name Formula

# 钳制到 0~10
static func clamp_value(v: int) -> int:
	return max(0, min(10, v))

# 计算顾客理想口味 = 菜品标准值 + 顾客喜好（钳制到0~10）
static func get_ideal_taste(recipe: Dictionary, prefs: Dictionary) -> Dictionary:
	return {
		"sweet": clamp_value(recipe["sweet"] + prefs["sweet"]),
		"salty": clamp_value(recipe["salty"] + prefs["salty"]),
		"spicy": clamp_value(recipe["spicy"] + prefs["spicy"]),
		"heat": clamp_value(recipe["heat"] + prefs["heat"]),
	}

# 计算总偏差 D
static func calc_deviation(actual: Dictionary, ideal: Dictionary) -> int:
	return abs(actual["sweet"] - ideal["sweet"]) \
		 + abs(actual["salty"] - ideal["salty"]) \
		 + abs(actual["spicy"] - ideal["spicy"]) \
		 + abs(actual["heat"] - ideal["heat"])

# 计算厨艺容差 T = floor(厨艺/5)
static func calc_tolerance(cooking: int) -> int:
	return int(cooking / 5)

# 判定满意度档位
static func get_satisfaction_level(d_prime: int) -> String:
	if d_prime <= 1:
		return "high"
	elif d_prime <= 3:
		return "mid"
	return "low"

# 完整满意度计算
# 返回 {D, T, D_prime, level, exact_match}
static func calc_satisfaction(actual: Dictionary, ideal: Dictionary, cooking: int) -> Dictionary:
	var d = calc_deviation(actual, ideal)
	var t = calc_tolerance(cooking)
	var d_prime = max(0, d - t)
	var level = get_satisfaction_level(d_prime)
	return {
		"D": d,
		"T": t,
		"D_prime": d_prime,
		"level": level,
		"exact_match": d == 0,
	}
