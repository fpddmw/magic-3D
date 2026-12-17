# 液体阶段交接 · 从来源到落点

> 3C 交付快照。后续已沿[初次相变](matter_phase.md)、[连续相界](phase_front.md)、[固液主干](matter_foundation.md)与[编排接力](../../v0.5/material_processes.md)推进。下方的缺口和工作单按当时范围理解。后续顺序见[主线计划](execution_roadmap.md)。

2026-12-13 · Godot 4.5.1 Forward+ · F10 单活动域 · [工程索引](README.md) · [v0.5 组合契约](../../v0.5/flow_contract.md) · [本批增量清单](precipitation_delivery.csv)

**3C 当时的交接边界。** 已能把一份真实来水交给不同作用，再把结果还给世界。尚不能在两份不同权属的水合流后可靠地只冻其中一份。局部冻结最先会遇到的缺口是这份水在换表示后如何继续被找到。

[借一场雨 · 11.4 秒](../evidence/flow_precipitation/rain.mp4) · [自然雨和晴天造雨的两组同机位实验](../evidence/flow_precipitation/pair.mp4) · [交互入口](../../../game/README.md) · [逐步记录](../evidence/flow_precipitation/README.md)

## 这一阶段可以交接什么

| 能力 | 直接打开 | 可交接的判断 |
|---|---|---|
| 有水才取、连续供给、受力和撤力 | [石池](../../../game/art_lab/atomic_studio/hydric/CisternStudy.tscn) · [第一批清单](flow_constraints.md) | 入口关闭后，已离开池面的水仍按原动量运动。抵重、边界、导向和驱动可拆开。一次施力可直接接回同一批旧水 |
| 小量与大量、连续表面与内流 | [单件检视](../../../game/art_lab/atomic_studio/hydric/ContinuityStudio.tscn) · [8 L 与 960 L](../evidence/flow_resolution/scales.jpg) · [气泡对照](../evidence/flow_resolution/air.mp4) | 质量、分布、实际速度与联系先成立。体积、扫掠与贴面水深一起重建水面。笔触和气泡单独读运动。检视容量可取 1–960 L |
| 3A、3B 供给和端口 | [空间涌泉](../../../game/art_lab/atomic_studio/hydric/OutletStudy.tscn) · [交付](flow_supply.md) · [只换作用](../evidence/flow_supply/pair.mp4) | 是否签发、出口位姿、阀门、初动量、持续受力可分开。移动出口不能带走早先发出的水。空间光隙的光学附件可以单关 |
| 3C 分布供给和在途物质 | [雨区](../../../game/art_lab/atomic_studio/hydric/PrecipitationStudy.tscn) · [交付](flow_precipitation.md) · [逐件白模](../evidence/flow_precipitation/parts.jpg) | 借现雨会从上空扣掉相同的在途份额。付费造雨只分配许可量。截取不引入新速度。形成局部连续液体后沿用上面的运动与表现 |
| 接收和残留 | [石盖与开放池面](../evidence/flow_precipitation/shelter.jpg) · [去向账](../evidence/flow_precipitation/exchange.csv) | 池水可回收，地面按实际接触湿润。砌体和排水各有账。局部满溢不会计成全部入池。飞溅、气泡和视觉雨丝均不可被再次取用 |

判断一次构筑是否可复用，先试着删掉入口，换作用，停一拍，再接原批次。角色、镜头、原子开关都应可以独立撤走。提供给玩家的是对来源、范围、力与时机的选择。上面的几个例子是制作现场的输入对照，不能据此建立固定的词语到画面的映射。

## 代码从哪里接

