# 14978 · RIMEVIGIL — The Last Hearth

**Godot 4.8 · 俯视角射击 · 专家 · 原创完整题包（原始需求 / 不完整 starter / 可玩 reference / 复现环境 / 独立 verifier / Agent 试玩 rubric / 改版与轨迹）**

> 你是最后一座地热炉的守夜人“引灯者”。极夜之下，霜裔（Frostborn）从冰架的四面八方涌来；
> 三把武器共用一条**核心过热**计量，冲刺穿过弹幕，把命中攒成熵能砸出**热能涌流（THERMAL SURGE）**，
> 八波之后，三阶段的**霜父 THE HOARFATHER** 亲自降临。
> 单局约 4 分钟（自动 pilot 实测 227.1 s），全流程 标题 → 9 波（8 普通波 + Boss 波）→ 结算 → 重开。

![title](renders/01_title.png)

## 立即玩（Godot 4.8；VM 实测命令）

```bash
G=~/tools/godot48/Godot_v4.8-stable_linux.x86_64
cd 14978
"$G" --path reference                                   # 有桌面：直接开窗口玩
# 无显示器（Xvfb + Mesa llvmpipe，已经实测）：
xvfb-run -a --server-args="-screen 0 1280x720x24" \
  env LIBGL_ALWAYS_SOFTWARE=1 "$G" --path reference \
  --rendering-method gl_compatibility --resolution 1280x720
```

**操作**：`WASD`/方向键 移动 · 鼠标 瞄准 · 按住左键 射击 · `1/2/3` 切枪 · `R` 装弹 · `Space` 冲刺（无敌帧）·
`Shift`/`E` 热能涌流（熵能满 100）· `Esc` 暂停（暂停时 `R` 重开、`Q` 回标题）· 标题 `Enter`/点击 开始 ·
升级界面 `1/2/3` 或点击卡牌 · 结算界面 `R` 重开、`Enter` 回标题。**按住开火会让核心过热，后果是 2 秒全武器哑火。**

## 本包实际测出的结果（不是声称）

| 动作（VM：Godot 4.8.stable.official.6b1d9928d，headless / Xvfb 1280x720x24 + llvmpipe） | 结果 | 证据 |
|---|---|---|
| `tests/test_core.gd`（纯逻辑，152 断言） | **152 / 152 ok**，exit 0 | `logs/test_core.log` |
| `tests/test_scene.gd`（真 main.tscn + `_input` 输入流，46 断言） | **46 / 46 ok**，exit 0 | `logs/test_scene.log` |
| `verifier/verify.py --candidate reference`（STATIC + 独立 HARNESS + 真渲染 RENDER） | **ACCEPT**，**168/168**，exit 0 | `verifier/logs/verify_reference.json` |
| `verifier/verify.py --candidate starter --skip-render` | **REJECT**（15/19；缺核心/规则/脚本） | `verifier/logs/verify_starter.json` |
| 3 个回归负例（去掉过热 / 去掉 Boss 阶段 / 去掉冲刺无敌 / 去连击计分） | **全部 REJECT** | `verifier/logs/verify_negative_*.json` |
| 真实 Xvfb+llvmpipe 捕获（`--scenario=full --capture-speed=2.5`） | **12 张 1280×720 PNG**，`CAPTURE_DONE shots=12`，exit 0，耗时约 106 s | `renders/`, `logs/capture_vm.log` |
| 独立 verifier pilot（自写 bot，不读候选的 autopilot）整局 | **victory**：wave 9、kills 158、score 8872、HP 59.4/150、time 227.07 s、grade A、boss phases 2/2、8 次升级 | `verifier/logs/verify_reference.json` 的 `harness_notes.full_run` |
| 无输入（站着不动） | **defeat**：13.0 s、wave 1、0 击杀、HP 0 | `logs/capture_vm.log` / `verifier/logs/verify_reference.json` |

**诚实边界**：所有游玩/升级/Boss/胜利截图都由内置 **AUTO-PILOT**（`--scenario=full`，画面有
`AUTO-PILOT CAPTURE` 标签）驱动，不是真人；`11_defeat` 是一次**新开局后完全不输入**的真实失败，
`12_retry_after_defeat` 是走与 `R` 键相同的 `_begin_run()` 路径后的第 1 波画面。VM 没有声卡，
16 个 WAV 均真实加载、`play()` 被调用（捕获清单记录 `audio_streams_loaded=16`、`audio_play_calls>100`），
但**没有用耳朵验证过出声/延迟**。没有真人试玩；人工路径由 `tests/test_scene.gd` 的 46 条
真实 `InputEvent` 路径断言 + `PLAYTEST_RUBRIC.md` 覆盖。详见 `CHANGES.md` / `HANDOFF.md` 的局限一节。

