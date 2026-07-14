# 庆和楼 · Qinghelou

> 一款基于 **Godot 4** 的**烹饪经营 + 叙事**游戏。玩家扮演年轻厨师 **林望**，接手濒临关张的老字号「庆和楼」，通过做菜、与形形色色的顾客交流（部分顾客由 AI 实时对话驱动）、推进主线与支线剧情，一步步重振家业。

---

## ✨ 特色

- **做菜即玩法**：每道菜有口味档案，玩家通过调整烹饪参数影响顾客满意度。
- **AI 顾客对话**：基于 DeepSeek API 的顾客人设系统（`persona card`），成年顾客语气自然、背景各异，告别"娃娃腔 / 诗化比喻"。
- **视觉小说式叙事**：剧情节点驱动，立绘 / 场景 / 菜品图随剧情切换。
- **流畅的候客体验**：接待顾客采用非阻塞生成 + 场景化衔接语，告别"点完卡半天"。
- **数据 / 信号驱动架构**：Autoload 单例（EventBus、PlayerManager、GameManager、CustomerManager、RecipeManager、StoryManager）解耦各系统。

---

## 🧱 技术栈

| 维度 | 选型 |
|------|------|
| 引擎 | Godot 4.7 |
| 语言 | GDScript |
| 架构 | 信号驱动 + 数据驱动；Autoload 单例 |
| AI | DeepSeek API（顾客对话 / 反应 / 描述生成，含 Mock 降级兜底） |
| Web 部署 | EdgeOne Pages（gzip wasm，单文件 ≤ 25MB） |
| 目标平台 | Windows 桌面 / Web |

---

## 📁 目录结构

```
.
├── godot/                 # Godot 工程根（用 Godot 打开这里的 project.godot）
│   ├── project.godot
│   ├── export_presets.cfg # Web 导出预设
│   ├── assets/            # 图片 / 字体 / 音频
│   ├── scenes/
│   └── scripts/          # GDScript：Main + services + autoload 单例 + data
├── design/                # 游戏设计文档（GDD、系统拆解、数值）
├── docs/                  # 架构 ADR、叙事 / 美术 / 音频规格、AI 人设草案
├── tools/                 # 辅助脚本（如引号安全校验）
└── web_export/           # Web 构建产物（已 gitignore，部署用）
```

> `src/`、`node_modules/`、`dist/` 为早期 Vue 原型残留，已不再维护。

---

## 🚀 本地运行

1. 安装 [Godot 4.7](https://godotengine.org/)（stable 版）。
2. 用 Godot 打开 `godot/project.godot`。
3. 按 `F5` 运行；或选择 `Web` 预设导出。

### AI 对话配置（可选）

内置 `AIService` 默认带一个可用的 DeepSeek key（5 秒超时 + Mock 降级）。
如需替换为自己的 key：编辑 `godot/scripts/services/AIService.gd` 顶部的 `DEFAULT_API_KEY`，
或在 `.env` 中配置（`.env` 已被 gitignore，不会入库）。

---

## 🌐 Web 导出与部署

构建产物位于 `web_export/`（已 gitignore）：

```bash
# 1. Godot headless 导出
Godot.exe --path godot --export-release "Web" web_export/index.html

# 2. 压缩 wasm（EdgeOne 需声明 Content-Encoding: gzip）
gzip -9 web_export/index.wasm && mv web_export/index.wasm.gz web_export/index.wasm

# 3. 部署到 EdgeOne Pages
edgeone pages deploy ./web_export -n qinghelou-kitchen
```

---

## 📝 文档索引

- `design/` — 游戏设计文档（GDD、系统拆解、数值分析）
- `docs/` — 架构决策记录（ADR）、美术圣经、音频规格、AI 顾客人设 MVP 草案

---

## ⚠️ 已知事项

- **字体**：Web 导出必须把楷体全字集打进包（禁止 `SystemFont`，否则中文乱码），且**禁止字体子集化**（AI / 玩家输入任意中文）。
- **单文件 25MB 限制**：wasm 经 `gzip -9` 物理压缩 + `edgeone.json` 声明解压；纹理走有损 WebP 压 pck。
- 源码改动以 `godot/scripts/` 为准；设计文档可能滞后于实现，重大机制以代码为准。

---

## 📜 许可

详见仓库 `LICENSE`（待补充）。
