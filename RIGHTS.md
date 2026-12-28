# RIGHTS — 订单 14978 · RIMEVIGIL

## 1. 声明

本包（`14978/`）内除 **Godot Engine** 的引用外，全部内容均为本单**原创新写**，生成日期 2026-12-28：

- 游戏设计、题面、全部 GDScript 源码（`reference/`、`starter/`、`tests/`、`verifier/`、`tools/`、`variants/`）；
- 全部程序化美术（运行时 `_draw` 矢量图形；无任何图片/贴图/字体/图标文件）；
- 全部 16 个 WAV 音效/音乐（`tools/gen_audio.py` 用 Python 标准库从正弦/锯齿/噪声**数学合成**，无采样）；
- 全部文档、截图（Godot viewport 原始输出）、日志与测试。

**授权**：© 2026，为订单 14978 制作。本包内容（代码、美术、音频、文档、测试、截图）
授权用于 **AI 模型训练、评测与基准数据采集**，并**允许任意改写、加工、再分发**，无需署名；
请保留本 `RIGHTS.md` 与 `audio/PROVENANCE.txt` 作为来源记录。按“现状”提供，不附带任何明示或
暗示担保。

## 2. 第三方内容清单

| 名称 | 用途 | 许可 | 是否随包分发 |
|---|---|---|---|
| **Godot Engine 4.8.stable** | 运行 reference / starter / 测试 | MIT — https://godotengine.org/license | **否**（只引用版本号与官方二进制路径；请自行从 godotengine.org 下载） |
| Godot 内置默认字体 `ThemeDB.fallback_font` | 游戏内文字（运行时由引擎提供） | 引擎自带（MIT 覆盖的引擎资源） | **否**（不打包任何字体文件；系统/引擎字体在运行时使用） |

没有其他第三方库、插件、GDExtension、素材包、音频采样、字体、图标、服务或数据。
**没有网络请求、没有账号、没有遥测、没有凭据/token、没有真实生产数据、没有个人隐私数据。**

## 3. 素材来源与可追溯性

- **音频**：`audio/PROVENANCE.txt` 记录 16 个 WAV 的生成器（`tools/gen_audio.py` 的 sha256）、参数化格式
  （mono / 22050 Hz / 16-bit PCM）、每个文件的 SHA-256。该脚本只用 `wave, math, random, struct`，
  重新运行 `python3 tools/gen_audio.py <out_dir>` 可逐字节重现（确定性随机种子 11..131、14978）。
- **美术**：`reference/scripts/main.gd` 中 `_draw_*` 函数即全部素材；无外部文件。截图是运行结果的原始记录。
- **代码**：`reference/scripts/arena_core.gd`（规则/纯逻辑）、`main.gd`（呈现/输入/捕获）、
  `autopilot.gd`（自动 pilot）与 `starter/` 的占位壳。
- **数据**：无外部数据集；波次/升级/敌人表直接写在 `arena_core.gd` 的常量里（见 `PROBLEM.md` §5–§6）。
- **验证**：`SHA256SUMS.txt` 列出本包除自身外所有文件的 SHA-256；`verifier/logs/`、`logs/` 为原始运行输出。

## 4. 与其它订单的区分 / 非复用

- 14974 `VESPER DRIFT`：5 波竞技场 + field mods + 4 类普通敌人 + 单阶段 Boss；无共用核心过热、
  无熵能涌流/FLARE、无三阶段 Boss、无 13 炉印三选一。本包 `RIMEVIGIL` 的标题、极地地热炉题材、
  6 类敌人 AI（霜织者霜区、漂移者自爆、潜行者闪现突刺…）、武器/热量/熵能/升级系统与全部代码均新写。
- 15002 `HELIOFAULT`：日蚀节奏游戏（音符/谱面/判定），与本包俯视角射击无共享代码/资产。
- 14977（若同为俯视角射击）：本包使用独特的标题 `RIMEVIGIL / THE LAST HEARTH`、极地冰架与地热炉
  主题、霜裔与三阶段霜父；未复用任何其它订单的文件。

## 5. 合规自查

- 无真实生产数据、有效凭证、个人隐私：包内无用户名、邮箱、IP、token、密钥、设备信息；
  VM 的 SSH 运维信息**不在**任何交付文件中（文档只写 `~/tools/...` 这类路径）。
- 网络：所有代码无 HTTP/socket/OS.execute；`verify.py` 静态检查 `FORBIDDEN_GD` 逐条扫描 `.gd`。
- 引用外部引擎名与 MIT 许可属名义性引用；引擎二进制不随包分发，避免再分发许可混用。
- 截图/日志里的 “AUTO-PILOT CAPTURE” 明确标注自动 pilot，不冒称真人试玩。
