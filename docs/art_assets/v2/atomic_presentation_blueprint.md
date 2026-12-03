# Magic 3D · 第一性原理原子化魔法演出工程总蓝图（`v2.0` 候选定稿）

> 状态：**第一性原理工程总纲（待审定后按 `P0` 启动；未改仓库运行代码）**｜代码基线：`feat/world-assembly-0.1 @ a6cd63a5370931c3b07a650974028b172de34f54`  
> 配套索引：[v2 总入口](README.md) · [100 项资产表](registry_v2.csv) · [52 词 × 47 题覆蓋证明](corpus_coverage_matrix.md) · [分期工程路线图](execution_roadmap.md)

---

## 第 0 章 · 决策总纲与体系规模

本蓝图从**魔法现象存在论、Shared World 物理因果律、`v0.5` 语义体系、高审美资产制作工艺**四个第一性原理原点出发，彻底解决先前表现层「拿几何外形充当现象、拿调色板换色冒充介质、拿对象池统一 `0.46s` 缩放充当解体、拿脚本手搓骨骼曲线替代动作、用单法术串行锁堵死多现象并存」的结构性错位。

1. **精炼受控规模：100 个可制作、可独立验货的原子单位**（[registry_v2.csv](registry_v2.csv)）
   - **A · 空间载体与宿主域母体（16 项）**
   - **B · 感性表现包（15 项）**
   - **C · 动态演出原子（36 项 — 艺术研发绝对中心）**
   - **D · 世界事件与持久留存反馈（14 项）**
   - **E · 施法者/承受者身体力学与宏观导演（19 项）**
   - 底层共享时间曲线（`C01–C12`）、运动控制模式（`M01–M20`）、音频总线（`S14`）与对象池归入**工程基础设施**，不再与重工美术原子混算台账。
2. **分期收敛分布（严防铺摊子）**
   - **`P1`（45 项）**：其中 **`P1-GS` 四组黄金样板共 37 项**（`GS1_ice=9`, `GS2_pressure=8`, `GS3_rock_actor=9`, `GS4_water_mud=11`）先逐组定标由负责人签字，通过后补齐 **`P1_curtain_load=8`**。
   - **`P2`（43 项）**：`P2A_optics_fire=14`、`P2B_flow_join=9`、`P2C_core_relation_director=20`。
   - **`P3`（12 项）**：`P3_multiphase_net_gate=12`（熔岩结壳裂芯、雷霆导电网络、草木汲水生发、双端条件门径）。
3. **完备性第一性原理验证（[corpus_coverage_matrix.md](corpus_coverage_matrix.md)）**
   - 100% 映射已封存的 **`lexicon_v1.json` 全部 52 词**（30 始源 + 22 派生）；
   - 100% 覆盖并兑现 **`corpus_v1.json` 全部 47 题自然语料**（`J01–J20 / T01–T18 / A01–A09`）的反事实境界；
   - 100% 纠偏并接管现存 **`magic_dag_v0_5/admitted_dags/` 全部 21 份准入 DAG**。

| 库 | 总量 | P1（含 GS1–4） | P2 | P3 | 职责定位（禁止越权） |
|---|---:|---:|---:|---:|---|
| **A · 空间载体与宿主域** | **16** | 8 | 7 | 1 | 空间拓扑与碰撞匹配母体，决定物体以何种三维结构占有或附着空间 |
| **B · 感性表现包** | **15** | 5 | 6 | 4 | 质材与场域的感官包（厚涂外表/断面、流纹折射、折光吸光与实录声纹） |
| **C · 动态演出原子** | **36** | 14 | 17 | 5 | **研发核心**：回答“怎么产生、怎么演进、如何传载、受阻或失去支撑怎么终止” |
| **D · 世界事件与留存** | **14** | 9 | 3 | 2 | 只读消费一次性接触事件与持续沉积记录，严格遵循 `0 mg` 守恒 |
| **E · 身体力学与导演** | **19** | 9 | 10 | 0 | 施法者/承受者全身动捕物理动作（`E01–08, E16–19`）与全局相机/主光/混音令牌仲裁（`E09–15`） |
| **合计** | **100** | **45** | **43** | **12** | 全部条目当前状态统一标为 `candidate`，唯负责人实机/工坊签字可升 `signed` |

---

## 第 1 章 · 第一性原理：现象存在论与五库正交边界

### 1.1 先于编号和引擎的七个元问题

任何一次魔法现象在世界上出现，演出系统必须首先依据世界权威读数回答以下七个问题，而不是查询技能名：

1. **它以何种存在方式落地？**（离散实体块 / 连续有界流体 / 非实体传播前沿 / 空间场域透镜 / 分支网络 / 外术关系句柄 / 感知通道 / 条件门径）
2. **它依托什么空间域占据世界？**（11 类规范空间域 `D_*` 之一，禁止把所有形态强压缩成一张 UV 弧片）
3. **它如何一步步成立？**（晶体按实有体积逐块锁定、清水低粘涌入、泥浆高粘拱起、火焰择薪燃起，还是光学沿缘亮起）
4. **维持期内其内部动势如何？**（抗重力沉坠呼吸悬停 `C34`、受风偏折 `C14`、压实序参量 `C18` 还是载荷挠曲 `C24`）
5. **遭遇外物或半途打断时如何响应？**（25%/55%/85% 精确留存已成立部分、局部绕柱阻断只退单段、高载才裂 `C10`、承重才报警 `D11`）
6. **维持条件或支撑解除后如何终结？**（实物体脱控交还 Jolt `C09`、流体破面坠流/坍塌 `C07/C08`、压力局部涡散 `C06`、关系断绝丝灭而石留 `C30`）
7. **它退场之后，世界还剩下什么？**（真实碎块、冰桥、厚泥滩、湿膜、焦痕、失灵石柱空壳）

### 1.2 复合相在 `v0.5` 52 词词库中的严格本体论落位

已封存词库 [lexicon_and_corpus_v1.md](../../v0.5/lexicon_and_corpus_v1.md) 共设 52 词，其中名物与相态 11 词（`rock / water / ice / fire / mist / metal / wood / earth` + `frost / vapor / thunder`）。为兼顾词库纯洁性与真实物理流变美学，规定两条映射铁律：
- **泥浆（`B04 / C03 / C08 / D04 / D05`）**：不是第 53 个孤立元素词，而是世界中**「流水（`water`）+ 尘土（`earth`）」双词复合高粘屈服相，或废城既有的泥沼地形宿主**。在 `P1`（`GS4`）先于 `Atomic Studio` 样本模式与清水 `B03/C02/C07` 开展高粘 vs 低粘去色盲测；世界侧的 `ViscoplasticMudProxy` 在 `P2B` 补齐后升格 `world_pass`。
- **熔岩 / 高温浆体（`B12 / C22 / C23`）**：对应**「岩石 + 灼热/压缩升温（`compression_phase` 进入 `molten_reactor`）」**的多相壳芯态，在 `P3` 完整验证结壳与撕裂露芯。

### 1.3 权威唯一性与继承的美学宪章

| 问题域 | 唯一权威系统 | 演出允许作为 | 绝对禁止越权 |
|---|---|---|---|
| **存在、质量、位置、控制归属** | `WorldLaw` / `WorldLedger` / Jolt | 只读快照读取、运动惯性视觉近似 | 修改质量、发行新物理刚体、偷改碰撞半径 |
| **当前形态与局部失稳** | `PhenomenonReadout` + 相容 `PresentationPlan` | 按事实状态挑选/切换相容 `A/B/C/D` | 根据法术名分支猜特效、在下游给上游偷染介质 |
| **厚涂审美、节奏与明暗对比** | [visual_style_spec_v0.md](../../v0.4/visual_style_spec_v0.md) | 粗倒角剪影、卡拉瓦乔冷青/靛蓝暗部（`#091219–#1c2422`）+ 魔法唯一强光 | 拿 Glow/粒子堆量遮盖劣质几何、非光学整体缩没 |
| **池化租约与回收时机** | `SpellStage` + `FormCarrierPool` | 视觉尾迹结算后重置并回收纯视觉槽位 | **对象池擅自触发 `0.46s` 缩放或删除真实世界实体** |

---

## 第 2 章 · 运行时工程架构（`a6cd63a` 无损演进）

```text
  AdmittedRecipe (magic_dag_v0_5 JSON，离线编译器与 ClauseLinker 唯一产物)
        │
        ▼
  DAGProcessRunner ── WorldLedger (整数 mg 守恒) + Jolt 3D + 世代句柄
        │  [只读、递归冻结快照与递增 event_id]
        ▼
  SpellReadoutBus (PhenomenonReadout: 公共头 + 分型状态 + 真实变更事件)
        │
        ▼
  PresentationPlan (DslSpellAdapter 按节点/主体/机制规则匹配，严禁法术名特判)
        │
        ▼
  Multi-Phenomenon SpellStage  [按 phenomenon_id + generation + domain_id 索引并存]
     ├── Track C: 原子状态机（bind / sample / capture_visual / transition / settle）
     ├── Track D: 一次性接触与持久留存反馈（同 event_id 防重）
     └── Track E: 全身动捕主时钟 + 全局导演令牌仲裁（镜头/主光/S14 混音）
```

### 2.1 P0 核心解耦：拆除舞台单法术锁与池化伪退场

1. **多现象并存舞台（`spell_stage.gd`）**：废除 `cast_active: bool` 串行门锁。同一中庭内允许一道冻结留存的冰柱（现象 1）、一滩厚泥沉积（现象 2）与新挥出的气压弧刃（现象 3）及接力牵引出的碎块（现象 4）同时独立推进，彼此互不阻塞、互不误删。
2. **废除统一缩放与上游染色**：彻底删除 `FormCarrierPool.retire()` 的 `0.46s` 全局 `0.001` 缩放与 `DslSpellAdapter._tint_impact_carriers()`。上游压力波始终按空气前沿（`A03+B06`）演进，仅可在预设明示时附加克制冷/暖预兆边；真正热/冰效果严格在下游节点命中且世界结算成立后由下游轨道独立开启。

### 2.2 现象公共头与分型只读快照契约（扩展 `SpellReadoutBus`）

