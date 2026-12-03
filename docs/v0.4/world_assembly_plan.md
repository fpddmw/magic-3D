# Magic 3D · 共享世界、魔法构成与艺术兑现：收束工程实施计划（`world-assembly.0.1`）

> [!IMPORTANT]
> **阶段收束与路线接棒声明（2026-12-02）**：`world-assembly.0.1` 已完成并封存 **Batch 0（`1a303ae`）、Batch 1（`70e52e0`）与 Batch 2（`6138755`）**，当前实机切片基线锁定在 `@ 8dd974a`。  
> 1. 礼拜堂中庭垂直切片的渲染风格、相机、资产与性能门禁继续执行 [视觉风格与垂直切片规范 v0](visual_style_spec_v0.md)；  
> 2. 本计划原拟定之 Batch 3–4 与语言/编译器演进已收敛并升级至 [魔法语言学与可编译构筑规范（`v0.5`）](../v0.5/magic_language_and_compilation_spec.md)（包含对 `dsl_spell_adapter.gd` 与 `AnomalyWellProxy` 的债务清偿、DAG `ProcessRunner`、`LearnedClause + ClauseLinker` 与 `AltarService` Milestones 1–4）。

> 历史基线状态：保留 `v0.3/0.3.1` 历史可回放基线。  
> 核心目标：将 [魔法形而上学 v0.3](../v0.3/魔法形而上学.md)、[Magic DSL v0.3](../v0.3/Magic_DSL.md) 与 [原子资产族](../art_assets/README.md) 彻底缝合，建立**普通世界物体与魔法主体共享的极薄数据模型、可并发的介质/形态/能力生产架构、以及以 20 项经典奇幻意向为校准尺的 Batch 0 → Batch 4 分批门禁**。

---

## 一、核心架构收束与硬边界

1. **三层精确职责（禁止平行另造一套 DSL 或通用模拟引擎）**：
   - **全局法术组织层（延续 `v0.3` 六面契约）**：`Concepts / Subjects / Relations / Processes / Contracts / Expression` 继续负责**多主体关联、阶段流转、跨时间寄托、外术干涉与付费/责任归属**。
   - **局部存在与实体层（`Medium × Form × Capability`）**：
     - **`MediumProfile`**（存在内容的默认物性与专业视觉/声效资料）：区分 `kind = material`（具有实际质量 `lot` 份额与状态：冰、岩、金属、木、液态水等）与 `kind = effect`（压力、热作用、光学、重力等有限作用量，禁止给非物质填假密度或把 `SphereMesh` 冒充信息）；`nature=water` 与 `medium_profile=ice` 分离，冰是固态水的默认物性与美术包，不是新符文。
     - **`FormSpec`**（空间组织、稳定局部坐标/区段/锚点、形变与有限断裂模板）：复用 `Body / PathGraph / SurfacePatch / Region` 与既有 `F01–F16` 载体；为固体形态仅维护少量介质无关预切结构模板（`F03_arc_chunks`、`F08_panel_chunks`、`H01_block_chunks`），将资产开销从 `M × F` 压回 `M + F`（木材/金属等特殊破坏允许显式单独适配或申报不支持）。
     - **`CapabilitySpec`**（有明确输入、输出、提供者、计费与回执的可注册能力）：禁止只写模糊标签（如 `solid` / `entity: true`）或按法术名分支。
   - **世界运行时记录与薄回执**：
     - 四类稀疏记录（不造 `UniversalSubjectBase` 巨类，直接映射原生 Godot 节点）：
       1. `WorldRecord`（`world_id`, `origin`, `engine_binding`, `content` 含可拆并追踪的 `lot` 份额, `geometry`, `components(motion/structure/thermal/surface)`, `natural_capabilities`, `grants`, `relations`）；
       2. `EffectRecord`（有作用量的非物质实例）；
       3. `RelationRecord`（具名端点、通道、容量、条件、控制与供给）；
       4. `AccountRecord`（按 `mana / material_kg / kinetic / thermal_J / electric / info / support_capacity` 严格分账，禁止非守恒万能能量互换）。
     - **`ChannelReceipt` 统一类型化信封**：`receipt_id / commit_tick / source / receivers / capability / channel / locality / facts / changes / account_refs`；严格**单结算者原则**（Jolt 已产生的碰撞冲量绝不二次施力，视觉粒子与 `AnimationPlayer` 绝不反写物理）；区分命中事实与实际结局（弹偏 `deflected`、局部截断 `local_block`、阻尼穿透 `cleave_damped`、嵌入 `embedded`、崩碎拆份 `fractured/partitioned`、真实热/湿交换等，禁止通用 `hit → delete`）。
