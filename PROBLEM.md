# PROBLEM — 订单 14978 · RIMEVIGIL（Godot 4.8 · 俯视角射击 · 专家）

## 1. 原始需求（平台原文，未改）

> 【说明】本单由平台方代客户发布，是该数据采集需求的一个具体子项：一单交一件/一题。客户按下方标准逐件验收；预算在中标后由平台托管结算。
>
> 【需求】完整游戏开发题（引擎：Godot）：从原始需求出发做出可玩、可验收的游戏版本。
> 【本单玩法】俯视角射击；难度：专家。
> 【每题须含】原始需求、起始工程或素材、可复现运行环境、参考成品。
> 【验收材料】优先同时给：1. 可执行测试程序（预设操作校验行为）；2. Agent 试玩方案（操作说明/目标/评分 rubric）。
> 【加分】设计改版记录、AI 开发轨迹、试玩反馈。
>
> 【权利与合规】素材、代码、成品来源可追溯，授权覆盖 AI 模型训练与评测并允许改写加工；不得含真实生产数据、有效凭证、个人隐私或无权对外交付的第三方内容；开源或购买素材须附来源与许可证。

**本单的原始创作方向（一句话）**：在极夜冰架上做一款原创俯视角射击——守住最后一座地热炉“炉心”，
用三把武器、一条会过热的共用热计量、冲刺无敌帧与熵能涌流，顶过 8 波霜裔与三阶段 Boss「霜父 THE HOARFATHER」。

## 2. 交付物 & 怎么验收

| 交付 | 位置 | 验收 |
|---|---|---|
| 原始需求 + 完整规则 | 本文件 | — |
| 故意不完整、可启动的 starter | `starter/` | `godot --headless --path starter --quit-after 10` 干净退出；verifier REJECT |
| 完整可玩 reference | `reference/` | verifier ACCEPT；`test_core` 152、`test_scene` 46 全过 |
| 可复现环境 | `ENVIRONMENT.md` | Godot 4.8 + Xvfb/llvmpipe；命令与耗时、局限 |
| 可执行测试 | `tests/` | 纯逻辑 + 真场景/输入流 |
| 独立验收器 | `verifier/verify.py` + `harness_core.gd` | 自己的 oracle + 自己的 pilot；reference PASS / starter FAIL / 负例 FAIL |
| Agent 试玩 rubric | `PLAYTEST_RUBRIC.md` | 100 分制 + 操作/目标/记录模板 |
| 改版记录 / 轨迹 / 自测 | `CHANGES.md`、`verifier/logs/`、`logs/`、`renders/` | 真实日志/JSON/PNG |

## 3. 操作（人类路径）

| 输入 | 行为 |
|---|---|
| `W A S D` / 方向键 | 移动（斜向归一化；速度 252 px/s，受霜区 ×0.55） |
| 鼠标 | 瞄准（`aim` = 世界坐标点位） |
| 按住左键 | 开火（所有武器按住连发，按各自 `cd`） |
| `1` `2` `3` | 切换 PULSE CARBINE / SCATTER COIL / LANCE RAIL（切换锁 0.16 s） |
| `R` | 装弹（手动）；弹匣打空自动装弹 |
| `Space` | 冲刺（0.16 s、无敌、1.25 s 冷却；无方向输入时朝面向方向冲刺） |
| `Shift` 或 `E` | 热能涌流 THERMAL SURGE（需熵能 100） |
| `Esc` | 暂停/继续；暂停时 `R` 重开、`Q` 回标题 |
| 标题 `Enter`/`Space`/点击 | 开始一局 |
| 升级界面 `1/2/3` 或点击卡片 | 三选一；不会重抽 |
| 胜利/失败界面 `R` / 点击 REDEPLOY | 立刻开新的一局（wave 1、HP 100、清空升级与分数） |
| 胜利/失败界面 `Enter`/`Esc`/点击 TITLE | 回标题 |
| 窗口 | 1280×720 固定；`gl_compatibility`；无缩放 HUD 重叠 |

## 4. 引擎无关的模拟契约（独立 verifier 直接驱动的公共 API）

`reference/scripts/arena_core.gd`（`extends RefCounted`，**全部规则唯一来源**）必须提供：