保持已有 `SpellReadoutBus` 递归 `make_read_only()` 值树规范与 SI 整数质量单位（`mg`）、世界 tick 时钟不变：

- **统一公共头**：`phenomenon_id`、`generation`、`tick`、`sequence`、`event_id`、`cast_id?`、`process_id?`、`subject_id?`、`domain_id`、`pose`、`bounds`。
- **直接复用的 12 项既有读数**：`anchor_pose`, `realized_extent`, `support_pressure`, `compression_phase`, `structural_detach`, `stored_release`, `phase_fraction`, `comminution_stream`, `cast_lifecycle`, `body_custody`, `contact_settlement`, `conduction_pulse`。
- **按 Stage 增量扩展的 6 项只读投影**：
  - `flow_transfer`（`P1 GS4 / P2B`）：局部流量 `mg/s`、流向、截面积、支路岔口端口 ID；
  - `surface_deposit`（`P1 GS4 / P2B`）：接收面 ID、当前沉积质量 `mg`、估算物理厚度、阻滞系数；
  - `joint_seam_state`（`P1 / P2B`）：对齐断面 `seam_id` 列表、咬合态（悬空未接实/已咬合/单缝拆离）；
  - `relation_custody`（`P1 GS3 / P2C`）：宿主 `world_id` 世代号、控制者权限、游走 `Knot` 实位、沉默抑制状态；
  - `perceptual_channel`（`P2A`）：视觉/声学路径有效通断向量、实影关闭标签（幻象）、地脉震动触发帧；
  - `gate_aperture`（`P3`）：双端门框位姿、出口净空 bool、条件过滤标签（如仅放行自由液态）。

### 2.3 11 类规范空间拓扑域与 UV/碰撞隔离

| 空间域 ID | 数学与物理约定 | 碰撞与 UV 约束 | 典型归属 |
|---|---|---|---|
| `D_PATH_ARC` | 弧长 `s`、局部横截面 `v`、深度 `w` | 支持多段不连续切片（绕柱断开） | `A01/A02/A03/A10` |
| `D_SURFACE_CURTAIN` | 曲面域 `(u,v)`、法向、孔洞掩码 | 受载扰动不越出真实支点界 | `A04/A05/A06` |
| `D_CLOSED_RING` | 周期角坐标 `theta ∈ [0,2π)` 与径向 `r` | `0/2π` 接缝无缝闭合，严禁拿开放弧强拉 | `A07` |
| `D_VOLUME_CORE` | 有限三维体积中心、有效包络半径 | 非实体包络绝对禁止注册物理碰撞体 | `A08/A09/A12` |
| `D_SOLID_CHUNKS` | 预切 `chunk_id` 列表与截面槽位 | **按前端 `s` 离散切换独立 `CollisionShape3D.disabled`，严禁缩放碰撞体** | `A01/A04/A08` |
| `D_HOST_RIGID_EDGE` | 真实 `WorldRecord` 刚体/器物表面与棱边或 `Knot` | 100% 保留原体碰撞与轮廓，不替换假模型 | `A15` |
| `D_BRANCH_GRAPH` | 显式 `(node_id, edge_id)` 与有向边激活掩码 | 仅按连通边绘制，断口之后零伪造 | `A11` |
| `D_TERRAIN_PATCH` | 真实地板/水渠/墙面接收局部坐标 | `A13` 水面从液面自上而下凝结；薄膜贴花不顶替厚泥网格 | `A13/A14` |
| `D_PORTAL_FRAME` | 双端门框空间变换与净空采样矩阵 | 堵死状态下呈阻断栅纹 | `A16` |
| `D_ACTOR_RIG` | `SkeletonProfileHumanoid` + 240Hz 弹簧衣摆 | 动画片段作主时钟发五节拍信号，严禁逆写物理 | `E01–08, E16–19` |
| `D_SCENE_STAGE` | 相机、共享主光、环境雾与 `S14` 总线令牌 | 按强度与主次加权仲裁，禁止单法术独占销毁全局 | `E09–E15` |

> **UV 隔离规则**：静态与模块化建筑使用 `UV2` 供 `LightmapGI` 烘焙；法术载体禁用自动覆盖 `UV2`，运动流纹与腐蚀遮罩使用 `UV0/UV1` 与顶点色 `R/G/B` 通道，在 `Blender → glTF → Godot` 导入期做固定校验。

### 2.4 五接口状态接续与粒子/物理保尾法则

所有 `C` 原子实现遵守同一语义生命周期接口（不强求继承同一巨大基类）：
1. **`bind(readout, carrier, pack, preset)`**：核验空间域与表现包相容性，锁定图形/声学租约；
2. **`sample(readout, alpha, art_clock)`**：只读采样世界快照更新独立 `VisualState`（形变权重、纹理相位、局部遮罩），世界 tick 与视觉插值分离；
3. **`capture_visual()`**：导出当前连续可见快照（前沿 `s`、各片段遮罩、流纹相位、已发射粒子句柄），确保转场不回弹第 0 帧；
4. **`transition(event, before_snap, after_snap, visual_snap, domain)`**：仅接管发生事件的通道（未受影响分段保持 `C0/C1` 连续，真实断裂/撞击允许物理突变）；
5. **`settle(ownership, lease_token)`**：若视觉尾迹尚未散尽则停止新增发射并等待余寿自然结束（GPU 粒子历史依赖），清零状态后安全归还槽位；持久世界对象只解绑控制环，绝不删除。

---

## 第 3 章 · 五库 100 项原子体系完整规范目录

### 3.1 Library `A` · 空间载体与宿主域母体（16 项）

| ID | 期别 | 批次 | 名称 | 空间域 | 只读世界读数 | 相容包/载体 | 具体技术实现（禁止程序员美术） | 单件验收与反事实红线 |
|---|---|---|---|---|---|---|---|---|
| `A01` | `P1` | `GS1_ice` | **闭合固体弧面** | `D_PATH_ARC;D_SOLID_CHUNKS` | `realized_extent;structural_detach;body_custody` | `B01;B02;B10;B11` | Blender 离线粗倒角闭合厚弧刃 .glb（外表/断面双材质槽、曲率/AO 顶点色），5–9 块预切凸包与独立 CollisionShape3D，按前沿 s 离散启停 disabled，严禁运行时缩放碰撞体 | 三机位轮廓有厚度；55% 打断只显形并激活已成立块；可整体脱控坠落或高载真裂 |
| `A02` | `P1` | `GS4_water_mud` | **有厚度的连续流体弧面** | `D_PATH_ARC` | `realized_extent;flow_transfer` | `B03;B04;B12` | Blender 有厚度双侧流面母体 .glb + 固定容量截面形变（水薄收尖、泥厚圆钝两档截面预设），主体运动与表面流纹 UV 解耦 | 关 Glow 与去色可读液体截面厚度；水拉丝与泥钝边明显区分；停供不跨空连出假物料 |
| `A03` | `P1` | `GS2_pressure` | **开放传播前沿** | `D_PATH_ARC` | `realized_extent;contact_settlement` | `B06;B01;B07;B08` | 返修 F03_arc_blade 双层折光壳与气雾层网格，保留分段地址 front_segments，彻底剥离写死的银青色（jade）与全局缩放退场 | 撞柱仅被挡分段断开涡散，开放段继续传播；无固体厚度假象 |
| `A04` | `P1` | `P1_curtain_load` | **闭合固体板/桥/盾块母体** | `D_SURFACE_CURTAIN;D_SOLID_CHUNKS` | `realized_extent;support_pressure;structural_detach;joint_seam_state` | `B01;B02;B10;B11;B15` | Blender 离线粗倒角板块/立柱/桥板套件 .glb（独立凸包、外表面与粗糙断面槽、咬合接缝地址），覆盖冰墙/冰柱（J08）、石桥（J09/T02）、拼合石盾（T06） | 真实挡物与承重行人；向上生长遇顶板即停（J08）；局部破开只露真实缺口 |
| `A05` | `P1` | `P1_curtain_load` | **连续流体幕/分水壁** | `D_SURFACE_CURTAIN` | `realized_extent;flow_transfer;phase_fraction` | `B03;B04` | 固定拓扑双面有厚度流体幕 .glb，顶/底边与局部网格高度按真实水量采样，支持鼓胀、下垂及左右分水立壁（J10） | 水幕拉长透光、泥幕厚重成团；撤去支撑后体积守恒倒灌或坍落，不凭空蒸发 |
| `A06` | `P1` | `P1_curtain_load` | **开放薄层幕/护盾片** | `D_SURFACE_CURTAIN` | `realized_extent;support_pressure;stored_release` | `B07;B08;B06` | 返修 F08_open_veil 薄膜与单槽浮盾片网格，剥离强制材质与 0.46s 缩放退场；局部孔洞掩码与受载挠曲 ShapeKey 分离；支持多槽独立实例化（J02/T01） | 单面护盾崩碎不影响邻槽余力（J02）；纯遮光幕受撞不冒承载裂纹 |
| `A07` | `P2` | `P2A_optics_fire` | **闭合环形前沿** | `D_CLOSED_RING` | `realized_extent;perceptual_channel` | `B06;B07;B08;B14` | 返修 F04_wave 周期角坐标闭合环网格（无缝 UV wrap），支持分段遮挡掩码，供径向气压波与声学/地脉感应波纹（J17/T13）复用 | 0/2π 接缝连续无撕裂；受墙柱阻挡处精确留缺口，严禁拿开放弧硬拉闭环 |
| `A08` | `P2` | `P2C_core_relation_director` | **闭合固体核/聚合块体** | `D_VOLUME_CORE;D_SOLID_CHUNKS` | `compression_phase;structural_detach;body_custody` | `B02;B01;B11;B12` | Blender 离线多面体粗倒角岩核/压缩核 .glb（含多档体量剪影与可剥离外层凸包块），消除程序化完美光滑圆球感 | 暗部有明确切面体积；凝核体量严格对应实际到场石料质量（A07） |
| `A09` | `P2` | `P2A_optics_fire` | **连续流体/浆体团核** | `D_VOLUME_CORE` | `realized_extent;flow_transfer;compression_phase` | `B03;B04;B05;B12` | 有厚度封闭变形团核 .glb（内置行进拖曳、表面翻涌与液团桥接 ShapeKey），承载缓行火团（J04）、水球与高温熔融核 | 水团、泥团、火团去色后剪影与表面节奏可辨；无凭空缩放消失 |
| `A10` | `P2` | `P2B_flow_join` | **路径流带与旋柱母体** | `D_PATH_ARC;D_VOLUME_CORE` | `realized_extent;flow_transfer` | `B03;B04;B06;B05` | 预分配有限样条扫掠截面网格（Rotation-Minimizing Frame 防翻转）+ 竖向旋涡风柱桶体母体（J07），支持岔口双支路独立显隐（T12） | 急弯无截面翻转；风柱正/逆旋与升力开关可读（J07）；岔口改道不隔空拽回前锋水流（T12） |
| `A11` | `P2` | `P2B_flow_join` | **分支网络与韧网载体** | `D_BRANCH_GRAPH` | `conduction_pulse;joint_seam_state;relation_custody` | `B15;B13;B10;B14` | 按显式 (node_id, edge_id) 驱动的分段管束/丝线实例池与锚点接缝扣件，通用于墙柱黏网（J11）、地砖铜槽电弧（J06/T09）、顺墙古藤（J20）及中继脉络（J18） | 烧断两根主丝或砸断铜条后仅对应 edge_id 断开，其余支路保持原锚点，绝不画不存在的跨空连线 |
| `A12` | `P2` | `P2A_optics_fire` | **有限空间包络与场域透镜** | `D_VOLUME_CORE` | `realized_extent;compression_phase;perceptual_channel` | `B07;B09;B05;B14` | 深度安全（Depth-fade + 背面体积采样）的球/柱/穹包络代理网格，不生成物理碰撞，承载幽暗黑月本影（J05）、沉默界域（J15）、浓雾区（T13）、引力透镜与寂静罩（J17） | 相机穿入包络边界无硬切闪烁；内外双层梯度清晰（A08）；非实体包络绝不挡刚体 |
| `A13` | `P1` | `GS1_ice` | **贴地接收面与水渠表层 Patch** | `D_TERRAIN_PATCH` | `phase_fraction;surface_deposit;flow_transfer` | `B01;B03;B04;B10` | 分两档实现——① 水渠液面/冻结层：具备真实顶面晶棱起伏与厚度的分段水线板（替代旧版“水底浮起方块”）；② 地面接收面：薄膜湿痕/焦痕用深度投影贴花，厚泥沉积（D05）用带真实高度位移的地形贴合网格 | 跨台阶贴合不穿帮；水渠结冰自液面向下凝结而非水底长方块；湿膜与厚泥在剪影厚度上不可混同 |
| `A14` | `P2` | `P2C_core_relation_director` | **地面与立面仪式刻纹载体** | `D_TERRAIN_PATCH;D_HOST_RIGID_EDGE` | `cast_lifecycle;stored_release;relation_custody` | `B14;B08;B07` | 返修 F16_sigil 几何刻线与接收面裁切投影，支持铺于地面（A03/A09 界域线、T18 局部时序钟盘）及贴合石柱/封存瓮立面（J14/T10 水位刻线、T08 水火双槽） | 庄严金石刻线，严禁廉价霓虹魔法阵；预警边界与实际生效界域用不同线型；石柱崩毁时刻纹随宿主同步消亡（J14） |
| `A15` | `P1` | `GS3_rock_actor` | **现存刚体/器物宿主包覆与锚珠载体** | `D_HOST_RIGID_EDGE` | `body_custody;relation_custody;structural_detach` | `B02;B01;B10;B11;B14;B15` | ① 针对真实 WorldRecord 石块、铁环、木偶、石台、武器的非破坏性局部包围盒/棱边采样插槽（绝不替换原物网格与碰撞体，供近身刃锋凝霜 J03、受控牵引丝与接缝挂接）；② 独立离线雕刻的金石质 Knot 锚珠实体网格（升级 H07_anchor） | 保留原石/铁环/木偶真实轮廓与物理碰撞（J12 铁环卡门槛不穿墙）；锚珠销毁时跟随关系立即解除（A04） |
| `A16` | `P3` | `P3_multiphase_net_gate` | **双端门框与净空截面载体** | `D_PORTAL_FRAME` | `gate_aperture;perceptual_channel` | `B07;B14;B03` | 成对立式石刻门框边界网格 + 门内净空审验膜面（区分「对岸净空可通行」、「出口被巨石堵死锁定 J19」与「选择性液态放行/刚体阻拦膜 T17」） | 不做廉价科幻虫洞漩涡；对岸堵死时门膜呈现明确阻断栅纹且拒绝跨越；瓦壶被挡而倾倒散水穿膜可读（T17） |

