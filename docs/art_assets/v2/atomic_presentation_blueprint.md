# 魔法演出总蓝图 · 玩家说出关系，世界显出变化

> [液体阶段交接](liquid_handoff.md) · [3C 借雨与造雨](flow_precipitation.md) · [实机与同机位对照](../evidence/flow_precipitation/README.md) · [逐件指纹](precipitation_delivery.csv) · [六项基座](flow_resolution.md)。下一步先定义可跟踪的物质子集，再验证局部相变和支撑。自由水幕仍待后续。

**端口读数与水体分开验收。** 固定点、活动点和取水表面可以改变离口的初动量。旧水后续的运动只认同一个世界步的受力和接触。辉线、折光、光屑和局部照明各自消费已交付的流量。关掉全部光学，水量、速度和账本不变。参见[分层对照](../evidence/flow_supply/optics.jpg)。

[气泡与内流](../evidence/flow_resolution/air.mp4) · [石池连续操作](../evidence/flow_resolution/cistern.mp4) · [采样与光学指纹](resolution_delivery.csv) · [v0.5 复拼与执行](../../v0.5/flow_contract.md) · [两批生产单](flow_constraints.md) · [第一批指纹](flow_delivery.csv)

2026-12-13　F10 已串起[连续液体](../evidence/flow_resolution/README.md)、[供给和出口](flow_supply.md)、[分散液体与在途截取](flow_precipitation.md)。从[借雨主片](../evidence/flow_precipitation/rain.mp4)看一次未经剪切的交接。审美待评。

[入口](README.md) · [资产盘点](continuity_audit.md) · [下一步](execution_roadmap.md) · [水冰制作详解](side_view_water_ice_study.md)

## 从来源到表面，再到第一次相变

在途的分散液体有物质账和运动，却没有连续压力表面。S05 消费这种分布，S06 是局部接触改变表示的过程，S07 由接收者给出真实响应。三个编号不定义预制法术。在途份额变成连续份额后，原来的雨滴显示退出，已有液面接手。两端共用同一份授权和受力预算。具体见[雨区交接](flow_precipitation.md)。

接下来先保证份额可跟踪，再让热账决定当地相质量。未冻结的水、已冻结的截面和接收者各要能交还动量。世界先给出局部固相、真实接触和支撑状态，几何和材质消费同一份连续读数。第一轮只验证一侧受冷、撤冷、回融，第二轮加支点和实际负载。[交接工作单](liquid_handoff.md)列有退出条件。

## 从局部受力到可开口的水幕

F10 的空间约束交给共享运动核。每条作用只交付额度内的速度变化。单侧边界先判定允许侧，再沿法向受力。反转允许侧时，入流可以改为绕行。关掉边界时，若还有导向，水仍有可能回来。隔离变量见[白模对照](../evidence/flow_constraints/allowed_side.jpg)。

物质序号和实际质量先于几何。A09 体积、A02/A10 扫掠、A13 贴面深度共同重建同一处表面。B03/C27 复用内部速度和局部图案，D02/D03 只消费已发生的接触，主动施法另用 E03/E06。射线进入的包围网格不承载法术外形。第二批的 A05 须能与这些表示交换份额。人的随行锚点、胶囊扫掠及薄层穿孔还没有交付。

## 先前设计取舍 · 2026-12-12

**先写清撤掉魔法之后的世界。** 渡槽断了，水会从断口落进潭。恢复一段只托水的渠床，原来的高差和闸口来水就能把水送到另一岸。阻水让水位抬高，越过渠沿就会侧溢。撤去支撑，水团保留当时的速度。轮子能否转动取决于有多少水真正碰到它。

[总纲](../../v0.5/world_response_design.md)给出诗性语言的设计目标。[明渠记录](river_study.md)说明世界、流体几何、接触和声音的交接。可运行范围止于液态。[旧圆管](mill_study.md)与[旧水口](belfry_study.md)保留为几何、相变与支点失配的反例。跨介质冷源、结构承载及诗句准入仍待验证。下文覆盖表保留原盘点口径。

### 连续液体的生产边界

**先交付受力后能变化的同一份材料。** 扫掠、体积和厚度场按[交接蓝图](continuous_water.md)分配同一笔质量，独立验收一个表面。A02、A05、A09、A10、A13 描述可检验的能力。不得从编号推出应各自制作成品网格。C17 需要有依据的接触边。C34.a 沿用刚体受控的范围。新增意象先拿[能力交接单](hydric_batch.md)逐项试已有的输入、撤力和反向交接，确有缺口再增加生产项。