2. **五类可复用执行代理与 Godot 4.5 / Jolt 硬约束**：
   - `Rigid`（Jolt `RigidBody3D` + 有限凸包）、`Front`（8–16 段查询前沿）、`Region`（有界查询域）、`Constraint`（有限承托/可控约束、`AnimatableBody3D`、`CharacterBody3D` 显式适配）、`Path/Topology`（有限边邻接图）。
   - **Godot 4.5 + Jolt 铁律**：`cast_motion` 前必须单检初始重叠；`get_rest_info` 不用 `motion` 参数；Jolt 多体接触冲量仅为估计值，脆性破裂必须使用校准后的游戏阈值；**严禁 Jolt 撞停物体后再脚本瞬移穿墙**；严禁为了动静检测指标强行把宏大仪式前摇压进 `0.8–1.6s`；严禁让演出淡出删掉真实留存实体或已发射的世界空间粒子。
3. **禁止膨胀边界**：不实现全三维 Navier–Stokes 流体、任意网格运行时切割、万能关节约束求解、全局精确热传导或全光线物理求解；未实现的领域能力在法坛校验层诚实返回 `capability_gap`。

---

## 二、20 项经典奇幻意向（`J01–J20`）与 6 组压力题（`S1–S6`）移植清单

| 编号与经典意向 | 存在/介质 | 空间组织 | 能力与代理 (`Capability / Proxy`) | 关键反例与形而上学检验点 | 归批 |
|---|---|---|---|---|---|
| **J01 岩石球** | `rock`（借自然石） | `H01` + `F10` 离散 | `guided_motion` + `rigid_contact`（`Rigid + Constraint`） | 撤法按重力落回不淡出；借材不替假模型 | **B1** |
| **J02 辉剑圆阵** | `optical/ice/crystal` | `F10` + `F02` | `material_source` + `guided_motion` + `Rigid/Front` | 缺槽不填，打断时已派成员各自继续 | **B1→B3** |
| **J03 月光剑** | `ice` / `pressure+thermal` | `H05` + `F03` | `front_propagation` + `impulse_delivery` + `thermal` | 近战/离体波分账；柱挡仅局部溃散 | **B1→B2** |
| **J04 迟行火核** | `thermal` + 可燃物 | `F01` + `F04` | `field/front` + `impulse_delivery` + `thermal_exchange` | 炸石留热痕不自燃；湿木先蒸雾延迟点燃 | **B2** |
| **J05 暗月** | `optical` + `arcane` | `F01` + `Region` | `optical_attenuation` + `arcane_suppress` | 默认无引力吸石、无碰墙爆炸 | **B1→B2** |
| **J06 古龙雷击** | `electric` + 湿水/金属 | `F10` + `F13` | `conduction/discharge`（`Path/Topology`） | 干石不传导；断边生余弧不跳空 | **B3** |
| **J07 巨型旋风** | `pressure` | 柱域 `Region` | `field_acceleration`（径/切/轴复合力） | 卷起真实 `WorldRecord` 碎石残冰 | **B1** |
| **J08 可踏冰柱** | `water → ice` | `F11` + `block/column` | `phase_change` + `rigid_contact` + `brittle` | 保留 `lot` 需热汇；撤法仍留场可踩；超载真碎 | **B2** |
| **J09 石墙/斜坡/桥** | `rock` | `F12` 结构模板 | `rigid_contact` + `mechanical_support` | 超载按接缝局部坍塌；适配 `CharacterBody3D` | **B2** |
| **J10 控水与截流** | `water` | 有限池/槽 `F05/F08` | `material_flow` + `mechanical_support` | 撤法后水量守恒倾泻回流 | **B2** |
| **J11 有支点蛛网** | `fiber/arcane` | `F13` + 真实墙柱支点 | `mechanical_support/adhesion` | 支点断开对应边即脱 | **B3** |
| **J12 磁力抓取** | `metal` | `H01` + `Region` | `guided_motion`（本性限定 `metal`） | 无法抓取纯木头/石头 | **B1→B2** |
| **J13 活化器物** | 已有 `H01` | 已有实体 + `F16` | `guided_motion` + `arcane_grant` | 器物不变成新 NPC，保留质量与破坏阈值 | **B3** |
| **J14 守卫刻文** | `arcane` + 触发源 | `F16` + `F13` | `observation/relay` + `deposit/deliver` | 施法者离场靠预付账户触发；防重放 | **B3** |
| **J15 反魔法场** | `arcane` | `H07` `Region` | `arcane_suppress/sever` | 只压外加支撑（光幕/悬浮），不删天然冰石 | **B2→B3** |
| **J16 静止器（S6）** | 已有 `H01` + `kinetic` 账 | `H01` + `F16` | `mechanical_lock` + `deposit/capture/deliver` | 无撞击输入储备=0；解封按实录矢量释放 | **B3** |
| **J18 远端侦测** | `information` | `F16` + `F13` | `observation/relay` | 失联冻结最后合法样本，禁止伪造坐标 | **B3** |
| **J17 / J19 / J20** | 声学 / 空间门 / 生命 + 局部时率 | `F17` / `H04` | `acoustic` / `spatial_passage` / `life_growth` | 当前诚实返回 `capability_gap`，**延后至 B4** | **B4** |