### 3.2 Library `B` · 感性表现包（15 项）

| ID | 期别 | 批次 | 名称 | 空间域 | 只读世界读数 | 相容包/载体 | 具体技术实现（禁止程序员美术） | 单件验收与反事实红线 |
|---|---|---|---|---|---|---|---|---|
| `B01` | `P1` | `GS1_ice` | **寒冰与霜结表现包** | `D_SOLID_CHUNKS;D_PATH_ARC;D_SURFACE_CURTAIN;D_TERRAIN_PATCH;D_HOST_RIGID_EDGE` | `phase_fraction;structural_detach` | `A01;A03;A04;A13;A15` | 厚涂冷青白（#d2fafd / #59aab5）半透吸收晶体 Shader、内裂隙视差、锐利劈裂断面材质与 Sonniss 实录冰裂/刮擦分层声纹（涵盖 ice 寒冰 与 frost 霜结） | 去色与关 Glow 下仍凭锐利切面、高光硬边与内裂纹读出坚硬冷晶，严禁做成半透明蓝雾 |
| `B02` | `P1` | `GS3_rock_actor` | **岩石与砂砾表现包** | `D_SOLID_CHUNKS;D_HOST_RIGID_EDGE;D_VOLUME_CORE;D_SURFACE_CURTAIN` | `body_custody;structural_detach` | `A15;A01;A04;A08` | 对齐中庭色板（#1e2d30–#94b4bd）的手绘厚涂石皮、粗糙颗粒新劈断面（cleaved_stone）、磨损骨白棱边与沉重石材闷响/摩擦声纹（涵盖 rock 岩石 与 earth 尘土） | 灰度下与 B01 寒冰瞬间可辨，沉实哑光无塑料高光；新劈断面与风化外表反差清晰 |
| `B03` | `P1` | `GS4_water_mud` | **清水表现包** | `D_PATH_ARC;D_SURFACE_CURTAIN;D_VOLUME_CORE;D_TERRAIN_PATCH` | `flow_transfer;phase_fraction` | `A02;A05;A09;A10;A13;A16` | 深度安全折射、Beer-Lambert 厚度吸收（薄缘清透、厚处暗青 #0d2930）、高光弯月面、细丝水纹图集与清脆水花/奔流声纹（对应 water 流水） | 关 Glow 下薄缘透明、厚处有液体体积；去色后凭清亮镜面高光与细流丝与泥浆严格区分 |
| `B04` | `P1` | `GS4_water_mud` | **泥浆表现包（水土复合高粘相）** | `D_PATH_ARC;D_SURFACE_CURTAIN;D_VOLUME_CORE;D_TERRAIN_PATCH` | `flow_transfer;surface_deposit` | `A02;A05;A09;A10;A13` | 本体论定位于 流水 + 尘土 复合相或环境泥沼宿主；不透明湿泥底色、油画团块法线、局部湿亮水膜与哑光土粒混合、挂壁遮罩及低频沉闷泥泞声纹 | 绝不靠涂棕色区分清水——去色灰度盲读下必须凭钝厚边缘、团聚褶皱与慢速湿高光与 B03 区分率 ≥80% |
| `B05` | `P2` | `P2A_optics_fire` | **火焰与炽热表现包** | `D_VOLUME_CORE;D_SURFACE_CURTAIN;D_HOST_RIGID_EDGE` | `realized_extent;stored_release` | `A09;A12;A06;A10;A15` | 离线 Mantaflow 灰阶密度序列帧 + 黑体梯度色板（焰芯亮暖白→外舌琥珀橙红→暗烟缘）、局部热折光微扰与燃烧爆裂循环音（涵盖 fire 火焰 与 heat 灼热） | 有明确升腾层次与明暗块面，严禁做成单张涂橙色的发光面片 |
| `B06` | `P1` | `GS2_pressure` | **空气压力与旋风表现包** | `D_PATH_ARC;D_CLOSED_RING;D_VOLUME_CORE` | `realized_extent;contact_settlement` | `A03;A07;A10;A06` | 深度安全屏幕折光偏移、非自发光切向压缩流丝（烘焙灰阶气雾图集）、仅在近地/受扰处卷起微尘，配冷冽破空风切声纹 | 无假固体外壳、无残余青玉色、空放不凭空冒火花；在明暗对照石墙前折光与气纹清晰可读 |
| `B07` | `P2` | `P2A_optics_fire` | **折光、幽暗与寂静场表现包** | `D_VOLUME_CORE;D_SURFACE_CURTAIN;D_PATH_ARC;D_PORTAL_FRAME` | `realized_extent;compression_phase;perceptual_channel` | `A12;A06;A03;A07;A16` | 非发光光学折射薄壳、吞没浮光的深紫黑冷银边幽暗本影（#120b20 / #6d5ce8，对应 umbra 幽暗）及消音静止空气微纹（对应 conceal 遮蔽 声路） | 暗部深邃但不死黑；纯光学/寂静场不附带物理刚体碰撞，与引力核心严格区分 |
| `B08` | `P2` | `P2A_optics_fire` | **辉光护持与虚影表现包** | `D_SURFACE_CURTAIN;D_PATH_ARC;D_HOST_RIGID_EDGE` | `realized_extent;support_pressure;perceptual_channel` | `A06;A03;A07;A14;A15` | 淡金/冷银庄严辉线、手绘笔触感半透护盾膜，以及强制关闭投影（cast_shadow = SHADOW_CASTING_SETTING_OFF）的织光幻象材质（对应 shield 光盾与 illusion 幻象 T14） | 关 Glow 后护盾主形与边缘刻线依然清晰；T14 幻象在提灯照射下明确不投实影，保留识破线索 |
| `B09` | `P2` | `P2A_optics_fire` | **迷雾与蒸腾水汽表现包** | `D_VOLUME_CORE;D_TERRAIN_PATCH` | `realized_extent;phase_fraction;perceptual_channel` | `A12;A13` | 多层离线烘焙灰阶云雾图集、深度软边消退与冷青/暖白双温态散射（涵盖 mist 迷雾 T13 与 vapor 蒸腾 J04） | 体积前后景层次分明无硬切面片；装饰性薄蒸汽与真实遮蔽视线的浓雾在密度与边界上明确区分 |
| `B10` | `P3` | `P3_multiphase_net_gate` | **草木与生机藤蔓表现包** | `D_HOST_RIGID_EDGE;D_BRANCH_GRAPH;D_SOLID_CHUNKS` | `body_custody;flow_transfer;structural_detach` | `A15;A11;A01;A04` | 厚涂苍古树皮/木梁纤维、参差木刺劈裂断面、受灼炭化边缘，以及汲水新抽嫩枝/古藤叶片材质与木料折断声纹（涵盖 wood 草木 与 grow 滋长） | 去色可辨纵向木纤维撕裂，绝不套用岩石多边形碎块；新藤具湿润生机感但不卡通 |
| `B11` | `P3` | `P3_multiphase_net_gate` | **金铁表现包** | `D_HOST_RIGID_EDGE;D_SOLID_CHUNKS;D_PATH_ARC` | `body_custody;conduction_pulse;contact_settlement` | `A15;A01;A04;A08` | 手绘厚涂锻铁/青铜各向异性冷高光、锈蚀磨痕、亮白金属断口与清越金石撞击/刮擦声纹（对应 metal 金铁，例外允许受控金属度） | AgX 下高光扎实不过曝，一眼区别于寒冰折射与灰石哑光 |
| `B12` | `P3` | `P3_multiphase_net_gate` | **熔岩与高温多相浆壳表现包** | `D_PATH_ARC;D_VOLUME_CORE` | `compression_phase;phase_fraction` | `A02;A08;A09` | 冷却玄武暗壳法线/粗糙度 + 仅从真实裂隙透出的黑体赤金热芯辐射层 + 粘稠低频翻涌声（对应高温压缩核与熔融岩浆） | 严禁做成全身均匀发光的红皮球；发光严格受固壳裂开遮罩约束 |
| `B13` | `P3` | `P3_multiphase_net_gate` | **雷霆电弧表现包** | `D_BRANCH_GRAPH` | `conduction_pulse;contact_settlement` | `A11` | 紫白锐利亮核、克制次级折线毛刺（严格钳制在合法路径包络内）与干脆高频噼啪放电声纹（对应 thunder 雷霆 与电传导） | 关 Glow 仍见清晰折线主脉；干石断口处戛然而止，绝不乱画跨空伪支路（J06） |
| `B14` | `P2` | `P2C_core_relation_director` | **奥术契约、寄托与界域纹表现包** | `D_TERRAIN_PATCH;D_BRANCH_GRAPH;D_HOST_RIGID_EDGE;D_PORTAL_FRAME` | `relation_custody;stored_release;cast_lifecycle` | `A14;A11;A15;A12;A16` | 沉静金石刻痕、银青/淡金控制权编码细丝、储量刻度填充材质与低频共鸣泛音（覆盖 entrust 寄托 / relay 移交 / sever 断绝 / domain 界域 / clock 时序） | 清晰区分己方控制、他人封印（T11）、休眠待发（J14）与已抑制状态（J15）；不冒充实体物质 |
| `B15` | `P2` | `P2B_flow_join` | **联结咬合与韧丝表现包** | `D_SOLID_CHUNKS;D_BRANCH_GRAPH;D_HOST_RIGID_EDGE` | `joint_seam_state;support_pressure` | `A04;A11;A15` | 两套同源联结质感——① 石木接缝处凝实的金石灰浆咬合纹（J09 叠石成桥 / T06 合缝留名 / T16 择料弥缝）；② 墙柱间具张力与微黏光泽的柔韧缚网丝（J11 结网缚物，支持受火引燃炭化） | 已咬合接缝与未搭实悬空缝一眼可辨（T02）；韧网具拉伸弹性而非僵硬铁丝或雷电 |