### 4.1 方法

```text
start_run(seed := 14978) -> void        新开一局：state="combat"、wave=1、HP=100、清空升级/分数/弹幕/Boss
step(dt, input := {}) -> void           推进模拟一段 dt（仅 state=="combat" 生效；dt 会被 clamp 到 ≤0.05）
choose_upgrade(index) -> bool           state=="upgrade" 时选第 index 张牌 → 应用、wave+=1、开新波
apply_upgrade(id) -> bool               按升级 id 立即应用（测试/验证用；同 id 最多 2 层）
debug_sandbox(seed := 14978) -> void    清空场景进入沙盒：state="combat"、sandbox=true、wave=0、无刷怪
debug_spawn(kind, pos, ai := true, hp := -1.0) -> int   立即生成一个敌人（无预警）；hp>0 时覆盖其最大/当前 HP
debug_clear() -> void                   清空 enemies/pbullets/ebullets/zones/boss/spawn_queue
snapshot() -> Dictionary                公开状态摘要（含 state/wave/kills/score/hp/player 坐标/enemies/…）
digest() -> String                      sha256(JSON.stringify(snapshot()))，64 位十六进制
result_summary() -> Dictionary          state/wave/wave_name/kills/score/best_combo/hp/max_hp/time/grade/upgrades/seed/stats
take_events() -> Array                  返回并清空事件队列
goto_title() -> void                    state="title"
compute_grade() -> String               胜利时 "S"/"A"/"B"/"C"；否则 "-"
upgrade_info(id) -> Dictionary          升级定义的 name/tag/desc（未知 id 返回 {}）
active_enemy_count() -> int             存活且已过预警的敌人数
wave_total() -> int                     9
```

### 4.2 `step` 的 input 字典（全部可选）

`move: Vector2`（x 右 / y 下，长度 >1 归一化）· `aim: Vector2`（世界点位）· `fire: bool`（按住）·
`reload: bool`（单步边沿）· `dash: bool`（边沿）· `surge: bool`（边沿）· `switch_to: int`（-1 或 0..2）。
边沿输入只在**被处理的那一个 `step`** 生效（主场景每步后清空；**切换锁期间按下的切枪请求会被丢弃**）。

### 4.3 公共状态字段（verifier 会读；不要改名）

`state`（"title"|"combat"|"upgrade"|"victory"|"defeat"）· `sandbox` · `wave` · `wave_name` · `wave_time` · `run_time` ·
`player`（dict：`pos,vel,aim,facing,radius,hp,max_hp,speed,invuln_t,dash_t,dash_cd,dash_dir`）·
`weapons`（3 个 dict：`id,name,short,cd,dmg,pellets,spread,speed,life,r,pierce,heat,mag,mag_size,reload,reload_t,fire_cd`）·
`current_weapon` · `switch_cd` · `heat` · `heat_time` · `overheated` · `overheat_t` · `energy` · `flare_t` ·
`combo` · `combo_t` · `best_combo` · `score` · `kills` ·
`enemies`（dict 数组：`id,kind,pos,vel,hp,max_hp,radius,speed,touch,dmg_mult,ai,age,spawn_t,touch_cd,hit_flash,dead,windup,…`，
Boss 还有 `phase,shift_inv,spiral_angle,t_fan,t_spiral,t_ring,t_summon`）·
`pbullets`（`pos,vel,dmg,r,t,pierce,hit,wi`）· `ebullets`（`pos,vel,dmg,r,t`）·
`zones`（`pos,r,radius,t,life`）· `spawn_queue` · `boss`（为空 `{}`）· `upgrades`（id 数组）·
`upgrade_counts` · `upgrade_offer`（当前 3 张牌 id）· `mods`（dict 乘区）·
`stats`（`shots,hits,enemy_shots,damage_taken,dashes,surges,reloads,wave_clears,boss_phases,kills_by_kind,switch_count`）· `events`。

**探针注入约定**（verifier/测试用，不是玩家路径）：允许直接 `append` 一个 `{"pos":Vector2,"vel":Vector2,"r":float,"dmg":float,"t":float}`
到 `ebullets` 来构造“贴脸子弹”；允许在沙盒里 `debug_spawn(kind,pos,false,HP)` 造一个不动的假人；允许在长窗口探针里
每步把 `player.hp` 顶满以避免探针对象死亡。真实流程断言（胜负/重开/整局）不得顶血。