> 同步验证 **6 组核心压力推演**：`S1`（同质异形：自然冰/冰刃/冰墙）、`S2`（同形异质：`F03` 冰体/分段压力/纯光学）、`S3`（踏水行 vs 冻水成桥）、`S4`（承重火幕泼水与切断）、`S5`（切断敌方光幕接住落石）、`S6`（静止器储冲量闭环）。

---

## 三、单工作区并发治理铁律（Codex Desktop 全程可见）

1. **禁止新建 `.local/worktrees/...`**：本计划内**所有 Codex session 均直接以 `-C /Users/a17919/Documents/ChatGPT/city-fates-3d` 启动**，保证用户在 Codex Desktop 的 `city-fates-3d` 主项目里能看见全部线程与进度。
2. **目录所有权绝对正交**：同一批次内并发运行的 `L1 / L2 / L3` 线程**严禁跨区改文件**：
   - `L1`：只写 `game/world_law/`、`game/runtime/`、单测脚本；
   - `L2`：只写 `game/art_kit/media/{对应介质}/`、`game/art_kit/families/*/chunks/`、`game/assets/vfx_source/`、`tools/asset_pipeline/`；
   - `L3`：只写本批分配的 `game/art_kit/families/<F>/`、`game/art_kit/effects/` 与 `curves/`；
   - `Gate`：批内 `L1/L2/L3` 全部停手后，唯一允许写 `game/art_lab/wa_b<N>/`、`docs/art_assets/evidence/wa_b<N>/` 与执行 `git` 操作的串行收敛线程。
3. **共享工作区 Git 锁纪律**：并发通道 `L1 / L2 / L3` **严禁执行任何 `git add / commit / checkout / push`**；只有 **Batch 0 串行线程** 与各批 **串行 `Gate` 线程** 负责导入 Godot、跑通回归与审计、**按文件路径显式 `git add`**（绝不用 `git add -A`，绝不触碰 `game/data/magic_v0_3/trials/aim_transfer/*.json`）、提交并推送 `origin feat/world-assembly-0.1`。

---

## 四、分批施工排期与门禁（Batch 0 → Batch 4）

### Batch 0 · 基线汇合与薄合同冻结（**单线程串行**）
- **文件范围**：集成干线 `feat/world-assembly-0.1`、`docs/v0.4/`、`game/art_kit/`（从 `10f8f5c`、`631204b`、`35c8529` 择优合入既有 `F01/H07/F08/F13/F16/X` 资产）、`game/world_law/{world_ledger.gd, channel_receipt.gd, contracts.gd, hall_world.gd}`、`game/runtime/arc_cast.gd`。
- **关键动作**：
  1. 择优合入四条历史分支资产并记录 `docs/v0.4/baseline_manifest.json`；
  2. 落地 `WorldRecord(lot/grants)` / `EffectRecord` / `RelationRecord` / `AccountRecord`、`ChannelReceipt`、四类 Spec 加载器；
  3. 拆解 `hall_world.gd::deliver()`（分离纯冲量交付与结构损伤）并解除 `arc_cast.gd` 硬编码「首次碰撞统一终止」。
- **退出门禁**：`v0.3` 32/32 Python 与 30/30 引擎回归不退化；`world_ledger` / `channel_receipt` 新测试绿；提交并推送 `docs/v0.4/batch0_verification.json`。