### 3.3 Library `C` · 动态演出原子（36 项 —— 研发中心）

| ID | 期别 | 批次 | 名称 | 空间域 | 只读世界读数 | 相容包/载体 | 具体技术实现（禁止程序员美术） | 单件验收与反事实红线 |
|---|---|---|---|---|---|---|---|---|
| `C01` | `P1` | `GS1_ice` | **晶体沿前沿生长** | `D_PATH_ARC;D_SURFACE_CURTAIN;D_SOLID_CHUNKS;D_HOST_RIGID_EDGE` | `realized_extent;phase_fraction` | `A01;A04;A15;B01` | 按真实成立域 s 逐块激活预切块可见性与独立 CollisionShape3D，前沿叠加错峰晶齿刺出 ShapeKey，已过前沿区域轮廓与碰撞完全锁定 | 25%/55%/85% 打断或上方遇横石板阻挡（J08）时精确停在已成立高度/弧长，未生成段既不可见也无假碰撞；弧面、立柱与近身刃锋共用同一套生长逻辑 |
| `C02` | `P1` | `GS4_water_mud` | **清水沿面汇入与涌生** | `D_PATH_ARC;D_SURFACE_CURTAIN` | `flow_transfer;realized_extent` | `A02;A05;B03` | 固定拓扑网格截面由薄向厚充盈形变 + 连续切向流纹推进 + 端部拉丝与分水立壁涌升（J10 分水辟径 两侧水位按排开水量真实抬升） | 已汇入水量与截面厚度成正比；供水耗尽即刻停长；左右分水壁高度与中央干径让出水量守恒 |
| `C03` | `P1` | `GS4_water_mud` | **泥浆成团拱起与汇入** | `D_PATH_ARC;D_SURFACE_CURTAIN` | `flow_transfer;realized_extent` | `A02;A05;B04` | 低频不均匀团块鼓胀 ShapeKey + 钝厚圆弧前缘慢速推进 + 错峰堆叠褶皱，严禁用高速水流 UV 滚动冒充 | 去色灰度下与 C02 清水涌生节奏截然不同；中断供给时保留钝厚残团，绝不瞬间补齐或缩没 |
| `C04` | `P1` | `GS2_pressure` | **压力聚势卷压与旋柱维持** | `D_PATH_ARC;D_VOLUME_CORE` | `cast_lifecycle;realized_extent` | `A03;A10;B06` | 复用并精修 F03 蓄势切向卷流形变与 A10 旋涡风柱（J07），严格按实际蓄势比、旋向正逆与升力分量驱动流线螺距 | 聚势期有清晰方向张力但不提前造成远端碰撞；J07 反转旋向并撤去升力分量时流线立改平旋，空中碎石按惯性甩落 |
| `C05` | `P1` | `GS2_pressure` | **分段前沿传播** | `D_PATH_ARC;D_CLOSED_RING` | `realized_extent` | `A03;A07;B06;B01` | 逐帧读取 realized_extent.segment_states 更新各段世界位姿、切向宽度与存活掩码，开放弧（A03）与闭合环（A07）共用同一采样协议 | 半边弧锋撞柱阻断时被挡段原地停步转入 C06，另半边开放段继续向前真实交付（G07） |
| `C06` | `P1` | `GS2_pressure` | **压力局部涡散与衰减** | `D_PATH_ARC;D_CLOSED_RING;D_VOLUME_CORE` | `realized_extent;contact_settlement;cast_lifecycle` | `A03;A07;A10;B06` | 在失效分段或松手风柱的最后合法世界位姿上展开切向反卷涡流与密度消散，GPU 微尘停止新发并自然走完余寿，严禁整体缩放至 0.001 | 仅失效段局部涡散，不误杀相邻存活段；空放耗尽只播自然散逸，绝不冒充命中爆炸（G08） |
| `C07` | `P1` | `GS4_water_mud` | **清水脱控破面坠流** | `D_PATH_ARC;D_SURFACE_CURTAIN` | `flow_transfer;cast_lifecycle` | `A02;A05;B03` | 支撑解除瞬间水体母体向下加速拉长、液膜穿孔破散为下坠水股，并在真实触地帧移交 D02 飞沫与 D03 湿膜/回流（含 J10 分水撤法倒灌） | 下落过程体积连续守恒，落地自然铺开或回灌水渠，无悬空淡出或假水量膨胀 |
| `C08` | `P1` | `GS4_water_mud` | **泥浆脱控塌陷与粘附** | `D_PATH_ARC;D_SURFACE_CURTAIN` | `flow_transfer;surface_deposit` | `A02;A05;B04` | 支撑解除后高粘厚团重力沉降、颈缩拉断、闷响拍地并原位转交 D04 泥团飞溅与 D05 有厚度泥滩/墙面挂壁 | 下落沉重黏滞，落地堆出可读厚度而非碎成清脆水花；撤法后厚泥滩持久留存 |
| `C09` | `P1` | `GS1_ice` | **真实刚体脱控交还世界** | `D_SOLID_CHUNKS;D_HOST_RIGID_EDGE` | `body_custody;relation_custody` | `A01;A04;A08;A15;B01;B02;B10;B11` | 在 custody_released 或断蓝/断绝事件帧平滑褪去外术控制丝光，GPU 尾迹停止发射，实体网格不缩放、不换假模型，100% 跟随 Jolt 真实线速度与角速度继续运动与留存 | 冰刃/浮石松手后保持完整动量坠地且后续仍可被二次选取牵引（G02）；木偶断蓝半途僵停、怀中木匣滑落（T15） |
| `C10` | `P1` | `GS1_ice` | **脆性局部裂解与拆片揭面** | `D_SOLID_CHUNKS;D_HOST_RIGID_EDGE` | `structural_detach;contact_settlement` | `A01;A04;A08;A15;B01;B02` | 严格响应 WorldLaw 真实断裂或主动 detach（T05 铸锋拆片）回执，隐藏母体对应块并显形真实 Jolt 子碎块 ID 的粗糙内断面，同步触发 D06/D07 细屑与 D08 残缘 | 低速擦碰绝不碎裂、高载冲击仅在超限处真裂（G03）；半成锋刃拆片只拆出已成形比例的小片（T05） |
| `C11` | `P2` | `P2A_optics_fire` | **光学、幻象与遮蔽沿缘显形** | `D_PATH_ARC;D_SURFACE_CURTAIN;D_VOLUME_CORE` | `realized_extent;perceptual_channel` | `A03;A06;A12;A15;B07;B08` | 沿有效光学/声学边界推进透射率、折光率或无影幻象织光显形（T14 逐灯虚影、J17 掩响试钟），严格区分施法前摇虚线与已生效边界 | 不使用固体凝结或液体涌入动画；无实体遮挡不伪造碰撞反推 |
| `C12` | `P2` | `P2A_optics_fire` | **光学与感知边界局部解除** | `D_PATH_ARC;D_SURFACE_CURTAIN;D_VOLUME_CORE` | `realized_extent;perceptual_channel;cast_lifecycle` | `A03;A06;A12;A15;B07;B08` | 从最后合法有效边界向内收卷或局部消隐，支持多重复合场单独关闭其中一轨（如 J05 暗月偕行 单独撤去降温而保留幽暗本影；J18 铁闸挡光只停视觉轨而保留声音轨） | 零碎石/冰渣伪造；单轨撤除不影响同现象其余活跃轨 |
| `C13` | `P2` | `P2A_optics_fire` | **火焰择薪聚生与引燃** | `D_VOLUME_CORE;D_SURFACE_CURTAIN;D_HOST_RIGID_EDGE` | `realized_extent;phase_fraction;contact_settlement` | `A09;A12;A06;A15;B05` | 低层火苗舔舐→主焰升腾的不均匀建立过程；落点引燃严格读取宿主可燃物热结算回执（J04 迟火择薪） | 油浸枯木得热后建立自维持余火；落点换成湿冷青石则只触发 D09 白气蒸腾而绝不凭空起火（J04） |
| `C14` | `P2` | `P2A_optics_fire` | **火焰持续翻卷与受风偏折** | `D_VOLUME_CORE;D_SURFACE_CURTAIN;D_HOST_RIGID_EDGE` | `realized_extent` | `A09;A12;A06;A10;A15;B05` | 双频离线 Mantaflow 密度图集采样 + 焰芯/外舌分速流动 + 按世界风速/移动速度矢量倾斜火舌包络 | 侧风或行进时火舌偏折方向与世界速度一致；长时维持无肉眼可见短循环跳帧 |
| `C15` | `P2` | `P2A_optics_fire` | **火焰失供渐熄与余烟** | `D_VOLUME_CORE;D_SURFACE_CURTAIN;D_HOST_RIGID_EDGE` | `realized_extent;cast_lifecycle` | `A09;A12;A06;A15;B05` | 供给中断或薪料耗尽时焰舌逐级缩短、局部断续明灭并升起缕状暗烟；若地面木柴已被真正引燃，施法退出绝不强灭真火 | 无凭空炸散或整体缩球；自燃木堆在法术结束后依旧按自身燃料继续燃烧 |
| `C16` | `P1` | `GS3_rock_actor` | **离散物料向心赴位** | `D_HOST_RIGID_EDGE;D_VOLUME_CORE` | `body_custody` | `A15;A08;B02;B01;B10;B11` | 100% 绑定真实过筛 WorldRecord 刚体（严禁刷假石头），起拔瞬间带离地沉滞与贴地尘线，沿真实无遮挡物理通路错峰赴位（J01/J12/A01–A06） | 现场仅两块石头时如实拉两块并保留空槽（J01）；只选岩石不碰铁木（A02）；铁环被门槛卡死绝不穿墙（J12）；右巷封死只聚左巷（A06） |
| `C17` | `P2` | `P2B_flow_join` | **清水液团汇聚并合** | `D_VOLUME_CORE;D_PATH_ARC` | `flow_transfer` | `A09;A10;B03` | 多股来水接触时生成颈部液桥过渡网格并按总质量更新并合团核体积，消除两个独立水球生硬穿插重叠 | 并合前后总体积平滑过渡无双倍重叠闪烁，账本总质量误差 0 mg |
| `C18` | `P2` | `P2C_core_relation_director` | **真实压缩核形态演进** | `D_VOLUME_CORE;D_SOLID_CHUNKS` | `compression_phase;comminution_stream` | `A08;A09;A12;B02;B12` | 连续读取 compression_phase 五相序参量（compaction_progress → melt_nucleation → degenerate_crush → redshift_quench → horizon_closure），驱动岩块压实核→暗壳熔融核→致密坍缩视界的真实相变演进 | 核心半径与辐射严格对应实际入核石料质量（外围迟到碎石不计入 A07；零物料只见裸引力井无假石核 G12） |
| `C19` | `P2` | `P2C_core_relation_director` | **场域透镜与界域梯度深化/恢复** | `D_VOLUME_CORE;D_TERRAIN_PATCH` | `realized_extent;compression_phase;relation_custody` | `A12;A14;B07;B14` | 连续映射局部引力曲率、幽暗本影（J05）、内外双圈力场梯度（A08 内沉外缓）及严整界域边界（A09 画界敛引 / J15 抑术空庭），600 帧采样无跳变 | 跨入内圈或跨出界域线瞬间受力表现与账本严格同步（A08/A09）；退场时折光平滑归零无屏幕残影 |
| `C20` | `P1` | `GS1_ice` | **液面与流段原位冻结推进** | `D_TERRAIN_PATCH;D_SURFACE_CURTAIN;D_PATH_ARC` | `phase_fraction;flow_transfer` | `A13;A05;A10;B03;B01` | 从冷却接触点沿真实水体表层向外/向下辐射状推进枝晶冰缘与厚度硬化（彻底取代“水底升起方块”），同一水渠内被选区段转固相 B01 激活可踩碰撞，未冻结下游维持 B03 活水奔流（T03/T09） | 干地无水绝不凭空结冰（G10）；中流截冰时冰桥稳固留存，截断上游水源后冰桥仍在而下游停流（T03） |
| `C21` | `P2` | `P2B_flow_join` | **固体局部融流与排出** | `D_SOLID_CHUNKS;D_TERRAIN_PATCH;D_PATH_ARC` | `phase_fraction;flow_transfer` | `A01;A04;A13;A10;B01;B03` | 受热区寒冰厚度与晶棱按真实融解份额回退圆化，同质量份额实时生成 B03 融水沿真实坡度/路径汇出或转为 D03 湿膜 | 碰撞体随真实固体回退同步收缩，无双重物量闪烁，不凭视觉湿润假改碰撞 |
| `C22` | `P3` | `P3_multiphase_net_gate` | **高温浆体表面结壳** | `D_PATH_ARC;D_VOLUME_CORE` | `phase_fraction;compression_phase` | `A02;A09;B12` | 按局部散热与固相壳厚读数在高温浆体表层逐步生长暗色玄武冷壳，边缘与薄处保留赤热流动 | 先表皮暗化再增厚，不以固定计时器冒充真实热量散失 |
| `C23` | `P3` | `P3_multiphase_net_gate` | **固壳局部撕裂露芯** | `D_PATH_ARC;D_VOLUME_CORE` | `structural_detach;compression_phase` | `A02;A09;B12` | 当内部流压或外力撕开冷壳时，仅沿真实裂口遮罩剥离壳片并透出高亮度热芯辐射与少量熔滴 | 无真实裂口处严禁漏光；剥落壳片的存留归世界结算 |
| `C24` | `P1` | `P1_curtain_load` | **结构受载挠曲与临界应力传导** | `D_SURFACE_CURTAIN;D_SOLID_CHUNKS;D_BRANCH_GRAPH` | `support_pressure` | `A04;A06;A11;B01;B02;B08;B15` | 读取真实 support_pressure.load_ratio 与接触点，对柔韧幕/黏网（A06/A11）驱动局部受压凹陷张紧，对刚性石桥/冰柱（A04）驱动支点压实微震与 D11 应力纹 | 行人踏桥或滚石撞盾时按真实荷载响应；未搭实对岸桥墩的悬空石梁无支点反力即刻随重力沉陷（J09/T02）；纯光学幕零响应（G09） |
| `C25` | `P2` | `P2B_flow_join` | **薄幕与韧网局部穿孔/断丝** | `D_SURFACE_CURTAIN;D_BRANCH_GRAPH` | `support_pressure;joint_seam_state` | `A06;A11;B08;B15` | 响应 punctured == true 或局部丝线烧断回执（J11），在受创局部打开破口遮罩或断开对应 edge_id 悬垂回缩，保留其余完好幕面/网丝继续运作 | 中央击穿不导致整张护幕消失重播；烧断木箱两根主承重丝后木箱坠地而其余网丝仍在原锚点（J11） |
| `C26` | `P2` | `P2B_flow_join` | **局部破口恢复与再接合** | `D_SURFACE_CURTAIN` | `support_pressure;cast_lifecycle` | `A06;B08` | 从当前真实破口边缘向中心渐进织补闭合，严格受已付补充份额限制 | 补合半途被打断时精确停在缩小后的残余孔洞尺寸，绝不瞬间跳回完整无损态 |
| `C27` | `P2` | `P2B_flow_join` | **流体沿合法路径奔流与岔口改道** | `D_PATH_ARC;D_TERRAIN_PATCH` | `flow_transfer` | `A10;A13;B03;B04` | 按水渠/导槽分段流量驱动有厚度流带推进；当岔口改道触发时（T12 过岔改道），新发水股平滑切入东廊支路，而已越过岔口的先行水包继续沿西廊旧路走完并移交 D03 | 无合法通道不跨空画水流；改道绝不隔空拽回已越过岔口的前锋水体（T12） |
| `C28` | `P3` | `P3_multiphase_net_gate` | **雷霆劈落与合法导电脉冲传播** | `D_BRANCH_GRAPH` | `conduction_pulse` | `A11;B13` | 先后劈落指定阵眼主雷弧，随后严格按 conduction_pulse.route 已结算连通铜槽/湿径边 ID 推进电势亮脉冲，并行水渠结冰不影响旁侧完好铜条（T09） | 抽走一截铜条留出干石缺口或砸断铜条时，雷弧精确止步于断口端头，绝不跨干石伪造命中（J06/T09） |
| `C29` | `P2` | `P2C_core_relation_director` | **寄托刻印、外术维系与感知中继脉息** | `D_TERRAIN_PATCH;D_BRANCH_GRAPH;D_HOST_RIGID_EDGE` | `relation_custody;perceptual_channel` | `A14;A11;A15;A07;B14;B08` | 在石柱寄托刻文（J14/T10）、游走 Knot 锚珠（A04/T04）及远廊传讯节点（J18）上维持低频呼吸刻光与方向丝脉；对 J18 拆分为独立的「视象光丝」与「声息波纹」双通道，对 T13 仅在真实脚步震动帧激发贴地感应环 | 施术者远离后石柱刻文仍独立待发；铁闸挡光仅冻结视象轨而声息轨照常回传（J18）；雾中敌人屏息驻足时地脉感应环即刻归零（T13） |
| `C30` | `P2` | `P2C_core_relation_director` | **外术关系断绝、压制与权属交接** | `D_TERRAIN_PATCH;D_BRANCH_GRAPH;D_HOST_RIGID_EDGE;D_VOLUME_CORE` | `relation_custody;structural_detach` | `A11;A14;A15;A12;B14` | 处理三类关系变更事实——① sever 断绝 斩断外术维系丝而不销毁实物（T11）；② domain 沉默界域内暂时压暗挂起外术关系、出界若供奉未熄则重亮恢复（J15）；③ 宿主石柱崩毁或外在合同超时立即清零寄托刻文（J14/T10/T18），或权属不合拒绝接管闪烁（T11） | 绝不抹除天然顽石或已成寒冰（J15）；带他人封印的落石拒绝强行移交接管（T11） |
| `C31` | `P2` | `P2C_core_relation_director` | **封存储备卸载与定向反投释放** | `D_VOLUME_CORE;D_SURFACE_CURTAIN;D_HOST_RIGID_EDGE` | `stored_release` | `A08;A12;A06;A15;B08;B14;B02` | 严格按 stored_release 实录账户余额（kinetic_J / thermal_J / curvature_J）驱动解封展开或反手冲量释放（J16 驻物蓄冲 / T07 借力反投 / gravity_horizon_ritual），同步单次触发 D13 | 止势或举盾期间若滚石擦空未撞中（余额为 0 J），解封时仅平顺松开让重物自然落下，绝不播放半点虚假冲击波（J16/T07） |
| `C32` | `P2` | `P2C_core_relation_director` | **蓄力与封存账户刻度可见化** | `D_TERRAIN_PATCH;D_SURFACE_CURTAIN;D_HOST_RIGID_EDGE` | `cast_lifecycle;stored_release;relation_custody` | `A14;A06;A15;B14;B08` | 将实付魔力储备、真实吸纳冲击量（J16/T07）、分槽水/热独立账目（T08 水火分瓮）及局部时序钟盘走格（T18 按序单交）映射为刻槽充盈度与音高张力 | 水槽满溢拒纳新水时不影响旁侧热槽继续收受（T08）；外在合同先到期时未走完的局部钟盘当场停表清算（T18） |
| `C33` | `P3` | `P3_multiphase_net_gate` | **草木顺势抽枝滋长** | `D_BRANCH_GRAPH;D_HOST_RIGID_EDGE` | `flow_transfer;realized_extent` | `A11;A15;B10` | 区别于晶体折角硬生长（C01），采用沿墙面/残木宿主的曲率盘绕顶芽延伸、分节抽枝与嫩叶舒展变形，延伸总长严格绑定已汲取的真实水量 mg（J20 润藤滋长） | 供水减至仅够两节嫩枝时抽发两节即自然停驻，绝不凭空多长青藤，撤法后已长藤枝保留 |
| `C34` | `P1` | `GS3_rock_actor` | **受控刚体悬浮抗衡与蓄势投射** | `D_HOST_RIGID_EDGE;D_SOLID_CHUNKS;D_SURFACE_CURTAIN` | `body_custody;relation_custody` | `A15;A01;A04;A06;B02;B01;B08;B10;B11` | 填补 C16（聚拢）与 C09（脱控）之间的核心动态拍——① hover/hold_back：重物离地沉坠回弹、低频抗重力呼吸微倾；② follow：随准星或 Knot 锚珠变向时的质量惯性滞后与横滚倾侧（A04/T04）；③ project：发力前短暂后拉蓄势紧绷→顺势脱手加速交接 Jolt（J01/A05/T07）；④ animate：受驱策石像/木偶有质量感的步态摆动（J13/T15） | 彻底消灭“石头死绑鼠标平移”的塑料感；重石与轻木惯性滞后幅度可辨；打断支撑腿或耗尽法力瞬间转入 C09 倾倒（J13/A05） |
| `C35` | `P2` | `P2B_flow_join` | **断面咬合联结与择料弥缝** | `D_SOLID_CHUNKS;D_BRANCH_GRAPH;D_HOST_RIGID_EDGE` | `joint_seam_state;body_custody` | `A04;A11;A15;B02;B15` | 将到场散石/碎料或锚点韧丝沿真实对齐断面推入咬合座落，显形 B15 接缝锁合纹（J09 叠石成桥 / T02 聚石成梁 / T06 合缝留名 / T16 择料弥缝 / J11 结网）；支持指定单条接缝独立 detach 解锁而不动其余接缝（T06） | 仅在材料相容且断面真实接触处封合，余料只够补第一道裂口时第二、三道裂口保持原样（T16）；单劈左缝仅左片脱落（T06） |
| `C36` | `P3` | `P3_multiphase_net_gate` | **双端门径审验开启与选择性放行** | `D_PORTAL_FRAME` | `gate_aperture;flow_transfer` | `A16;B07;B14;B03` | 驱动双端门框同步立起与出口净空探查波纹；对岸净空合规时开启清透跨门界面，对岸被巨石堵死时显形阻断栅纹拒绝通行（J19 对岸通门）；在条件水门（T17 水门拒器）中表现自由散水穿膜弯月面与刚性瓦壶碰壁阻拦 | 绝不生成双份复制品或穿石挤出（J19）；端壶撞门被拒、倾倒散水顺畅穿门而空壶留外（T17） |

