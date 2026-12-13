# 不合格资产析因、隔离台账与重构技术方案（`v2.0`）

> 依据根目录 [AGENTS.md](../../../AGENTS.md) 第 6 条「先析因留档，再做处置」铁律及 [atomic_presentation_blueprint.md §1.3.5](atomic_presentation_blueprint.md#135-本构正交律空间约束--四大物质本构族--共享世界借力彻底废除死网格换皮)「本构正交律」建立。  
> **规则约束**：  
> 1. 凡判定为不合格的资产，必须先指出它违背了哪一条物理本构或原子原则，并将原因剖析、可执行重构方案与验收门禁写入本文件并经核准，**否则严禁直接删除**；  
> 2. **严禁对骨相或本构范式错误的底子做表面抛光**（如盲目减面、强行补贴图、或在死塑料布上雕花凑合过关）。

---

## 一、隔离与待重制台账总览

| 编号 | 资产名 / 节点 | 所属本构族 & 空间域 | 所在路径 | 当前状态 | 对应路线图归口 |
|---|---|---|---|---|---|
| **`R01`** | **`F08_open_veil`（原开放幕墙载体 `A06`）** | 族 ③ 无形场与大气薄层（`D_SURFACE_CURTAIN`） | `game/art_kit/A_carriers/F08_open_veil/` | **已退回 · 隔离保留原件（未删除）** | `P1_curtain_load` / `GS2` |
| **`R02`** | **`ComminutionGravelStream`（碎石漩涡）** | 族 ① 刚性碎裂固体（`D_SOLID_CHUNKS`） | `game/art_kit/C_dynamics/atoms_v0_4/comminution_gravel_stream/` | **已退回 · 隔离保留原件（未删除）** | `GS3 / atom.C* + D*` |
| **`R03`** | **`CourtyardSlice / ColdWaterWisps`（水渠浮雾纸片）** | 族 ④ 浮力雾汽（`D_VOLUME_CORE / B09`） | `game/art_lab/courtyard_slice/courtyard_slice_stage.gd` | **已退回 · 隔离保留原状（未删除）** | `CourtyardSlice / D03` |
| **`R04`** | **`F03_arc_blade` & `F04_wave`（传播前沿 `A03/A07`）** | 族 ③ 无形场与大气前沿（`D_PATH_ARC / D_CLOSED_RING`） | `game/art_kit/A_carriers/{F03_arc_blade,F04_wave}/` | **待重校准 · 隔离保留待 `GS2` 本构重构（未删除）** | `GS2_pressure` / `P2A` |
| **`R05`** | **凝聚液体的球形近似** | 族 ② 凝聚流体 | `A_carriers/hydric/Globe.tscn` 等，见文末 | 仅作 F9 对照，留存原件 | [连续液体白模](continuous_water.md) |
| **`R06`** | **F10 整体旋转与持久银线** | 族 ② 凝聚流体 | `liquid_parcels.gd`、`parcel_bench.gd`、`parcel_brush.gdshaderinc` | [首版和新稿同机位](../evidence/continuity/fluid_compare.jpg)，新稿待评议 | [偏心进水与内部运动](continuous_water.md) |
| **`R07`** | **悬水受力与持久高光** | 族 ② 凝聚流体 | F10 约束改造前原件，见文末 | [第一批对照](../evidence/flow_constraints/comparison.jpg) | [两批生产单](flow_constraints.md) |
| **`R08`** | **固定水量、玻璃珠、气泡滞留** | 族 ② 凝聚流体 | F10 采样改造前原件，见文末 | [断口](../evidence/flow_resolution/comparison.jpg) · [卷气](../evidence/flow_resolution/air.mp4) | [流体基座补全](flow_resolution.md) |

---

## 二、逐项深度析因与重构技术方案

### `R01 · F08_open_veil`（`A06` 开放薄层幕 / 护盾片）

- **状态**：`rejected / quarantined（已回退无意义减面，保留 34,312 tris 原件与原脚本待彻底重制）`
- **精确文件与关键位置**：
  - 网格：`game/art_kit/A_carriers/F08_open_veil/F08_open_veil.glb`（`ArcVeil` / `FlatVeil`，各 `8,584 verts / 17,156 tris`，5 个形变键）
  - 控制脚本：`game/art_kit/A_carriers/F08_open_veil/veil.gd`（`L3-7` 写死 `P19/P04/P03` 的 `silk_dye / selvage` 织物参数）
  - 着色器：`game/art_kit/A_carriers/F08_open_veil/veil.gdshader`（`L2, L30-38, L64-73`）与 `veil_response.gdshaderinc`（`L24-28`）

#### 1. 为什么不合格（第一性原理病因）

1. **核心病根——错把「死网格换皮」当正交，把具象织物假定焊死在 `A06` 几何与着色器里**：
   - 按 `§1.3.5` 本构正交律，`A06` 服务的介质是**无形场与大气薄层（`B06` 气压、`B07` 折光/幽暗、`B08` 辉光护持）**；实体固体墙（冰/石/铁）走 `A04`，连续流体墙（水/泥）走 `A05`。
   - 但旧 `v1.1` 的 `F08_open_veil` 却在 `A06` 层硬写死了“双层缝合布帘 + 三块浴帘直缝 + 丝绸噪点（`silk`）+ 毛边裁切（`fray`）+ 绣边（`selvage`）”，再拿这块灰蒙蒙的布去套风、光、盾。结果不管套什么介质，都是一块透着脏灰的塑料浴帘。
2. **双层密封空袋 + `depth_draw_never` 自叠脏斑**：
   - 网格由 Front + Back 两层包边缝成空心袋；配合 `veil.gdshader:L2` 的 `blend_mix, depth_draw_never`，前后表面与波浪折叠片在屏幕空间错序叠加，幕中直接糊出一排灰黑空洞脏斑。
3. **常态两条机械竖直切割线 + 片元硬切破边**：
   - `F08_open_veil.glb` 常态即切分 3 片矩形（`domain.x ≈ 0.31, 0.66`），没破裂时也挂着两条笔直塑料缝；`veil.gdshader:L30-38` 用 `discard` 和 `smoothstep` 硬切拱顶和毛边，产生噪点锯齿，`L64` 的 `ground_band` 再压出一条浑浊暗褐底带。

#### 2. 怎么做才能合格（本构正交重构方案）

1. **Blender 几何彻底“去介质化”（`A06` 纯洁单层流形曲面）**：
   - 废除 Front+Back 双层袋与 3 片常态直缝，改为**单一洁净流形薄曲面**（`2,000–3,500 tris`，零自叠层、常态完全无缝连续、零任何织物/破布/刺绣预设）。
   - 仅保留干净的弧面/平面拓扑与连续形变通道（展开 `unfold`、立起 `rise`、局部受载凹陷 `load_bulge`、有机孔洞/穿孔掩码与收拢），不在网格上预设特定材质花纹。
2. **`B06 / B07 / B08` 彻底按无形场本构正交注入（严禁整片实色灰布底）**：
   - **`B06` 气压/风障态**：主体近乎完全清透（零 `0.50` 乳白遮挡），仅靠**深度保护屏幕折射扭曲 + 迎风受压边缘一道锐利冷银高光锋线**存在；真正体现“风墙沉重”靠**共享世界联动**（沿地面弧线向外推开的微尘卷、压弯周围角色披风、吹皱近处水面）。
   - **`B07` 折光/幽暗/寂静态**：纯光学空间折射（无灰雾脏色）或克制的吸光边界。
   - **`B08` 护持盾墙态**：低混浊清澈护盾边界，淡金/冷银克制辉线**主要沿着轮廓锋缘与真实受力点（`support_pressure / load_stress`）显影**，绝不变成一块发雾白布挡住背后骑士与石砖。
3. **单原子验收门禁**：
   - 在 `AtomicStudio` 先过 `PURE_CLAY` 白模（曲面流形平滑、常态零直缝、无空袋叠层）；再切 `LIT_COLOR` 与 `LIGHTS_OFF == 0.000` 检视 `B06/B07/B08` 三态：站在其背后的石柱与地面砖缝必须清澈可读，彻底消灭灰黑脏斑与浴帘感。

---

### `R02 · ComminutionGravelStream`（碎石漩涡）

- **状态**：`rejected / quarantined（已完整回退此前的强行贴图补丁，保留原状待重制）`
- **精确文件与关键位置**：
  - 控制脚本：`game/art_kit/C_dynamics/atoms_v0_4/comminution_gravel_stream/gravel.gd`（`L26-38`）
  - 着色器：`game/art_kit/C_dynamics/atoms_v0_4/comminution_gravel_stream/gravel.gdshader`（`L15-29, L49, L55-61`）
  - 场景：`game/art_kit/C_dynamics/atoms_v0_4/comminution_gravel_stream/ComminutionGravelStream.tscn`

#### 1. 为什么不合格（第一性原理病因）

1. **违背族 ① 刚性固体本构与 `AGENTS.md` 第 2 条**：
   - `gravel.gd:L26-38` 用 `SurfaceTool` 在 GDScript 内手搓 12 面**对称菱形八面体**（`crown / sole` + 4 赤道点），并硬焊一根 `Vector3(0, 0, -3.6)` 的 4 面三角尖刺尾巴。全场景 640 颗“石头”剪影一模一样，肉眼就是尖刺小钻石纸屑。
2. **把碎石与尾焰死焊在同一几何上**：
   - `gravel.gdshader:L49` 把尖锥按 `furnace` 乘长 `3.15` 倍硬拉成橙色三角纸片；`orbit()` 把所有尺寸按同一平面圆环机械旋转，完全没有岩石的重量感与不规则崩裂尺度差异。

#### 2. 怎么做才能合格（重构技术方案）

1. **Blender 真实雕塑碎石母件组（零 `SurfaceTool`）**：
   - 移除 `SurfaceTool` 代码八面体与尖锥尾，改用 Blender 制作 **4–6 个非对称教堂崩裂石块变体**（`.glb`，每个 `40–80 tris`：真实贝壳状解理断口、参差削边与倒角），烘焙法线/曲率/缝隙 AO 压缩图集，由多组 `MultiMeshInstance3D` 混播。
2. **解耦物理热效与质量分层运动**：
   - 石块本身不含三角尾；高温态（`temp_K > 870 K`）仅靠曲率/缝隙遮罩沿**碎块真实棱缝与断口**灼亮（冷态 `LIGHTS_OFF == 0.000`），炽热拖尾与矿物粉尘由独立 `D` 粒子承载。
   - 按碎块质量分组做分层轨道与真实角动量翻滚（重块沉低慢翻、细砾外扬）。
3. **单原子验收门禁**：
   - `AtomicStudio` 下先过 `PURE_CLAY` 审骨（必须一眼像参差崩落石块而非几何八面体），再验 `300 K` 冷态与 `2200 K` 热态及 `LIGHTS_OFF == 0.000`。

---

### `R03 · CourtyardSlice / ColdWaterWisps`（中庭水渠浮雾纸片）

- **状态**：`rejected / quarantined（暂保留原貌以对照，未删未改）`
- **精确文件与关键位置**：
  - `game/art_lab/courtyard_slice/courtyard_slice_stage.gd`（`_channel_wisps()`, `L322-360`）
  - 复用材质：`game/art_kit/B_media/thermal/brazier_smoke.tres`（`QuadMesh`）

#### 1. 为什么不合格（第一性原理病因）

1. 在水渠水面正上方 `y = +0.29 m` 生硬放置 12 个 `1.05 × 0.65 m` 的白色 `QuadMesh` 广告牌（`alpha = 0.23`），`52.5°` 俯视下直接看穿成 4–5 块飘在黑青水面上的灰白卫生纸片，破坏水面反射质感。
2. 违背触发源与相态一致性：脚本私自写死粒子，且水池全冻透后依然照常冒白烟。

#### 2. 怎么做才能合格（重构技术方案）

1. **方案 A（优先，最稳 M6 预算）**：移除 `_channel_wisps()` 广告牌粒子，改用紧贴水线的局域 `FogVolume`（严格限制在 `[水面, 水面 + 0.28 m]`），三维漂移噪波 + 池岸柔和衰减，并直接按 `CanalPhaseField` 未冻液面比例缩放密度（冻实即消散）。
2. **方案 B**：如确需离散薄雾丝，改接独立 `D03_lit_vapor_mist`（`ColdMist` 受光贴水模式）并严控亮度低于水面反射高光。
3. **验收门禁**：`CourtyardSlice.tscn` 1080p Metal 同机位对比确认水渠零灰白水印纸片且帧时变化 `≤ 0.3 ms`。

---

### `R04 · F03_arc_blade & F04_wave`（`A03` 开放传播前沿 & `A07` 闭合环形前沿）

- **状态**：`needs_recalibration / 隔离待 GS2 本构重构（已补基础受光与雾效，未删除，但尚未过族 ③ 无形场本构门槛）`
- **精确文件与关键位置**：
  - `game/art_kit/A_carriers/F03_arc_blade/{F03_arc_blade.glb, arc_blade.gd, arc_blade.gdshader}`
  - `game/art_kit/A_carriers/F04_wave/{F04_wave.glb, wave.gd}`

#### 1. 为什么不合格（第一性原理病因）

1. 虽已拆掉旧 `unshaded`/`fog_disabled` 并改了四层受光着色，但在 `IceAtomStudio` Mode 6 下仍能一眼看出：二者底层仍是 **`v1.1` 留下的乳白/灰白磨砂半透塑料弯月和塑料圆环**。
2. 违背 `§1.3.5` 族 ③（无形场与大气前沿）原则：空气压缩波不该有一层“像磨砂亚克力”的灰白填色外壳；一旦放到中庭石砖上方飞掠，主体填色过厚就会像飞出去一片半透明塑料飞镖/呼啦圈。

#### 2. 怎么做才能合格（`GS2` 重构技术方案）

1. **极大幅度抽干静态乳白实色，转向「高锐度折射 + 压缩锋线 + 共享世界扫掠」**：
   - 将面片内部漫反射不透明度压向近零（消除“磨砂亚克力弯月/白圈”感）；
   - 视觉主体改为：① 压缩槽区纯净的**深度保护屏幕背景折射错位**；② 迎风前缘一道极窄、带空气压缩锋利感的**掠射亮线**；③ 尾随马赫脊微弱空气畸变纹理。
2. **强化 `GS2` 共享世界扰动联动**：
   - 贴地飞掠时触发石缝扬尘与水面尾波；撞柱时通过 `front_segments / angular_alive_mask` 仅断开受阻分段并在柱缘散出局部涡流，其余分段完整继续传播。
3. **单原子验收门禁**：
   - 在 `AtomicStudio` Mode 6 与明暗对照石墙/水池背景前检验：不得呈现“半透灰白塑料弧/塑料环”，移动时背景砖石折射错位与前锋锐度清晰可读。

## 横版水口观察记录 · 2026-12-12

定位基准为 `d82cbb1` 的原实现行号。[同机位第一轮](../evidence/sluice/first_pass.png) 留作证据。原高扰动造型、旧馆场景和源纹理均保留。以下候选只在独立检视和横版样场取证，未经人审不得标成正式资产。

| 观察对象与定位 | 失真原因 | 重构与反证 | 留存边界 |
| --- | --- | --- | --- |
| 低扰动水柱。 `game/art_kit/A_carriers/water_volumetric_stream_v2.gd:543–551,689–730,853–875` 与 `game/art_kit/B_media/ice/water_ice_stream_phase_v2.gdshader:146–214` | 无风也有常量宽扁比、鳍、入口放大和外绕股，连续半径被二次放大。轴向锥缩不反映水量，背光大块发白，水与冰难区分。 | 保留 RMF 闭合环。以真实扰动插值回接近等面积的圆截面，弱流去外绕股，冰锁定后连续收敛至同一实心截面。沿原折射材质的物理弧长与流相位分配长笔触，霜纹受冰壳约束。无扰动白模先审，停流纹理应停，流动与冻结同机位复核。 | 保留原造型函数、贴图与高扰动分支。仅调整连续响应，禁止为横版另拷一套着色系统。 |
| 悬空积水。 `game/world_law/capabilities/advected_gather_stream.gd:601–659,1342–1369` | 水库水位被当成无限大地板，飞滴越过虚空也会发布落地和铺膜。 | 支持指定独立下游接收池，先作实体射线碰撞，再到实际水位结算。池面入流不得在空气里生成固体湿膜。无桥时亦应能看到水滴越过平台高度。 | 保留旧有地坪默认值和沉积原子，不在表现层按位置遮挡。 |
| 桥端脱落。 `game/world_law/capabilities/advected_gather_stream.gd:487–502,1044–1063,1195–1248`、`game/world_law/proxies/rigid_proxy.gd:260–320` | 水口原来仅有外形，承面落在更低的石台。提前交接易缺末端，整段下落后瞬时冲击会触发断裂，撞碎后还会看到未着色碰撞替身。 | 水口用与石圈同口径的环形碰撞。静止受约束水体等局部液芯实际耗尽再交接，不增加强度或锁住刚体。短水柱与完整水柱做对照。另需独立审查真实断裂后的碎片继承，发白方块不得验收。 | 保留原碎裂、重力和压力判据。此轮不把碰撞替身升级为冰片资产。 |
| 失支后的冰断面。 `game/world_law/proxies/rigid_proxy.gd:1065–1090,1173–1188`、`game/art_kit/stage/spell_readout_presenter.gd:541–581`、`game/art_kit/C_dynamics/medium_fracture_presenter.gd:732–815` | 曲面分段的物理分区已存在，但只对部分结构发布剖面，残段仍显示整条弧。给凸碰撞形上冰材质后仍可看出方角，几何与断口错位。 | 标明每个承力段占用的截面，只在已提交真实断裂的回执里更新残段。将原始体积表面和实际切平面交给既有裁切器，原有冰介质切面材质接管破面。验收看断裂前后同机位，脱落部分不能留在母体上。 | 保留现有碰撞分区和冰材质，凸面回退保留。裁切效果和耗时需另审，不将替身当成成品。 |

## 钟楼水口复议 · 断渠与水轮

2026-12-12。定位按本次开工时工作区，原片与[旧稿](belfry_study.md)留作对照。以下是原理上的退回，不能以润色旧片结案。

| 定位 | 病因 | 重建与检验 | 保留 |
| --- | --- | --- | --- |
| `game/art_lab/atomic_studio/sluice/flow_fixture.gd:32–79`、`BelfrySetting.tscn:55–114`、`operator.tres:7–36` | 取水来自封闭水箱，终点只有记录。固定口径乘固定速度发水，录像在结冰中途关闭供水，观众无法判断水从哪里来、堵后往哪去。 | 独立建模明渠、出水口、叶轮和下池。水先沿断口下落。以实际分流量、重力落差和到达质量驱动两边。全程请求引水，观察原瀑恢复及叶轮惯性。 | 原场景、操作库、石圈、对照图隔离保留。新工况复用基座与世界账本。 |
| `game/world_law/capabilities/advected_gather_stream.gd:411–458,754–817,883–952` | 自由流束的相分数经验式提前封喉。壳内变窄会引起堆料，脱流会使余水穿壳下落。 | 区分受约束截面与自由流束。前者用单位长度水、冰体积求内外半径，截面最小开口限制通量，封口后分开解上游和余水。先检验局部冻结、断供、改变来水、撤去约束。 | 保留自由汇聚和过冷冰浆路径。受约束、表面取热工况单列。 |
| `game/art_kit/B_media/ice/water_ice_stream_phase_v2.gdshader:126–155,199–213`、`phase_strokes.gdshaderinc:8–24`、`game/art_kit/A_carriers/water_volumetric_stream_v2.gd:555–571` | 视线与法线夹角决定了壳宽。流纹、扰动和冰皮共用位移，暂停时还像奔流。 | 保留 RMF 环与深度保护折射。截面半径来自质量，投影用同一局部轴，分开湿芯、空腔和固定的壳。速度趋零时去掉长线，检验白模、静水、流芯和封口。 | 保留原纹理、无新读数时的旧调用和旧拍摄证据。审美待用户评议。 |

### 断渠第一轮合看

以首次载入的版本定位，原始画面保留在[三帧对照](../evidence/sluice/mill_first.jpg)。

| 定位 | 原因 | 重建与复核 | 隔离 |
|---|---|---|---|
| `game/art_kit/stage/spell_readout_presenter.gd:218–231` | 两端都有坐标就租借流柱。四条常态水路占满四个槽，中段完全缺席。 | 根据实测通量序列区分明渠与空间流柱，只让空间载体租槽。观察同场四条水路外能否有引水、局部停流和独立结冰。 | 保留原池容量、旧流柱与旧录像。 |
| `game/art_lab/atomic_studio/sluice/MillSetting.tscn:32–99`、`mill_flow.gd:43–90`、`game/art_kit/B_media/water/receiving_pool.gdshader:20–31` | 分岔口与跌水起点间有一截干石，叶轮入口按过低初速反推截面时过粗。灯正对水面过曝，池面硬阴影形成假地平线。 | 连续连接分岔与跌水，给有落差的出口向下速度。灯退到后侧，池面取远景反射与局部受扰的泡沫，让池边渐融入远景。复看满水和近干。 | 保留初版画面、叶轮与水道原拓扑。 |
| `game/art_lab/atomic_studio/sluice/MillSetting.tscn:59–75` | 第一版承面与曲梁在交接时存在落差，自重冲击使冰先于落球断开。 | 复核白模接触面、分段形状和初始落高。重建拱座，维持原重力和破坏判据。若承载失败，照实记录。 | 原石座与受损状态保留截图，不锁定刚体。 |
| `game/world_law/capabilities/advected_gather_stream.gd:416–465`（受约束截面第一轮）| 局部堵塞后，把已经排空的窄喉也算进了余水的流量上限。下游几乎静止，让人无法区分停流与缓慢排水。 | 以最后封口分隔，只有与下游余水相连且仍然湿润的截面参与排空通量计算。看真实余量、尾缘和叶轮先后停下。 | 保留自由流束与旧流量规则的适用域，留下首次观察记录。 |
| `game/art_kit/B_media/water/receiving_pool.gdshader:13–28`、`open_water.gdshader:28–54` | 圆环过于整齐，石台与轮落在纯色水面，水尾像弯曲硬管。 | 以现有反射视口重建镜像，扰动由落点通量与冲量驱动，细分跌水边缘的明暗和破碎线。验收对照断流、满流和静水。 | 保留首版对照和原始扫掠网格，拒绝用恒速噪声滚动。 |

### 断渠复查 · 先做能撤力的水路

2026-12-12。定位以改造前本地版本为准。见[原机位](../evidence/sluice/mill.jpg)。保留 MillStudy、旧材质、驱动和原图供复查。以下均不挪作新样场的合格资产，不从旧样场导出走桥或承重结论。

| 定位 | 原因 | 重构及复核办法 | 隔离 |
|---|---|---|---|
| `game/world_law/capabilities/advected_gather_stream.gd:1449–1498`、`game/art_lab/atomic_studio/sluice/mill_operator.tres:47–52`、`MillSetting.tscn:68–78` | 落球在顶点右侧，只验证了下坡。圆管碰撞用外接盒，侧偏 16 cm 仍落在平顶。独立托座掩盖搭接不足。 | 用实际水面和冰底生成凸断面。可承载之前要有可见支点、重叠长度、强度与自重结算。白模叠加侧偏和正中、同落高、断开单岸。 | 保留原试验作为错误接触的反例。新水路不置跨空碰撞，后来加入的空心球只验证浸没、漂流和刚体接触。 |
| `game/art_lab/atomic_studio/sluice/mill_flow.gd:76–90,153–169`、`game/art_kit/B_media/water/open_water.gdshader:13–47` | 入口、出口和弧段的方向、水深和纹理各自重置。只在圆管上扣热，明渠永不受冷。 | 统一断面、体积通量和物质示踪。用 Blender 闭合浅截面，沿连续水路扫掠。横向支撑与水量分离，弯道平滑转向。将冷源另按空间覆盖和能量作用于所有湿截面，不复用圆管的局部热开关。 | 封闭管与旧明渠留在旧工况，先在无冰时验证分流、停供、错位和撤力。 |
| `game/art_lab/atomic_studio/sluice/Aqueduct.tscn:33–37`、`game/art_kit/D_events/D02_water_spray/impact_spray.gd:15–25` | 固定画布缺少深度，喷溅阵列随本帧流量骤灭。 | 拆成实体山城、拱廊、风与天空。单件白模审轮廓，关风、改视角检查。冲击按动量发射有寿命的独立粒子，断流后观察尾迹。 | 保留旧图和阵列，隔离在历史镜头。 |

### 浅水资产白模与首轮合看

| 定位 | 原因 | 重建及复核 | 保留 |
|---|---|---|---|
| `tools/asset_pipeline/build_river.py:198–222` 旧 `crags` 的逐面 solid 调用 | 重复顶点使 Blender 逐个翻转孤立三角面，白模出现大片破面。 | 整张山脊使用共享索引，以统一环绕从相同方向受光，复核白模后才上距离雾。 | 留[首轮白模](../evidence/sluice/river_ridge_old.jpg)及[旧山脊](../../../archive/vfx_source/river_prototypes/loose_faces.glb)。 |
| `game/art_kit/B_media/water/shallow_water.gdshader:59–75`、`RiverSetting.tscn:149` 初版 | 旧泡沫图的有效笔触在透明通道，误读红色会将水刷白。接收面引用了旧水池名，落水粒子与水面互不相认。 | 更正采样，按实际目标分派冲击，核对撤力的多落点。 | 留[首轮图](../evidence/sluice/river_first.jpg)。 |
| `game/world_law/capabilities/shallow_reach.gd:192–249,418–483,624–705` 的早期实现 | 同步撤力后各格仍被渲染为整片，横向约束消失却没有释放横向压差，只有池面能接收。 | 以实际分份的在途水团保留局部初速度，释放压头，检查沿途渠床与端面。让足够近的下游重新接住水。 | 保留[首轮图](../evidence/sluice/river_first.jpg)右上。 |
| `tools/asset_pipeline/build_mill.py:62–74`、`game/art_lab/atomic_studio/sluice/RiverSetting.tscn:87–94` 及 `game/world_law/capabilities/shallow_reach.gd:282–322` 初版 | 横截面试装时沿用低矮渠沿。左侧旧近沿高出床面约 0.20 m，常态水深已超过 0.30 m，石渠两侧在求解中默认无限高。实机还能看到球穿过弯道栏杆。 | 保留原件，按同一石作生成高渠壁，记下两边相对于床面的高度。侧溢分别结算，依据实测水深和弯道水位差出流。刚体碰撞由渠模三角面取得。对照无阻、近闸阻水、弯道投球。 | 旧 `millrace.glb` 继续只供原工况独立启动。留[首装与改造同机位](../evidence/sluice/river_bank.jpg)。 |
| `game/art_lab/atomic_studio/sluice/RiverSetting.tscn:148–152`、`river_flow.gd:89–92,141–143` 首次持续引流 | 轮轴只同水交换动量，轮模缺少刚体。提前撤力避开了投球穿轮。 | 可转动的 Jolt 刚体只留轴向旋转自由度，使用轮外形凸包。把水的角冲量交给同一惯量，下一步读回真实角速度。保持投球位置、落高和供水一致，分别持续与撤力。 | 原轮模保留。留[穿轮与受阻对照](../evidence/sluice/river_wheel.jpg)。只验证外缘，轮辐孔隙另验。 |
| `game/world_law/capabilities/shallow_reach.gd:192–249,624–705` 与 `game/art_kit/A_carriers/water/loose_water.gd:23–50` 中间稿 | 支撑一撤，把每个格子画成水团会暴露整片网格。尝试在相邻排间连接，又把不同横向位置串成了锯齿。 | 纵向连续的水只在同一条带、相邻排且间距允许时成面。保留各自质量，用体积反算扩展后的厚度。脱离主体的小份额才独立显示。看刚撤力、落池前和撞渠端三帧。 | 保留[首轮图](../evidence/sluice/river_first.jpg)下排，及[当前帧](../evidence/sluice/river.jpg)作对照。 |

## 冰水第一批 · 2026-12-12 工坊首次接入

[首次读数白模留档](../evidence/hydric/first_clay.jpg)。下列行号指首次读数版。退回的是检视态与参数化采样，源网格保留，未核准清库。

| 首次位置 | 原因 | 施工与复验 | 保留 |
|---|---|---|---|
| game/art_kit/B_media/hydric/rill.gdshader 第 22–31 行 | 通量换算出半径后，速度低处仍为圆截面。峰顶像等直径的硬弯管，流痕太贴齐 | 保留 Blender 161 个采样环，重分配两轴的截面积。用输运标记和重力方向控制展宽、偏摆与细褶，停供后不许继续造水。对照恒流与间断输入 | 水股、流痕原网格与首轮白模保留，禁删 |
| game/art_kit/B_media/hydric/terrace.gdshader 第 12–31 行、game/art_lab/atomic_studio/hydric/water_bench.gd 第 49 行 | 将单格内的非零温变全涂满，接触范围的台阶成为外轮廓，未区别已冻结的内部与正在变化的外缘。初态全湿，厚薄均只有完整矩形 | 保留 Blender 双面封边曲面。采用真实干岸掩码，重建局部质量梯度与带符号通量，窄带响应。平移热源，停热与反向应只留下实际冰水 | 保留场地矩形边界输入与首轮图。独立复验流形与穿透，不删除旧资产 |
| game/art_lab/atomic_studio/hydric/hydric_studio.gd 第 160–174 行 | 同体积的单尖和晶簇包围盒高度不同，套用一组相机导致尖端出框 | 分别以完整根、梢的范围重构取景。材质和白模锁同机位，旋转时可手动退镜 | 保留两个 GLB 原件。裁切图只作退回证据 |
| game/art_kit/A_carriers/hydric/shelf.glb.import 第 19–27 行 | [干岸接入后](../evidence/hydric/grid_lod.jpg) 世界有水、中心格非零，画面只剩一个角。平面自动简化消除了顶点采样所需的内部网格 | 参数域网格导入关闭自动 LOD 和网格量化，保留纹理压缩与 mipmap。换镜头和不规则干岸复查全部格点 | 保留原始 GLB 和失败图。修正导入设定，未替换原件 |
| game/art_kit/B_media/hydric/terrace.gdshader 第 2、72–88 行，facet.gdshader 第 20–37 行 | [首轮参考光](../evidence/hydric/first_lit.jpg) 封闭水面以双面透明绘制，背面因三角形提交次序浮到近处。晶体的内散射和顶光叠加，暗面失去层次 | 封闭面剔除背面，载体、冰层、相变薄线分配一致的透明次序。晶面用宏观法线、晶轴深度与窄反光分层。单件和透过薄冰的水面均重查 | 保留首次图和原 GLB，无旧件清除 |
| game/art_kit/B_media/hydric/terrace.gdshader 第 26–34、60 行 | [冰厚时侧壁中缝](../evidence/hydric/shelf_seam.jpg) 来自顶面和底面的中线尚未完全收拢就按湿度裁掉片元，双面模式下被背面遮住。顶面纹理重复明显 | 在单格过渡宽度内让上下两片到达共同边界，裁切移至闭合以后。多尺度错开纹理相位，检视旋转、侧看、水和冰层的合成 | 保留断面图和源网格，重看相同视角后才纳入同机位对比 |
| game/art_lab/atomic_studio/hydric/water_bench.gd 第 13、73–76、104–111 行 | [首轮切换入口](../evidence/hydric/ports_first.jpg) 上空投放的初速度接近零，按体积流率折算的截面过宽。取现水时改变入口，原试台没有表现从水池到新入口这一段位移 | 以不同飞时提供明确落向的入场速度。远端进料也走 OpenWaterReach，切换后旧批次按原到期时刻交接。复验同时在途的两批水及断供后的尾端 | 保留首帧组合图。原通用输运器与网格仍用，禁止靠瞬间调细水管遮蔽问题 |
| game/art_kit/A_carriers/hydric/volume.gd 第 14–19 行，game/art_lab/atomic_studio/hydric/water_bench.gd 第 140–153 行 | [运动复核](../evidence/hydric/before_motion.jpg) 整株等比缩放使外围晶根离开原处，空中入料当步全送走导致起点像一截断管 | 把根坐标写进每支晶体的 UV，围绕各自的根分开增长，尺度行列式保持与体积相等。将入料口留存量显式保留在账本，以同一闭合体读取，旧批次自行排空 | 首轮图和工艺参数保留。改进本批参数域，原有 v2 冰晶与水流资产不动 |

## R05 · 凝聚液体被预制外轮廓锁死

- **位置**。旧工坊 `game/art_lab/atomic_studio/hydric/water_bench.gd` 第 5、60–70 行持有 `CohesiveVolume`。`game/world_law/capabilities/cohesive_volume.gd` 第 45–48、113–124、145–160 行以球半径计算碰地、惯量与读数。`tools/asset_pipeline/build_hydric.py` 第 110–129 行烘出 `drop.glb`，`game/art_kit/A_carriers/hydric/Globe.tscn` 第 3–10 行和同目录 `volume.gd` 第 10–20 行将一个总量施加给整个网格。
- **病因**。质量到体积的换算可用。单中心、单半径与固定连通拓扑无法表达两端不同受力、颈部失联、悬空端仍在移动时另一端入池。调大赤道、调色或增面都不会改变连通性。
- **重构与复核**。按[连续液体蓝图](continuous_water.md)，由原账本约束一批可运动份额，借已有封闭采样域取光线入口。体积、变截面与水深共用一次占据提取，白模材质用外置空间着色器、实体深度、无伴随特效。中断、局部着地、再提起、断口中空、视角变化与每份权重守恒都要独立核对。验证时发现的贴地残留凸点，须由底部支持与竖向速度决定浅层份额的合并，不得画遮罩抹掉。
- **留存**。保留原 F9 入口、脚本、制作源、GLB 与材质供回看。清单中一同标记的冰、反力及装配件只表示本轮不接入，没有据此判废独立用途。F10 只检视新的液体假设。在独立复核和替代方案获批之前不删改旧件，不把旧件计入生成能力。

## R06 · F10 旋转时像画了银线的玻璃

- **位置**。行号按[首版录像](../evidence/continuity/water_brush.mp4)对应的工作区。 `game/world_law/capabilities/liquid_parcels.gd` 第 101–107、118–123 行，`game/art_lab/atomic_studio/hydric/parcel_bench.gd` 第 16–39 行，`game/art_kit/B_media/water/parcel_brush.gdshaderinc` 第 43–92、107–149 行。
- **病因**。一次划拨全部水，全局阻尼快速抹去局部速度差，持续给绕同一个轴的转矩。前表面持久银线和固定反光能标出物质位置，却无法显示内部逆流。后表面只用来估厚。见[用户退回的转动近景](../evidence/continuity/water_turn.jpg)。
- **重构与复核**。在同一实验台按真实库存逐份进水，改变入射动量并保留切向自由。先看白模和穿过体积的速度读数，再在同一占据场中检视受扰动的内部介质、随法线变化的反射和受深度限制的背景折射。对调入射偏心、断供、撤力与静置分别检视。禁止时间滚纹、全局旋转和形态专用网格。
- **隔离**。首版录像、同机位图、F8 明渠、F9 旧工坊和白模证据原位保留。按用户授权在 F10 原链路演进，不改上层法术、主场景入口或项目默认相机。新画面待用户评议。

## R07 · 单体恢复力和整面蓝光让悬水显得像果冻

- **位置**。按 [旧版逐文件指纹](fluid_delivery.csv) 定位。游戏目录下 `world_law/capabilities/fluid_motion.gd` 第 33–41、110–164 行把重力补偿、质心制动、中心弹簧、轴向伸展、压扁与分离合为一个力。`art_lab/atomic_studio/hydric/parcel_bench.gd` 第 60–95 行将抽水开关和总力耦合。`art_kit/B_media/water/parcel_brush.gdshaderinc` 第 206–264 行、`liquid_light.gdshaderinc` 第 1–23 行控制整面水色和持续轮廓光。
- **病因**。用户指出[石池原片](../evidence/continuity/cistern.mp4)像果冻。关供后每个体元持续被拉向同一点，接近球形。入口及脱离的最小单元约 10 L，白模末端易呈圆珠。纵深统一补蓝、掠射亮圈及高密度纹理盖住真实背景。不能从画面推断黏度数值。原方案也无法检验只撤边界时，水能否保留既有动量。
- **重构与复核**。保留 Blender 封闭采样域和同一占据场。只在接触允许面时结算法向冲量，另计取水初速、重力补偿、引导和定向驱动。无全域回正。先在 F10 的 PURE_CLAY 单独检视入口、受力、分合与下坠，再从同一视角检视外置 `unshaded, cull_front, depth_draw_always` 水材质。由水深和背景决定透光，流速差与真实卷气决定断续的短波高光。无风、无扰动时不滚动。独立验收水花和膜层，关掉时不影响轮廓。
- **隔离**。保留旧录像、对比、哈希、F8 和 F9，不挪走任何旧资产。按本次用户授权在 F10 原入口及 v0.5 扩展点重构，冻结 v0.3。新证据与旧证据分目录，复核不替代用户签字。
- **开工原件**。[F10 改造前的 12 份未跟踪游戏源文件](../../../archive/vfx_source/river_prototypes/F10_before_constraints.zip)按工作区相对路径只读归档，逐个核过开工时的 SHA-256。内含当时的水体、入口、材质及检视场源码。只供查阅差异，依赖仍在项目中，不能单独运行。不得直接解包覆盖当前工程。

### R07.1 · 首次独立施力的白模

- **位置**。本轮首次白模，`game/data/magic_v0_5/flow/clauses/keep_inside.json` 的 `geometry.radius_m` 为 0.665，`balance_weight.json` 的 `max_accel_m_s2` 为 10，`draw_liquid.json` 的 `speed_m_s` 为 3.7。`game/world_law/runner_ops/flow_operations.gd` 第 75–104 行将入流指向偏心目标。
- **病因**。四个独立节点可以托水，完全抵消重力的长直进水却像一根等粗实杆。离心运动与偏大的允许区让蓄满状态仍像一圈中空的大水珠，分散后单份水比例过大。该现象可由同一运动内核产生，不能靠填补中央空隙修正。
- **重构与复核**。用相同图分别改变区域、重力抵消上限和入射方向，重新检查压力能否交给内层、变截面和空中断口是否成立。保留中空的物理可能。若运动已断开，不得人为焊接。局部真实连接才可贡献扫掠。白模通过后才调色。
- **留存**。保留[首轮同机位白模](../evidence/flow_constraints/first_clay.jpg)和参数以供对比。只改本批可调整的条款和通用能力，不删除任何既有场景、资产或历史录像。

### R07.2 · 接入原主动引导动作后的手势

- **位置**。原件 `game/assets/animations/mage_motions.tres` 的 `channel_loop`、`channel_release`、`channel_interrupted`。对应 `tools/asset_pipeline/retarget_character_motions.py` 原第 51–60、440–447、527–535 行。复核场地为 F10 石池侧面，单独显示角色。
- **病因**。旧动作左上臂仅按胸口偏转少量摆动。循环起点肩高约 1.29 m，腕高约 0.94 m，空手垂在腰间。右臂卸力时又做了一次大幅前挥。肩后看不清持有和松开的区别，断供和解除也容易混淆。
- **重构与复核**。保留现有 Blender 人形、手杖骨骼、贴图和材质，沿原 FK 与落脚烘焙链给空手肩、肘与腕分开制曲，循环固定脚步，卸力先翻腕再落肘，意外中止独立回收。导出可选的引导动作库，保持原节拍，姿态只认主动施法生命周期。F10 先单看白模和侧面轮廓，再看肩后参考光。关供不收手，解散、断蓝各能收势，必须可以卸下整套动作库而不影响水。
- **留存**。原动作库和其他关卡绑定保留。仅本次获批的检视场可选用补充库。保留[同机位侧面动作](../evidence/flow_constraints/gesture.jpg)与[主动和被动收势](../evidence/flow_constraints/release.jpg)。无指节骨骼，不宣称逐指演出。

### R07.3 · 指尖残留下肢蒙皮权重

- **位置**。`game/assets/models/characters/mage.glb`（SHA-256 `ec81cf42398520d0750fd4b0aeb8282d3b114df0b2434f43ffe828e14e08aa92`）首网格首图元 JOINTS / WEIGHTS 0、1，两组均须看。来源见 `tools/asset_pipeline/rig_and_bake_characters.py` 原第 158–197、1590–1612、1750–1765 行。绑定姿态例点 (−0.602, 0.864, −0.033) m。
- **病因**。绑定时靠近衣摆的左手，受热权重扩散和后续权重调整影响。实查该点髋、左大腿、左小腿权重约 0.154、0.108、0.023。试调多组腕角均有下坠。握杖手不涉及该问题。材质或更强烈的手势不能修正这条牵拉。
- **重构与复核**。按腕和前臂原有权重选择手部，保护肘部、肩和披挂，移走混入的髋与腿骨权重，在原有合法影响间归一化。沿 Blender 蒙皮数据链导出同名骨架的可选改版。索引、顶点、法线、UV、衣料、贴图、骨骼与插槽保持。先看 F10 单件白模，手伸出后不可再从指尖拉出尖锥，然后以相同机位看参考材质、循环与松手。换回旧皮肤应能重现问题。
- **留存**。旧 GLB、旧动作、原关卡与已有签收证据不动。授权范围内只在 F10 石池挂接修正候选。保留同姿势的[白模](../evidence/flow_constraints/wrist_clay.jpg)与[参考光](../evidence/flow_constraints/wrist.jpg)对比。全局替代另审。

## R08 · 小量无法取出，断口露出玻璃珠

- **位置**。以下均指[第一批指纹](flow_delivery.csv)对应的旧版。F10 的 `game/art_lab/atomic_studio/hydric/parcel_bench.gd:18–20,133–146,185–193`，`game/world_law/runner_ops/flow_operations.gd:70–110` 和 `game/world_law/capabilities/liquid_parcels.gd:60–97` 把 9,980,000 mg 同时用作流量门槛和受力单元。另见同目录 `fluid_motion.gd:93–134,230–261`。载体 `game/art_kit/A_carriers/water/liquid_projection.gd:18–150`，光学 `game/art_kit/B_media/water/liquid_occupancy.glsl:49–81,250–362` 和同目录 `parcel_brush.gdshaderinc:188–336`。旧证据见[分离](../evidence/flow_constraints/boundary.jpg)与[形变](../evidence/flow_constraints/forms.jpg)。
- **病因**。8 L 低于一份，低流量积攒后间歇出水。邻接在每次子步枚举全域，直接缩小单元不可扩展。几何在失去邻居后退回等向核，轴向速度差和缩颈历史丢失。背面光路、整圈亮边与高反差透镜进一步强化独立玻璃感。各项影响须隔离复核，不能凭画面给百分比。
- **重构与反证**。按[六项生产单](flow_resolution.md)先分开毫克计量、局部运动预算和连续表面。沿用既有包围载体、占据场与物质坐标，不制作水球网格。用当前分配、局部形变和有效历史决定核的主轴和横截面，密度校准只领一次体积。白模看断流、平移、弯折和接地，通过内部检查后再沿原空间材质路径改薄厚透射、破碎掠光和内流，固定同一物理轨迹替换光学。渲染层不写回相变或受力。
- **隔离留存**。本次获准重构 1、2，先保留旧输入与原件快照，再沿原链替换。第一批影像、指纹与 R07 存档不动。保留[本次改动前源件](../../../archive/vfx_source/river_prototypes/F10_before_resolution.zip)，不挂回运行场。新候选单独复核，审美待用户决定。

### R08.1 · 细股抽取时的池口

- **位置**。旧版 `game/art_kit/A_carriers/hydric/terrace.gd:63–69,104–118` 发送抽取强度和法向速度，`game/art_kit/B_media/hydric/terrace_surface.gdshaderinc:27–36` 重建接触。可在 2 L/s 抽取时复核。
- **病因**。同样的出口速度下，速度水头被池深裁切到同一上限，隆起宽度也固定。细股在池面长出与大流量近似的水丘，容易被误读为接缝或新水源。
- **重构与反证**。保留原池面网格和连续高度材质。负抽取扰动代表当步实际通量的平滑读数，用其横截面比例收窄上升影响和高度。无流、正向冲击和无水不得产生额外水头。F10 单看池口并切大小流量，再看与水股交接。
- **留存**。上方 R08 的原件包按基线追加这两个原件。先核对旧件和第一批指纹，原影像不动。新候选只替换同一高度函数，签收另审。

### R08.2 · 旋流里看不清卷气、运动和消散

- **位置**。旧件 `game/art_kit/B_media/water/liquid_occupancy.glsl:190–248`、`game/art_kit/A_carriers/water/liquid_skin.gd:6–19,79–94,132–151`、`game/art_kit/C_dynamics/hydric/parcel_paint.gd:140–169` 与 `game/art_kit/B_media/water/parcel_brush.gdshaderinc:139–185,267–315`。以第一批指纹为准。
- **病因**。空气记录随运动采样槽位创建和退役，补采样和合并会影响记录寿命。反复以同一槽位散点，按固定毫米阈值删除，缩小水量后大部分细泡刚生成就达不到阈值。入口和大应变之外缺少贴着翻卷表面吸入的细节。整面笔触和亮点掩盖少数真实移动的空气，照片上难以判断是内部气泡还是表面光斑。刚体自转本身没有卷入空气的充分条件。
- **重构与反证**。保留 C27 的 GPU 载体和 B03 的深度光路。空气从真实外露界面、入流与局部非刚体应变取样，槽位独立随速度场输运并有浮升、消散、穿出边界的处理。细分继承材质坐标，不伪造供水。粒径不能按旧参考尺度一刀切。F10 只读切换正常、关闭离散气泡、单看气泡，固定相机同帧观察，静水、纯平移、断供和重新进入单独复核。气泡不向世界写新水量，不引入独立表演时钟。
- **隔离留存**。本条所列源件均已留在 R08 的原件包。保留旧画面和新旧对照。签收另审。

## R09 · 高速细股在体素中断成珠节

- **位置**。以[上一轮指纹](resolution_delivery.csv)为基线。原件 `game/art_kit/A_carriers/water/liquid_projection.gd:168–199,220–235` 划分实际输运截面，`liquid_skin.gd:6,65–79,269–296` 分配整域纹理。同链路的 `game/art_kit/B_media/water/liquid_occupancy.glsl:53–65,450–497` 在格心积算，`liquid_surface.gdshaderinc:19–31,53–69` 沿观察射线取样。只退回这条链在长距离、薄截面下的表现。原先短距离取水与厚水卷气的签收不变。
- **病因与复核输入**。F10 仅接创生供给，出口随动，8 L 工作容量、2 L/s、5.45 m/s，固定 60 Hz 的第 65 帧。原始输运段相接，前几段的端点差在 0.1 mm 以内。细股近口物理直径约 22 mm，整域同时含远处落水，Z 方向 4.30 m 只分到 72 格，间距约 60 mm。直接在格心采密度再插值会周期性采空，射线步长也可能跨过细股。换材质仍会断。
- **重构与反证**。沿用 A02/A10 和 A09 的同一包围载体、密度合成、体积份额与深度输出。以世界确认为连续的有限输运段作局部截面求交。粗网格只提供候选位置，细股按真实截长和分得的体积复核，替换该份低分辨率贡献。不能给全体水增加采样或画另一根专用管线。碰撞、失去相邻段与停流的端面要能断开。检视 8 L 和 64 L 的独立白模并保留同机位对照，再复核弯转、断口、厚水、接地、显存与耗时。
- **隔离留存**。原件按上一轮文件指纹复核后存入[施工前源件包](../../../archive/vfx_source/river_prototypes/F10_before_supply.zip)。保留上一批图像与证据。此轮仅在获准的 3B 出口交接范围里验证候选，原件不挂回运行场。最终审美待用户决定。

### R09.1 · 调整出口意向，撤下杖端试件

- **位置**。仅指[本轮临时试件](../../../archive/vfx_source/river_prototypes/F10_socket_draft.zip)内的 `game/assets/models/characters/MageStaff.tscn:1–9`、`game/art_lab/atomic_studio/hydric/gallery.gd:22–31`、`game/data/magic_v0_5/flow/clauses/emit_liquid.json` 的持续直射参数与 `assemblies.json` 中的端口选择。角色原件与此前石池动作未判废。
- **病因**。细而匀的流量、单一出速及向低处的长抛线把出水误读成生理排水。肩后机位转向时杖身遮住来水，缺少“空间在打开”的可见原因。高精度重建仅解决连续性，不能改变这种读法。
- **重构与反证**。按用户更正，撤掉本轮手持绑定。让世界许可指向独立的固定或可移空间点。用真实流量、初速与开度组织喷涌。A12 检视空心、前后错层的收尖弧与透光边界，B08 以深度保护的渐弱辉光显形。关标记不改流量，单看标记不生水。关供后亮度回落，旧水继续运动。低流量的技术取样保留在检视台对照。
- **留存**。本轮试件独立留档后移出活动场景，用户已明确撤回杖端演示。旧版手持资产和此前的运行入口原位保留。新候选的审美仍交用户签收。

### R09.2 · 输运细段与厚水的交界，开口层次

- **位置**。仅针对本轮首个空间端口候选。[首样留存](../../../archive/vfx_source/river_prototypes/F10_first_opening.zip)内 `game/art_kit/B_media/water/liquid_occupancy.glsl:471–510`、`liquid_surface.gdshaderinc:34–50`、`parcel_brush.gdshaderinc:156–170` 及 `game/art_kit/B_media/optical/filigree.gdshader:26–34`、`caustic_lens.gdshader:21–27`。
- **病因**。F10 的 64 L 复拼样本，固定步第 35 帧。序号 12、13 相连且属于同一物质域，细段在约 0.073 m 处结束。候选区却扣走整格的扫掠项，体素一侧的厚水被一起减去，形成平切缺口。检视台床面还会将段索引当成水深。辉光则因密集弧面叠加与内层高亮在相同位置饱和而吞掉边缘。
- **重构与反证**。保留原有体积、扫掠、水深与总密度四通道，另存细段行号及仅属细段的密度。前表面、法线、透射厚度用同一求值。水中断开时不可越域续接。白模确认转接、透光与地面后分别核查辉线透镜，削弱填色、保留细部与负空间。关任一光层都不能影响水量、过程或碰撞。
- **留存**。原样按上述路径单独封存，连同 R09 的初始源件保留。此处仅调整已授权的 3B 交接候选，不改变上一批验收结论。

### R09.3 · 小容量的峰值与细股接缝

- **位置**。[改前留存](../../../archive/vfx_source/river_prototypes/F10_peak_sampling.zip)的 `game/world_law/runner_ops/flow_operations.gd:128–140` 分配每步来水，`game/world_law/capabilities/liquid_parcels.gd:68–86,144–208` 设置标称量、上限与合并，`game/art_kit/A_carriers/water/liquid_projection.gd:178–216,245–262` 依连续区间求截面。
- **病因**。8 L 开放域，60 Hz，峰值附近每步约 133 g，标称 99.8 g，上限 144.71 g。刚过标称值就切成两份，时段、截长突然减半，邻段可能提前退出薄流求值。第 38、55 帧可见开阀中段出现断节。和 R09 格心漏采不同，此处须先改进输运份额的离散方式。
- **重构与反证**。以真正的单份上限确定最少分片数，将已付的整数毫克和时间均分，余数逐份分配。低于上限的来水保留完整时段。不能拿一条强制连续的模型覆盖缺口。用相同输入看 8 L 与 64 L 白模，重看启闭、绕行、低速聚水、单份上限、失联与各步频总量。
- **隔离留存**。上列原始分配、合并、投影与条款均原路径归档。本轮仅比较 3B 的交接，未替换已签收美术原件。改后审美待定。

## R10 · 稀疏汇入时近景出现放射状排线

- **位置**。初版 [F10_air_first.zip](../../../archive/vfx_source/river_prototypes/F10_air_first.zip) 内的 `game/art_kit/B_media/droplets/falling_water.gdshaderinc:47–89`、`game/art_kit/A_carriers/droplets/drop_projection.gd:36–62`、`game/data/magic_v0_5/flow/clauses/align_inward.json:99,120–121`。同包有运动第 40、125、321 步的近景与标准机位。
- **病因**。同一簇的多条长痕共享过窄的采样时间区间和明亮的头部，放大后可辨认一组平行的亮针。速度全对齐在较短时间内抑制横向动量，放射线强于自然的下坠和转向。截取遇到流量余数时，分开的两份仍共用原来的显示键，后续可能读到错误的前序。
- **重构**。保留通过单件白模检查的针形、偏心液滴和渐细载体与 UV2。分清独立轨迹标识与母份额，按实测速度、压缩和剩余质量重建时域滤波。保留深度测试，使用透明混合和灯光反射限制强高光。缩短常态雨丝，调节液滴和长尾的数量、相对采样延迟与粗细。先单改导向响应看收水率，再固定运动切关长尾、反光和密度核对。近景不能出现成排飞针，停下受力后旧雨仍按惯性离开。
- **隔离留存**。原件与画面按原路径封入上述包。它们只代表 3C 开发中退回的候选。本轮仅继续制作获准的 S05–S06。保留首版证据和此前的验收版本，不作最终审美签收。
- **复核**。保留[三件独立载体与工作白模](../evidence/flow_precipitation/parts.jpg)、[同机位动作](../evidence/flow_precipitation/pair.mp4)和[移出原点对照](../evidence/flow_precipitation/height.jpg)。当前用真实运动历史分配短痕，部分移交使用不同轨迹标识。高速来水在近镜仍能读出分组，最终笔触密度和反光强度待用户评议。
