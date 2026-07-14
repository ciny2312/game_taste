# 菜品标准值表（GDD §4.2，辣度已调整 v1.1）
# 这个文件定义所有菜品的数据，被RecipeManager引用
class_name RecipeData

# 菜品结构：name, sweet, salty, spicy, heat, price, unlock, icon, desc, story
# story: 林望的回忆（取材自 07_菜谱档案.md，供菜谱详情界面展示；用单引号字符串以免回忆文案里的英文直双引号需转义）
# icon: 菜品图标路径（相对于 res://assets/images/，如 dishes/dish-xxx.png），空字符串表示无图标
# desc: 菜品本身描述（取材自 07_菜谱档案.md，供菜谱详情界面展示）
const RECIPES = [
	{"name": "麻婆豆腐", "sweet": 3, "salty": 6, "spicy": 6, "heat": 6, "price": 30, "unlock": "initial", "icon": "dishes/dish-mapo-tofu.png",
	 "desc": "一勺红油卧在白瓷盘里，麻椒的香气抢先钻进鼻子。豆腐嫩得发颤，肉末煸得干香，趁烫舀一勺，麻、辣、烫在舌尖轮番炸开，最后落在一丝回甜上。最是下饭，最是解馋。",
	 "story": '最简单的家常菜，父亲林建业能吃三碗饭配它。他总说自己当帮厨的时候，工作餐里麻婆豆腐最下饭，辣得人额头冒汗还舍不得放筷。'},
	{"name": "辣椒炒肉", "sweet": 2, "salty": 7, "spicy": 8, "heat": 6, "price": 35, "unlock": "initial", "icon": "dishes/dish-pepper-pork.png",
	 "desc": "青椒煸出虎皮，五花肉片煸到边角焦香带肥，锅气混着辣香一股脑涌出来。火要猛，翻要快，肉片才嫩而不柴。盛盘还滋滋响，是家家灶台都有的热闹。",
	 "story": '林建业的下酒菜，也是林望第一次动火炒的菜。油星溅在手背上，父亲在旁边笑："急什么，火候急不得。"他年轻时在庆和楼后头听老师傅念叨，辣椒要煸出虎皮才香——林望把这句话，照做了三十年。'},
	{"name": "红烧肉", "sweet": 4, "salty": 6, "spicy": 2, "heat": 8, "price": 80, "unlock": "cooking10", "icon": "dishes/dish-braised-pork.png",
	 "desc": "四方五花，糖色炒到红亮油润，筷子一夹颤巍巍。入口肥而不腻，咸鲜稳稳托着那一点甜，小火慢煨足了火候，瘦肉也酥而不柴。浓油赤酱，是老馆子压箱底的那一碗。",
	 "story": '太爷爷林鹤年留在庆和楼的招牌。林家到了这一辈，酒楼没留下，手艺也丢了一大半，好在这道菜的方子还一五一十地记着。听说庆和楼名头最盛的那年，许多客人专程从京里来吃这一口，炉灶一开，香味能传出两条街！林望从小听这故事，如今终于有信心将这道家传写上菜谱。'},
	{"name": "宫保鸡丁", "sweet": 5, "salty": 5, "spicy": 6, "heat": 6, "price": 60, "unlock": "cooking20", "icon": "dishes/dish-kung-pao.png",
	 "desc": "鸡丁滑得嫩，花生最后下锅才保得住脆，干辣椒煸出一股糊辣香。入口先甜后辣，咸鲜收尾，是老饕说的“荔枝口”。花生一咬咯嘣响，最解闷。",
	 "story": '母亲何笙的拿手。花生必须最后放才脆，林望小时候不爱吃姜，何笙就把姜切得大片，不易出味儿也方便挑。她常念："好菜不在贵，每个人家里的味道都不一样。"'},
	{"name": "水煮肉片", "sweet": 2, "salty": 7, "spicy": 8, "heat": 8, "price": 90, "unlock": "side1", "icon": "dishes/dish-boiled-meat.png",
	 "desc": "嫩肉片滑在碗底，滚油“唰”地泼上辣子蒜末，香气轰一声腾起。汤色红亮，肉片烫得正好，入口麻辣滚烫，菜鲜肉嫩，连汤带汁捞饭能吃两大碗。",
	 "story": '周岚的野路子。大赛散场时，她把方子往灶台上一拍："教你了，别学死。"于是，这道菜也就成了林家小馆的特色菜了。'},
	{"name": "剁椒鱼头", "sweet": 2, "salty": 6, "spicy": 7, "heat": 5, "price": 120, "unlock": "side2", "icon": "dishes/dish-fish-head.png",
	 "desc": "胖鱼头对剖，铺满自家剁的辣椒，上锅一蒸，蒜香辣香缠着鱼肉往外冒。肉质细嫩，辣里带鲜，汤汁红亮.",
	 "story": '李雯的妈妈在庆和楼帮厨时，跟老师傅讨来的方子。李师傅珍藏了半生，直到林望解开了父女两人的心结，鱼头上了桌，成了桥。后来每个点这道菜的客人都说，这道菜有"家"的味道。'},
	{"name": "佛跳墙", "sweet": 3, "salty": 5, "spicy": 0, "heat": 9, "price": 300, "unlock": "main", "icon": "dishes/dish-buddha-jumps.png",
	 "desc": "一坛文火煨透，启盖时香气层叠涌出——鲍、参、翅、肚十余样好料，汤色琥珀，醇厚却不腻口。火候极足，功夫极深，是寻常灶台做不出的排场，也是老味道最郑重的那声“交代”.",
	 "story": '太爷爷林鹤年——也就是钱老的师父——留下的封谱，锁了三十年。钱老自己没学透，也没传徒弟，今天交到林望手上。林望翻着谱页，旧墨味混着香料，像摸到了太爷爷的手。城东那块"庆和"匾，原来从头到尾，都在那里。'},
]

static func get_recipe(recipe_name: String) -> Dictionary:
	for r in RECIPES:
		if r["name"] == recipe_name:
			return r
	return {}
