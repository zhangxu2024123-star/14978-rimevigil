# ENVIRONMENT — 订单 14978 · RIMEVIGIL 可复现环境

## 1. 实测环境（canonical evidence run）

| 项 | 值 |
|---|---|
| 引擎 | **Godot 4.8.stable.official.6b1d9928d**（`--version` 原样） |
| 引擎路径（VM） | `/home/ops/tools/godot48/Godot_v4.8-stable_linux.x86_64`（外层运维提供，不随包分发） |
| 主机 | Linux 5.15.0-78-generic x86_64 · Ubuntu 22.04 · 8 vCPU · 16 GB RAM |
| 显示（真实渲染） | `Xvfb` + `xvfb-run -a --server-args="-screen 0 1280x720x24"`；Mesa **llvmpipe**（`LIBGL_ALWAYS_SOFTWARE=1`，`--rendering-method gl_compatibility`） |
| 音频 | VM **无** ALSA 设备：Godot 打印 ALSA 错误并回退 dummy 驱动；`AudioStreamWAV.load_from_file()` 仍真实加载 16 个 WAV，`play()` 调用成功（见 `renders/capture_manifest.json` 的 `audio_streams_loaded` / `audio_play_calls`） |
| Python | 3.10.12（verifier / 工具只用标准库） |
| 工程编辑区 | Windows 10/11 x64 + DSH workspace；Godot 测试全部在 VM 上跑 |
| 网络 | 运行时与验收**不需要**网络；代码无网络 API（STATIC 检查） |
| 字体 | 游戏内文字全为 ASCII，运行时用 `ThemeDB.fallback_font`（引擎自带），不打包字体 |

> 交付文件不含任何凭证、token、内网地址或个人信息。SSH 运维属外层流程，不在包中。

## 2. 依赖与安装

- **Godot 4.8 stable**（标准版，无需 .NET/Mono/C#；GL Compatibility）。
  Linux：下载 `Godot_v4.8-stable_linux.x86_64`，`chmod +x`；Windows：`Godot_v4.8-stable_win64.exe`。
  包内不包含引擎二进制（MIT，见 `RIGHTS.md`）。
- **不需要** `--import`/资源导入：WAV 运行时 `AudioStreamWAV.load_from_file()` 读取；没有 PNG/字体/场景资源缓存。
- 无 pip/npm 包；无插件/GDExtension；无 GPU（llvmpipe 软件 GL 即可）。
- `bash` 仅用于 `tests/run_all.sh` 与 `tools/vm_*.sh`（Windows 可用 Git Bash / WSL）。
- RENDER 组需要 `xvfb-run` + Xvfb（Ubuntu: `apt install xvfb`）；没有 Xvfb 的机器加 `--skip-render`
  （只跑 STATIC + HARNESS；本包 canonical 证据包含 RENDER）。

## 3. 运行命令

### 3.1 游玩

```bash
GODOT=~/tools/godot48/Godot_v4.8-stable_linux.x86_64
cd 14978
"$GODOT" --path reference            # 有桌面：直接窗口玩（1280x720）
# 无显示器 / 纯逻辑快速启动：
"$GODOT" --headless --path reference --quit-after 30
# Xvfb + 软件 GL（真实渲染）
xvfb-run -a --server-args="-screen 0 1280x720x24" \
  env LIBGL_ALWAYS_SOFTWARE=1 "$GODOT" --path reference \
  --rendering-method gl_compatibility --resolution 1280x720
```

### 3.2 无头测试（headless，exit 0 才算过）

```bash
"$GODOT" --headless --path reference --script "$PWD/tests/test_core.gd"   # 152 assertions
"$GODOT" --headless --path reference --script "$PWD/tests/test_scene.gd"  # 46 assertions
"$GODOT" --headless --path starter --quit-after 10                        # starter smoke（占位壳）
bash tests/run_all.sh                                                     # 以上全部
```

### 3.3 真实渲染取证（Xvfb + llvmpipe）

```bash
bash tools/vm_capture.sh "$PWD" "$PWD/renders" 2.5 420
# 等价于：
xvfb-run -a --server-args="-screen 0 1280x720x24" env LIBGL_ALWAYS_SOFTWARE=1 \
  "$GODOT" --path reference --rendering-method gl_compatibility --resolution 1280x720 -- \
  --capture-dir="$PWD/renders" --scenario=full --capture-speed=2.5
# 期望末尾：CAPTURE_DONE shots=12 ...  退出码 0；renders/ 12 张 1280x720 PNG + capture_manifest.json
```

`--capture-speed=2.5` 只表示每个渲染帧最多跑 2.5× 的逻辑步（固定 1/60 步长，上限 12 步/帧）；不是改游戏速度/无敌。

### 3.4 独立验收