### 4.4 常量（`reference/scripts/arena_core.gd` 顶部）

`ARENA = Rect2(18,18,1244,684)` · `WAVE_COUNT=9` · `BOSS_HP=2500` · `SURGE_RADIUS=200` · `SURGE_DAMAGE=70` ·
`SURGE_BULLET_CLEAR=260` · `FLARE_TIME=4.0` · `COMBO_WINDOW=3.0` · `COMBO_MAX_MULT=20` · `UPGRADE_MAX_STACKS=2` ·
`GRADE_S_SCORE=11500`、`GRADE_A_SCORE=8000`、`GRADE_B_SCORE=4500`、`GRADE_S_HP=45`。

## 5. 数值规格

### 5.1 玩家

- 起点 `(640,410)`，半径 11；活动范围 `ARENA` 向内缩 `15px`。HP `100/100`。
- 移速 `252 px/s`；斜向归一化；霜区（weaver 的 zone，r=80）内速度 `×0.55`。
- **冲刺**：`dash_t=0.16s`、速度 `860 px/s`；冲刺开始设置 `dash_cd=1.25s`（从开始计时）；`invuln_t = max(invuln_t, 0.16+0.08)`；
  冲刺期间与 `invuln_t>0` 时**不受任何伤害**（子弹不消失、穿过；撞到敌人不受伤）；冲刺期间不能开火。
  无移动输入时沿 `facing` 冲。冷却中再按无效。
- **受击 i-frames**：每次实际受伤后 `invuln_t=0.50s`（期间子弹/接触不造成伤害且不消耗子弹）。
- HP≤0 → `state="defeat"`。
- 每清完一波（非 Boss 波）：`wave_clears+=1`、`score += 100×wave`、`hp = min(max_hp, hp+8)`、三把武器弹匣回满、清空
  弹幕/子弹/霜区、热量/过热/连击/FLARE 清零、开升级三选一。

### 5.2 三把武器（伤害/热量为未升级基线）

| # | 名称 | 弹匣 | 装弹 | 连发间隔 `cd` | 单发伤害 | 弹丸 | 散布 | 弹速 | 弹寿命 | 命中半径 | 穿透 | 每发热量 | 命中回能 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 0 | PULSE CARBINE | 24 | 1.10 s | 0.12 s | 9.0 | 1 | ±0.035 rad | 940 | 1.0 s | 3.0 | 0 | 3.2 | 1.6 |
| 1 | SCATTER COIL | 6 | 1.50 s | 0.56 s | 7.0×5 弹丸 | 5 | 0.36 rad 扇形（+±10% 抖动） | 780 | 0.52 s | 4.0 | 0 | 17.0 | 0.7/弹丸 |
| 2 | LANCE RAIL | 4 | 1.90 s | 0.80 s | 46.0 | 1 | ±0.006 rad | 1500 | 1.4 s | 4.0 | 3 | 21.0 | 3.0 |

- 三种武器都按住连发；子弹由 `pos + facing×16` 生成；每穿透一次 `pierce-=1`，`pierce<0` 消失；同一发子弹对同一敌人只结算一次。
- 切枪瞬时生效，随后 `switch_cd=0.16s`（期间不能开火、不能再次切枪）。
- 装弹：`R` 手动（`reload_t = reload`）或打空自动；**三把枪的 `reload_t/fire_cd` 每步都在走**（收起的枪也会装满）。
- 开火条件：`fire && dash_t≤0 && !overheated && switch_cd≤0 && fire_cd≤0 && reload_t≤0 && mag>0`。
- 命中敌人：扣 `dmg × (1.5 if flare_t>0)`；`stats.hits+=1`；给玩家加能量（上表 × 能量系数）；`e.hit_flash=0.12`。

### 5.3 核心过热 CORE HEAT（三把武器共用一条）

