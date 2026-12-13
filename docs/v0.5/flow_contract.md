# v0.5 · 液体供给、空间出口与受力组合

> [液体阶段交接](../art_assets/v2/liquid_handoff.md) · [3C 借雨与造雨](../art_assets/v2/flow_precipitation.md) · [实机与同机位对照](../art_assets/evidence/flow_precipitation/README.md) · [逐件指纹](../art_assets/v2/precipitation_delivery.csv) · [六项基座](../art_assets/v2/flow_resolution.md)。下一步先定义可跟踪的物质子集，再验证局部相变和支撑。自由水幕仍待后续。

2026-12-13 · `magic_dag_v0_5` / `0.5.flow.1` / `flow-1` · [规范 §4.3](magic_language_and_compilation_spec.md#43-运行期动态托管与多阶段对象边界) · [工程基座](engineering_foundation.md) · [两批交付单](../art_assets/v2/flow_constraints.md) · [空间涌泉](../art_assets/evidence/flow_supply/outlet.mp4) · [借池水](../art_assets/evidence/flow_resolution/cistern.mp4)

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

[四格录像](../art_assets/evidence/flow_constraints/boundary.mp4) · [同一时刻](../art_assets/evidence/flow_constraints/boundary.jpg) · [白模](../art_assets/evidence/flow_constraints/allowed_side.jpg)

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

- 版本入口在 [schema.py](../../tools/magic_dsl_v0_5/schema.py)、[legacy.py](../../tools/magic_dsl_v0_5/legacy.py) 和 [flow.py](../../tools/magic_dsl_v0_5/flow.py)。仅本版启用 `FlowHandle`。冻结的 v0.3 文件、已有五种端口及 29 份旧图不迁移。另记十一份 [F10 准入图](../../game/data/magic_v0_5/flow/admitted)，不计作新语料。
- 唯一离线入口依然是 `LearnedClause → ClauseLibrary → ClauseLinker.compose → AdmittedCast → export_dag`。[组装声明](../../game/data/magic_v0_5/flow/assemblies.json)给出宿主快照和条款用途。自选图在同一快照上重组。检查作用范围、介质排除、授权、并发冲突、声明完整性和整图价格。不允许把尚未研究的共同组织塞进并行链接。
- 本批只开一个受限子集。1–4 个独立持续节点，每个对应一个已学条款，合计最多 8 个作用主体。单条款可声明多个确定作用。节点以 `release` 或 `timeout` 退出。当前不接跨版本混编、任意因果边、储备移交、无范围地选择世界里所有来水、跨批次混合寻址或相变。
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