**把流体的运动和介质的特性分开。** [FluidMotion](../../../game/world_law/capabilities/fluid_motion.gd)接受材料参数、边界和每份物质的初速度。来流的偏心可以留下角动量。托举力约束活动范围，允许内部不同层各自运动。水的存量由 MaterialFlow 和 WorldLedger 管。水色、折射、卷气和水花只在表现层出现。共用运动模型的先决条件是局部仍能以凝聚流体近似。熔体的冷却结壳、泥石混合物的屈服与固体接触需要额外的物理状态，具体边界见[流体运动模型](continuous_water.md#流体运动模型能复用到哪里)。

### 以变化安排制作，以原子交付

1. **设计师描述一件有前因后果的事。** 写清哪份物质、受什么约束、会经过哪些可见状态、在哪些地方可能失败。先写一个删掉半句仍然成立的变体。明渠关注来去，当前局部试验关注同一批次能否断供、分合、再次离地和归池。最终用途由现场决定。
2. **美术先画一段变化的关键姿态。** 固定游玩尺寸，画亮暗、方向、外沿、停顿和留白。相邻画面要能认出同一块物质。姿态图只用于判断轮廓与制作优先级，禁止切成定时播放的法术帧。
3. **生产按独立资产分工。** A 负责空间占据和宿主，B 负责材质与笔触，C 负责随状态改变形态，D 响应有证据的接触与残留，E 管角色和全场视听。每件可单独加载、复位、关闭。交付仍是原有 Godot 资产、材质与薄适配，沿用第 2 章接口。
4. **世界逐处决定变化。** 施法、寒潮、机关能向同一片水施加不同作用。世界结算后只读呈现，局部进度可以停、反向、被截断或由另一现象接手。原子之间禁止互相唤起。程序里不存「水桥」串场总控。
5. **先审一件，再审接续。** 单件先过白模和参考光。之后才检查玩家是否能看出物质从哪里来、作用中断后还剩什么、哪里真的可以碰。只有一条漂亮的顺播录像不能证明可组合。

### 每次接续都要回答的四个问题

| 问题 | 世界负责给出 | 表现需要继承 | 中断以后 |
|---|---|---|---|
| 还是刚才那件东西吗 | 世界地址、世代、物质批次以及分离和转移回执 | 同一宿主、表面特征、姿态与运动方向 | 释放控制，实体仍按世界法则存在 |
| 水到哪里了 | 存量、流率、实际路径、局部截面、有效区间 | 湿边与随流笔触，空段留白 | 断供后剩余水流继续运动，禁止在空段补冰 |
| 冻住的是哪一层 | 局部液相、冰壳、絮冰、芯部锁定和实际厚度 | 壳沿停住、芯内线条仍流动，冰纹保持物质坐标 | 停冷不自动融化，受热才按实际融量退让 |
| 可以踩吗 | 结构连通、支点、载荷、接触和破裂 | 踏面轮廓与真实接触一致，裂纹响应受力 | 失支要看得出，断面与碎屑只在真实破裂后出现 |

每一行先查已有读数。缺字段时记录世界侧缺口，保留已能证明的较小效果。不得从诗句、播放时长、百分比或美术预设猜一个结算结果。

### 诗性语言与下层的分界

玩家给意象、指代与关系。研究期可以让模型对整句提出几种解释，玩家选择要研究的规律。形如「让冬天只借走河流的外衣」要保留“只到外层”的限制。如果六面 DSL 或运行时无法稳定兑现该限制，就标出未支持的部分，由玩家决定是否接受较窄的解释。禁止擅自改成整条河冻结或自动解决过河目标。

已学构筑仍经 `LearnedClause → ClauseLinker → 全量再准入 → DAGProcessRunner`。调弦和战斗零模型。原子只看到世界读数，模型无权选择贴图、强度、费用或镜头。诗句形式解锁是待试的交互方向，现有词库与语料继续充当可重复的例子。第一轮画面研究不依赖模型服务。

### 什么时候值得新增一件资产

进入未来相变批次时，再拿同一组资产做「仅抬水」「从别处开始冻结」「断供后留下已冻部分」。如果一个差别靠已有输入就能表达，修改采样与美术控制。只有出现不同的物质结构、支撑条件、真实事件或独立审美需求，才补相应原子。固定侧视能压缩笔触、光影和轮廓的观察范围，不能替代世界中缺失的支撑和质量。

首轮只研究水冰。第二次用「顽石归乡」检验现存刚体在换手时能否保持身份。它检查另一种物质能否共用接续规则，避免把流体的几何生长强加给石头。两者都不足以证明全库已可批量生产。

---

## 既有工程契约与能力目录

以下保留 `v2.0 P0a-r2` 的身份、分层、权限、状态机与能力表。原始基线为 `0eab170`。文件实况见 [清单](asset_inventory.csv)，排程以 [施工顺序](execution_roadmap.md) 开篇为准。

## 第 0 章 · 决策总纲、四级覆盖度模型与双轨签字状态机

本蓝图坚守一条底线：**世界规律尽可能少，艺术表达尽可能丰富，组合契约尽可能薄，质量验证尽可能严格**。

### 0.1 「100 项」的真实工程语义：投资单元、独立命名空间与子原子

1. **非永久封闭原子全集**：`registry_v2.csv` 中的 100 项（`A16 / B15 / C36 / D14 / E19`）代表**首版 100 个受控艺术能力投资单元**，而非必须永久锁定不许扩充或死揉在一起的最小封闭原子全集。
2. **四层抽象清晰区分**：
   - **艺术能力族（Capability Family）**：如 `atom.C34 受控实体动态表现族`、`atom.C29 寄托与感知中继族`、`atom.A01 凝铸实体锋刃与破地晶簇母体`；
   - **可独立调用与验收的子原子（Sub-atom）**：如 `atom.A01.a 离手凝铸飞刃与矛体(P1)` vs `atom.A01.b 贴地生根破土刺簇(P1)`、`atom.C34.a-d`、`atom.C29.a-d`，分别制作、分别调用、分别验收，绝不为保持"总表恰好 100 行"混捏四不像；
   - **艺术变奏（Variation）**：轻盈、沉重、急促、厚重等预设走廊；
   - **底层实现资源（Resource）**：`.glb`、离线烘焙图集、空间厚度场网格、受控程序化着色器/几何节点、动捕与手 K 片段、Sonniss 分层声纹。
3. **机读命名空间强制隔离**：为彻底消除旧版时间曲线 `C01–C12`、控制模式 `M01–M20` 与新艺术原子的重名冲突，所有机读台账与运行时引用均采用带前缀规范名：**`atom.A01..E19`（艺术单元与子原子） / `curve.C01..C12`（共享曲线资源） / `mode.M01..M20`（控制模式枚举）**。

### 0.2 四级覆盖证明模型（`L1–L4`，禁止越级宣称完备）

| 覆盖级别 | 严格定义 | 本轮 `P0a-r2` 当前状态 |
|---|---|---|
| **`L1` 名义覆盖** | 每个词元/语料/DAG 均有候选 `atom.*` 编号映射。 | **已建立**（52 词 / 47 题 / 29 DAG） |
| **`L2` 契约覆盖** | 空间域、分型世界状态 I/O、全源去 `cast_lifecycle` 耦合、子原子期别、A/B/C/D 相容性与原始反事实约束逐项通过机检，无类型错位（如严禁对连续流体 `FlowState` 调用刚体原子 `C16/C34`）。 | **已由 `validate_atomic_blueprint_v2.py` 机检建立** |
| **`L3` 因果覆盖** | 在真实 `WorldLaw + DAGProcessRunner + Jolt` 上跑通正例与全部反事实红线（包括 `P0-T01..T10` 与 `G01–G16`）。 | **待 `P0b–P0d` 与 `GS1–GS4` 逐项验证** |
| **`L4` 审美覆盖** | 负责人于 `Atomic Studio` 与实机视角（去色、关 Glow、52.5° 俯视、近景、声画）亲手签字批准。 | **待 `GS1–GS4` 逐组由用户签字** |

### 0.3 双轨五态生命周期（解决 `P1` 泥浆与 `P2` 世界代理的循环依赖）

为了既允许先在工坊中打磨泥浆高粘流变美学（`GS4`），又绝不伪装世界能力已到位，将台账状态拆为艺术签字与世界集成双轨递进：

- **`candidate`**：仅存在于设计台账的候选单位；
- **`art_approved`**：通过 `Gate A + Gate B`（人工审美签字、去色/关 Glow 可读、任意连续时间截断与边界封顶连续性，使用 `[SYNTHETIC SAMPLE]` 亦可达成）；
- **`world_integrated`**：通过 `Gate C + Gate D`（真实 `WorldLaw` 因果回执、`0 mg` 守恒、M6 性能达标；当 `world_dependency` 为 `world_capability_*` 未满足时禁止标此态）；
- **`production_ready`**：同时具备 `art_approved` 与 `world_integrated` 且记录非空 `signoff_ref` 提交哈希，准许进入正式构筑推荐；
- **`deprecated`**：已退役的历史替代项。

| 库 | 总量 | P1 | P2 | P3 | 职责边界 |
|---|---:|---:|---:|---:|---|
| **A · 空间载体与宿主域** | **16** | 8 | 7 | 1 | 空间拓扑与只读几何载体母体（不含越权物理修改权） |
| **B · 感性表现包** | **15** | 5 | 6 | 4 | 质材与场域表面表现参数、断面材质槽、离线/程序流纹与实录声纹 |
| **C · 动态演出原子** | **36** | 14 | 17 | 5 | **艺术研发核心**：源无关只读响应连续状态演进与交接（`U01` 泥浆严格走 `FlowState`） |
| **D · 世界事件与留存** | **14** | 9 | 3 | 2 | 只读消费一次性 `event_id` 接触回执与持久沉积份额 |
| **E · 身体力学与导演** | **19** | 9 | 10 | 0 | 施法者/承受者全身动作与按现象加权的全局相机/主光/混音令牌仲裁 |
| **合计** | **100** | **45** | **43** | **12** | 当前 `baseline` 统一标 `candidate` |

---

## 第 1 章 · 第一性原理：现象存在论、复合相落位与常识连续演化四铁律

### 1.1 先于编号和引擎的七个元问题

任何魔法或自然现象在世界成立后，表现系统只读消费世界状态，回答：
1. **何种存在方式？**（离散固体 `SolidState` / 受控刚体 `RigidCustodyState` / 关节器物 `ArticulatedCustodyState` / 连续流体 `FlowState` / 开放或环形前沿 `FrontState` / 光学与感知场 `OpticalPerceptualState` / 热焰 `ThermalFlameState` / 关系与账户 `RelationState / StoredAccountState` / 电导网络 `ConductionState` / 条件门径 `PortalState`）
2. **占据何种空间域？**（11 类规范域 `D_*` 之一）
3. **如何成立？**（注意：**物质转化、输运聚体与增量创生全部由 `WorldLaw` 提交质量/厚度/质心/碰撞包络的权威事务**，`atom.C01/C20` 仅作只读展示）
4. **维持期内部如何运动？**（区分悬浮 `C34.a`、惯性滞后跟随 `C34.b`、旋涡螺距 `C04.b`、受载挠曲 `C24`）
5. **受阻或半途打断如何响应？**（已成立部分按世界权威保留，仅失效段退场）
6. **支撑解除后如何结束？**（脱控归 Jolt `C09`、流体破面/坍塌 `C07/C08`、局部涡散 `C06`、丝灭石留 `C30`）
7. **事后世界留下什么？**（真实碎块、全池或贴岸冰桥、厚泥滩、湿膜、焦痕、失灵宿主）

### 1.2 复合相在 `lexicon_v1` 中的严格本体论落位

- **泥浆（`B04 / C03 / C08 / D04 / D05`）**：在 `lexicon_v1` 中归属于**「流水（`water`）+ 尘土（`earth`）」复合高粘屈服相或环境泥沼宿主**。严格守住类型边界：**泥浆属于连续 `FlowState`**，即使在 `U01` 从地上泥滩重聚抛掷，也必须经由 `atom.C03` 从 `D05` 泥滩吸收质量拱起为连续浆体团核 `atom.A09` 并交 `atom.C08` 坍塌砸地，**严禁调用刚体专用原子 `atom.C16 / atom.C34`**。
- **熔岩（`B12 / C22 / C23`）**：对应**「岩石 + 高温压缩/灼热」**多相壳芯体（`P3`）。

### 1.3 常识连续演化、物质量守恒封顶与全源复用四铁律

为彻底杜绝“规定死百分比舞台道具、用静态块开关冒充生长、厚度无上限增长、演出绑死手动施法、把空中飞刃和地面冰刺捏成四不像”等设计失真，全部 `A/B/C/D/E` 原子必须无例外服从以下四条死规矩：

1. **触发源彻底无关（全系统复用铁律）**：
   - `A / B / C / D` 及环境导演原子 **`E09–E15, E17–E19` 绝对禁止在 `required_readouts` 中要求 `cast_lifecycle`**（仅 `E01–E08, E16` 施法者个人动作允许要求）。
   - 玩家主动引导、怪物/BOSS **被动冻结或灼热光环**、地形冷泉/水闸/篝火、离身寄托刻印、**反常严寒/暴雨/酷热气候**，一律只向目标世界空间提交标准的热通量 $\Delta Q$ 或物质通量 $\Delta m$ 账单，下游由同一套演出原子与物理代理统一兑现，零特判、零重复开发。
2. **严分「物质转化」「输运汇聚」与「显式创生」（存量封顶铁律）**：
   - **原位物质转化（`in_situ_transform`）**：不增减一毫克总质量，仅按潜热/配比转换相态（`Δm_ice ≤ m_liquid`，`h_ice = m_ice / (ρ_ice · A)`）。**本地存量一旦耗尽，厚度与范围立刻严格封顶停长**：干石板（`m_water = 0`）仅出零体积白霜；`2 mm` 湿石膜冻透即停成滑冰皮；`3 cm` 浅水洼冻底亦不能走重甲；暴雨漫过净青石板（`m_earth = 0`）不生泥；木料可燃物 `m_fuel` 烧光成灰即便身处永久灼热光环也必熄灭；石缝积水吸干则古藤停长。
   - **物质输运汇聚（`advected_gather`）**：沿连通域抽调已有物料拔高或堆厚（如 `J08` 借渠水立冰、`U01` 从 `D05` 抽泥成团、`U08` 抽浅滩活水起冰脊），总增量严格等毫克扣减周围源头水位或泥滩厚度，抽干即停。
   - **显式高价创生（`arcane_creation`）**：在无水干地手前凝铸飞矛或召水团，必须由准入层单独高价付费创生质量份额 `m_created`，停止付费则一毫克都不再长。
3. **连续场驱动视觉与物理同源（反百分比阶段硬编码铁律）**：
   - 彻底废除一切固定百分比阶段门槛（如 `onset = 0.01 / 0.16 / 0.34`）与静态块 `.visible` 显隐冒充生长/融解。`solid_section_visibility` 严格收归 `atom.C10` 断裂瞬间使用。
   - 空间前沿随通道/容器实有介质连续蔓延直至遇干岸阻挡或封满全池；同时**局部质量厚度 `h(x,z)` / 有效未炭化截面 / 泥厚 `h_mud` 同时决定视觉与物理**：如水渠冷源处厚冰由暗青透底逐渐变为浑厚冷青白棱脊、且直接用局部 `h_ice` 计算折断载荷 `F_fail`，实现薄冰一踩即碎（`C10+D08`）、厚冰稳承重甲。
   - **流体表面波纹三源因果律（严禁 `TIME * const` 假水波滚动）**：所有液面（`A13/A02/A05/A09 + B03/B04`）均禁止恒定速度写死滚动法线。表面波纹与波浪只能来自三类真实世界因果：① **宏观流速（`FlowState`）**——静风、零流、无扰动之水必须平如明镜（`wave_amp = 0`）；② **风场切变（`E13` 局部风矢量）**——相位经运行期步进积分推进（绝不直接乘 `TIME` 导致调风跳帧），波脊方向垂直风向、振幅随风速连续起伏并受石岸迎风遮蔽，而高粘塑性泥浆（`B04/D05`）受内聚阻尼免疫微风细纹；③ **大规模运动与物理冲击（`2D 浅水波动场 η(x,z,t)`）**——波速依真实水深 $c = \sqrt{g h_{\text{water}}}$（干地与 2mm 湿膜 `c = 0`），响应角色涉水尾迹、重甲坠水/踏穿薄冰、`C10` 碎冰溅落浮沉、`A01.b` 抽水吸谷以及低空高速飞矛/气压锋（`A01.a / A03`）掠水首波，波浪遇石壁真实反射并遇冻结实冰边界（`h_ice > 0`）阻断衰减。
4. **物理支撑与用途锚点分明（消灭悬空四不像铁律）**：
   - `atom.A01.a`（**离手凝铸飞刃/冰矛**）：杖前受控悬浮、由芯连续凝实以供高速投射（仅未射出被打断才经 `C09` 坠地）；
   - `atom.A01.b`（**贴地生根破土冰脊/刺簇**）：根部焊死地面/冰面、沿地面轨迹连续斜刺拔高顶退敌人并稳驻原地作实体掩体（撤法不悬空掉落）；
   - `A15 + A03`（**附武挥扫寒气锋浪**）：高速空气/霜浪传播前沿，掠地留霜、掠水结薄冰。三者用途、锚点、退场完全分立。

### 1.3.5 本构正交律：空间约束 × 四大物质本构族 × 共享世界借力（彻底废除「死网格换皮」）

> **核心判断**：把正交误解成“拿一张死网格换贴图（`死网格 × 贴图`）”必然做出廉价塑料感（如旧 `F08` 双层塑料浴帘）；反之按 15 种介质名各写一套形态则会退化回规定特效套餐。**真正能兼顾高自由度与高质感渲染的正交切面，是「抽象空间/力学约束 × 四大物质本构族 × 共享世界扰动」**。

以同一道**「前方弧形屏障」约束（`D_SURFACE_CURTAIN`）**为例，约束本身不是任何具体 3D 网格，而是地面弧线、法向、净空与局部受压点；下游由**四大物理本构族**分别按物质真实脾气兑现，同族内部再以连续介质包 `B01–B15` 自由组合：

| 物质本构族 | 对应物态与载体族 | 同族物理脾气与渲染准则 | 正交自由度来源（绝非死网格换皮） |
|---|---|---|---|
| **① 刚性固体族** | `SolidState` · `A01 / A04 / A08 / A15` | 真实挤出体量、粗倒角硬棱、可承载与踩踏、受压开裂、仅在 `C10` 瞬间真切块。 | 共用固体挤出/咬合/断裂机构，正交注入 `B01` 冰晶透光、`B02` 岩石解理、`B10` 活木抽枝、`B11` 金铁冷辉。 |
| **② 凝聚流体族** | `FlowState` · `A02 / A05 / A09(液核) / A10 / A13` | 有真实截面厚度与体积守恒、表面流动波纹遵从三源因果律、撤去驱动即重力坍塌散落 `C07/C08`。 | 按粘稠度连续分化：低粘清透高飞沫（`B03` 清水）↔ 高粘圆钝慢蠕（`B04` 泥浆）↔ 凝壳炽芯（`B12` 熔岩）。 |
| **③ 无形场与大气前沿族** | `FrontState / OpticalPerceptualState` · `A03 / A06 / A07 / A12 / A16` | **严禁实色灰布与磨砂塑料壳**；载体网格必须**彻底去介质化**（单层流形洁净曲面，零织物刺绣/破边假定），靠深度保护背景折射、迎风锐利掠射锋线与受压应力纹现形。 | 借共享世界显形——沿地面弧线吹开尘雾（`D01/D03`）、掠水起浪（`A13`）、压弯衣摆（`E13`），再按 `B06` 气压、`B07` 折光幽暗、`B08` 清澈护持正交配色与扰动。 |
| **④ 浮力热羽与脉冲能量族** | `ThermalFlameState / ConductionState` · `A09(燃焰) / A11 / A12` | **严禁涂成实心橙色球或白纸片**；依浮力翻卷升腾、体积深度消融或显式拓扑边传递脉冲，并靠真实动态火光/电光照明周围砖石现形。 | 由火通量、燃料存量、通道拓扑边与 `B05` 火、`B09` 雾、`B13` 雷、`B14` 契约纹正交驱动。 |

---

### 1.4 跨尺度四维连续调制与反假奇观规制（`GS1–GS4` 冻结合同）

为落实“微术冷冽克制、巨术宏大奇观，同时严禁针对大招写死假特效播片”的原则，水/冰/霜/雪原子统一接入 [gs1_gs4_modulation_and_spectacle_contract.md](gs1_gs4_modulation_and_spectacle_contract.md) 定义的确定性四维调制契约：
1. **无法术名、无阶位分支**：`SpellReadoutBus` 仅从世界实测质量、潜热通量、碰撞冲量与气孔率计算归一化坐标 `(sigma_mass, sigma_flux, sigma_impulse, porosity_air)`；
2. **原子内生三维演进**：`A01/A04/A08` 随 `sigma_mass` 在物理学凸包 `<= 0.05` 容差内连续解锁一至三级晶肋谐波与世界尺度倒角；`D06/D09/A13` 随 `(sigma_flux, sigma_impulse)` 越过物理膝点自发释放过冷沉雾、支承面辐射霜纹与钻石星尘爆闪；`E09–E15` 通过全局导演令牌缩放光影与抬镜；
3. **二维相态与借水锁相**：`B01` 以 `(h_ice, porosity_air)` 连续覆盖致密玄冰、针状雾凇与高孔隙暴雪（暴雪落点经 `C08` 沉积 `h_snow` 阻滞步态）；借水构筑必须经 `A10 → A05/A09 → C20` 塑水锁相再交接固体母体；
4. **反假奇观红线**：单段巨术陨核撞地严禁凭空演出假破地冰花，唯二段显式因果 DAG `⇒ A01.b + C01` 或真实遇水触发 `C20` 时方可执行实体绽放。

---

## 第 2 章 · 运行时工程架构（四重身份、全链路并发与连续权威契约）

### 2.1 四重生命周期身份与 8 模块并发隔离（修正先前仅改 `SpellStage` 的遗漏）

在 `a6cd63a` 基线中，单法术串行假设散落在 `admitted_spell_session.gd`、`dsl_spell_adapter.gd`、`spell_readout_bus.gd`、`spell_stage.gd`、`spell_readout_presenter.gd`、`form_carrier_pool.gd`、`lifecycle_effect_pool.gd` 与全局环境灯光/声场中。**`P0b` 必须一次纵向打通四重完全正交的身份协议**：

| 身份类型 | 生命周期归属 | 销毁/终结条件 | 绝对禁止跨界干涉 |
|---|---|---|---|
| **1. 施法会话身份 `cast_id`** | 单次主动输入动作生命周期（`AdmittedSpellSession` + 活跃 `DAGProcessRunner` 槽）；被动光环/气候/地形不生成此身份 | 施法动作结束、松手或被打断 | `cast_id` 结束**绝不**消灭尚未退散的现象、更不能删除世界实体；无 `cast_id` 的光环/气候现象照常驱动表现原子。 |
| **2. 现象身份 `phenomenon_id + generation`** | 一次世界现象过程（冰脊拔高、光环持续冻结、独立护盾槽） | 现象自然消散或全部转为持久世界对象并交接完成 | 允许同一 DAG 同帧施放两次（同 `process_id` 不同 `phenomenon_id` 互不串线，`P0-T01`）。 |
| **3. 世界实体身份 `world_id + generation`** | 脱离 `cast` 持久存在于 `WorldLedger` 的实体与空间介质单元（水渠、冰桥、碎冰块、厚泥滩、寄托石柱） | 物理销毁或融解耗尽（`WorldLedger` 唯一权威） | 施法结束后由**世界实体表现绑定器（World Entity Presentation Binder）**继续响应后续受撞（`C10`）、再抓取（`C16`）或融解（`C21`），不依赖施法会话（`P0-T03`）。 |
| **4. 视觉租约身份 `lease_id + lease_generation`** | `FormCarrierPool`、`LifecycleEffectPool` 与 `AudioPool` 借出的渲染/音频槽位 | 视觉尾迹 `visual_settled` 后归还并递增 `lease_generation` | 旧租约延迟到达的事件若 `lease_generation` 不匹配必须被安全丢弃，严禁污染复用的新槽位（`P0-T04`）。 |

- **全局导演令牌仲裁（`E09–E15`）**：`StyleLightRig`、`StyleCameraRig` 与 `S14` 音频总线维护以 `phenomenon_id` 为键的令牌表（加权融合或最高优先级胜出），施法 A 退场仅归还 A 自己的令牌，**绝不重置或关闭仍在进行中的施法 B 或气候现象的主光、低通压场与镜头倾斜（`P0-T02`）**。

### 2.2 世界规律权威：水域空间冰厚场与连续固体质量包络成立契约（`GS1-WL`）

> **核心禁令**：严禁让表现层（`atom.C01 / C20`）根据百分比阈值私自开关节点、伪造假厚度或直接篡改 Jolt 碰撞！

在既有 `water_pool_proxy.gd:L128-137` 中，水渠结冰把整池视为单一标量从渠底放大矩形盒；`rigid_proxy.gd` 则一次性按全量注册质量与质心。**`GS1-WL` 确立双权威物理契约**：
1. **水域空间冰厚场（`WaterPoolProxy` 空间格网升级）**：
   - 将有限水域离散为世界空间网格场，每个单元独立持有 `water_mass_mg(x,z)` 与 `ice_mass_mg(x,z)`（`Δm_ice ≤ m_water` 硬封顶）；
   - 无论热通量来自法术、寒霜光环还是寒潮气候，冰晶相界沿实有液水单元连续向外推进（遇干岸自然止步，持续抽热则封满全池），冰厚 `h_ice(x,z) = m_ice / (ρ_ice · A_cell)` 自水线顶面向下增厚；
   - 局部承重折断阈值 `F_fail(x,z)` 直接随 `h_ice(x,z)` 连续计算，角色/重甲踩踏超越局部极限时在 `WorldLaw` 当场切穿触发 `C10 + D08` 落水。
2. **连续固体包络成立与断裂后拆片（`RigidProxy` + `WorldLedger` 升级）**：
   - 每个物理帧由 `WorldLaw` 核实可用扣源水/料（输运扣减）或已付创生份额（显式创生）及前方净空（如 `J08` 上方石板），连续提交当前已成立总质量 `mg`、连续包络外形、实测 `center_of_mass`、转动惯量与连续碰撞凸包；
   - 表现层 `atom.C01` 只读渲染该连续包络与晶棱拔高；**仅在发生超限撞击或主动 `detach`（`T05`）的真实断裂瞬间，才由 `WorldLaw` 按当前实有质量包络与冲量调用 `ShardPartitioner` 切分出真实子碎块 `world_id` 交由 `atom.C10` 接管**。

### 2.3 分型世界状态与六项扩展读数

保持 `SpellReadoutBus` 递归 `make_read_only()` 值树与整数 `mg` / 世界 `tick` 时钟。除既有 12 项读数与 P0a 扩展外，统一通过无 `cast_id` 强绑定的 `phenomenon_id / world_id` 通道发布 `solid_establishment`（连续包络参数、已核准质量 `mass_mg`、扣源/创生来源标识 `provenance_mode`）、`flow_transfer`、`surface_deposit`（局部物理厚度场 `thickness_m` 与存量余量）、`joint_seam_state`、`relation_custody`、`perceptual_channel`、`gate_aperture` 与 `phase_fraction`（含各单元局部 `h_ice`）。
- 仅 `E01–E08, E16` 施法者个人动作可将 `cast_lifecycle` 列为 `required_readouts`；其余 91 项原子严禁在 `required_readouts` 中要求 `cast_lifecycle`；
- 写权限通道严格隔离：`solid_section_visibility` 仅限 `atom.C10` 真实断裂接管使用，生长/冻结/融解统一写连续包络与厚度场通道。

### 2.4 五接口状态接续与退场纪律

所有 `C` 原子遵循 **`bind / sample / capture_visual / transition / settle`** 五接口协议，彻底删除 `FormCarrierPool.retire()` 的 `0.46s` 统一缩放与 `DslSpellAdapter._tint_impact_carriers()`。GPU 粒子严格停发保尾；非光学几何载体只有走完 `C` 原子自己的退出语义且尾迹耗尽才递增 `lease_generation` 归还。

---

## 第 3 章 · 五库 100 个艺术能力投资单元完整规范目录

> 注：下表与 [registry_v2.csv](registry_v2.csv) 1:1 严格全列机检同步；`atom.A01`、`atom.C04`、`atom.C29`、`atom.C34`、`atom.C35` 等带子原子的能力族在表中显式列出独立验收子项。

### 3.1 Library `A` · 空间载体与宿主域母体（16 项）

| ID（规范名） | 期别 / 批次 | 名称（含子原子） | 空间域 | 输入状态 → 产出视觉 | 读数（必选 / 可选 / 条件） | 写权限通道 | 相容包/载体 | 质量导向实现工艺与权威边界 | 单件验收与反事实红线 |
|---|---|---|---|---|---|---|---|---|---|
| `A01` (`atom.A01`) | `P1` / `GS1_ice` | **凝铸实体锋刃与破地晶簇母体**<br>子原子：`atom.A01.a:离手凝铸飞刃与矛体(P1);atom.A01.b:贴地生根破土刺簇(P1)` | `D_PATH_ARC;D_SOLID_CHUNKS` | `SolidState;RigidCustodyState` → `SolidCarrierGeometry` | 必:`realized_extent;solid_establishment`<br>选:`body_custody`<br>条:`structural_detach` | `carrier_geometry;continuous_accretion_envelope;fracture_seam_mask` | `B01;B02;B10;B11` | 按物理支撑与用途严格拆分为两类独立母体，严禁捏成悬空静态拼图弧：① atom.A01.a 离手凝铸飞刃与矛体——锚定杖前/空中受控悬浮点，由芯向外连续凝实增厚成流线飞矛/飞刃以供高速投射破敌（仅蓄力半途被打断未射出时才经 C09 失控坠地）；② atom.A01.b 贴地生根破土刺簇——根部焊死地面/冰面，沿地面轨迹由霜缝连续破土斜刺拔高顶撞敌人并留驻原地作实体冰障（结束后绝不悬空掉落）；近战附武甩出的高速寒气锋浪归 A15+A03。双材质槽（外表+断面），离散碎块仅在 C10 真断裂时按局部截面与冲量切分生成。 | 三机位轮廓厚实分明；任意连续时刻打断仅存当前已核准质量包络与精确质心；A01.a 蓄力未射断蓝才坠地，已射出按 Jolt 碰撞；A01.b 根部咬地稳立作掩体；绝不用分块显隐冒充生长 |
| `A02` (`atom.A02`) | `P1` / `GS4_water_mud` | **有厚度的连续流体弧面** | `D_PATH_ARC` | `FlowState` → `FluidRibbonGeometry` | 必:`realized_extent;flow_transfer`<br>选:`cast_lifecycle`<br>条:`surface_deposit` | `carrier_geometry;fluid_section_profile;flow_uv_phase` | `B03;B04;B12` | 有厚度双侧变形流面母体（水呈薄收尖、泥呈厚圆钝两档截面），主体位移与表面流纹相分离。流体无静剪切刚度，仅在受驱挥扫/抛射行进途中维持有厚度连续流弧（截面厚度严格正比于 flow_transfer 实时流量），推进力结束或断供即刻转入 C07/C08 拉伸破散坠流，严禁悬停半空当静态弯刀 | 关 Glow 与去色可读液体截面厚度；水拉丝与泥钝边明显区分；停供或失速即破散坠落，不跨空悬停成硬弯刀 |
| `A03` (`atom.A03`) | `P1` / `GS2_pressure` | **开放传播前沿** | `D_PATH_ARC` | `FrontState` → `OpenFrontGeometry` | 必:`realized_extent`<br>选:`cast_lifecycle`<br>条:`contact_settlement` | `carrier_geometry;segment_alive_mask;wavefront_distortion` | `B06;B01;B07;B08` | 按「无形场/大气前沿本构」重构开放前沿（替代旧 F03_arc_blade 乳白塑料弯月感），保留分段地址 front_segments；严禁实色灰白厚片填充，以深度安全屏幕折射畸变、迎风受压锐利掠射锋线与贴地卷尘/掠水扰动现形；彻底剥离写死的银青色（jade）与全局缩放退场 | 撞柱仅被挡分段断开涡散，开放段继续传播；无固体厚度假象 |
| `A04` (`atom.A04`) | `P1` / `P1_curtain_load` | **闭合固体板/桥/盾块母体** | `D_SURFACE_CURTAIN;D_SOLID_CHUNKS` | `SolidState;SeamBindingState;RigidCustodyState` → `SolidCarrierGeometry` | 必:`realized_extent;support_pressure`<br>选:`solid_establishment`<br>条:`structural_detach;joint_seam_state` | `carrier_geometry;continuous_extrusion_envelope;load_stress_tint` | `B01;B02;B10;B11;B15` | 闭合粗倒角板块/立柱/桥板/拼合盾块套件（外表面+粗糙断面双槽）；竖向冰柱/冰墙（J08）自水面连续向上挤压拔高增粗（同步扣减连通水源 mg，遇上方石板净空或水尽即停）；石桥/拼盾（J09/T02/T06）由真实到场石块赴位咬合，严禁按百分比分块闪烁显隐。增量质量、质心与碰撞体均由 WorldLaw 同步提交 | 真实挡物与承重行人；向上生长遇顶板或水坑抽干即停（J08）；局部破开只露真实缺口（C10+D08） |
| `A05` (`atom.A05`) | `P1` / `P1_curtain_load` | **连续流体幕/分水壁** | `D_SURFACE_CURTAIN` | `FlowState;PhaseState` → `FluidCurtainGeometry` | 必:`realized_extent;flow_transfer`<br>选:`phase_fraction`<br>条:`surface_deposit` | `carrier_geometry;curtain_thickness_map;flow_uv_phase` | `B03;B04` | 固定拓扑双面有厚度流体幕，顶/底边与局部网格高度严格按真实水量采样，支持鼓胀、下垂及左右分水立壁（J10） | 水幕拉长透光、泥幕厚重成团；撤去支撑后体积守恒倒灌或坍落，不凭空蒸发 |
| `A06` (`atom.A06`) | `P1` / `P1_curtain_load` | **开放薄层幕/护盾片** | `D_SURFACE_CURTAIN` | `OpticalPerceptualState;SolidState;StoredAccountState` → `VeilCarrierGeometry` | 必:`realized_extent`<br>选:`support_pressure;stored_release`<br>条:`cast_lifecycle` | `carrier_geometry;puncture_hole_mask;deflection_weight` | `B07;B08;B06` | 彻底废除旧 F08_open_veil 双层缝合布袋、常态三片直缝与丝绸刺绣假定，按「无形场/大气本构」重构为彻底去介质化的单层流形洁净薄曲面（零双层自叠脏斑、零实色灰布底）；局部孔洞掩码与受载挠曲分离，支持多槽独立实例化（J02/T01），外观差异全部交由 B06/B07/B08 折光、幽暗压光与克制护持应力包正交注入 | 单面护盾崩碎不影响邻槽余力（J02）；纯遮光幕受撞不冒承载裂纹；静态零直缝零灰布叠层黑斑，无形气压/折光态无塑料片感 |
| `A07` (`atom.A07`) | `P2` / `P2A_optics_fire` | **闭合环形前沿** | `D_CLOSED_RING` | `FrontState;OpticalPerceptualState` → `ClosedRingGeometry` | 必:`realized_extent`<br>选:`perceptual_channel`<br>条:`contact_settlement` | `carrier_geometry;angular_alive_mask;wavefront_distortion` | `B06;B07;B08;B14` | 按「无形场/大气前沿本构」重构周期角坐标闭合环（替代旧 F04_wave 磨砂白圈塑料感，0/2π 无缝 wrap），严禁实色圆环贴片，以径向空气折光波脊、迎风掠射压缩锋与分段遮挡缺口表现气压波与声学/地脉感应波纹（J17/T13） | 接缝连续无撕裂；受墙柱阻挡处精确留缺口，严禁拿开放弧硬拉闭环 |
| `A08` (`atom.A08`) | `P2` / `P2C_core_relation_director` | **闭合固体核/聚合块体** | `D_VOLUME_CORE;D_SOLID_CHUNKS` | `CompressionState;SolidState;RigidCustodyState` → `SolidCoreGeometry` | 必:`compression_phase`<br>选:`body_custody`<br>条:`structural_detach` | `carrier_geometry;compaction_shell_morph;fracture_seam_mask` | `B02;B01;B11;B12` | 离线雕刻多面体或高质量程序折面岩核/压缩核（含多档体量剪影与可剥离外层凸包块），消除低廉光滑球感 | 暗部有明确切面体积；凝核体量严格对应实际到场石料质量（A07） |
| `A09` (`atom.A09`) | `P2` / `P2A_optics_fire` | **连续流体/浆体团核** | `D_VOLUME_CORE` | `FlowState;CompressionState;ThermalFlameState` → `FluidBolusGeometry` | 必:`realized_extent`<br>选:`flow_transfer;compression_phase`<br>条:`contact_settlement` | `carrier_geometry;bolus_surface_morph;flow_uv_phase` | `B03;B04;B05;B12` | 凝聚流体（B03 清水/B04 泥浆/B12 熔岩）采用有厚度封闭变形液核（按粘稠度区分透亮拉丝与钝厚翻涌）；承载浮力热焰（B05 火团 J04）时严禁把火涂成实心橙色水球，须以团核包络驱动多舌浮力燃焰、局部热折光壳与真实动态火光 | 水团、泥团、火团去色后剪影与表面节奏可辨；无凭空缩放消失 |
| `A10` (`atom.A10`) | `P2` / `P2B_flow_join` | **路径流带与旋柱母体** | `D_PATH_ARC;D_VOLUME_CORE` | `FlowState;FrontState` → `PathColumnGeometry` | 必:`realized_extent`<br>选:`flow_transfer`<br>条:`cast_lifecycle` | `carrier_geometry;spline_section_mask;vortex_helix_phase` | `B03;B04;B06;B05` | 预分配有限样条扫掠截面（Rotation-Minimizing Frame 防翻转）+ 竖向旋涡风柱桶体母体（J07），支持岔口双支路独立显隐（T12） | 急弯无截面翻转；风柱正/逆旋与升力开关可读（J07）；岔口改道不隔空拽回前锋水流（T12） |
| `A11` (`atom.A11`) | `P2` / `P2B_flow_join` | **分支网络与韧网载体** | `D_BRANCH_GRAPH` | `ConductionState;SeamBindingState;RelationState` → `BranchGraphGeometry` | 必:`realized_extent`<br>选:`relation_custody;conduction_pulse;joint_seam_state;flow_transfer`<br>条:`contact_settlement` | `carrier_geometry;edge_alive_mask;pulse_phase_buffer` | `B15;B13;B10;B14` | 按显式 (node_id, edge_id) 驱动的分段管束/丝线/枝条程序化实例池与锚点扣件，每条边支持独立连续半径/粗细梯度（老藤粗木质化、新梢细嫩，承重主丝紧绷加粗），通用于墙柱黏网（J11）、铜槽电弧（J06/T09）、顺墙古藤（J20）与中继脉络（J18） | 烧断两根主丝或砸断铜条后仅对应 edge_id 断开，其余支路保持原锚点，绝不画不存在的跨空连线 |
| `A12` (`atom.A12`) | `P2` / `P2A_optics_fire` | **有限空间包络与场域透镜** | `D_VOLUME_CORE` | `OpticalPerceptualState;CompressionState;ThermalFlameState` → `EnvelopeFieldGeometry` | 必:`realized_extent`<br>选:`compression_phase;perceptual_channel`<br>条:`cast_lifecycle` | `carrier_geometry;envelope_density;refraction_strength` | `B07;B09;B05;B14` | 深度安全（Depth-fade + 背面体积采样）的球/柱/穹包络代理，不注册物理碰撞，源无关通用承载主动施法界域、角色/怪物被动光环（寒霜/灼热/沉默光环）、地形瘴雾与区域反常气候包络，服务幽暗黑月本影（J05）、沉默界域（J15）、浓雾区（T13）、引力透镜与寂静罩（J17） | 相机穿入包络边界无硬切闪烁；内外双层梯度清晰（A08）；非实体包络绝不挡刚体 |
| `A13` (`atom.A13`) | `P1` / `GS1_ice` | **贴地接收面与水渠表层 Patch** | `D_TERRAIN_PATCH` | `PhaseState;FlowState` → `TerrainPatchGeometry` | 必:`realized_extent`<br>选:`phase_fraction;surface_deposit;flow_transfer`<br>条:`contact_settlement` | `carrier_geometry;patch_thickness_mask;decal_opacity` | `B01;B03;B04;B10` | 二维空间厚度场（h_water / h_ice / h_mud / h_film）与浅水波动场 η(x,z,t) 接收面：① 水域表层锚定真实水线，承载连续枝晶相界蔓延、局部冰厚 h_ice(x,z) 向下凝结、顶面晶脊隆起与局部承重碰撞（受 m_water(x,z) 存量硬封顶，彻底废除水底浮起方块与孤立静态冰板），未冻结液面联动 B03+E13 传导实时浅水波动与风驱波纹（遇石岸反射、遇实冰边缘受阻）；② 陆地表面严格区分 <2mm 零结构厚度微白霜/湿膜/焦痕深度投影贴花与有真实体积位移的厚泥潭（D05，受现场松散土量与水量配比封顶） | 跨台阶贴合不穿帮；水渠结冰自液面向下凝结直至冻满连通水面或水尽封顶，绝非水底方块或孤立星形片；湿膜与厚泥在剪影厚度上不可混同；无风无扰动时液面平整如镜 |
| `A14` (`atom.A14`) | `P2` / `P2C_core_relation_director` | **地面与立面仪式刻纹载体** | `D_TERRAIN_PATCH;D_HOST_RIGID_EDGE` | `RelationState;StoredAccountState` → `SigilCarrierGeometry` | 必:`realized_extent`<br>选:`relation_custody;stored_release;cast_lifecycle`<br>条:`contact_settlement` | `carrier_geometry;sigil_draw_progress;reserve_fill_ratio` | `B14;B08;B07` | 返修 F16_sigil 几何刻线与接收面裁切投影，支持铺于地面（A03/A09 界域线、T18 局部时序钟盘）及贴合石柱/封存瓮立面（J14/T10 水位刻线、T08 水火双槽） | 庄严金石刻线，严禁廉价霓虹魔法阵；预警边界与实际生效界域用不同线型；石柱崩毁时刻纹随宿主同步消亡（J14） |
| `A15` (`atom.A15`) | `P1` / `GS3_rock_actor` | **现存刚体/器物宿主包覆与锚珠载体** | `D_HOST_RIGID_EDGE` | `RigidCustodyState;ArticulatedCustodyState;RelationState;SolidState` → `HostOverlayAnchorGeometry` | 必:`realized_extent`<br>选:`body_custody;relation_custody;structural_detach;phase_fraction`<br>条:`contact_settlement` | `host_edge_overlay;knot_anchor_transform;custody_tether_sheen` | `B02;B01;B10;B11;B14;B15` | ① 针对真实 WorldRecord 石块、铁环、木偶、石台、武器的非破坏性局部包围盒/棱边采样插槽（绝不替换原物网格与碰撞体，供近身刃锋凝霜 J03、受控牵引丝与接缝挂接）；② 独立金石质 Knot 锚珠实体网格（升级 H07_anchor） | 保留原石/铁环/木偶真实轮廓与物理碰撞（J12 铁环卡门槛不穿墙）；锚珠销毁时跟随关系立即解除（A04） |
| `A16` (`atom.A16`) | `P3` / `P3_multiphase_net_gate` | **双端门框与净空截面载体** | `D_PORTAL_FRAME` | `PortalState` → `PortalFrameGeometry` | 必:`gate_aperture`<br>选:`perceptual_channel`<br>条:`flow_transfer` | `carrier_geometry;aperture_clearance_mask;filter_barrier_grid` | `B07;B14;B03` | 成对立式石刻门框边界网格 + 门内净空审验膜面（区分「对岸净空可通行」、「出口被巨石堵死锁定 J19」与「选择性液态放行/刚体阻拦膜 T17」） | 不做廉价科幻虫洞漩涡；对岸堵死时门膜呈现明确阻断栅纹且拒绝跨越；瓦壶被挡而倾倒散水穿膜可读（T17） |

### 3.2 Library `B` · 感性表现包（15 项）

| ID（规范名） | 期别 / 批次 | 名称（含子原子） | 空间域 | 输入状态 → 产出视觉 | 读数（必选 / 可选 / 条件） | 写权限通道 | 相容包/载体 | 质量导向实现工艺与权威边界 | 单件验收与反事实红线 |
|---|---|---|---|---|---|---|---|---|---|
| `B01` (`atom.B01`) | `P1` / `GS1_ice` | **寒冰与霜结表现包** | `D_SOLID_CHUNKS;D_PATH_ARC;D_SURFACE_CURTAIN;D_TERRAIN_PATCH;D_HOST_RIGID_EDGE` | `PhaseState;SolidState` → `AppearanceMaterialBindings` | 必:`phase_fraction`<br>选:`structural_detach`<br>条:`contact_settlement` | `surface_shader_params;fracture_section_material;audio_timbre_pack` | `A01;A03;A04;A13;A15` | 厚涂冷青白（#d2fafd / #59aab5）由二维连续坐标 (h_ice, porosity_air) 联合调制的玄冰/雾凇/暴雪物理同源表现包：① porosity_air<=0.20 为致密玄冰（干地表皮微霜零抬升→<3cm半透暗青脆冰→≥8–15cm深青透射核、内裂隙散射与#d2fafd锐利倒角锋线）；② 0.20..0.60 连续过渡为针状半哑光雾凇硬霜壳；③ 0.60..0.90 连续转为高孔隙粉白絮状暴雪/积雪（体积依低密度守恒扩张、无琉璃高光，配踏雪与雪崩闷响）；同步携带 60° 六方晶体斜劈断面材质及随 sigma_mass 连续解锁的一至三级谐波棱冠，详见 gs1_gs4_modulation_and_spectacle_contract.md | 去色与关 Glow 下凭暗青深核与锐棱读出玄冰承重，凭粉白絮状团聚轮廓一眼区分暴雪态；连续拖动 (sigma_mass, porosity_air) 滑杆绝无突变跳换，严禁做成均匀蓝雾塑料板或方块 |
| `B02` (`atom.B02`) | `P1` / `GS3_rock_actor` | **岩石与砂砾表现包** | `D_SOLID_CHUNKS;D_HOST_RIGID_EDGE;D_VOLUME_CORE;D_SURFACE_CURTAIN` | `RigidCustodyState;SolidState;CompressionState` → `AppearanceMaterialBindings` | 必:`body_custody`<br>选:`structural_detach;compression_phase`<br>条:`contact_settlement` | `surface_shader_params;fracture_section_material;audio_timbre_pack` | `A15;A01;A04;A08` | 对齐中庭色板（#1e2d30–#94b4bd）的手绘厚涂/程序岩纹石皮、粗糙颗粒新劈断面（cleaved_stone）、磨损骨白棱边与沉重石材闷响/摩擦声纹（涵盖 rock 岩石 与 earth 尘土） | 灰度下与 B01 寒冰瞬间可辨，沉实哑光无塑料高光；新劈断面与风化外表反差清晰 |
| `B03` (`atom.B03`) | `P1` / `GS4_water_mud` | **清水表现包** | `D_PATH_ARC;D_SURFACE_CURTAIN;D_VOLUME_CORE;D_TERRAIN_PATCH` | `FlowState;PhaseState` → `AppearanceMaterialBindings` | 必:`flow_transfer`<br>选:`phase_fraction`<br>条:`contact_settlement` | `surface_shader_params;refraction_absorption;audio_timbre_pack` | `A02;A05;A09;A10;A13;A16` | 深度安全折射、基于真实水深 h_water 的 Beer-Lambert 连续厚度吸收（极薄成湿痕、薄缘清透、深处暗青 #0d2930）、高光弯月面、清脆水花/奔流声纹（源无关通用，覆盖法术水、地形水渠、暴雨积水与融冰水），以及严禁写死 TIME 恒定滚动的流体表面三源扰动定律：波纹与波浪仅由 ① 宏观流速 FlowState、② 实时风场矢量 E13（积分相位无跳变、顺风偏转振幅与迎风岸遮蔽）及 ③ 2D 浅水运动冲击场 η(x,z,t)（c = sqrt(g·h_water)，响应涉水/重物坠水/C10 碎冰落水浮沉/A01.b 抽水与低空高速掠水气压弧，遇石岸反射并遇实冰封冻区受阻衰减）联合驱动 | 关 Glow 下薄缘透明、厚处有液体体积；去色后凭清亮镜面高光与细流丝与泥浆严格区分；零风零流零扰动静水必须呈平整镜面（禁止任何恒定 TIME 滚动波纹），起风即现顺风波纹，坠物涉水可见反射与遇冰消退的真实重力水波 |
| `B04` (`atom.B04`) | `P1` / `GS4_water_mud` | **泥浆表现包（水土复合高粘相）** | `D_PATH_ARC;D_SURFACE_CURTAIN;D_VOLUME_CORE;D_TERRAIN_PATCH` | `FlowState` → `AppearanceMaterialBindings` | 必:`flow_transfer;surface_deposit`<br>选:`cast_lifecycle`<br>条:`contact_settlement` | `surface_shader_params;viscoplastic_wet_mask;audio_timbre_pack` | `A02;A05;A09;A10;A13` | 本体论定位于 流水 + 尘土 复合高粘相或环境泥沼宿主（源无关兼容主动泼泥、暴雨泥化与泥沼地形）；按泥厚 h_mud 与含水率驱动不透明湿泥底色、团块凹凸法线、局部湿亮水膜与哑光土粒混合、干裂硬化过渡及低频沉闷泥泞声纹；受极高粘塑性阻尼约束，免疫微风毛细波纹且踩踏呈滞重慢压痕而非清脆水波 | 绝不靠涂棕色区分清水——去色灰度盲读下必须凭钝厚边缘、团聚褶皱与慢速湿高光与 B03 区分率 ≥80%；微风吹拂表面不起清水式细碎波纹；P1 仅取 art_approved，P2B 补齐世界代理后升 production_ready |
| `B05` (`atom.B05`) | `P2` / `P2A_optics_fire` | **火焰与炽热表现包** | `D_VOLUME_CORE;D_SURFACE_CURTAIN;D_HOST_RIGID_EDGE;D_BRANCH_GRAPH;D_TERRAIN_PATCH` | `ThermalFlameState` → `AppearanceMaterialBindings` | 必:`realized_extent`<br>选:`stored_release`<br>条:`contact_settlement` | `surface_shader_params;flame_density_ramp;audio_timbre_pack` | `A09;A12;A06;A10;A15;A11;A13` | 经质量验收的灰阶密度序列帧（离线烘焙或程序流动扰动）+ 黑体梯度色板（焰芯亮暖白→外舌琥珀橙红→暗烟缘），焰高与明暗强度随热通量与剩余燃料消耗速率连续缩放、局部热折光微扰与燃烧爆裂循环音（涵盖 fire 火焰 与 heat 灼热） | 有明确升腾层次与明暗块面，严禁做成单张涂橙色的发光面片 |
| `B06` (`atom.B06`) | `P1` / `GS2_pressure` | **空气压力与旋风表现包** | `D_PATH_ARC;D_CLOSED_RING;D_VOLUME_CORE` | `FrontState` → `AppearanceMaterialBindings` | 必:`realized_extent`<br>选:`contact_settlement`<br>条:`cast_lifecycle` | `surface_shader_params;refraction_flow_atlas;audio_timbre_pack` | `A03;A07;A10;A06` | 深度安全屏幕折光偏移、非自发光切向压缩流丝、仅在近地/受扰处卷起微尘，配冷冽破空风切声纹 | 无假固体外壳、无残余青玉色、空放不凭空冒火花；在明暗对照石墙前折光与气纹清晰可读 |
| `B07` (`atom.B07`) | `P2` / `P2A_optics_fire` | **折光、幽暗与寂静场表现包** | `D_VOLUME_CORE;D_SURFACE_CURTAIN;D_PATH_ARC;D_PORTAL_FRAME` | `OpticalPerceptualState;CompressionState;PortalState` → `AppearanceMaterialBindings` | 必:`realized_extent`<br>选:`perceptual_channel;compression_phase`<br>条:`cast_lifecycle` | `surface_shader_params;umbra_absorption_mask;audio_timbre_pack` | `A12;A06;A03;A07;A16` | 非发光光学折射薄壳、吞没浮光的深紫黑冷银边幽暗本影（#120b20 / #6d5ce8，对应 umbra 幽暗）及消音静止空气微纹（对应 conceal 遮蔽 声路） | 暗部深邃但不死黑；纯光学/寂静场不附带物理刚体碰撞，与引力核心严格区分 |
| `B08` (`atom.B08`) | `P2` / `P2A_optics_fire` | **辉光护持与虚影表现包** | `D_SURFACE_CURTAIN;D_PATH_ARC;D_HOST_RIGID_EDGE` | `OpticalPerceptualState;SolidState;StoredAccountState` → `AppearanceMaterialBindings` | 必:`realized_extent`<br>选:`support_pressure;perceptual_channel`<br>条:`stored_release` | `surface_shader_params;luminous_ward_lines;audio_timbre_pack` | `A06;A03;A07;A14;A15` | 淡金/冷银克制掠射辉线、低混浊清澈护盾边界（仅在边缘与受载处显露应力纹，严禁整片糊灰发白遮挡世界），以及强制关闭投影（cast_shadow = SHADOW_CASTING_SETTING_OFF）的织光幻象材质（对应 shield 光盾与 illusion 幻象 T14） | 关 Glow 后护盾主形与边缘刻线依然清晰；T14 幻象在提灯照射下明确不投实影，保留识破线索 |
| `B09` (`atom.B09`) | `P2` / `P2A_optics_fire` | **迷雾与蒸腾水汽表现包** | `D_VOLUME_CORE;D_TERRAIN_PATCH` | `OpticalPerceptualState;PhaseState` → `AppearanceMaterialBindings` | 必:`realized_extent`<br>选:`perceptual_channel;phase_fraction`<br>条:`contact_settlement` | `surface_shader_params;soft_volume_density;audio_timbre_pack` | `A12;A13` | 多层灰阶云雾图集/体积噪声、深度软边消退与冷青/暖白双温态散射（涵盖 mist 迷雾 T13 与 vapor 蒸腾 J04） | 体积前后景层次分明无硬切面片；装饰性薄蒸汽与真实遮蔽视线的浓雾在密度与边界上明确区分 |
| `B10` (`atom.B10`) | `P3` / `P3_multiphase_net_gate` | **草木与生机藤蔓表现包** | `D_HOST_RIGID_EDGE;D_BRANCH_GRAPH;D_SOLID_CHUNKS` | `RigidCustodyState;ArticulatedCustodyState;FlowState;SolidState` → `AppearanceMaterialBindings` | 必:`realized_extent`<br>选:`body_custody;flow_transfer;structural_detach;phase_fraction`<br>条:`contact_settlement` | `surface_shader_params;fibrous_splint_section;audio_timbre_pack` | `A15;A11;A01;A04` | 厚涂苍古树皮/木梁纤维、参差木刺劈裂断面，以及随生物量连续演化的藤木直径、翠绿生机度与炭化深度连续参数（涵盖 wood 草木 与 grow 滋长）与木料折断声纹 | 去色可辨纵向木纤维撕裂，绝不套用岩石多边形碎块；新藤具湿润生机感但不卡通 |
| `B11` (`atom.B11`) | `P3` / `P3_multiphase_net_gate` | **金铁表现包** | `D_HOST_RIGID_EDGE;D_SOLID_CHUNKS;D_PATH_ARC` | `RigidCustodyState;SolidState;ConductionState` → `AppearanceMaterialBindings` | 必:`realized_extent`<br>选:`body_custody;conduction_pulse;structural_detach`<br>条:`contact_settlement` | `surface_shader_params;anisotropic_metal_edge;audio_timbre_pack` | `A15;A01;A04;A08` | 手绘厚涂锻铁/青铜各向异性冷高光、锈蚀磨痕、亮白金属断口与清越金石撞击/刮擦声纹（对应 metal 金铁，例外允许受控金属度） | AgX 下高光扎实不过曝，一眼区别于寒冰折射与灰石哑光 |
| `B12` (`atom.B12`) | `P3` / `P3_multiphase_net_gate` | **熔岩与高温多相浆壳表现包** | `D_PATH_ARC;D_VOLUME_CORE` | `CompressionState;PhaseState;ThermalFlameState` → `AppearanceMaterialBindings` | 必:`compression_phase`<br>选:`phase_fraction`<br>条:`structural_detach` | `surface_shader_params;crust_fissure_emission;audio_timbre_pack` | `A02;A08;A09` | 冷却玄武暗壳法线/粗糙度 + 按局部固壳厚度驱动的裂隙透光遮罩与黑体赤金热芯辐射层 + 粘稠低频翻涌声（对应高温压缩核与熔融岩浆，壳越厚透光越窄直到完全封暗） | 严禁做成全身均匀发光的红皮球；发光严格受固壳裂开遮罩约束 |
| `B13` (`atom.B13`) | `P3` / `P3_multiphase_net_gate` | **雷霆电弧表现包** | `D_BRANCH_GRAPH` | `ConductionState` → `AppearanceMaterialBindings` | 必:`conduction_pulse`<br>选:`contact_settlement`<br>条:`cast_lifecycle` | `surface_shader_params;arc_bolt_core;audio_timbre_pack` | `A11` | 紫白锐利亮核、克制次级折线毛刺（严格钳制在合法路径包络内）与干脆高频噼啪放电声纹（对应 thunder 雷霆 与电传导） | 关 Glow 仍见清晰折线主脉；干石断口处戛然而止，绝不乱画跨空伪支路（J06） |
| `B14` (`atom.B14`) | `P2` / `P2C_core_relation_director` | **奥术契约、寄托与界域纹表现包** | `D_TERRAIN_PATCH;D_BRANCH_GRAPH;D_HOST_RIGID_EDGE;D_PORTAL_FRAME` | `RelationState;StoredAccountState;PortalState` → `AppearanceMaterialBindings` | 必:`relation_custody`<br>选:`stored_release;cast_lifecycle;perceptual_channel`<br>条:`contact_settlement` | `surface_shader_params;sigil_ink_gradient;audio_timbre_pack` | `A14;A11;A15;A12;A16` | 沉静金石刻痕、银青/淡金控制权编码细丝、储量刻度填充材质与低频共鸣泛音（覆盖 entrust 寄托 / relay 移交 / sever 断绝 / domain 界域 / clock 时序） | 清晰区分己方控制、他人封印（T11）、休眠待发（J14）与已抑制状态（J15）；不冒充实体物质 |
| `B15` (`atom.B15`) | `P2` / `P2B_flow_join` | **联结咬合与韧丝表现包** | `D_SOLID_CHUNKS;D_BRANCH_GRAPH;D_HOST_RIGID_EDGE` | `SeamBindingState` → `AppearanceMaterialBindings` | 必:`joint_seam_state`<br>选:`support_pressure`<br>条:`contact_settlement` | `surface_shader_params;seam_mortar_web_sheen;audio_timbre_pack` | `A04;A11;A15` | 两套同源联结质感——① 石木接缝处凝实的金石灰浆咬合纹（J09 叠石成桥 / T06 合缝留名 / T16 择料弥缝）；② 墙柱间具张力与微黏光泽的柔韧缚网丝（J11 结网缚物，支持受火引燃炭化） | 已咬合接缝与未搭实悬空缝一眼可辨（T02）；韧网具拉伸弹性而非僵硬铁丝或雷电 |

### 3.3 Library `C` · 动态演出原子（36 项 —— 研发中心）

| ID（规范名） | 期别 / 批次 | 名称（含子原子） | 空间域 | 输入状态 → 产出视觉 | 读数（必选 / 可选 / 条件） | 写权限通道 | 相容包/载体 | 质量导向实现工艺与权威边界 | 单件验收与反事实红线 |
|---|---|---|---|---|---|---|---|---|---|
| `C01` (`atom.C01`) | `P1` / `GS1_ice` | **晶体连续凝结与破土生长** | `D_PATH_ARC;D_SURFACE_CURTAIN;D_SOLID_CHUNKS;D_HOST_RIGID_EDGE` | `SolidState` → `SolidGrowthVisual` | 必:`realized_extent;solid_establishment`<br>选:`phase_fraction`<br>条:`structural_detach` | `continuous_accretion_envelope;crystal_crest_morph;fracture_seam_mask` | `A01;A04;A15;B01` | 彻底废除预切块按进度显隐与小模型简单放大！由 WorldLaw 连续提交已核准物质量、连续包络尺寸、质心、碰撞体及归一化四维读数 (sigma_mass, sigma_flux, sigma_impulse, porosity_air)，atom.C01 仅只读消费并随 sigma_mass 在真实凸包 <=0.05 容差内连续解锁一至三级晶肋谐波拔高（支持 A01.a 空中由芯增厚、A01.b 贴地斜刺破土、A04 冰墙向上挤升）：严格区分借水输运汇聚（同步扣减连通水源 mg，水坑抽干即停高；借水优先经 A05/A09→C20 塑形锁相再交接固体母体）、显式魔力创生（按实付创生魔力份额封顶，停付即停长）与净空阻挡（遇横石板/重盾即止步 J08）；离散碎块仅在后续 C10 真断裂时切分生成 | 任意连续时刻打断或上方遇横石板阻挡（J08）/水源抽干时严格停止于当前实有质量包络，质心/质量/水源扣料与画面完全同步；Jolt 线框叠加下三级棱冠不超物理包络 0.05；绝不按分块显隐或无水偷跑冒充生长 |
| `C02` (`atom.C02`) | `P1` / `GS4_water_mud` | **清水沿面汇入与涌生** | `D_PATH_ARC;D_SURFACE_CURTAIN` | `FlowState` → `FluidGrowthVisual` | 必:`flow_transfer;realized_extent`<br>选:`cast_lifecycle`<br>条:`surface_deposit` | `fluid_section_profile;flow_uv_phase;leading_filament_mask` | `A02;A05;B03` | 源无关（法术、地形水闸、暴雨汇水通用）：固定拓扑网格截面由薄向厚随实时水量充盈形变 + 连续切向流纹推进 + 端部拉丝与分水立壁涌升（J10 分水辟径 两侧水位按排开水量真实抬升），严格受上游实有水量封顶 | 已汇入水量与截面厚度成正比；供水耗尽即刻停长；左右分水壁高度与中央干径让出水量守恒 |
| `C03` (`atom.C03`) | `P1` / `GS4_water_mud` | **泥浆成团拱起与汇入（含泥滩重塑）** | `D_PATH_ARC;D_SURFACE_CURTAIN;D_VOLUME_CORE;D_TERRAIN_PATCH` | `FlowState` → `FluidGrowthVisual` | 必:`flow_transfer;realized_extent`<br>选:`surface_deposit`<br>条:`cast_lifecycle` | `fluid_section_profile;viscoplastic_lobe_morph;flow_uv_phase` | `A02;A05;A09;A13;B04` | 源无关（法术、环境泥沼、暴雨冲刷浮土通用）：低频不均匀团块鼓胀变形 + 钝厚圆弧前缘慢速推进 + 错峰堆叠褶皱；支持从现有泥滩（D05）吸收连续泥量拱起为泥壁（A05）或悬涌泥团（A09，对应 U01）并同步减薄地面泥层，或原位水土泥化受现场松散尘土存量 m_earth 与水量 m_water 双重硬封顶（净青石板 m_earth=0 绝不生泥），严禁混用刚体原子 | 去色灰度下与 C02 清水涌生节奏截然不同；中断供给时保留钝厚残团；从泥滩重聚时地上泥厚同步减少 0 mg 守恒；光洁石板无浮土时泼水不生泥 |
| `C04` (`atom.C04`) | `P1` / `GS2_pressure` | **压力聚势卷压与旋柱维持**<br>子原子：`atom.C04.a:开放锋面蓄势卷压(P1);atom.C04.b:立柱旋涡持续卷吸(P2)` | `D_PATH_ARC;D_VOLUME_CORE` | `FrontState;FlowState` → `PressureCoilingVisual` | 必:`realized_extent`<br>选:`anchor_pose;cast_lifecycle`<br>条:`contact_settlement` | `carrier_geometry;vortex_helix_phase;wind_vector_lane` | `A03;A10;B06` | 拆分为两档独立验收实现——C04.a（P1）聚焦开放弧锋聚势切向卷压；C04.b（P2）聚焦旋涡风柱（A10+J07）绕轴正逆螺距与向上托举分量表达 | C04.a 聚势期有方向张力但不提前造伤；C04.b 反转旋向并撤去升力分量时流线立改平旋，空中碎石按 C09 甩落 |
| `C05` (`atom.C05`) | `P1` / `GS2_pressure` | **分段前沿传播** | `D_PATH_ARC;D_CLOSED_RING` | `FrontState` → `FrontPropagationVisual` | 必:`realized_extent`<br>选:`anchor_pose`<br>条:`contact_settlement` | `segment_alive_mask;wavefront_distortion;tangent_width_profile` | `A03;A07;B06;B01` | 逐帧读取 realized_extent.segment_states 更新各段世界位姿、切向宽度与存活掩码，开放弧（A03）与闭合环（A07）共用同一采样协议 | 半边弧锋撞柱阻断时被挡段原地停步转入 C06，另半边开放段继续向前真实交付（G06） |
| `C06` (`atom.C06`) | `P1` / `GS2_pressure` | **压力局部涡散与衰减** | `D_PATH_ARC;D_CLOSED_RING;D_VOLUME_CORE` | `FrontState;ContactEvent` → `FrontDissipationVisual` | 必:`realized_extent`<br>选:`anchor_pose;cast_lifecycle`<br>条:`contact_settlement` | `segment_dissipation_mask;eddy_fade_phase;gpu_particle_emit_gate` | `A03;A07;A10;B06` | 在失效分段或松手风柱的最后合法世界位姿上展开切向反卷涡流与密度消散，GPU 微尘停止新发并自然走完余寿，严禁整体缩放至 0.001 | 仅失效段局部涡散，不误杀相邻存活段；空放耗尽只播自然散逸，绝不冒充命中爆炸（G07） |
| `C07` (`atom.C07`) | `P1` / `GS4_water_mud` | **清水脱控破面坠流** | `D_PATH_ARC;D_SURFACE_CURTAIN;D_VOLUME_CORE` | `FlowState` → `FluidCollapseVisual` | 必:`flow_transfer`<br>选:`phase_fraction;cast_lifecycle`<br>条:`contact_settlement` | `fluid_section_profile;breakup_filament_mask;flow_uv_phase` | `A02;A05;A09;A10;B03` | 支撑解除瞬间水体母体向下加速拉长、液膜穿孔破散为下坠水股，并在真实触地帧移交 D02 飞沫与 D03 湿膜/回流（含 J10 分水撤法倒灌） | 下落过程体积连续守恒，落地自然铺开或回灌水渠，无悬空淡出或假水量膨胀 |
| `C08` (`atom.C08`) | `P1` / `GS4_water_mud` | **泥浆脱控塌陷与粘附** | `D_PATH_ARC;D_SURFACE_CURTAIN;D_VOLUME_CORE` | `FlowState;PhaseState` → `MudSlumpVisual` | 必:`flow_transfer;surface_deposit`<br>选:`cast_lifecycle`<br>条:`contact_settlement` | `viscoplastic_lobe_morph;slump_stretch_phase;surface_deposit_bridge` | `A02;A05;A09;B04;B01` | 源无关承载两类高阻尼/高孔隙屈服团块触地轰塌：① 高粘泥浆团（B04）支撑解除后重力沉降、颈缩拉断、闷响拍地并原位转交 D04 泥团飞溅与 D05 有厚度泥滩/墙面挂壁；② 暴风雪霜团（B01, porosity_air>=0.60）触地不走刚体拆片 C10，而是轰然雪崩坍塌为短暂白盲雪浪、D06 雪片漫散并在 A13 真实支撑地面沉积守恒厚度 h_snow 积雪层（驱动 E19 沉腿迟滞，遇火可按 334 kJ/mg 融回液水） | 泥浆落地堆出可读厚泥滩而非碎成水花；暴雪球砸在地面留下守恒 h_snow 积雪带与减速效果，若砸在悬空窄石梁上则仅在实有石面留雪而严禁在无支承悬空处凭空铺雪贴花 |
| `C09` (`atom.C09`) | `P1` / `GS1_ice` | **真实刚体脱控交还世界** | `D_SOLID_CHUNKS;D_HOST_RIGID_EDGE` | `RigidCustodyState;ArticulatedCustodyState;SolidState` → `WorldCustodyReleaseVisual` | 必:`body_custody`<br>选:`relation_custody`<br>条:`structural_detach` | `custody_tether_sheen;gpu_particle_emit_gate` | `A01;A04;A08;A15;B01;B02;B10;B11` | 在 custody_released 或断蓝/断绝事件帧平滑褪去外术控制丝光，GPU 尾迹停止发射，实体网格不缩放、不换假模型，100% 跟随 Jolt 真实线速度与角速度交还世界物理表现绑定器 | 冰刃/浮石松手后保持完整动量坠地且脱离原 cast_id 继续留存并可二次抓取（G02）；木偶断蓝半途僵停、怀中木匣滑落（T15） |
| `C10` (`atom.C10`) | `P1` / `GS1_ice` | **脆性与木纤局部裂解拆片揭面** | `D_SOLID_CHUNKS;D_HOST_RIGID_EDGE;D_TERRAIN_PATCH` | `SolidState;ContactEvent` → `FractureRevealVisual` | 必:`structural_detach`<br>选:`contact_settlement`<br>条:`body_custody` | `solid_section_visibility;fracture_seam_mask;exposed_core_material` | `A01;A04;A08;A13;A15;B01;B02;B10;B11` | 全场景脆性与木纤局部裂解的唯一刚体拆片接管时刻：严格响应 WorldLaw 真实断裂或主动 detach（T05 铸锋拆片）回执，隐藏母体对应受力区并显形真实 Jolt 子碎块 world_id 的粗糙/晶面/木纤内断面；其中寒冰必须按冲击锥+60°六方晶面斜劈生成 2–5 块锐角楔形/矛状残骸（严禁呆板竖切方砖），局部抗碎阈值直接取决于真实厚度 h 与有效未炭化截面，且高载真裂时同源三尺度联动 D06 钻石星尘高速冰针喷流与 D08/D09 0.05s 折光爆闪及急冷雾噗 | 低速擦碰绝不碎裂、高载冲击或踩踏超过局部厚度 h 承载极限才真裂（G03）；寒冰裂成带初始动量斜飞的尖锐冰楔而非竖切方木块；薄冰一踩即穿，厚冰稳承重甲；半成锋刃拆片只拆出已成形比例的小片（T05） |
| `C11` (`atom.C11`) | `P2` / `P2A_optics_fire` | **光学、幻象与遮蔽沿缘显形** | `D_PATH_ARC;D_SURFACE_CURTAIN;D_VOLUME_CORE` | `OpticalPerceptualState` → `OpticalRevealVisual` | 必:`realized_extent;perceptual_channel`<br>选:`cast_lifecycle`<br>条:`support_pressure` | `edge_reveal_progress;optical_transmission;shadow_casting_gate` | `A03;A06;A12;A14;A15;B07;B08;B09` | 沿有效光学/声学/浓雾边界推进透射率、折光率或无影幻象织光显形（T14 逐灯虚影、J17 掩响试钟、T13 迷雾），严格区分施法前摇虚线与已生效边界 | 不使用固体凝结或液体涌入动画；无实体遮挡不伪造碰撞反推；幻象明确关闭投实影 |
| `C12` (`atom.C12`) | `P2` / `P2A_optics_fire` | **光学与感知边界局部解除** | `D_PATH_ARC;D_SURFACE_CURTAIN;D_VOLUME_CORE` | `OpticalPerceptualState` → `OpticalRetractVisual` | 必:`realized_extent;perceptual_channel`<br>选:`cast_lifecycle`<br>条:`relation_custody` | `edge_reveal_progress;optical_transmission;lane_mute_mask` | `A03;A06;A11;A12;A14;A15;B07;B08;B09` | 从最后合法有效边界向内收卷或局部消隐，支持多重复合场单独关闭其中一轨（如 J05 暗月偕行 单独撤去降温而保留幽暗本影；J18 铁闸挡光只停视觉轨而保留声音轨） | 零碎石/冰渣伪造；单轨撤除不影响同现象其余活跃轨 |
| `C13` (`atom.C13`) | `P2` / `P2A_optics_fire` | **火焰择薪聚生与引燃** | `D_VOLUME_CORE;D_SURFACE_CURTAIN;D_HOST_RIGID_EDGE;D_BRANCH_GRAPH;D_TERRAIN_PATCH` | `ThermalFlameState;PhaseState` → `FlameIgnitionVisual` | 必:`realized_extent;phase_fraction`<br>选:`contact_settlement`<br>条:`stored_release` | `flame_density_ramp;ignition_spread_mask;heat_shimmer_weight` | `A09;A12;A06;A11;A13;A15;B05;B10;B15` | 热源无关（火法、火盆、灼热光环、酷热气候通用）：低层火苗舔舐→主焰升腾的不均匀建立过程；落点引燃严格读取宿主可燃物热结算与湿水蒸发回执（湿宿主先耗潜热蒸干 D09 水膜再达燃点），引燃后严格消耗宿主剩余可燃物质量 m_fuel -> m_char 封顶（J04 迟火择薪，燃料耗尽即停燃） | 油浸枯木得热后建立自维持余火；落点换成湿冷青石则只触发 D09 白气蒸腾而绝不凭空起火（J04） |
| `C14` (`atom.C14`) | `P2` / `P2A_optics_fire` | **火焰持续翻卷与受风偏折** | `D_VOLUME_CORE;D_SURFACE_CURTAIN;D_HOST_RIGID_EDGE;D_BRANCH_GRAPH;D_TERRAIN_PATCH` | `ThermalFlameState` → `FlameSustainVisual` | 必:`realized_extent`<br>选:`cast_lifecycle`<br>条:`contact_settlement` | `flame_uv_advection;wind_tilt_vector;flame_density_ramp` | `A09;A12;A06;A10;A11;A13;A15;B05` | 热源无关：双频灰阶密度图集/程序湍流采样 + 焰芯/外舌分速流动 + 火焰高度及亮度随剩余燃料速率动态变化 + 按世界风速/移动速度矢量倾斜火舌包络；木梁/藤丝随燃烧炭化加深连续削弱有效承重截面直至折断 | 侧风或行进时火舌偏折方向与世界速度一致；长时维持无肉眼可见短循环跳帧 |
| `C15` (`atom.C15`) | `P2` / `P2A_optics_fire` | **火焰失供渐熄与余烟** | `D_VOLUME_CORE;D_SURFACE_CURTAIN;D_HOST_RIGID_EDGE;D_BRANCH_GRAPH;D_TERRAIN_PATCH` | `ThermalFlameState` → `FlameExtinguishVisual` | 必:`realized_extent`<br>选:`phase_fraction;cast_lifecycle`<br>条:`contact_settlement` | `flame_density_ramp;dying_ember_mask;smoke_trailing_gate` | `A09;A12;A06;A11;A13;A15;B05;B10;B15` | 热源无关：外部供给中断或宿主自身可燃物质量 m_fuel 耗尽时焰舌逐级缩短、局部断续明灭并升起缕状暗烟（即便仍处于永久灼热光环内，可燃物烧光亦严格熄灭）；若地面木柴尚存剩余燃料并已达自燃，施法退出绝不强灭真火 | 无凭空炸散或整体缩球；自燃木堆在法术结束后依旧按自身燃料继续燃烧 |
| `C16` (`atom.C16`) | `P1` / `GS3_rock_actor` | **离散物料向心赴位** | `D_HOST_RIGID_EDGE;D_VOLUME_CORE` | `RigidCustodyState` → `RigidInfallVisual` | 必:`body_custody`<br>选:`relation_custody`<br>条:`contact_settlement` | `custody_tether_sheen;infall_wake_stream;slot_occupancy_mask` | `A15;A08;B02;B01;B10;B11` | 仅接受离散 RigidCustodyState（严禁混用 FlowState 泥水）；100% 绑定真实过筛 WorldRecord 刚体（严禁刷假石头），起拔瞬间带离地沉滞与贴地尘线，沿真实无遮挡物理通路错峰赴位（J01/J12/A01–A06） | 现场仅两块石头时如实拉两块并保留空槽（J01）；只选岩石不碰铁木（A02）；铁环被门槛卡死绝不穿墙（J12）；右巷封死只聚左巷（A06） |
| `C17` (`atom.C17`) | `P2` / `P2B_flow_join` | **清水液团汇聚并合** | `D_VOLUME_CORE;D_PATH_ARC` | `FlowState` → `FluidMergeVisual` | 必:`flow_transfer`<br>选:`realized_extent`<br>条:`cast_lifecycle` | `bolus_surface_morph;merge_bridge_weight;flow_uv_phase` | `A09;A10;B03` | 多股相容清水接触时生成颈部液桥过渡变形并按总质量更新并合团核体积，消除两个独立水球生硬穿插重叠；暂不强兼高粘泥浆 | 并合前后总体积平滑过渡无双倍重叠闪烁，账本总质量误差 0 mg |
| `C18` (`atom.C18`) | `P2` / `P2C_core_relation_director` | **真实压缩核形态演进** | `D_VOLUME_CORE;D_SOLID_CHUNKS` | `CompressionState` → `CompressionCoreVisual` | 必:`compression_phase`<br>选:`comminution_stream`<br>条:`stored_release` | `compaction_shell_morph;radiative_emission_scale;quench_shader_mix` | `A08;A09;A12;B02;B12` | 连续读取 compression_phase 五相序参量（compaction_progress → melt_nucleation → degenerate_crush → redshift_quench → horizon_closure），驱动岩块压实核→暗壳熔融核→致密坍缩视界的真实相变演进 | 核心半径与辐射严格对应实际入核石料质量（外围迟到碎石不计入 A07；零物料只见裸引力井无假石核 G12） |
| `C19` (`atom.C19`) | `P2` / `P2C_core_relation_director` | **场域透镜与界域梯度深化/恢复** | `D_VOLUME_CORE;D_TERRAIN_PATCH` | `CompressionState;OpticalPerceptualState;RelationState` → `FieldLensVisual` | 必:`realized_extent`<br>选:`compression_phase;relation_custody`<br>条:`stored_release` | `refraction_strength;envelope_density;domain_boundary_crispness` | `A12;A14;B07;B14` | 连续映射局部引力曲率、幽暗本影（J05）、内外双圈力场梯度（A08 内沉外缓）及严整界域边界（A09 画界敛引 / J15 抑术空庭），600 帧采样无跳变 | 跨入内圈或跨出界域线瞬间受力表现与账本严格同步（A08/A09）；退场时折光平滑归零无屏幕残影 |
| `C20` (`atom.C20`) | `P1` / `GS1_ice` | **水域与湿层原位冻结推进** | `D_TERRAIN_PATCH;D_SURFACE_CURTAIN;D_PATH_ARC;D_HOST_RIGID_EDGE;D_VOLUME_CORE` | `PhaseState;FlowState` → `InSituFreezeVisual` | 必:`phase_fraction`<br>选:`flow_transfer`<br>条:`solid_establishment` | `phase_boundary_progress;ice_thickness_field;crystal_crest_morph` | `A13;A05;A10;A02;A09;A15;B03;B01` | 冷通量来源完全无关（主动施法、被动寒霜光环、地形冷泉、反常寒潮气候、掠水霜浪通用）与纯物质转化硬封顶（Δm_ice ≤ m_liquid，h_ice = m_ice / (ρ_eff · A)）：既驱动 A13 水域液面沿连通有水区连续推进 60° 六方枝晶前沿并向下增厚，也负责将 A05/A09/A02 力场塑形水幕/水核依 freeze_front_progress 锁相定格为 A04/A08/A01.a（依切变与气旋决定致密玄冰或高孔隙暴雪）；一旦某处液态水冻干见底（如 2mm 湿石膜或冻穿渠底），厚度立即严格封顶停长（彻底废除水底方块与孤立星形板） | 干地无水绝不凭空结块（至多表层零厚霜纹）；借水拉幕凝墙必先见 A05 水幕翻涌再被 C20 枝晶波前扫过定格为 A04 冰墙；2mm 湿膜冻透即停成滑冰皮；浅水薄冰一踩即碎（C10），深水久冻向下加厚至稳承重甲；被动光环与寒潮复用同一原子（U07） |
| `C21` (`atom.C21`) | `P2` / `P2B_flow_join` | **固体局部融流与排出** | `D_SOLID_CHUNKS;D_TERRAIN_PATCH;D_PATH_ARC;D_VOLUME_CORE;D_HOST_RIGID_EDGE` | `PhaseState;FlowState;SolidState` → `MeltOutflowVisual` | 必:`phase_fraction;flow_transfer`<br>选:`solid_establishment`<br>条:`surface_deposit` | `ice_thickness_recession;melt_rounding_weight;outflow_uv_phase` | `A01;A04;A08;A13;A10;A15;B01;B03` | 热源无关（火法、火盆、灼热光环、回暖气候通用）：受热区寒冰晶棱按真实融解份额回退圆化，局部冰厚 h_ice 连续减薄降低承重上限直至融穿，同时严格生成等毫克 B03 融水沿真实坡度/路径汇出或转为 D03 湿膜，冰尽即止 | 碰撞体随真实固体回退同步收缩，无双重物量闪烁，不凭视觉湿润假改碰撞 |
| `C22` (`atom.C22`) | `P3` / `P3_multiphase_net_gate` | **高温浆体表面结壳** | `D_PATH_ARC;D_VOLUME_CORE` | `PhaseState;CompressionState` → `LavaCrustingVisual` | 必:`phase_fraction`<br>选:`compression_phase`<br>条:`thermal_exchange` | `crust_coverage_mask;crust_thickness_displacement;emissive_quench` | `A02;A09;B12` | 热源无关（自然空气慢冷、泼水、寒霜光环或严寒气候通用）：按局部实际散热量与固相壳厚读数在高温浆体表层逐步生长暗色玄武冷壳并增厚封暗，凝固到底即封顶，禁用固定计时器 | 先表皮暗化再增厚，不以固定计时器冒充真实热量散失 |
| `C23` (`atom.C23`) | `P3` / `P3_multiphase_net_gate` | **固壳局部撕裂露芯** | `D_PATH_ARC;D_VOLUME_CORE` | `SolidState;PhaseState;CompressionState` → `CrustRuptureVisual` | 必:`structural_detach;compression_phase`<br>选:`phase_fraction`<br>条:`contact_settlement` | `crust_rupture_mask;exposed_core_material;radiative_emission_scale` | `A02;A09;B12` | 当内部流压或外力撕开冷壳时，仅沿真实裂口遮罩剥离壳片并透出高亮度热芯辐射与少量熔滴 | 无真实裂口处严禁漏光；剥落壳片的存留归世界结算 |
| `C24` (`atom.C24`) | `P1` / `P1_curtain_load` | **结构受载挠曲与临界应力传导** | `D_SURFACE_CURTAIN;D_SOLID_CHUNKS;D_BRANCH_GRAPH;D_HOST_RIGID_EDGE` | `SolidState;SeamBindingState` → `StructuralLoadVisual` | 必:`support_pressure`<br>选:`joint_seam_state`<br>条:`body_custody` | `deflection_weight;load_stress_tint;support_vibration_offset` | `A01;A04;A06;A11;A15;B01;B02;B08;B10;B11;B15` | 读取真实 support_pressure.load_ratio 与接触点，且极限承载能力直接读取局部物理厚度 h_ice / 有效未炭化截面与咬合支点反力；对柔韧幕/黏网（A06/A11）驱动局部受压凹陷张紧，对刚性石桥/破地冰脊/冰柱/木匣宿主（A01.b/A04/A15）驱动支点压实微震与 D11 应力纹 | 行人踏桥或滚石撞盾时按真实荷载响应；未搭实对岸桥墩的悬空石梁无支点反力即刻随重力沉陷（J09/T02）；纯光学幕零响应（G09） |
| `C25` (`atom.C25`) | `P2` / `P2B_flow_join` | **薄幕与韧网局部穿孔/断丝** | `D_SURFACE_CURTAIN;D_BRANCH_GRAPH` | `SolidState;SeamBindingState;ContactEvent` → `LocalPunctureVisual` | 必:`support_pressure`<br>选:`joint_seam_state`<br>条:`contact_settlement` | `puncture_hole_mask;edge_alive_mask;recoil_strand_phase` | `A06;A11;B08;B15` | 响应 punctured == true 或局部丝线烧断回执（J11），在受创局部打开破口遮罩或断开对应 edge_id 悬垂回缩，保留其余完好幕面/网丝继续运作 | 中央击穿不导致整张护幕消失重播；烧断木箱两根主承重丝后木箱坠地而其余网丝仍在原锚点（J11） |
| `C26` (`atom.C26`) | `P2` / `P2B_flow_join` | **局部破口恢复与再接合** | `D_SURFACE_CURTAIN` | `SolidState;FlowState` → `PunctureHealVisual` | 必:`support_pressure`<br>选:`flow_transfer;cast_lifecycle`<br>条:`relation_custody` | `puncture_hole_mask;mend_seam_glow` | `A06;B08` | 从当前真实破口边缘向中心渐进织补闭合，严格受已付补充份额限制 | 补合半途被打断时精确停在缩小后的残余孔洞尺寸，绝不瞬间跳回完整无损态 |
| `C27` (`atom.C27`) | `P2` / `P2B_flow_join` | **流体沿合法路径奔流与岔口改道** | `D_PATH_ARC;D_TERRAIN_PATCH` | `FlowState` → `PathFlowVisual` | 必:`flow_transfer`<br>选:`realized_extent`<br>条:`surface_deposit` | `spline_section_mask;flow_uv_phase;branch_switch_gate` | `A10;A13;B03;B04` | 按水渠/导槽分段流量驱动有厚度流带推进；当岔口改道触发时（T12 过岔改道），新发水股平滑切入东廊支路，而已越过岔口的先行水包继续沿西廊旧路走完并移交 D03 | 无合法通道不跨空画水流；改道绝不隔空拽回已越过岔口的前锋水体（T12） |
| `C28` (`atom.C28`) | `P3` / `P3_multiphase_net_gate` | **雷霆劈落与合法导电脉冲传播** | `D_BRANCH_GRAPH` | `ConductionState` → `ConductionArcVisual` | 必:`conduction_pulse`<br>选:`contact_settlement`<br>条:`cast_lifecycle` | `edge_alive_mask;pulse_phase_buffer;arc_bolt_core` | `A11;B13` | 先后劈落指定阵眼主雷弧，随后严格按 conduction_pulse.route 已结算连通铜槽/湿径边 ID 推进电势亮脉冲，并行水渠结冰不影响旁侧完好铜条（T09） | 抽走一截铜条留出干石缺口或砸断铜条时，雷弧精确止步于断口端头，绝不跨干石伪造命中（J06/T09） |
| `C29` (`atom.C29`) | `P2` / `P2C_core_relation_director` | **寄托刻印、外术维系与感知中继族**<br>子原子：`atom.C29.a:宿主寄托刻印脉息(P2);atom.C29.b:游走锚珠与控制丝脉(P2);atom.C29.c:视象光丝中继轨(P2);atom.C29.d:声息与地脉震动波纹(P2)` | `D_TERRAIN_PATCH;D_BRANCH_GRAPH;D_HOST_RIGID_EDGE;D_CLOSED_RING;D_PORTAL_FRAME` | `RelationState;OpticalPerceptualState;PortalState` → `RelationSignalVisual` | 必:`relation_custody`<br>选:`perceptual_channel;gate_aperture`<br>条:`stored_release` | `sigil_pulse_phase;knot_tether_line;relay_vision_lane;relay_audio_ripple` | `A14;A11;A15;A07;A16;B14;B08;B07` | 拆分为四条可独立调用子原子——C29.a 宿主寄托刻印（J14/T10）；C29.b 游走锚珠与跟随丝脉（A04/T04）；C29.c 远廊视象光丝（J18，铁闸挡光可独立冻结）；C29.d 声息与地脉脚步震动环（J18/T13，仅真实脚步帧激发） | 施术者远离后石柱刻文仍独立待发；铁闸挡光仅冻结 C29.c 视象轨而 C29.d 声息轨照常回传（J18）；雾中敌人屏息驻足时 C29.d 地脉感应环即刻归零（T13） |
| `C30` (`atom.C30`) | `P2` / `P2C_core_relation_director` | **外术关系断绝、压制与权属交接** | `D_TERRAIN_PATCH;D_BRANCH_GRAPH;D_HOST_RIGID_EDGE;D_VOLUME_CORE` | `RelationState` → `RelationBreakVisual` | 必:`relation_custody`<br>选:`structural_detach`<br>条:`cast_lifecycle` | `sigil_pulse_phase;knot_tether_line;suppression_dim_mask` | `A11;A14;A15;A12;B14` | 处理三类关系变更事实——① sever 断绝 斩断外术维系丝而不销毁实物（T11）；② domain 沉默界域内暂时压暗挂起外术关系、出界若供奉未熄则重亮恢复（J15）；③ 宿主石柱崩毁或外在合同超时立即清零寄托刻文（J14/T10/T18），或权属不合拒绝接管闪烁（T11） | 绝不抹除天然顽石或已成寒冰（J15）；带他人封印的落石拒绝强行移交接管（T11） |
| `C31` (`atom.C31`) | `P2` / `P2C_core_relation_director` | **封存储备卸载与定向反投释放** | `D_VOLUME_CORE;D_SURFACE_CURTAIN;D_HOST_RIGID_EDGE` | `StoredAccountState` → `StoredReleaseVisual` | 必:`stored_release`<br>选:`cast_lifecycle`<br>条:`contact_settlement` | `reserve_fill_ratio;release_burst_scale;host_recoil_offset` | `A08;A12;A06;A15;B08;B14;B02;B05;B12` | 严格按 stored_release 实录账户余额（kinetic_J / thermal_J / curvature_J）驱动解封展开或反手冲量释放（J16 驻物蓄冲 / T07 借力反投 / gravity_horizon_ritual），同步单次触发 D13 | 止势或举盾期间若滚石擦空未撞中（余额为 0 J），解封时仅平顺松开让重物自然落下，绝不播放半点虚假冲击波（J16/T07） |
| `C32` (`atom.C32`) | `P2` / `P2C_core_relation_director` | **蓄力与封存账户刻度可见化** | `D_TERRAIN_PATCH;D_SURFACE_CURTAIN;D_HOST_RIGID_EDGE` | `StoredAccountState;RelationState` → `AccountGaugeVisual` | 必:`stored_release`<br>选:`relation_custody;cast_lifecycle`<br>条:`flow_transfer` | `reserve_fill_ratio;clock_hand_angle;slot_partition_gauge` | `A14;A06;A15;B14;B08` | 将实付魔力储备、真实吸纳冲击量（J16/T07）、分槽水/热独立账目（T08 水火分瓮）及局部时序钟盘走格（T18 按序单交）映射为刻槽充盈度与音高张力 | 水槽满溢拒纳新水时不影响旁侧热槽继续收受（T08）；外在合同先到期时未走完的局部钟盘当场停表清算（T18） |
| `C33` (`atom.C33`) | `P3` / `P3_multiphase_net_gate` | **草木顺势抽枝滋长** | `D_BRANCH_GRAPH;D_HOST_RIGID_EDGE` | `FlowState;SolidState` → `BotanicalGrowthVisual` | 必:`flow_transfer;realized_extent`<br>选:`relation_custody`<br>条:`contact_settlement` | `branch_sprout_length;leaf_unfurl_weight;edge_alive_mask` | `A11;A15;B10` | 源无关（润藤术、生机光环、春雨地形灌溉通用）与水养存量转化封顶：区别于晶体折角硬生长，沿墙面/残木宿主连续曲率盘绕顶芽延伸，并同步驱动老藤段连续增粗木质化与嫩叶舒展（嫩梢细软易断、木质化粗藤可承重），延伸总生物量严格绑定已汲取的真实水量 mg（J20），水尽即停在当下寸尺，绝不分段跳出硬木棍 | 供水减至仅够两节嫩枝时抽发两节即自然停驻，绝不凭空多长青藤，撤法后已长藤枝保留 |
| `C34` (`atom.C34`) | `P1` / `GS3_rock_actor` | **受控实体动态表现族**<br>子原子：`atom.C34.a:刚体悬浮抗衡与沉坠(P1);atom.C34.b:控制追随惯性滞后(P1);atom.C34.c:蓄势后拉与投射交接(P1);atom.C34.d:多关节器物驱策步态(P2)` | `D_HOST_RIGID_EDGE;D_SOLID_CHUNKS;D_SURFACE_CURTAIN` | `RigidCustodyState;ArticulatedCustodyState` → `CustodyMotionVisual` | 必:`body_custody`<br>选:`relation_custody;anchor_pose`<br>条:`contact_settlement` | `custody_hover_offset;inertia_tilt_basis;launch_windup_tilt;puppet_gait_phase` | `A15;A01;A04;A06;B02;B01;B08;B10;B11` | 严格按子原子独立制作、调用与验收——C34.a（P1）离地沉坠回弹与低频抗重力呼吸悬停；C34.b（P1）随准星或 Knot 移动的质量惯性滞后与横滚倾侧；C34.c（P1）发力前短暂后拉蓄势→顺势交接 Jolt 飞行；C34.d（P2 独立待研究）多关节石像/木偶驱策步态与负重摆动（J13/T15）；严禁传入 FlowState | 彻底消灭“石头死绑鼠标平移”的塑料感；重石与轻木惯性滞后幅度可辨；C34.d 打断支撑腿或耗尽法力瞬间转入 C09 倾倒（J13/T15） |
| `C35` (`atom.C35`) | `P2` / `P2B_flow_join` | **断面咬合联结与择料弥缝**<br>子原子：`atom.C35.a:刚性断面灰浆咬合(P2);atom.C35.b:柔韧锚点缚网张紧(P2)` | `D_SOLID_CHUNKS;D_BRANCH_GRAPH;D_HOST_RIGID_EDGE` | `SeamBindingState;RigidCustodyState` → `SeamBindingVisual` | 必:`joint_seam_state`<br>选:`body_custody`<br>条:`support_pressure` | `seam_lock_progress;mortar_seal_glow;web_tension_sag` | `A04;A11;A15;B02;B15` | 将到场散石/碎料或锚点韧丝沿真实对齐断面推入咬合座落，显形 B15 接缝锁合纹（J09 叠石成桥 / T02 聚石成梁 / T06 合缝留名 / T16 择料弥缝 / J11 结网）；支持指定单条接缝独立 detach 解锁而不动其余接缝（T06） | 仅在材料相容且断面真实接触处封合，余料只够补第一道裂口时第二、三道裂口保持原样（T16）；单劈左缝仅左片脱落（T06） |
| `C36` (`atom.C36`) | `P3` / `P3_multiphase_net_gate` | **双端门径审验开启与选择性放行** | `D_PORTAL_FRAME` | `PortalState;FlowState` → `PortalApertureVisual` | 必:`gate_aperture`<br>选:`flow_transfer`<br>条:`perceptual_channel` | `aperture_clearance_mask;filter_barrier_grid;meniscus_pass_ripple` | `A16;B07;B14;B03` | 驱动双端门框同步立起与出口净空探查波纹；对岸净空合规时开启清透跨门界面，对岸被巨石堵死时显形阻断栅纹拒绝通行（J19 对岸通门）；在条件水门（T17 水门拒器）中表现自由散水穿膜弯月面与刚性瓦壶碰壁阻拦 | 绝不生成双份复制品或穿石挤出（J19）；端壶撞门被拒、倾倒散水顺畅穿门而空壶留外（T17） |

### 3.4 Library `D` · 世界事件与持久留存反馈（14 项）

| ID（规范名） | 期别 / 批次 | 名称（含子原子） | 空间域 | 输入状态 → 产出视觉 | 读数（必选 / 可选 / 条件） | 写权限通道 | 相容包/载体 | 质量导向实现工艺与权威边界 | 单件验收与反事实红线 |
|---|---|---|---|---|---|---|---|---|---|
| `D01` (`atom.D01`) | `P1` / `GS2_pressure` | **干燥接触与压力扬尘** | `D_TERRAIN_PATCH;D_HOST_RIGID_EDGE` | `ContactEvent` → `TransientDustFeedback` | 必:`contact_settlement`<br>选:`realized_extent`<br>条:`cast_lifecycle` | `gpu_particle_burst;ground_dust_ring` | `B06;B02;B10` | 基于真实接触法向、冲量与干燥表面属性的 GPU 贴地尘浪与碎灰扩散（视觉细尘不独立发行可抓取质量） | 空中空放或水面/湿泥表面绝不扬起干灰；撞柱只在真实受撞侧扬尘 |
| `D02` (`atom.D02`) | `P1` / `GS4_water_mud` | **清水飞沫与细丝溅射** | `D_TERRAIN_PATCH;D_HOST_RIGID_EDGE` | `ContactEvent;FlowState` → `TransientSplashFeedback` | 必:`contact_settlement`<br>选:`flow_transfer`<br>条:`phase_fraction` | `gpu_droplet_burst;splash_filament_mesh;splash_audio_cue` | `B03` | 仅在 C07 真实触地或高速水体撞击时按反射法向发射短寿液滴与细丝小网格，不额外增减水账本 | 未发生接触绝不预播水花；飞沫体量严格从属于主水体量级 |
| `D03` (`atom.D03`) | `P1` / `GS4_water_mud` | **真实湿膜与薄水痕** | `D_TERRAIN_PATCH;D_HOST_RIGID_EDGE` | `FlowState;PhaseState` → `PersistentWetFilmFeedback` | 必:`surface_deposit`<br>选:`phase_fraction`<br>条:`flow_transfer` | `decal_wetness_roughness;edge_meniscus_tint` | `A13;A15;B03` | 读取真实表面水份额驱动石板/石柱压暗、粗糙度降至 ~0.15 及边缘积水高光（含 J10 分水后露出的湿渠底、下雨浸湿与 J04 烘烤干涸回退）；极薄湿膜（≤2mm）遇寒潮只能转化为等厚滑霜皮，绝不增厚成冰砖 | 只要世界水膜未蒸发或移走便持续保留，绝不用固定秒表淡出冒充干涸；薄水膜不提供泥沼阻滞 |
| `D04` (`atom.D04`) | `P1` / `GS4_water_mud` | **泥点与厚团飞溅** | `D_TERRAIN_PATCH;D_HOST_RIGID_EDGE` | `ContactEvent;FlowState` → `TransientMudSplatterFeedback` | 必:`contact_settlement`<br>选:`surface_deposit`<br>条:`flow_transfer` | `mud_blob_particles;splatter_decal;mud_thud_audio` | `B04` | 低初速、大重力弧线的少量钝圆泥团实例 + 落点不透明湿泥点贴花 + 沉闷拍击声 | 去色状态下抛物线、粒径与落地声与 D02 清脆水花完全不同 |
| `D05` (`atom.D05`) | `P1` / `GS4_water_mud` | **泥滩与挂壁厚沉积** | `D_TERRAIN_PATCH;D_HOST_RIGID_EDGE` | `FlowState` → `PersistentMudDepositFeedback` | 必:`surface_deposit`<br>选:`flow_transfer`<br>条:`cast_lifecycle` | `deposit_height_displacement;wall_clung_mask` | `A13;A15;B04` | 源无关通用：读取真实沉积质量与面积生成有几何厚度的地面泥滩与墙面缓滑挂壁层，总厚度受现场可用土水总量硬封顶；烤干或脱水按失水量收缩龟裂；角色踩踏压痕与阻滞只读世界厚度记录 | 撤法后厚泥滩持久留在庭院，若被后续法术再次重聚（U01）或移走则按实际移走质量减薄 |
| `D06` (`atom.D06`) | `P1` / `GS1_ice` | **冰晶细屑与刮擦/冰裂声** | `D_SOLID_CHUNKS;D_TERRAIN_PATCH` | `ContactEvent;SolidState` → `TransientIceShardFeedback` | 必:`contact_settlement`<br>选:`structural_detach`<br>条:`phase_fraction` | `gpu_crystal_flakes;ice_fracture_audio_layer` | `B01` | 分档跨尺度晶体微粒反馈（依 sigma_impulse 与 porosity_air 调制）：低载擦碰仅出微量冰粉与冷脆刮擦音；高冲量真实断裂（C10）在断面迸出受主光高光反射的大量高速冰针与钻石星尘微粒；高孔隙暴雪态（porosity_air>=0.60）切换为大粒径絮状风雪涡散与白雪扬尘，零物理账本开销 | 低速擦墙绝不爆出大块碎冰或星尘暴（G03）；主结构碎块只归 C10 真实刚体；大冰陨重砸时粒子喷流随 sigma_impulse 连续跃升 |
| `D07` (`atom.D07`) | `P1` / `GS3_rock_actor` | **岩屑石粉与沉闷断石/摩擦声** | `D_SOLID_CHUNKS;D_HOST_RIGID_EDGE;D_TERRAIN_PATCH` | `ContactEvent;SolidState` → `TransientRockDustFeedback` | 必:`contact_settlement`<br>选:`structural_detach`<br>条:`body_custody` | `rock_chip_multimesh;stone_dust_puff;stone_thud_audio` | `B02` | 真实石块起拔摩擦、高速撞击或石柱/石桥崩裂时在接触面生成粗粒石渣、短促石粉烟及厚重低频石响 | 颗粒棱角哑光、下落快，与 D06 闪亮冰晶严格区分；空抓落空（A01）绝不发声扬尘 |
| `D08` (`atom.D08`) | `P1` / `GS1_ice` | **断裂源残缘与局部空腔反馈** | `D_SOLID_CHUNKS;D_HOST_RIGID_EDGE;D_TERRAIN_PATCH` | `SolidState` → `PersistentCavityFeedback` | 必:`structural_detach`<br>选:`contact_settlement`<br>条:`body_custody` | `host_cavity_cutout;fresh_fracture_rim;stress_whitening_mask` | `A01;A04;A13;A15;B01;B02;B10` | 专责原宿主（含冰面、冰脊、石块、木梁）未脱离一侧的新鲜参差断口、踩穿缺口空腔与应力白痕（与飞出的 C10 碎块严格分账，绝不重复画同体积） | 断口位置与飞出碎块严丝合缝；绝不用平面裂纹贴图冒充真实可穿过的缺口 |
| `D09` (`atom.D09`) | `P2` / `P2A_optics_fire` | **热交换白气蒸腾与相变副产物** | `D_TERRAIN_PATCH;D_HOST_RIGID_EDGE` | `PhaseState;ThermalFlameState` → `TransientVaporFeedback` | 必:`phase_fraction;contact_settlement`<br>选:`flow_transfer`<br>条:`cast_lifecycle` | `steam_billboard_atlas;hiss_audio_cue` | `B09;B03;B05;B01` | 源无关双向热相变气雾反馈：① 热蒸发分支（Δm_vapor > 0，如烤湿石、融冰沸腾）按蒸发速率升起软边白蒸汽与嘶鸣声，水干即停；② 极寒抽热凝结分支（ΔQ < 0 冻水或高 sigma_flux 寒冰表面，依 sigma_flux 非线性膝点启停）析出比空气重的下沉过冷乳白寒雾沿墙面倾泻并贴地流淌，伴生真实支承面辐射白霜脉络（A13） | 干燥青石受热或无水空放绝不冒热白蒸汽；微弱微术不生浓寒雾糊屏，强通量冰墙/陨核表面显出贴地倾泻冷雾；悬空窄石梁上不乱画悬空贴花雾斑；具备遮蔽玩法量级时转入真实 A12+B09 |
| `D10` (`atom.D10`) | `P2` / `P2A_optics_fire` | **燃烧余烬与持久焦痕** | `D_TERRAIN_PATCH;D_HOST_RIGID_EDGE;D_BRANCH_GRAPH` | `ThermalFlameState;ContactEvent` → `PersistentScorchFeedback` | 必:`contact_settlement`<br>选:`joint_seam_state`<br>条:`phase_fraction` | `char_decal_overlay;ember_glow_particles;edge_char_mask` | `B05;B10;B15` | 真实高温炙烤或烧断木梁/黏网主丝（J11）后留下的炭黑焦痕贴花、暗红余温微光与飘散火星；木/藤宿主炭化深度 h_char 同步削减有效力学截面，焦痕本身不额外生火 | 热交付失败或上游被挡绝不留焦痕；纯视觉焦痕本身不再持续造成燃烧伤害 |
| `D11` (`atom.D11`) | `P1` / `P1_curtain_load` | **承载临界应力纹与呻吟声** | `D_SURFACE_CURTAIN;D_SOLID_CHUNKS;D_BRANCH_GRAPH;D_HOST_RIGID_EDGE` | `SolidState;SeamBindingState` → `TransientStressFeedback` | 必:`support_pressure`<br>选:`joint_seam_state`<br>条:`cast_lifecycle` | `stress_crack_overlay;creak_groan_audio` | `A04;A06;A11;A15;B01;B02;B08;B10;B11;B15` | 当 load_ratio 进入临界区间（如 0.70–0.99）时沿真实受力支点/盾心浮现克制的细应力纹与结构紧绷低吟，荷载卸除后平顺隐退 | 纯遮光虚幕受撞不报警（G09）；未真正断裂前不画假贯穿破洞 |
| `D12` (`atom.D12`) | `P3` / `P3_multiphase_net_gate` | **金铁碰撞刮擦与受限火星** | `D_HOST_RIGID_EDGE` | `ContactEvent` → `TransientMetalSparkFeedback` | 必:`contact_settlement`<br>选:`conduction_pulse`<br>条:`body_custody` | `metal_spark_particles;scrape_clang_audio` | `B11` | 铁环卡门框摩擦（J12）或兵刃高速硬碰时按切向滑移冲量触发短促冷亮摩擦火星与金属刮擦/震鸣分层音 | 轻放或静止接触不冒火花，火花严格受切向高速摩擦冲量门限控制 |
| `D13` (`atom.D13`) | `P2` / `P2C_core_relation_director` | **实录能量释放冲击与示警鸣响脉冲** | `D_VOLUME_CORE;D_TERRAIN_PATCH;D_HOST_RIGID_EDGE` | `StoredAccountState;RelationState` → `TransientReleaseFeedback` | 必:`stored_release`<br>选:`relation_custody`<br>条:`cast_lifecycle` | `shock_ring_mesh;transient_flash_token;chime_pulse_audio` | `B06;B08;B12;B14` | 统一按唯一 event_id 单次响应两类真实阈值释放——① stored_release > 0 的低频空气冲击环与瞬态闪光；② 寄托刻印（J14/T10）水位达标时的金石清越示警波纹与钟鸣 | 零储备解封（J16）或宿主石柱已先崩毁（J14/T10）时保持绝对静默；同一 event_id 绝不重复触发 |
| `D14` (`atom.D14`) | `P3` / `P3_multiphase_net_gate` | **合法导电接触亮核与余弧** | `D_BRANCH_GRAPH;D_HOST_RIGID_EDGE` | `ConductionState;ContactEvent` → `TransientConductionFeedback` | 必:`conduction_pulse`<br>选:`contact_settlement`<br>条:`cast_lifecycle` | `endpoint_arc_flash;residual_spark_filaments;crack_arc_audio` | `B13;B11;B03` | 电势抵达合法导电终点或接触金属/水体受体的瞬间亮核闪烁、短促残余细电弧与清脆击穿声（无热损回执不乱贴焦痕） | 铜路断口之后的隔离目标零火花零声响（J06） |

### 3.5 Library `E` · 身体力学与宏观导演（19 项）

| ID（规范名） | 期别 / 批次 | 名称（含子原子） | 空间域 | 输入状态 → 产出视觉 | 读数（必选 / 可选 / 条件） | 写权限通道 | 相容包/载体 | 质量导向实现工艺与权威边界 | 单件验收与反事实红线 |
|---|---|---|---|---|---|---|---|---|---|
| `E01` (`atom.E01`) | `P2` / `P2C_core_relation_director` | **低幅度专注与微术手势** | `D_ACTOR_RIG` | `ActorState` → `ActorActionClip` | 必:`cast_lifecycle`<br>选:`anchor_pose`<br>条:`relation_custody` | `skeletal_upper_body;cast_beat_markers` | `B14;B07;B08` | T1 轻抬指认/按柱寄托/凝神感应动作（≤0.5s）；严禁用未经打磨的 Idle_Loop 机械曲线凑数，须经完整重心与肩颈传导精修（动捕原片或高质量风格化手 K 均可，需过 Gate A 审美签字） | 脊柱与肩颈自然联动无木偶感；J14/A01 轻术清晰可读且不打断镜头 |
| `E02` (`atom.E02`) | `P2` / `P2C_core_relation_director` | **横向挥斩与斜劈发力动作** | `D_ACTOR_RIG` | `ActorState` → `ActorActionClip` | 必:`cast_lifecycle;anchor_pose`<br>选:`realized_extent`<br>条:`contact_settlement` | `skeletal_full_body;cast_beat_markers;weapon_swing_arc` | `A01;A03;A15` | 蹬地→转胯→拧腰→挥臂/杖锋鞭打链条，挥斩平面与 F03/J03 弧刃法向严格一致；须经 Cascadeur/全身动捕或高表现力手 K 精修发力顿挫，禁止机械站桩挥臂 | 有真实蓄力停顿与挥出惯性跟随，绝无站桩只动胳膊的僵硬感 |
| `E03` (`atom.E03`) | `P1` / `GS3_rock_actor` | **沉腰提拉与持续掌控动作** | `D_ACTOR_RIG` | `ActorState;RigidCustodyState` → `ActorActionClip` | 必:`cast_lifecycle`<br>选:`body_custody;flow_transfer;anchor_pose`<br>条:`relation_custody` | `skeletal_full_body;sustain_tension_blend;cloak_wind_drive` | `A15;A04;A05;A10` | 沉胯扎步起拔（Enter）→ 随负载质量微调张力的呼吸维持循环（Loop）；须基于全身发力重心偏移制作，法袍与手杖随牵引力线自然应和，严禁 Idle_Loop 机械手肘转角 | 拔起巨石时有明确重心下沉抗衡感；脚掌扎实植地不滑步；松手或断蓝不卡在半空悬臂姿态 |
| `E04` (`atom.E04`) | `P1` / `GS3_rock_actor` | **跨步前推与定向投射动作** | `D_ACTOR_RIG` | `ActorState` → `ActorActionClip` | 必:`cast_lifecycle;anchor_pose`<br>选:`body_custody`<br>条:`contact_settlement` | `skeletal_full_body;cast_beat_markers` | `A15;A01;A03;A09` | 从 E03 掌控姿态顺滑衔接后撤蓄力→前踏送肩发力投出，在 commit_release 帧与 C34.c 刚体脱手加速严丝合缝对齐 | 身体重心前移砸地与石块飞出同拍，彻底消除“人没发力石头自己飞走”的割裂感 |
| `E05` (`atom.E05`) | `P2` / `P2C_core_relation_director` | **扎根承载与高阶仪轨聚势动作** | `D_ACTOR_RIG` | `ActorState;CompressionState` → `ActorActionClip` | 必:`cast_lifecycle`<br>选:`support_pressure;compression_phase`<br>条:`stored_release` | `skeletal_full_body;ritual_breath_loop;cast_beat_markers` | `A04;A06;A12;A14` | 宽步沉身护持与 T3 仰首引天长蓄力（2–4s），随真实负载率或储备进度递增肌肉紧绷感与重心下沉 | T3 仪式庄严沉重、有呼吸起伏；护盾吃重时身体微沉但不伪造承重成功 |
| `E06` (`atom.E06`) | `P1` / `P1_curtain_load` | **主动松手卸力动作** | `D_ACTOR_RIG` | `ActorState` → `ActorActionClip` | 必:`cast_lifecycle`<br>选:`body_custody`<br>条:`relation_custody` | `skeletal_release_blend;custody_hand_release` | `A01;A02;A04;A05;A15` | 响应 request_release 从当前任意引导骨骼姿态平滑混合至收掌卸力，明确传达“施法者主动撤手，实物交还世界” | 混合无骨骼弹跳；角色收手后冰柱/落石脱离原 cast 继续独立存在（G02/J08） |
| `E07` (`atom.E07`) | `P1` / `P1_curtain_load` | **施法受击打断与失手衔接** | `D_ACTOR_RIG` | `ActorState;ContactEvent` → `ActorActionClip` | 必:`cast_lifecycle`<br>选:`contact_settlement`<br>条:`body_custody` | `skeletal_interrupt_blend;recoil_step_back` | `A01;A03;A15` | 受创退步/准入拒止（如 J01 凑不足三石停步）收杖动作，从被打断当帧骨骼姿态即时混合 | 不重播起手帧；此前已结算的近身降温保留，未发出的远端霜浪干脆取消（J03） |
| `E08` (`atom.E08`) | `P1` / `P1_curtain_load` | **收势回正与步态恢复** | `D_ACTOR_RIG` | `ActorState` → `ActorActionClip` | 必:`cast_lifecycle`<br>选:`anchor_pose`<br>条:`body_custody` | `skeletal_recovery_blend;locomotion_phase_sync` | `A01;A03;A15` | 发力后的重心回落、手杖归位与步态相位对齐混合，衔接回常规移动循环 | 恢复窗口节奏清晰可预判，转入移动零滑步 |
| `E09` (`atom.E09`) | `P2` / `P2C_core_relation_director` | **局部命中镜头重感与受控微顿** | `D_SCENE_STAGE` | `ContactEvent;StoredAccountState;SceneEnvironmentState` → `CameraImpulseToken` | 必:`contact_settlement`<br>选:`stored_release`<br>条:`cast_lifecycle` | `camera_shake_token;actor_hitstop_token` | `B02;B01;B06` | 基于真实接触冲量门限的 StyleCameraRig 多令牌仲裁阻尼偏移与局部角色动作微顿（绝不冻结全局物理时钟），带冷却上限防连击晕眩 | 空放零震屏；多块碎石连撞不无限叠加振幅 |
| `E10` (`atom.E10`) | `P2` / `P2C_core_relation_director` | **T3 宏大天象抬镜与平滑归镜** | `D_SCENE_STAGE` | `CompressionState;SceneEnvironmentState` → `CameraRigPoseToken` | 必:`realized_extent`<br>选:`compression_phase;cast_lifecycle`<br>条:`stored_release` | `camera_pitch_token;camera_fov_token` | `A12;A08;B07` | 仅获准 T3 构筑在预兆峰值将俯角从常态 52.5° 非线性抬升至 ~35° 露出破顶夜空天象，多现象令牌加权仲裁，释放/打断后平滑归位 | 抬镜不丢主角与近身敌人读位；半途打断自然回落无硬切 |
| `E11` (`atom.E11`) | `P1` / `GS2_pressure` | **魔法动态主光接管与回落仲裁** | `D_SCENE_STAGE` | `SceneEnvironmentState;ThermalFlameState;CompressionState` → `StageLightToken` | 必:`realized_extent`<br>选:`compression_phase;stored_release`<br>条:`cast_lifecycle` | `stage_key_light_token;color_temperature_weight` | `B01;B05;B06;B08;B12;B13` | StyleLightRig 全局有限灯光令牌仲裁池（按 phenomenon_id 申请与归还，严禁 A 术退出时误清 B 术主光或每原子私自 new OmniLight3D），退场平滑归还冷月光 | 落实卡拉瓦乔明暗对照；多现象并存按强度加权平滑交接主光，零灯光泄漏 |
| `E12` (`atom.E12`) | `P2` / `P2C_core_relation_director` | **环境压暗与幽暗本影预兆** | `D_SCENE_STAGE` | `OpticalPerceptualState;CompressionState;SceneEnvironmentState` → `StageSkyDimmingToken` | 必:`realized_extent`<br>选:`compression_phase;perceptual_channel`<br>条:`cast_lifecycle` | `ambient_sky_dim_token;umbra_lut_weight` | `A12;B07` | 按 phenomenon_id 加权仲裁压低局部环境天光权重与色温偏移（服务 J05 暗月与 T3 日蚀前兆），严格与真实遮蔽 AI 视线的 perceptual_channel 区分权限 | 阴影保持深青靛蓝（#091219–#1c2422）绝不死黑；纯导演压暗不欺骗守卫视线判定 |
| `E13` (`atom.E13`) | `P1` / `GS2_pressure` | **环境气尘与 240Hz 披风风场应和** | `D_ACTOR_RIG;D_SCENE_STAGE` | `FrontState;CompressionState;SceneEnvironmentState` → `ClothAndDustWindField` | 必:`realized_extent`<br>选:`compression_phase`<br>条:`cast_lifecycle` | `cloak_wind_drive;brazier_flame_tilt;ambient_dust_drift;water_wind_shear` | `B06;B07;B03` | 聚合所有活跃现象、气旋/气压锋（A03）与环境气候的局部风矢量（多现象叠加后限幅）同源驱动法师 240Hz 弹簧骨法袍摆动、火盆火苗斜倾、近地浮尘流向以及开阔水域表面风驱毛细波纹（B03，无风归零成镜、含石岸迎风遮蔽）与浮冰漂移 | 向心引力时衣摆与火苗朝核心倒吸（镜 03），向外风切时顺风翻卷，水面波纹方向与强度与披风摆动严格同风源同步，无风区水面与衣摆均保持静稳 |
| `E14` (`atom.E14`) | `P2` / `P2C_core_relation_director` | **全局声场低通压低与寂静遮蔽混音仲裁** | `D_SCENE_STAGE` | `CompressionState;OpticalPerceptualState;SceneEnvironmentState` → `AudioBusDuckingToken` | 必:`realized_extent`<br>选:`perceptual_channel;compression_phase`<br>条:`cast_lifecycle` | `bus_lpf_cutoff_token;silence_zone_attenuation` | `B07;B12` | 基于按 phenomenon_id 隔离的多令牌加权仲裁 S14 环境音频总线低通滤波（引力红移 20 kHz → 480 Hz 压场及 J17 掩响试钟实测衰减） | 并发两术结束其一时不误释放仍在生效的另一术压场（P0-T02）；穿过寂静区的钟声按真实路径衰减（J17） |
| `E15` (`atom.E15`) | `P2` / `P2C_core_relation_director` | **仪式三段声学节律与余韵** | `D_SCENE_STAGE` | `ActorState;ContactEvent;StoredAccountState` → `AudioStemCue` | 必:`realized_extent`<br>选:`cast_lifecycle;contact_settlement;stored_release`<br>条:`relation_custody` | `audio_voice_lease;charge_impact_tail_stems` | `B01;B02;B03;B04;B05;B06;B11;B13;B14` | 16 路带 lease_id/generation 隔离的预热音频池按「蓄力抽空 → 真实交付冲击 → 空间混响余韵」三层编排，严格从所属 B 表现包抽取物理声纹 | 空放与半途打断绝不误播命中冲击声；零运行时音频流重分配；旧槽延迟事件不污染复用的新声道（P0-T04） |
| `E16` (`atom.E16`) | `P2` / `P2C_core_relation_director` | **移动中引导的上下半身分离动作** | `D_ACTOR_RIG` | `ActorState;RigidCustodyState` → `ActorLayeredLocomotion` | 必:`cast_lifecycle;body_custody`<br>选:`relation_custody`<br>条:`anchor_pose` | `upper_body_mask_pose;lower_body_gait_phase` | `E01;E03` | AnimationTree 骨盆以上叠加全身动捕/精修引导姿态，骨盆以下保持真实移步相位与脚掌植地，支持边走位边牵引锚珠或浮石（A04） | 移动引导时腰胯过渡自然、脚步零滑步，受击或松手可随时无缝退出 |
| `E17` (`atom.E17`) | `P1` / `GS3_rock_actor` | **承受者定向受击倾侧与滑退** | `D_ACTOR_RIG` | `ContactEvent;ActorState` → `ReceiverHitReactClip` | 必:`contact_settlement`<br>选:`body_custody`<br>条:`realized_extent` | `directional_torso_recoil;foot_slide_brake;dust_kick` | `B02;B01;B06;B03;B04` | 承受者（StoneKnight 等活体宿主）受击力学反馈——读取真实 contact_settlement.impulse_Ns 与入射法向，驱动上半身顺冲量方向折腰卸力、持盾格挡震颤及脚底擦地滑退（配 D01） | 用承受者的身体重量兑现魔法力量感！轻擦微晃、重砸深退，方向与飞石/弧刃来向 100% 一致，绝不播死板无方向通用受击 |
| `E18` (`atom.E18`) | `P1` / `GS3_rock_actor` | **承受者高冲量韧性失衡与跪地硬直** | `D_ACTOR_RIG` | `ContactEvent;ActorState` → `ReceiverPoiseBreakClip` | 必:`contact_settlement`<br>选:`cast_lifecycle`<br>条:`body_custody` | `poise_break_kneel;recovery_heave_pose` | `B02;B01;B06` | 当累积或单次真实冲量击穿承受者韧性阈值时触发重甲失衡单膝砸地（poise_break）→ 沉重撑剑起身窗口，彻底替换旧版 Idle_Loop 手 K 下跪曲线 | 膝盖与巨剑砸地有沉重物理顿挫感与石响（D07），暴露清晰可读的慢拍战术追击窗口 |
| `E19` (`atom.E19`) | `P2` / `P2C_core_relation_director` | **承受者重压、寒霜与厚泥阻滞步态** | `D_ACTOR_RIG` | `FlowState;PhaseState;CompressionState;ActorState` → `ReceiverHindranceGait` | 必:`realized_extent`<br>选:`surface_deposit;phase_fraction`<br>条:`contact_settlement` | `hindrance_gait_blend;heavy_sink_ik;mud_pull_drag` | `B04;B01;B07` | 源无关通用：读取真实世界局部物理厚度与状态——极薄霜皮引起脚底微滑不碎，薄渠冰直接踩穿落水（联动 C10），厚坚冰打滑但稳稳承重，厚泥潭（D05）按真实 h_mud 深度触发沉腰拔腿阻滞，超重压场（A08）触发沉膝踉跄 | 只响应世界账本真实物理阻力/摩擦变化，绝不因为脚下贴了一张视觉贴花就假装减速 |

---

## 第 4 章 · 质量导向的艺术生产与反「程序员美术」准则

### 4.1 禁止未打磨临时占位物，同时保护程序化艺术创作自由

之前出现廉价画面的根源，不是“用了程序或代码”，而是**把未经艺术设计、未经独立打磨、没有过审美门禁的临时程序拼凑物（如原生立方体/球体、静态拼块按百分比开关 `.visible`、全员 `0.46s` 缩放、`Idle_Loop` 叠加 5 根骨头机械曲线）直接当成正式成品交付**。本蓝图确立**质量导向而非单一工艺教条**：

1. **几何与连续厚度载体**：静态粗倒角主体、石甲/法师服装等适合离线雕刻打磨的资产优先走 **Blender 离线建模 + 顶点色/断面槽**；空间水面枝晶蔓延与局部冰厚场（`A13+C20`）、连续晶体凝结与破土晶簇（`C01`）、脆性随机裂纹（`C10`）、电弧分支（`C28`）、藤蔓连续抽长增粗（`C33`）与样条流体表面（`A02/A10`）**显式允许并鼓励采用高质量程序化艺术（连续高度/厚度场网格、SDF/细分着色器、数学扫掠与物理场变形）**——唯一裁决标准是必须单独通过 `Gate A`（去色、关 Glow、三机位与厚度连续梯度可读）与人工审美签字。
2. **角色与承受者动画（`E01–08, E16–19`）**：严禁再用代码脚本在 `Idle_Loop` 上手搓几条机械旋转角冒充发力动作；正式动作可通过 **Mixamo/动捕重心修正** 或 **专业动画师/Cascadeur 风格化手 K（如夸张蓄力停顿与魔法鞭打传导）** 制作，须经全身重心、肩胯反扭与落地制动审片签字。
3. **流体、火焰与体积贴图**：离线 Mantaflow/Cycles 序列帧烘焙与实时受控程序流动扰动（Advection/Curl）**并重允许**，严禁把未经通道校色的原始生图直接塞进法线或 Flowmap。

### 4.2 原子知识卡与四道门禁（Gate A–D）

每张原子知识卡包含 `canonical_id`、`sub_atoms`、`accepts_state_kind`、`produces_visual_kind`、`required/optional/conditional_readouts`、`visual_lanes` 与双轨状态字段（`candidate -> art_approved / world_integrated -> production_ready`）。门禁包含：`Gate A（去色/去Glow 盲读与负责人签字）`、`Gate B（任意连续时间/通量截断、容器满池与存量耗尽封顶连续性 + 源无关复用 + 复播首帧干净）`、`Gate C（WorldLaw 实景回执与 0 mg 守恒）`、`Gate D（M6 性能与陌生组合）`。

---

## 第 5 章 · `Atomic Studio` 最小实用工坊演进原则

复用[现有 AtomicStudio](../../../game/art_lab/atomic_studio/IceAtomStudio.tscn) 和[七种检视模式](../../../game/README.md)。下一轮先在模式 4 隔离同一条流，复用相机接口切换机位。每个机位内先审白模，过关后再看参考光、去色与关辉光的同机位对照。

后续按单件需要补齐触发源选择、预览与世界读数标识、连续拖动、任意时刻截断、满载与耗尽。`AssetViewer / MediumBench / ActorBench / ab_atoms` 已撤下。禁止在 GS1–GS4 验证前建设全库通用编辑器或新组合框架。

---

## 第 6 章 · Apple M6 1080p Metal 性能预算与资源口径校准

沿用目标：**Apple M6 原生 1080p Forward+ Metal，目标中位 ≤ `14.7 ms`、红线 P95 ≤ `16.6 ms`（60 FPS），战斗峰值显存 ≤ `600 MiB`**。

1. **精确定义“零分配”口吻**：测试断言 `new_expensive_resources_during_cast == 0` 精确指 **现象运行与维持期间不得动态创建昂贵的 `Node / Mesh / ArrayMesh / ShaderMaterial / CollisionShape3D / OmniLight3D / 渲染管线` 对象**（即无新增池槽分配与无即时管线编译尖峰），不虚称 GDScript 栈帧或微小值字典绝对零内存分配。
2. **超越池容量计数的真帧时门禁（`P0-T09`）**：预热仅加载区域所需变体，每次验证均须报告实际 **CPU / GPU 帧时分布（P50 / P95 / P99 / Max 最长帧）与真实池 miss 降级回退验证（`P0-T08`）**，消除历史 `gravity_horizon_ritual` 碎块激活的 `34.36 ms` 长帧尖峰。
