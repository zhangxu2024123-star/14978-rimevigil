# CHANGES — 订单 14978 · RIMEVIGIL 设计改版 / 调参 / 修 bug 记录

按时间顺序记录真实的迭代（数字来自 VM 上 `tools/probe_bot.gd` 与 verifier 的实测输出；不是事后估计）。

## 1. 选题与原创性（避免同题）

- 同批 14974 是 **VESPER DRIFT**（5 波竞技场 + field mods + 中等），15002 是 **HELIOFAULT**（日蚀节奏）。
- 本单选极地题材 **RIMEVIGIL — The Last Hearth**：地热炉「炉心」守夜人 vs 霜裔；核心差异化系统：
  1. **三武器共用 CORE HEAT**（风险计量，OVERHEAT 2 s 全武器哑火）；
  2. **熵能 → THERMAL SURGE + FLARE**（清弹/清热/+伤害/射速）；
  3. **3 阶段霜父 Boss**（5 种弹幕 + 切换护盾清弹召怪）；
  4. **13 个可叠 2 层炉印** 3 选 1（含 `glass_cannon` 减血换伤害的风险收益）；
  5. 6 类敌人 AI：直冲/风筝蓄力/重甲环形/霜区+扇/自爆引信/闪现突刺。
- 标题、主题、全部代码与 16 个 WAV 均为本单新写；未复用 14974/15002 的任何文件。

## 2. 实现过程（真实的迭代顺序）

1. 写 `arena_core.gd`（~1300 行）：规则/常量/波次/升级/输入契约/`debug_*`/`snapshot/digest`。
2. 写 `autopilot.gd`（只读公共状态、只输出 input dict）→ `tools/probe_bot.gd` 整局心跳。
3. 写 `main.gd`（~1500 行程序化绘制 + HUD/升级/结算/暂停/捕获 CLI）。
4. 首次 Xvfb 捕获：12 张全成功，但发现 **bot 0 伤害通关** → 难度不足。
5. 调参 3 轮（§3）。
6. `tests/test_core.gd` 152 断言、`tests/test_scene.gd` 46 断言：按真实日志逐条修测试/规格（§4）。
7. `verifier/harness_core.gd`（独立 oracle+pilot）+ `verify.py`（STATIC/HARNESS/RENDER + PNG 解码统计）：
   在 VM 跑 reference ACCEPT / starter REJECT / 4 个负例 REJECT。
8. 生成 `renders/` 12 张 + 全部 logs；写文档、SHA256SUMS、zip。

初始抓到的实现 bug（已修）：
- `arena_core.gd::_spawn_pos()` 中 `x1/y0` 定义在 for 作用域内、循环外 `return` 用到 → **Parse Error**，probe 无输出挂起（后用 `timeout` + 日志定位）。
- `autopilot.gd` `var desire := cur` 无法从 Variant 推断类型 → 改 `var desire: int = cur`。
- 测试里把 `debug_spawn()` 返回的 int id 当 enemy dict 用（`fd.pos`）→ 改用位置变量。
- `flare_core` 测试忘了先 `apply_upgrade("flare_core")`。
- 退出后进程偶发 “2 ObjectDB instances leaked at exit” 警告（引擎，不影响退出码）。

## 3. 调参 3 轮（真实数字）

| 轮 | 改动 | probe（seed 14978，内置 pilot） | 结论 |
|---|---|---|---|
| **R0 初始** | 初版数值；boss 2400 HP；命中 i-frames 0.55；伤害成长 0.030/波 | **victory** 197.3 s · HP 100/100 · damage_taken **0** · kills 156 · score 9747 · shots 445 · surges 12 · dashes 25 · switches 126 · boss phases 2 | 太简单：pilot 零伤；S 阈值（14000）不可达 |
| **R1 过猛** | 敌人加速（skitter 118→128…）、archer 间隔 1.55→1.25、弹速 330→355；boss 2400→2800、弹速与环数↑；i-frames 0.55→0.45；dmg 成长→0.035 | **defeat** 261.9 s（Boss 阶段 3 中）· damage_taken **145.35** · kills 166（含 2 次相位切换，无 boss kill）· 8 波清完 | 太难：pilot 被 boss 拖死；同时发现 bot 武器策略太爱切枪（126→181 次，DPS 被切枪锁吃） |
| **R2 定稿** | boss HP 2500；i-frames 0.50；dmg 成长回 0.030；skitter 124 / stalker 84 / 部分弹速回退；**bot 改为保守切枪（PULSE 为主：<150px 散射、>440px 长枪、空匣才换）** | **victory** 227.07 s · HP **59.4/150** · damage_taken **115.52** · kills 158 · score **8872** · shots 1050 · hits 877 · enemy_shots 1682 · surges 19 · dashes 54 · reloads 54 · switches **50** · kills_by_kind skitter 87 / archer 25 / bulwark 11 / weaver 11 / drifter 6 / stalker 17 / hoarfrost 1 · boss phases 2 · upgrades 8 | 保留专家压力（会掉 115 血、用 54 次冲刺、19 次涌流），pilot 能过，评级 A |

- 评级阈值随之定稿：`S: score ≥ 11500 且 HP ≥ 45`；`A ≥ 8000`；`B ≥ 4500`；否则 C。R2 的 8872/59.4 → **A**。
- 保留的数值（见 `PROBLEM.md` §5–§6）：PULSE 24/1.10s/3.2 热、SCATTER 6/1.50s/17 热、LANCE 4/1.90s/21 热；
  冲刺 0.16 s / 1.25 s / 860 px/s；过热 2.0 s；冷却延迟 0.3 s、24/s；涌流 200/70/260；FLARE 4.0 s（×1.5 / cd×0.8）；
  连击 3.0 s、最多 ×3 倍率；波清 +100×wave、回 8 HP、回满弹匣。
