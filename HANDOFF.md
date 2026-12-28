# HANDOFF — 订单 14978 · RIMEVIGIL 收尾交接

**接续状态：完成（待外层提交平台；本单不提交平台、不调 ClawHunt/GitHub/飞书）。**
本目录是最终交付包内容；外层打包为 `b2_20261228_pm/14978_rimevigil_v1.zip`（zip 根 `14978/`）。
本单只写了 `b2_20261228_pm/14978/` 与同级 zip/sha；未读 token、未改其它订单/记忆。

## 1. 结果一览（全部是 VM 上真实执行；精确数见对应 JSON/log）

| 动作 | 结果 | 证据 |
|---|---|---|
| `tests/test_core.gd`（headless，152 断言） | **152/152 ok**，exit 0 | `logs/test_core.log` |
| `tests/test_scene.gd`（真 main.tscn + InputEvents，46 断言） | **46/46 ok**，exit 0 | `logs/test_scene.log` |
| `bash tests/run_all.sh`（以上 + starter smoke） | `ALL_SUITE_DONE ok`，exit 0 | `logs/run_all_console.log` |
| `verifier/verify.py --candidate reference`（STATIC+HARNESS+RENDER） | **ACCEPT** · 168/168（STATIC 17 / HARNESS 139 / RENDER 12）· exit 0 | `verifier/logs/verify_reference.json`、`logs/verify_reference_console.log` |
| `verify.py --candidate starter --skip-render` | **REJECT** · 15/19（STATIC 15/17、CONTRACT 0/1、HARNESS 0/1）· exit 1（无 arena_core.gd/规则/呈现脚本大小等） | `verifier/logs/verify_starter.json`、`logs/verify_starter_console.log` |
| 负例 `neg_no_overheat` 150/156 · `neg_boss_no_phase` 149/156 · `neg_dash_no_iframes` 150/156 · `neg_no_combo_bonus` 153/156（skip-render） | **全部 REJECT**，exit 1 | `verifier/logs/verify_neg_*.json`、`logs/verify_neg_*_console.log` |
| Xvfb + llvmpipe 实拍（`--scenario=full --capture-speed=2.5`） | **12 张 1280×720 PNG**、`CAPTURE_DONE shots=12`、exit 0、约 106 s | `renders/`、`renders/capture_manifest.json`、`logs/capture_vm.log` |
| 独立 verifier pilot 整局（自写 pilot，不读候选 autopilot） | **VICTORY** wave 9 · kills 158 · score 8872 · HP 59.4/150 · 227.07 s · grade A · boss_phases 2 · 8 upgrades · 8 clears · surges 19 · dashes 54 · reloads 54 · switches 50 | `verifier/logs/verify_reference.json → harness_notes.full_run` |
| 无输入（idle）整局 | **DEFEAT** 13.02 s · wave 1 · 0 kills · HP 0 | 同上 `idle_defeat_time=13.02`、`logs/capture_vm.log` 的 `11_defeat.png` 行 |
| 确定性 | 同种子+同 pilot 输入 15 s digest 两次相同；胜利后 `start_run()` 重放相同 | verifier FLOW 组（`verify_reference.json`） |
| starter 可启动 | headless `--quit-after 10` exit 0，打印 starter banner | `logs/starter_smoke.log` |

**诚实说明（必须一起交付 / 不可隐去）**

- 截图里的游玩/升级/Boss/胜利画面来自内置 **AUTO-PILOT**（捕获模式画面顶部有 `AUTO-PILOT CAPTURE` 标签，
  清单 `auto_pilot:true`）；不是真人。`11_defeat.png` 是**新开一局后完全不输入**的真实失败（13.0 s、wave 1、0 kill）；
  `12_retry_after_defeat.png` 是调用与 `R` 键相同的 `_begin_run()` 后 0.7 s 的真实第 1 波画面（HP 100 / kills 0 / score 0）。
- VM **没有声卡**：16 个 WAV 全部真实 `AudioStreamWAV.load_from_file()` 加载、`play()` 被调用（清单记 16 个流、
  >100 次播放调用；ALSA 失败回退 dummy 驱动是预期噪音），但**没有用耳朵验证过实际出声/延迟**。