### 3.4 Library `D` · 世界事件与持久留存反馈（14 项）

| ID | 期别 | 批次 | 名称 | 空间域 | 只读世界读数 | 相容包/载体 | 具体技术实现（禁止程序员美术） | 单件验收与反事实红线 |
|---|---|---|---|---|---|---|---|---|
| `D01` | `P1` | `GS2_pressure` | **干燥接触与压力扬尘** | `D_TERRAIN_PATCH` | `contact_settlement;realized_extent` | `B06;B02` | 基于真实接触法向、冲量与干燥表面属性的 GPU 贴地尘浪与碎灰扩散（视觉细尘不独立发行可抓取质量） | 空中空放或水面/湿泥表面绝不扬起干灰；撞柱只在真实受撞侧扬尘 |
| `D02` | `P1` | `GS4_water_mud` | **清水飞沫与细丝溅射** | `D_TERRAIN_PATCH;D_HOST_RIGID_EDGE` | `contact_settlement;flow_transfer` | `B03` | 仅在 C07 真实触地或高速水体撞击时按反射法向发射短寿液滴与细丝小网格，不额外增减水账本 | 未发生接触绝不预播水花；飞沫体量严格从属于主水体量级 |
| `D03` | `P1` | `GS4_water_mud` | **真实湿膜与薄水痕** | `D_TERRAIN_PATCH` | `surface_deposit;phase_fraction` | `A13;B03` | 读取真实表面水份额驱动石板压暗、粗糙度降至 ~0.15 及边缘积水高光（含 J10 分水后露出的湿渠底与 J04 烘烤干涸回退） | 只要世界水膜未蒸发或移走便持续保留，绝不用固定秒表淡出冒充干涸；薄水膜不提供泥沼阻滞 |
| `D04` | `P1` | `GS4_water_mud` | **泥点与厚团飞溅** | `D_TERRAIN_PATCH;D_HOST_RIGID_EDGE` | `contact_settlement;surface_deposit` | `B04` | 低初速、大重力弧线的少量钝圆泥团实例 + 落点不透明湿泥点贴花 + 沉闷拍击声 | 去色状态下抛物线、粒径与落地声与 D02 清脆水花完全不同 |
| `D05` | `P1` | `GS4_water_mud` | **泥滩与挂壁厚沉积** | `D_TERRAIN_PATCH;D_HOST_RIGID_EDGE` | `surface_deposit` | `A13;B04` | 读取真实沉积质量与面积生成有几何厚度的地面泥滩与墙面缓滑挂壁层，角色踩踏压痕与阻滞只读世界厚度记录 | 撤法后厚泥滩持久留在庭院，若被后续法术再次聚走则按实际移走质量减薄 |
| `D06` | `P1` | `GS1_ice` | **冰晶细屑与刮擦/冰裂声** | `D_SOLID_CHUNKS;D_TERRAIN_PATCH` | `contact_settlement;structural_detach` | `B01` | 分两档响应——低载擦碰只出微量冰粉与冷脆刮擦音；真实高载断裂（C10）在断面迸出锐角细冰晶与清脆冰裂主音 | 低速擦墙绝不爆出大块碎冰（G03）；主结构碎块只归 C10 真实刚体 |
| `D07` | `P1` | `GS3_rock_actor` | **岩屑石粉与沉闷断石/摩擦声** | `D_SOLID_CHUNKS;D_HOST_RIGID_EDGE;D_TERRAIN_PATCH` | `contact_settlement;structural_detach` | `B02` | 真实石块起拔摩擦、高速撞击或石柱/石桥崩裂时在接触面生成粗粒石渣、短促石粉烟及厚重低频石响 | 颗粒棱角哑光、下落快，与 D06 闪亮冰晶严格区分；空抓落空（A01）绝不发声扬尘 |
| `D08` | `P1` | `GS1_ice` | **断裂源残缘与局部空腔反馈** | `D_SOLID_CHUNKS;D_HOST_RIGID_EDGE` | `structural_detach` | `A01;A04;A15;B01;B02` | 专责原宿主未脱离一侧的新鲜参差断口、局部剥离空腔与应力白痕（与飞出的 C10 碎块严格分账，绝不重复画同体积） | 断口位置与飞出碎块严丝合缝；绝不用平面裂纹贴图冒充真实可穿过的缺口 |
| `D09` | `P2` | `P2A_optics_fire` | **热交换白气蒸腾与相变副产物** | `D_TERRAIN_PATCH;D_HOST_RIGID_EDGE` | `phase_fraction;contact_settlement` | `B09;B03;B05` | 仅当真实热交换发生水汽蒸发（如 J04 火团炙烤湿冷青石、火遇湿膜）时在受热面升起局部软边白蒸汽与嘶鸣声 | 干燥青石受热或无水空放绝不冒白蒸汽；若蒸腾水汽具备遮蔽玩法量级则转入真实 A12+B09 |
| `D10` | `P2` | `P2A_optics_fire` | **燃烧余烬与持久焦痕** | `D_TERRAIN_PATCH;D_HOST_RIGID_EDGE;D_BRANCH_GRAPH` | `contact_settlement;joint_seam_state` | `B05;B10;B15` | 真实高温炙烤或烧断木梁/黏网主丝（J11）后留下的炭黑焦痕贴花、暗红余温微光与飘散火星 | 热交付失败或上游被挡绝不留焦痕；纯视觉焦痕本身不再持续造成燃烧伤害 |
| `D11` | `P1` | `P1_curtain_load` | **承载临界应力纹与呻吟声** | `D_SURFACE_CURTAIN;D_SOLID_CHUNKS;D_BRANCH_GRAPH` | `support_pressure` | `A04;A06;A11;B01;B02;B08;B15` | 当 load_ratio 进入临界区间（如 0.70–0.99）时沿真实受力支点/盾心浮现克制的细应力纹与结构紧绷低吟，荷载卸除后平顺隐退 | 纯遮光虚幕受撞不报警（G09）；未真正断裂前不画假贯穿破洞 |
| `D12` | `P3` | `P3_multiphase_net_gate` | **金铁碰撞刮擦与受限火星** | `D_HOST_RIGID_EDGE` | `contact_settlement` | `B11` | 铁环卡门框摩擦（J12）或兵刃高速硬碰时按切向滑移冲量触发短促冷亮摩擦火星与金属刮擦/震鸣分层音 | 轻放或静止接触不冒火花，火花严格受切向高速摩擦冲量门限控制 |
| `D13` | `P2` | `P2C_core_relation_director` | **实录能量释放冲击与示警鸣响脉冲** | `D_VOLUME_CORE;D_TERRAIN_PATCH;D_HOST_RIGID_EDGE` | `stored_release;relation_custody` | `B06;B08;B14` | 统一按唯一 event_id 单次响应两类真实阈值释放——① stored_release > 0 的低频空气冲击环与瞬态闪光；② 寄托刻印（J14/T10）水位达标时的金石清越示警波纹与钟鸣 | 零储备解封（J16）或宿主石柱已先崩毁（J14/T10）时保持绝对静默；同一 event_id 绝不重复触发 |
| `D14` | `P3` | `P3_multiphase_net_gate` | **合法导电接触亮核与余弧** | `D_BRANCH_GRAPH;D_HOST_RIGID_EDGE` | `conduction_pulse;contact_settlement` | `B13;B11;B03` | 电势抵达合法导电终点或接触金属/水体受体的瞬间亮核闪烁、短促残余细电弧与清脆击穿声（无热损回执不乱贴焦痕） | 铜路断口之后的隔离目标零火花零声响（J06） |