- `heat` 0..100。每次开火 `heat += 武器热量`；`heat_time=0`。
- `heat ≥ 100`：`overheated=true`、`overheat_t=2.0`、`heat=100`，并追加事件 `overheat`。
- 过热中每步 `overheat_t -= dt`，`heat = 100 × overheat_t / 2.0`；`overheat_t≤0` → `overheated=false, heat=0` 并追加 `cooled`。
  过热中**不能开火**（三把都不行），但仍可移动/冲刺/切枪/装弹/放涌流。
- 未过热时：`heat_time += dt`；当 `heat_time ≥ 0.3` 后 `heat -= 24.0×dt`（不低于 0）。开火会重置 `heat_time`。
- 从冷启动 PULSE 一直按住：24 发打空 → 装弹 1.1 s 里降温 19.2 → 第二匣第 14 发（第 38 发）才过热。
- 涌流会清空热量并解除过热。

### 5.4 熵能 / 热能涌流 / FLARE

- `energy` 0..100。命中回能 = 上表 `base × mods.energy_mult × (1 + 0.02×min(combo,25))`；击杀额外 `+4 × mods.energy_mult × (1 + 0.02×min(combo,25))`
  （用**加一后的 combo**）。每步末尾 clamp 到 0..100。
- `input.surge` 且 `energy ≥ 100` 时：`energy=0`；`stats.surges+=1`；`flare_t = 4.0 + mods.flare_bonus`；清空热量/过热；
  对每个存活且非无敌敌人：若 `dist ≤ R + e.radius` 则 `−70 × mods.surge_dmg_mult`（击杀正常计分），`R=200 × mods.surge_radius_mult`；
  清除 `dist ≤ 260 × mods.surge_radius_mult` 的敌方子弹；追加事件 `surge`。
- **FLARE**（`flare_t>0`）：玩家子弹伤害 `×1.5`；开火间隔 `×0.8`（`fire_cd = cd×0.8`）。`flare_t` 每步递减。
- 注意：涌流当次的 70 伤害不吃 FLARE 的 ×1.5（FLARE 是同一次 `step` 里随后的子弹才享受）。

### 5.5 连击 / 分数 / 评级

- 击杀：`kills+=1`、`stats.kills_by_kind[kind]+=1`、`combo+=1`、`combo_t = 3.0 + mods.combo_window_bonus`、`best_combo=max`；
  `gain = round(base_score(kind) × (1 + 0.1×min(combo,20)))`（用加一后的 combo；`round` 四舍五入）；`score += gain`。
- 无击杀每步 `combo_t -= dt`；到 0 → `combo=0, combo_t=0`。
- 波清奖励 `100×wave`；Boss 死亡进胜利额外 `+500`（`VICTORY_BONUS`）。
- 击杀基础分：skitter 10、archer 15、bulwark 30、weaver 20、drifter 15、stalker 25、hoarfrost 1000。
- 胜利评级：`S` 当 `score ≥ 11500 且 hp ≥ 45`；否则 `A` 当 `score ≥ 8000`；否则 `B` 当 `score ≥ 4500`；否则 `C`。
  非胜利 `-`。实测独立 pilot：score 8872、HP 59.4/150 → **A**。

### 5.6 13 个炉印升级（每个最多 2 层；3 张不重复随机候选；无重抽）

| id | 名称 | 效果（`_recalc_stats()` 后生效；层数线性/指数见括号） |
|---|---|---|
| reinforced_plating | REINFORCED PLATING | `max_hp += 25`（每层），立即修 25（上限 clamp） |
| overclocked_chamber | OVERCLOCKED CHAMBER | 全武器伤害 `×1.16` / 层 |
| cryo_lattice | CRYO LATTICE | 全武器每发热量 `×0.80` / 层 |
| quickhands | QUICKHANDS | 全武器装弹时间 `×0.76` / 层 |
| servo_kick | SERVO KICK | 移速 `×1.12` / 层 |
| phase_coil | PHASE COIL | 冲刺冷却 `×0.78` / 层 |
| ember_well | EMBER WELL | 能量获取 `×1.35` / 层 |
| flare_core | FLARE CORE | 涌流半径 `×1.25`、伤害 `×1.25`、FLARE 时长 `+1.0 s` / 层 |
| glass_cannon | GLASS CANNON | 伤害 `×1.40`、`max_hp − 20`（下限 50）/ 层（风险收益） |
| combo_engine | COMBO ENGINE | 连击窗口 `+0.8 s` / 层 |
| rail_affinity | RAIL AFFINITY | 仅 LANCE 伤害 `×1.30` / 层 |
| scatter_affinity | SCATTER AFFINITY | SCATTER 弹丸 `+2` / 层 |
| siphon_rime | SIPHON RIME | 每次击杀回 `+1.5 HP`（不超上限）/ 层 |