1. **组合和准入**。[17 条已学样本](../../../game/data/magic_v0_5/flow/clauses)经现有 `ClauseLinker` 复拼。检查[离线规则](../../../tools/magic_dsl_v0_5/flow.py)与[运行规则](../../../game/world_law/runner_ops/flow_admission.gd)是否同时承认，整图按[费表](../../../game/data/magic_v0_5/flow/tariff.json)重定价。[11 份已准入图](../../../game/data/magic_v0_5/flow/admitted)只是可启动的例子。战斗执行无需模型。
2. **权属和供给**。[账本](../../../game/world_law/world_ledger.gd)持有来源批次、对象代次和控制者。`draw` 借库存，`intercept` 取在途，`create` 要签发和付款，`act` 允许作用于同批的活动水。一个持续图最多四个独立条款和一个供给写者。[供给执行](../../../game/world_law/runner_ops/flow_operations.gd)先计划可收量，受库存、授权、空间、域容量及采样余量共同限制。普通缺水不升级成创生。
3. **运动和局部接触**。[LiquidParcels](../../../game/world_law/capabilities/liquid_parcels.gd)连接同一持有人的连续和分散份额。[FluidMotion](../../../game/world_law/capabilities/fluid_motion.gd)先取自由速度，[FluidInfluence](../../../game/world_law/capabilities/fluid_influence.gd)在同一步内分配各条作用的有限冲量。压力只在连续域成立，线性空气阻力只在分散表示使用。不要在新材料代码里复制一次作用或结算。
4. **表示交接**。[空中分布](../../../game/world_law/capabilities/dispersed_liquid.gd)以位置、重量、来速和尺度代表许多滴。[局部接触](../../../game/world_law/capabilities/liquid_coalescence.gd)决定何时交给连续表示。收件点、合并质心与速度来自运动。分裂换细采样时保留质量和运动历史。流股前序、样本细分父序、笔触轨迹标识各有用途。
5. **世界步与观察**。[检视台宿主](../../../game/art_lab/atomic_studio/hydric/parcel_bench.gd)负责放置上游、池子、锚、石面和测试账户，按世界时钟推进。正式关卡要让宿主管理这些现场对象。`DAGProcessRunner` 不应再被另一时钟同时推进。[SpellReadoutBus](../../../game/art_kit/stage/spell_readout_bus.gd)仅发布已成立的读数。相机、检视数据和贴图都不能反推存量。
6. **画面**。[液滴投影](../../../game/art_kit/A_carriers/droplets/drop_projection.gd)只供稀疏轨迹绘制。[连续投影](../../../game/art_kit/A_carriers/water/liquid_projection.gd)把液体支持和扫掠交给[同一占据场](../../../game/art_kit/B_media/water/liquid_occupancy.glsl)与[液面](../../../game/art_kit/A_carriers/water/liquid_skin.gd)。[湿膜](../../../game/art_kit/D_events/D03_surface_film/wet_contact.gd)保留在接收面。[池面](../../../game/art_kit/A_carriers/hydric/terrace.gd)与[飞溅](../../../game/art_kit/D_events/D02_water_spray/impact_drops.gd)读取相同撞击，各自响应。

### 继续开发时最容易混淆的量

| 问题 | 可用依据 | 不可混加的量 |
|---|---|---|
| 现在手里有多少 | `active_mg() = mass_mg + dispersed.mass_mg`，与持有人在该批次的可用液水核对 | `intercepted_mg`、`coalesced_mg` 和 `created_mg` 是累计量。湿膜、回池、砌体或排水已经离开活动域 |
| 水在何处 | 读当前活动份额的位置、速度、质量、覆盖尺度和接收者 | 显示雨丝条数、体素等值面的表观体积、相机可见性 |
| 哪些相连 | 连续域的真实近邻与接触，供给段的实际前序 | 单凭编号连续、同批次、同一个目标、同一个施法者 |
| 谁有权接手 | 世界活体、代次、批次、句柄权限，运行步重新核实 | 运动数组下标、`serials`、`parent_serials`、液滴显示键、图中条款用途名 |
| 成本是否已经发生 | 节点开启、实际签发、账户和通道回执分别查 | 物质交接再收一次创生费，或用正负做功对冲许可费 |

本阶段总量复核用整数毫克，能量接口沿用微焦耳，帧上位置和速度采用米和米每秒。落到池里的不同批次仍分账。当前受控域只允许一批，预装不同来源的检视案例切换时可重建实验。**同一活动域内多来源混合后的再选择仍未交付。**

## 3C 时拟定的相变前置工作单

下表是建议顺序，未在本轮偷偷加入指令、热源、冰壳或固体成品。沿用[六项基座](flow_resolution.md)第 4–6 项。先验证最小单批次路径，再扩大授权范围。

