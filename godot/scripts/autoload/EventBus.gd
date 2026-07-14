# 全局事件总线（autoload单例）
# 用于跨模块信号通信，UI监听信号自动刷新
# 注意：autoload单例不需要class_name声明，Godot会自动注册全局名
extends Node

# 玩家属性变化（厨艺/名望/社交/金钱）
signal stats_changed
# 单项属性获得提示（厨艺/社交/名望提升时广播，供 UI 在对话框区弹提示）
signal stat_gained(stat: String, amount: int)
# 菜品已上桌（满意度等级, 支付金额）
signal dish_served(level: String, payment: int)
# 日期变化
signal day_changed(day: int)
# 轮次变化（剩余轮次）
signal round_changed(remaining: int)
# 打烊
signal shop_closed
# 顾客出现
signal customer_spawned(customer: Dictionary)
# 顾客离开
signal customer_left
# 剧情序列开始（数据字典：{"nodes": [...剧情节点], "bg": "场景图路径"}）
# nodes 为剧情节点数组；bg 为本次剧情应显示的场景图（如 scenes/scene-qinghelou-kitchen.png）
signal story_sequence_started(data: Dictionary)
# NPC顾客请求（如生成钱老/李师傅等预设NPC）
signal npc_customer_requested(npc_id: String)
# 支线1·厨艺大赛：触发一轮"真实做菜"过场（START 最小钩子）
# Main 监听后构造临时 contest 顾客进入做菜；结果经 on_npc_left 回收（β桥接）
signal contest_cook_requested(round: int)
# 支线2·李师傅：OPEN 接受「做剁椒鱼头」后，请求当前李师傅顾客进入鱼头做菜环节
# Main 监听后将当前顾客订单/菜谱切到剁椒鱼头并切到做菜面板（李师傅仍在场，无需重新生成）
signal lishifu_fishhead_cook_requested