- 合法 id 或层数已满（≥2）→ `apply_upgrade` 返回 `false`。
- 波清后 `upgrade_offer` = 从 `count<2` 的 id 里用本局 RNG（同种子确定）洗牌取前 3 个；不足 3 个时取全部。
- 每层对所有武器/属性立刻重算；`weapons[i].mag` 保留（不超过新 `mag_size`）。

## 6. 敌人（6 类 + Boss）

通用：`hp/speed/radius/touch/score` 为 wave 1 基线；非沙盒常规敌人随波次放大
`hp×（1+0.055(wave−1))`、`伤害×（1+0.030(wave−1))`（Boss 不放大）。
波次刷怪带 **0.75 s 预警**（Boss 1.1 s）：`spawn_t>0` 时不动、不攻击、不可被命中/不被涌流伤害；绘制为扩张的预警环。
刷怪点在场地边缘随机，距玩家 ≥250px（战斗刷怪）/Boss 固定出生 `(640,240)`；Boss 追加小怪距离 ≥220px。
接触伤害每敌独立 `touch_cd=0.7s`（命中判定半径 `e.radius + 11 + 2`，仅当 `spawn_t≤0`）。
所有敌人在渲染前由 `main.gd` 只读绘制；`ai=false` 的假人完全不动不攻击（沙盒探针用）。

| kind | 名称 | HP | 速度 | 半径 | 接触伤 | 分数 | 行为（精确规格） |
|---|---|---|---|---|---|---|---|
| skitter | FROST SKITTER | 24 | 124 | 11 | 9 | 10 | 直冲玩家 + 侧向正弦摆动（±0.35）；近身接触伤 |
| archer | RIME ARCHER | 36 | 92 | 13 | 0 | 15 | 保持距离：`dist<250` 后退、`dist>370` 接近、始终切向 0.55 倍速；`attack_t` 首次 0.8–1.3 s，此后 1.35–1.60 s 重置；到点先 **0.40 s 蓄力停顿**（`windup>0`，绘制预警光线），然后朝玩家发射：wave<5 单发、wave≥5 三连扇（±0.22 rad）；弹速 340、伤 10×dmg_mult、寿命 3.2 s、半径 6 |
| bulwark | GLACIAL BULWARK | 175 | 52 | 23 | 14 | 30 | 慢速接近；`dist<125` 且 `attack_t≤0` → 停顿 **0.55 s** 蓄力 → **10 发环形弹**（240 速、240°均匀、伤 10×、半径 6.5、从 r=16 发出）；随后 `attack_t=2.5 s` |
| weaver | FROSTWEAVER | 54 | 78 | 16 | 6 | 20 | 保持 270–390 的环绕；每 `zone_t`（首次 1.4 s，此后 4.2 s）在**玩家当前位置**放霜区 `{r:80, t:3.6}`（玩家在区内移速 ×0.55）；每 `shot_t`（首次 1.1 s，此后 2.4 s）发 3 连扇（±0.30 rad、235 速、伤 8×、半径 6）。移动带切向 0.6 倍速 |
| drifter | SHARD DRIFTER | 30 | 128 | 12 | 0 | 15 | 冲向玩家并在 2.0 s 内加速到 1.5 倍速；`age≥2.0` → 停住 **0.60 s** 引信（画爆炸圈）→ **10 发环形弹**（255 速、伤 10×）并对 92px 内玩家造成 16×dmg 爆炸伤害；自爆 **不算击杀**（不给分/连击/能量）；在引信结束前被杀则取消爆炸（正常计分） |
| stalker | RIME STALKER | 58 | 84 | 12 | 14 | 25 | 位移：`tp_t`（首次 0.9–1.7 s，此后 3.0 s）到点后 **0.35 s** 蓄力 → 闪现到距玩家 170px 的随机点（clamp 场地）→ 以 450 px/s 直线突刺 0.5 s（`lunge_t`）→ 恢复慢速接近；纯近战、无弹幕 |
| hoarfrost | THE HOARFATHER（Boss） | 2500 | 54 | 46 | 18 | 1000 | 三阶段，见 §6.1 |