### 3.5 Library `E` · 身体力学与宏观导演（19 项）

| ID | 期别 | 批次 | 名称 | 空间域 | 只读世界读数 | 相容包/载体 | 具体技术实现（禁止程序员美术） | 单件验收与反事实红线 |
|---|---|---|---|---|---|---|---|---|
| `E01` | `P2` | `P2C_core_relation_director` | **低幅度专注与微术手势** | `D_ACTOR_RIG` | `cast_lifecycle` | `B14;B07;B08` | 全身动捕精修的 T1 轻抬指认/按柱寄托/凝神感应动作（≤0.5s），严禁用 Idle_Loop 脚本手 K；呼吸沉稳不抢大招戏份 | 脊柱与肩颈自然联动无木偶感；J14/A01 轻术清晰可读且不打断镜头 |
| `E02` | `P2` | `P2C_core_relation_director` | **横向挥斩与斜劈发力动作** | `D_ACTOR_RIG` | `cast_lifecycle;anchor_pose` | `A01;A03;A15` | 全身动捕精修的蹬地→转胯→拧腰→挥臂/杖锋鞭打链条，挥斩平面与 F03/J03 弧刃法向严格一致，严禁手搓 Bezier | 有真实蓄力停顿与挥出惯性跟随，绝无站桩只动胳膊的僵硬感 |
| `E03` | `P1` | `GS3_rock_actor` | **沉腰提拉与持续掌控动作** | `D_ACTOR_RIG` | `cast_lifecycle;body_custody` | `A15;A04;A05;A10` | 全身动捕精修的沉胯扎步起拔（Enter）→ 随负载质量微调张力的呼吸维持循环（Loop），法袍与手杖随牵引力线自然应和 | 拔起巨石时有明确重心下沉抗衡感；脚掌扎实植地不滑步；松手或断蓝不卡在半空悬臂姿态 |
| `E04` | `P1` | `GS3_rock_actor` | **跨步前推与定向投射动作** | `D_ACTOR_RIG` | `cast_lifecycle;anchor_pose` | `A15;A01;A03;A09` | 从 E03 掌控姿态顺滑衔接后撤蓄力→前踏送肩发力投出，在 commit_release 帧与 C34 刚体脱手加速严丝合缝对齐 | 身体重心前移砸地与石块飞出同拍，彻底消除“人没发力石头自己飞走”的割裂感 |
| `E05` | `P2` | `P2C_core_relation_director` | **扎根承载与高阶仪轨聚势动作** | `D_ACTOR_RIG` | `cast_lifecycle;support_pressure` | `A04;A06;A12;A14` | 全身动捕精修的宽步沉身护持与 T3 仰首引天长蓄力（2–4s），随真实负载率或储备进度递增肌肉紧绷感 | T3 仪式庄严沉重、有呼吸起伏；护盾吃重时身体微沉但不伪造承重成功 |
| `E06` | `P1` | `P1_curtain_load` | **主动松手卸力动作** | `D_ACTOR_RIG` | `cast_lifecycle` | `A01;A02;A04;A05;A15` | 响应 request_release 从当前任意引导骨骼姿态平滑混合至收掌卸力，明确传达“施法者主动撤手，实物交还世界” | 混合无骨骼弹跳；角色收手后冰柱/落石继续独立存在（G02/J08） |
| `E07` | `P1` | `P1_curtain_load` | **施法受击打断与失手衔接** | `D_ACTOR_RIG` | `cast_lifecycle;contact_settlement` | `A01;A03;A15` | 全身动捕受创退步收杖动作，从被打断当帧骨骼姿态即时混合（J03 挥剑半途被骑士重斩打断） | 不重播起手帧；此前已结算的近身降温保留，未发出的远端霜浪干脆取消（J03） |
| `E08` | `P1` | `P1_curtain_load` | **收势回正与步态恢复** | `D_ACTOR_RIG` | `cast_lifecycle` | `A01;A03;A15` | 发力后的重心回落、手杖归位与步态相位对齐混合，衔接回常规移动循环 | 恢复窗口节奏清晰可预判，转入移动零滑步 |
| `E09` | `P2` | `P2C_core_relation_director` | **局部命中镜头重感与受控微顿** | `D_SCENE_STAGE` | `contact_settlement;stored_release` | `B02;B01;B06` | 基于真实接触冲量门限的 StyleCameraRig 有界阻尼偏移与局部角色动作微顿（绝不冻结全局物理时钟），带冷却上限防连击晕眩 | 空放零震屏；多块碎石连撞不无限叠加振幅 |
| `E10` | `P2` | `P2C_core_relation_director` | **T3 宏大天象抬镜与平滑归镜** | `D_SCENE_STAGE` | `cast_lifecycle;compression_phase` | `A12;A08;B07` | 仅获准 T3 构筑在预兆峰值将俯角从常态 52.5° 非线性抬升至 ~35° 露出破顶夜空天象，保持玩家脚下操作区可读，释放/打断后平滑归位 | 抬镜不丢主角与近身敌人读位；半途打断自然回落无硬切 |
| `E11` | `P1` | `GS2_pressure` | **魔法动态主光接管与回落仲裁** | `D_SCENE_STAGE` | `realized_extent;compression_phase;stored_release` | `B01;B05;B06;B08;B12;B13` | StyleLightRig 全局有限灯光令牌仲裁（严禁每原子私自 new OmniLight3D），施法高潮临时接管中庭主光照亮湿石板与石甲骑士，退场平滑归还冷月光 | 落实卡拉瓦乔明暗对照；多现象并存时按强度权重平滑交接主光，零灯光泄漏 |
| `E12` | `P2` | `P2C_core_relation_director` | **环境压暗与幽暗本影预兆** | `D_SCENE_STAGE` | `realized_extent;compression_phase;perceptual_channel` | `A12;B07` | 有界压低局部环境天光权重与色温偏移（服务 J05 暗月与 T3 日蚀前兆），严格与真实遮蔽 AI 视线的 perceptual_channel 区分权限 | 阴影保持深青靛蓝（#091219–#1c2422）绝不死黑；纯导演压暗不欺骗守卫视线判定 |
| `E13` | `P1` | `GS2_pressure` | **环境气尘与 240Hz 披风风场应和** | `D_ACTOR_RIG;D_SCENE_STAGE` | `realized_extent;compression_phase` | `B06;B07` | 读取法术真实局部风矢量（SpellStage.active_field_wind）驱动法师 240Hz 弹簧骨法袍摆动、火盆火苗斜倾与近地浮尘流向 | 向心引力时衣摆与火苗朝核心倒吸（镜 03），向外风切时顺风翻卷，无风区保持静稳 |
| `E14` | `P2` | `P2C_core_relation_director` | **全局声场低通压低与寂静遮蔽混音仲裁** | `D_SCENE_STAGE` | `compression_phase;perceptual_channel` | `B07;B12` | 基于多令牌加权仲裁 S14 环境音频总线低通滤波（引力红移从 20 kHz → 480 Hz 连续压场，以及 J17 掩响试钟穿过遮蔽区的声路实测衰减） | 并发两术结束其一时不误释放仍在生效的另一术压场；穿过寂静区的钟声按真实路径衰减（J17） |
| `E15` | `P2` | `P2C_core_relation_director` | **仪式三段声学节律与余韵** | `D_SCENE_STAGE` | `cast_lifecycle;contact_settlement` | `B01;B02;B03;B04;B05;B06;B11;B13;B14` | 16 路预热音频池按「蓄力抽空 → 真实交付冲击 → 空间混响余韵」三层编排，严格从所属 B 表现包抽取物理声纹 | 空放与半途打断绝不误播命中冲击声；零运行时音频流重分配 |
| `E16` | `P2` | `P2C_core_relation_director` | **移动中引导的上下半身分离动作** | `D_ACTOR_RIG` | `cast_lifecycle;body_custody` | `E01;E03` | AnimationTree 骨盆以上叠加全身动捕引导姿态，骨盆以下保持真实移步相位与脚掌植地，支持边走位边牵引锚珠或浮石（A04） | 移动引导时腰胯过渡自然、脚步零滑步，受击或松手可随时无缝退出 |
| `E17` | `P1` | `GS3_rock_actor` | **承受者定向受击倾侧与滑退** | `D_ACTOR_RIG` | `contact_settlement` | `B02;B01;B06;B03;B04` | 全身动捕精修的承受者（StoneKnight 等活体宿主）受击力学反馈——读取真实 contact_settlement.impulse_Ns 与入射法向，驱动上半身顺冲量方向折腰卸力、持盾/持剑格挡震颤及脚底擦地滑退（配擦地尘 D01） | 用承受者的身体重量兑现魔法力量感！轻擦微晃、重砸深退，方向与飞石/弧刃来向 100% 一致，绝不播死板无方向通用受击 |
| `E18` | `P1` | `GS3_rock_actor` | **承受者高冲量韧性失衡与跪地硬直** | `D_ACTOR_RIG` | `contact_settlement` | `B02;B01;B06` | 当累积或单次真实冲量击穿承受者韧性阈值时触发全身动捕精修的重甲失衡单膝砸地（poise_break）→ 沉重撑剑起身窗口，彻底替换旧版 Idle_Loop 手 K 下跪曲线 | 膝盖与巨剑砸地有沉重物理顿挫感与石响（D07），暴露清晰可读的慢拍战术追击窗口 |
| `E19` | `P2` | `P2C_core_relation_director` | **承受者重压、寒霜与厚泥阻滞步态** | `D_ACTOR_RIG` | `realized_extent;surface_deposit;phase_fraction` | `B04;B01;B07` | 读取真实世界物理状态（delta_g_m_s2 超重压场 A08、厚泥滩阻滞 D05、冰面低摩擦 C20）切换沉腰蹒跚拔腿或脚底打滑稳重心步态 | 只响应世界账本真实物理阻力/摩擦变化，绝不因为脚下贴了一张视觉贴花就假装减速 |