- **确定性的意外发现**（已写进规格与测试）：从冷启动按住 PULSE 不是 32 发过热——24 发打空后装弹 1.1 s 期间降温 19.2，
  所以是第 **38** 发（第二匣第 14 发）过热；测试用 `heat=90` 的 4 发短探针 + 38 发长探针分别验证。
- i-frame 语义确认：无敌期间子弹**不消失、直接穿过**；如果它停在玩家身上，无敌结束后仍会命中（测试里先清弹再等 0.6 s）。
- 切枪锁 0.16 s 期间按下的切枪请求**被丢弃**（`edge.switch_to` 只活一步）；`tests/test_scene.gd` 等锁结束再按 1。

## 4. 测试 / verifier 修整（真实失败 → 修）

- `test_core.gd` 的移动探针最初在非沙盒里手动清空 `enemies/spawn_queue` → 触发了“波清 → upgrade”，移动只走 1 步（dx=4.2）：
  改用 `debug_sandbox`；move 用真实 `state=="combat"` 路径另有 test_scene 覆盖。
- 对角线断言误比 x 位移（应为总位移长度 89.1 vs 126 → 归一化后 126）。
- 过热断言初版写“32 发”，实测 38 发（见 §3）→ 改为 heat=90 短探针 + 38 发长探针。
- i-frame 测试因残留子弹在无敌结束后命中而 `hp=0` → 清弹后再等。
- `flare_core` 忘记 apply、`debug_spawn` 返回值误用 → 修。
- Boss 阶段 2 “2 s 内 >30 发”窗口含 0.95 s shift 护盾，实测 27 → 阈值改 >22；阶段 3 的 2 s 窗口实测 >45，严格大于阶段 2。
- `result_summary.time > 0.1` 的探针在 0.08 s 就击杀 1-HP boss → 改 ≥0。
- `test_scene.gd` 第一次 `key 1` 失败：切枪锁期间按键被丢弃（符合设计）→ 测试等 12 tick 再按。
- `main.gd` 源码出现 2 个非 ASCII 字符（`·`、`—`，HUD/标题文案）→ 全部替换为 ASCII（`|`、`-`），STATIC “ASCII-only” 由 FAIL→PASS。

## 5. 界面/呈现改版（从截图里看到并修的）

- 武器槽：`AUTO` 与 `15 / 24` 弹匣数字重叠 → 改为 名称左上 / AUTO|RELOAD 右上 / HEAT 左下 / 弹匣右下；装弹条独立。
- 右上 SCORE 面板 KILLS 数值与 COMBO 数值同一基线重叠 → 面板加高到 132，KILLS/COMBO 分两行，时间移至 SCORE 行右侧，连击计时条放左下。
- Boss 名称重复（标题行 + “THE HOARFATHER · PHASE II”副标题）→ 副标题改为 “- PHASE II -”。
- 升级卡底部 `STACK 1/2` 的圆点与 `PICK 1` 文本重叠 → 圆点移到 STACK 文本右侧。
- 升级/结算遮罩下仍绘制战斗 HUD，页脚文字与武器槽重叠 → 非 `combat` 状态不画 HUD。
- 捕获 Boss 阶段 2/3 截图时相位横幅仍在 → 阶段截图等 `cap_phase_t` 2.7/2.5 s（shift 护盾 0.95 s 后、横幅 2.4 s 消失）。
- 标题/舞台加极光带、雪、星、徽记旋转、Boss 阶段皇冠、连击/过热/FLARE 提示等（见 `renders/`）。

## 6. 负例（证明 verifier 有区分力，全部真跑真 REJECT）

`variants/make_variants.py` 对 `reference/` 做一行级破坏（打印每个补丁必须恰好匹配 1 次）：
- `neg_no_overheat`：过热触发改成 `heat = 99.0`（永不 OVERHEAT）→ HEAT/DASH 组 F。
- `neg_boss_no_phase`：删掉 66%/33% 阶段切换（Boss 永远阶段 1）→ BOSS/FLOW 组 F。
- `neg_dash_no_iframes`：`_hurt_player` 只判 `invuln_t`、不判 `dash_t` → DASH 组 F（冲刺贴脸中弹掉血）。
- `neg_no_combo_bonus`：击杀倍率固定 1.0 → SCORE 组 F（首杀 10 而非 11 等）。
实测：`neg_no_overheat` 150/156、`neg_boss_no_phase` 149/156、`neg_dash_no_iframes` 150/156、`neg_no_combo_bonus` 153/156（verifier 日志 `verify_<name>.json` 记录 ok/total 与首个失败项；控制台日志在 `logs/verify_<name>_console.log`）。

诚实迭代：第一版 `neg_dash_no_iframes` 只改了 `_hurt_player` 的 `dash_t` 判断，结果仍 **ACCEPT** —— 因为冲刺无敌还由两处保证（`_tick_player` 里 `invuln_t = DASH_TIME+0.08`，以及 `_tick_enemy_bullets` 里的 `dash_t<=0 && invuln_t<=0`）。把三处一起破坏后，DASH 组失败（`dash i-frames ignore a point-blank bullet :: hp=70.0`），随后 pilot 也在 wave 9 阵亡，正确 REJECT（150/156）。这个过程说明 verifier 不是“看名字就判负”。

## 7. 当前状态（本包冻结版本）

- test_core **152/152**、test_scene **46/46**、verifier reference **ACCEPT**、starter **REJECT**、4 负例 **REJECT**、
  capture 12 张 1280×720（见 `HANDOFF.md` 的最终汇总与 `verifier/logs/`）。
- 未做（局限）：真人试听/试玩、Win/macOS 实机、手柄/键位重绑/存档/排行榜/导出二进制、其他 seed 的胜率统计。
