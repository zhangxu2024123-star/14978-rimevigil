# PLAYTEST_RUBRIC — RIMEVIGIL（订单 14978）Agent 试玩方案 & 100 分评分卡

> 适用对象：用真实输入（键鼠事件或等价驱动）试玩 `reference/`（或解题者提交的 candidate）的 Agent / 评审员。
> 目标不是“打分好看”，而是给出**可复核、对应原始需求**的行为证据。`verifier/verify.py` 的
> ACCEPT 是客观底线；本 rubric 评价“玩起来是否真的是这道专家题”。

## 1. 环境 / 启动

```bash
# 1280x720 窗口，Godot 4.8。无显示器用 Xvfb + llvmpipe：
G=~/tools/godot48/Godot_v4.8-stable_linux.x86_64
xvfb-run -a --server-args="-screen 0 1280x720x24" env LIBGL_ALWAYS_SOFTWARE=1 \
  "$G" --path reference --rendering-method gl_compatibility --resolution 1280x720
```

- 有桌面的机器可直接 `"$G" --path reference`；`ESC` 暂停；固定 seed `14978`；窗口 1280×720、不可缩放。
- **建议时长**：完整 1 局 4–8 分钟（自动 pilot 实测 227 s）；给 Agent 的**最短路径**见 §5。
- 输入方式：真实鼠标/键盘（`InputEvent` 进 `_input`）；测试可调用 `scene._input(ev)` + `_process(1/60)`
  驱动同一条路径（`tests/test_scene.gd` 已这样做）。**不要**直接改 `arena_core` 的内部状态来“完成”任务项，
  除非该项明确是探针（§3 的 B 类）。记录里必须写清用了哪种方式。

## 2. 操作速查（试玩前 30 秒）

| 输入 | 动作 |
|---|---|
| `WASD`/方向键 | 移动；鼠标瞄准；**按住左键**开火 |
| `1` `2` `3` | PULSE CARBINE / SCATTER COIL / LANCE RAIL（0.16 s 切换锁） |
| `R` | 装弹（打空自动装弹） |
| `Space` | 冲刺：0.16 s 无敌、1.25 s 冷却（穿弹幕用） |
| `Shift` 或 `E` | 熵能满 100 时放 **THERMAL SURGE**：70 伤害/清 260px 内弹幕/清热量，并获得 4 s FLARE（伤害×1.5、射速×1.19） |
| `Esc` | 暂停/继续（暂停时 `R` 重开、`Q` 标题） |
| 标题 `Enter`/点击 | 开始；升级界面 `1/2/3` 或点卡；结算 `R` 重开、`Enter` 回标题 |

核心风险计量：**三把武器共用一条 CORE HEAT**。每发涨热（脉冲 3.2 / 散射 17 / 长枪 21），
到 100 → **2 秒全武器哑火**（OVERHEAT），期间不能开火；停火 0.3 s 后按 24/s 降温。

## 3. 试玩任务与评分（100 分）

### A. 必做行为项（真人/AI 真实输入，共 90 分）