### 6.1 三阶段 Boss 规格（`kind="hoarfrost"`）

- 出现：wave 9 的第 0.9 s 入队、1.1 s 预警；出生 `(640,240)`。移动：与玩家保持 250–380 距离，切向正弦摆动 0.45 倍速。
- 阶段阈值：`hp ≤ 66% max_hp` → 阶段 2；`hp ≤ 33% max_hp` → 阶段 3（每次 `step` 检查，先 2 后 3）。
- **相位切换**：`shift_inv=0.95 s`（无敌、停火）；**清空所有敌弹**；立刻放一圈环形弹（阶段 2 为 14 发、阶段 3 为 20 发；235 速、伤 10×、半径 7、从 `radius+8` 发出）；追加小怪
  （2→2 只 skitter；3→2 只 drifter）；重置计时 `t_fan=1.2, t_spiral=0.8, t_ring=2.6, t_summon=4.0`；事件 `boss_phase`；`stats.boss_phases = phase−1`。
- 阶段 1：每 **1.20 s** 朝玩家 5 连扇（spread 0.5 rad、315 速、伤 12×、半径 7）；每 **6.5 s** 召 2 只 skitter。
- 阶段 2：每 **0.125 s** 双螺旋：角度 `a` 与 `a+π`（`a += 0.24`）、275 速、伤 10×、半径 6.5；每 **4.8 s** 18 发环形（255 速、伤 11×）；每 **2.5 s** 3 连扇（325 速）；每 **8.0 s** 召 1 archer + 2 skitter。
- 阶段 3（狂暴）：每 **0.11 s** 三螺旋（角度 `a + k·2π/3`、`a += 0.31`）、300 速、伤 11×；每 **4.2 s** 22 发环形（275 速、伤 12×）；
  每 **2.2 s** 7 连扇（spread 1.05 rad、335 速、伤 12×）；每 **9.0 s** 召 2 drifter + 1 archer。
- Boss 死亡：正常击杀计分（1000 × 连击系数）；**非沙盒** → `state="victory"`、`score += 500`、清空敌弹、事件 `victory`；沙盒中只死不出胜利。
- 目标：`boss.is_empty()` 为假时 `boss` 就是 `enemies` 里的同一个字典（引用一致）。

### 6.2 波次表（`WAVES`，`t` 为入队秒；`count` 个同 kind 一起入队；每只各自 0.75 s 预警）

| wave | 名称 | 入队表（t:kind×count） |
|---|---|---|
| 1 | FIRST FROST | 0.0 skitter×4；1.5 skitter×4；4.5 archer×1 |
| 2 | COLD ARITHMETIC | 0.0 skitter×5；0.5 archer×2；4.0 skitter×5；8.0 drifter×2 |
| 3 | PRESSURE RIDGE | 0.0 archer×2；0.5 skitter×4；3.0 bulwark×1；6.5 drifter×2；10.0 skitter×5；13.5 stalker×1 |
| 4 | WHITE NOISE | 0.0 weaver×1；0.5 skitter×6；3.5 archer×2；6.5 drifter×3；11.0 stalker×2；14.0 bulwark×1 |
| 5 | GLASS TIDE | 0.0 skitter×8；0.5 archer×2；3.5 drifter×3；6.5 weaver×2；10.0 stalker×2；13.0 bulwark×1；16.0 archer×2 |
| 6 | LANTERN LOSS | 0.0 archer×3；0.5 weaver×2；3.5 skitter×8；7.0 bulwark×2；10.5 drifter×4；14.0 stalker×2 |
| 7 | HOARLOCK | 0.0 skitter×8；0.5 stalker×2；3.5 archer×3；6.5 weaver×2；7.0 drifter×3；11.0 bulwark×2；15.0 stalker×3；18.0 skitter×6 |
| 8 | LAST LIGHT | 0.0 skitter×8；0.5 archer×3；3.5 drifter×4；4.0 weaver×2；7.5 bulwark×2；8.0 stalker×2；11.5 archer×3；12.0 skitter×6；16.0 stalker×3；17.0 drifter×3；20.0 bulwark×2；21.0 weaver×2 |
| 9 | THE HOARFATHER | 0.9 hoarfrost×1（唯一 Boss 波，无普通怪） |