```bash
python3 verifier/verify.py --candidate reference --godot "$GODOT" \
  --json verifier/logs/verify_reference.json --log-dir verifier/logs/reference
# -> verdict=ACCEPT（STATIC 17 + HARNESS 139 + RENDER 12 = 168 checks），exit 0

python3 verifier/verify.py --candidate starter --godot "$GODOT" --skip-render \
  --json verifier/logs/verify_starter.json --log-dir verifier/logs/starter
# -> verdict=REJECT（缺少 arena_core.gd / 规则脚本），exit 1

# 回归负例（先由 variants/make_variants.py 生成到 variants/generated/）
python3 variants/make_variants.py variants/generated
for v in neg_no_overheat neg_boss_no_phase neg_dash_no_iframes neg_no_combo_bonus; do
  python3 verifier/verify.py --candidate "variants/generated/$v" --godot "$GODOT" --skip-render \
    --json "verifier/logs/verify_$v.json" --log-dir "verifier/logs/$v"
done   # 每个都 REJECT（exit 1）
```

`tools/vm_full.sh` 把 3.2–3.4 全部串起来（canonical 证据流水线；`VM_FULL_DONE rc=0`）。

## 4. 可复现性

- 模拟是**纯逻辑确定性**：固定 `STEP=1/60`，输入仅通过 `input` 字典，RNG 为 `RandomNumberGenerator` 且 `start_run(seed)`
  重置种子=14978；无 wall-clock、无 `randf()` 全局、无网络/文件时序。`verifier` 校验：同种子同 pilot 输入跑 15 s，
  `digest()`（sha256(JSON(snapshot))）逐字符相同；`start_run()` 重开后再次相同。
- 独立 verifier 的 pilot（`harness_core.gd` 内，自写，不加载候选 `autopilot.gd`）整局结果：
  **victory, wave 9, kills 158, score 8872, HP 59.4/150, time 227.07 s, grade A, boss phases 2, upgrades 8, wave_clears 8**。
  这些数在 `verifier/logs/verify_reference.json → harness_notes.full_run`。
- 真实渲染截图在固定逻辑状态下触发（wave/time/phase 条件），帧率只影响截图时刻 ±1 帧与非逻辑粒子/雪的位置；
  逻辑结果与 headless 测试一致（同一核心）。不要求逐像素可重复。
- 已知环境差异：无声卡 VM 不能“听”音频；ALSA 报错与 dummy driver 属预期噪音；headless 下没有真实像素输出
  （截图只在 Xvfb 下）；Windows 上跑 RENDER 需 Xvfb 等价物或 `--skip-render`。

## 5. 资源 / 时长（VM 实测）

| 步骤 | 耗时 / 备注 |
|---|---|
| `tests/test_core.gd`（152 断言，含整局 pilot、两遍 20 s 前缀） | **3.07 s**（实测，headless） |
| `tests/test_scene.gd`（46 断言，真 main.tscn；手动 1/60 tick） | **1.00 s**（实测） |
| `starter` smoke | < 2 s |
| `verify.py` harness（139 检查，含独立 pilot 整局 + 前缀）× 1 | **3.02 s**（实测 `harness_s`） |
| RENDER（Xvfb+llvmpipe 捕获 12 张，speed 2.5） | **约 106 s**（实测 `CAPTURE_DONE … total_s=106.21`） |
| 完整 `verify.py --candidate reference`（STATIC+HARNESS+RENDER） | **129.1 s**（实测 report `duration_s`；harness 3.02 s + 渲染约 127 s） |
| `tools/vm_full.sh`（全部 + 4 负例） | 约 4–6 分钟（tests 4 s + capture 106 s + verify ref 130 s + starter/负例各约 3–4 s） |

磁盘：包约 3–4 MB（不含 `.godot` 缓存）；verifier 临时复制 ~2 MB；截图约 1.3 MB。

## 6. 已验证 / 未验证（诚实清单）

**已验证（有原始日志/JSON/PNG）**：test_core 152/152；test_scene 46/46；starter 可启动；verifier reference ACCEPT、
starter REJECT、4 个负例 REJECT；12 张 1280×720 真实 PNG（含标题、多波、升级、Boss 三阶段、胜利、失败、重开）；
独立 pilot 整局胜利；无输入失败；暂停/重开/升级键鼠路径（test_scene）；确定性 digest；静态无网络/无预置图片/无字体文件；
16 个 WAV 加载 + >100 次播放调用（清单）；pilot 全过程 stats（shots/hits/reloads/surges/dashes/switches）。

**未验证 / 局限**：
- 没有真人实际试玩/听音；VM 无声卡，无法确认实际出声与延迟（只验证加载/播放调用/清单计数）。
- 只有一台 VM 的 llvmpipe 渲染；没有 Windows/macOS/真实 GPU 实机运行截图。
- 没有手柄、触屏、键位重绑定、设置菜单、存档、排行榜、多语言；没有导出独立二进制（用 Godot 编辑器/CLI 运行）。
- 难度只按 seed 14978 + 两种 autopilot（参考与 verifier）调过；其他 seed 的胜率未逐一验证。
- 截图中的游玩/升级/Boss/胜利由内置 **AUTO-PILOT** 产生（画面有 `AUTO-PILOT CAPTURE` 标签）；失败图是真实
  “无输入新开局”；重开走与 `R` 键相同函数。不是人玩。
- `.godot/`、`__pycache__` 等缓存不入包；如果先在编辑器打开工程，Godot 可能重新生成 `.godot/`。