## 12 张真实 1280×720 截图（`renders/`）

| | | |
|---|---|---|
| ![title](renders/01_title.png) 标题 | ![wave1](renders/02_wave1_combat.png) 第 1 波 | ![upgrade](renders/03_upgrade_screen.png) 升级三选一 |
| ![wave3](renders/04_wave3_combat.png) 第 3 波 | ![wave6](renders/05_wave6_combat.png) 第 6 波 | ![wave8](renders/06_wave8_swarm.png) 第 8 波围场 |
| ![boss1](renders/07_boss_phase1.png) 霜父 阶段 I | ![boss2](renders/08_boss_phase2.png) 阶段 II（旋转弹幕） | ![boss3](renders/09_boss_phase3.png) 阶段 III |
| ![victory](renders/10_victory.png) 胜利/评级 | ![defeat](renders/11_defeat.png) 失败 | ![retry](renders/12_retry_after_defeat.png) 失败后重开 |

截图清单与每次捕获的实时状态（state/wave/phase/t/hp/score/kills）在 `renders/capture_manifest.json`
与 `logs/capture_vm.log`。全部为 Godot viewport 的 `get_image().save_png()` 原始输出，未后期处理。

## 目录速查

```
14978/
  README.md PROBLEM.md ENVIRONMENT.md RIGHTS.md CHANGES.md HANDOFF.md PLAYTEST_RUBRIC.md SHA256SUMS.txt
  reference/     完整可玩 Godot 4.8 工程（project.godot, main.tscn, scripts/{arena_core,main,autopilot}.gd, audio/）
  starter/       故意不完整但能启动的壳（project.godot, main.tscn, scripts/main.gd, audio/, README.md）
  tests/         test_core.gd(152) test_scene.gd(46) run_all.sh README.md
  verifier/      verify.py + harness_core.gd（独立 oracle + 独立 pilot）+ logs/（reference/starter/负例的 JSON 与原始日志）
  renders/       12 张 1280x720 真实 PNG + capture_manifest.json + README.md
  logs/          test_core / test_scene / starter_smoke / capture_vm / verifier 控制台原始日志
  tools/         gen_audio.py, probe_bot.gd, vm_*.sh, package.py
  variants/      make_variants.py（回归负例生成器；负例本体不入包，日志在 verifier/logs/）
  solver_pack/   README.md（只给解题者 starter 时的打包说明）
```

## 原创性与题目区分

- 主题/系统/标题均为本单原创：**RIMEVIGIL**（极地地热炉、霜裔、引灯者、热能涌流 / 核心过热共用风险计量 /
  熵能连击 / 三阶段霜父）。与同批 14974 **VESPER DRIFT**（5 波竞技场 + field mods、无共用过热/熵能涌流/三阶段 Boss）
  与 15002 **HELIOFAULT**（日蚀节奏游戏）在题材、标题、系统与代码上均无复用；14977 若同为俯视角射击，标题/题材/系统路径不同。
- 全部代码、程序化美术（运行时 `_draw` 矢量绘制）与 16 个 WAV（`tools/gen_audio.py` 纯标准库合成）为本单新写；
  唯一外部依赖是 **Godot Engine**（MIT，不随包分发）。没有图片/字体/采样/插件/网络。详见 `RIGHTS.md`。
- 种子固定 `14978`；同种子同输入逻辑确定（verifier 校验 15 s 前缀 digest 一致）。

## 复现（最短路径）

```bash
# 1) VM/本机：引擎路径按实际改
GODOT=~/tools/godot48/Godot_v4.8-stable_linux.x86_64
cd 14978
bash tests/run_all.sh                       # test_core + test_scene + starter smoke
python3 verifier/verify.py --candidate reference \
   --godot "$GODOT" --json verifier/logs/verify_reference.json --log-dir verifier/logs/reference
python3 verifier/verify.py --candidate starter --godot "$GODOT" --skip-render \
   --json verifier/logs/verify_starter.json --log-dir verifier/logs/starter
# 2) 重新生成截图（Xvfb + llvmpipe）
bash tools/vm_capture.sh "$PWD" "$PWD/renders" 2.5 420
```

完整命令、版本、耗时与限制见 `ENVIRONMENT.md`；验收契约与数值表见 `PROBLEM.md`；
Agent 试玩评分卡见 `PLAYTEST_RUBRIC.md`；交接状态见 `HANDOFF.md`。