- 波清判定：`spawn_queue` 空且 `enemies` 空 → 阶段 1..8 → `state="upgrade"`；wave 9 只由 Boss 死亡触发胜利。
- 玩家死亡立即 `state="defeat"`。

## 7. 流程 / 呈现 / 捕获 CLI

- `state`：`title → combat ⇄ upgrade → … → combat(9) → victory/defeat → (R) combat`。`goto_title()` 回标题。
- 场景（`reference/scripts/main.gd`，Node2D，全部 `_draw` 矢量程序化，无贴图/字体文件）必须：
  `_input` 处理真实 `InputEventKey/MouseMotion/MouseButton`；`_process` 以固定 `STEP=1/60` 累加步进 `core.step`（`sim_accum`），
  每步后清空边沿输入；`take_events()` 只驱动音效/粒子/漂浮字/震屏/横幅（不写回模拟）。
- 画面：深蓝极夜 + 极光带 + 星 + 雪；六边形炉心徽记；玩家（六边形 + 炉心 + 朝向炮管 + 热量环 + FLARE 刻度）；
  6 类敌人各有不同轮廓（skitter 四角星/archer 菱形蓄力线/bulwark 六边形重甲/weaver 三节点环/drifter 五角星引信圈/stalker 三角闪现尾迹）；
  Boss（旋转 12 边环 + 弧 + 眼 + 阶段皇冠，颜色 青→紫→橙）；HUD（左上 HEARTHLIGHT/ENTROPY/CORE HEAT；上中波次/Boss 血条与阶段；
  右上 SCORE/KILLS/COMBO+连击计时/时间；左下三把武器（当前高亮、弹匣、装弹条、HEAT）；右下 DASH/SURGE 就绪条）；
  升级界面 3 卡（键帽、TAG、图标、名称、描述、STACK、PICK）；胜利/失败结算（评级、RUN LEDGER、统计、已选炉印、按钮）；
  暂停遮罩；标题操作牌/提示/页脚；`AUTO-PILOT CAPTURE` 标签只在捕获模式出现。
- 音频：`audio/*.wav` 用 `AudioStreamWAV.load_from_file()` 运行时载入（不需要导入步骤）；16 个流；`music_hearth` 循环；事件驱动播放。
- **捕获 CLI（RENDER 组依赖）**：`godot --path reference --rendering-method gl_compatibility --resolution 1280x720 -- --capture-dir=DIR --scenario=full --capture-speed=2.5`
  - 自动 pilot 打完整局：依次写 `01_title.png`、`02_wave1_combat.png`、`03_upgrade_screen.png`、`04_wave3_combat.png`、
    `05_wave6_combat.png`、`06_wave8_swarm.png`、`07_boss_phase1.png`、`08_boss_phase2.png`、`09_boss_phase3.png`、`10_victory.png`；
    然后**新开一局且不输入**（真实失败）→ `11_defeat.png`；再经与 `R` 键相同的 `_begin_run()` → `12_retry_after_defeat.png`；
    写 `capture_manifest.json`（`shots`, `shot_count`, `victory`, `defeat`, `retry`, `auto_pilot:true`, `note`, `audio_streams_loaded`, `audio_play_calls`, …）；
    标准输出 `CAPTURE <file> 1280x720 err=0 …` 12 行 + `CAPTURE_DONE shots=12 …`；退出码 0。失败（pilot 中途死）打印 `CAPTURE_ABORT` 并退出非 0。
  - 逻辑步长仍为固定 1/60；`--capture-speed` 只决定每渲染帧最多跑几个逻辑步（上限 12）。截图用
    `await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(path)`。