| # | 任务（对应原始需求） | 分值 | 达标条件（客观、可截图/日志复核） | 常见未达标 |
|---|---|---|---|---|
| P1 | **完整流程**：标题 → 开始 → 到第 1 波战斗 → 至少到一次升级 → 结算（胜/负）→ `R` 重开回到第 1 波 | 8 | 标题按 `Enter` 后 state=combat/wave 1；升级出现 3 卡；结算后可重开且 HP 100、kills 0、upgrades 空 | 卡在标题/结算不响应键鼠；重开后仍带旧升级 |
| P2 | **三武器 & 装弹**：用 1/2/3 各打至少 1 发；打空一把 → 自动装弹；手动 `R` | 8 | 当前武器数字键即时切换（锁 0.16 s）；弹匣 24/6/4；散射一次 5 弹丸；长枪可穿透 | 只有一把枪/切枪后弹匣串了/不能装弹 |
| P3 | **过热风险**：连续按住开火直到 OVERHEAT；在哑火中移动、看到“OVERHEAT/VENT”提示；冷却后恢复开火 | 10 | 出现 `overheated`（HUD 变红闪烁），2 s 内不能开火；之后 heat=0 可开火；提前松手可避免 | 无限连射永不过热/过热锁太短/锁全键盘 |
| P4 | **冲刺 & 无敌帧**：用 `Space` 穿一次弹幕/贴脸并活下来；看冲刺冷却条 | 10 | 冲刺位移明显快于走路；冲刺期间碰撞不掉血；冷却约 1.25 s | 冲刺不无敌/可无限连冲 |
| P5 | **熵能与涌流**：靠命中/击杀攒到 100，对 ≥1 群敌人放涌流；确认弹幕被清、伤害数字/爆炸、FLARE 生效 | 10 | 满 100 才可放；之后 energy=0；敌弹在 260px 内消失；FLARE 4 s（伤害×1.5/射速更快）；热量清零 | 没做涌流/无 FLARE/能量不回 |
| P6 | **六类敌人**：在实战或沙盒（`debug_spawn(kind,pos,true)`）各观察 1 只，说出它们的辨识点与应对 | 10 | 能描述：skitter 直冲；archer 保持距离+0.4s 蓄力瞄准弹；bulwark 慢+0.55s 后 10 发环；weaver 霜区减速+3 连扇；drifter 2.6s 引信自爆（可提前击杀解除）；stalker 闪现+突刺 | 只会往后跑/分不清敌人 |
| P7 | **波次 & 升级抉择**：在两次升级界面各挑 1 张牌，说明取舍；体验“风险收益”（如 glass_cannon、flare_core） | 15 | 8 次升级（每波后 3 选 1，卡不重复、可叠 2 层）；选择后属性真的变（如伤害/热量/回能）；能说出一个“高风险高回报”的选择 | 升级不生效/可以无限重抽/无脑同卡 |
| P8 | **Boss 三阶段**：打到 wave 9，观察霜父在 66% / 33% 血量切换阶段；说出三个阶段不同的弹幕 | 15 | 阶段 I 5 连扇+召小怪；阶段 II 双螺旋+环形+扇；阶段 III 三螺旋+7 连扇+22 环更密；切换瞬间有 0.95s 护盾并清弹 | 中途没阶段/一阶段贯穿/没有弹幕差异 |
| P9 | **结算 / 评级 / 重开** | 6 | 胜利显示 S/A/B/C 评级（S 需 ≥11500 分且 HP≥45）；失败显示到达波次；`R` 重新开局清空状态 | 结算不出现/没评级/重开不重置 |
| P10 | **表现 & 原创性判断**：完整看完标题/战斗/HUD/升级/Boss/结算，记录画面或手感上的 1 个优点 + 1 个问题 | 8 | 有程序化美术、HUD 信息可读（HP/能量/热量/弹匣/连击/波次）、音效触发；无崩溃/卡死/白屏；无外部素材/抄袭迹象 | 画不出来/字重叠/卡死 |

**A 类小计 90 分。**

### B. 验证器交叉项（10 分，可由 `verifier` ACCEPT 直接给）

| # | 项 | 分值 | 达标条件 |
|---|---|---|---|
| V1 | 独立 verifier `ACCEPT` | 6 | STATIC + HARNESS + RENDER 全过（reference 实测 168/168） |
| V2 | 测试套件全过 | 4 | `tests/test_core.gd`（152）+ `tests/test_scene.gd`（46）都 exit 0 |

**总分 = A + B = 100。**

### 等级

- **S ≥ 90**：专家级完整题；可交付/可作标杆。
- **A 80–89**：全部核心系统可用，细节有小缺口。
- **B 65–79**：能玩通大部分，但某个专家向系统（Boss/热量/涌流/敌人 AI）缺失或弱。
- **C < 65**：未达到“专家俯视角射击”的深度或流程断开。

## 4. 证据记录模板（必须贴原始记录，不可只写分数）