---

## 第 4 章 · 防「程序员美术」制作工艺铁律与原子知识卡

### 4.1 杜绝程序凑合的三条硬性工艺禁令

1. **几何母体与碎片禁止靠脚本硬算替代雕刻**：所有正式 `A01 / A02 / A04 / A05 / A08 / A09 / A13 / A15` 必须经过 **Blender 离线建模/粗倒角（`0.06–0.10 m`）+ 大中小三级形状节奏雕刻 + 曲率/AO 顶点色烘焙 + `ShapeKey` 预置**导出 `.glb`。`SurfaceTool` 仅可用于轻量化动态路径截面扫描（`A10`）或工具原型预览。
2. **全身骨骼动画严禁再从 `Idle_Loop` 手搓脚本曲线**：仓库此前以 `Idle_Loop` 为躯干底子叠加 7 条机械手部 Bezier 曲线的做法是人物僵硬的根本原因。所有 `E01–08, E16–19` 必须源自真实全身动捕原片（Mixamo / CC0 全身发力片段）并在 Cascadeur / Blender 中修整重心配重、脊柱波浪与落地反震后导出。
3. **流体与体积贴图禁止拿生图直塞法线/流场**：气雾、水流丝、热焰必须用 Blender Mantaflow + Cycles 离线烘焙无色中性灰阶序列帧（`.png` 启用 VRAM 压缩与 mipmap），运行时由 `B` 表现包和运动签名实时赋色与驱动。