- **没有真人试玩**。人工键鼠路径由 `tests/test_scene.gd` 的 46 条 InputEvent 断言覆盖；试玩评分卡见 `PLAYTEST_RUBRIC.md`。
- 难度只在 seed 14978 + 两种 autopilot 下调过（`CHANGES.md` §3 有 3 轮真实数字）；其他 seed 胜率未验证。
  没做：手柄/触屏/键位重绑/设置/存档/排行榜/多语言/导出二进制/Windows 与 macOS 实机/真实 GPU。

## 2. 关键数字

- 种子 `14978`；一局 9 波（8 普通 + Boss）；6 类普通敌人 + **THE HOARFATHER**（2500 HP，66%/33% 两处阶段切换，
  3 套弹幕组合，0.95 s 切换护盾清弹+召怪）；13 个可叠 2 层炉印，每波三选一；三武器共用 CORE HEAT 100 → 2.0 s OVERHEAT。
- 武器：PULSE 24 发/1.10 s/3.2 热/9 伤/0.12 s；SCATTER 6 发/1.50 s/17 热/7×5 弹丸/0.56 s；LANCE 4 发/1.90 s/21 热/46 伤/穿透 3/0.80 s。
- 冲刺 0.16 s @860px/s（无敌）· 冷却 1.25 s · 受击 i-frames 0.50 s；涌流 100 熵能 → 200px/70 伤/清 260px 弹/4 s FLARE（×1.5 伤害、cd×0.8）。
- 评分：首杀 skitter 11 → 连杀 12 …（`round(base×(1+0.1×min(combo,20)))`）；波清 +100×wave；Boss +500；评级 S≥11500&HP≥45、A≥8000、B≥4500。
- pilot 完整局：**victory，227.07 s，kills 158，score 8872，HP 59.4/150，grade A**；伤害承受 115.52；
  kills_by_kind：skitter 87 / archer 25 / bulwark 11 / weaver 11 / drifter 6 / stalker 17 / hoarfrost 1；shots 1050 / hits 877 / enemy_shots 1682。
- 负例：`neg_no_overheat`（HEAT 组挂，150/156）、`neg_boss_no_phase`（BOSS/FLOW 挂，149/156）、`neg_dash_no_iframes`（DASH+FLOW 挂，150/156）、
  `neg_no_combo_bonus`（SCORE 组挂，153/156）→ 全部 REJECT（详见各自 JSON 的 `ok/total` 与 FAIL 名称）。
- 耗时（实测）：verify reference `duration_s=129.09`（`harness_s=3.02`）；test_core 3.07 s；test_scene 1.00 s；捕获 `total_s=106.21`。
- 第一版 dash 负例曾仍 ACCEPT（冲刺无敌还有两处独立保证），已在 `CHANGES.md` §6 如实记录并修成真负例。

## 3. 目录速查

```
14978/
  README.md              入口：截图、结论、快速开始
  PROBLEM.md             原始需求 + 引擎无关模拟契约(§4) + 全部数值(§5–§6) + 流程/捕获 CLI(§7) + 验收矩阵(§8–§10)
  ENVIRONMENT.md         VM/Godot 4.8/Xvfb/llvmpipe 实测环境、命令、耗时、诚实局限
  RIGHTS.md              原创声明、AI 训练/评测/改写授权、第三方清单(Godot MIT 不随包)、可追溯性
  CHANGES.md             选题、实现顺序、3 轮调参真实数字、测试/UI 修复、负例
  HANDOFF.md             本文件
  PLAYTEST_RUBRIC.md     Agent 试玩：操作/任务 P1–P10(90) + V1–V2(10) / 阈值 / JSON 模板 / 最短路径
  SHA256SUMS.txt         全包哈希（除自身外所有文件；含 logs/renders/verifier 输出）
  reference/             project.godot main.tscn scripts/{arena_core.gd, main.gd, autopilot.gd} audio/16 WAV + PROVENANCE.txt
  starter/               project.godot main.tscn scripts/main.gd(占位壳) audio/16 WAV + PROVENANCE.txt README.md
  tests/                 test_core.gd(152) test_scene.gd(46) run_all.sh README.md
  verifier/              verify.py harness_core.gd README.md logs/(reference, starter, 4 负例的 json + harness/render/verify log)
  renders/               01_title … 12_retry_after_defeat.png + capture_manifest.json + README.md
  logs/                  test_core.log test_scene.log starter_smoke.log run_all_console.log capture_vm.log verify_*_console.log …
  tools/                 gen_audio.py probe_bot.gd vm_capture.sh vm_probe.sh vm_test.sh vm_full.sh package.py make_sha256sums.py
  variants/              make_variants.py（负例生成器；variants/generated/ 不入包）
  solver_pack/README.md  只给解题者 starter+PROBLEM 时的说明
```

