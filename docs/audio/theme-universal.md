# 《庆和楼》全游戏泛用主题曲 · 占位 BGM 规格

> 音频总监：阮和鸣（Hemo Ruan） · 引擎 Godot 4.7 / Web 导出
> 单包硬限 25MB，音频总预算 ~6MB · 定位：临时占位、严格控体积、安全的中性温暖签名曲

## 1. Suno 生成 Prompt（英文）

**Style（风格框）：**
```
Chinese folk, warm cozy everyday home-style, neighborhood market (市井) life atmosphere, intimate and healing, solo guzheng (古筝) main melody with dizi (竹笛) gentle accents, soft piano pad bed, very light wood-block percussion, plenty of negative space (留白), relaxed warm slightly cheerful, 92-100 BPM, clean intimate mix, instrumental, no vocals, loopable seamless loop, no edm, no electronic, no distortion, no sudden drops, subtle room reverb
```

**Lyrics（歌词框）：**
```
[Instrumental]
```

**Tags（若客户端支持 meta 标签，一并贴入）：**
```
chinese folk, guzheng, dizi, piano, wood percussion, warm, cozy, healing, instrumental, ambient, lo-fi, peaceful, cafe, everyday life, 96 bpm, seamless loop
```

> 说明：Suno 当前版本用「风格框 + 歌词框」而非 `--style` 标志；把 `tags:` 行视为 `--style instrumental` 类后缀的等价物即可。`[Instrumental]` 是强制无人声的关键词，务必保留。把 `92-100 BPM` 写进风格框可约束速度，防止生成偏快舞曲跑偏到 edm。

## 2. Udio 备选 Prompt（英文）

Udio 的 prompt 框更偏自然语言描述，歌词框写 `Instrumental` 即可触发纯音乐：

**Prompt（风格框）：**
```
A warm, cozy Chinese home-style instrumental track. Led by a solo guzheng melody with gentle dizi (bamboo flute) accents, a soft piano pad underneath, and very light wood-block percussion. Neighborhood market everyday-life atmosphere, lots of negative space, intimate and healing. Relaxed, warm, slightly cheerful. Around 92 to 100 BPM. Clean mix, no vocals, no edm, no distortion, seamless loopable.
```

**Lyrics（歌词框）：**
```
Instrumental
```

**Style tags（若界面支持）：**
```
chinese folk, guzheng, dizi, piano, warm, cozy, healing, instrumental, ambient, peaceful, loop
```

> 提示：Udio 对 `loopable` 的遵循不如 Suno 稳定，生成后务必在 DAW / ffmpeg 里做节拍对齐裁剪（见第 4 节），不要直接信任其自带循环。

## 3. 为什么是「泛用」

- **覆盖（安全中性、最高频）**：日常接待 / 店内经营循环、顾客对话垫底、做菜小游戏轻松背景、菜单与结算界面。
- **刻意不覆盖（留给后续单独制作）**：厨艺大赛（竞技紧张）、钱老双结局（强情绪转折）、博主探访（现代轻快小惊喜）。
- **一句话定位**：这首是「放松·偏欢快温暖」情绪地图中心偏右的**安全中性温暖签名曲**，不与任何强情绪场景打架，作为全游戏默认 BGM 占位最稳。

## 4. 导出 / 压缩规格（核心 · 控体积）

**目标**
- 生成后裁剪出一段干净的循环体，导出 **Ogg Vorbis**。
- 推荐循环长度：**~1:00–1:20（24–32 小节 @96 BPM / 4-4）**，节拍对齐、首尾相位对齐防爆音。
- bitrate：**96 kbps（Vorbis q≈3）**，**joint stereo**（保留轻微立体声宽度但比全立体声省体积；不要单声道，避免死板扁平）。

**预期文件大小（体积证明）**

| 循环体长度 | 96 kbps 估算 | 占 6MB 音频预算 | 占 25MB 单包 |
|---|---|---|---|
| 1:00（24 小节） | ~0.72 MB | ~12% | ~3% |
| 1:20（32 小节） | ~0.96 MB | ~16% | ~4% |
| 1:30（36 小节） | ~1.08 MB | ~18% | ~4% |
| 2:00（48 小节） | ~1.44 MB | ~24% | ~6% |

> 要稳守 1.0 MB 内，建议取 **~1:00–1:20（24–32 小节）**；若坚持 1:30+，文件约 1.1–1.4 MB，仍远低于预算。无论哪种，都仅占单包 25MB 的 3–6%，远未触线。

**可直接复制执行的 ffmpeg 命令**

先把 Suno / Udio 下载的 `input.mp3`（或 `.wav`）转成目标 Ogg：

```bash
# 若系统无 ffmpeg，先安装：
#   macOS:    brew install ffmpeg
#   Ubuntu:   sudo apt install ffmpeg
#   Windows:  winget install ffmpeg   （或 choco install ffmpeg）

# 核心转换（96 kbps, 44.1kHz, joint stereo）
ffmpeg -i input.mp3 -c:a libvorbis -b:a 96k -ar 44100 -joint_stereo 1 output.ogg
```

如需**一步完成「裁剪 + 转换」**（示例：取第 30 秒起到第 110 秒，约 1:20 循环体；请按实际节拍边界替换 `-ss` / `-to`）：

```bash
# 先量出节拍对齐的起止时间（建议 8 小节整数倍），再裁
ffmpeg -i input.mp3 -ss 00:00:30 -to 00:01:50 -c:a libvorbis -b:a 96k -ar 44100 -joint_stereo 1 bgm_theme_universal.ogg
```

> 也可改用 Vorbis 质量模式替代固定码率（q3≈110 kbps 浮动，体积更稳）：
> `ffmpeg -i input.mp3 -c:a libvorbis -q:a 3 -ar 44100 -joint_stereo 1 output.ogg`
> 注：joint stereo 本就是 libvorbis 默认模式，显式写出只为可读性，即使省略也生效。

**Loop 点建议**
- 在 DAW（或先用 `ffmpeg -ss/-to` 粗裁）把循环体裁到 **8 小节整数倍**边界，确保首尾拍点对齐。
- 首尾做**相位 / 淡变对齐**（几毫秒交叉淡入淡出或零交叉裁剪），防爆音与循环接缝。
- 进 Godot 后开启循环：
  ```gdscript
  var stream := load("res://assets/audio/bgm_theme_universal.ogg") as AudioStreamOGGVorbis
  stream.loop = true
  stream.loop_offset = 0.0   # 若裁剪后留有前导静音，设到首个有效拍点
  $AudioStreamPlayer.stream = stream
  $AudioStreamPlayer.play()
  ```

## 5. 接入提示（给主理人 / 程基岩）

- **文件命名**：`res://assets/audio/bgm_theme_universal.ogg`
- **播放**：Godot 用 `AudioStreamPlayer`（背景乐建议挂在常驻节点 / 自动加载单例，避免场景切换中断）。
- **默认挂载**：作为全游戏默认 BGM，覆盖上述「泛用」场景；界面 / 对话 / 做菜小游戏均复用同一 loop，无需多份文件。
- **后续切换**：等「厨艺大赛 / 钱老双结局 / 博主探访」专属曲做好后，再用 `AudioStreamPlayer.stream` 切换 + 短 crossfade 做场景化过渡；本占位曲届时降级为「无专属曲时的兜底」。
- **体积复核**：上线前用 `du -h res://assets/audio/` 确认本曲 ≤ ~1.5 MB，音频总目录仍 ≤ 6MB、单包仍 ≤ 25MB。
