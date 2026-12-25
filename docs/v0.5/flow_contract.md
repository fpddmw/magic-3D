# v0.5 · 物质供给、空间出口、受力与换热组合

[物质与世界响应](../art_assets/v2/matter_foundation.md) · [过程与接力](material_processes.md) · [换热途径](thermal_interfaces.md) · [主线计划](../art_assets/v2/execution_roadmap.md)

本页按批次保留物质操作与复拼示例，入口、选集与过程分别查对应合同。旧示例的默认额度、检视组、形状与参数只在对应版本和宿主下解释。普通换相沿用现场材料，定向生长另行授权。批次验收以各页证据范围为限。

<a id="live-flame"></a>
## 在场的火与主动生火

[世界步序](../art_assets/v2/combustion.md#active-handoff) · [工坊对照](../art_assets/evidence/live_flame/README.md) · [构筑输入](../../game/data/magic_v0_5/flow/assemblies.json)

沿用 `0.5.flow.1`。选择子仍指向一个有权使用的 `air` 域。**选择域、实际受力者和供给来源分开。** 这些字段属于准入后的执行数据。它们不描述焰色、轮廓、目标成品或玩家语句。

| 干预 | 可复用的写法 | 后果 |
|---|---|---|
| 只改空气 | 原区域运动，省略 `motion.channel` | 风影响火和烟，不能保证带走火 |
| 操纵现有火 | 原运动项指定 `motion.channel = flame`，`motion.selection = once / entering` | 每次干预有自己的选取。前者只取首次有效作用时在场的部分，后者每步看当前覆盖。都不生成或储存火 |
| 主动生火 | `flame`，`Create @caster`，`Create / metered_dispersion`，`selection = mixture` | 用 `power_w`、`total_j` 与局部 `velocity_m_s` 供应新火。与[可燃气](#combustion)共用分布和时段，不签发燃气质量、不附赠烟灰 |
| 改变热量或局部发光 | `Exchange / exchange_heat`，`transfer = heat / excitation` | 激发只准正向供给。两者都可能通过现场可燃物间接生火。空处的热或激发光不能被直接控火选中 |

在[运动条款](../../game/data/magic_v0_5/motion/clauses.json)中，`receiver=present` 与 `receiver=incoming` 分别填入上述两种选取。冲量只容许一次。沿用方向、径向、转动、制动和边界等已学运动律。`regional_pull` 和 `regional_limit` 是已有径向与内侧边界在分布受体上的入口，省略受体槽可直接用于空气。限制为 `support=distributed`、`allocation=mass`、`members=1`。不接受刚体姿态、材料跟随、`holding` 或任意新通道。重叠请求先各自检查，再用共同运动中点限制实际冲量和功。撤销后还存在的火仍可被另一段合法干预取得。

[离线](../../tools/magic_dsl_v0_5/flow.py)和[运行时](../../game/world_law/runner_ops/flow_admission.gd)核对来源、区域、受体、发射速度、窗口和全图定价。创火功率计入共用供热上限。累计实际供给不超过本次额度，关闭后不补发。[实际宿主](../../game/world_law/capabilities/reactive_mixture.gd)调用 `authorize(actor, mana, rights)`。`supply`、`extract`、`excitation`、`flame` 分别映射到获准的有限热账户，`volatile` 和 `control` 用显式授权。可共享钱包，不共享权限。现象的储备仍只支持原来取得的热或机械能。

[固定火源与收拢余火的工坊输入](../art_assets/v2/combustion.md#flame-waves)沿用本节合同。`lateral_draw` 中出口速度属于供给，`lift` 和 `return` 接取覆盖中的在场火，`draw` 按一次选取向短线牵引。四个名称只用于这份装配。收拢不产生新火，重新引导仍须取得合法受体。改动邻域尺度不改变 DSL 权限。

#### 持续供给的开度

在现有 `selection = mixture` 上，`supply_flame`、`energize_region` 与 `disperse_fuel` 可选用操作顶层的 `rise_s`、`fade_s`。两者省略时均为零。每项为 0 到 5 秒的有限数，合计不得超过有效时窗。不与 `holding` 或运动项混写。瞬时全开仍然合法。运动的起势和退力只认 `motion` 内的字段，见[路径引导](#spatial-guide)。

[执行器](../../game/world_law/runner_ops/mixture_operations.gd)以时窗两端为基准，在步内实际重叠区间积分三次平滑开度。再受端口输入、累计上限和账户约束。关掉端口不会把剩余供给挪到别处或延长动作。例如第 428 组在 1–4.5 秒允许 3 MW，首尾各过渡 0.5 秒。全程开足共投 9 MJ，第 175 步后关停则只投 4.95 MJ。已在场的火、木料自己出的火和运动开关互相独立。

对活火，供给按出口和实际扫过的区域布点，施力按火所在位置检查覆盖。控制共同来向时保留邻近部分的相对运动。制动、触面、越界仍看各自的速度。[400–440 组](../art_assets/evidence/flame_recovery/README.md)里的接火、再取、转向与绕障均由这些输入和现场产生。没有新增延续、引燃或成形指令。

#### 区域运动的可调输入

[编排](../../game/data/magic_v0_5/flow/assemblies.json)沿用原六份持续区域运动条款 `air_push`、`air_lift`、`air_turn`、`air_brake`、`regional_pull`、`regional_limit`，另有路径引导 `regional_guide`。同一条款可以对空气或获准的活火施力。一次冲量不继承持续起势。供给、作用范围、作用时窗和参照仍可分别调整。

| 组合输入 | 准入后的含义 |
|---|---|
| `radius_m` | 空间选择和付费覆盖的范围。更大的范围允许触到更多新火 |
| `target_radius_m` | 从零到覆盖半径，写入已声明此槽的动作 `radius_m`。边界允许内部自由流动，径向牵引主动改变距离。沿路引导把它用作等速内区的半径，覆盖仍由几何决定 |
| `direction` | 仅对已声明此槽且原动作已有方向的切向引导开放运动轴。本次为 `air_turn`。用参照内的三维单位向量，省略沿用局部 `[0,1,0]`。[运动求值](../../game/world_law/capabilities/motion_influence.gd#L99)随参照变换它。单改轴不转动出口、收束范围或投送路径。离线和引擎均拒绝零轴及非单位向量 |
| `rise_s` | 写入 `motion.rise_s`。[执行](../../game/world_law/runner_ops/motion_operations.gd)从该动作自己的 `window_s[0]` 开始计算起势。重复开启输入不重置已流逝的时窗 |
| `fade_s` | 仅沿路径引导，可选 `motion.fade_s`，须有 `window_s`。大于 0 且不超过 5 秒，与起势合计不得超过有效时窗。指定时按步内实际开放区间中点求两端平滑开度的乘积，再乘操纵开度。省略时沿用旧版区间末端起势计算 |
| `converge_s` | 仅沿路径引导，可选 `motion.converge_s`，范围 0.04–5 秒。改变法平面内收束速度的响应时间。省略时保留横向漂移 |
| `response_s`、`speed_m_s` | 只可修改原动作已声明的量。分别改变速度趋近的快慢和目标速度，不能突破共用的加速度、力和功上限 |

<a id="spatial-guide"></a>
#### 路径的两种用途

[局部区域](../../game/world_law/capabilities/region_measure.gd)可以分摊一笔供给，也可以给出当前位置的受力方向。先决定用途，再分别选受体、作用时间和锚。两者能用不同的路径、半径和起止时刻。同一条路径上可以只引导，也可以只设边界。

| 条款或可选输入 | 准入与执行 |
|---|---|
| 原有供给与分布式施力 | 使用弧长积分。可给 `line_weights`。各点共用一笔额度，积分点无独立所有权。没有局部方向，沿用原轴或中心 |
| `regional_guide` | `Drive / guide_velocity / along`。用 `path` 的有向切线，反转顶点顺序可反向。内区使用同一目标速度，外侧逐渐放慢。默认横向自由漂移，选填 `converge_s` 可收束。按当前位置、实际前向速度和局部曲率请求转弯，出末端后不再牵引 |
| `regional_pull`、`regional_limit`、`regional_exclude` 声明 `guide_frame="path"` | 仅径向、保持在内、保持在外三种动作可用。相对于最近路径的法向计算与 `target_radius_m` 的距离。前者双向收拢，后两者单向阻止越界。省略该输入时仍按原参照中心计算 |
| 局部方向下的 `round_m` | 可选圆角，按相邻段可用长度裁短。使用[已有的空间投影](../../game/world_law/capabilities/quadrature/space.hpp)，不生成物质，不移动对象到线上。折返、自交或曲率太大时会有竞争和脱手 |

局部方向只在一个获准的分布域内使用。空气和直接选中的活火共用力学请求。圆角不能单独加在源或旧积分上。取局部方向时不混入 `line_weights`、`holding`、`follow`、单体或局部贴片。运动参照按步内有效时段采样，共享该动作的冲量和功上限。一次取用只标记首次受力范围内已有的火，后来补生的火没有这项资格。原有液体输运的 `along` 使用同一几何定义，权限与结算入口各自保留。普通刚体和固体不在这次区域接入范围内。

**前推、横向响应和转弯使用同一笔力。** [运动律](../../game/world_law/capabilities/quadrature/mechanics.hpp)把局部切向速度从内区边缘到覆盖边缘按平方衰减，最外侧目标是轴心的 32%。`target_radius_m` 省略或为零时从轴心就开始衰减，等于覆盖半径时全截面同速。它不保证实体直径，也不改变选取、计价范围或沿路生火。指定 `converge_s` 时，横向目标向内，大小为超出内区的距离除以响应时间。内区只消除横向滑移，不再往中心挤。合成目标先受速度上限约束，轴向按 `response_s` 趋近，横向以 `2 / converge_s` 的速率趋近。出弯、改向、前推共同受加速度、力、功和时窗限制。空气和活火已做[独立对照](../art_assets/evidence/rolling_bloom/README.md#controls)。该输入没有接到液体或整批刚体。

**单次松手。** 在[原 G1](material_processes.md#organize-boundary)里，活火的一个 `along` 后继可用已准入的 2–8 点路径和圆角。准备仍限球或两点线段，释放资格、宿主权利、重新选取、时限和全图定价沿旧规则。[工坊](../art_assets/evidence/rolling_bloom/README.md#guide)记录域内投送和余量运动。只有球或两点线段能提供旧式直轴重音，弯路不沿首尾弦显示受力，更不会给各段补一份实得。

例如第 338 组将 `regional_limit` 和 `air_turn` 共用同一个随动副锚，两者都对实际进入范围的火生效。覆盖半径 1.25 m，内侧边界 0.36 m。移动参照、切换成固定参照、撤掉边界和在途中加板，各自只改一处。第 344 组独立增加有限线供给，345 再接一段制动。[原速对照](../art_assets/evidence/flame_motion/README.md)中的卷、空腔、分叉和熄灭没有对应指令。这些早期装配仍为可替换的检视输入。

[第 372–399 组](../art_assets/evidence/flame_handoff/README.md#desks)还检验了多次取用。`guided_pulls` 里两次 `regional_pull:receiver=present` 共用一个参照，各自在生效时选择。第二次不继承第一次的名单，也不要求某个目标已被点燃。两者之间有无新的可选火由材料决定。后续 `regional_guide:receiver=incoming@pivot` 只改变通过引导区的火的运动，`supply_flame` 用独立的时窗与额度投入新火。`take`、`lift`、`sweep`、`feed` 只是这份[装配](../../game/data/magic_v0_5/flow/assemblies.json)的四个本地端口。手势只在工坊给出，图本身不知道炉具、路径的目的地或哪一处该燃烧。

以下命令只重组已有条款。新建的研究输入停在临时目录。用[第 322 组](../../game/README.md#live-flame)作初态，此命令下外部图需要手动移动副锚。换 `present` 为 `incoming` 看补生，拿掉 `:receiver=present` 改为影响空气。

```sh
cat >/tmp/active-region.json <<'JSON'
{"regions":{"area":{"shape":"sphere","radius_m":0.655}},"uses":{"draw":{"region":"area","window_s":[1.05,2.12]}}}
JSON
python3 -m tools.magic_dsl_v0_5.exporter --flow --study draw=regional_pull:receiver=present@pivot --inputs /tmp/active-region.json >/tmp/active-draw.json
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 322 --flow-study /tmp/active-draw.json
```

<a id="phenomenon"></a>
**外部图与同一套输入。** 相界台 `--flow-study` 默认由人控制。显式追加 [`--replay-inputs`](../art_assets/evidence/gather_release/README.md#replay) 时，沿用该组已录的参照、开度、释放或取消。轨迹指名而图内没有的开度口在试放前报错。录制端不能指定实际受体、施力、后继资格或触面时刻。独立操纵入口仍由玩家按键驱动。此开关只属于工坊，不进入 DSL。

<a id="free-hand"></a>
### 多份独立准入与现场参照

[操纵工坊](../../game/README.md#free-hand)在[装备清单](../../game/art_lab/atomic_studio/hydric/hand/stations.json)中把输入映到已声明端口。五份既有条款组合分别提供供给、持续取用与反向引导、当下取用、空气平推与回旋、物质托引与回旋。场地仅给初态。运动图不携带时码或镜头。[SpatialHand](../../game/runtime/spatial_hand.gd)只解算参照，附着复核账本代次。指物获得深度，不授予控制权。

[LiveCast](../../game/runtime/live_cast.gd)每份图独立准入和计量。持续按下时漏给的口归零。由按住转为全部关闭时，请求一次正常释放。对于已有单次接续的图，只把已解码的 `follow_release` 后继口在本次按住期间最后明确提交的开度留给该后继。同一步内先调低或关口再松手，按较低值执行。调高须先经世界步提交。没有提交过就保持零。释放与重按同帧时先结清原图，重按仍有效才另起一次。打断、失焦、失去操作参照或无效输入清除待发开度，不能借此触发后继。

举例见[聚放同拍对照](../art_assets/evidence/rolling_bloom/README.md#play)。同一口在工坊可绑定多个键，任一按住即使用当前开度，重叠不叠加。显示的「本拍已出力」只读触发项最近区间的正实得。后继启动仍由[执行器](../../game/world_law/dag_process_runner.gd#L440)复查，开度、实际覆盖、余额与剩余时窗共同限制新增作用。该路径不开放分批松手、独立局部事件或重新取得指定旧份。

所有执行器在同一物质步提交。仅同一装备范围内，分布式空气域的相同账本、代次、现场控制票、施术者和付款方能共用一张在途控制票。首份正常取得，最后一份释放。动作仍各查授权并扣费，普通刚体和物质所有权不放宽。计量反馈只读。检视层空域跳过和积分采样不改变物质步与准入。详见[工坊实测](../art_assets/evidence/free_hand_play/README.md)。

## 从局部现象取得有限供给

[证据与运动交接](../art_assets/v2/phenomenon.md) · [工坊 304–318](../art_assets/evidence/phenomenon/README.md) · [组合输入](../../game/data/magic_v0_5/flow/assemblies.json) · [离线准入](../../tools/magic_dsl_v0_5/flow.py) · [运行期准入](../../game/world_law/runner_ops/flow_admission.gd)

`0.5.flow.1` 的区域操作可选 `holding`。省略时继续用原来的供给。填写后，从现场实得的热或机械能支付该项输出，控制仍按全图报价。没有一项物质会因引用现象自动增加。对象绑定、控制上限、作用范围、时窗与实际来源都要分别成立。

下面摘出第 304、305、306、310、311、312、314、315 组复用的两项装配输入。局部名 `hand` 与 `@pivot` 可替换，只有后者指向既有副参照。初态、控制输入和地点留在世界宿主中。

```json
{
  "programs": {
    "borrow_local": {"hand": "energize_region@pivot"}
  },
  "parameters": {
    "borrow_local": {
      "hand": {
        "region": "origin", "radius_m": 0.37, "window_s": [0.31, 8],
        "transfer": "excitation", "power_w": 250000, "total_j": 220000,
        "holding": {
          "evidence": "reaction", "charge_s": 1.84, "capacity_j": 155000,
          "draw_w": 93500, "release_w": 68000,
          "width_m": 0.058, "response_s": 0.048, "speed_m_s": 5
        }
      }
    }
  }
}
```

| 约束 | 准入与执行 |
|---|---|
| 来源 `evidence` | 气体正向换热可用 `reaction`（只认实际气相反应）、`excess`（气体显热）。连续空气运动可用 `rotation`（实测局部旋转）。禁用冲量、普通物体、负向放出、无权气域与跨通道兑换。热端同时核查取热和给热权限 |
| 时间 | `window_s` 缺省用全合同。窗内前 `charge_s` 秒只取，余下时间只放，二者不在同一物理步重复支付。取得期须大于 0.033 秒且短于有效窗。丢失引用后关入口。实得为零时允许无可见结果 |
| 成本 | `capacity_j` 是最高储备。热端不超过 `total_j`，运动端受机械总额限制。`draw_w` 和 `release_w` 都为正且不超过原操作功率。原报价加绑定、移动速度与按通道系数计的 `draw_w + capacity_j / 有效窗秒数`，再进全图预算。实际余额只从可用状态扣款产生，途中不会改从法力补差 |
| 空间 | 单条款单作用，限有界球形取用区，空气域一次选取、分布受力。给出的球限定范围。`width_m` 约束放出宽度，不能越出范围。`response_s`、`speed_m_s` 控制响应与参照追随速率。实际位置随介质和障碍变化，没有球形实体 |
| 结束 | `DAGProcessRunner.support_status(局部名)` 读当前步与来源、实得、支出、剩余及跨支撑边界撤掉的量。收支按微焦。`withdraw`、`sustain`、`support_closed` 分别记录真实取得、放出及关闭，失选与排队后失权可见 `observation_closed`、`withdraw_refused`。未用能量不折算法力 |

[热端整图](../../game/data/magic_v0_5/flow/admitted/borrow_local.json)只将 `transfer` 改为 `heat` 就只给显热。[运动整图](../../game/data/magic_v0_5/flow/admitted/borrow_motion.json)用 `turn=air_turn` 先驱动现场，`hand=air_turn@pivot` 在该项停止后取得旋转动能并另行做功。`warm=heat_liquid` 单独加热水，水汽只负责让风显形。把第二项改为 `air_push@pivot`，重新报价、重新准入，受力与取能限额随条款改变，见[同机位换输出](../art_assets/evidence/phenomenon/outputs.jpg)。七份 `borrow_*` 是工坊组合例，没有新增对应的学习条款。仍未开放分合、跨气域续接或跨通道转化。

<a id="combustion"></a>
## 主线Ⅳ · 空气中的能量与分散来料

[局部燃烧和材料交接](../art_assets/v2/combustion.md#handoff) · [工坊第 272–303 组](../art_assets/evidence/combustion/README.md) · [条款](../../game/data/magic_v0_5/flow/clauses/) · [共用限额](../../game/data/magic_v0_5/flow/mixture_contract.json)

继续使用 `0.5.flow.1`。普通燃烧根据余料、温度、湿润、通风与暴露面生火。下表两项与[主动生火](#live-flame)均以实际空气域为许可对象，必须通过区域内 `air` 选择和控制票据。受体传热、热解、着火、断开、照明和火星都不作为指令。

| 作用 | 材料与来源 | 准入量 |
|---|---|---|
| `Exchange / exchange_heat` | `air`，`Borrow @selection` | `selection: mixture`，`direction` 为 `supply` 或 `extract`，`power_w` 与 `total_j` 同时约束 |
| `Create / metered_dispersion` | `volatile`，`Create @caster` | `selection: mixture`，`rate_kg_s`、`total_kg`、局部 `velocity_m_s`，对实际新增质量单独扣款 |

### Ⅰ–Ⅳ 收束后的区域输入

`energize_region` 与 `disperse_fuel` 是两项独立许可。前者允许交换能量，后者允许创生本版的等效可燃气。供能省略 `transfer` 时为 `heat`，只改变显热。选择 `excitation` 时必须为正向供给，由气体本构分配热与辐射。取热受当地余热限制。普通燃烧、外来燃气点燃、直接生火与局部激发在同一个空气域结算。输入里没有焰型、色彩、光强、能否点燃或传火距离。

同一条款可以出现多次，每次占一个独立端口。`tracking=fixed / begin / follow` 分别在 `cast / enter / live` 采参照。加 `@pivot` 改挂点。`--inputs` 提供可选的 `intervention` 物理参数。键是本次出现的端口名。下表所列字段还须在该条款的 `execution_boundary.modifier_slots` 中明确开放。

| 输入 | 约束与解释 |
|---|---|
| `regions` → `uses.*.region` | 复用局部几何。球形使用 `sphere` 与 `radius_m`，路径使用 `path`、`radius_m` 和 2–8 个 `points_m`。可按次覆盖引用的半径。闭合路径显式回到首点。无隐式圆角。选择包围半径为最远顶点距原点加截面半径。 |
| `line_weights` | 路径每个顶点一个相对线密度，非负、峰值为 1、闭合时首尾相等。按弧长线性插值、分段积分、归一。省略为均匀。球形不接受此项。 |
| `window_s` | 从本节点激活起算的半开时段，不能越过合同。实际步和时段取交集。关闭后不追补。 |
| `rise_s / fade_s` | 仅持续供给的开度过渡，单位为秒。各自可省略。两者共用本次时窗和额度。 |
| `power_w / total_j / direction / transfer` | 功率与累计上限、方向与物理途径。正负支出分别计价。 |
| `rate_kg_s / total_kg / velocity_m_s` | 创生速率、累计上限和局部发射速度。按实发毫克付费，消耗或出域不重开额度。 |
| 空气运动 | 分布模式可共用区域、密度和时段。[局部方向](#spatial-guide)只复用几何与时段。原有运动律、轴向、受体、冲量、功与权限仍按该条款。区域参数槽暂不扩展到刚体选集、固液输送或生长。 |

从仓库根目录运行。以下三个端口共用一段局部几何，开窗、密度和额度各自独立。删去端口时也删掉它在 `uses` 中的参数。省略 `--inputs` 时使用条款默认值。示例用于研究编排。战斗不能临时填入未经准入的新值。

```sh
cat >/tmp/region-inputs.json <<'JSON'
{
  "regions": {
    "r": {"shape":"path", "radius_m":0.17, "points_m":[[-0.81,0,0],[0,0,0],[0.81,0,0]]}
  },
  "uses": {
    "q": {"region":"r", "power_w":420000, "line_weights":[0,1,0], "window_s":[0.1,0.55]},
    "m": {"region":"r", "rate_kg_s":0.02, "line_weights":[0,1,0], "window_s":[0.05,0.6]},
    "w": {"region":"r", "window_s":[0.4,0.8]}
  }
}
JSON
python3 -m tools.magic_dsl_v0_5.exporter --flow --study q=energize_region m=disperse_fuel w=air_push --inputs /tmp/region-inputs.json > /tmp/air-feed.json
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 283 --flow-study /tmp/air-feed.json
```

[学习端](../../tools/magic_dsl_v0_5/flow.py)与[运行端](../../game/world_law/runner_ops/flow_admission.gd)重算选择包络、受权质量、体积、跟随、功率、储能、发射动量与功。按质量率乘等效热值计入热功率上限。程序名与区域别名不决定执行结果。工坊已有通风初态不被外部输入覆盖。正式宿主仍须提供域、账户和权限。

[空间积分](../../game/world_law/capabilities/region_measure.gd)沿前后真实姿态在生效区间内采样，步内至多 5 个时间片、合计至多 48 个位置。能量与物质按累积权重的整数差分分配，整步只领一次。有供给采样中心出域则整次不开口。在域内按局部可达气格归一，单个采样全被遮蔽时该份正热计入损失、物料计入流失，取热只交实际可抽量。空气运动在开放面合并空间权重，直接控火在现有份额上合并。两者共用总功与冲量限制。极细截面、狭窄开口和快速扫掠受格距与步长限制。没有接入按物质批次事件自动接续。

原有七份定形或定量条款已[归档](../../archive/vfx_source/combustion_studies/README.md)。旧工坊用[输入数据](../../game/data/magic_v0_5/flow/assemblies.json)重复运用同一条款。换形状或换供给不要新增学习条款。见[同功率对照与外部重组](../art_assets/evidence/shared_world/README.md#inputs)。

<a id="air"></a>
## 主线Ⅲ · 对一处空气施力

[空气与分散介质](../art_assets/v2/air.md) · [工坊对照](../art_assets/evidence/air/README.md) · [已学条款](../../game/data/magic_v0_5/motion/clauses.json)

沿用下文的机械干预和六面准入。把 `BodySet` 的介质明确收窄到 `["air"]`，按 `Locus` 获取，选择与施力用同一参照、同一非空半径。只接一个空气域，`members=1`、`support=distributed`、`allocation=mass`。按密度和连续覆盖体积估算受权质量，最多占用该域的总质量。单个路径贡献用首球加沿折线扫过的圆柱，取其与选取包围球的较小值。重叠和圆角不减报价。网格步长不参与授权。空筛选不会抓走环境空气，不能混入刚体组，也不能扶正、随体偏心或拿它充当单件跟随物。物件在风中受到的附带作用由现场结算。

`air_push` 与 `air_lift` 用同一个加速律，方向和限额不同。`air_turn` 给切向引导，`air_brake` 抑制相对运动，`air_pulse` 使用一次冲量。各输入在同一空气上合算，分别受冲量和功的上限约束。反向输入有各自成本。热量仍由 `exchange_heat` 和对应材料句柄申请。`heat_liquid` 明确指定可汽化材料的液相，去热区域未限定相态时可先与相交的悬浮份额换热，剩余额度才流向固液。没有水或没有有效接触时不会给出雾或冷凝水。

用已有物质检视台检验新组合。此例在第 184 组提供的初态上单独登记环境空气，两个新端口名只在这份输入中有效。用下文的 Python 环境，按[工坊入口](../../game/README.md#air)重建原生库。

```sh
python3 -m tools.magic_dsl_v0_5.exporter --motion --study breeze=air_push swirl=air_turn@pivot > /tmp/air-study.json
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 184 --air --flow-study /tmp/air-study.json
```

`--air` 在缺少空气的兼容旧台面上加入一个局部域。单用 `--flow-study` 时停用录好的操作，可拖动参照、分别调节两个端口并撤力。轨迹、颗粒、折光、着色与声部不属于 DSL。

<a id="motion"></a>
## 主线Ⅱ · 作用于现有对象的机械输入

[交付与边界](../art_assets/v2/motion.md) · [组合检视](../art_assets/evidence/motion/README.md#fresh) · [机械约束表](../../game/data/magic_v0_5/flow/motion_contract.json) · [已学条款样本](../../game/data/magic_v0_5/motion/clauses.json) · [可复拼输入](../../game/data/magic_v0_5/motion/assemblies.json)

`0.5.flow.1` 在原六面合同中增加有界的机械贡献，沿用 `ClauseLinker → AdmittedRecipe → DAGProcessRunner`。本节描述用 `motion` 明示受力的基础路径。后续 [G1 单次后继](material_processes.md#organize-boundary)只在 `.3` 的受限条件下复用它。原有材料引导、旧版冲量与旧世界的重力操作按各自原义解释。没有给表现层增加决定去向的权限。受力不蕴含取料、换相、创生、拆连接或穿越障碍的能力。

| 层次 | 填什么 | 上限与失效 |
|---|---|---|
| 对象与来源 | `Concepts.nature = inertia` 标识可受力的量。`Subjects` 使用 `Material`、`Borrow @selection` 和以 `aim` 为参照的球形 `Region`。选择子由有权 `BodySet` 给出，或从 `Locus` 在已有范围内获取。照常核对介质与标签 | 锚点可提供位置。只有已登记、可动、未被他人占用的有效实体或持有 `act` 权限的物质能接受输入。静态布景、材料代理副本、失效和多重登记的普通刚体不可借此受力 |
| 成员 | `motion.selection` 取 `once` 或 `entering`。`members` 限制本项人数。区域通常按当前质心距离、世界键排序。指定材料点时见下文。物质的所有采样共用一个资格 | 固定选集入场须非空，超重拒绝。离开范围停止受力且不换人，原成员回来可恢复，票据失效则退出。持续接取须有范围，允许空场，跳过超额成员，离开后释放该项占用。已有单件参照必须另有权使用 |
| 作用位置 | `bulk` 以质心求同一速度变化，`distributed` 按局部相对速度分布，`patch` 在 `body` 或 `aim` 坐标给出 `offset_m` 与 `patch_m` | 有限作用区和选择范围都生效。刚体偏心点必须在碰撞体内部，材料只对实际覆盖的份额施力。刚体分布用与惯量二阶矩相符的六个对称点近似。多块或混合物没有唯一朝向时，不接受随体偏心点或扶正 |
| 运动请求 | `Drive` 可抵重、沿轴加速、一次冲量，或用 `guide_velocity` 制动、引向距离或平面、切向引导、扶正。`Constrain.normal_boundary` 约束球域内侧或外侧 | 参照在施放、进入或每步取样。随动点速度含角速度。参照跳变超出可追踪速度时重置采样并跳过当步。限界只对法向施力，空间没有硬碰撞壳 |
| 分摊与强度 | `allocation` 取 `mass`、`equal`、`radial`，按质量、件数或随距离线性衰减的权重归一。`rise_s` 设起力时间，`gain` 只能缩小投入。持续项限制 `max_force_n`、`max_accel_m_s2`、`power_w`，瞬时项限制 `max_impulse_ns`、`energy_j` | 每项共用一份额度，受限或落空留下的份额不会变成另一个对象的额外推力。瞬时项只在固定选集首次有效打开时提交一次。保持、再按和增加子步都不重发。按件计算的支出不随三角面、碰撞凸包或物质采样数增殖 |

**计价与并行。** [离线准入](../../tools/magic_dsl_v0_5/flow.py)与[运行期复核](../../game/world_law/runner_ops/flow_admission.gd)读同一份约束表及[既有费率](../../game/data/magic_v0_5/flow/tariff.json)。按占据范围、成员上限、控制精度、速度、力、加速度、功率及授权质量定价。冲量与能量上限在启动时购买。持续费随有效输入与授权时间累计。相反方向的两项都要计入，净功不抵扣支出。现行单图合计可控制至多 16 个不同世界地址，至多 3 条单件精控，单项功率上限 180 kW，持续功率总上限 360 kW，瞬时合计不超过 6,500 N·s 与 45 kJ。数值是原型档位，[16 件混合对象的检视](../art_assets/evidence/motion_continuity/README.md#cost)只覆盖给出的输入规模。

**对形式编排的限制。** 以上数值是旧口径，不能从精控条数推出阵位数。新结构需同时限制实际受体、同时可独立改变的持续目标、一次性事件与窗口、整轮累计和瞬间峰值。位置参照和上层分组不授予控制。受体可独立操纵、现有余权和动作先后分别判断。改变真实目标、作用、控制权或时窗时，先导出带单位的有限合同，按[六面准入](magic_language_and_compilation_spec.md#organize)双端核验；合同上限与实际开销分开校验，不因增加一个站位就重复计件。作用范围、真实受力支撑与期望目标分开取，详见[机械专题](../art_assets/v2/motion.md#organized-motion)。

同图的并行机械项可共同作用，由同一张票据持有对象。每一项用同一步的现场状态算请求。刚体在提交前、材料在子步内核对叠加后的能量。普通刚体以真实惯量交给 Jolt，材料把局部载荷送进原本的求解，已委派的固体先读回，再决议当前步的运动归属。`ChannelReceipt` 记录请求、上限、实际线角冲量、净功和液相所得。角冲量以步初质心为参考，已施加冲量与后续接触分开。`SpellReadoutBus` 只通知观测者。详细交接见[驻留与兼容](../art_assets/v2/matter_foundation.md#handoff)。

**复拼。** 使用仓库的 Python 环境及 [v0.3 依赖](../../tools/magic_dsl_v0_3/requirements.txt)，从根目录运行。`--motion` 选择独立的样本集合，仍走相同编译器和 `--flow-study` 入口。左侧名称只在图内引用。`@pivot` 可把有相应输入的条款挂在另一个现场参照。`--motion --check` 核对 52 份样本（含Ⅲ新增 17 份），`--flow --check` 单独核对原有图。

```sh
python3 -m tools.magic_dsl_v0_5.exporter --motion --study up=balance ring=distance spin=bend plane=altitude > /tmp/motion-study.json
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 210 --flow-study /tmp/motion-study.json --pause
```

把 `ring=distance` 换成 `ring=enclose`、`ring=reach`，或完全删掉这一项。还可用 `up=balance high=one low=one@pivot` 控制两个参照，或给已有水域用 `up=balance plane=altitude cool=chill_region`。后者须由宿主另行提供换热权限。当前是独立并行输入，不支持把机械项插入计时接力图、在断裂后自动重选锚点或把一份库存的权限扩张到另一份。

<a id="follow"></a>
### 材料范围与持续施力

先用 `selection` 选世界对象，再用可选的 `motion.follow` 限制同一份物质里的受力资格，最后由作用域、`support` 和剩余额度计算实际载荷。省略 `follow` 时保留 A–C 的刚体与物质共用语义。加上这个字段只允许具备精细物质坐标的成员。普通刚体没有内部份额，选集不得偷偷退回整件。一个贡献内的并行操作必须共用同一范围，`attitude` 不接受材料子集。

| `follow.basis` | `phase` 与附加字段 | 断裂、换相和来料 |
|---|---|---|
| `original` | `any / solid / liquid`，仅 `selection=once` | 在绑定时标记现有原料。后续子片仍共用原额度，冻接的新料不会自动取得直接施力资格。只托固相时，即使融尽，存活的原料标记仍可等到再冻结。 |
| `component` | 仅 `solid` 与 `once`。必填 `frame=aim / body`、三维 `offset_m`、正数 `seek_m` | 首次在有限半径内找真实占据点，仅标记当时与它相连的材料。之后取原料标记与该点当前连通部分的交集。坐标失去实体就结束，不搜索近邻。 |
| `current` | `any / solid / liquid`，可配 `once / entering` | 每步复查同一有权世界地址内的现有存量。新料也要受质量上限、来源与权限检查。没有跨地址借料的权利。 |

`component` 的偏移长度与首次搜索距离之和不得超出作用域半径。`body` 需要入场时存在可靠的随体坐标。`aim` 按实际命中点到探针的距离择近，旧实现同距时按世界键决定。这个平局处理只记录旧行为。新增编排不能拿键值、内部次序或采样顺序决定名额、侧别和动作先后。应有可感知的合法次序，等价且不可拆时同组处理，无法满足则明确失败。点选决定哪块材料合格，`bulk` 仍作用于该部分整体，`patch` 才以同一点为中心并另填 `patch_m`。其它带 `follow` 的局部载荷采用 `aim` 坐标。

成员数、按质量分摊及授权上限依据保留的份额。相态过滤只减少能收到载荷的部分。持续输入占用的能力仍计费，实际冲量可以为零。`retained_mg`、`eligible_mg`、`chart`、作用点、液相所得与总冲量分开读。整个选集失去材料点时报告 `motion_material_lost`，失权报告 `motion_authority_lost`。其它独立过程仍须各自通过准入。每件的范围和材料点费用在[机械参数表](../../game/data/magic_v0_5/flow/motion_contract.json)中给出，模型与检视台都无权改价。

`balance / still / raise / altitude / reach` 已声明 `portion` 和 `limit` 两个可选槽。`stock / ice / flow` 取原料的全部、固相或液相，`present / solid` 取现有全部或固相。`positive / negative` 是两种随体偏移样本，`point` 在瞄准处取材料点。`limit=one` 只能收窄成员数。`traction` 另示局部施力。这些是工坊的有限选项，槽名不会进入物质求解。下例把抵重、追随、制动共同绑定到一个手指选取的连通部分。换掉某条或撤掉制动，再观察松手后的运动。

```sh
python3 -m tools.magic_dsl_v0_5.exporter --motion --study \
  g=balance:portion=point,limit=one pull=reach:portion=point,limit=one brake=still:portion=point,limit=one \
  > /tmp/motion-grip.json
.local/godot/Godot.app/Contents/MacOS/Godot --path game \
  res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 229 --flow-study /tmp/motion-grip.json
```

第 229 组在手动指物前等待。按住 `⌘` 或 `Ctrl` 在材料上左拖，松开再选另一件。[实机与读数](../art_assets/evidence/motion_continuity/README.md)列出这个入口的边界。

<a id="solid-growth"></a>

## 造型从实际到场的截面与接收面产生

[技术路线与批内清单](../art_assets/v2/solid_morphology.md) · [实机复拼](../art_assets/evidence/solid_morphology/README.md#fresh) · [条款](../../game/data/magic_v0_5/flow/clauses) · [装配](../../game/data/magic_v0_5/flow/assemblies.json) · [过程](../../game/data/magic_v0_5/flow/sequences.json)

| 可编排的量 | 准入与执行边界 |
|---|---|
| 截面、分布、许可范围 | `supply_surface` 增加 `size=compact` 和 `size=narrow`，全宽、全深分别为 0.089 × 0.089 m 和 0.184 × 0.037 m。`scope=tall` 只限制许可体积。实际供给受来源、范围、阻挡与接收位置约束。空间空着可以一直空着 |
| 悬凝、附面、方向和承托 | `surface=attached` 要求实际接收面。`bias_outlet` 为新料提供方向偏好，`support_solid` 另行购买受力。给旧冰加一个方向而没有新料不会再雕刻旧体。定向、支撑、换热和入口均可独立撤掉 |
| 液体入流 | `release_section` 创生和 `draw_section` 取用库存共用 `thread`、`narrow`、`ribbon` 三种截面。`pace=seep / run / jet` 分别选 0.26、0.78、2.80 m/s 的出水速度。它只改已有的 `speed_m_s`，不扩大质量额度和采样上限，也不保证一股连续的水柱 |
| 生长与换相 | 向现场追加固料仍走已获权的固相供给。取用液态库存后以固相抵达需要充足冷端。现场液体沿面流动、冻结与退融只用原有输运和换热。`via=surface` 对露面取热，`via=phase` 要求存在相界。二者不可无条件替代 |
| 局部选择 | 需要只托住初始冰时，承托与制动过程各用 `select=once`。后来落下的水、凝成的碎冰不受这项持续选择。要跟随材料时使用现有 `track`，失效后停止该引用。新的一次寻址由另一次调用发起 |

新增的是条款修饰槽 `inlet_speed`。仅 [schema](../../tools/magic_dsl_v0_5/schema.py) 中已声明截面、以液相进入的单一创生或取用操作可声明此槽，[flow](../../tools/magic_dsl_v0_5/flow.py) 仍按替换后的完整操作准入、定价。正式 DAG 只看到原有数值及权限。入口、空间与方向的选择不会指定峰数、冰墙顶线或表面材质。

### 在检视台直接复拼

在已安装导出依赖的仓库根目录执行，`GODOT` 与原生构建见[运行说明](../../game/README.md#固液相界检视台)。三个局部名可以任取。先只改变 `size`，再试加 `,surface=attached`。下面的外部图接管工坊，只借第 103 组的空间参照和初态，不播放它的手势。

```sh
trial=$(mktemp -d)
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --outlet fixed --study \
  seed=supply_surface:size=narrow,profile=center,flux=small \
  drift=bias_outlet balance=support_solid > "$trial/form.json"
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn \
  -- --desk 103 --pause --flow-study "$trial/form.json"
```

接手有库存的液态水时可只用 `--flow --study intake=draw_section:size=thread,profile=even,pace=run` 重新导出。省去上例的 `--outlet fixed`，取水位置来自真实库存。相界台初始相机通常看向接收处，需转向水源才能看见出水。需要有界的连续接触时，用 `--processes` 提供各实例的过程对象，见 `wet_rim` 与 `chill_skin`。入口、热端和相态的接续来自工坊逐次准入的图，工坊记录的拖动和切图时刻不进入 DSL。

<a id="flow-phase-filter"></a>

## 受力范围随相态变化

同一批料可以同时受到不同作用。空间选集先限定有权接触的物质。施力时，`phase` 再按当步实际相态缩小范围，下一步重新检查。离开液态引导的冰保留当时的运动，仍受重力、碰撞和其他适用约束。融回来的水只有在范围内、仍被选择且作用还开着时才会继续受力。操作命中相态与[热量经过哪一个界面](thermal_interfaces.md#phase-motion-transfer)分开判断。

[限界条款](../../game/data/magic_v0_5/flow/clauses/bound_section.json)声明可选的 `phase_filter` 槽。可以将 `bound_section:scope=capsule,side=outside` 保持原样，或者追加 `,phase=liquid` 或 `,phase=solid`。省略时沿用原图对两相施力。该槽只允许已有材料句柄上的单项、尚未限定相态的 `normal_boundary`、`guide_velocity`、`counter_gravity` 或 `accelerate` 声明。它不能改写已限相的操作、供给、热量、相态转换或锚点权限。其他条款没有声明就不能填这个槽。链接后仍使用原有操作的 `phase` 字段，重复改写与无权输入会被拒绝。

### 复拼一组流动边界

[装配源](../../game/data/magic_v0_5/flow/sequences.json)的 `cold_sheet` 将 `boundary` 绑定到[副锚](../../game/data/magic_v0_5/flow/assemblies.json)。初次取热、局部供热、再次取热通过到时接续。换热只在有合适材料的地方兑现。第 93、100 组共用[已准入图](../../game/data/magic_v0_5/flow/admitted/cold_sheet.json)，只改变[副锚录入](../../game/art_lab/atomic_studio/hydric/phase_desks.json)。[只改作用相态](../art_assets/evidence/phase_continuity/filter.jpg)的三路对照还在相同的第 93 组输入上，分别替换上述一个槽位并重新准入。

第 95 和第 99 组也共用一张图。接触事实和时间窗控制发生时机，`via=contact` 限定热量能通过的实际足迹，后一次 `via=phase` 要求已有两相界面。若冷端错过水面，后续计时虽会推进，空处不会补出一条冰迹。第 98 组只在受接触门控的过程内增加 `period_s` 与 `on_s`。

改动装配源后由 `python3 -B -m tools.magic_dsl_v0_5.exporter --flow` 重建图，用同命令加 `--check` 比对。新建研究输入时使用新的装配标识，保留旧图和观察组。工坊可用 [Shift 拖动](../../game/README.md#固液相界检视台)比较单路开度，移动参照的录入不因调节这一项而停下。

<a id="flow-motion"></a>

## 2026-12-16 · 独立旋流、有限曲线与移动边界

[液体运动交付清单](../art_assets/v2/liquid_motion.md) · [实机与对照](../art_assets/evidence/liquid_motion/README.md) · [工坊输入](../../game/art_lab/atomic_studio/hydric/phase_desks.json) · [可选组合](../../game/data/magic_v0_5/flow/assemblies.json)

| 语义 | 执行与上限 |
|---|---|
| `guide_velocity.mode=swirl` | 对持权的液态水沿局部圆柱 Y 轴的切向施加有限冲量。设 `x = 距轴距离 / 圆柱半径`，目标切速为 `speed_m_s × 2x/(1+x²)`。响应时间、加速度、边缘衰减和剩余预算共同限制本步作用。径向来流、沿轴输运和承托各自独立。旧 `circulate` 仍保留自己的径向响应 |
| `path.points_m` 与可选 `round_m` | 每个弯角在相邻边各让出至多半段做圆弧。至少三个顶点后重复首点可闭合。作用、选集与取热共用局部距离和切向查询。按原折线路程报价，圆角和自交不折价 |
| `along_path` 的 `scope`、`pace` | `along` 使用截面速度分布，沿弯道按实际顺流速度平方和曲率提出转弯量。超过能力可以脱流。开放路径越过出口即停止引导，另购的边界仍可在端部生效 |
| `bound_section` 的 `side` | `side=outside` 保留边界外侧。相对参照施力时考虑运动，突变时断开旧扫掠。作用范围内没有来水就不会生成水膜，作用不足会渗漏 |
| `--aim 端口名=pivot` | 只重绑指定条款实例的 `Locus` 类型 `aim` 到宿主声明的副锚。不能改绑物质、出口、供给权或冷、热端。缺失的实例、错类型与未知参照拒绝链接 |

`pace` 与 `side` 只能从对应已学条款声明的 `guide_response`、`boundary_side` 槽选择。改绑定仍要全图准入与世界记账。第 81–87 组的工坊录入只提供操作。第 88 组 `surface_turn` 在[有界过程](../../game/data/magic_v0_5/flow/sequences.json)内接到 `chill_at` 的 `via=surface`，冷端位置与旋转轴独立。改变水的方向无需重写换热操作。

### 在新端口名下重组

从仓库根目录执行，先按[检视台说明](../../game/README.md#固液相界检视台)完成导入和原生库重建。这里把出口、复弯、旋流、承托分别命名，沿用第 83 组的初始条件。外部图接管后不再播放第 83 组的工坊操作。按 `P` 切到副锚，右拖移动旋流轴。再按 `V` 关水看尾流。

```sh
work="$(mktemp -d)"
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --outlet fixed --aim eddy=pivot \
  --study pour=release_section:size=small,flux=steady \
  carry=along_path:scope=bend,pace=swift eddy=swirl:scope=core,pace=fast \
  rise=sustain_liquid > "$work/bend.json"
.local/godot/Godot.app/Contents/MacOS/Godot --path game \
  res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- \
  --desk 83 --flow-study "$work/bend.json"
```

2026-12-13 · `magic_dag_v0_5` / `0.5.flow.1` / `flow-1` · [规范 §4.3](magic_language_and_compilation_spec.md#43-运行期动态托管与多阶段对象边界) · [工程基座](engineering_foundation.md) · [两批交付单](../art_assets/v2/flow_constraints.md) · [空间涌泉图文](../art_assets/evidence/flow_supply/README.md) · [借池水图文](../art_assets/evidence/flow_resolution/README.md)。原片 `outlet.mp4` 和 `cistern.mp4` 为当时检视资料，按[涌泉清单](../art_assets/v2/supply_delivery.csv#L14)和[石池清单](../art_assets/v2/resolution_delivery.csv#L9)核对。2026-12-24 核对时，工作区未见这两份录像。

## Ⅴ　入口、定向和换材料

[六批交接](../art_assets/v2/material_response.md) · [外部研究图的同机位实机](../art_assets/evidence/material_response/recipe.jpg) · [相界台操作](../../game/README.md#固液相界检视台) · [准入图目录](../../game/data/magic_v0_5/flow/admitted)

第 31、32、33 组直接复用 `deposit_band`、`deposit_strip` 和 `deposit_field`。前者不移动入口，也不调节强度。后两组分别操作阀门和入口倾角。`supply_surface` 提议进入固相的授权量、分布和接触条件，`bias_outlet` 只调节新料在该参照附近的方向偏好，`support_solid` 独立抵消自重。没有侧刃数量、亮边、粉量、音色或表演时间槽。第 34 组的降雪和风由现场提供，另有供给和热账。没有给施法图附加免费可用的雪。

下面的三条款没有放进预置列表。在仓库根目录导出后，载入 `center.json` 与 `edge.json` 分别看一次。第 15 组只提供起始现场、机位、授权和竖直入口，外部研究图关闭原录入。两份图只换分布。再把 `large` 换成 `deep` 或改用 `--desk 31` 的倾斜入口。`offer`、`sky` 和 `brace` 是当地端口名。省去 `sky=bias_outlet` 再编译可研究无方向干预版本。检视时按 `J` 只切开度，不改构筑或重报价。

```sh
WORK="$(mktemp -d)"
for weight in center edge; do
  python3 -B -m tools.magic_dsl_v0_5.exporter --flow --outlet fixed --study     "offer=supply_surface:size=large,profile=$weight,flux=steady"     sky=bias_outlet brace=support_solid > "$WORK/$weight.json"
done
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn   -- --desk 15 --flow-study "$WORK/edge.json" --pause
```

金属仍取独立的材料和批次。第 36 组先用 `form_metal` 再接 [narrow_flow](../../game/data/magic_v0_5/flow/admitted/narrow_flow.json)，只给已有 [release_metal](../../game/data/magic_v0_5/flow/clauses/release_metal.json) 的截面槽增加 `thread` 选择。它是 62 × 50 mm 的椭圆口，入场速度 2.8 m/s，额定上限 50 kg/s，总授权上限 170 kg。手动复拼可用下方命令。研究图各端口默认全开，先把 `draw` 与 `add` 都调到零再放行。`V` 只控制后续供给，冷热端保持可调。要重放接续浇注的全部输入，可直接选第 36 组且不加 `--flow-study`。

```sh
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --outlet fixed --study   feed=release_metal:size=thread tide=support_metal draw=cool_melt add=remelt > "$WORK/pour.json"
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn   -- --desk 36 --flow-study "$WORK/pour.json" --pause
```

截至Ⅴ，`0.5.flow.1` 共 73 张图。Ⅵ-A 另有 18 张 `0.5.flow.2` 图，复用下述权利、供给和交换。见[编排与接力](material_processes.md)。第 37、38 组更换时另行准入并开立对应的物质域，不能给已存在的水直接改材料类型。手动接力先比对批次，再由运行器审查输入、权限、代价和约束。导入文件只带图，不授予世界权限。

## 固体怎样参与世界

2026-12-16 UTC · [Ⅳ 运行时和交付范围](../art_assets/v2/structure_and_custody.md) · [同输入干预记录](../art_assets/evidence/structure/README.md)

此轮沿用原准入图。第 22–25 组都用 [support_span](../../game/data/magic_v0_5/flow/admitted/support_span.json) 的带状供给、抵消重力与局部冷热，角色、配重和支座独立来自世界。相同固体在跨中、支座上方和失去支撑时得到不同结果。第 28 组接力 [deposit_wet](../../game/data/magic_v0_5/flow/admitted/deposit_wet.json)，在原固面附近计量补冰，单独开关供热。第 29 组在同一批悬水上依次收束、取热和撤力，用局部换热接回已托管的冰。第 30 组从现场存水取热，沿用相同的接触接口。

`world.supports`、`world.inputs` 属于检视台的场景输入。支点、撞击、裂面、可通行性和运动积分权不由构筑报价或指定。精细批次仍使用原有物质句柄、代际和权属。作用区域按接回后的实际位置筛选。片号仅供同一批次内部的碰撞、连通和交接使用，透明度、断面散射、代理和检视颜色均不进入语言层。

## 已有表面与定向供料

2026-12-16 UTC · [固液主干与交付清单](../art_assets/v2/matter_foundation.md) · [同机位证据](../art_assets/evidence/foundation/README.md) · [启动和按键](../../game/README.md#固液相界检视台)。`0.5.flow.1` 仍走已学条款、声明槽位、整图再准入、`DAGProcessRunner` 与原有账本。战中没有模型调用。这里的名字只供装配和复查，不定义玩家词义或法术目录。

### 三项独立决定

| 构筑选择 | 装配位置 | 运行边界 |
|---|---|---|
| 空间与参照 | `Subjects[].spatial` 的 `geometry`、`reference` 和条款作用端口 | 只确定本操作能在哪里、相对谁作用。没有供料的空域保持空。操作可以共用空间，也可以分别绑定 |
| 供给与分布 | 一份 `metered_gather` 或 `metered_create` 的 `aperture`、`entry_phase`、`attachment` 和流量上限 | 限定入场截面、相态和接触要求，不含最终轮廓、固定粒数、晶尖数或动画 |
| 形成干预 | 可单独装配的 `Constrain / bias_growth`，方向为所选参照内的单位向量，强度在 (0, 1]，运行开度可降至零 | 按独立节点再定价。材料决定响应幅度。偏好不能支付相变、创生、拉伸旧冰或悬浮 |

**空间。** 球域 `sphere`、盒域 `box`、有限平面 `plane`、沿局部 Y 轴的圆柱 `cylinder`、折线扫掠域 `path`。圆柱给半径和半长，折线给半径和 2–8 个局部点。扫掠域按最近线段求距离和切向，`guide_velocity / along` 仅在有切向的圆柱与路径上可用。它提交有限冲量。超出供给、分离或撤力后，物质可以偏离。路径按各段总长的管体积加端帽定价，交叉部分不给折扣。射流报价保守检查整个入口，固相按可接收的局部份额报价。

**参照。** `reference.bind = cast | enter | live` 保留原有世界锚的取样时机。可再通过已声明的 `follow` 槽选择 `track` 与有限 `seek_m`。未启用时只用世界锚。材料跟随首次在近处取得地址，此后携带同批次内的稳定点号和局部坐标。未捕获时等待，有效宿主丢失后须重新发动。它不替换既有的 `selection=material`，后者锁定一组已有质量，前者移动一个操作范围。

| 参照 | 随后更新 |
|---|---|
| `material` | 留在材料内部原位置，跟随搬移和转动。普通层以内侧为基准，接料引起的质心变化不拖走旧点 |
| `surface` | 初次沿局部轴的两侧取近处外表，之后沿实际外法线更新 |
| `leading` | 从已捕获面沿原方位找连续前沿。只穿过同一连通体的相接区间，保留进给方向 |

**四种来料与原地换相。** 接收参照不附带库存或创生权。来源还须持有 `MaterialHandle / act` 对应批次的作用权。现有入口仍受整图上限、账本、空间与实际容量限制。

| 来源 | 有限液相入口 | 有限固相入口 |
|---|---|---|
| 取用上游 | [draw_section](../../game/data/magic_v0_5/flow/clauses/draw_section.json) 从水源实际自由表面发出。截面在水源水平面内，须落在池边以内，水位按余量回落 | [draw_surface](../../game/data/magic_v0_5/flow/clauses/draw_surface.json) 需要同批次 `draw`、`receiver`、可达固面与冷端。按接收量扣上游和取热，计入入场显热及凝固潜热 |
| 授权创生 | [release_section](../../game/data/magic_v0_5/flow/clauses/release_section.json) 从登记的 `outlet` 局部截面发出，继承出口运动 | [supply_surface](../../game/data/magic_v0_5/flow/clauses/supply_surface.json) 直接按接纳量付费并写入固相焓。`surface=attached` 必须接触旧固体，`surface=free` 可从空中或基底起长 |

液体按截面分层取样，固体按有效面积分配质量。二者共用 `shape = ellipse | band` 与 `weight = uniform | center | rim`。截面尺寸是米制全宽、全深。固相自由入口可断开和坠落。已有液体的原地冻结与已有固体的回融只用 `exchange_heat`，不添加入口。方向偏好只改变已有换热机会的分配，不会把水团替换为晶簇。

### 可复拼的输入

从仓库根目录执行。以下命令分别导出第 16、18、7 和 14 组用到的一张图。研究图不带检视台的操作录入。第 7、14 组还需要真实旧冰，想检查完整前因可直接重放对应组。

```sh
WORK=$(mktemp -d)
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --outlet fixed --study \
    intake=supply_surface:size=ridge,profile=sheet orient=bias_growth:scope=tube \
    heat=warm_at cold=chill_region > "$WORK/wall.json"
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --outlet fixed --study \
    intake=release_section:size=small,flux=steady,scope=sweep guide=along_path \
    boundary=bound_section cold=chill_at:scope=sweep > "$WORK/path.json"
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --study \
    intake=draw_surface:size=wide,profile=sheet \
    lift=offset_weight brake=match_motion cold=chill_region > "$WORK/draw.json"
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --outlet fixed --study \
    intake=supply_surface:size=wide,profile=sheet,surface=attached,flux=small \
    lift=offset_weight brake=match_motion cold=chill_region > "$WORK/issued.json"
```

只查看普通增厚时可以完全移除 `orient` 节点。构筑重新定价，保留相同入口。下方两份单条款输入共用截面槽，故意只改变来料的物理性质。授权出口和作用锚由检视台初态提供，选择第 15 组启动可保留相同机位。研究图打开时所有已装条款的开度默认为 1，按空格运行。

```sh
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --outlet fixed --study \
    intake=supply_surface:size=ridge,profile=sheet > "$WORK/simple.json"
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --outlet fixed --study \
    intake=release_section:size=ridge,profile=sheet > "$WORK/fluid.json"
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn \
    -- --desk 15 --flow-study "$WORK/simple.json" --pause
```

**兼容边界。** 原Ⅲ的[实机记录](../art_assets/evidence/accretion/README.md)保留作对照。原输入与源码归档 `archive/vfx_source/river_prototypes/F10_habit_R28.zip` 见[当时文件记录](../art_assets/v2/foundation_delivery.csv#L15)，2026-12-24 核对时，工作区未见归档本体。早期 `front` 的根数、锥度、弯转继续由旧的粗域研究图解释。精细域拒绝静默忽略这些要求。反过来，旧粗域不执行新截面、材料跟随、圆柱、扫掠或方向偏好。稀疏雨滴与气化仍在原通路。没有新增跨批次归并权限。运行时无权限、超预算或缺少所需解析能力时不以外观代偿。

## 连续出口与固液相界

2026-12-15 · [Ⅱ 工程交接](../art_assets/v2/phase_front.md) · [现场存水与换热对照](../art_assets/evidence/impulse/README.md) · [首轮悬水](../art_assets/evidence/phase_front/README.md)。本批使用既有 `0.5.flow.1` 受限子集。以下只扩充世界操作，研究与战斗仍走原准入边界。没有新增玩家词汇或战中模型调用。

| 可组合操作 | 准入与运行 |
|---|---|
| `metered_create.width_m` | 可选，单位米，仅连续液体的局部出口。与直接凝生、分布发射互斥。全宽须大于 0.02 m 且不超过区域直径，体积计价包含宽度。供给还受额度、可用容量、快照中的出口权与实际速度限制 |
| `accelerate.distribution` | `uniform` 为匀强，`opposed` 沿轴两侧反向，`tapered` 从中心平滑衰减。球域按归一化半径取 `1 − smoothstep(0, 1, r)`，盒域按三个归一化坐标绝对值分别求权重再相乘。局部平面使用有限包围盒。总力、加速度、相态与付费边界保持不变 |
| `guide_velocity.circulate` | `mode` 取 `circulate`，需要球形作用区。按现场参照的局部 Z 轴转向。半径、轴向距离、相对速度、响应时间与可支付的冲量决定每次改变。速度上限不会直接变成位置 |
| `guide_velocity.entrain` | `mode` 取 `entrain`，用阻尼跟随运动参照，并在许可范围内修正累积漂移。抵消自重仍需独立给出。两种新引导均按完整对齐费率计价 |
| `phase`、`exchange_heat` | 选液体或固体对其施加作用。冷区可选现场或已标记材料。热端只能释放实有的冰。换图时本批材料、形成历史和世界账户保留，旧图的供给与控制不会继续执行 |

[声明](../../game/data/magic_v0_5/flow/assemblies.json)中的第 1 组采用 `drive_stock`。作用对象由世界提供的 `cistern/0` 存量确定。图没有入口，只组合局部推力、绕轴转向、局部抽热与给热。给热在录制输入中保持关闭。`support_stock` 可手动接手同批水和冰，明确付费托举和减速。检视台按批次筛选可接力的图。供给和机械分布分别用对象与字符串表达，只有分布式供给走稀疏路径。[实机与只开一部分输入的对照](../art_assets/evidence/impulse/README.md)。

检视台的 `footprint` 为世界平面上的 `[最小 x, 最小 z, 宽, 长]`，单位米。只在持有同批存水且图没有输运入口时建立初始液层。已有取水入口仍绑定上游池，固定出口仍须有创生权。换体积时同步缩放占地长宽，手势位置和冷热区保留世界坐标，可能落空。初始库存不可计入施术创生。无水的分支返回 `missing_water_source`。

圆口与宽口共用其余三条。分流把转向换为带允许侧的边界。闭壳检视在收束后停供，整体减速并抽热，再把托举、固体减速和液体转向并行，最后只托固体并局部加热。第 6 组先冻结一部分，再从同一授权来源补一股有切向动量的水。可从[输入记录](../../game/art_lab/atomic_studio/hydric/phase_desks.json)检查每次接力。按键、时间与角度只出现在检视台。

**自行复拼**　以下三张图均单独导出和运行。第一张从固定出口创生，第二张从已有供体取水，第三张直接作用于现场存水。手动图不播放输入记录，`--desk` 提供初始现场、检视容量、采样和视角。新图会重新检查签名和预算。文件仅作数据解析，不执行脚本。命令在仓库根目录运行，Python 需要安装该编译器所用的 jsonschema。

```sh
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot
SCENE=res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn
WORK=$(mktemp -d)
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --outlet fixed --study \
  spread=slit_inlet levitate=offset_weight exclusion=keep_outside extract=chill_region > "$WORK/split.json"
"$GODOT" --path game "$SCENE" -- --desk 4 --flow-litres 52 --flow-lps 37 --flow-study "$WORK/split.json" --pause

python3 -B -m tools.magic_dsl_v0_5.exporter --flow --study \
  fetch=draw_liquid arc=orbit_liquid hold=balance_weight sink=chill_region > "$WORK/pool.json"
"$GODOT" --path game "$SCENE" -- --desk 1 --flow-litres 32 --flow-lps 12 --flow-study "$WORK/pool.json" --pause

python3 -B -m tools.magic_dsl_v0_5.exporter --flow --study \
  shove=push_liquid arc=orbit_liquid extract=chill_region > "$WORK/in_place.json"
"$GODOT" --path game "$SCENE" -- --desk 1 --flow-study "$WORK/in_place.json" --pause
```

第一张先把 `extract` 拉到零，推进 38 步关 V，再推进 7 步把 `extract` 开至 71%。水没有被刹停，会飞出初始取景。第二、三张加 `--flow-empty` 时应显示无可用存水。第三张在第零步已有水，可以先关掉 `arc` 和 `extract`，短推后关 `shove`，再移动施力参照试转向。把取热框移到流动路径上才会实际扣热。端口名由使用者自取。

**调参与边界。** 224 kg 是旧构筑的高供给档，热功率、材料热参数、允许持续时间和价格一起随试玩调整。调低现场开度不改上限。扩大权限或改变报价需重编并重新准入。存量、相变前后质量及实际支付的能量仍须闭合。当前检视台只接连续水与冰。稀疏来雨、汽化、直接凝生、本批之外的介质继续在各自入口验证。

## 固相供给和按相接手

2026-12-14　[逐项交接](../art_assets/v2/solid_growth.md) · [实机与白模](../art_assets/evidence/solid_growth/README.md) · [条款](../../game/data/magic_v0_5/flow/clauses) · [组合](../../game/data/magic_v0_5/flow/assemblies.json) · [材料对](../../game/data/magic_v0_5/flow/materials.json)

这一版在 `0.5.flow.1` 内扩充，B1 交付时 F10 共 30 条研究素材、32 份准入图。下文旧批次的数量按交付时记录。基础魔法目录里的 29 份常规图单列。研究期给出条款与可改槽位，链接器和运行期分别检查全图。战中零 LLM。以下都是工具用的工程标识，不要求玩家写参数或背诵配方。

### 局部生长与水的接力

[B1 交付与取舍](../art_assets/v2/crystal_growth.md) · [同机位观察](../art_assets/evidence/crystal_growth/README.md) · [检视操作](../../game/README.md#冰晶生长与冻接)

```sh
# 定点、多个起点，加一条独立的固相承托
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --outlet fixed --study \
  intake=deposit_solid:roots=dense,splay=shallow,section=blade,spread=axial,flux=high \
  lift=support_solid

# 单点，使用默认供给。两行程序都不指明最后的外形
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --outlet fixed --study \
  intake=deposit_solid:section=broad,spread=axial lift=support_solid
```

上面两份固定口装配是 [grow_bed](../../game/data/magic_v0_5/flow/admitted/grow_bed.json) 和 [grow_nucleus](../../game/data/magic_v0_5/flow/admitted/grow_nucleus.json)。自选导出只换图标识。实际可选项以 [deposit_solid](../../game/data/magic_v0_5/flow/clauses/deposit_solid.json) 为准。

| 声明槽 | 影响的量 | 可复拼的例子 |
|---|---|---|
| `roots` | 起点数、总横跨和张角 `count / span_m / spread_rad` | `pair / row / fan / distributed / dense`。默认单点。上限 16 个起点，共用 128 个物质份额 |
| `splay` | 出口另一方向的范围 `depth_m` | `shallow / deep`。单点保持在中心。多点的纵深影响位置和入射分配，不能保证相连 |
| `section` | 入口截面与收窄系数 `section_m / taper_m_inv` | `thin / narrow / oval / broad / blade`。在变截面生长时给出横向上限和端面收窄趋势 |
| `spread` | 横向扩展与轴向推进比例 `lateral_ratio` | `slender / axial / open / lateral`。改为 `section=blade,spread=open` 可在相同的 18 kg 下显著铺宽 |
| `turn` | 每米转向上限 `bend_rad_m` | `toward` 适用于逐段挤出。晶体持有一个随体基，非零转向和非零横向生长一起提交时，离线与运行时都拒绝 |
| `flux` | 供给操作自身的 `rate_kg_s / total_kg` | 默认 5 kg/s、18 kg。`high` 为 55 kg/s、224 kg。必须重算入场焓、费用、施力和容量 |
| `tracking` | 目标取锚时机 | `fixed / begin / follow` 仍是原槽。移动目标不能搬走已沉积的材料 |

[离线准入](../../tools/magic_dsl_v0_5/flow.py)和 [Godot 准入](../../game/world_law/runner_ops/flow_admission.gd)都限制起点、截面、射程和数值范围。`front` 可选 `depth_m` 为 0–2 m、`lateral_ratio` 为 0–4。`flux` 改的是 `Create` 的供给额度，塞进 `front` 会被拒绝。高供给示例的入场功率上限为 21,128,800 W，整图预留上限为 282.97144 法力，仍受原 300 上限约束。检视台还可收紧容量和流率。

水从 `well_up`、现场借水、在途雨或既有流体而来时，先按各自的权限把实有份额送入运动域。`cool_liquid` 通过 `exchange_heat` 消耗热额度，只有接触到旧固面的新冻份额才有附着起点。不能向冷端传 `roots`、`section` 或 `flux` 来补料。`warm_solid` 接回同一批次。直接入场和接触冻结共用局部晶面计算，自由液团的无基底冻结继续使用已有的自由表面。没有引入晶簇名、焊接指令、折射参数或施法者专用入口。

### 双起点和原批次接力

[接缝实验](../art_assets/evidence/formation_history/README.md)在已有 `seed_layout` 槽增加 `pair`，代表两个平行起点，中心相距 0.19 m。它可以另配截面和转向，既没有规定接缝，也不能指定受力组。以下是 [grow_pair](../../game/data/magic_v0_5/flow/admitted/grow_pair.json) 的复拼输入。临时导出的图名为 `study`，其余内容与预装图一致。

```sh
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --outlet fixed --study \
  intake=deposit_solid:roots=pair lift=support_solid
```

| 现场操作 | 现有条款与绑定 | 结果的来源 |
|---|---|---|
| 在地面沉积两列 | `deposit_solid` 从固定出口按实际份额创生。检视台关闭外力，已获准的 `support_solid` 不施力 | 物质系统只连接相接的实有截面 |
| 停供后向缝中送水 | `Y` 切换同一出口的 `spring`，以 `well_up` 的供给权另付水量。`E` 开关供给 | 旧冰仍在原批次，液水按位置进入、碰撞或流走 |
| 冻缝、融缝 | `Shift+=` 切换 `reclaim`。`cool_liquid` 选冷端附近液相，`warm_solid` 选热端附近固相，沿用原材料地址与权限 | 接缝是否出现或失效由 [SolidNetwork](../../game/world_law/capabilities/solid_network.gd) 计算。空隙没有物质就无法冻结 |

不同出口、权属或批号不能靠相碰自动合并。研究图没有“连接两块冰”动作，也没有晶向、视觉阈值或接缝时刻等字段。具体按键见 [F10](../../game/README.md#冰的接缝与形成历史)。

### 实际复拼

在仓库根目录运行。使用安装了 `jsonschema` 的 Python 和本机 Godot 路径。终端导出的 JSON 放临时目录。最后一行用于人手启动可交互的检视台，会打开窗口。

```sh
STUDY_DIR="$(mktemp -d)"
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --outlet fixed --study \
  seed=deposit_solid:roots=fan,section=narrow,turn=toward \
  arrest=support_solid > "$STUDY_DIR/curve.json"
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 \
  res://art_lab/atomic_studio/hydric/SolidStudy.tscn -- --flow-study "$STUDY_DIR/curve.json"
```

上一版[下排的弯曲晶簇](../art_assets/evidence/solid_growth/growth.jpg)由这两条作用复拼，没有为它单独注册图。新版保留同一写法，端面按当前供给截面重建。`seed` 和 `arrest` 是这次组合中的局部名。删 `turn=toward` 只保留扇形和窄截面。删去第二条作用会失去抵消重力的支撑。F10 自选图每项默认全开，手动启用热端可直接用 `Shift+=` 接手当前批次，或为研究图增加已学的换热条款并在台上单独调节。

| 要表达的操作 | DSL 的授权、对象与作用 |
|---|---|
| 向空场直接供给 | `Create / metered_create` 持有 `FlowHandle(create)`、获准的 `outlet`、目标锚和接收域。`front` 选择凝固态入场。供给率、总量、付款账户、空间与采样余量均有限。只准局部零喷速供给，不能同时声明降水分布、脉冲或液柱的散射 |
| 借用存量 | 沿用池水 `draw`、雨区 `intercept` 或已经转入运动域的批次。局部 `exchange_heat` 把显热和潜热从该份额带走。不调用创生，也不更换批号。源枯竭、没有命中或热功率为零时不会凭空加厚 |
| 接手剩余的冰 | `MaterialHandle` 是现有 `flow` 地址的 `material` 视图，只授予 `act`。除存活代际、主体、权限和批次，还校验材料身份与热状态。相态可变，授权不随相态扩大。`Drive / counter_gravity` 可仅对 `phase=solid` 生效 |
| 只融化固体，再只冷却液体 | `exchange_heat` 的 `selection` 决定区域重选或跟随已标份额，`phase` 再筛当前相态。固相供热止于熔尽。液相取热止于凝尽。省略 `phase` 维持原来的整批语义。新增流入物不自动继承随物标记 |
| 更换材料 | 同一张图的概念、选择器、来源、目的批次和权利必须一致。不能把金属供给接到水域、用借雨权创生，或在热账户缺失时执行固相操作。颜色、切面、灯光和粒子不进入六面 DSL |

`deposit_solid` 仍以单点、初截面 0.155 × 0.132 m、每米收窄系数 0.59 起步。未声明横向生长时沿连续截面推进，允许按已走过的距离转向，保留旧段。在 B1，起点、截面、扩展和供给上限可分别选取，见[局部生长](#局部生长与水的接力)。

`solid_entry_w` 由最大供给率乘以注册的单位质量入场焓差得到，与换热功率共同受限并参与每秒定价。实际创生按毫克向原授权账户收费。直接供给的冷态初值记入 `inlet_uj`，不再虚构一份入场液水和一次取热。`phase` 操作另按实际交换量记热账。导出器和 Godot 都会重新核价。

```sh
# 接手同一出口已有的冰和融水。没有任何供给操作。
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --outlet fixed --study \
  lift=support_solid heat=warm_solid cold=cool_liquid > "$STUDY_DIR/relay_solid.json"
# 更换物质和换热参数，沿用同一操作与出口权限。
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --outlet fixed --study \
  intake=pour_melt cold=cool_melt heat=remelt lift=support_metal > "$STUDY_DIR/melt.json"
```

第一条的 `--outlet fixed` 用来解析当前域的批次，图内没有创生权。要接手池水批次就删掉该选项，接手雨水批次则用 `--weather`。F10 对应 `reclaim / reclaim_pool / reclaim_rain`。金属对应 `anneal`。单独载入无供给图时现场为空，命中量为零。手动复现实机的金属时序请用 `MeltStudy.tscn` 自带的开场，冷热端默认关闭。

## 第四阶段如何复拼

2026-12-14　[技术路线与原子交接](../art_assets/v2/matter_phase.md) · [检视台操作](../../game/README.md) · [实际对照](../art_assets/evidence/matter_phase/README.md)

`0.5.flow.1` 延用单批次的 `FlowHandle`、最多四个独立贡献及既有再准入。22 条研究条款和 20 份[F10 准入图](../../game/data/magic_v0_5/flow/admitted)是编辑素材与例子。外观和结冰结果都不参加链接。战中无模型调用。

```sh
# 从仓库根目录运行。依赖同下文的 v0.5 导出器。左侧的本地名可以自由更换。
STUDY_DIR="$(mktemp -d)"
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --study \
  a=draw_liquid b=balance_weight c=align_inward d=extract_heat > "$STUDY_DIR/intake.json"
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --study \
  b=balance_weight c=align_inward cold=cool_share hot=warm_share > "$STUDY_DIR/relay.json"
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --outlet fixed --study \
  a=steady_outflow d=extract_heat > "$STUDY_DIR/outlet.json"
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --weather --study \
  a=receive_fall b=balance_weight c=align_inward d=extract_heat > "$STUDY_DIR/rain.json"
```

把带来源的图传给下文的 `--flow-study`，按需要调小增益。自选图开场各路默认全开。第二张图没有入口，须在已有同批物质的现场接力。在空台单独装入它不会生成水。检视台用 `-` 调用等价的已准入池水接力图。移动锚点与跟着物质换热是两件事。

| 条款 | 持续操作 | 开始作用时要绑定的事实 |
|---|---|---|
| [extract_heat](../../game/data/magic_v0_5/flow/clauses/extract_heat.json) 与 [supply_heat](../../game/data/magic_v0_5/flow/clauses/supply_heat.json) | `Exchange`，`ability=exchange_heat`，`selection=region`。方向分别为 `extract` 和 `supply`，本例上限为 8 MW 与 16 MW | `water` 的 `act` 权限和独立 `sink`、`heater` 位置。球半径分别 0.30、0.34 m，亦接受盒。区域每步重选 |
| [cool_share](../../game/data/magic_v0_5/flow/clauses/cool_share.json) 与 [warm_share](../../game/data/magic_v0_5/flow/clauses/warm_share.json) | 同一操作，`selection=material` | 每路首次获供能时选中范围内现有的连续份额与气团。离开后仍追踪，后来进入的水不继承。关小再开保留原选取，重施才重选 |
| [steady_outflow](../../game/data/magic_v0_5/flow/clauses/steady_outflow.json) | 既有 `Create.metered_create` 的连续供给配置 | 付费许可、出口位姿和容量。供给不含冷却或机械承托 |

Python 与 Godot 都从条款重算功率、范围和价格。`heat_w` 计各路上限之和，冷热不互抵报价。运行时分别从宿主提供的供热、吸热和环境账户核销实际可交换的热量。空选区没有物质收支，维持合同仍有成本。区域与热账户都不能获得取水权。相变沿用同批的可用质量。自由降雨先截取、汇成连续份额，未接管的在途雨不能靠热端越权冻结。

## 3C 如何复拼

[直接打开雨区](../../game/art_lab/atomic_studio/hydric/PrecipitationStudy.tscn)会用已准入的 `receive` 和 8 L 活动域。要拆掉这一预装，以下命令都在仓库根目录运行。三份输出依次隔离截取、给同一批雨施力、改用付费分布供给。把最后一行文件名换成对应文件即可。保留同一个收集位置，雨强改成 0，可检验空天截取。`--flow-empty` 只清池中库存。

```sh
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot
PYTHON=.local/slice-gate-wave1-v9uuflyk/venv/bin/python
if [ ! -x "$PYTHON" ]; then PYTHON=python3; fi
STUDY_DIR="$(mktemp -d)"
"$PYTHON" -B -m tools.magic_dsl_v0_5.exporter --flow --weather --study \
    intake=receive_fall > "$STUDY_DIR/pass.json"
"$PYTHON" -B -m tools.magic_dsl_v0_5.exporter --flow --weather --study \
    intake=receive_fall boundary=keep_inside guide=align_inward lift=balance_weight > "$STUDY_DIR/receive.json"
"$PYTHON" -B -m tools.magic_dsl_v0_5.exporter --flow --outlet overhead --study \
    intake=scatter boundary=keep_inside guide=align_inward lift=balance_weight > "$STUDY_DIR/create.json"
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 \
    res://art_lab/atomic_studio/hydric/PrecipitationStudy.tscn -- \
    --flow-litres 8 --rain-mm-h 144 --flow-study "$STUDY_DIR/receive.json"
```

| 可独立替换的部分 | 研究条款给出的物理合同 | 需要宿主提供的事实 |
|---|---|---|
| [在途截取](../../game/data/magic_v0_5/flow/clauses/receive_fall.json) | `Transport.intercept_flux`，此例用半径 3.35 m 的球，每秒最多 5 kg，单次累计 24 kg。审核也接受盒形窗口 | `source` 取 `rainfall` 上的 `intercept`，`water` 取 `suspension` 上的 `act`。两者同为 `weather/0`。`scope.act[].aim` 指向 `collection`，绑定 `collector`。只有中心已进入的液滴群可移交 |
| [面上创生](../../game/data/magic_v0_5/flow/clauses/scatter.json) | `Create.metered_create` 保持 `launch=local`，可选 `distribution={shape:disc,radius_m:2.58}`。沿口轴 4.85 m/s，总计 2.995 kg/s，累计 24 kg | `issuance/0` 的付款许可和出口位姿。`overhead` 选择 `canopy`。同一条款也可选 `fixed` 和 `moving`。去掉分布仍走点口能力，另有点口的真实截面读数 |
| [速度对齐](../../game/data/magic_v0_5/flow/clauses/align_inward.json) | `Drive.guide_velocity` 新增 `mode=align`。向目标速度有限松弛，范围 5.2 m，响应 0.14 s，速度 3.9 m/s，力和加速度另限幅 | 跟随 `aim`。本例半径 0.30 m 再乘 `flow_span`。中心区内不持续刹停。旧 `draw_near` 只调整法向速度，保留切向来势 |
| 抵重、单侧边界、分离 | 复用 `balance_weight`、`keep_inside` 和原有牵分条款。可单独删换 | 只占用同批的 `act`。`reform_weather` 沿用现场句柄，无入口、无新水、无注入方向 |

`--weather` 与 `--outlet` 选择两类不同现场。未指定两者时从池水现场开始。键名 `intake`、`guide` 等可以改名。图中没有“雨聚成球”动作。`collection` 只用来确定这一步在哪里取得支配权，`aim` 决定后续作用位置。独立移动两个锚可以收到水却聚不起来，也可以完全收不到。`E` 关闭入口后，已接收的分散份额继续受力。`F` 撤掉整图后，天气照常推进。

### 交接和计价

1. 天气先从有限上游调拨。`waiting` 表示暂时没有可取的来水。已经入域的份额不得再次被截取。部分转移保留双方质量及速度，旧雨余量沿原轨迹继续。晴天无水不扣截取流量，不撤销其它已开启的能力和开场费。
2. `intercept_flux` 按流率与窗口体积报价。继承来雨速度不收发射功。方向或快慢的改变由施力节点支付。圆盘创生在定价体积里另计 `πr² × disc_depth_m`，速度对齐只将导向附加价乘 `alignment_factor=1.5`。全图仍要重新计价，运行端按同一[费表](../../game/data/magic_v0_5/flow/tariff.json)复核。示例 `receive`、`fall`、`gather_fall` 的整图起手余额要求分别是 146.44557、40.80351、181.86462 法力，实际扣款按执行回执核对。
3. 交给分散采样前验证端点自己的批次、位置、速度、历史、份额与余量。由 `split_lot` 扣转，分散样本和连续样本共用额度、受力上限和功。`liquid_contact` 只报告本步换表示的 `coalesced_mg`，`transferred_mg=0`。全域重量读 `active_mg()`。`flow_transfer.dispersed` 是画面分布快照，可能同时包含自由与已取两组，**不能**把它再加到世界账里。
4. 当前只接一份受控批次和一个入口。池可接收不同批次，当前域不会因此取得其它批次的施力权。`M`、`O`、`Shift+O` 切换到另一批次时重新布置现场。同一创生批次内切换 O 和 Shift O 保留旧水，做独立对照需各自重开。对同一份水续接应使用 `8`。详细时序和限制见[3C 交付单](../art_assets/v2/flow_precipitation.md)。

## 3A 与 3B 如何复拼

[直接打开空间涌泉](../../game/art_lab/atomic_studio/hydric/OutletStudy.tscn)即可观察。要检查下层能否脱离预装图，按下列方式从根目录重新链接。需要能运行本版工具的 Python 和支持 Forward+ 的 Godot 4.5。制作期显式选用已学条款。战斗运行不推断新含义，也没有 LLM 调用。

```sh
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot
PYTHON=.local/slice-gate-wave1-v9uuflyk/venv/bin/python
if [ ! -x "$PYTHON" ]; then PYTHON=python3; fi
STUDY_DIR="$(mktemp -d)"
"$PYTHON" -B -m tools.magic_dsl_v0_5.exporter --flow --outlet moving --study \
    arc=surge > "$STUDY_DIR/free.json"
"$PYTHON" -B -m tools.magic_dsl_v0_5.exporter --flow --outlet moving --study \
    center=draw_near hold=keep_inside tide=surge weight=balance_weight > "$STUDY_DIR/curl.json"
"$PYTHON" -B -m tools.magic_dsl_v0_5.exporter --flow --outlet fixed --study \
    center=draw_near hold=keep_inside tide=surge weight=balance_weight > "$STUDY_DIR/fixed.json"
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 \
    res://art_lab/atomic_studio/hydric/OutletStudy.tscn -- --flow-study "$STUDY_DIR/curl.json"
```

把最后一个文件名依次换成 `free.json` 和 `fixed.json`。第一组对照只有供水，再加抵重、单侧边界与导向。第二组对照只换获准的出口。四个用途可以任意重命名，`curl` 只是文件名。可在 [assemblies.json](../../game/data/magic_v0_5/flow/assemblies.json) 查看实验宿主的出口快照。Y 和 9 两个快捷入口同时换出口与供给参数，单变量对照请用上面的命令。

**核对预装图。** 将第二条导出命令的四个绑定改为 `boundary=keep_inside guide=draw_near intake=surge lift=balance_weight`，所得文件与 [jet.json](../../game/data/magic_v0_5/flow/admitted/jet.json) 仅顶层 `id` 不同，研究导出使用 `study`。保留上例的自选名时，链接器按名排序会改变节点编号及其对应的费率索引，可按条款核对费用，再比对同一输入下的水量和运动。只颠倒提交顺序并保持命名不变，导出文件逐字节相同。

| 声明 | 从现有水体离水 | 付费创生 |
|---|---|---|
| 物质声明 | `Borrow @flow` | `Create @caster` |
| 供给操作 | `Transport.metered_gather` | `Create.metered_create` |
| 来源凭据 | `source:FlowHandle(draw)`，池中 `cistern/0` | `source:FlowHandle(create)`，签发点 `issuance/0`，独立付款人 |
| 出口位置 | 实际存量的表面与有效口径 | `outlet:Locus`，必须指向签发点认可且仍存活的世界对象与代次，可经不可改绑的 Knot 引用 |
| 初速与方向 | `direct` 直指或 `low_arc` 低弧 | 也可设 `local` 沿口轴。固定与移动点共用实现，附加端口线速度与偏心点切向速度 |
| 共同输入 | 两边都有 `aim:Locus` 和同批次的 `water:FlowHandle(act)` | `aim` 限定射程与下游作用。沿口轴时不参与出流方向，`offset_m` 须为零 |

`--outlet` 选择制作期世界快照。不给它就没有创生许可。授予的是世界位置和物质签发权，不能用任意坐标或目标点替代。借水保持真实取水位置，尚无把池水跨空间搬往另一个出口的通道。分层并不允许绕过通道凭空转移物质。

三条供给样本共用一项创生操作。[well_up](../../game/data/magic_v0_5/flow/clauses/well_up.json) 低速涌出，[emit_liquid](../../game/data/magic_v0_5/flow/clauses/emit_liquid.json) 连续定向出流，[surge](../../game/data/magic_v0_5/flow/clauses/surge.json) 沿口轴起伏。后者的物理参数可约写为下列片段，完整合同、作用区和绑定见链接中的原件。

```json
{
  "op": "Create", "ability": "metered_create", "axis": "aim",
  "supply": "source", "outlet": "outlet", "target": "region_0",
  "launch": "local", "offset_m": 0, "speed_m_s": 4.6,
  "rate_kg_s": 49.9, "total_kg": 98, "spread_rad": 0.021,
  "pulse": {"period_s": 1.53, "open_s": 1.25}
}
```

可选的 `pulse` 和 `spread_rad` 对取水与创生共用。前者在每个开放区间积分正弦平方的开度，静止段不交付。出速倍率随本步平均开度取 `0.4 + 0.6 × sqrt(开度)`。后者只在角范围内偏转初速。没有给水指定回旋、下落点或形状。全开的一次脉冲约交付 31.19 kg，实际质量受余量、活跃采样空位、授权和费用约束。

## 取水与已有受力的复拼

从同一池取水，偏心送入，在有限范围内减轻重量，限制外逸，并引导远处的水回来。四个要求互不暗含。**拿掉入口，仍能作用于已经在场的水。拿掉受力，水的质量、速度、接触和去向仍然存在。** 无需名叫水球的模型、节点、轨迹或合体动作。

下面从仓库根目录以本机 Godot 和装有[固定版 jsonschema](../../tools/magic_dsl_v0_3/requirements.txt) 的 Python 运行。新名称会改变节点的排列。命令只写临时 JSON，已有预装示例不动。

```sh
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot
PYTHON=.local/slice-gate-wave1-v9uuflyk/venv/bin/python
if [ ! -x "$PYTHON" ]; then PYTHON=python3; fi
STUDY_DIR="$(mktemp -d)"
"$PYTHON" -B -m tools.magic_dsl_v0_5.exporter --flow --study \
    channel=draw_liquid ceiling=keep_inside anchor=draw_near buoyancy=balance_weight \
    > "$STUDY_DIR/again.json"
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 \
    res://art_lab/atomic_studio/hydric/ContinuityStudio.tscn -- --flow-study "$STUDY_DIR/again.json"
```

[左为内置图，右为上述重拼](../art_assets/evidence/flow_constraints/relink.jpg)。右栏按新规则名排序，滑杆控制对应规则的出力。按 5 切到原图，0 切回自选图，切换会重新准入和起算施法费用。**退格**才会重建实验库存。也可把已导出的 JSON 资源赋给检视场的 `study` 属性。命令行优先。限单份不超过 256 KiB 的本地 JSON。读入失败或未通过准入时不取水。

第二次只换其中一条，观察允许上侧的水平面能否留住同样的来水。输入名称在等号左边，右边是经独立研究的条款 ID。可在第二个命令生成的文件上运行同一场景。

```sh
"$PYTHON" -B -m tools.magic_dsl_v0_5.exporter --flow --study \
    inlet=draw_liquid aid=balance_weight bed=keep_above drag=draw_near \
    > "$STUDY_DIR/plane.json"
```

这些命令属于制作期工具。玩家层的词、意象与句子不出现在运动和材质分支里。这批使用显式撰写的研究提案，尚未走法坛模型首答，也没有给战斗加联网依赖。

### 重现允许侧与回流对照

[四格录像原记录](../art_assets/v2/flow_delivery.csv#L7)（`boundary.mp4` 在 2026-12-24 核对时未随工作区提供） · [同一时刻](../art_assets/evidence/flow_constraints/boundary.jpg) · [白模](../art_assets/evidence/flow_constraints/allowed_side.jpg)

用上文的 `STUDY_DIR`，每次把启动命令末尾的文件名换成下列文件之一。A 和 B 的导出结果只有 `allowed_side` 的值不同。先试 A 和 B，再看 C 和 D。若直接在台面按 6，会额外引入向下驱动。

```sh
"$PYTHON" -B -m tools.magic_dsl_v0_5.exporter --flow --study \
    inlet=draw_liquid lift=balance_weight wall=keep_inside > "$STUDY_DIR/inside.json"
"$PYTHON" -B -m tools.magic_dsl_v0_5.exporter --flow --study \
    inlet=draw_liquid lift=balance_weight wall=keep_outside > "$STUDY_DIR/outside.json"
"$PYTHON" -B -m tools.magic_dsl_v0_5.exporter --flow --study \
    inlet=draw_liquid lift=balance_weight wall=keep_inside guide=draw_near > "$STUDY_DIR/guide.json"
```

| 对照 | 文件 | 操作 |
|---|---|---|
| A 内限 | `inside.json` | 让来水穿过边界，约 2.23 秒按 E 停供，5 秒按 F 松手 |
| B 外避 | `outside.json` | 操作同 A，观察水最早在哪里改变方向 |
| C 撤去边界 | `inside.json` | 同 A，约 2.87 秒将 `wall` 滑到 0，保留 `lift` |
| D 回流 | `guide.json` | 操作同 A，看边界以外的水怎样重新靠近 |

另一个关键反例是**无来源的作用**。用 `--flow --study lift=balance_weight wall=keep_inside` 启动，空台上应一直没有水。按 5 取来一部分，按 E 关供，再按 0 切回刚才的图，现水可被接管。若把新水的创生藏在托举中，这个实验就无法成立。

## 审核哪些内容

- 版本入口在 [schema.py](../../tools/magic_dsl_v0_5/schema.py)、[legacy.py](../../tools/magic_dsl_v0_5/legacy.py) 和 [flow.py](../../tools/magic_dsl_v0_5/flow.py)。仅本版启用 `FlowHandle`。冻结的 v0.3 文件、已有五种端口及 29 份旧图不迁移。Ⅱ 交付时共有四十份 [F10 准入图](../../game/data/magic_v0_5/flow/admitted)，不计作新语料。
- 唯一离线入口依然是 `LearnedClause → ClauseLibrary → ClauseLinker.compose → AdmittedCast → export_dag`。[组装声明](../../game/data/magic_v0_5/flow/assemblies.json)给出宿主快照和条款用途。自选图在同一快照上重组。检查作用范围、介质排除、授权、并发冲突、声明完整性和整图价格。不允许把尚未研究的共同组织塞进并行链接。
- 本批只开一个受限子集。1–4 个独立持续节点，每个对应一个已学条款，合计最多 8 个作用主体。单条款可声明多个确定作用。节点以 `release` 或 `timeout` 退出。当前不接跨版本混编、任意因果边、储备移交、无范围地选择世界里所有来水、跨批次混合寻址。固液相变的支持范围见本页上方。
- `Concepts` 只接受水。`Subjects` 声明 `Material`、来历（`Borrow @flow` 或 `Create @caster`）、作用区和锚定方式。`Relations`、`Expression` 为空。`Processes` 列出明确的持续作用。`Contracts` 限定施力者、质量与时长。拒绝网格、曲线、颜色、粒子、特效名及自报价。材料本构参数与运动核分开，其他介质尚无准入和验收。
- [Godot 解码](../../game/world_law/runner_ops/admitted_graph.gd)与[液体审核](../../game/world_law/runner_ops/flow_admission.gd)核对图结构、操作签名、输入角色、边界、上限与报价。实际开场和运行中仍要检查现场。JSON 是研究产物，不能授权使用陌生世界的对象。

## 水团如何产生

| 条款文件 | 世界操作 | 有效范围与可观察后果 |
|---|---|---|
| [draw_liquid](../../game/data/magic_v0_5/flow/clauses/draw_liquid.json) | `Transport.metered_gather` | 5 m 内从指定供体取现水。满档 328 kg/s，出口 5.96 m/s，最大偏移 0.159 m。按初速和当地重力解低弧方向，偏向只影响之后出水的份额 |
| [balance_weight](../../game/data/magic_v0_5/flow/clauses/balance_weight.json) | `Drive.counter_gravity` | 半径 0.88 m，最多抵消 8.6 m/s²，总力 10.5 kN。当地重力为 9.81 m/s² 时仍会沉向下缘 |
| [keep_inside](../../game/data/magic_v0_5/flow/clauses/keep_inside.json) | `Constrain.normal_boundary` | 半径 0.542 m，允许内侧。进入前不捕获，向外越界才申请法向冲量，切向保留。每份加速度上限 140 m/s²，总力 43 kN |
| [draw_near](../../game/data/magic_v0_5/flow/clauses/draw_near.json) | `Drive.guide_velocity` | 半径 0.45 m，外部作用距离 5 m，目标法向速度上限 3.58 m/s，响应时间 0.176 s。进入区域后不再向中心拉，作用弱时会漏掉残水 |

继续沿用[同一条款目录](../../game/data/magic_v0_5/flow/clauses)。`keep_outside` 和 `keep_inside` 的半径、法向加速度和总力相同，只交换允许侧。`keep_above` 改用局部 y 为正的有限平面。`follow_tangent` 衰减法向速度，不能凭空发起旋转。`turn_down` 是局部匀加速。其余三条展示一条研究结果可组合多项世界操作。

| 条款 | 内含的作用 | 关闭后 |
|---|---|---|
| `direct_along_axis` | 盒内限、细长盒外法向导向、沿局部轴向两侧加速 | 撤去拉伸时，水按原动量和剩余力继续运动 |
| `draw_to_plane` | 向有限平面接近、向较大的局部球区内收 | 中间不会自动补面，可能形成孔或断开 |
| `diverge` | 按离中面的有符号距离向两侧驱动、细长盒导向 | 既无强制二等分，也无保证重合。重合必须靠回流或接触 |

5 内限、6 外避、7 掠面、8 牵分是检视台的四组输入。6 还用向下驱动，7 还用切向导向，不能把 5 和 6 的全部差异归因于边界符号。8 不含入口，1、2、4 是其中三条的开关。**组合关心谁作用于哪份水，不指定它最后长成什么样。**

## 单步所有权与结算

1. [WorldLedger](../../game/world_law/world_ledger.gd) 用 `open_flow` 签发和世界对象代次分开的运行句柄。端点持弱引用，检查控制者、世界代次、角色、介质和批次。取水时检视台的 `water` 是对 `suspension` 的 `act`，`source` 是对 `cistern` 的 `draw`。两者同属 `cistern/0`。创生改用 `issuance` 的 `create`，受力域与供给同属 `issuance/0`。借雨改用 `rainfall` 的 `intercept`，两端同属 `weather/0`。本机快照中活动端与供给端的句柄代次分别为 1 与 2。重开、转让或撤销后旧凭据不得复用。多项受力可共享 `act`。一次输运同时占用源与目的的写权，释放时一起交回。
2. [DAGProcessRunner](../../game/world_law/dag_process_runner.gd) 和 [WorldCapabilities](../../game/world_law/runner_ops/world_capabilities.gd) 绑定 `aim` 和句柄，沿用 `fixed → cast`、`begin → enter`、`follow → live`。起手前松开不扣款。前沿活动节点在步首汇总应付，余额不足即中止。按每条实际开启的强度和时长记费。关闭入口不撤销其它项，整图松手后需要重新施法。
3. [FlowOperations](../../game/world_law/runner_ops/flow_operations.gd) 只提交一次性受力和限量输运。每个活动步按实际开放的流量和时间转移整数毫克，未满一毫克的余数只在连续供水时保留。关供清零，原池仍持有尚未转移的质量。出流须完成账本扣转才进入物理。方向由出口、锚点和入口偏心决定，低弧目标超出抛射包络时，方向按该射线可达极限的切向解取值。初速上限不变。之后没有路径约束。施力端点可只接已有水。
4. 宿主先推进所有 runner，再对同一液体执行一次 [advance](../../game/world_law/capabilities/liquid_parcels.gd)。[运动核](../../game/world_law/capabilities/fluid_motion.gd) 以压力、黏性、内聚和重力得出本子步的共同自由速度。[作用项](../../game/world_law/capabilities/fluid_influence.gd) 按自身额度申请速度变化。先限加速度，再把各份质量乘以速度变化的绝对值求和，按总力乘步长限幅。实际冲量与有符号功分别发回执。各分量按 2⁴⁰ 单位每 m/s 量化，64 位整数求和后只转换一次，避免重命名改变加法顺序。物理求解其余部分仍用浮点，未作跨硬件逐位保证。
5. 空间用局部正交坐标。球、盒以外为正，有限平面以局部 y 为正，作用深度和横向窗口由 `half_m` 限定。法向指向允许区，按相对边界的速度预测越界。首入历史按物质序号记录，进错侧超过 0.75 个采样间距就失去接触。普通移动估计线速度和角速度，突变重置接触，快速扫掠留到第二批。禁止位置投影、统一角速度和切换模型。
6. 先由回池接收者扣转，再由 [FilmContact](../../game/world_law/capabilities/film_contact.gd) 按石面接触从各份水划走薄膜。石池录制中每步用整数 mg 核对 `原池 + 活动域 + 石面 = 初始水量`。石面栅格只分配接收者已有的水。最后经 [SpellReadoutBus](../../game/art_kit/stage/spell_readout_bus.gd) 提交运动、厚度、冲击和施法生命周期。A/B/C/D 不依赖角色。本批主动维持、松手、中断三种动作依赖施法生命周期。

### 创生的交付次序

1. [WaterInlet](../../game/world_law/capabilities/water_inlet.gd) 向账本预留新来源、付款账户与单价。此时批次已可寻址，库存为零。现场复核主控、批次、授权位置、账户和代次。入口写权和作用权分别检查。
2. [FluidFrame](../../game/world_law/capabilities/fluid_frame.gd) 由边界和出口共用。第一步不虚构位移。采样端口真实变换，在子时段中点插值，取点速度 `v + ω × r`。超限位移或转向停交本步并重建基准，失去授权或对象则中止相关作用。断供期间不积攒流量。
3. 步首先计划所有片段，再一起检查持续费用与新增物质费用。放不下的部分不会签发。获准的新增量通过 `commit_arcane_creation` 逐毫克实付，点口经 `commit_advected_gather` 移入活动域。分布口经 `split_lot` 接入分散采样。仅在完成转移后发布逐份质量、速度、动量和动能回执。点口每个实际出水步再发一条带姿态、口径和合计流量的只读 `flow_transfer`，没有第二笔转账。
4. `total_kg` 限制单次施法的累计新质量。离场、转存、落地或关口再开均不补回。按 F 重新施法需再次整图准入，仍用原账户。`flow_supply` 报告状态变化，`resting` 是间歇，`closed` 是关口，`full` 是接收受限，`exhausted` 是没有可再给的量。没有入口的图可接手旧水。不同来源批次的切换在 F10 重建实验，不宣称已能在一个活动域内混合选取。

## 额度及失败的含义

[费表](../../game/data/magic_v0_5/flow/tariff.json)限定单项 90 kN、180 m/s²，整图 150 kN、340 m/s²，输运总量 500 kg/s，初速上限 12 m/s，单合同最多 1,600 kg 和 30 s。整图沿用每秒 60 法力的上限。控制上限是实验定价，未作数值平衡。

- 输运报价分别计速率、初动量率、初动能率与作用体积。其它作用按力、加速度、体积及导向能力定价。各节点再乘质量平方项，按整图作用数重新计算叠加项。开场计节点和跟踪成本。不得用反向冲量或负功抵账。
- 开场检查整图最高承诺。运行持续费随开启强度计时，包含可用能力的占用。满域、缺源或没有采样空位时入口不计持续量。只剩尾量时按实际可收的质量缩小本步强度。目标超出射程时入口不交付，独立开启的其他作用仍会计费。读数里的实际做功不等于法力消耗。
- 创生另计 1 微法力每毫克。报价按累计上限预估新增量，峰值检查计入每秒创生费用。为活动口预留 6 m/s 的继承速度，加相对出速不超过 12 m/s。固定口采用相同的保守上限。整图上限含开场、非线性作用持续费和物质费用。
- 检视台可设 1 至 960 L 的活动域。水的密度取自物性资源，8 L 对应 7,984,000 mg，960 L 对应 958,080,000 mg。旧版每次等够 9.98 kg 的行为已退出。连续受力能泄漏。重启、改图、撤力的语义各不相同，只有重启重新发库存。没有任何射线、相机、声音或着色器可以补量。
- 第一批记录取自 Godot 4.5.1 Forward+ / Metal，60 Hz 固定步。将四个用途全部重命名，在同一实验各运行 620 步，逐份历史、支撑、存量与余额一致。白模、台面和肩后连续操作也复用了同一份初态和输入。此处只证明这组执行条件。画面复核与限制见[生产单](../art_assets/v2/flow_constraints.md)。

## 组合验证的范围

**3C 复核。** 17 条已学条款不重复取 1–4 条，每个现场有 3,213 个候选子集。按相同的 300 法力上限，按原序与逆序重组合法输入，逐字节校对。每份合法绑定另在 Godot 重做准入、启动、推进三个世界步、松手，核对总量。共 4,496 份合法绑定。这里会重复使用同一组条款，数字不代表法术种数、长程稳定性或画面质量。

| 现场 | 缺输入或角色不合 | 其它拒绝，含争写和超限 | 准入 |
|---|---:|---:|---:|
| 现成池水 | 2,420 | 205 | 588 |
| 天气 | 2,121 | 427 | 665 |
| 各创生授权位置，固定、活动、高处共三处 | 每处 697 | 每处 1,435 | 每处 1,081 |

**3A、3B 当时的复核。** 14 条条款各取 1–4 条、不重复，共 1,470 个子集。300 法力的同一制作期上限。已有水快照里 909 组缺创生口，158 组超限，403 组准入。固定口和移动口各有 610 组准入，378 组来源签名不符，179 组争用入口，303 组超限。各快照内合法组合倒序提交字节相同。1,623 份现场绑定在 Godot 启动、推进三步并释放。这里只核对签名与运行交接，不据此推断成品数量或全部画面的质量。自选名称、长时间运行与同机位反证另见[本轮实机](../art_assets/evidence/flow_supply/README.md)。

**第一批留档。** 从 11 条已学条款中取 1–4 条，每个子集只取一次，不重复选同一条。交替使用固定、进入时和实时跟随三种锚定方式，在同一现场快照及 300 法力预算下尝试链接。561 个子集中 158 个超出约束或额度。其余 403 个各自倒序再提交，导出结果相同。在 Godot 内分别启动、推进三个世界步并解除。这里只核对能否准入、付费和退出。部分组合不含取水，部分作用会互相抵消。没有据此增加成品魔法的数量。

另做了运行中更换供体控制者、撤销活动域、两个输运争写、施法前松开和维持中耗尽法力的复核。供体失效时停止取水，仍有权限并已付款的作用可继续。活动域失效时须停止施力。耗尽后水继续在世界中运动。已有 29 份旧图和当时 4 份预装图分开导出核对，冻结目录未变。

## 小量与大量如何使用同一份准入图

F10 的 `--flow-litres` 设置**新实验**的容量，`--flow-lps` 设置希望开到的流量。它们是实验边界条件，不属于玩家词、研究条款或上层 DSL。原池默认有 2,300 L，干池实验库存为零。没有另编一份小水团配方。

1. 以容量比的立方根缩小局部导向、单侧边界的几何和入口可用偏心。重力补偿保留已准入的捕获范围，使入流水能完成从池面到锚点的行程。`set_flow_span` 只允许在开场扣款前选择 `(0,1]`。原图给的力、加速度、速度、射程、质量和费用上限不增加。
2. 省略流量时，借池水按容量占 960 L 的比例开启入口。借雨按已准入的截取上限开启，实得还受区域、雨强和接收余量限制。创生按本域容量每秒一次换算成质量流率，并以准入峰值封顶。显式给定流量时，先换成质量流量，再按图上限截断。计量与定价直接读双精度开度，空间偏向仍可用向量。不能从单精度向量读回开度结算长时间供给。入口方向只影响新水。每步按出口实际通过的时间区间和中点布置初始位置。已扣质量决定初动量与动能回执。
3. 一个活动域只持有同一份受控批次。账本用毫克，连续运动采样用本次容量的约 1/80 作为参考，读出用每个活跃采样的真实质量。`unit_mg` 是单份上界，`masses_mg` 必须求和回到 `mass_mg`。出口连续时间段用 `intervals_s` 传递，同一连续通量的前序编号用 `predecessors` 传递，数值拆分的父编号用 `parent_serials` 传递。父序号服务于数值历史交接，没有寻址、授权或施法意义。
4. `gravity_m_s2` 传递该域的重力加速度。泡的相对浮升使用它和水流加速度估计。光学卷气不产生新的物质权属、热量或付费项。暂停、切材质、切白模或拉近镜头不会修改输入图和账本。

[本轮工程边界与实机对照](../art_assets/v2/flow_resolution.md) · [操作命令](../../game/README.md)