```json
{
  "order": 14978,
  "build": "reference | <candidate path>",
  "tester": "agent: <model/session>  /  human: <anon id>",
  "mode": "human-input | agent-input | probe",
  "godot": "4.8.stable.official.6b1d9928d",
  "display": "Xvfb 1280x720x24 + llvmpipe | desktop",
  "run": {
    "reached_state": "victory | defeat",
    "wave": 9, "hp": 59.4, "max_hp": 150, "score": 8872, "grade": "A",
    "time_s": 227.07, "kills": 158, "best_combo": 16,
    "weapons_used": ["pulse","scatter","lance"],
    "overheat_events": 0, "dashes": 54, "surges": 19, "reloads": 54,
    "upgrades": ["overclocked_chamber","scatter_affinity","servo_kick","cryo_lattice","reinforced_plating","reinforced_plating","rail_affinity","cryo_lattice"],
    "boss_phases_seen": [1,2,3]
  },
  "tasks": {"P1": 8, "P2": 8, "P3": 10, "P4": 10, "P5": 10, "P6": 10, "P7": 15, "P8": 15, "P9": 6, "P10": 8, "V1": 6, "V2": 4},
  "evidence": ["logs/capture_vm.log", "renders/10_victory.png", "verifier/logs/verify_reference.json"],
  "bugs_or_issues": ["一句话 1 个问题…"],
  "honesty_note": "agent 试玩，不冒称真人；截图是否 AUTO-PILOT；是否有未验证项（如 VM 无声卡未听音频）"
}
```

## 5. 给时间有限的 Agent 的最短路径（约 10 分钟）

1. `bash tests/run_all.sh` → 看 `ALL_SUITE_DONE ok`（真实 Godot headless）。
2. 读 `verifier/logs/verify_reference.json` 的 `harness_notes.full_run` 与 `renders/capture_manifest.json`——
   独立 pilot 的整局数据、12 张截图与时间都是已跑的；**不要**把读到的结果当成“你玩的”。
3. 自己动手：`godot --path reference`（或 Xvfb），**只用真实键鼠**完成：
   标题→开始；`1/2/3` 各开 2 枪；按住开火到 OVERHEAT（看 2 s 不能开枪）；`Space` 穿弹；攒满能量 `Shift` 放涌流；
   打掉第 1 波→三选一；用 `Esc` 暂停再恢复；活到至少 wave 3 观察 archer/bulwark；`R` 或故意送死再 `R` 验证重开。
4. 若时间还够：`tools/probe_bot.gd` 或 `--autoplay` 跑完整局；或在沙盒里 `debug_spawn` 六类敌人与 Boss 看三阶段
   （`tests/test_core.gd` 里的断言即规格）。
5. 填 §4 JSON + `verifier/verify.py` 的结论 → 得出 §3 分数。

## 6. 专家深度检查清单（为什么不是普通射击）

- [ ] 三把枪定位不同：脉冲持续/散射近战爆发/长枪穿透高伤 —— 但**共用过热**，贪射会被 2 s 哑火惩罚。
- [ ] 热量不是“冷却条”而是**风险计量**：停火 0.3 s 后才开始降、24/s；从冷启动连射 38 发才过热（装弹途中降温）；
      涌流可清热量 —— 玩家要主动管理节奏。
- [ ] 冲刺无敌帧与冷却：站着挨打 vs 主动穿过弹幕；受击 i-frames 0.5 s 防止被秒。
- [ ] 熵能连击：命中/击杀回能受连击加成；满 100 的涌流既是清屏也是爆发窗口（FLARE 4 s）。
- [ ] 六类 AI 的移动/弹幕/近战逻辑互不相同（见 PROBLEM.md §6）；波次由 12 种入队组合放大。
- [ ] Boss 3 阶段 + 切换护盾/清弹/召怪 + 5 种弹幕（瞄准扇、双/三螺旋、环、混合）；数值与阈值明确。
- [ ] 13 个可叠 2 层的升级（含 glass_cannon 这种减血换伤害的取舍）+ 3 选 1 无重抽。
- [ ] 全流程闭环：标题、暂停、升级、胜负结算、评级、重开；重开完全重置。
- [ ] 真实输入路径（`tests/test_scene.gd` 46 条）：鼠标点击卡片、数字键、暂停中的 R 等。