- **自动 pilot**（`autopilot.gd`）：只读公共状态、只输出 input 字典（不调用任何内部改状态函数）；策略：
  远离敌人/躲子弹/躲霜区/贴墙回中/0.24 rad 切向绕行；武器保守切换（150px 内散射、>440px 长枪、其余脉冲）；
  `heat+本发≤99.2` 才开火；预测弹道 0.24 s 内会撞就冲刺；熵能满 100 且 260px 内有敌就涌流；升级优先级见 `PRIORITY`。

## 8. 验收矩阵（原始验收标准 → 检查）

| 原始验收标准 | 对应检查（`verifier/verify.py` 的 group） | 通过条件 |
|---|---|---|
| 完整「俯视角射击·Godot」题：需求/起始/环境/参考齐全 | `STATIC`（17 条：工程、脚本、16 WAV、无网络、无预置美术、ASCII、文档、SHA256SUMS…） | 17/17 |
| 参考工程可运行、可玩、任务可验收 | `HARNESS`：CONTRACT 7 · BOOT 9 · CONTROLS 7 · WEAPONS 13 · HEAT 9 · DASH 9 · SURGE 9 · SCORE 7 · UPGRADES 18 · ENEMIES 14 · BOSS 15 · FLOW 21 · HARNESS 1 = **139** | 139/139 |
| 至少一种验收材料（可执行测试 / Agent 试玩 rubric） | 两者都有：`tests/`（152+46）与 `PLAYTEST_RUBRIC.md` | 全过 |
| 真实渲染取证（≥7 张 1280×720 PNG，含标题/多阶段/Boss/胜利/失败/重开） | `RENDER`（12 条：退出码/CAPTURE 行/清单≥10张/覆盖/PNG 真实解码 1280×720/唯一帧/像素方差/胜利统计/失败统计/重开统计/自动 pilot 标注/音频加载） | 12/12 |
| 每项验收对应原始需求、有明确达标条件 | 本文件 §5–§8 + `verifier/README.md` 检查清单 | — |
| 工程与素材来源及授权说明 | `RIGHTS.md`、`audio/PROVENANCE.txt`、`tools/gen_audio.py` | — |
| 加分：设计改版记录 / AI 开发轨迹 / 试玩反馈 | `CHANGES.md`（含 4 轮调参的真实数字、4 个负例）、`verifier/logs/`、`logs/`、`renders/capture_manifest.json` | 可追溯 |

**判定**：`verify.py` 只在**已执行的全部检查通过**（且 harness 无 fatal）时 `ACCEPT` 并 exit 0，否则 `REJECT` exit 1。
基准（VM 实测）见 `verifier/logs/verify_reference.json`（ACCEPT）、`verify_starter.json`（REJECT）、
`verify_negative_*.json`（REJECT）。

## 9. 起始工程（starter）的故意缺口

`starter/` 有同样的 `project.godot`/`main.tscn`/1280×720 设置、16 个 WAV 与 `audio/PROVENANCE.txt`、
一个能运行且不报错的占位 `scripts/main.gd`（画标题占位 + TODO 清单 + ESC 退出）。**没有** `scripts/arena_core.gd`、
`autopilot.gd`、任何武器/敌人/Boss/波次/升级/输入/捕获逻辑。解题者需从 §4–§7 的契约重建全部规则并通过 verifier。

## 10. 复现（本包冻结版本；命令逐字）

```bash
cd 14978
GODOT=~/tools/godot48/Godot_v4.8-stable_linux.x86_64
"$GODOT" --headless --path reference --script "$PWD/tests/test_core.gd"   # 152 pass, exit 0
"$GODOT" --headless --path reference --script "$PWD/tests/test_scene.gd"  # 46 pass, exit 0
"$GODOT" --headless --path starter --quit-after 10                        # starter smoke, exit 0
python3 verifier/verify.py --candidate reference --godot "$GODOT" \
   --json verifier/logs/verify_reference.json --log-dir verifier/logs/reference
python3 verifier/verify.py --candidate starter --godot "$GODOT" --skip-render \
   --json verifier/logs/verify_starter.json --log-dir verifier/logs/starter
bash tools/vm_capture.sh "$PWD" "$PWD/renders" 2.5 420                    # 12 PNG + manifest + CAPTURE_DONE
```