| 次序 | 只做这一件事 | 通过依据 |
|---|---|---|
| 4A 选择 | 同一批水经一次空间选择，分别以“一次选中的物质”和“此后经过这里的物质”接手。让水移开、改变采样、分裂、回接、落地 | 前者跟水，后者留在空间。每次拆合记录原持有人、批次、分配量和去向。旧代失效或超额选择无权借同位置的新水补齐 |
| 4B 多来历 | 有许可的来水和无许可来水进入同一局部。先对照同源的两个入口，再试付费来水与现成雨的不同权属。控制权按份额处理 | 沿用 `WorldLedger` 及选择器。混合不洗掉来源，分开不复制权限。带走、交还、失权和重新授权能逐批复核。做不到就保留单批次边界 |
| 5A 局部温度与相份额 | 先隔离静止液体的一侧施冷，对侧保持无热输入。再改成运动液体，停冷、反向加热。上一次选择持续跟踪 | 同时看到冷边、液芯和流动的暖侧。热量不足只能改变温度或转化有限质量。所有相之和与源批一致，核对显热、潜热、剩余热及去向。暂停和重读不能重复扣账 |
| 5B 固体交接 | 由真实固相在局部形成连通截面，再给碰撞、强度和支撑。先做自由坠落与接触承重两组白模 | 固相从流体压力求解中按份退出。未冻结的水不能穿过已闭合的壳。无支点或持续约束就下落。单侧支点、双支点、加重、融断的结果必须能被世界接触复核 |
| 5C 热端与回转 | 追踪液体蒸发、气相接收、冷凝及回流。雾滴和水汽分开处理 | 相变不能靠隐藏几何。离开的质量和能量必须有接收者，重新回液时有合法材料、位置与速度。自由水幕在第 6 项单独验证 |

### 局部相变第一次接线

优先读 [PhaseChange.convert_share](../../../game/world_law/capabilities/phase_change.gd)、[ThermalExchange](../../../game/world_law/capabilities/thermal_exchange.gd)、[水池子网格](../../../game/world_law/proxies/water_pool_proxy.gd)。它们已有热账户、按批冻结和湿面结算。[受限凝聚体](../../../game/world_law/capabilities/cohesive_volume.gd)与[旧输运](../../../game/world_law/capabilities/advected_gather_stream.gd)只作守恒和既有行为参考。

**不能直接在运动步之间独立调用一次 `convert_share`。** 它改变持有人的 `ice_lots`，而 `LiquidParcels.current()` 要求运动液相与账本可用液水相等。少了同步更新，下一步就会把这个域视为无效。先在一个世界事务内计划选中量、热预算、相去向和接收空间，全部可提交时一起更新账户、分相质量、活动采样与动量，再发回执。任何一步拒绝都要保持原状态。相同方向的动量移交和不能再分辨的耗散要分列。

**首次验收只冷一侧。** 外界从表面抽热时从受冷面向内发展，局部内冷源允许改变前沿方向。先确定热接触和每处的可转化份额，再由同一份固相占据决定壳厚、透光、接触、强度与剩余通道。反向加热要重新打开通道并交回液体。只换材质、套一层壳、达到固定百分比就整团锁死都应退回。

**固体的第二次验收才加负载。** 先核对[支撑](../../../game/world_law/capabilities/mechanical_support.gd)、[结构结合](../../../game/world_law/capabilities/structural_binding.gd)和[世界接触](../../../game/world_law/capabilities/world_contact.gd)能否消费相同的持有人、真实截面与力矩。悬空、水上漂浮、贴地生根、两岸承重各需要能解释的支点或力。白模阶段先关材质和伴随粒子，再看标准参考光。通过前不承诺行走区域。

## 保留与停点

- 交付位于同一个 F10。主关卡、正式镜头、输入和战斗 UI 未迁移。F8 明渠、F9 旧水冰实验及历史工程原件继续留作对照。首版雨丝退回件和原因在[台账](rejected_assets_tech_specs.md#r10--稀疏汇入时近景出现放射状排线)。
- 液滴以有质量的分组中心采样。很细的遮挡、窗口边缘和液滴间碰撞没有逐滴精度。砌体与排水是有限实验的去向，当前不模拟整城径流。物质不因画面不可见而消失。网格、轨迹与运动核的预算适用于当前单域。
- 材料参数可替换不等于所有液体都成立。此轮只验水。熔融金属、岩浆、泥浆需要自己的流变、热账与光学验证。主体物质、力、热和表现仍需分别可复用。
- [早期运动](flow_delivery.csv) · [采样和光学](resolution_delivery.csv) · [供给与空间出口](supply_delivery.csv) · [本批交付](precipitation_delivery.csv)。较早清单记录各自当时的内容。比对当前版本时以最新触及该文件的清单为准。审美由用户签收，整关性能另验。
