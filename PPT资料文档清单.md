# 《味道》作品介绍 PPT · 资料文档清单

> 本清单列出制作 / 复刻《味道》作品介绍 PPT 所需的全部源文件，含路径、类型、提供要点，以及对应到 PPT 的哪一页。配套生成规格见 `PPT制作Prompt.md`。

## 一、文案主副本（幻灯片文字以此为准）

| 文档 | 路径 | 提供要点 | 对应页 |
|------|------|---------|--------|
| 作品说明（Hackathon 提交用） | `D:\ciny2312\厨艺\作品说明.md` | 标题《味道》/ 描述（背景·玩法·亮点）/ AI 使用说明（游戏内＋开发侧）全部权威文案 | 全部页（主副本） |

## 二、设计文档（玩法 / 数值 / 剧情权威源）

| 文档 | 路径 | 提供要点 | 对应页 |
|------|------|---------|--------|
| 主 GDD | `D:\ciny2312\厨艺\design\gdd\GDD.md` | 概述 / MDA / 3 大设计支柱 / 核心循环图 / 属性系统 / 7 道菜品标准值 / 满意度公式 D-T-D' / 12 轮预算 / 主线四幕双结局 / 日常事件索引 / 支线与成就索引 | 3, 4, 5, 6 |
| 顾客系统 | `D:\ciny2312\厨艺\design\gdd\customer-system.md` | 四维口味（-2~+2）/ 暗示语句模板 / 6 类背景故事模板 / 顾客描述生成规则 | 4 |
| 日常事件库 | `D:\ciny2312\厨艺\design\gdd\daily-events.md` | 8 个日常事件（A~H）触发条件与机制 | 5 |
| 支线剧情 | `D:\ciny2312\厨艺\design\gdd\side-quests.md` | 支线一厨艺大赛（三轮制、隐藏菜谱水煮肉片）/ 支线二李师傅（剁椒鱼头、亲情线） | 5 |
| 成就系统 | `D:\ciny2312\厨艺\design\gdd\achievements.md` | 12 个成就（名望/剧情/厨艺/经营/社交/里程碑）与解锁条件 | 5 |
| 叙事规格 | `D:\ciny2312\厨艺\docs\narrative-design-spec.md` | 主线推理链（钱老味觉退化）/ 角色声线（林望·程海·钱老·李师傅）/ 主题收束（守艺 vs 变通） | 3, 6 |

## 三、架构与技术文档（AI 与实现侧）

| 文档 | 路径 | 提供要点 | 对应页 |
|------|------|---------|--------|
| 核心循环规格 | `D:\ciny2312\厨艺\docs\architecture\core-loop-spec.md` | 核心循环完整数据流与接口 | 4 |
| AI 对话 ADR | `D:\ciny2312\厨艺\docs\architecture\adr\adr-001-ai-dialogue.md` | AI 对话接入方案 / 超时与 Mock 降级策略 | 7 |
| 轮次预算 ADR | `D:\ciny2312\厨艺\docs\architecture\adr\adr-002-round-budget.md` | 每日 12 轮预算的依据与权衡 | 4 |
| 提示词工程 | `D:\ciny2312\厨艺\docs\architecture\prompt-engineering.md` | 顾客对话 System Prompt 设计 / 人设注入 | 7 |
| 架构文档 | `D:\ciny2312\厨艺\docs\architecture\architecture.md` | 技术栈 / 模块划分 / 数据流（注：文档写 Vue 版，代码已迁 Godot，以代码为准） | 2, 7 |
| AI 实现代码 | `D:\ciny2312\厨艺\godot\scripts\services\AIService.gd` | 实际落地的 DeepSeek(deepseek-chat) 直连 ＋ 硬编码 key ＋ Mock 降级；对话/餐后反应/外貌三处调 AI | 7 |

## 四、美术与音频资料

| 文档 / 素材 | 路径 | 提供要点 | 对应页 |
|------|------|---------|--------|
| 美术技术规格 | `D:\ciny2312\厨艺\docs\art\art-tech-spec.md` | 美术风格（手绘水彩、暖色调、温情）/ 资产预算 / 命名规范 | 视觉系统参考 |
| 美术交接概览 | `D:\ciny2312\厨艺\overview_art.md` | 美术方向总览 | 视觉系统参考 |
| 资产概览 | `D:\ciny2312\厨艺\overview_art_assets.md` | 已有美术资产清单 | 视觉系统参考 |
| BGM 方向 | `D:\ciny2312\厨艺\docs\audio\theme-universal.md` | 泛用主题曲 Suno 生成 Prompt / 导出压缩规格（96kbps Ogg） | 7（音频侧） |
| 封面素材（必用） | `D:\ciny2312\厨艺\作品海报.png` | 16:9 游戏海报，作 PPT 第 1 页全幅封面 | 1 |

## 五、可选补充素材

| 素材 | 路径 | 说明 |
|------|------|------|
| 游戏内截图 | `godot/assets/images/scene-*`、`character-*`、`dish-*` | 如需在第 3/4 页插入场景图或菜品图，可取自美术资产目录（当前由 AI 水彩图占位） |
| 上线地址 | `https://qinghelou-kitchen-xxxx.edgeone.cool` | 第 8 页可放二维码/链接（上线后补全） |

---

### 使用说明
1. 先读 `作品说明.md` 拿到全部幻灯片文案。
2. 玩法 / 数值 / 剧情细节以第二节设计文档核对（尤其 12 轮、满意度公式、双结局）。
3. AI 相关页以第三节（adr-001 / prompt-engineering / AIService.gd）核对实现细节，避免照搬架构文档的 Vue 版描述。
4. 按 `PPT制作Prompt.md` 第 2、3 节排版与配色输出 `.pptx`。