## 4. 验收矩阵 → 证据（复核先看这 6 个）

| 验收要求 | 证据 |
|---|---|
| 参考可运行、可玩通 | `verifier/logs/verify_reference.json`（`verdict:"ACCEPT"`, `ok==total==168`）；`harness_notes.full_run.state=="victory"` |
| 起始工程是不完整可运行壳 | `starter/`（无 arena_core.gd）；`logs/starter_smoke.log`；`verifier/logs/verify_starter.json`（REJECT） |
| 可执行测试 | `logs/test_core.log` 末 `CORE_TESTS_DONE passed=152 failed=0`；`logs/test_scene.log` 末 `SCENE_TESTS_DONE passed=46 failed=0` |
| 真实渲染 ≥7 张 | `renders/` 12 张 PNG（1280×720，独立 PNG 解码 + 像素方差/调色板/唯一哈希检查） |
| 独立 verifier 有区分力 | `verify_reference.json` ACCEPT；`verify_starter.json` + 4 个 `verify_neg_*.json` REJECT |
| 来源/授权 | `RIGHTS.md`、`audio/PROVENANCE.txt`（含每文件 sha256）、`tools/gen_audio.py`、`SHA256SUMS.txt` |

## 5. 复核 / 重跑命令（VM 原样）

```bash
cd 14978
export GODOT_BIN=~/tools/godot48/Godot_v4.8-stable_linux.x86_64
bash tools/vm_full.sh        # tests→capture→verify reference→verify starter→4 负例（约 4–6 分钟）→ 末尾 VM_FULL_DONE rc=0
# 单独：
bash tests/run_all.sh
python3 verifier/verify.py --candidate reference --godot "$GODOT_BIN" --json verifier/logs/verify_reference.json --log-dir verifier/logs/reference
python3 verifier/verify.py --candidate starter --godot "$GODOT_BIN" --skip-render --json verifier/logs/verify_starter.json --log-dir verifier/logs/starter
bash tools/vm_capture.sh "$PWD" "$PWD/renders" 2.5 420
```
`vm_full.sh` 会覆盖 `renders/` 与 `verifier/logs/`（并生成 `variants/generated/`，它不入包）。
重跑后请 `python3 tools/make_sha256sums.py` 再 `python3 tools/package.py rimevigil v1`（见 `tools/package.py` 顶部说明；
zip 写到包目录上一级：`b2_20261228_pm/14978_rimevigil_v1.zip` + `.sha256`）。

## 6. 冻结时校验（最终 zip / 大小 / sha 见外层 `*_delivery` 记录或最终回复）

- zip 根目录：`14978/…`；排除 `.godot/`、`__pycache__/`、`_sync.tgz`、草稿 `_*.py/_*.log`、`variants/generated/`。
- 关键文件：`verifier/logs/verify_reference.json`（ACCEPT, 168/168）、`verify_starter.json`（REJECT）、
  `verify_neg_*.json`（4 个 REJECT）、`renders/` 12 PNG + `capture_manifest.json`、`logs/run_all_console.log`。
- 本包内全部路径为相对路径，无 token/凭据/个人数据；`SHA256SUMS.txt` 可 `sha256sum -c`（在包根执行）。