### 4.2 原子知识卡（YAML 数据格式标准）

每个进入 `Atomic Studio` 验收的原子维护一张机器可读知识卡（与 [registry_v2.csv](registry_v2.csv) 对齐）：

```yaml
asset_id: C34
name: 受控刚体悬浮抗衡与蓄势投射
phase: P1
batch: GS3_rock_actor
status: candidate          # candidate -> studio_pass -> world_pass -> signed
spatial_domains: [D_HOST_RIGID_EDGE, D_SOLID_CHUNKS, D_SURFACE_CURTAIN]
compatible_packs: [B02, B01, B08, B10, B11]
requires_readouts: [body_custody, relation_custody]
writes_visual_lanes: [custody_hover_offset, launch_windup_tilt, tether_sheen]
forbidden: [override_jolt_velocity, spawn_fake_rocks, lock_position_to_cursor]
quality_gate: [gray_readable, no_glow_test, inertia_lag_check, interrupted_mid_cast, world_pass]
source_files: [game/art_kit/atoms/c34_custody_motion.gd, ...]
reviewer_signoff: null     # 唯用户（美术总监）亲手在 Atomic Studio 签字后填写提交哈希
```

### 4.3 四道入库门禁（Gate A–D）

- **Gate A（审美与盲读）**：关闭 Glow、全屏去色灰度（必要时切白模），在 `52.5°` 实战镜头与近景环视下可准确辨识存在方式与材质差异（清水 vs 泥浆盲读正确率目标 ≥80%），由负责人签字。
- **Gate B（连续性）**：在 `Atomic Studio` 对 `25% / 55% / 85%` 进度执行主动打断、碰撞遮挡与热复播，断言未受影响区域轮廓、姿态与纹理相位无跳变，复播首帧干净。
- **Gate C（因果与反事实）**：实景模式下核对 `WorldLaw` 回执、唯一 `event_id` 单次响应与 `0 mg` 质量守恒。`[SYNTHETIC SAMPLE]` 仅可记 `studio_pass`，严禁伪装 `world_pass`。
- **Gate D（成本与陌生组合）**：满足 M6 1080p Metal 帧时/显存红线；冻结合同与原子实现后，零新增脚本/Shader 跑通本阶段规定的跨库陌生组合。

---

## 第 5 章 · `Atomic Studio` 统一检视工坊设计

整合现有零散的 `ab_atoms / AssetViewer / MediumBench / ActorBench / SpellBench` 为统一场景 `res://art_lab/atomic_studio/AtomicStudio.tscn`（并在调试期可直接一鍵启动），提供七大标准化检验面板：

1. **原子选择器**：按 `A/B/C/D/E` 五库与 `GS1–GS4 / P1–P3` 批次筛选，自动拦截不相容组合并显示知识卡签字状态。
2. **双模式物理开关**：清晰水印隔离 **`[SYNTHETIC SAMPLE · 非实景]`**（拉滑条自由测试未完备世界代理如 `P1` 泥浆）与 **`[WORLDLAW LIVE · 实景账本]`**（直接跑 `DAGProcessRunner + HallWorld + Jolt`）。
3. **时间轴与打断压测器**：解析样本支持拖条逐帧审视；实景模式支持确定性同种子重放与一键触发 **`25% / 55% / 85%` 半途打断**。
4. **同台照妖镜对照模式**：一键开启**同形异质左/右并排**（水 vs 泥 vs 冰）、**全画面去色灰度**、**强制关闭 Glow**、**实战 `52.5°` / 近景环视机位切换**。
5. **只读状态监控面板**：左列 `PhenomenonReadout`（质量 `mg`、载荷比、分段存活掩码、世代句柄），右列 `VisualState`（当前形变权重、纹理相位、池槽租约），直观抓包越权写账本行为。
6. **小组合与盲测台**：允许冻结库资产后直接加载 `corpus_v1` 47 题或 `U01–U06` 任意 DAG JSON 做零代码实时对比。
7. **M6 性能与签字证据导出器**：统计单原子增量 CPU/GPU 帧时、Draw Calls、活跃 Jolt 刚体、池 miss、`VRAM MiB` 并生成带同机位截图与源哈希的验收报告。

---

## 第 6 章 · Apple M6 1080p Metal 性能预算与有界降级策略

沿用 [visual_style_spec_v0.md](../../v0.4/visual_style_spec_v0.md) 与 [engineering_foundation.md](../../v0.5/engineering_foundation.md) 硬件红线：**Apple M6 原生 1080p Forward+ Metal，目标中位 ≤ `14.7 ms`、红线 P95 ≤ `16.6 ms`（60 FPS），战斗显存峰值 ≤ `600 MiB`**。

1. **按区按需预热（绝不常驻预热全 100 项）**：场景加载时仅按当前关卡合法词库/预设构筑池化所需 `A/B/C/D/E` 实例与管线材质变体；严格将全部 100+ 贴图纳管 `compress/mode=2` + `mipmap`。
2. **解决多碎块尖峰（直击历史 `34.36 ms` 卡顿）**：在 `P0/P1` 建立预切凸包与休眠物理体预分配池；激活 `k` 个真实子碎块时采用分帧/预热形状复用，绝不在施法瞬发帧现算 `ConvexPolygonShape3D`。
3. **透明覆盖与粒子限额**：单法术屏幕半透体积/折光叠加受屏幕覆盖率预算限制；禁止全屏多pass叠加以维持 M6 GPU 余量；远处或压测档仅允许降低次级粒屑、纹理采样密度与合并导演灯光，**严禁为保帧率删掉具有玩法因果的冰体、泥滩或危险边界**。