### Batch 1 · 共享世界固体、分段前沿与纯光学（**3 路并发 → 串行 Gate**）
- **并发分工**：
  - `B1-L1`（`world_law/` & `runtime/`）：`Rigid + brittle_response`（Jolt 结算后安全拆份 `lot` 为真 `RigidBody3D` 碎片，不二次施力）；`Front` 8–16 段扫掠代理（初叠检测+局部阻塞+目标去重，共用 `F03/F04`）；`Optical` 零碰撞透射域。
  - `B1-L2`（`media/{ice,rock}/`, `*/chunks/`, `asset_pipeline/`）：`ice/rock` 介质包（晶面/断面/霜粒/世界碎屑/分层音）+ Blender 3 套通用断裂凸包模板（`F03_arc_chunks`、`F08_panel_chunks`、`H01_block_chunks`）。
  - `B1-L3`（`media/{pressure,optical}/`, `families/{F03,F04}/`, `effects/`）：`pressure/optical` 介质包 + `F03/F04` Shader 逐段 `alive[N]/disturb[N]` 局部溃散；彻底废除全命中统一播 `X06`。
- **退出门禁（`B1-Gate`）**：**`S2`（F03 冰刃弹性弹偏 vs 高速撞碎留地且可被 `J01` 再浮起 vs 撤法惯性飞出；压力刃左翼撞柱消散右翼续飞；光学刃穿柱零停零火花）+ `S1`（自然冰块 / 冰刃 / `F08` 冰墙共享规则）+ `F04` 分段缺口 + 慢拍蓄势前摇可辨识复核**。

### Batch 2 · 性质赋予、热与相变、有限水体与承载（**3 路并发 → 串行 Gate**）
- **并发分工**：
  - `B2-L1`（`world_law/`）：`mechanical_support`（静止/`AnimatableBody3D` + 有限负荷账本 + `CharacterBody3D` 适配）、`arcane_grant / suppress / sever`、解耦 `F01` 重力为可挂能力。
  - `B2-L2`（`world_law/`）：有限水池/水渠 `material_flow`（`material_kg` 守恒）与 `thermal_exchange / phase_change`（潜热收支、湿膜吸热延迟引燃、`water↔ice` 同 `lot` 原位转化）。
  - `B2-L3`（`media/{water,thermal}/`, `families/{F08,F01,F11}/`）：水/热视觉与粒子资源、`F08` 承压/失稳/水倾泻与 `F11` 可踏冰柱。
- **退出门禁（`B2-Gate`）**：**`S3`（踏水行撤法落水 vs 冻水成桥撤法留存）、`S4`（承重火幕受水蒸雾与切断下落）、`S5`（切断光幕并接住落石）、`J04`（石/干木/湿木同热不同命）、`J08/J09/J10`**。

### Batch 3 · 关系网络、电性与信息、寄托账户与 20 符文冻结盲测（**3 路并发 → 串行 Gate**）
- **并发分工**：
  - `B3-L1`（`world_law/`）：以真实 `RelationRecord`/`AccountRecord` 取代 `F13/F16` 验货假信号；`conduction/discharge`、`observation/relay`、`deposit/capture/deliver`（`J16` 空放 0 冲量 / 储力释出、`J14` 守卫印防重放）。
  - `B3-L2`（`media/{electric,arcane}/`, `families/{F13,F16}/`）：电弧/断路余弧与奥术应力/储备可读刻度。
  - `B3-L3`（`game/data/magic_v0_4/`, `tools/magic_dsl_v0_3/`）：v0.4 增量注册表、`tariff-0.4`（自然借材 vs 具现 vs 以太持续费区分）、知识卡导出器与 `capability_gap` 诊断。
- **退出门禁（`B3-Gate`）**：实机通过 `J06/J14/J16(S6)/J18` + **冻结代码资产后 5 组未见 20 枚符文图盲测**（含 1 组触发 `capability_gap` 拒收验证）。

### Batch 4 · 远期高阶域与产品级性能定标（**独立后续，不阻塞前 3 批**）
- 逐域解锁 `J17 真实声学`、`J19 双向空间门`、`J20 生命生长与修复`、`局部时率`；实机自由战斗场景测 **1080p 60 FPS（M6 与中端独显）、显存 ≤ 2.5 GB** 与真人玩家法坛首答预期（目标 80–90%）。
