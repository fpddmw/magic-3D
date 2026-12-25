# 不合格资产析因、隔离台账与重构技术方案（`v2.0`）

> 依据根目录 [AGENTS.md](../../../AGENTS.md) 第 6 条「先析因留档，再做处置」铁律及 [atomic_presentation_blueprint.md §1.3.5](atomic_presentation_blueprint.md#135-本构正交律空间约束--四大物质本构族--共享世界借力彻底废除死网格换皮)「本构正交律」建立。  
> **规则约束**：  
> 1. 凡判定为不合格的资产，必须先指出它违背了哪一条物理本构或原子原则，并将原因剖析、可执行重构方案与验收门禁写入本文件并经核准，**否则严禁直接删除**；  
> 2. **严禁对骨相或本构范式错误的底子做表面抛光**（如盲目减面、强行补贴图、或在死塑料布上雕花凑合过关）。

---

## 一、隔离与待重制台账总览

| 编号 | 资产名 / 节点 | 所属本构族 & 空间域 | 所在路径 | 当前状态 | 对应路线图归口 |
|---|---|---|---|---|---|
| [OS-AT](#os-atelier) | 游戏面、内裙接触、编辑本与远档虹膜 | World 人物 | Gaze03 派生样 Proof 至 Cloth05、Edit01 | 研究件留存，交 Atelier 看样 | [4.2–4.4](old_sea_character_production.md#game-dress) |
| [OS-CL](#os-clasp) | Gaze02 斗篷扣处跳褶 | World 人物 | 左肩扣与胸肩支撑 | 保留 Gaze02 和试件，用户保留 Gaze03 | [肩扣返修](old_sea_character_production.md#clasp) |
| [OS-E](#os-gaze) | Gesture04 注视与合睑 | World 人物 | R09 眼部在整装中的驱动 | 前版与试件保留，Gaze02 待看样 | [高模收尾](old_sea_character_production.md#gaze) |
| [OS-H](#os-gesture) | Drape02 掌指与持杖 | World 人物 | 肩肘腕、掌弓、杆身接触 | 保留 Drape02，另存上肢版本 | [双手与上肢](old_sea_character_production.md#hand-acting) |
| [OS-RM](#os-robe-motion) | R09 沿用 S89 穿戴与动作 | World 人物 | 服装高模与 M10 | 留存两版，另存穿衣修订 | [长袍与动作](old_sea_character_production.md#robe-motion) |
| [OS-F89](#os-face-89) | S89 女法师头面 | World 人物 | 整装 05 和 33b | 保留原版，另做头模 | [人物返修](old_sea_character_production.md#portrait-rework) |
| [OS-C1](#os-c1) | 女法师头部 r01 | World 人物近景 | `game/art_lab/old_sea/c1/FemaleHead.glb` | 旧稿只读，新稿另交评图 | [头部重制](old_sea.md#head-study) |
| [OS-C1-A 至 D](#os-c1-faces) | 同底网四人试作 | World 人物造型 | `tools/asset_pipeline/old_sea_world/workbench/recipes/faces/` | 造型退回，原方案留作工具试件 | [人物生产](old_sea_character_production.md) |
| [OS-C2-B](#os-c2-body) | 女法师衣下结构推算与两路全身适配 | World 人物造型 | `world/c2/design/body/`、`world/c2/fit/` | 衣下结构与 03c、04g 退回，对照保留，撤回选底建议 | [八组重审](old_sea_character_production.md#body-prep) |
| [OS-A09](#os-run-turn) | 跑弯时内侧大腿相交 | World 人物动作 | [弯道第一遍](../evidence/old_sea/world/c2/motion/gaits/stride/plates/pass.jpg) | 保留原层，叠加让位 | [跑姿](old_sea.md#movement) |
| [OS-A08](#os-run-track) | M09 收腿向外绕 | World 人物动作 | [B01、B02](../../../tools/asset_pipeline/old_sea_world/c2/motion/gaits/M09.motion.json) | 保留原版，另存修正 | [跑姿](old_sea.md#movement) |
| [OS-A02](#os-motion-linear) | 动作交接中体积收缩 | World 工作台 | [首版表面差](../evidence/old_sea/world/c2/motion/records/linear.json) | 线性近似留作对照 | [动作交接](old_sea_workbench.md#animation) |
| [OS-A01](#os-motion-block) | 女法师持杖分姿 M01 | World 人物动作 | [失败帧](../evidence/old_sea/world/c2/motion/records/M01-contact.json) | 仅分姿对照，右肘挤压退修 | [人物动作](old_sea_character_production.md#motion) |
| [G1 笔触](#g1-travel) | 检视台整组运动叠画 | 时间编排与宿主绘制 | [同一步 C/D](../evidence/coil_snap/ice.mp4) | 建议仅留诊断，待用户评议 | [A01 取舍](generative_presentation.md#a01-review) |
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

### R11 · 首次活动固相与冷凝白模

- **位置**　[隔离原件与三张白模](../../../archive/vfx_source/river_prototypes/F10_phase_first.zip)。档内 `game/art_kit/B_media/matter/support_field.glsl` 第 51–62 行、`solid_surface.gdshader` 第 4–12 行、`mist.gdshader` 第 9–23 行、`game/world_law/capabilities/thermal_plume.gd` 第 89–95 行。
- **病因**　凝固的质量和连接已存在，纯径向核却把外表磨成蜡团，断口缺平面。冷凝处把大密度线性累加，轴向阻力又没有卷吸，白模只剩不透光的柱。
- **重构**　从真实固相体积重建有方向的晶面，保留边缘倒角，仍按总体积反解等值面。厚度与断裂标志读取本体。热羽引入随浮力和速度变化的局部卷吸，把湿量沿视线积分为透过率。只对已冷凝量散射，保留被遮挡背景。分别查看单件白模、参考光和同机位切面。
- **留存**　2026-12-14 保存首件，原压缩档不参加运行。继续当前批次已授权的活动固相和热羽候选，历史 F9 和旧冰材质原件不改。

## R12 · 汽化与冷凝雾，暂缓

2026-12-19　[主线Ⅲ-D](air.md)已在精细物质工坊恢复局部汽化与湿雾输运检视。新增[侧风与冷端对照](../evidence/air/README.md#condensation)。仍缺沸泡生成、干湿平衡与任意局部灯光检验，保留本条待评。下文的暂停及留存范围对应第四阶段，原录像、着色器与账目继续可查。

2026-12-14　用户要求暂停。以下为第四阶段交付后的评议，和 R11 的首次白模分开。恢复这项工作前不改热端。

- **位置与证据**　[实机，1.1–1.9 秒与 3.2–5.6 秒](../evidence/matter_phase/cycle.mp4) · [同机位白模，下排](../evidence/matter_phase/atoms.jpg) · [质量与热量记录，vaporpath](../evidence/matter_phase/exchange.csv)。[汽化交接](../../../game/world_law/capabilities/parcel_phase.gd#L216) 第 216–225 行，[卷气](../../../game/art_kit/B_media/water/liquid_occupancy.glsl#L245) 第 245–289 行，[气团与回液](../../../game/world_law/capabilities/thermal_plume.gd#L74) 第 74–130 行，[雾的着色](../../../game/art_kit/B_media/matter/mist.gdshader#L7) 第 7–53 行，[光源采样](../../../game/art_lab/atomic_studio/hydric/continuity_studio.gd#L637) 第 637–641 行。
- **病因**　既有气泡读卷气，汽化量直接移交气团，水面上看不见局部产汽和逸出的过程。第 252 步还剩约 91% 的连续水，拉远和雾遮挡已使起点难辨。气团各自扩张，缺少共同卷动。水波法线与固定受光使雾呈白色纤维束。在没有续供和额外换热时，按质量等比散热、整团交回液滴会使不同气团经历近似相同的冷却时长。
- **恢复时的候选修法**　先在固定近景只加热一侧。把局部汽化通量和逸出位置传给液面，区分卷入的空气和受热产生的汽泡。弱蒸发允许无明显沸腾。气相仍由世界持有，只让可见凝结份额参与体积散射。沿用现有体积边界与深度截断，先验白模能否随横风卷开，再验参考光下的透光、局部光源与笔触。分别测试停热、干燥消散与遇冷凝结，避免把回落写成定时收尾。
- **留存**　原代码、白模、录像和收支原位保留。继续允许核对汽化去向。本项不阻塞固液工作，不做替换、清库或新的雾资产。

## R13 · 冰的外形暴露了采样分布

2026-12-14　用户反馈当前冰体呈团块或串节。讨论期只登记问题。用户随后授权按[本批方案](solid_growth.md)继续，先留档再重构。

- **位置与证据**　[当前固相白模，上排](../evidence/matter_phase/atoms.jpg) · [来水落点，右侧](../evidence/matter_phase/stream.jpg) · [冻结剖面](../evidence/matter_phase/shell.jpg)。[结构采样](../../../game/world_law/capabilities/solid_network.gd#L45) 第 45–60、270–291 行，[体积提交](../../../game/art_kit/A_carriers/matter/phase_volume.gd#L118) 第 118–139 行，[固相场](../../../game/art_kit/B_media/matter/support_field.glsl#L52) 第 52–87 行，[冰面着色](../../../game/art_kit/B_media/matter/solid_surface.gdshader#L53) 第 53–106 行。
- **病因**　每份固相按质量得一个等效半径，采样序号又决定局部晶面朝向。取面把这些小晶面的外包络和密度混合。水团冻结后布满等尺度凸起，薄水流冻结后出现一串节。厚度吸收和灯光反射已有，但霜白、夹杂与纹理裂线在大部分表面同时出现，掩盖了致密大面和真实断口。重排物理样本不应改变宏观晶体数量。
- **候选重构**　原地冻住时保留水面、薄层或细股的局部轮廓，按实际固相体积推进冰水界面。定向长晶另需明确供料、晶核和生长方向。相邻区域共享晶向，晶面边界不随运动采样编号分布。沿用现有体积边界、厚度积分与场景光，先验白模，之后才将夹气散射、受损裂面与融水湿边分别绑定到世界读数。无相应事实时不补装饰。
- **留存与复核**　保留 F10 原件、第四阶段证据及 F9 [尖晶](../evidence/hydric/needle.jpg)和[晶簇](../evidence/hydric/cluster.jpg)历史参考。先比较等量、同形、不同采样的白模，再比较单侧冻结和局部融穿。检查空隙、接触、失去支撑及回液是否吻合。原件已[独立留档](../../../archive/vfx_source/river_prototypes/F10_solid_R13.zip)，既有证据保持原样。


## R14 · 连通切面首次白模，斜面露出接缝

- **位置和证据**　2026-12-14 的[首轮白模及完整源文件](../../../archive/vfx_source/river_prototypes/F10_solid_R14.zip)。档内 `section_projection.gd` 第 40–48、92–104 行，`support_field.glsl` 第 84–121 行。`cfs_0157` 为斜向轮廓，`cb_0157` 为薄层接缝，`cs_0255` 为半冻结，`cs_0367` 为整团冻结。
- **病因**　窄段在接合处仍保留倒角，轴向距离过早占据法线。相邻平行供料的侧棱彼此可见。冻结中的近邻按最大单点影响选择外包面，局部切换引入孔洞。全冻后宽核密度先达到取面阈值，削弱了大平面。
- **重构**　定向截面只在裸露的端面倒角，内部沿共面段延伸距离场。薄层用实宽与厚度决定接缝，沿宽面连续重建。原位冻结保留无方向的内部核，削切面从多个相连体积求出。贴地层按接触距离压低法向核并铺开切向核。沿用同一体积反解及前表面深度。复查长轴、斜轴、弯曲、横断及冻结早期空腔。
- **隔离**　首稿与截图封存，不进入运行目录。按已授权的同一轮重构继续检视，暂不调整外观来掩盖接缝。

## R15 · 原位冻结时两块冰一接触就整体改形

2026-12-14　用户退回 [F10 固相交付](solid_growth.md)中冻结时的跳变和过度规整的轮廓。现有画面只保留为研究证据。以下复现与行号对应[开工前的原件](../../../archive/vfx_source/river_prototypes/F10_solid_R15.zip)。

> 2026-12-14 更新　获准后已完成 [A 批形成历史与接缝](formation_history.md) 的 F10 重构。[同机位慢放与反事实](../evidence/formation_history/README.md)记录了新的实机结果。旧版保持退回，当前版待用户审美评议。天然晶面、夹气与表层仍属 B。

- **位置与证据**　[同机位连续两帧](../evidence/solid_growth/R15_contact.jpg)来自[本机实机片](../evidence/solid_growth/solid_growth.mp4)的 `filmA`，10.933 秒和 10.967 秒。逐帧等区裁取，未插帧。按[原输入](../evidence/solid_growth/README.md)无窗口重放，复核了第 19、55、82、113、117 步的固相质量与此前读数相同。下表是重放读数，原录像每两步取一帧。第 70 步没有单独录下画面。

| 物理步 | 固相总量 | 原小块 5 份合计 | 连接总数 | 独立受力部分 | Jolt 托管 |
|---|---|---|---|---|---|
| 69 | 14.957616 kg | 1.347399 kg | 119 | 2 | 无 |
| 70 | 15.204035 kg | 1.347399 kg | 120 | 1 | 无 |
| 71 | 15.454910 kg | 1.347399 kg | 120 | 1 | 无 |

- **结构病因**　[solid_network.gd 第 96–138 行](../../../game/world_law/capabilities/solid_network.gd#L96)把距离、相对速度和障碍检查用作直接建键条件。第 70 步唯一新增的连接是序号 8 和 28。两端一直各有 299.4 g 全固物质，按当前等效球计算还相隔约 13 mm，已经进入半径和的 1.16 倍容差。该距离仅指求解器近似。算法没有要求接缝处出现连续新冻结层。连接前后 40 个采样中心之间的相对距离基本不变。
- **轮廓病因**　[section_projection.gd 第 5–46、66–77 行](../../../game/art_kit/A_carriers/matter/section_projection.gd#L5)用受力连通组的首个样本确定 12 组方向，按整组范围求切面，按组内样本数调权。35 份与 5 份合组后，原大块的基准样本由 4 换成 1。两者随体坐标系本就相差约 126°，这不是冰体在一帧内发生的旋转。[support_field.glsl 第 24–38、75–85、124–146 行](../../../game/art_kit/B_media/matter/support_field.glsl#L124)把该包络用于裁剪，按全域体积选取面阈值。局部接触会改写远处轮廓。同文件第 88–117 行另对定向供给统一削棱和收尖。两类形状均须区分自然冻结与有意塑形。
- **运动边界**　[continuity_studio.gd 第 947–952 行](../../../game/art_lab/atomic_studio/hydric/continuity_studio.gd#L947)只有手动交接才进入此托管。[solid_custody.gd 第 15–18、80–87 行](../../../game/world_law/capabilities/solid_custody.gd#L15)要求完全凝固的单个连通体，托管期关闭断裂。这是[两种落地结果](../evidence/solid_growth/relay.jpg)的独立问题。上述跳变发生在混相，未交接。
- **候选重构与反事实**　接触先计算阻挡。只有已有连续固体、接缝新增并可追溯的冻结截面或明确的外部约束才传递相应载荷。机械连接与局部晶向分别记录。沿用现有体积载体、深度和 `unshaded, cull_front, depth_draw_always, shadows_disabled`，原地冻结按局部到料、接触边界与热通量保留初凝面。晶向随材料移动，接缝局部填厚。定向供给只规定前沿的空间约束，尖端和晶面随局部生长形成。先在 F10 单件 `PURE_CLAY` 锁住位置、份额和随体方向，只改机械分组或采样顺序，轮廓应不变。再用干接触、缝间供水取热、仅融开连接三组对照验证。最后复核参考光下的湿边、裂面、夹杂和反射连续性。
- **隔离**　保留原代码、原录像、原白模和当次交付指纹。退回时仅登记，不动工作场景。获准后原件留档，活动路径的后续状态见本节开头。

## R16 · 形成历史首轮白模暴露采样颗粒

2026-12-14　内部白模退回。属于已授权 R15 局部重构的中间稿。

- **位置与证据**　[首轮源文件与白模](../../../archive/vfx_source/river_prototypes/F10_formation_R16.zip)。包内 `section_projection.gd:36–66`、`support_field.glsl:110–140`。`it1Dry_0069.jpg` 和 `it1Shell_0367.jpg` 是 F10 的 `PURE_CLAY` 单件实机帧。
- **病因**　直接选取最强椭球核并将密度增量按它的峰值截顶，外表面保留每个离散中心的峰，中心之间留下一圈凹槽。悬空体像一串挤压的珠子。全局跳变已解除，但这是局部曲面重建问题。
- **重构**　沿用原导入边界载体、独立 GPU 体积场与 `unshaded, cull_front, depth_draw_always, shadows_disabled`。局部实有界面提供有限邻域。用随体坐标内的支撑尺度、位置一阶矩与局部平面重建连续表面，不对远端或整组求包络。单粒和干碰保留独立支撑。定向供给沿用已测端面。先看原机位白模的长条、悬水、空隙和局部熔断，再看参考光。禁止靠霜纹和粒子覆盖问题。
- **隔离**　原件和帧连同指纹在上面压缩包中永久留档，不进入活动资源目录。本次只继续已授权的 A 批局部表面重建，不提前启用 B 的晶向生长和材质工作。

## R17 · 短截面把已接通的冰缝切空

2026-12-14　A 批初次混合界面白模退回。

- **位置**　[中间稿与 F10 同机位图](../../../archive/vfx_source/river_prototypes/F10_section_R17.zip)。包内 `section_projection.gd:85–93`、`support_field.glsl:101–111`，`tryH_0148.jpg` 与 `tryH_0195.jpg`。两侧材料仍在，力学已经经由新冻结份额接通，左边像隔了一段空气。
- **病因**　旧定向供给把所有前沿统一削成延伸 2.56 个半宽的尖端。短沉积的绝大部分侧面都被穿透式裁掉。物理量测却仍在使用实有截面。长段断开或融掉末端时，后方也会被追溯削尖。
- **重构**　删除沿路径回溯的尖端切面。沿用原位导入载体、`unshaded, cull_front, depth_draw_always, shadows_disabled` 和原接缝平分面。保留实有宽度、厚度、转角和相邻斜率，仅在当地端面处理倒角。自由份额与实测侧面的结合按就近界面和剩余材料重建。先看白模的干缝、接通、融穿与转弯处，再看参考光。更细的晶尖应由真实供给变化形成，留在 B。
- **隔离**　已归档图、源码与指纹。继续已获准的局部轮廓修复，禁止用粒子或贴图代替缺失的支撑。

## R18 · 自由冻结在已有冰面间留下圆珠

2026-12-14　用户退回 A 版的接缝形态。已获准做 B1 的局部生长、晶面与接触重构。

- **位置**　[A 版白模与材质](../evidence/formation_history/control.jpg)、[断裂前后的平端](../evidence/formation_history/fracture.jpg)及[原代码和帧](../../../archive/vfx_source/river_prototypes/F10_surfaces_R18.zip)。行号均指包内原件。`solid_network.gd:114–164,223–275`，`section_projection.gd:55–90`，`support_field.glsl:67–116,125–158`，`solid_accretion.gd:59–94`。
- **病因**　冻结增量仅扩展一个等体积球的三个轴。定向截面不参与自由份额的邻域，最后两者取较强覆盖。两侧已经传力，水的凝固形态却始终以采样中心为核。定向供给只推进平端截面，缺乏生长中的棱面差异。强折射和窄高光加重了圆珠感。原 166 g 水在 4 步内完成凝固，正常速度下也很难看清接触。
- **重构**　沿用已导入的闭合边界载体与 `unshaded, cull_front, depth_draw_always, shadows_disabled`。在原形成记录中持有有限生长面、局部基和体积分配。按实际供给、湿润面及可达增量推进，将同一组面距交给接触、结构与局部场。用按需读取的表面参数保留材料坐标。白模检视干缝、单侧、双侧、独立晶体、斜向晶簇、停供和再融。用同一场景调整换热功率看连续生长。通过后再切参考光，光学精修留给 B4。
- **隔离**　原件及指纹已先行归档，旧片与 A 的读数均保留。B1 在原活动路径更新，禁止利用皮肤噪声、接缝专用网格或规定时刻补画。

## R19 · 同一倾向的晶体过细，根部互相脱开

2026-12-14　B1 首轮晶簇白模内部退回。只处理本次已授权的静态起点生长。

- **位置**　[源文件、准入图与白模](../../../archive/vfx_source/river_prototypes/F10_growth_R19.zip)，按包内 `solid_accretion.gd:19–128`、`facet_growth.gd:12–36` 和 `support_field.glsl:91–108`。`v1_0095.jpg` 与 `v1_0260.jpg` 为同机位实际生长。
- **病因**　初始供给按对称径向权重分散，多个主面同时获得接近的高通量。横向展开速度与根部覆盖不足，且所有侧面一直通向同一种近点状端面。远看是一把等节奏细锥，缺少基底、折面和主次。
- **重构**　保留既有体积边界载体与 `unshaded, cull_front, depth_draw_always, shadows_disabled`。用局部入射、支撑范围和晶向分配有限供给，分别调整横向与法向的推进。让宽基底、长棱、相交和留隙来自实有面。对照不同倾角、宽度、供给速率与独立晶粒，校核停止供给后的保留、质量和接触。先看白模再看参考光。
- **隔离**　第一版实现与帧已在归档区，保留 SHA-256，不配置成品尖端位置、播放时刻、预摆子模型或场景名分支。

## R20 · 细长晶面在接近尖端处断成颗粒

2026-12-14　B1 斜向白模放大检视退回，沿用已经过准入的供给与接触。

- **位置**　[中段和末段白模、活动源与构筑](../../../archive/vfx_source/river_prototypes/F10_facet_R20.zip)。包内 `A_carriers/matter/section_projection.gd:125–138`、`B_media/matter/support_field.glsl:91–107` 和 `B_media/matter/solid_surface.gdshader:12–55`。
- **病因**　长薄端面在固定体积格上只有一到两个采样宽。对覆盖率插值、逐步跨过表面、再以相邻格的差分求法线，会让尖端断续，整片平面也随距离起波纹。增加总采样数会扩大所有物质的成本。
- **重构**　在现有闭合载体上保留 `unshaded, cull_front, depth_draw_always, shadows_disabled`。复用占据场的一个通道定位局部面，按曝光的真实平面求入射交点和法线。相交、剖面、湿边、断面和自由冻滴仍共用原场及材料坐标。近景白模观察孤峰、斜簇转角和接缝，保持体积贴图数量和分辨率不变。
- **隔离**　原帧和实现先行归档。B1 在同一表面重构中修正，禁止添加专用尖端模型或用粒子遮盖。

## R21 · 大尺寸折面上出现等宽的白色包边

2026-12-14　B1 单件参考光复核。晶面已能连续投影，沿地的一整条白边会令人误判离地。

- **位置**　[原始白模和两机位参考光](../../../archive/vfx_source/river_prototypes/F10_rims_R21.zip)，见包内 `solid_surface.gdshader:149–215` 的 `broad / bevel / lip / rim`。
- **病因**　以粒径和场格为宽度做两次法线差分，接地截断、夹角、外轮廓和投影误差全被计作同等亮棱。形体变大后每片都像有一圈独立描边。粒径也不等同于相邻晶面的距离。
- **重构**　不改变载体、碰撞或热量。保留体积材质 `unshaded, cull_front, depth_draw_always, shadows_disabled`，读取相交面的实际距离、方向与光路。接触处根据相对支撑面的高度抑制假高光。在同机位比较白模、参考光和小尺度湿面，B4 的动态光学与伴生事件仍后置。
- **隔离**　保留旧帧、参数和着色器指纹。在现有材质调整读面方式，禁止额外光源、贴地遮盖或自绘描边网格。

## R22 · B1 的冰缝仍像夹片，晶簇缺少整体体量

2026-12-14　用户退回 [B1 定点晶簇](../evidence/crystal_growth/cluster.jpg)和[冻接对照](../evidence/crystal_growth/joint.jpg)的视觉结果。撤回原来的白模评价，暂停向 B2 扩展。

- **位置**　`game/world_law/capabilities/solid_accretion.gd:46–150`、`facet_growth.gd:12–53`、`solid_network.gd:157–280`、`game/art_kit/B_media/matter/solid_surface.gdshader:99–178,248–290`。工程版本对应 [B1 指纹](crystal_delivery.csv)。
- **病因**　相似截面始终从基底通向尖端。宽棱和薄刃重复出现，底部与地面齐截。湿润的短段仍保留完整的独立轮廓，接通前后能看到相似的反光面。厚薄变化、夹层、裂面和遮挡不足，导致整簇像透明摆件，接缝像几枚玻璃片。
- **重构**　先用 Blender 单独制作有共同冰脊、不同尺度劈裂与主次峰的雕塑。先看纯白模、地面轮廓、参照人和另一方向的厚度，再加分层光学。用户认可静态样本后才考虑提取局部切面、重建暴露的外表面与内部晶界。运行时沿用只读相态、质量、接触、晶向和形成记录，另验干缝、湿润、断开及换角。保留现有深度写入，检查内部界面不再被当成空气界面。此处仅列研究路线。
- **隔离**　原有 F10、DSL、着色器和实机片原位保留，不覆盖、不删除。静态研究独立于游戏资产，不能替代动态系统验收。
- **静态研究**　[《冰崩》源文件与各视角](../evidence/ice_sculpture/README.md) · [切面底稿与白模](../evidence/ice_sculpture/construction.jpg) · [单体与斜俯视](../evidence/ice_sculpture/silhouette.jpg)。本轮只看晶簇造型与材质，冰缝与动态交接仍待解决。
- **2026-12-15 补记**　[造型研究 R05 的原裂面与冻接近景](../evidence/form_studies/r05/section.jpg)和[局部剖面](../evidence/form_studies/r05/cut.jpg)给出新的形态目标。早期[白模草稿](../evidence/form_studies/blockout.jpg)第二排右侧两端近乎对称，缝中像拉紧的布。改用斜向润湿区把两侧凸起连成一层外壳，只在接触位置撤去内面，并保留下方开口与截面两侧的断缘。重制时须另验干碰、偏侧供料与局部融通。此条只补充参考，原件的隔离和退回状态不变。

## R23 · 自由水层根部出现密集空洞，冻结斑块相互脱离

2026-12-15　Ⅱ的制作中间帧。[水层白模](../evidence/phase_front/early_water.png) · [固液分色](../evidence/phase_front/early_separation.png)

- **位置**　首版 `game/world_law/capabilities/quadrature/material_cells.cpp:95–129`、`front.hpp:36–66,112–131`、`transport.hpp:84–117` 和 `game/art_kit/B_media/matter/moving_interfaces.glsl:52–74`。行号对应下方归档。
- **病因**　宽口按每次供给时长单独分层，纵向间距与横向间距悬殊。薄层的邻域密度梯度可能朝向面内的缺料处，直接用它定向会让相邻冻片交错，接触图与显示都留下碎孔。首轮窄冷源还在新冰与母水间重复挤压。
- **重构**　按截面与通量采样，在有限厚度的局部邻域提取薄层方向和接触关系。凝固保留相邻截面，先验证供给连续、停止、局部受冷与热端开孔。继续沿用导入的界盒、深度写入与真实分层，禁止用透明材质盖孔。先验中性白模和分相，保持有意打开的宽缺口可通。
- **隔离**　[未接入正式场景的旧计算与白模](../../../archive/vfx_source/river_prototypes/F10_lamina_R23.zip)只作退回证据。对应静帧原位保留。后续在已授权的Ⅱ内迭代，不替换旧 F10 入口。

## R24 · 首轮固液参考光亮度铺满表层，卷浪像塑料

2026-12-15　Ⅱ的制作中间帧，继 R23 的白模之后。

- **位置**　归档内 `interface_optics.gdshaderinc:25–114`、`moving_interfaces.glsl:100–163`、`interphase.gdshader:62–99`，施工位置分别在 `game/art_kit/B_media/matter/`。物理读数来自 `game/world_law/capabilities/quadrature/transport.hpp` 的自由面应变和夹气累积。
- **病因**　按邻点的相对速度而非局部变形率判断夹气，采样越密，单次相对位移越小。片层两侧法线相互抵消，波唇也被当成静水。高亮天空和均匀补色遮住了内部透射，少数位置才有细节。
- **重构**　按邻距和权重归一法向变形，分开覆盖率和速度梯度。拾取随动的夹气点，沿实有光程求透射和气泡投影。保持Ⅰ的冰光学与既有水笔触，降低均匀填光，检视白模、参考光、分相与同侧视角的关热反例。不得依赖特定机位或投影画笔。
- **隔离**　[首轮着色器、原子脚本及原始帧](../../../archive/vfx_source/river_prototypes/F10_optics_R24.zip)仅作退回依据。生产侧沿用导入界盒、只读快照与独立材质，保留上述归档。

## R25 · 首组卷浪的来源不明，冻结前刹停，飞溅悬在空中

2026-12-15　首轮Ⅱ实机反馈。[原演示](../evidence/phase_front/phase_front.mp4) · [原静帧](../evidence/phase_front/wave.jpg)

- **位置**　归档内 `game/art_lab/atomic_studio/hydric/phase_desks.json:2–25` 的第一组输入、`phase_front_studio.gd:236–290` 的接力与末步暂停、`game/world_law/capabilities/quadrature/transport.hpp:22–85,161–227` 的范围受力和固相投影。
- **病因**　移动宽口创生并牵引，镜头内没有被抽走的存水。第 50 步切整区抵消自重、追随静止参照，第 55 步才开冷端。覆盖区内脱离的碎片也符合托举条件。重放至第 55 步，两组尚无固相，原版质量加权均方根速率为 0.185 m/s，撤去外力为 1.371 m/s。另有微小转动惯量反复进入分母，需单独核对离地小片的自旋衰减。
- **重构**　从账本已有的静水体积起步，局部短时施力后撤力，冷端独立选区。相变继承运动，离地时单独核对重力、线动量与角动量。沿用同一导入界盒、动态相界和材质层，几何只取自世界采样。先看同机位白模，复核停驱动、关冷、改方向及空库存，再看参考光与分相。不得给水滴加屏幕动画或把冰片隐藏。
- **隔离**　[旧输入、物质计算与材质源码](../../../archive/vfx_source/river_prototypes/F10_suspended_R25.zip)及原影片保留供复查。宽口创生、减速、托举仍是有效独立操作。撤回原第一组作为无支撑自由浪证据的用法。

**重构复查**　[中间白模](../evidence/impulse/rejected_lift.jpg)记录了把 `accelerate.uniform` 直接用于近竖直盒域时的第 15 和 25 步。盒内外受力突变，整块水被掀离水层，留下与供力边界一致的空缺。该输入不作为浪形交付。保留匀强推力，另提供由中心衰减的空间分布，先在湿面传递动量再转向。[当前同机位对照与观测边界](../evidence/impulse/README.md)供用户评议。

## R26 · Ⅲ 的首轮白模出现过薄针尖，底边像一排切齐的纸板

2026-12-15 · [隔离底稿、首轮输入与两机位白模](../../../archive/vfx_source/river_prototypes/F10_front_R26.zip)

- **位置**　归档内 `game/world_law/capabilities/quadrature/deposition.hpp:124–180,199–255,274–391` 及 `transport.hpp:210–300` 。在浅幅供给上看第 33、108、242 步。
- **病因**　多个核能在同一小片供给区内过近地起长。局部相遇后用邻面的无限延伸切掉侧向空间，窄缝中仍能沿长轴抢料，导致薄针和齐截的根面并存。斜向供给与入口的长边缺乏独立控制。底面支撑力只取质心的水平位置，接地点偏差会加剧倾覆。
- **重构**　按材料相关长度分隔核，给遭遮挡的窄尖限流，让相邻可达面接手。核之间按相对朝向和距离约束生长，保留体积。支撑在实际接地的位置施加。分开调整入口的转角、厚度和方向，在同一相界原子看低角、斜俯、背面、停供及反向输入。沿用闭合界盒、深度写入和原生切面，白模成立后再看冰的分层光学。
- **隔离**　封存首轮原生边界、渲染层和检视台输入，不覆写 [B1](../evidence/crystal_growth/README.md) 或 Blender 参考。按Ⅲ的已批准重制方向继续，旧片不作为通过证据。

## R27 · 薄水幕自由下落时出现水平间隔

2026-12-15 · [原采样代码、检视台输入和白模](../../../archive/vfx_source/river_prototypes/F10_slit_R27.zip)

- **位置**　归档内 `game/world_law/capabilities/quadrature/material_cells.cpp:163–248` 与 `transport.hpp:363–391,523–556`。见 `inputs.json` 第一组的第 170 步，垂冰后方第二股未冻结的水。
- **病因**　窄厚度的出水口在一个时间片内只有一层纵向采样。各点出发时间集中在片中，顺重力加速之后，同一排的横向邻接强于前后排。投影如实显出了整排横条，增亮材质不能补足空隙。
- **重构**　对比实际厚度和采样间距，在有限截面和有限时间内错开相邻点的放行时刻。保留每片的总量、中心和运动量，沿用同一闭合载体、深度与固液投影。分别查看薄帘、厚股和圆口的白模、关阀后的落水与已冻结边界。
- **隔离**　这里封存的是一次复流试验。保留Ⅱ的原交付证据，未认可该试验的美术结果。沿Ⅲ-D 已批准的接力方向修正。

<a id="r28"></a>

## R28 · 供料默认收尖，薄浪与附晶演示掩盖普通形成缺口

2026-12-16 UTC · [原实现、条款与输入](../../../archive/vfx_source/river_prototypes/F10_habit_R28.zip) · [旧实机](../evidence/accretion/README.md)

- **位置**　归档内 `game/world_law/capabilities/quadrature/deposition.hpp:155–175,364–457,553–618`、`game/world_law/runner_ops/flow_operations.gd:65–69,152–158,316–326`、`tools/magic_dsl_v0_5/flow.py:41–60,109–148`、`game/art_lab/atomic_studio/hydric/phase_desks.json:123–155`。
- **病因**　新料一旦携带前沿，供给与共同尖端的面族一同启用。条带偏薄、面向接近。第七组浅层存水冻结后另加定向来料，不能代表厚浪或自然冻结。原位相变本身没有强制尖端。
- **重构**　按[固液主干](matter_foundation.md)拆开参照和入口，普通体积按局部质量和表面推进，独立偏好只影响新增材料。沿用原生占据、接触、深度写入、薄层和解析面光程。先在同机位白模对照无偏好、局部偏好、撤去后再供、换面与回融，再看材质。Blender 只留审美参考，不导入轮廓。
- **隔离**　原代码、输入和画面原样留证，旧晶面能力保留在有明确方向干预的范围。经本轮授权进行基础重构，旧片不作普通积冰或厚墙验收。

<a id="r29"></a>
## R29 · Ⅳ 生长中的晶体提前脱离，放大断口有两道白边

2026-12-16 UTC · [早期白模、断口着色代码与前后近景](../../../archive/vfx_source/river_prototypes/F10_section_R29.zip) · [当前实机](../evidence/structure/README.md)

- **位置**　[输运核](../../../game/world_law/capabilities/quadrature/transport.hpp)第 384–417、436 行及[交接](../../../game/world_law/capabilities/solid_sections.gd)第 391–419 行，F10 第 27 组。归档内 `game/art_kit/B_media/matter/interface_optics.gdshaderinc` 第 102–134 行，第 28 组下缘第 384 步。
- **病因**　晶体保留 UID 时，晶面仍能继续长。过早交接使已有部分在供料期间偏离，下次侧撞擦过尖端。早期光学又把断面距离固定偏移到两侧，近景出现规则的双边轮廓。
- **重构**　用几何实际变化和新入场材料一起判定生长，碰撞表示按成员与质量签名更新。先看同样释放条件下白模有没有撞到并切开晶体，再在原随体坐标中按真实损伤、湿润和新面暴露量分配粗糙散射。保留深度写入和原有相界，改变观察方向检查断口。关闭供热、停供和移动落点的对照见[检视记录](../evidence/structure/README.md)。
- **隔离**　保留批内的中间画面和旧光学片段，不在游戏中装配旧片段。此前的原子、研究造型与参考图不删除。当前视觉仍待用户评议。

<a id="r30"></a>
## R30 · 定向料一齐起尖，晶列和普通沉积的外缘太整齐

2026-12-16 UTC · [Ⅳ 的输入、生成逻辑、白模与参考光原件](../../../archive/vfx_source/river_prototypes/F10_formation_R30.zip) · [Ⅴ 路线](material_response.md)

- **位置**　归档中 `game/world_law/capabilities/quadrature/accretion.hpp` 第 254–267、292–298、321–372 行，`deposition.hpp` 第 43–65、229–252 行。F10 第 8 组第 6、26、109 步，第 27 组第 51 步，第 16 组第 176 步，第 23 组第 193 步。
- **病因**　每个格子立刻各分一笔定向料。各自的截面虽有差异，生长轴、起始时机与收束方式接近。普通膜柱的邻域均化又把整个边缘拉得过齐。远看像一排排等距薄片和匀截面板。旧光学表达了厚度，难以读出哪一面刚受到接触、哪里还在长。
- **重构**　沿用有限平面和已付质量，按邻域内实际积料、外露面和遮挡决定成核、侧面分流及不等向的面推进。普通层保留接触面，允许自由边缘有错层。白模先验截面、停供、转向、阻挡和侧撞，参考光在保留深度写入的相界材质中读取随体历史，独立反馈从实际新面、冲击与断口取样。无供给或静置不发射。
- **隔离**　旧代码与同机位画面保留于上述压缩包。依据本轮 Ⅴ 授权原位调整，旧实机证据继续作为结构回归基线。保留原子和旧输入，研究造型不进入运行时。


## R31 · 薄雪像圆形白盘，湿面出现整片白斑

2026-12-16 UTC · [Ⅴ-D 试制输入、白模和问题帧](../../../archive/vfx_source/river_prototypes/F10_snow_R31.zip)

- **位置**　行号对应归档。原型 `game/world_law/capabilities/snow_field.gd:354–380` 的落雪分配，`game/art_kit/B_media/ice/ice_terrain_phase_v2.gdshader:151–199,244–345` 的薄层覆盖与反光，`game/art_lab/atomic_studio/hydric/phase_front_studio.gd:270–332` 的参考光和地面遮挡。
- **病因**　圆形近匀速入射加上亚毫米覆盖过早变白，切断了厚薄关系。假设石板一直漫反射受光，厚冰没有在松雪中投下阴影。液膜接近平镜的粗糙度在逆光中把大片雪面顶白。白模也保留了湿色轮廓。
- **重构方案**　用实际风和有限供雪的截面分配做厚度起伏。沿用独立的 Blender 支撑网格与不透明深度写入。白模只读雪厚，参考光由实测厚度、存水、局部遮挡和粗糙度决定。撤风、撤热、无雪和只看基底分别核对，风雪样点与真实材料的接触单独检查。
- **留存**　归档原型与首轮观察帧隔离于运行路径外，保留既有地面材质未传入实测网格时的入口。新状态另交人工比对。


## R32 · 浇注像焦糖，摊开后光斑排成木纹

2026-12-16 UTC · [Ⅴ-F 光学原型与两个检视角](../../../archive/vfx_source/river_prototypes/F10_tension_R32.zip)

- **位置**　归档中 `game/art_kit/B_media/matter/metal_boundary.gdshaderinc:16–58` 的坐标、法线与热辐射，`game/art_lab/atomic_studio/hydric/phase_slate.gdshader:39–42` 的接收面。
- **病因**　高速连续注入留下拉伸的材料坐标。把细尺度高光和法线都按原密度映回坐标，静下后仍保留高频条纹。热核到冷边的亮度差太小，底面反射又扩成一整片橙色。
- **重构**　保留真实表面和不透明深度写入。按坐标的局部伸长抑制过密的氧化纹与微法线。速度和扰动控制粗糙度，以显热、壳和视线方向区分温度、外露熔体与冷凝金属。以停流、撤热、更换入口和薄摊四种情形复核。
- **留存**　原型留于归档。沿用同一相界与光源，在本轮授权内调整，对比同帧白模，禁止用贴图遮盖体积问题。


## R33 · 薄膜斜倒后白模出现平行断纹

2026-12-16 UTC · [偏斜入口、白模和原显示路径](../../../archive/vfx_source/river_prototypes/F10_film_R33.zip)

- **位置**　归档中 `game/art_kit/B_media/matter/moving_interfaces.glsl:281–293,319–336` 和 `interphase.gdshader:31–44,116–135`。圆形截面斜向输入，接触层和先起的晶体一起翻倒。第 100–110 步。
- **病因**　随体记录仍然连通，薄边厚约 1–5 mm，切向点距约 23 mm。渲染先取绝对值再插值，斜过网格时同一段有时能命中，有时整行无负号。原有中面距离已经保存，但光线尚未消费。
- **重构**　在相同的曲面查询中用局部方向一致、存在有效支撑的有符号中面距离，先插值再求双侧外边。保留局部遮挡、真实光程、床面、原碰撞和付费质量。检查不同观察角、薄壳空腔和真断口。
- **留存**　归档保存旧着色与异常角度。先复查白模，再回到原有参考光。停止生长、翻转和失载都用原输入。


## R34 · 转动供面后竖直方向长出串珠

2026-12-16 UTC · [转向白模与问题输入](../../../archive/vfx_source/river_prototypes/F10_turn_R34.zip)

- **位置**　归档中 `game/world_law/capabilities/quadrature/deposition.hpp:33–37,287–311` 与 `accretion.hpp:452–462,562–575`。在第 33 组入口持续供给时转过约 67°，第 165 步能看到几列尖面小块的重复。
- **病因**　送料端和接纳端各有一个全局夹角门槛。转动约十度就丢掉旧尖端，接着在同一列重新成核。短小的新面还未长宽，再次转动就再收一次尖。即使两面有实际接触，这种等距节奏仍然显得机械。
- **重构**　统一接纳范围。由材料的方向离散、有限面朝向和横向尺度决定还能沿旧面长多少。保留原来的供给位置、遮挡、法向、受阻和相交截面约束。大转向应另起受支撑的新面。恒向、持续转动、停转和反向都先看白模，再看各自的参考光。
- **留存**　归档保留转动异常的原始输入与原生解算路径。固定入口和冻结波面沿用原有对照，操作不改回执版本及旧几何数据。


## R35 · 冰的接连生长听起来像连续敲击

2026-12-16 UTC · [第一版生长声与回执采样](../../../archive/vfx_source/river_prototypes/F10_frost_R35.zip)

- **位置**　`game/art_kit/B_media/ice/audio/hoarfrost_{1,2,3}.wav` 的起音和前 300 ms，`game/art_kit/D_events/D06_ice_flakes/surface_audio.gd:68–88` 的连续生长触发。第 34 组约 1.2–2.8 秒。
- **病因**　三个样本都有突出的高频硬起音和钟声。短时间接续几次会让持续凝生听起来像受锤，把应该留给断裂的主音量占掉。
- **重构**　重新合成三段随距离衰减的无歌词单声道音色。用软起音、气声、弯音和短冰裂代替反复敲击。保留真实接触回执、独立的撞击与断面触发，核对停供、安静、金属、静音和重新播放。
- **留存**　第一版音源与采样器留在压缩包内。保留相同采样率、资源 UID、3D 定位和复音上限，运行时无需合成依赖。

## R36 · 浅水冻结过程中冰带拱起

2026-12-16 UTC · [改动前源与输入](../../../archive/vfx_source/river_prototypes/F10_interface_R36_R37.zip) · [原图](../evidence/material_processes/front.jpg)

- **位置**　原 `game/world_law/capabilities/quadrature/transport.hpp:446–457,374–384`。相界台 `phase_desks.json:998` 第 49 组第 153 步。
- **病因**　新冰先处理床面支撑的分支依赖附加结构记录。未注册结构时新冰先并入长冰体，之后按最深穿透挪动整块，局部修正成为非物理的整体抬升。初始深度约 57 mm，冰质心升至约 178 mm，临时取消密度差仍约 160 mm。
- **重构**　保留普通相变的有限面积与法线。各物理路径在连接前统一做局部支撑修正。观察厚度、质心、接触与面下液体，再看同机位白模、参考光。水球下坠、贴底与无支撑都要保持自然响应。禁止从渲染高度补偿。
- **留存**　源和输入压缩归档，Ⅵ-A 原始画面、观察和图不改写。按[回补交付单](../../v0.5/thermal_interfaces.md)核验新旧差异。

## R37 · 持续冷接触被表现成离散冰章

2026-12-16 UTC · [改动前源与输入](../../../archive/vfx_source/river_prototypes/F10_interface_R36_R37.zip) · [原图](../evidence/material_processes/contact.jpg)

- **位置**　原 `game/data/magic_v0_5/flow/sequences.json:291–309`、`game/world_law/runner_ops/material_process.gd:201–218` 和 `game/world_law/capabilities/solid_sections.gd:302–334`，相界台第 47 组。
- **病因**　短暂取热把中心锁在事件位置，约 0.21 m 的直径覆盖不了相隔约 0.4 m 的落点。原动作本身适合逐次施加寒意，不能用它证明滚动的冷物体持续换热。
- **重构**　保留原事件语义，增加接触主体连续性、实际湿交集和时间积分。物体冷热由独立容量与能量决定。相同初始条件下分别观察逐次、持续、被动和干地，离水不得连线。使用原相界材质等量读取物质场。
- **留存**　保留第 47 组为脉冲对照。旧源、构筑和证据原样留存，新图走相同编译和物理入口。

## R38 · 两相交界处的薄片被水面盖住

2026-12-16 UTC · [旧场、相界检视输入与白模留档](../../../archive/vfx_source/river_prototypes/F10_interface_R38.zip)

- **位置**　原 `game/art_kit/B_media/matter/moving_interfaces.glsl:75–101,280–307`、`game/art_kit/B_media/matter/interphase.gdshader:31–54,138–169`。首轮表面冻结第 80 步剖面、连续接触第 125 步白模。
- **病因**　液体自由表面用邻域体积反推，固相用局部法线与真实厚度恢复。两者各算一次外表面且在相遇处继续向外补水，会让同一份界面被重复占据。只看固体轮廓时能看到整片，叠回液相部分边界被水淹没。另需从接触记录判断滚动时有无真实离水。
- **重构**　原包络 GLB 和材质光照模式保持。已有相界计算核根据局部两相质心、切平面一致性、法向厚度和真实接触范围重建共享边界。薄层两侧的液体与空气各按局部邻域决定，不以世界高度压平、不为碎岛续画连接。以同帧的固体单显、两相剖切、白模和参考光对读，自由液面、原地回融、离水反例必须成立。
- **留存**　改动前代码和检视画面保留在上列归档。原台同机位复检，用户确认前不得移除留档。

## R39 · 透光没有随初生薄层充分变化

2026-12-16 UTC · [相界投影原件、第 61 组早期参考光与质量记录](../../../archive/vfx_source/river_prototypes/F10_interface_R39.zip)

- **位置**　原 `game/art_kit/B_media/matter/interface_optics.gdshaderinc:146–237` 和 `interphase.gdshader:31–50`。第 27 步 39 g 的薄皮与第 76 步约 1.3 kg 的冰呈现出相近的明亮度。
- **病因**　射线为发现亚像素薄面保留几何命中容差。原先体光使用实测光程，表层高光、霜纹和内反射却在首次命中时就几乎全额进入画面，亮度变化大部分发生在一两帧内。
- **重构**　保留原 GLB、光场、折射和两相着色顺序。以实测穿过固相的光程、夹气和应变累积散射，厚度趋零时保留透过来的光和掠射反射。对照同一输入的初生、增厚、破裂和消融，独立检查干态和凝铸面。不得把持续时间、桌号、进度或指定形状写进材质。
- **留存**　旧源、早期实拍与回执摘要保留在上列归档，等待人工审美评议。

## R40 · 固定折流、对称入水与静止避让不足以证明水体自由改形

2026-12-16 UTC · [原始受力与光学、工坊输入、关闭取热的白模与参考光](../../../archive/vfx_source/river_prototypes/F10_liquid_R40.zip)

- **位置**　原 `game/world_law/capabilities/quadrature/space.hpp:59–65`、`transport.hpp:30–100,467–479,604–614`，`game/art_lab/atomic_studio/hydric/phase_desks.json:1–75` 及第 13、18 组。第 2 组第 62 步接近光滑圆球，第 3 组的柱顶饱满封闭，第 4 组在固定位置分流，第 18 组沿折线弯转。原组作为相界研究保留。
- **病因**　最近线段处的切线不连续，末端法向修正可能逆着出口速度。角速度参与相对速度，子步却沿用帧末朝向。对称入流配强收束会抹去内部相对运动。原 `game/art_kit/B_media/matter/interface_optics.gdshaderinc:25–83` 近景的亮线和整片深蓝又让静止薄面显厚。单换配色不能解除形态问题。
- **重构**　沿用检视台、包围 GLB 与同一份体积。按有限路径的局部切线、曲率和真实速度计算受限冲量，区分出口与闭环。转动边界逐子步采样。以偏心供水、局部切向施力和可独立移动的外避区域复看。先检查白模是否能弯、断、让开、回接。再由现有光程、夹气、速度和应变分配透光与高光，保持原渲染模式和两相深度顺序。复看静水、改向、脱离和局部结冰。
- **留存**　原件与对照留在归档。保留不带新参数的旧输入，新增能力不按输入编号分支。美术效果待用户评议。

## R41 · 未受阻的薄层穿孔，浪头被看不见的接收面截走

2026-12-16 UTC · [入口、重建、早期白模、读数与输入](../../../archive/vfx_source/river_prototypes/F10_inlet_R41.zip)

- **位置**　原 `game/world_law/capabilities/quadrature/material_cells.cpp:215–240`、`game/art_kit/B_media/matter/moving_interfaces.glsl:63–87`、`game/art_lab/atomic_studio/hydric/parcel_bench.gd:547–576`。第 85 组第 17 步未接触就穿孔。第 86 组中一部分浪头进了台外的旧水池。
- **病因**　截面内对称随机成对撒点只能保证质心，窄口的长边和出流时间仍会成团。原体积核有局部面积积分，但稀疏薄层内的切向采样误差会被算作法向距离。台面还沿用旧室外供水池的接收体积，错误接住越过特定世界坐标的水。
- **重构**　入口按有限截面与出流区间分层。改进局部薄层的法线、厚度与边界估计，保留受阻时真实的孔和游离水滴，沿用原体光与深度。用场地声明实际有无接水面，严分持有库存和存在池面。复看撤去障碍、下落、横向拖动、换方向与落地后的去向。柱体过早离散先撤过强的转向，保持高转速反例。
- **留存**　原件隔离在上列归档，和 R40 分开保存。后续结果单独评议。


**R41 补记**　[第一轮分层、两帧白模与相同输入](../../../archive/vfx_source/river_prototypes/F10_inlet_R41a.zip)。分层版 `material_cells.cpp:223–261` 在流量缓升时把 1.3 层的出流四舍五入为同一行，早期水片因而出现横缝。未解析的窄轴仍随机取到两壁，还会在连续面压出斜纹。沿长轴错开发出时间，窄轴不足一层时在截面内取子区质心，保持区间总重与时间中心。用相同输入第 15 步、第 117 步及减供、撤去阻挡对照，不能在着色器里填洞。前版独立归档后再改。

## R42 · 偏心退融时水滴拿到了采样片的中心速度

2026-12-17 · [原生源、分相白模、施力输入与局部速度对照](../../../archive/vfx_source/river_prototypes/F10_cycle_R42.zip)

- **位置**　`game/world_law/capabilities/quadrature/front.hpp:241–295,300–340,380–391` 的取热、回融与湿接触转移，`erosion.hpp:89–106,111–142` 的局部分割和退缩。参照 `cleavage.hpp:46–55` 的有限区域运动。
- **原因**　原件保持总质量、焓和整体动量，但部分融水中心已经离开原中心，仍复制相同平移速度和比角动量。旋转中的两份材料因而缺一对相对速度。偏心小片的误差在局部速度读数中可见。仅用整块转速无法判别。剩余量很小时，放大世界坐标的差值也会使剩余片跳位。
- **重构**　在旧材料坐标里求两份中心的间距，按实际质量分配相反位移，以原角速度叉乘间距得到相对速度，从内部角动量扣回已解析的轨道项。断裂、切面细分、主动与被动退融共用分配。旧片保留形成面与损伤。用相同输入、极薄余片、旋环偏心融出及冷热撤项复核局部运动和总账，白模、分相先行。
- **留存**　原件存于本条独立压缩包。早期水团卷出凹面的输入保留作对照，不将正常的凹面强制填平。旧录入图不因本次求解调整被替换。

## R43 · 薄面连续换相时出现重复薄片和斜纹

2026-12-17 · [退回输入、分相与白模、原读数和实现](../../../archive/vfx_source/river_prototypes/F10_cycle_R43.zip)

- **位置**　`game/world_law/capabilities/quadrature/heat_interface.hpp:100–156` 的可达面与接收候选，`front.hpp:130–157,230–295,324–355` 的法线拟合、分割与局部归并。对照 `material_cells.cpp:221–267` 狭长出口。原输入在第 63 步可见密集的斜排纹，持续冻融后点数由约五千多份来水增加至两万余份。
- **原因**　单层来水两侧都暴露，单看邻近液体的梯度会在两侧之间翻转。原判别把换热方向也用于挑选接收者，导致同一层相接的兼容份额反复拆开，且进入接收候选时还未经过间隙检验。薄面会放大入口采样的规则排列。按原帧逐项撤掉换热、改来料，区分密度、实际几何与光学。
- **重构**　保持同一份热量与相态定价，区分热路和材料接收。以实际接触距离和局部足迹检查相容性，拒绝跨空、跨来源、跨选择合并；在同一物理薄层内检查连续冻结和退融的重复切分。按相同入口、变流量和运动壳体复查形态、孔洞、各相质量与点数。原子沿用局部占据和同帧读数，禁止人为抹纹遮洞。
- **留存**　R43 包保留未经本轮调整的薄面求解和输入，独立于 R41 的早期入口。先对照白模，保留反例。

## R44 · 入口的长轴丢失，根部与尖端的体量脱节

2026-12-17 · [修改前的原生源、录入、白模与相同截面对照](../../../archive/vfx_source/river_prototypes/F10_sections_R44.zip)

- **位置**　原版 `game/world_law/capabilities/quadrature/deposition.hpp:75–128,296–323,344–359`、`accretion.hpp:421–463,500–541,555–630`。以 31、33 组和附包狭口、圆口在第 36、132 步的白模复核。
- **原因**　成核数取入口网格整分，横向扭角和宽厚比主要按格号取值。窄截面会被拆成分立晶柱，转动长轴没有保证与晶面宽轴相符。侧向支持到上限后，内收侧壁与底部共同锁住小核心，28 步以后形体可能几乎不再延伸。旧根脚附近仅有一层极薄的润湿区，明显的主次与跨根连接偶然出现。靠源序号和格号找回生长点还可能影响换源与转向。
- **重构**　接触位置与局部基由现有占据确定，计算参与供给的横向矩，按材料相关长度分配可竞争的区域。让侧壁与终止晶面分工，已占体积只增不回剪。以实际可达面积和遮挡分摊一次性供给，检查撤掉方向、改变截面朝向、真实冻结的旧面和接纳上限。先看纯白、侧背和逐步体量，再看参考光。
- **留存**　原实现与白模封存在本条独立包内，原检视组和 R01 造型参照留在原位。沿同一域推进，不更换成雕塑、模型序列或手工置峰。

**R44 补记**　[第一轮截面、同组输入与白模](../../../archive/vfx_source/river_prototypes/F10_sections_R44a.zip)。`accretion.hpp:563–662` 将局部供给几乎全部给高可达性的先发核心，`deposition.hpp:96–132,340–371` 的侧向生长变慢后，仍能放大其轴向高度。于是狭口虽有宽面，侧肩却像附着的孤片，宽带会在薄底上出现几根过长的尖柱。让暴露面积与可用横向供料约束分流，受限区域保留局部展宽，重新比较停供前后、不同口径、白模侧面和上缘。前版独立封存。

**R44 部分定向**　[截面第二轮与撤项](../../../archive/vfx_source/river_prototypes/F10_sections_R44b.zip)。`accretion.hpp:521–566,655–690` 让每一列的剩余少量物质同时落在新晶面上，截面稍有偏转就会在同一位置形成两套彼此封闭的接收面。用共同的局部接纳条件决定优先生长的结构，以实际方向强度连续决定展宽与端面。在露面、遮蔽和有效接触内分配有余的供给。复验中等偏好、无定向与持续转向。旧白模随原件隔离。

## R45 · 有限区域的一侧受阻后整个晶体停长

2026-12-17 · [修改前的白模、截面、供给和原生源](../../../archive/vfx_source/river_prototypes/F10_enclosure_R45.zip)

- **位置**　原件 `game/world_law/capabilities/quadrature/deposition.hpp:147–163,382–446` 的晶面试推进和空间准入，`accretion.hpp:258–316` 的受阻续生。相同横带的窄域与开域对照随包保留。
- **原因**　原来只取所有顶点都在授权范围内的最大试步。横向任一顶点触边，整块的其他露面也被封住，留下低矮分散的块和空白。把空间边界永久钉到旧晶体上，又会使后来放开的边界无法继续生长。
- **重构**　对有平面边界的有限区域，在同一凸交求体积前以局部支持平面裁切增量。区分本次有效的空间限位与已经形成的永久接触。旧料不可回剪，受领只按实际体积。复看局部碰壁、放开、移走、无偏好和无支撑的白模，不在渲染层补墙面。
- **留存**　原件及同组输入单独封存。保持已有输入和非平面区域的保守越界拒绝，不用更大权限代替裁切。

## R46 · 已有冰面挡住来水，但留不住薄流

2026-12-17 · [接触代码、连续进水的输入和未修改白模](../../../archive/vfx_source/river_prototypes/F10_runoff_R46.zip)

- **位置**　原件 `game/world_law/capabilities/quadrature/transport.hpp:293–313,551–612` 的液固碰撞、`heat_interface.hpp:93–163` 的相界查询和 `front.hpp:97–158,225–283` 的局部转移。第一组横向窄流在上游堆高，低处的水大多弹离，薄份额反复分裂。
- **原因**　液体只收到法向防穿透冲量，碰到受湿面也没有有限的滑移阻力和分离阻力。热界面和输运对同一薄缘使用不同的半径与法向，较大的晶体还可能因质心在搜索半径外而漏检。持续取热在入口附近先耗尽，不能证明存在檐下的续冻。
- **重构**　共用有限厚度、盘缘、凸面及棱边的接触查询。已接触的液体按材料获得有上限的反分离和切向阻尼，每一份额只从一处受湿面结算，反作用归还实际刚体。保留换热的面积、相别、选择和来源。改变水量、冷区及入射角，比对撤冷、无接触、失去上游、曲面挂水与再融。
- **留存**　原件及首轮资料随包隔离。不得靠缩放晶锥充当垂滴，不得把过冷入口造成的堵塞当作下缘持续结冰的证据。

**R46 堵塞复查**　[阻塞录入、源文件和白模](../../../archive/vfx_source/river_prototypes/F10_blocked_R46a.zip)。`game/world_law/runner_ops/flow_operations.gd:262–275,381–401` 仅核对授权空间，`quadrature/material_cells.cpp:178–319` 随后接受完整截面。强冷端包住出口，已经封上的局部仍会向同一空间创造液体，重叠的防穿透和压力冲量反复放大。改用同一份入流求积，在创生或取用之前只报价有空间的子份额，按剩余质量、位置和动量入账。回看全堵、侧边通水及移走冰后的恢复。首版白模与入口隔离，不能通过关掉重力或截断画面遮掩。

**R46 续挂复查**　[停供前后、接触原件](../../../archive/vfx_source/river_prototypes/F10_capture_R46b.zip)。`transport.hpp:313–341,575–594` 的大多数试次只在水帘还在落时有长梢。防穿入使用较小的水核，若阻尼也只在水核穿入时生效，预测步已经把水核挡在穿入前，液体的接触半径与弹性内核之间不起作用。把受湿判据统一到液体的体积半径，在已接触厚度内计算有上限的切向阻力、反分离和固体反冲。每次观察都须看停供、余水离开后的形态，不能挑一帧水影交付。原录入隔离。

**R44 窄缘与接力复查**　[旧晶面、供料和宽窄截面对照](../../../archive/vfx_source/river_prototypes/F10_competition_R44c.zip)。`accretion.hpp:329–338,455–483,584–659` 的侧肩采集在横展空间已极窄时仍有最低份额，薄口平白多出数道并排锐齿。位置相同但转向的旧晶区也可能优先占用候选，原有按列分摊没有区分裂缝两侧的接收体。按有效横展让侧面可收料量连续降至零，先按接触体和晶向查找，再做有限距离的份额分配。已被选中的旧质量不吸收后发批次。转过窄口、撤掉方向、移走支点后复核。此轮取样原件独立留存。

**R44 中等定向复查**　[中间强度、接力、旧面与修改前代码](../../../archive/vfx_source/river_prototypes/F10_uptake_R44d.zip)。`accretion.hpp:554–579` 仍让同一接收区在中间强度时连续分流给两套互相遮挡的前沿。早期几步就挡死，输入变弱反而会继续长。用局部材料的起始阈值与已有前沿决定谁接收，只有先润湿脚部的一小部分能并行，贴合旧冰时以这次实际增加的层厚判断润湿程度。复查起步和中途换向、半强度的两个独立支点、无偏好厚壁与旧弯面。原输入、白模和记录封存。

**R44 旧面端部复查**　[原接合逻辑与曲面、宽面白模](../../../archive/vfx_source/river_prototypes/F10_shoulder_R44e.zip)。`deposition.hpp:92–110,358–368` 与 `accretion.hpp:554–585` 只验证根面有正接触。凸曲面上一个小斑能支起远宽于它的平截面，侧看像悬着一整个楔子。用有界接收斑的实际横向支撑决定根部斜切，按该次交付真实到场的量在固体周围增厚，保留间隙且不能回削。用悬水、壁面、悬空无接收面和原来的地生截面对照。原件和换向前后白模保留。

**R44 上缘接力复查**　[修改前的受阻前沿和方向变化](../../../archive/vfx_source/river_prototypes/F10_crest_R44f.zip)。`deposition.hpp:371–425` 和 `accretion.hpp:285–321` 在已成晶面上接出新一代时，脚部已受接收面限制，横向生长却能再次取得整片供料口的宽度。斜向的小接面可能长出近似堆在尖端的宽块。观察实际承接面的宽度与偏好强度，收窄受限部位的横向推进，保留原面。对照不同角度下的生长中段、末端和无接收面。原版与两组录入独立封存。

## R47 · 宽刃的入射亮面压住了内部层次

2026-12-17 · [原着色、实机宽刃、群面与离线参照](../../../archive/vfx_source/river_prototypes/F10_sheen_R47.zip)

- **位置**　`game/art_kit/B_media/matter/ice_optics.gdshaderinc:58–94,113–123` 的反光和首段散射，`interface_optics.gdshaderinc:221–244` 提供实际晶界、形变和光程。
- **原因**　实际出射距离很短时，透射深度会抑制几乎全部内含物，整片浅入射亮面被近似均匀的高光盖住。相同几何在离线照明中仍能看到散射的厚薄差别。
- **重构**　保留真实厚度，按现有材料坐标、缺陷和第一段冰内折射距离调整散射与反射比例。保留锋线，薄至无体积时不凭空添加白色纹路。复看圆口、横刃、窄边、群面、冻水和撤项，不增加按角度摆放的灯、贴花或独立后处理。
- **留存**　原着色、前后取景和白模对应的参考光随包隔离。继续使用同一份冰光学。

**R46 支撑复查**　[原实验图、输入与白模](../../../archive/vfx_source/river_prototypes/F10_transient_R46c.zip)。`game/data/magic_v0_5/flow/sequences.json:1576–1676,1704–1728` 初版把固相补重力持续施加给后到的结冰水滴。脱离母体的固相依然可能悬着，无法分辨黏着和魔法托举。沿用已有一次选择，只选开闸前的受托材料。让独立水滴或碎冰在域内自行运动。复看换角、停水和撤冷。两张试配图 `run_film`、`cool_patch` 只作失败实验随包保留，从活动图移出。

## R48 · 实体边缘的孤立亮片

2026-12-17 · [原距离场、着色、输入与俯视白模](../../../archive/vfx_source/river_prototypes/F10_margin_R48.zip)

- **位置**　原 `game/art_kit/B_media/matter/interphase.gdshader:31–51,81–98` 的薄层显示补偿，`moving_interfaces.glsl:94–121,298–311` 的局部厚度与有向中面。相界台 108 第 257 步，111 第 319 步。
- **原因**　厚体外缘的样本权重也会向零衰减。将插值后的低权重小半径当作实际薄层，射线会在真实外表面之前截到额外的片状零点。相同的 108 物质读数只有一个连接体，原始零面仅有主块外一个孤立负值体素。俯视白模却能看到成片亮斑悬在肩部外侧。
- **重构**　用局部确有支持的有向中面或已测厚度决定可见薄层，限制插值的额外偏移。保持原有深度写入、底面、液膜及光程，不能按角度隐藏碎片。复查厚体肩部、曲面挂水、薄层追迹、接触冷面、实际滴落和断口。
- **留存**　保留原场、原着色及同机位证据，不变动物质结算、历史或旧图。待新旧输入的白模与参考光复核后采用。

**R48 复核**　仅撤去无条件的厚度扩张仍可看见孤片。按方向一致性一刀切又会打穿刚出现的薄冰。保留有向中面，按实测半厚与当前显示体素的比值让补偿连续退场。第 61、62 组第 27 步的薄层仍连通，108、110 的俯视肩缘恢复连续。高门槛试样随同原件留存。

<a id="r49"></a>
## R49 · 有附着的薄底在自重下连续裂开

2026-12-17 · [原受力、接触输入和失败记录](../../../archive/vfx_source/river_prototypes/F10_footing_R49.zip)

- **位置**　`game/world_law/capabilities/quadrature/section_forces.hpp:125–186,216–278` 的有限支座、逐点拉压和切向反力。见留存输入 hit3，外物要到第 268 步才出现，第 14 步已发生第一次破坏。
- **原因**　许多相邻足点同时落在同一平面时，按接触顺序迭代会把主要冲量集中在一角。允许拉力后，对侧又会受到补偿。尚未长厚的层对此尤其敏感。还需排除界面几何纠偏放大了这种载荷。
- **重构**　对实际接触面先按有限面积和平衡力矩分配反力，仍受单侧接触和局部附着上限限制。脱离、断开、斜置时保留逐点约束。核对无来袭时的薄层、撤支、不同落点和带孔偏载。禁止改变画面掩盖自发失稳。
- **留存**　问题输入和原生版本单独归档，不作正常承载示例。旧 22–30 的原有证据保留。

<a id="r50"></a>
## R50 · 多处着地的实体在初次接合时反复自裂

2026-12-17 · [原力学、现场输入、逐步记录和白模](../../../archive/vfx_source/river_prototypes/F10_multi_footing_R50.zip)

- **位置**　`game/world_law/capabilities/quadrature/section_forces.hpp:211–265` 的共面支反力，`bearing.hpp:119–186,206–267` 和 `load_paths.hpp:190–258` 的截面、接合与分路检验。将原 106、110 的输入接入真实支撑后，前者未受外击已累计 171 次分离，后者两端相接处在 7 步内断了 5 次。
- **原因**　整体平衡无法唯一确定各接触点的反力。把自重平均分给整片支承，会让细小的新连接在两个原本各自稳定的基底之间传递额外力矩。薄层、晶体各自的方向和足印又会放大偏差。白模在接合附近有局部崩边，读数中的反复断接更明显。
- **重构**　按真实落脚处和分布质量求单侧可行反力，悬空和超出足印处仍需沿现存材料传力。核查连续截面、稀疏接合和分支的实际受力。复核自重、多根、撤支、偏载、撞击、撤托后着地。禁止按形态、长大时间豁免损伤或给新生物质额外强度。
- **留存**　已归档问题输入、受力版本和当时的检视。保留旧图和形态数据，待成因与对照复核后采用新结算。

<a id="r51"></a>
## R51 · 承载面撤走后，休眠配重留在空中

2026-12-17 · [原受力回调、输入、白模与观测](../../../archive/vfx_source/river_prototypes/F10_sleeping_load_R51.zip)

- **位置**　`game/world_law/capabilities/solid_sections.gd:99–106,205–243,561–601` 的代理移除、局部碰撞更新和承重刷新。旧 heel5 第 395 步、heel2 第 512 步可见。
- **原因**　物质托管的碰撞体在 Jolt 中为静态。其支撑点移动或消失后，原生探测已找不到落脚处，载荷从账中退出，但静止配重未被唤醒，视觉上滞留在原高度。
- **重构**　碰撞代理变化时只失效受影响的支点。支点消失、整体移动、转交或退场时，唤醒相应休眠物体，让原生求解继续。复核保留支座、撤支、融脚、静置后再掉落，禁止关掉全部休眠或手改落点。
- **留存**　原回调、输入和失败现场归档。检视只保留合法施力、撤支和热端输入。

<a id="r52"></a>
## R52 · 受夹持的配重沉入固着面

2026-12-17 · [双侧接触、输入与观测](../../../archive/vfx_source/river_prototypes/F10_opposed_contact_R52.zip)

- **位置**　`game/world_law/capabilities/solid_sections.gd:579–621` 的刚体回传，`quadrature/section_forces.hpp:203–228` 的单侧约束。130 组右侧融薄，配重落地后又被湿冰挤压。首轮第 522 步半径 80 mm 的球心低于地面约 9 mm。
- **原因**　Jolt 眼中的湿冰为静态代理，物质端收到配重的重力或冲击。配重下方的固定接触没有回传，持续挤压时背面法向重力投影和趋近速度都可为零。
- **重构**　复用真实接触流。刚体另一侧抵住静止环境时，只把受阻的单向运动限制送回相应物质位置，保持横向自由和原运动权。重放静载、撤支、融脚、穿孔与穿空对照，不改地面高度或物体轨迹。
- **留存**　归档原回传、约束、输入和含接触方向的逐步记录。保留对照，检视不另加隐藏碰撞。

### R49–R52 复查 · 2026-12-17

[旧输入重放](../evidence/structure_world/prior_inputs.csv)中，R49 的第一次分离从第 14 步推迟到受击后的第 277 步。R50 对应的 110 接成一片且没有再次开裂，111 缺料时仍分开。偏长的 106 第 124 步开始自裂，后续反复局部断接仍需留意。R51 的 128 保持静载，129、130 撤支或融薄后静止配重会落下。R52 的 130 末步球心高约 60 mm，半径 80 mm，仍有约 20 mm 压入。见[同机位复查](../evidence/structure_world/support.jpg)和[事件读数](../evidence/structure_world/moments.csv)。保留四份原始失败记录。

<a id="r53"></a>
## R53 · 球形冲切、截面扰动与断后补推

- **位置**　退回版本 `34b59aa` 的 `game/world_law/capabilities/contact_puncture_support.gd:93–115` 和 `quadrature/{impact_section.hpp:6–77,contact_failure.hpp:7–20,bearing.hpp:284–334,cleavage.hpp:50–210}`。
- **病因**　将受击物代理的旋转外包盒投影当作受力面积，随后按圆台圈定要飞出的物质。另一条路径的正弦项会改变实体归属。损伤一处到顶即可整组开边，开边时还另分冲量。第 123 组转动均匀球约 6.9°，同接触、同冲量，首断小块从 6.21 变成 64.41 kg。复算 189 个含破坏回执的物理步，单撤扰动，67 步归属改变，22 步块数改变。
- **重构**　A 改接触和运动，退出旧机械致裂。B 用真实接合截面和局部传力，C 在实际失效处开边，生成互补断面并分配原有运动。对照球自转方位、载荷分布、偏心落地、撤撑、无来客与关闭表现。白模不得靠换皮掩盖孔洞。
- **留存**　[原片与指纹](../evidence/structure_world/README.md)及上述版本留档。[旧机械破坏源码](../../../archive/vfx_source/retired_fracture/README.md)按原字节归档，移出活动构建。[同机位复查](../evidence/contact_support/revision.jpg)只验证移除后的接触与运动。结构失效另验。

## R54 · 角色鞋掌、碰撞和真实支撑面失配

- **位置**　`34b59aa` 的 `game/runtime/character_support.gd:11–56`、`game/art_lab/atomic_studio/hydric/structure_rig.gd:166–218`、`game/world_law/capabilities/solid_sections.gd:61–84,224–324,526–584,608–779` 及 `quadrature/rigid_sections.hpp:200`。
- **病因**　胶囊有地面不等于鞋尖有支撑。旧 121 在着地 0.4 秒后已有 71 个鞋部顶点进入复算冰场，均在胶囊以外。141 两片未断也能复现。碰撞与显示厚度差、接触与发布先后、独立动画都可能贡献。多点载荷只留最强处还会失去力臂。
- **重构**　共用有版本的碰撞表面与接触，保留局部位置、法线、持续和瞬态的份额。根据真实脚下几何校正可见姿态，不许反写物理位置或吸住失去的支点。白模侧看平面、倾斜、缝隙、走停和失足，再看参考光。
- **留存**　保留原角色、原输入、原片与源版本。仅替换授权的接触和显示响应，禁用为单个落点修骨架、抬高机位或扩大整块碰撞的做法。

**R54 · 撤下旧破坏后的复查。** 身体能站住并不保证鞋底有落点。沿用上述版本的 `runtime/courtyard_actors/humanoid_rig_adapter.gd:483–492` 和 `art_lab/atomic_studio/hydric/structure_rig.gd:166–218`，第 121 组平面静立鞋底仍有约一厘米间距。第 141 组两侧滑开时胶囊圆底能抵住边缘，鞋尖却先刺进隆起处，随后双脚都露空。保留原骨架、原动画与旧白模。由蒙皮的鞋底轮廓、腿长、可达的朝上接触和相对运动解算足踝、膝和骨盆，世界步结束以后再读姿态。验收要看侧面、正视、撤撑和两片分别移动时的关键帧，核对脚部蒙皮顶点，关掉姿态修正不能改变载荷或通行。

## R55 · 交接授权时改写运动

- **位置**　`34b59aa` 的 `game/world_law/world_ledger.gd:690–795`、`game/world_law/runner_ops/world_capabilities.gd:293–306`。
- **病因**　暂存控制票据时关闭重力并把线速度缩至 15%，到期只还原重力。特定来源的投射还有预备位移与速度。接续改变了物理运动。
- **重构**　移交只转授权、有效期和身份。暂停、引导和制动由真实作用承担。对照零步转交、到期、撤销和正式接手，核查重力、线角速度与原施力。
- **留存**　以原提交和原准入图留证。冻结的 v0.3 文件不动。旧定形、旧池格和气相的独立结算列为跨入口复核，不能拿本轮交接验收代替。

## R56 · 米制世界的小尺寸接触与边缘支撑

- **位置**　`34b59aa` 的 `game/project.godot:85–87` 使用引擎默认接触容差，`solid_sections.gd:170–197,608–681` 未显式处理静态支撑改变后的休眠。A 首轮 `game/runtime/courtyard_actors/foot_placement.gd:110–179` 的近景试验仍有斜面穿插。
- **病因**　同一半径 80 mm 的球在床面静止时球心最低约 60 mm，对应此引擎的 20 mm 容许重叠。静态支座停用时正在休眠的实体有时不醒。鞋掌绕踝关节转动，转动前沿重力测得的接触与转动后的鞋跟不在同一位置。
- **重构**　全局使用一致的米制容差，对照斜撑停靠、重物落地、两点支撑和双向冲击。支点真实几何变化唤醒相邻睡眠者。足底保留外围支承点，按转后位置重测净空，用垂直于斜面的误差核对蒙皮。不得按机位、受试者或检视编号抬高物体。
- **留存**　保留原提交、原片、退回记录和同机位对照。参数是当前工作尺度的工程设置，关卡级堆叠稳定另验。

## R57 · 共同下落时仍在承重

- **位置**　A 第一版 `game/runtime/character_support.gd:6–14` 与 `game/world_law/capabilities/solid_sections.gd:78–97`。用 121 的来料与来人，改用 129 的支点并同时撤去，另看只撤一侧。
- **病因**　胶囊自动搭乘平台，支撑一旦落空仍按体重的固定份额向下压。共同下落时，74 kg 的角色还给下方实体约 498 N，二者一同超重力加速。姿态也没有反映脚下突然失重和随后触底。
- **重构**　持续法向压力要扣除接收点自身的下落加速度。离开平台时限制向下吸附，失足后由自身速度与重力运动。按速度变化回读屈膝，保留角色的行走意图。对照同时撤撑、偏撤和静立，检查共同下落、再接触和动量，不按支撑数量编排摔倒。
- **留存**　保留本次观察、原输入与 34b59aa 的运动实现。控制器仍是运动学角色，不以接触读数声称已有全身动力学。

## R58 · 接触处看不清距离

- **位置**　`34b59aa` 的 `game/art_kit/B_media/matter/interphase.gdshader:130–138,174–212`。A 第一轮平面落脚近景中，校正过的鞋底与抬起的鞋底仍很难分辨。
- **病因**　重建表面已有方向光投影，环境照明仍不区分贴近的实物和远处物体。鞋跟、金属球和冰面间缺少逐渐收紧的接触暗部。
- **重构**　只在重建表面按实际米制距离与法线读取相邻不透明几何的深度。离面淡出，不在脚下画定位斑，不修改几何、碰撞或世界载荷。对照脚、球、空处以及白模和参考光，额外检查背景遮挡。
- **留存**　保留原材质版本与第一轮定位观察。屏外、透明体间和背面遮蔽不向世界提供任何证据。

## R59 · 透过厚冰的背景硬边

- **位置**　`34b59aa` 的 `game/art_kit/B_media/matter/interface_optics.gdshaderinc:286–316` 及 `interphase.gdshader:18–19`。124、125 第 276 步的明亮支座在冰墙里形成一条截然分明的带。白模正侧面复查确认没有对应的台阶。
- **病因**　按一条折射线采样全清晰背景，观察到的背光轮廓几乎不随冰层厚度和夹气扩散。近景容易把背面的边误读为穿插。
- **重构**　用已走过的固态光程和局部散射估算透射光束的张角与衰减，限制前景渗色。实物轮廓和水的透射仍按实际界面。核对白模、明暗背景、薄壳与厚面。
- **留存**　保留旧版本和观察位，深度与折射只用于观察。遮挡物不在屏内时沿用有限的屏幕空间近似。

## R60 · 多点撞击被放大或只在一端现形

- **位置**　`34b59aa` 的 `game/art_kit/D_events/D06_ice_flakes/surface_contacts.gd:75–85`、`surface_spray.gd:114–120`、`surface_audio.gd:82–85`。A 初次观察 `solid_sections.gd` 的 `_observe` 与 `_collect_rigid` 时，123 第 278 步多个同向接点的冲量模长相加可达约 956 N·s。
- **病因**　求解器报告的各接点冲量是局部估计，直接相加可能远超刚体实际动量变化。旧表面反馈只选最强处，双载荷时另一端没有相应的冰屑。接点数会改变响度与散射。
- **重构**　单侧且有连续速度记录时，按来物的动量变化约束估计总量，保留真实力臂和原读数。夹压、其他接触或信息不足时不拿净值折抵两侧。多处的显示份额按实测接点分发，各取局部法线和运动，资源上限仍归表现原子。
- **留存**　保留先前输入和原版实现记录。外部动力不明时不能从一帧速度反推精确接触力。只读反馈不向世界添加质量、裂纹或动量。

<a id="r61"></a>
## R61 · 整体运动无法表达局部承载

- **位置**　A 交付时的 `game/world_law/capabilities/quadrature/transport.hpp:152–285,307–384`、`section_forces.hpp:185–335` 与 `solid_sections.gd:712–890`。
- **病因**　并查集可以判定仍有通路，却允许略过所有冗余连接。整块的平动与旋转不能恢复夹压、弯曲和内部支撑。第 121 组静止时仅累加 Jolt 支座各接点会得到约 8.7 kN，远超该板和角色的重量。不能将求解器读数直接乘到破坏阈值上。
- **重构**　按形成坐标下的实际截面建立稀疏连接。受力读数需保持力臂，外部反力以可验证的动量交换约束，整体运动与相对形变分离。薄面、侧向支点、卸载、对向受力和自由飞行对照。
- **留存**　保留 [A 的输入与录像](../evidence/contact_support/README.md)和完整体运动路径。已批准的 B–D 扩充内部计算，禁止复活 R53。

## R62 · 单份损伤标记不能保存多处裂面

- **位置**　A 的 `quadrature/cells.hpp:86–94,237–276`、`rigid_sections.hpp:366–417`、`game/art_kit/B_media/matter/interface_optics.gdshaderinc:138–162`。
- **病因**　每份料只有一条主平面，无法记住第二处断开和余下接合。只有一个采样的大晶体没有内部接点。以主平面决定物质归属会把真实分叉抹去。
- **重构**　历史附在有身份的局部连接上。需要更高分辨率时使用共同分割平面和实测体积分配原料。主平面只供近景散射取样。以真实连通、白模实体边界、再次受载和同机位参考光检查闭合、裂纹、断面与新生材料。
- **留存**　保留既有材料图、晶体生成器和 R53 原件。只有在确认局部连接失效时才能发布开裂或分离事实。

## R63 · 被动换热的供受方和位置丢失

- **位置**　A 的 `quadrature/front.hpp:372–425`、`transport.hpp:575–605,628–634`、`parcel_phase.gd:70–104`。
- **病因**　多对邻接先合计需求再向一份热料扣款。两份液体立即顺序扣减，局部结果依赖遍历；纯固体不进此传热过程。只有总焓核对不足以验证局部作用。
- **重构**　按步初温度和有效界面计算各边候选，依据供受双方有限热容统一限量。被动热量逐对抵消，显热与潜热同账。热路、流出位置和新接合分别核对。看偏心融薄、留下的旧面和再冻结后再次受力。
- **留存**　保留旧 H、P 组输入、原生相变分合与既有准入结算，按[结构专题](structure_and_custody.md#section-d)复查。

## R64 · 计算细分不能制造无数的破坏起点

- **位置**　B–D 初轮工作区的 `quadrature/material_network.hpp:178–261`、`front.hpp:114–125,247–255`、`erosion.hpp:8–118` 和 `contact_puncture_support.gd:106–112`。
- **病因**　小份来料各自承受点载荷。以体积代替沿法线受压的面积，使越薄的附着层越容易自行破坏。把一切受损层排除在下次相变接收者之外后，同一片水会重复生成新片。复冻输入一度从约四千点增至逾一万四千点。热源移动还会制造过多细小凸块。续用重建前的碰撞子形状序号可能越界。
- **重构**　接触按实接邻域和力臂投影。薄片正面、侧缘采用不同投影面积。优先把连续的一份料交到有效前沿，绝不跨越干裂口。热细分在同一材料局部内保留结构归属，失连后再分开。几何版本改变时弃用过期子形状。对照厚薄、支点、反复换相和材料种类。检查显热、局部载荷、原有形体和断面。
- **留存**　该轮为本批研发中的退回记录，保留 A 版证据和原回放输入。本轮的中间版本、失败画面及数值不得当成交付或另做演示路径。

## R65 · 内部剖分露出假棱和整齐的横切片

- **位置**　B–D 工作区 `quadrature/material_network.hpp:9–34`、`boundary.hpp:134–218`、`B_media/matter/moving_interfaces.glsl:159–177,264–276`、`phase_intervals.gdshaderinc:46–68`。原晶枝载荷输入，固定相机对照供料结束前后以及真实破坏之后。
- **病因**　剔除了重叠的三角形，但仍用每个凸子区的所有支撑面独立计算光程和倒角。无损细分就能在光下读出横纹。长晶体逐次等分还会使多个真实断块呈反复近似等长的片状，断面方向对材料纹理响应偏弱。
- **重构**　按实际重合多边形求外露量。光学只对露出的棱着色，同源相连且凸性通过几何核对时跨内面取连续光程。磨损、分叉、开裂仍按真实占用。力学细分限制长宽比，在材料坐标中考虑原晶面的方向、局部渐缩与解理倾向，使用互补半空间，切割不付诸显隐。检查静止细分前后、变向冲击、脱落后旋转和退融后新面。
- **留存**　保留原晶簇、悬刃、铸件输入和旧证据。禁止以遮挡高光、粉尘、抖顶点或只换机位掩盖内部剖分。仅在同机位复核后采用新路径。

## R66 · 内部微裂泛出整团冰粉

- **位置**　`quadrature/surface_observation.hpp:142–175`、`rigid_sections.hpp:406–436`、`D_events/D06_ice_flakes/surface_contacts.gd:58–66`、`surface_spray.gd:107–114`、`surface_audio.gd:78–81`。完整板上落脚和真实失连对照。
- **病因**　把每个失效样本都当成向外界敞开的裂面。内部微裂也冒粉，换采样会改变碎屑密度。只继承最后一处面法线还会将粉屑错发到邻近完整部位。
- **重构**　在材料局部保存各个接面的中心与实接面积。区分仍连通的承力体内部破坏和独立后外露的两侧。按新增面积分配读数，粒子仅取实际暴露的局部，音色、光学可读受损未开的截面。关闭粉屑用白模、独立体和受力读数复核。反转观察顺序、改变采样不能制造第二次断裂。
- **留存**　保留 D06 资产与原接触输入。断裂粉屑和普通撞击碎屑独立撤项。更换其读数与取样，禁止在回放、人物或刚体上附带爆发事件。

## R67 · 退融时局部凸块构造失败

- **位置**　`quadrature/rigid_sections.hpp:174–296`、`solid_sections.gd:273–322`。撤去初次冲击、仅用局部热源融开并落重的对照，Jolt 拒收一份 25 点接触代理，报告约 7.31 mm 支撑误差。
- **病因**　旧检查只证实存在一个有体积的四面体。方向采样和裁面留下的局部近重合点、近共面窄条仍交给引擎，可能导致某一小块漏碰。
- **重构**　在局部形成坐标取稳定的四面体，再按最大支撑缺口补入原有点。误差小于接触分辨率时结束。只收缩冗余代理，不扩大材料。检查真实孔口、卸载、单边融薄、撤撑跌落、复冻和重载，不得出现凸包拒收或跨空支撑。
- **留存**　保留原取样、局部空隙检验和未解析薄层的物质权。禁止扩大整块外壳、吞掉未解析质量或关闭物理错误输出。

## R68 · 薄层处的几何重叠反复支付断裂动能

- **位置**　B–D 工作区 `quadrature/transport.hpp:339–382,619–641`、`front.hpp:127–142,255–266`、`separation.hpp:70–90`。原浅水结冰输入中，人物尚未入场，约半毫米的初生层已经碎开。第 26 步的冰在投影后、分离前仅有不足一焦耳动能，分离后达到约 54 焦耳。第 50 步样本已超过两万。
- **病因**　粒子与多个重叠薄片的几何侵入量进入速度冲量，再被当作碰撞功。小片加速后增加子步，反复收取同一笔虚假能量。大范围裂痕又会使前沿反复新建薄片。对薄层底部和液相一并观察，单看高处较厚的冰片未暴露该问题。
- **重构**　穿入修正与动力学分离。法向冲量只响应真实闭合，按有效质量结算消耗。核对零相对速度的重叠、对向浸润、浅水初生层、再次冻接和运动壳体。白模撤掉粉屑，检查层面、自由水和承载者，再对照参考光。
- **留存**　保留浅水、原水冻融与所有供料输入。禁止跳过薄层、在角色入场前免伤、封顶碎块速度或靠切换显示遮挡。如果达到采样分辨率，未解析的相分数仍须守住当地热账和质量。

<a id="r69"></a>
## R69 · 受控悬水被当成自然排水

R69–R82 记录旧版及回补中间状态。修正后的[共同技术入口](structure_and_custody.md#repair)与[重新录制的排水、接合和复载](../evidence/structure_evolution/README.md#repair)另列。下列退回时的数字不作为当前结果。剩余的数值边界见 [R83](#r83)。

- **位置**　2026-12-17 工作区 `game/art_lab/atomic_studio/hydric/phase_desks.json:2486–2501,2538–2549,2795–2810`，`game/data/magic_v0_5/flow/admitted/part_flow.json:294–355`，`game/world_law/capabilities/quadrature/transport.hpp:49–55,634`。
- **病因**　切换作用后取全相，抵重与随动制动持续到再冻结束。133 在再取热前有约 29.1 kg 水停在约 1.18 m 高处。只改为托冰，同一时点约 22.2 kg 落到底部。两种输入的热账都可以成立。
- **重构**　分清材料身份、相别与作用范围，沿同一选集检验相变前后，明确显示仍有外力的对照。白模查脱离速度和落点，参考光看透、滴落和湿边。只变施力对象再看一次。
- **留存**　原片、原声明保留作随料约束对照，撤回自由排水结论。不得通过加速度补偿、按编号屏蔽驱动或表面粒子假造落水。

## R70 · 近邻越过空隙传力

- **位置**　上述工作区 `quadrature/cells.hpp:339–352`、`transport.hpp:153–175`、`material_network.hpp:296–316`、`section_contact.hpp:34–76`，原图录 149、155 与 133 的首次连通。
- **病因**　中心连线方向的邻域容差允许没有实接的薄层进入连接图，再据体积估算截面。155 一次重放第 443 步主块仅余约 55 g 新料。与它有关的 14 条承力边在同一步有限实体投影中全部存在正间隙。剔除新料只能证明图依赖它。
- **重构**　分开母体内部和重新接合。跨面需新料来历、局部接触与非零截面，面积和力臂传到损伤与分离。退融复核旧路。查斜面、单侧、干压、细分和薄接合，白模与实际截面并看。
- **留存**　保留原始录像和输入作反例。撤回薄层承重推断，禁止通过缩放渲染壳、整体收紧邻域或指定支撑对象的成败代替修正。

## R71 · 两次制冰未经历断裂，入口遮蔽了新料去向

- **位置**　`phase_desks.json:3259–3278` 及同源 147–150，`admitted/wet_rim.json:339–345,412–417`，旧图录 `structure_evolution/supply.jpg` 和 `ligament.jpg`。
- **病因**　相向制成两片后，出口贴近上缘扫过，同时取热。缺少真实破坏、旧伤和清晰的入射、流失。平滑表面可能遮住物理间隙。
- **重构**　由外载实际折开同一实体。先观察不冷却的来水，再改变取热或供应，撤去固定并复载。复核旧断面、局部附着、可见水路和真实承载。连续表面只读占据与断面，侧看和近看均需对照白模。
- **留存**　原件限两端独立形成的比较。保留接不回、载后破坏和再融失败等有效结果，禁止预切、隐藏漏水、另造修补模型或为某一处断口写专用响应。

## R72 · 薄层的液体接触边和固体边不一致

- **位置**　同一工作区 `quadrature/wet_contact.hpp:28`、`reference.hpp:31,143,226`、`deposition.hpp:278–295`、`grain_contact.hpp:102–137`、`heat_interface.hpp:107–122`、`boundary.hpp:75`、`fracture_faces.hpp:51` 与 `B_media/matter/moving_interfaces.glsl:302–359`。对照 `section_contact.hpp:34–45`、`rigid_sections.hpp:302`。
- **病因**　用于连续重建的横向核宽曾进入碰撞、取样和换热。其半径为等面积半径的 1.56 倍，入射水可能先在冰边之外停住。相反，实体接触和有效惯量按原截面处理。观测上的厚边会进一步弱化缝隙。
- **重构**　有限实体共用等面积半径、真实厚度、裁面与材料坐标。候选搜索允许保守扩张，实际结合、受冷和传力不得沿用扩大的范围。分离重建带宽与覆盖，查薄层边缘、断后补水、晶根、浅水、重复凝融的原始状态及同机位轮廓。
- **留存**　原证据和输入保留。禁止把支点挪近、单独调水源碰撞、改变光学厚度或跳过薄层来恢复旧片结果。

## R73 · 斜薄层误脱离与初生层过度分块

- **位置**　D 回补首轮 `quadrature/section_contact.hpp:90–150`、`transport.hpp:173–225,275–301`、`material_network.hpp:193–240`、`front.hpp:259–293,373–401`。换回原浅水输入 30，人物入场前已有大量毫升级薄屑。横向供料在外力到达前也可能断开。
- **病因**　两片厚度悬殊的材料相交时，两侧端面中点可能落在薄片之外。另一方面，把每次供料与每颗短暂独立的晶核都当成新的弹性分区，会把连续材料切成大量刚度相差悬殊的微段。若合并局部相份额时让既有片的中心横移，还会拉丢真实连接。
- **重构**　先取双方沿轴投影的共同区间，再在其中求有限截面。复核薄片增长的占据和支撑，结合实际截面与已有损伤处理局部自由度。检查浅水从初生到受载、原厚片受击前、反复相变和有旧伤的补水。白模排除悬片与过度撕裂，参考光对照碎边和水路。
- **留存**　保留原检视输入与 R68、R70 反例。禁止按片重免伤、按阶段关闭结构求解、放宽接合距离或抹掉旧断面。调试迭代不作为艺术交付。

## R74 · 湿缘阻力随整份水质量放大

- **位置**　`game/world_law/capabilities/water_phase.tres:23–24`、`phase_constitution.gd:31–34`、`quadrature/transport.hpp:401–423,665–685`。仅对固相施力的对照中，液相抵重冲量为零，部分大份融水仍长时间挂在冰底。
- **病因**　原来的法向阻尼按脱离速度和最高 48 m/s² 结算。只要每个子步都接触，便可抵消远超过自重的加速度。相对速度耗散没有注入动能，但允许的拉力随水的体积增长，完全不看湿边尺度。
- **重构**　材料给出单位湿边长度的力尺度。按局部接触圆、有效质量和时间约束法向阻尼，切向阻尼只取湿润占比。两端仍收相反冲量，止滑不反向。比较同样高度的轻重水滴、无接触落水、留在上表面的水与受控抵重。重放薄冰、旧断面与来水，检查白模排水和参考光残留。
- **留存**　旧片和初态继续保留。禁止按重力方向筛除底部的水、规定排水速度或抹掉真实承托的余水。

## R75 · 肉眼不可见的断口与沿水柱反向冻结

- **位置**　D 回补首轮输入使用 `admitted/wet_rim.json:64–97,359–373,699–708` 的沿面取热。试件顶约 0.77 m，冷端高 0.722 m，作用半径 0.245 m。`B_media/matter/moving_interfaces.glsl:302–355` 及 `quadrature/transport.hpp:235–335` 对照。
- **病因**　真实断面仍可能紧贴，重建核还会遮住细缝。水刚接触就结冰，生长又为下一份来水提供新界面，最终沿入流向上形成接近 0.96 m 高的顶。原定 0.992 m 的落球中心与积冰相交。这样的落点无法证明在接缝上方恢复承载。
- **重构**　保留沿水柱生长的可能。检视另加真实退融与低位换热输入，给来水和落锤留出完整可见行程。用外观、实际截面和承担的载荷共同判断，检查未受冷、偏供、接合后再次去热。核对重建带宽与有限占据。
- **留存**　初轮只作退回记录。禁止替破口抹缝、按高度裁掉形体、指定落球初始接触或改动相变规律去压平顶端。

## R76 · 整块吸收的功集中返给少数小片

- **位置**　`quadrature/cohesion.hpp:61–97`、`separation.hpp:9–85`、`section_forces.hpp:223–254,349–363`、`material_network.hpp:327–354`。D 回补中复查未改的浅水 30，旧基线也存在个别小片高速弹飞。中间版同一步接触的 74 kg 来物趋近速度约 2.3 m/s，第 142 步一片约 13 g 的冰出现约 150 m/s。关闭 Jolt 托管仍出现。
- **病因**　原试算把超过失效点的弹性能继续外推，整块分离共用一个功上限。自平衡的总反力除以极小局部质量，允许把大部分功分给一个远处的点。支承又可把本步外来冲量造成的减速重复记功。旧运动所有者上尚未结清的外力也需要在移交时核对接点有效质量。
- **重构**　按真实断开截面、强度峰值与两侧实际参与体积限制可恢复能。各片投影后再统一去除平动与转动，结合外来功与断裂耗散复核，不由接触者指定碎块或发射方向。核对同一步的功、离体动量、落点、复载和托管切换。
- **留存**　保留浅水、落锤、断后补水输入。禁止靠指定速度、隐藏小片、延迟重力、禁用托管或按击中对象换破坏规则收场。

## R77 · 同一来源的近邻被当成持续接触

- **位置**　D 回补中间版 `quadrature/front.hpp:131–144,255–260,302–314,373–397`、`heat_transfer.hpp:64–84,120–134`。同一薄片部分融开又凝固的共用入口。
- **病因**　同批、同选集且中心距离在采样范围内，可以优先找回旧接收点。迁移或早一步结算会改变实际接触。保住总质量和一阶矩依然可能把两份隔空的料合成一点。
- **重构**　把来源、选集和距离用作粗筛。由当前实体与液体的湿接触决定能不能合并。晶面退料仅与接触释放体积的液样合并。失去接收点的物质按独立相份额保留。换热先记账，无后续实接时不得把质量转移到原接触点。
- **留存**　保留旧热路和来水，检查撤力落空、重冻、孤立晶粒及退融。禁止按来源放宽接触或按结果吸回邻粒。

## R78 · 按出生分组预分配支反力

- **位置**　D 回补前 `quadrature/foot_pressure.hpp:55–103`、`section_forces.hpp:269–282`。同一支面上先后形成的薄片与共同承载的接合体。
- **病因**　支座对自重的反力曾按形成批次给初值。同一接触面因分批供应而改变分配，稀疏接点还可能替远处悬挑区承担过大的局部压力。守住合力不保证局部合理。
- **重构**　按支面投影上的邻近质量、支撑面积给无拉力投影初值，核对合力与力矩。实际接触约束仍作最终裁决。只变出生标签复核同一分布，另试偏载、自由下落和近边接触。
- **留存**　保留旧浅水、晶根及补水输入，禁止按来历规定负担、承重或修复成功。

## R79 · 碎片擦碰被当成承受另一整块的静载

- **位置**　`game/world_law/capabilities/solid_sections.gd:660–663,687–698,769–786,804–839,893–908`。D 回补中撤力后复查，接触序列第 369 步约 10 g 的碎片与 11.45 kg 主体短暂相邻，Jolt 该点给出的冲量为零，结构侧却登记约 46.5 N。
- **病因**　由托管体接触缓冲读到的同域碎块被归入访客。单点相擦也可能被分配对方重力在该方向的完整投影。该分配不能区分自由碎块与支座，污染外载读数，也可能让接缝错误失效。
- **重构**　保留双方由物质侧处理的接触。已有一方由刚体引擎处理时，传递实际接触冲量，区分已结算与待结算的一侧。相互接触不进入外来载荷、静止访客补测和配重分配。复核擦碰、真实撞击、撤力与二次加载。
- **留存**　保留原输入与零冲量反例。禁止按小片质量截掉接触、把擦碰一律视作支承或给碎片设置免伤期。

## R80 · 退融的亚采样份额逐步长出成千个微滴

- **位置**　D 回补中间版 `quadrature/front.hpp:232–267`、`heat_transfer.hpp:130–136`。约 2.2 cm 采样、多次凝固后再加热的 17.74 kg 试件，第 555 步 4,259 份液样中 2,219 份不足 0.5 g，共约 0.30 kg。
- **病因**　不允许隔空归并后，外部热源每步都能把没有实际接收面的毫克级熔出份额拆成独立运动点。相同材料的被动传热已有小份额焓储存方式。两条热路的分离尺度不一致，造成过量邻接和极小的质量比。
- **重构**　两条退融热路共用局部焓和最小独立体积。仍有可接收的实接液体时可立即并入。局部份额达到可分辨尺度或该点全部融尽时立即分离。每个独立液样从生成时按其局部速度与重力运动。验证微量输入累计、全融、投向反转、落水、重新接合和负载。
- **留存**　保留连续输入作复查。不得牺牲热账、丢弃小滴、延后既有液样重力或用表现粒子顶替世界物质。

## R81 · 初生冰与可黏结支点之间的正间隙

- **位置**　`quadrature/section_forces.hpp:159–203`。检查冻接资格时发现，注册了抗拉强度的静态支点允许距支面约 0.14 个采样间距的新料建立抗拉连接。原排水和补水组的支座强度均为零。
- **病因**　把接触搜索范围与初次黏结资格合用，可能允许隔空挂住。新生实体的有限压入和正空气隙必须区别处理。
- **重构**　搜索仍保守。建立连接和分配抗拉额度时，只有已到达支面的新凝料进入，正间隙只留共用几何舍入容差。用平行薄层检查贴面、正隙、未登记支点和干接触。
- **留存**　原输入无黏结，保留零支撑强度。不得提高黏结强度或变动支点来修复检视组。

## R82 · 断口下方的受控碎冰与落水混读

- **位置**　D 回补工坊试制输入在第 205 步切换 `admitted/wet_sheet.json:336–359,409–420`。与 `phase_desks.json:3259–3266` 的供水边界同类。第 202 步约 20 g 冰片在断口下方仍有抵重和制动。
- **病因**　受控固相包括脱离的碎片。参考光的透射和湿缘可能使它与下落的水滴混淆。继续保持这种约束也会削弱供水阶段的自由支撑检验。
- **重构**　保留约束能力和显式对照。新检视先在热路结束时撤去全部托举和制动，再打开供水。检查第一处落水前的真实裂面、承力和残片下落。来料与复载阶段都核对实际的分相外加冲量。
- **留存**　不按连通块大小藏碎片，不替小片关掉作用，不用附加重力补落。锁住全相的旧输入只能用作受控对照。

<a id="r83"></a>
## R83 · 极薄接触的重复裁面差异，保留观察

- **位置**　`game/world_law/capabilities/quadrature/transport.hpp:156–199`、`section_contact.hpp:94–154`、`material_network.hpp:374–385`。第 158 组第 462 步，材料点 834 和 1052 的既有边在当前姿态下复裁未得到正面积。复载第 438 步没有这种差异。
- **病因**　连接历史按材料身份随刚体运动，已改形的界面另行裁切。实际传力和离线复查在现姿态重求有限截面。接近相切、切口边缘和极薄片时，历史与重裁可能不一致，舍入和离散截面的具体贡献尚未分清。本次[逐边复核](../evidence/structure_evolution/README.md#precision)排除这些边后没有改变任何连通分组。
- **重构**　若遇仅靠此类边维持的分组，先在材料局部坐标复核两侧裁面与共同区间，分别旋转整件、退融和改变采样间距，定位是姿态误差还是实际失料。复看相同断口的白模、各自归属和接触力，检查最后一条承力路径是否应该失效。
- **留存**　保留原始输入与精度边界。不得增加外轮廓厚度、放大接合容差，或靠删去特定编号的边取得预期结果。

<a id="r84"></a>
## R84 · 极小固相凸包的可见形体与碰撞资格不一致

- **位置**　E 基线 `game/world_law/capabilities/quadrature/rigid_sections.hpp:175–196,246–272`、`solid_sections.gd:286–330,354–373`。原第 35 组等重放在提交复合形状时收到 Jolt 初始三角面面积过小的拒绝。
- **病因**　仅检查长度、两条高和质量，仍可能把底面积小于引擎可分辨尺度的凸壳交出去。重建失败的部分在材料侧仍有质量和外表，运动代理却不能按它承载。
- **重构**　在本地空间验最小有效面积及厚度，只向 Jolt 提交可解析的内接支承。区分无变化、形状退空和新形状。移交资格需检查真实有效代理。未解析的料继续由材料域输运、受重力、换热。重放浇注和退融，对照白模、实体及实际支撑。
- **留存**　保留原来料与支点。不得放大微粒、添加替代球、静音报错或按材料名隐藏它们。

## R85 · 旧刚体按碰撞事件选切块，无法保留普通固体的内部承力史

- **位置**　`game/world_law/proxies/rigid_proxy.gd:299–304,985–1047,1556–1588`。旧事件将命中类别、部位和种子交给即时切块。
- **病因**　按接触者挑选分割无法解释换支点后的裂面和累积损伤。额外挂一份结构模拟又会造成重复承力与重复扣量。
- **重构**　对通过封闭几何和材料准入的原物件，按材料坐标离散有限截面，沿共用受力、损伤、分离和托管路径提交运动。按原外皮和真实露出的内面分层着色。白模检视改支撑、改落点、再次撞击与无载对照。
- **留存**　未迁移的旧资产保持原入口与适用边界。已接管的同一物件不得再执行旧支路。准入失败不改原物件。

## R86 · 金属固相只会脆断，不能留下卸载后的塑性形变

- **位置**　`game/world_law/capabilities/phase_constitution.gd:13–25`、`quadrature/section_elasticity.hpp:89–125`、`quadrature/material_network.hpp:384–408`。受载后的形变仅有弹性位移与损伤。
- **病因**　接近熔点也没有材料屈服与残余应变。单改颜色或顶点位移会使白模、支承位置、断裂和回熔分离。
- **重构**　将屈服和温度响应作为可选结构参数。在分辨范围内按实际载荷更新材料形状和碰撞版本，复查卸载、冷却和退融。观察同载冷、热和零载白模，参考光核对热芯、旧表面和新断面。
- **留存**　保留旧浇注、热源和输运输入。禁止预弯、按时间插值或以冰的伴生特效掩盖错误。

## R87 · 热金属受载后与冷件同色，曲面缺少冷却读数

- **位置**　`game/art_kit/B_media/matter/metal_boundary.gdshaderinc:16–25,53–58`、`conductor.gdshaderinc:19–26`、`moving_interfaces.glsl:397–411`。同一铸件 320 K 与 1190 K 在检视台参考光下近乎同色。
- **病因**　平面只留下很小一部分固态热辐射。非平面固相的温度通道只在诊断视图重建，常规着色回到熔点。自发光与反射的强弱分配无法读出软化和退热。
- **重构**　保留白模受力轮廓。以实体表面焓扣除潜热后还原显热，曲面复用求积权重，避免空邻格抬温。按固态热辐射与氧化表面反光分层，换温度、撤热源和再浇注检视。
- **留存**　保留原导体窗口反射、液相着色与旧浇注对照。禁止用机位、加载时间、弯曲量或命中事件调色。

## R88 · 两件独立材料持续接触时缓慢互穿

- **位置**　`quadrature/section_contact.hpp:50–84,158–176`、`quadrature/material_interface.hpp:101–121,173–213`（E 首轮）。11.7 kg 岩样放在冰面中心，约 2.5 秒后底部降至 0.620 m，冰顶约 0.650 m。
- **病因**　接触只投影一次代表点速度，摩擦又改变转动。小的压入误差在持续承载中累积。压得越深，居中的重叠截面越像一块支点，重量能平衡也不能证明界面正确。
- **重构**　在两侧真实极面求公共轮廓，保留有限接触力臂。交替迭代受压、摩擦和下方支撑。位置约束独立于速度与热量，重新裁面后复测持续承载、斜滑、重落和卸载，不按物件形状或身份分配碎块。
- **留存**　保留第一次输入、旧观测和失效值，首版互穿镜头不作合格证据。禁止抬模型、改相机或固定接触者。

## R89 · 浇铸物退热时显出求积分格，热固体偏粉

- **位置**　`game/art_kit/B_media/matter/metal_boundary.gdshaderinc:10–28,86–102`、`game/world_law/capabilities/quadrature/boundary.hpp:186–201,290–304`。E 首次修订后，载重铸件左半冷却时仍能逐格辨认出内部截面，槽内凝固物呈粉橙色。
- **病因**　同一区域的反射、氧化暗部和红热辐射彼此相加，阴影缺乏层次。每片外表只读单元中心的焓，临近单元共面时也会突变。白模外沿与载重后的弯曲连续，问题在观测采样和明暗组织。
- **重构**　在真实相接且未开裂的截面上求共享角点的显热温度，保留原始独立热账、精确外沿和诊断视图。按材料坐标区分反光、暗色氧化皮和透出的红热，重看同形冷、热、撤载冷却和新生曲面。
- **留存**　保留原位旧导体函数和诊断数据。第一稿色调与分格画面留作退回对照，禁止用时间、部件号或画面坐标画出冷却带。

## R90 · 截面仍相连时高光误描内部边界

- **位置**　`quadrature/boundary.hpp:265–285`、`B_media/matter/metal_boundary.gdshaderinc:25–42` 的第一版折边光。受热屈服后的连续表面亮出一圈圈分格。
- **病因**　一片承力截面只有极小一角露出时，整张无限延伸的平面也被标成外棱。解析反光把窄角扩张到了连续的整条内缝。
- **重构**　部分遮挡的面保留真实裁切后三角形和出射路径。仅完整外露的邻面参与无限面折边光。核对同一坯料屈服前、残余弯曲和真实退融后的外沿。
- **留存**　旧参考光只用于定位错误。保留有限遮挡与接合面几何，禁止靠重新连上断面消线。

## R91 · 金属液面的深浅与折光边缘难辨

- **位置**　`game/art_kit/B_media/matter/metal_boundary.gdshaderinc:89–119`。E 的初版石槽对照里，开口外铺开的薄流、下冲的热料与深池共用大块浅桃色。
- **病因**　大范围的热辐射、迎光底色和反射同时抬亮背光面，入射角变化只剩细白轮廓，折返处的暗部几乎消失。白模中的流股和跌落仍可分辨。
- **重构**　保持材料表面、真厚度、流速和热量不动。用连续法线和粗糙度观察宽窄不同的反射，保留低角度的暗金与热芯，按温度和材料坐标处理氧化膜。用同一参考光检视流股、摊薄、越阶、凝壳和回熔。
- **留存**　保留旧导体函数与旧浇注对照，初版石槽仅供析因。禁止按时间或落点描反光、给材料加常亮光源或修改实体以修正明暗。

<a id="r92"></a>
## R92 · 复合支承占满接触记录，其他材料一侧漏读来物

- **位置**　初稿 `game/world_law/capabilities/solid_sections.gd:405–407,746–803`、`solid_stock.gd:143–150`、`parcel_quadrature.gd:633–655`。第 165 组把释放点平移到梁中心即可复现。初版关于改变落点能解释断裂的判断撤回。
- **病因**　跨对象接入前，来物登记在第一件材料上。第二件可动石梁只能读自身复合碰撞体。第 62 步支承已占满 48 个槽，梁上没有来物记录。落锤侧仍记录到约 3.69 m/s 的法向接近速率，梁错过整个入射过程。单看锤已停住或梁有破口无法发现漏账。
- **重构**　同一运动组汇集已登记来物的弱引用，按物理身份去重，各件只取实际接触到自己的点，已读来物侧的物体对跳过接收侧副本。热界面探测与落点控制保留原归属。解除关联同时结束机械观测共享。复查同梁同锤改变位置、撤掉来源、再次碰撞和跨对象解除。
- **留存**　保留第 165 组原输入与下文链接的偏移记录。旧画面只用于分析。不得扩大缓冲区碰运气、指定哪些部位能断或按冲击者名称补冲量。按[新旧实测与同机位对照](../evidence/material_handoff/README.md#feedback)复核。

<a id="r93"></a>
## R93 · 托管归还当步丢掉一次性冲量

- **位置**　`game/world_law/capabilities/solid_sections.gd:614–628,1013–1077`、`quadrature/rigid_sections.hpp:590–613`、`quadrature/transport.hpp:595–627,725–732,839–851`。令一截 58.347 kg 的冰带着横速和自旋自由落下，进入第 14 步时第一次施加横向冲量。
- **病因**　读回的是上一个区间的托管结果，旧逻辑却把本步的可用时间也扣完。若这时要收回托管，本步重力和新载荷都可能被跳过，一次性输入随之消失。反过来，先推进材料、发布碰撞体时才决定委派，也有两边重复推进同一区间的风险。
- **重构**　读回时不扣下一步时间。推进前提出委派，按本步接触、换相与覆盖重新决议，只有本步仍获托管的材料让出运动。对比允许与禁止托管，分别施加瞬时冲量、连续支撑、偏心力和零输入。这里横向实得由 0 变为一次 116.695 N·s，下一步初横速由 0.081 变为 2.081 m/s，下落仍继续。
- **留存**　保留[同一初态的修复前后读数](../evidence/motion/handoff.csv)，分别看进入第 14、15 步的记录。不能在归还时补速度或推迟一帧重发。两种积分分步不同，不要求位置逐位相同。

<a id="r94"></a>
## R94 · 托起负载后，冰面仍按完整自重承压

- **位置**　`game/world_law/capabilities/world_contact.gd:12–36`、`solid_sections.gd:751–777,846–882`。约 51.02 kg 的普通刚体落在冰面上，待稳定后逐步托起一半、全部、再撤力。
- **病因**　刚体接到了外力，而支承估算只读重力和速度变化。稳定接触时速度接近零，物体看似静止也可能已卸载。按旧算法，约 500 N 的自重始终全部进入了材料。
- **重构**　保存最近两个有输入的物理步及刚体身份，按刚刚解完的区间对齐。持续的合力与力矩参与支撑及其作用线估计，单次冲量从速度差推算的冲击中分离。接触观测只解释既有响应，不再次给刚体施力。分别开关冰体托管，核对满载、半载、无载、复载四段。
- **留存**　[修复前](../evidence/motion/support_before.csv)与[修复后](../evidence/motion/support.csv)第 62、85、123、158 步对照。后者稳定段约为 500、250、0、500 N。禁止用高度、检视组号、输入滑块或画面静止判定卸载。复合接触各点的分摊仍是估计。

<a id="r95"></a>
## R95 · 工坊停在末帧时冻结未结束的冰响

- **位置**　`game/art_kit/D_events/D06_ice_flakes/surface_audio.gd:45–56` 与 `game/art_lab/atomic_studio/hydric/phase_front_studio.gd:540–545,578`。第 210 组演完停住，保留声音，在无头模式下等到第 340 帧退出。
- **病因**　暂停时将已播放的短撞击和裂响也挂起，停在末帧会将尚未放完的两条尾音留到销毁。无头退出报告 `glacial_split.wav`、`glacial_knock.wav` 及其播放实例。对照放完尾音或提前静音可消除这一复现。
- **重构**　暂停阻断新起音，既有单次声音自然收尾。静音及切换来源仍立即停声。保留手动开关，提供从启动即静音的检视选项供离线抓图。原速听完与静音批量跑分别复核。
- **留存**　保留原两条音源、单步、重放和静音入口。禁止按检视编号删声。中途强制终止时仍在播放的音频不能作为已经正常收尾的证据。

### Ⅱ-E 对照 · 表面碰撞与持续摩擦

- **位置**　`game/art_kit/D_events/abrasion/surface_foley.gd:56–62`。第 223 组落地发声立即暂停。原样本第 146 步短音长度 0.70 秒，音高倍率 0.831。等待超过有效尾音时长后，声部仍处于挂起状态，解除暂停时再次处于播放状态。
- **病因**　一次撞击已经发生，尾音有独立寿命。把所有播放器都挂起会保存过去的撞击进度。摩擦则需要现场持续输入。
- **重构**　暂停阻断所有新起音，仅挂起滑动声部。短撞击自然衰减，静音、换组和退出仍主动停声。对照同一次落地，等待超过音源时长再解除暂停。
- **留存**　保留冰、石的短音和摩擦音源及独立切换接口。移除统一挂起短音的处理，不按组号或帧号改声部。

同样的第 146 步暂停并等待至预期尾音结束后 0.42 秒，播放与挂起状态均清空。原步解除暂停后仍未再次播放。

<a id="r96"></a>
## R96 · 固体换手时画面停一帧或跨两步

- **位置**　`game/world_law/capabilities/solid_sections.gd:614–627,1066–1094`、`quadrature/transport.hpp:750–751`、`game/art_lab/atomic_studio/hydric/phase_front_studio.gd:551–577`、`parcel_bench.gd:687–703`，以及 [Ⅱ-D、E 首版录像](../evidence/motion_continuity/README.md)。旧视频 30 fps，动图 15 fps。
- **病因**　物质完成本步积分时，刚体节点仍保存上一步的姿态。委派时本步由 Jolt 负责，过早采样会多显示一次旧姿态。交回时同一画面包含上步 Jolt 与本步物质的位移。原速逐步重录中，第 232 组冰块的相邻位移为 15.2、0、15.8 px，第 229 组石块为 10.8、23.7、12.9 px。只加快录像采样仍能复现。
- **重构**　在真实物理步完成后读取已解算的姿态。沿用材料坐标和当步归属，统一观察体积、表面和附着点。保持 [R93](#r93) 的单次积分，禁止用插帧推测碰撞、删掉停顿帧或关闭托管交付。
- **留存**　保留旧图、原录像与托管开关作对照。换手以身份和实际事件定位，重放步号允许因碰撞而变。以同机位白模、实材、逐步位移和独立的实时成本复核。
- **复核发现**　`quadrature/transport.hpp:750–755,1015–1018` 在本步初让出积分，`material_network.hpp:468–479` 却可能在本步末因开裂撤销托管。首轮改读实姿后，第 223、232 组落地时仍各有一次材料有速度却原位停步。保留原录像，按原成员而非易变的岛编号找回未执行区间，沿用原有固体重力、支撑与接触求解，已消耗的冲量不回放。
- **复测**　[同机位连续四步与工作区录像](../evidence/motion_continuity/README.md#cadence)。落地出现裂纹的当步，第 223、232 组对应物件从原位停留变为移动 9.56、12.38 px，后续仍按接触减速。首次绘制与密集重熔的帧时峰值另列，未作稳定帧率承诺。

<a id="r97"></a>
## R97 · 反应区的首版灰阶像团雾，焰根沿气格鼓包

- **位置**　Ⅳ首轮 `game/world_law/capabilities/quadrature/combustion.hpp:210–228`、`game/art_kit/B_media/thermal/luminous_transport.glsl:41–77` 和 `luminous.gdshader:26–65`。[热木料第 72 步](../evidence/combustion/first.jpg)。
- **病因**　挥发物在暴露面析出，格心统一发亮却抹掉了亚格位置。宽核重复积光，前后沿同样不透明，定距采样在近景显出层带。灰阶下木料被一整团白遮住。
- **重构**　保留表面释气矩，分开反应的位置和空气输运的格心。细网格上由速度、发热和上游历史卷出焰舌，在采样时分离薄亮层和低消光的内部。以中性灰阶复核透空、附着和变向，再开颜色、炭化和照明。
- **留存**　保留首轮图、同一木料与空气初态及供气对照。仅重构本轮未交付的读数和重建路径，禁止从摄像机或噪声反写热量与火源。

<a id="r98"></a>
## R98 · 强供料窄束等宽上冲，烟在空气域边缘露直线

- **位置**　Ⅳ检视中 `game/world_law/capabilities/quadrature/gas_transport.hpp:46–78` 与 `game/art_kit/B_media/thermal/luminous_transport.glsl:51–95`。[持续送入挥发物和横风撤项](../evidence/combustion/column.jpg)。
- **病因**　中心稳定供料时，匀速率扩散无法表现热剪切层的卷吸。第 129 步中心线上升速度在高 2.7 m 处超过 5 m/s，局地还在放热。光学历史又把流速大的热尾延得很长。烟离开开放边界后，可见积分没有边界过渡。
- **重构**　同一空气面两侧按相对流速交换组分和显热，受既有供方通量上限约束。发光历史同时受冷却和局部输运长度限制。透射层只在开放面终止处收敛，不改实体去向。先比较同量供给的热、含氧与灰阶剖面，再看短焰、强束和风中余烟。
- **留存**　留上图及同一输入的复测结果。重构本轮未交付的通用混合与光程，不截短任何单独构筑，不以镜头修改速度或反应量。

<a id="r99"></a>
## R99 · 湿面投光过曝，热石与常温石难分

- **位置**　Ⅳ阶段 `game/art_kit/B_media/thermal/stock_fibre.gdshader:43–52`、`luminous_transport.glsl:82–86` 与普通石材 `game/art_kit/B_media/rock/stone_section.gdshader:14–24`。[六件木料投光、撤光与热羽中的湿面](../evidence/combustion/response.jpg)。
- **病因**　湿料的清漆高光比烧红的炭还刺眼，撤掉投光后纹理正常。局部蒸汽的消光过早饱和。预热石材虽已向木料传热，冷石光学没有温度输入，无法追溯火源。
- **重构**　湿面保留木纹和较宽反光，水汽按密度渐入。抽出各连通件的局部状态采样，让矿物也读取实际温度并保留矿纹。不因石头发红而增加空气燃料。分开看受光与自发光，换温度、位置和湿度复核。
- **留存**　保留撤项图和原有冷石基材，沿用同一矿物着色器与暴露断面。无测量输入时维持冷态。

<a id="r100"></a>
## R100 · 撤去供给时地面跳暗，细焰与烟纹固定向上

- **位置**　初版 `game/art_kit/D_events/thermal/radiance.gd:74–99`、`game/art_kit/B_media/thermal/luminous_transport.glsl:49–81`、`game/art_kit/B_media/thermal/luminous.gdshader:55–86` 和 `game/art_kit/A_carriers/thermal/luminous_volume.gd:24–101`。Ⅳ 工坊 292 的 F170→171 原速停供。见[原记录](../evidence/combustion/README.md)。
- **病因**　场地供给在下一步确实为零。近场灯却把新功率立即换成半径，未匹配的灯每步又衰减约六成。实测灯强之和由 3.35 跳到 1.67，两帧间隔约 6.6 ms。整片背景先暗掉，空中的发光介质仍在。两处世界 Y 轴匀速平移还会盖过真实横流。另测到首次渲染长帧，须独立归因。
- **重构**　旧光仅在显示层按真实时间衰减。给位置连续的发光区稳定分配有限灯位，亮度与半径一起响应，远处新来源不得拖着旧灯跨空。按已提交气速回溯光学细节，静止时停止平移，遮挡、断代时清历史。先看同机位无光白模，再看参考光与逐步停供，单关火、烟、余烬、投光和热色，复核账单和启停时序。
- **留存**　保留[初版光学原件](../../../archive/vfx_source/combustion_studies/optics/)与同机位原帧。只在对应资产原位替换，旧件不进入导入和挂接，保留人工复审入口。参阅[同机位停供前后](../evidence/shared_world/release.jpg)、[逐步读数](../evidence/shared_world/release.csv)和[首开与活动帧复测](../evidence/shared_world/README.md#cost)。待审美评议。

<a id="os-c1"></a>
## OS-C1 · 旧海女性头部 r01 的年龄感与眼鼻口转折

- **位置**　[旧白模](../../../game/art_lab/old_sea/c1/FemaleHead.glb) 的 Face、Gaze、Lids。[眼眶、鼻翼与唇部控制环](../../../tools/asset_pipeline/old_sea_world/c1/head.py) 第 175–364 行，[面部截面与角部压痕](../../../tools/asset_pipeline/old_sea_world/c1/planes.py) 第 56–76、223–284 行，[灰阶眉睫](../../../tools/asset_pipeline/old_sea_world/c1/gaze.py) 第 10–79 行。见[正面及斜视](../evidence/old_sea/world/c1/structure.jpg)与[仰角](../evidence/old_sea/world/c1/angle.jpg)。
- **病因**　用户认为显老，眼神偏呆，鼻口不自然。平视和斜侧的下睑到颧面有两道明暗转折，外眼角与上睑靠细黑边分界，仰视时鼻翼外壁与鼻孔下缘的厚度变化突兀。口角附近的凹陷和上翘唇缝叠合，侧面下颌至颈部体量较重。这些是待分项验证的形体与光照判断，单幅原画无法给出唯一病因。
- **重构**　按[01–03](old_sea.md#head-study)分开检查眼球与包覆弧、鼻翼回折及唇线，重新立颧颊和下颌。撤眉眼、撤发、换光、看全周，再只改颧颊或下颌。保持中性，不靠表情和皮肤材质修正年龄感。
- **留存**　原控制网格、导出、旧检视场景和评图记录保留。在独立副本比较底网，不覆盖依赖它的 C2，不接管 W1。新造型需用户另行签收。

<a id="os-c1-faces"></a>
## OS-C1-A 至 D · r02 四人试作的造型与复查缺口

**2026-12-19　四张面孔的造型均退回。** 见[同机位正面](../evidence/old_sea/world/workbench/faces/front.jpg)、[无发三向](../evidence/old_sea/world/workbench/faces/clay.jpg)、[仅控制与局部修改](../evidence/old_sea/world/workbench/faces/freedom.jpg)。以下为事后复核。表中是可观察的问题和需要分开验证的成因，不据此判定底网的造型上限。

| 编号与修改位置 | 可见问题与相关操作 | 重做时怎样分辨成因 |
|---|---|---|
| OS-C1-A · [a.json](../../../tools/asset_pipeline/old_sea_world/workbench/recipes/faces/a.json#L32) 第 32–35、43–50 行 | 下庭和颏部同时收束，侧面唇前突与颏部后退的关系仍生硬 | 在独立副本分开颏宽与颏尖前后位置，先查侧面正中剖线，再核斜侧下颌到颈的轮廓 |
| OS-C1-B · [b.json](../../../tools/asset_pipeline/old_sea_world/workbench/recipes/faces/b.json#L37) 第 37–41 行 | 上挑集中在睑裂与眉尾，眼球没移。眼形变化大，视线仍僵 | 单撤睑裂旋转，分查眶位、眼球深度与上下睑包覆。正面量眦角，斜侧看远眼遮挡和虹膜露出 |
| OS-C1-C · [c.json](../../../tools/asset_pipeline/old_sea_world/workbench/recipes/faces/c.json#L32) 第 32、43–50 行 | 下庭缩短，鼻底和唇线外缘上提，圆脸仍有相似的鼻底暗带和上挑口缝 | 拆开脸长、鼻底位置和口角的改变，仰视检查翼缘厚度，侧光检查唇垫与口角如何转入面颊 |
| OS-C1-D · [d.json](../../../tools/asset_pipeline/old_sea_world/workbench/recipes/faces/d.json#L45) 第 32–35、45–50 行 | 口周整体放大，唇线与颏唇沟仍沿用相近的转折，宽度变化没有解决侧面衔接 | 保持口宽单独修唇垫、闭口线和颏唇沟。比较素模和撤层后的正侧、掠光斜侧及整圈转面 |

**共同限制**　[底网配置](../../../tools/asset_pipeline/old_sea_world/workbench/profiles/c1.json#L44)第 44–49 行固定眼球参数，[虹膜构形](../../../tools/asset_pipeline/old_sea_world/c1/r02/eyes.py#L34)第 34–55 行沿用同一定位。[视图](../../../tools/asset_pipeline/old_sea_world/workbench/studio/views.py#L26)第 26–44 行使灯随相机方位变化。四人存档和三向图无法还原当时每个造型决定，也没有逐人设定、换光和退修链条。应按[设定与整头选型](old_sea_character_production.md#design)重新建立依据，缺失的历史不得补写为当时已审。

**留存**　四份原方案、图片、r02、工具与本机工程均原位保留，只作历史或工具验证。禁止用换发色、改表情或增加图层数代替形体重做。后续如获派则另存副本，未获替换和清理授权不得覆盖、移位或删除原件。形体签收只由用户决定。

<a id="os-c2-body"></a>
## OS-C2-B · 女法师衣下结构、待机和两路适配退回

**2026-12-21　用户退回。** 退回衣下比例与体态推算、两路适配的造型和据此作出的选底意见。保留头部各版，以 33b 定尺，保留 B 案 7.8 头身、[05 原意](../evidence/old_sea/world/c2/design/README.md#idle)及修订脚位。以下位置相对 [C2 图档](../evidence/old_sea/world/c2/)，原工程为 [MPFB-Fit.blend](../../../tools/asset_pipeline/old_sea_world/c2/fit/MPFB-Fit.blend) 与 [Studio-Fit.blend](../../../tools/asset_pipeline/old_sea_world/c2/fit/Studio-Fit.blend) 的对应场景。

| 逐项定位 | 失真从哪里开始 | 如何重做和复查 |
|---|---|---|
| 旧 [04b 四肢稿](../evidence/old_sea/world/c2/design/body/plates/04-limbs.png)、[04c 第 84–91 行](../evidence/old_sea/world/c2/design/body/README.md#L84) | 衣褶占据肘膝的转折。四个定量横截面全部在躯干和髋。知道关节高度仍可画出完全不同的粗细、扭转和前后厚度 | 无褶练功服，逐段画正侧、后斜、屈伸及横纵截面。检视肘、前臂、腕和大腿、膝、小腿、踝的宽深与峰位，撤标线仍要读得出硬面和软弧 |
| [旧 05 推算第 205–218 行](../evidence/old_sea/world/c2/design/body/README.md#L205) → [04g 两侧身](../evidence/old_sea/world/c2/fit/review.html#fit/04g/right) 第 25 帧 | 旧点位把左右腿都压弯。髋膝踝三点折角约左 11°、右 26°，纸面和实模一致，侧身却显得半蹲。杖、脚印和关节能接上，无法证明承重自然 | 先看自然站立、两侧换重和去杖剪影。保持右脚略前，左腿承重不顶死，右膝放松。腰胯、胸廓、肩线、空手和目光分别复查，最后放回杖。旧角度与握点不再作目标 |
| 两路 [03c 正面](../evidence/old_sea/world/c2/fit/review.html#fit/03c/front)、[04g 膝部](../evidence/old_sea/world/c2/fit/review.html#fit/04g/knee)，[旧记录 94–105、155–159 行](../evidence/old_sea/world/c2/fit/README.md#L94) | 试绑前已见圆肩、肘膝不清。MPFB 膝至小腿上段的横宽近乎不变，Studio 的前臂和膝侧也缺清楚转折。材质分区与平滑细分无法建立锁骨、肩峰、髌骨、胫骨面和肌腹 | 先取四向体块，再分开雕骨点、肌群与软组织，最后修皮下起伏。未来授权后查关节环线与局部多级雕刻，灰白泥同机位换光、取消材质与头发，静态通过再评屈伸 |
| Studio 原胚 [00 第 35 行](../evidence/old_sea/world/c2/fit/README.md#L35) 与 [旧选底意见](../evidence/old_sea/world/c2/fit/README.md#choice) | [实读旧 00](../evidence/old_sea/world/c2/originals/README.md#studio)的控制网坐标和面序与原包一致，修改器仅有普通细分，遗漏内置三级 Multires。肩腋和膝区的起伏随之丢失。MPFB 仅用一种女性宏形，未覆盖[独立局部调节](../evidence/old_sea/world/c2/originals/README.md#mpfb)。两者不足以评价源资产的能力上限 | [独立核原件](../evidence/old_sea/world/c2/originals/README.md)。同一网格、级别、相机和灯比较普通细分与原雕刻，另查 MPFB 原始女性输入、体型与局部目标。复核来源、可恢复层与局部形体，禁止用同点数或接颈方便决定胜负 |
| [04g 试绑 135–147 行](../evidence/old_sea/world/c2/fit/README.md#L135)、[背后抬臂](../evidence/old_sea/world/c2/fit/review.html#motion/rear/49) | 第 25–49 帧骨盆和脊柱基本静止，左腕和指根相对父骨基本不变，肩胛没有独立滑动。举臂时肩顶被拉平。避免穿插只验证局部间距 | 先画动作关键姿，区分停步、换重和抬手。获派三维后按锁骨、肩胛、上臂旋转、前臂扭转校轴和权重，再补姿态修正。检查伸直、中间角、终点与回落，固定相机检查背斜和支撑脚 |

**隔离留存。** 原设定、两路全部场景、附属文件、错误帧和影像原位保留。旧 03c、04g 仅作反例，不默认继承作角色父版。撤回 MPFB 优先建议。退回范围不含原始开源库、工作台、头模、W1 人物或其他会话资产。先按[修订规程](old_sea_character_production.md#body-prep)送评设计和原件证据。未经用户另行授权，不选底、不重适配、不做 C2.3、不处置原件。

<a id="os-c2-01b-repairs"></a>
### 01b 双路适配中的退修件

以下为执行者自查。按[版本单](../evidence/old_sea/world/c2/anatomy/process.md)中 M、S 各自的父版取用，具体位置为 `.local/old_sea_characters/c2-anatomy/{M,S}/versions/<版>/edit.blend`。全数保留供复查，禁止覆盖原实验、回写头部与工作台，或用衣物遮挡退修处。

| 精确定位 | 病因 | 处理与复看 |
|---|---|---|
| [M A02b 腋窝](../evidence/old_sea/world/c2/anatomy/views/M/A02b/axil.jpg)，高 1260–1275 mm | 原姿上臂大幅转入，胸侧与上臂内侧相撞，外轮廓不能证明内缘成立 | 回到 A02a，根据躯干侧、臂侧的边环分别让位。保留 A02b，A02c 前仰和背仰复核，屈臂后再查 |
| [S A03a 后颈](../evidence/old_sea/world/c2/anatomy/views/S/A03a/bare-nape.jpg) 与 M 同版侧颈，A03b 右肩长发 | 枕下颈环前后深度与两种来源的后背相冲。独立头部的发尾在新肩体积里面 | 原样留存。调整派生颈根纵剖，不碰颌面。在原发加可关形态键，核对 A03c 撤发、压肩与转头 |
| [A04a 拇指](../evidence/old_sea/world/c2/anatomy/views/M/A04a/staff-thumb.jpg)、[自由手](../evidence/old_sea/world/c2/anatomy/views/S/A04a/staff-free.jpg)、[S A04c 后跟](../evidence/old_sea/world/c2/anatomy/views/S/A04c/left-plant.jpg) | 光按纸上中心线，掌厚与指长无处容纳。屈侧权重过窄。只取最低点会把翘跟误计为全脚落地 | 各试姿独立保留。依双臂骨长回解，按实际蒙皮与同一试杆复核，手指和前臂分开调权。A04d 按跟骨、前掌和趾腹分区查双脚，复看换重。原趾缝、指蹼和抬肩接触另记入人体工序 |
| [M B04b2](../evidence/old_sea/world/c2/anatomy/views/M/B04b2/axil.jpg) 后腋高 1271–1274 mm、[S B04b2](../evidence/old_sea/world/c2/anatomy/views/S/B04b2/axil.jpg) 约 1255 mm | 后束和后腋形体沿表面法线堆起，折返面相向挤压，S 只在三级可见几何相交 | 两版均留存。由 B04b1 重新做肩胛和后束，深处同时向后让位，用边环归属分开臂侧和躯干侧，复核 0–3 级和抬臂 |
| [M B05b](../evidence/old_sea/world/c2/anatomy/views/M/B05b/clay-rib.jpg) 和 [S B05b](../evidence/old_sea/world/c2/anatomy/views/S/B05b/rake-ribside.jpg) 前侧肋面 | 弧长方向的宽范围匀曲同时抹掉了下缘转面和上体质量感，弱光里像覆盖一层厚布 | 两版留作过修反例，回到 B05a。局限修整范围，重新分开胸上部、外侧向腋窝的短弧和侧下转面，背光和反向复看 |
| [S B05w2 全举](../evidence/old_sea/world/c2/anatomy/views/S/B05w2/f71-pit.jpg)，第 71 帧 | 权重过宽使近肩的压缩扩散到侧肋。只看松臂不能判断 | 原样留存，从 B05w 读取同一点处的直立与抬肩姿态，沿胸侧实际的深浅起伏校正局部，复查第 41、54、71、126 帧 |
| [M B06p 屈膝](../evidence/old_sea/world/c2/anatomy/views/M/B06p/f257-backload.jpg) 第 254–257 帧，原姿右膝后约高 460–531 mm | 屈侧渐变权重过短，两侧弯进去时相交。S 同姿检查未见同样交面 | 保留同一抬膝幅度和原试姿。B07 分开腘窝与髌前的旋转过渡，复核前后至少三帧及低层、三级形体 |
| M A00b 控制网趾间与 S A00 原件多分辨率（`Realistic Female` 手指、脚趾），[S B01 指部](../evidence/old_sea/world/c2/anatomy/views/S/B01/hand.jpg)和[双足](../evidence/old_sea/world/c2/anatomy/views/S/B01/kfeet.jpg) | 静态母版已在极窄负形中交叠。M 在控制网，S 控制网趾部及各雕刻级手足均检出。S 同级普通细分未检出，不能用它替代雕刻 | 留住原件、普通细分对照与改前版本。按来源面组和分趾方向只给内缘腾空间，确认 0 至 3 级与动作，B07 修脚、B09 修手 |
| [M B08c 右肘外后侧](../evidence/old_sea/world/c2/anatomy/views/M/B08c/f193-elbowback.jpg) 与 [S 翻掌](../evidence/old_sea/world/c2/anatomy/views/S/B08c/f412-extensor.jpg) | 外上髁下的短转折过于集中，折肘后出现局部深窝，斜后光下比预期强 | 留原版。回到 b，给尺侧转面留宽，腕部修正沿用。斜后、伸直、翻转和屈曲逐一比较 |
| M B08c2、S B09w 和 B09a [掌面近裁](../evidence/old_sea/world/c2/anatomy/views/M/B09a/clay-volar.jpg) 与 [初次截取](../evidence/old_sea/world/c2/anatomy/views/S/B09a/clay-life.jpg)。[M B09a 旧抓法](../evidence/old_sea/world/c2/anatomy/views/M/B09a/f193-thumb.jpg) | 腿面在近裁处遮住手，空间选区混入腿。握杆另有掌弓加厚后小指与杆相入 0.85 mm | 原照片不覆盖，遮挡图单列。原坐标按腕部连通片取手单拍 lifesize 和 perp。旧握法不沿用到终版，以 05 约定杆径和位置从实际指腹和掌厚回调两路抓放，握法与雕刻分版 |
| [M B09b](../evidence/old_sea/world/c2/anatomy/views/M/B09b/clay-pfull.jpg)、[S B09b](../evidence/old_sea/world/c2/anatomy/views/S/B09b/clay-perp.jpg) 手指及固定 193 | 近远两节的侧缘同相抬高，与原作指节骨点叠在一起，形成环状鼓包。旧杆按未雕手掌校准 | 留存 b。回到 a，分开关节两侧，在短指骨上连起指腹与指背。握姿须重取掌、指腹、虎口接触，逐级抽查 |
| [M B09r 第 505 帧](../evidence/old_sea/world/c2/anatomy/views/M/B09r/f505-bendpit.jpg) 肘窝，低 A 对应高 1034–1139 mm | 退手时屈肘至约 115°，屈侧皮面受压，前臂权重在转折两端过快收完。三级有 130 对相交三角面 | 保留 r 与动作不变，重分肘窝与外侧的权重梯度。复核前后帧、翻腕、移重和垂手。S 无同处交叠，保留原权重 |
| [S B09r 第 469 帧邻近](../evidence/old_sea/world/c2/anatomy/views/S/B09r/f476-take.jpg) 大鱼际，低 A 坐标约 (−215,91,803) mm | 伸张时拇指根先向外偏、后转动，内侧局部折返。1、2 级不明显，3 级查到指根内侧面重合 | 保留该版。调整开掌时拇指的转动时机，保留 05 对握端点、杆与手臂路径。最高雕刻级检查整段邻帧 |
| [M B09l 左小指后斜](../evidence/old_sea/world/c2/anatomy/views/M/B09l/f193-heelhand.jpg)，低 A 约 (253,54,771) mm | 从弯曲手调到自然垂落，左手小指内缘权重收束太快，最高级求值后在窄缝中折回。右手近似试算不会暴露这一处 | 留住 l，按两侧实际面分别检查。只缓和小指近节内缘的转动过渡，复查松掌、抬臂、握杆与后斜的指缝 |
| [M B10d 髋外](../evidence/old_sea/world/c2/anatomy/views/M/B10d/f193-stance.jpg)和 [S 反斜](../evidence/old_sea/world/c2/anatomy/views/S/B10d/f193-angr.jpg)局部白斑，低 A 高 720–857 mm | 用身体纵轴的外侧距离划腕部区域，误把髋外侧控制点也分给手指一侧。校验前臂特写无法看到此处 | 保留 d。从 c 改用跟随臂部解剖范围的点域区分。复看全身、髋外两侧和腕踝近处，核验分色域内外符号。保留原始面集和雕刻层 |
| [肩胸重塑后前卷穿入](../evidence/old_sea/world/c2/anatomy/views/M/B09l/hair-f71-breastplate.jpg)，两路第 0、71、193 帧，约高 1275–1340 mm | A03c 的发尾落点依照原胸背，B05 增补上胸和 B10 肩峰后，前卷内层落入表面。低 A 和抬臂都可能出现 | 保留至 B10d2 的原附件和原头。仅对派生件前卷下段加可撤相对形态键，逐级查抬肩、转头和移重，按发片与身体的实际交叉复核 |
| [起脚前的第 232 帧](../evidence/old_sea/world/c2/anatomy/views/S/B10e/f232-floor2.jpg)，由 [B06p](../evidence/old_sea/world/c2/anatomy/views/M/B06p/f232-tender.jpg) 延续到 B10 | 右足绕踝整体前倾，足趾与足背同角，足跟刚起来时足趾在地面下。三级 M −6.38、S −6.91 mm。无杖抬膝前后，全身体积中心的投影也短暂离开支撑足取样区 | 原版留作脚趾入地和换重不足的反例。先分开跖趾骨与足背的俯仰，以前掌为轴重算踝、膝轨迹。再单独提前移到左侧、推迟回正，逐帧看足底、髋和手的关系。不以均匀密度的体积中心宣称测得足底压力 |
| [M B11k](../evidence/old_sea/world/c2/anatomy/views/M/B11k/clay-f581-fromout.jpg) · 右前外、581 | 追求髌骨下端清晰时，外侧减量与膝帽增量叠在同一小片，照到白泥时成了单独的圆坑。 | 由 u 重做。保留股内侧肌和腘窝腱面，外侧凹量减弱，髌前短高点分散，查承重、深屈和回落。 |
| [S B11k](../evidence/old_sea/world/c2/anatomy/views/S/B11k/f581-kneelow.jpg) · 581 内下 | 曲面已有原生的膝下垫，再雕一道深浅很近的边，内侧斜仰出现包围膝帽的暗圈。 | 从 u 派生。后外侧沟只回填偏长的上段，留原有下沿，膝前短弧减量，复看低机位和屈曲时的腘窝。 |

<a id="os-tool-crease"></a>
### OS 工具 · 斜褶折尖与短锯齿

1. **位置**　[原侧光](../evidence/old_sea/world/workbench/production/cloth/crease-rough.png)左侧短暗纹及右前斜褶分叉，第 1 帧。[六道笔触](../evidence/old_sea/world/workbench/production/cloth/crease-rough.json)第 3–8 行。初版 `workbench/studio/tailoring.py` 第 20–86 行的 `stroke` 与 `crease`。
2. **原因**　14 mm 采样间距上叠 48–55 mm 半宽的尖脊，两段折线的投影在转角处换边，峰谷落在相邻三角形上。后笔又沿已变过的法向压一次，换侧光就显出锯齿和硬结。
3. **修法**　用有公共切向的曲线控制褶脊，沿纸样调收束和宽度。只对该笔位移作邻域滤波，固定区、原落布和先前雕刻不抹平。用另一组间距、笔宽、方向重做，侧光和正光复看并逐层撤回。
4. **保留**　[原工程](../../../.local/old_sea_workbench/studies/production/layers/versions/fold/edit.blend)及落布、原片、参数留作反例。新作另存，不作角色衣装。

**加密反例**　[9 mm 试片](../../../.local/old_sea_workbench/studies/production/fair-detail/hem-rake-000-A.png)第 1 帧及[收褶后](../../../.local/old_sea_workbench/studies/production/fair-detail/hem-rake-001-B.png)。折尖改善，但自由边从落布时即开始缩卷。`studio/pattern.py:442–454` 的质量按顶点施加，旧自碰撞距离相对新边长增大。保留 `layers/fine` 和 `fair` 及旧值。按新间距调整质量、自碰撞距离、求解精度，从同一纸样重新计算，检查未焊缝宽、侧光和交面。

<a id="os-tool-phase"></a>
### OS 工具 · 同相机错帧的原片

1. **位置**　[原 A](../evidence/old_sea/world/workbench/production/angle/three-reference-000-A.png)第 6 帧和[原 B](../evidence/old_sea/world/workbench/production/angle/three-reference-001-B.png)第 16 帧。[原测量](../../../.local/old_sea_workbench/studies/production/shoulder/measure.json)第 1503、1654 行。首次分层版 `studio/inspection.py:104–139`、`studio/form_inspect.py:159–183`。
2. **原因**　暂读父版复查时复制了灯和相机，逐帧网格也有相同采样表。但落盘的原片用各自保存帧，手臂与杆的姿势差异会被误读成局部修形效果。
3. **修法**　复查先比对姿势来源、时间基、单位和编辑帧。不同帧默认拒绝。显式给 `--frame` 才在两个工作副本共同取该帧，记录两边的原帧及实际拍摄帧。机位沿用共同约束，实际画面还要检查杆、掌和脚的位置。
4. **保留**　`production/shoulder` 留作反例，不用作修形结论或签收。修正另开目录，两版输入保持原状。

<a id="os-tool-socks"></a>
### OS 工具 · MHCLO 原贴合在脚踝露底

1. **位置**　[原样实拍](../evidence/old_sea/world/workbench/production/cloth/sole-raw.png)，[换体型并排](../../../.local/old_sea_workbench/studies/production/sock-pair/desk.html)。`tools/asset_pipeline/old_sea_world/workbench/library/makeclothes/better_socks_low.mhclo:23–514`，初版 `studio/makeclothes.py:109–127,162–195`。`socks/versions/raw` 和 `long` 第 1 帧，外踝、后跟，长足再见足背。
2. **原因**　低网由辅助点插值和三轴偏移得出，不能保证面内所有位置都在脚外。官方样本另列 `delete_verts` 遮脚。保留完整脚面后局部相交。保持原足站位时另加的鞋底会低于脚底基准。
3. **修法**　保留原算法为零位，单独提供可撤的布面留隙量，沿面法向修正，换比例重新绑定后查脚与袜、袜底与地面。真正的鞋底厚度应进入后续脚底约束设计，不在检视过程中挪地面。
4. **保留**　未改上游文件和原有姿势，原始贴合、拉长、关闭层三版均保留。禁止删脚、剪裁画面或把试件用作人物资产。

<a id="os-tool-wardrobe"></a>
### OS 工具 · 旧下摆和新下摆在同一装配

1. **位置**　[cloth/fit 原工程](../../../.local/old_sea_workbench/studies/production/cloth/versions/fit/edit.blend)，[原片组](../evidence/old_sea/world/workbench/production/cloth/overlap-study.json)第 88、1011、1363 行，[交面](../evidence/old_sea/world/workbench/production/cloth/overlap.json)第 135、172 行起。第 1–31 帧，`Piece.skirt` 与 `fabric.下摆`、`fabric.前覆`。另见第 6 帧右腋下身体自交。
2. **原因**　原 `studio/pattern.py:332–336` 已装配三件演示衣片。视口隐藏后，网格和蒙皮仍然属于当前试件。第二套布面以身体、杆和指定支撑层求解。把它与第一套衣装一同带入试件，但没有选择旧裙作为支撑层，两层占据了同一空间。腋下自交在空载的旧动作中也存在。
3. **修法**　在装配副本显式撤下旧件并保留可恢复对象，复查页列出撤件。另测原件重装、隐藏时交面不消失、覆片阻止改下层。原试姿的腋下保留为关节权重、局部举臂与跨帧校正的独立反例，不靠衣片遮挡。
4. **保留**　上列旧档和[逐帧页](../../../.local/old_sea_workbench/studies/production/cloth-check/desk.html)隔离作反例，干净装配另存。禁止以隐藏代替撤件，不删除演示原件。

<a id="os-tool-neck"></a>
### OS 工具 · 异网接环的第一次试接

1. **位置**　[试件 mix 原输入与层记录](../evidence/old_sea/world/workbench/production/neck/initial.json)，[原工程](../../../.local/old_sea_workbench/studies/production/port-study/versions/mix/edit.blend)，[正斜分色](../evidence/old_sea/world/workbench/production/neck/initial.png)与[侧面白泥](../evidence/old_sea/world/workbench/production/neck/graft_side.png)。Blender 4.5.3，第 1 帧。首轮 `workbench/studio/graft.py` 的 `layout` 第 234–258 行、`attributes` 第 358–400 行和 `join` 第 475–548 行。上游 Studio 写实整身与 hm08 公共头，两者均为工具试件。
2. **原因**　按面分配检视色在不等长、起伏的颈环上形成锯齿。撤色后颈前仍有短凸起，侧后根有折点。两环平均位置对上了，但前后高差与邻环切向不同。只接一排桥面，轴向距离过大，接合带两端曲率不连续。
3. **修法**　在原面对应之外为桥面加入过渡环，按两侧局部间距与表面切向调整有限带内的点，保留带外原点与骨权。分色在控制点上插值。用同机位白泥侧、后斜、颈部和分色图检验并保留显式的旧接法。检查闭合、桥面翻折、位移对应及遮罩外的坐标。
4. **保留**　`port-study/versions/mix` 及原图隔离作反例。后续从未接合母本做新分支。此项不改变任何人物选择。

<a id="os-c23-droop"></a>
### OS C2.3 · R07b 空手指蹼和拇指根折叠

1. **位置**　[空手动作输入第 3–6 行](../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/edits/R07b.json#L3)。[实面记录 581](../evidence/old_sea/world/c2/studio-finish/records/contact/R07b.json#L3445) 右手三级三角 323531 / 323532 / 323539 与 134383 / 329798 / 134384 在 (−216, 12, 765) mm 相交。[781](../evidence/old_sea/world/c2/studio-finish/records/contact/R07b.json#L16806) 左拇指近端 479256 / 41785 / 41784 与 479173 / 479174 / 479181 相交。90 个取样中 88 个有问题，环指和小指间也有。
2. **原因**　[手背照片](../evidence/old_sea/world/c2/studio-finish/views/R07b/781-droop-ref.jpg)看上去指列较松。近节同时屈曲、并指，M0 3320 / 3321 的掌面权重都约 0.40，中指和环指的分配从 0.10 / 0.50 互换成 0.50 / 0.10，短跨距内压住 M3 指蹼。2699、6147 邻域还受掌弓驱动。拇指向后合时 6356、6425 大部分跟随拇指第二节，邻点 6424 一半跟掌面，内侧折回。手与腿之间仍有空隙。
3. **修法**　从 R07 原动作另存。保留掌弓与指根的展开宽度，先在中节和末节各自弯曲，看远端自然收束的程度，再视净空决定近节可用量。拇指原掌根少转，向食指的差额留给第二、三节。分别查 581、623、710、781、835、913，再查全片和反侧。若掌部蒙皮仍有局部问题，另立权重修订，同时复查抓放。
4. **隔离**　[原稿](../../../.local/old_sea_characters/c23-studio/versions/R07b/edit.blend)、图和交面取样留在同一演进树，退修。不从本稿派生或移植指根曲线，保留 R07、33b 和既有握杆。

<a id="os-c23-elbow"></a>
### OS C2.3 · R05 肘窝过宽，屈侧上缘出现尖角

1. **位置**　[权重输入第 3 行](../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/edits/R05.json#L3)，[拍摄参数第 2–144 行](../evidence/old_sea/world/c2/studio-finish/records/photos/R05.json#L2)。[普通持杆](../evidence/old_sea/world/c2/studio-finish/views/R05/781-cubelbow-slate.jpg)、[抬高握位](../evidence/old_sea/world/c2/studio-finish/views/R05/981-cubelbow-slate.jpg) 与[松开](../evidence/old_sea/world/c2/studio-finish/views/R05/505-cubelbow-ref.jpg)，尤其右肘前缘。
2. **原因**　两侧内肘的权重半宽直接过渡到约 83 mm，最大差约 0.097。屈肘时肱骨与前臂扭转共同拉开臂腹，接近新权重段上端的轮廓突然转向。局部面压缩和交面读数改善或不变，肌腹到肌腱的斜面却受损。
3. **修法**　从 R04b 派生，保留肘尖与扭转分配，减弱过渡量并拉长影响区末端的渐变。分开验证权重与局部角度修形，比较 581、781、981、505、转掌和抬手的侧、下、后方。复查握点、初末帧与临时反手试姿。
4. **留存**　[R05 源件](../../../.local/old_sea_characters/c23-studio/versions/R05/edit.blend)和全部成对照片留在同一谱系，退回不用，不作为新人物父版。

<a id="os-c23-reverse-grip"></a>
### OS C2.3 · 强制反手试姿下左拇指根部折叠

1. **位置**　[R04b 源件](../../../.local/old_sea_characters/c23-studio/versions/R04b/edit.blend) 的临时对侧试姿，[781 反手记录第 42–113 行](../evidence/old_sea/world/c2/studio-finish/records/intervention/R04b-elbow.json#L42)。三级三角 499058 / 499059 / 499066 与 61837 / 81592 / 6467 等共四对，位置约 (240, 163, 1162) mm。原时间轴 781 为右手握，左臂垂下。这里复查肘部时将整个姿势按各自静止骨空间翻到左边，不在原动画里。
2. **原因**　低网点 6467 在左拇指第一和第二节分摊约 0.57 与 0.42。相邻 6835 接近掌面一侧，掌骨组约 0.67。旋向换侧后，短距离内不同旋转的梯度将靠虎口的小片翻折。试杆未参加该次试姿，不是杆穿入。原有 05 的右手净距也不能证明反手可用。
3. **修法**　保留反手完整姿态，核对两边拇指组的分布和大鱼际的折角。在左手单独弱化这条短边的权重跳变，另存原左右握放和对侧虎口近看。要同时看左手自然垂下与拾握中间角，以及反手高握。若真实形态退步，回到保留版，反手单列为未支持的试姿。
4. **留存**　保留 R04b 及其对侧交面索引，不将临时对侧动作写进时间轴，不用隐藏左手或改手势来通过原检查。握点受力与正式持杖控制另行派工。

**R06 复看。** 对侧也有相近的权重跳变，原动作右拇指尚未交面。工作台在两侧各两处相邻点按表面距离取 19 mm，以 0.61 强度调整两次，共 50 点。[调整前](../evidence/old_sea/world/c2/studio-finish/records/intervention/R05c-thumb.json)与[调整后](../evidence/old_sea/world/c2/studio-finish/records/intervention/R06-thumb.json)同样 20 个对侧试姿，后者在所查身体表面未见交面。[原时间轴握放和持杆抽查](../evidence/old_sea/world/c2/studio-finish/records/contact/R06.json)另记。保留原失败姿势。

<a id="os-c23-floor"></a>
### OS C2.3 · R03b 透过接影面仰看膝部

1. **位置**　[第 257 帧两张底片参数](../evidence/old_sea/world/c2/studio-finish/records/photos/R03b.json#L621)，第 621–666 行。[侧下](../evidence/old_sea/world/c2/studio-finish/views/R03b/257-crossknee-ref.jpg) 被截去下半，[前下](../evidence/old_sea/world/c2/studio-finish/views/R03b/257-tendon-ref.jpg) 只剩灰底。[内斜后](../evidence/old_sea/world/c2/studio-finish/records/photos/R03b.json#L358) 另有支撑腿正常遮挡。
2. **原因**　延用归档的仰角与 7 m 正交摄影距离，光轴部分或全部从地面下穿过。重新启用接影平面后，其背面先于人物击中相机射线。内侧视角则是另一条腿处于近景。
3. **修法**　在拍摄副本保留地面反弹光与投影，只在这对仰角中关闭地面的相机射线可见性。按原投影另存同机位补拍，两版都注明地面显示。内侧补另一方向交叉看，不撤支撑腿，不动姿态或膝部造型。全身地面保留。
4. **留存**　原两张留在 R03b 失败机位目录索引，内侧实拍一并保留，不据失去观察内容的照片判断人体。补片另名，不替换原片或更改源工程。

<a id="os-c2-calibration"></a>
## OS-C2 · 校准体被误用为人物画面

**2026-12-21　用户退回人体表现。** [原正面](../evidence/old_sea/world/workbench/body/front-a.jpg) · [右腕](../evidence/old_sea/world/workbench/body/palm-a.jpg) · [侧面](../evidence/old_sea/world/workbench/body/side-a.jpg)。退回范围是把该试件用于判断人物质量，不据此评价上游整个人体库。

- **胸腋**　[体型通道 19–39](../../../tools/asset_pipeline/old_sea_world/workbench/body_sources.py#L19)与[皮肤分色 112–154](../../../tools/asset_pipeline/old_sea_world/workbench/studio/body.py#L112)。原胚缺女性体型和局部造型，练习衣只在网格上赋色，胸前只剩孤立凸点。另按胸廓、肋弓、软组织与腋前缘分层，比较正侧、斜侧、水平切面和抬臂。
- **站姿与空闲手**　[校准姿势 139–185](../../../tools/asset_pipeline/old_sea_world/workbench/studio/body_motion.py#L139)静态只摆持杆臂，原胚两踝中心距约 439 mm，肩关节中心距约 335 mm。未处理骨盆或左臂。把建模中性、自然站立与 05 分开，撤去杖和衣摆复核腿与足底，空闲手需见掌弓和松指。
- **握持**　[指节角度表 155–179](../../../tools/asset_pipeline/old_sea_world/workbench/studio/body_motion.py#L155)按杆径插值，未形成手掌与杆的自然接触。按同一截面复核虎口、对掌、指腹和留隙，补反面和抬腕，再用临时绑定复验。没有穿插不能证明握住了。
- **保留**　原图、本机试件与工作台原位只读。不得以其为女法师父版或靠重着色继续送评。按[人物生产规程](old_sea_character_production.md#body-prep)另做角色准备。任何替换或清理须另行授权。

<a id="os-c2-fit"></a>
## OS-C2 · 旧女法师试衣、握持和迈步的适用边界

2026-12-21 只读复看。[旧件清单及源件定位](../evidence/old_sea/world/c2/inventory/README.md) · [同机位白泥与分色](../evidence/old_sea/world/c2/inventory/review.html) · [动作帧](../evidence/old_sea/world/c2/inventory/review.html#walk)。下列旧件不适合直接升为新角色。位置均相对 [tools/asset_pipeline/old_sea_world/c2/](../../../tools/asset_pipeline/old_sea_world/c2/)。

| 旧件与位置 | 病因和实际后果 | 可复查的重构路径 |
|---|---|---|
| 身体与颈口 · [figure.py 24–55](../../../tools/asset_pipeline/old_sea_world/c2/figure.py#L24)、[portrait.py 52–71、146–152](../../../tools/asset_pipeline/old_sea_world/c2/portrait.py#L52) | 试衣躯干、四段手臂、袜筒各自成形，旧颈口单独拉进衣领。缺少可整体弯曲的肩腋和腿根。旧延长规则也不对应 33b 的截口 | 独立全身网比较，在副本核对源点后重做颈肩过渡。先撤发与斜披，查侧颈、抬臂和扭腰，再恢复袖与发尾，换光复查 |
| 固定手与旧姿势骨架 · [hands.py 98–114](../../../tools/asset_pipeline/old_sea_world/c2/hands.py#L98)、[binding.py 16–37、93–94、126–140](../../../tools/asset_pipeline/old_sea_world/c2/binding.py#L16) | 每只手只随整只手骨，拿掉杖仍握拳。缺上胸和趾骨映射。旧片用关节位置轨补姿势，不能原样跨人物 | 先试指节完整、掌弓可弯的手和上胸、趾部可映射的骨架。换握高看指腹和腕角。撤杖松手、再握，导入后用同一杆检查闭合和接地 |
| 披挂、袖、外裙 · [mantle.py 74–85、118–127](../../../tools/asset_pipeline/old_sea_world/c2/mantle.py#L74)、[skirts.py 14–40](../../../tools/asset_pipeline/old_sea_world/c2/skirts.py#L14)、[sleeves.py 74–96](../../../tools/asset_pipeline/old_sea_world/c2/sleeves.py#L74)、[movement.py 137–177](../../../tools/asset_pipeline/old_sea_world/c2/movement.py#L137) | 褶皱由各层函数分别构造。手杖、袖口和后披各有轨迹，缺少共同的空隙约束。分色下见内裙斑块，迈步的 34 个相位中有 21 帧木杆与布相交 | 先拟肩扣和腰束，留右前臂与杖扫过的空间。用低密度裁片试穿，复查旧第 1、12、18、26 帧对应姿势，再换手高和步幅看完整周期。撤掉金边与材质仍须读出层次 |

**三项共同留存条件。** 原 Blender、GLB、构造脚本、检视场景和动作原位保留。仅将问题姿势作为复查输入。独立杖未判废。新件须在另存副本通过[全身规程](old_sea_character_production.md#body)的相应复查，经用户审美确认及另行处置授权后才考虑替换或清理。W1 与共享人物不在本项范围。

<a id="r101"></a>
## R101 · 局部旋转追踪被次涡拖走，持有时激发区像团雾

- **位置**　[首轮工坊白模与实色](../evidence/phenomenon/pilot.jpg)。初版 `game/world_law/capabilities/quadrature/phenomenon.hpp:38–96`、`phenomenon_share.gd:170–217`。上排离开燃料后的激发，下排旋转搬运期间的落雪。
- **病因**　只比较相邻两格轴向，大片区域能逐渐转过半圈。一个很小的侧支足以让主涡的引用失效。取用半径又直接决定放出宽度，弱功率摊在过宽的空气中，升流不明显。细雪尚在高处下落，低处看不出风。清洁空气少烟炱时偏蓝本身合理。
- **重构**　围绕局部强证据分区，比较轴向和双向占比，实质性歧义仍结束吸取。分开取用范围与放出宽度，两者都要再准入。保留真实离焰传热与空气运动，检视低处干雪与气流相遇。用相同库存和撤项对照，禁用法术着色和轨迹补画。
- **留存**　先留首轮图，再调这次新增的测量与支撑，不覆盖既有火、烟和雪的独立资产。蓝色与暖色需依照实际气体成分检查。

<a id="r102"></a>
## R102 · 热表面越过薄隔板向另一侧空气释放燃气

- **位置**　[取用前第 75 步，白模与实色](../evidence/phenomenon/early-transfer.jpg)。初版 `game/world_law/capabilities/quadrature/combustion.hpp:89–104` 的暴露面选格，`air.hpp:116–134` 的格心阻挡。铸器床面高 0.144 m，三件木料最低点均在其上。第 80 步最低两层空气仍有约 55 kW 局部发光功率，当时没有外部激发。
- **病因**　面外试探点遇到实格会再沿法向走一步。此前只检查终点是否空闲，可能越过另一件实体，或让真正取到的格心落到薄壁外侧。燃料、对流和取用证据同时受影响。
- **重构**　复用空气对任意凸体的线段裁剪。暴露面到空气格心的线段不能穿过其它实体，在接近自身的面外起步，保留同一物质的互遮。比较隔板上下和撤板。不能用镜头、渲染深度、取用条件或火盆节点修补。
- **留存**　保留原帧和病因，修改共享的气固接触。相邻近场仍有离散精度，不能据此承诺任意薄壳都能封住空气。

<a id="r103"></a>
## R103 · 开启气域检视面板时遮住来源

- **位置**　[双来源第 48 步](../evidence/phenomenon/obscured.jpg)。旧版 `game/art_lab/atomic_studio/hydric/phase_front_studio.gd:485–493` 与 `phase_controls.gd:489–509,529–533`。
- **病因**　右侧调节板与左侧气域读数同时展开，检视构图仍只给右侧留空间。左侧取用点在面板边缘。关面板的白模和参考光看不出遮挡。
- **重构**　从两块面板的布局计算可用中心与视高，剖面与鼠标映射共用检视尺度。只在检视界面启用，净画面维持原构图。对照两个来源、两路申请和无燃烧的旋转，检查改动前后真实输入与回执。
- **留存**　保留原帧。禁止移动取用位置、模型、接触面和施力参照来避开面板。

<a id="r104"></a>
## R104 · 取热和另处激发不能充当被取走的明焰

- **位置**　[原现象工坊的输出对照](../evidence/phenomenon/outputs.jpg)。改造前的 `game/world_law/capabilities/phenomenon_share.gd:267–291`、`quadrature/combustion.hpp:210–216,354–379`、`game/art_kit/B_media/thermal/luminous_transport.glsl:75–114`。
- **病因**　原回路从热空气取走能量，另处激发。可见余焰由光学历史跟随空气，世界中没有在两地之间迁移、能再次受力的火。用同一段明暗演出代替取火，会让原火、后来生出的火和已取走部分失去区分。旋风掠过后吹散弱火本身不构成缺陷。
- **重构**　以暴露面、局部燃气或获准的主动供给写入有限的活火。沿实际位置放热，已有运动按覆盖接受同一个运动内核。一次取用只认干预开始时在场的份额。主体、残光和烟分开读取，换输入查看空场、补生、反向运动和停止。
- **留存**　原工坊、图板和取热能力保留为取热、激发的证据。原案例不自动获得创生和控火权限。对照新旧路径，禁止把旧储备读成火或靠粒子补齐轨迹。

<a id="r105"></a>
## R105 · 首轮活火的通天直柱、串珠和脱色

- **位置**　[319、321、322 初版实机](../evidence/live_flame/first-pass.jpg)。初版 `game/world_law/capabilities/quadrature/live_flame.hpp:106–145`、`game/art_kit/B_media/thermal/luminous_transport.glsl:82–116`、`luminous.gdshader:29–43,89–121`。
- **病因**　热空气已经上升，叠加的托升过强，较密的尾部消耗过慢。低速根部合并后积成同速大份额，移至高速区就暴露间距。高频噪声与薄光层把边缘划出毛刺。焰色只看所在格烟量，刚脱离木料就变蓝。
- **重构**　下调叠加升速，区分聚集和散开的耗散，避免压并先后出生的高速段。让同一体积的主形、薄亮折面与细节沿运动延展，保留暗隙、底部火根和散开的尖梢。脱离后主色连续，烟只影响受光与局部色调。保持同一机位，查有无假光补轨迹和火团硬壳。
- **留存**　保留初版图板，继续以真实世界份额检查取用与停供。禁止为容器、火焰颜色、断口方向或最终落点添分支。

<a id="r106"></a>
## R106 · 自然火飘片，受控火塌成亮点与薄片

- **位置**　[原速初交](../evidence/live_flame/sequence.mp4)开头、7.23–7.58 秒和 22.25 秒，[原造型](../evidence/live_flame/shape.jpg)。改前 `game/world_law/capabilities/quadrature/live_flame.hpp:49–77,90–138`、`game/data/magic_v0_5/flow/assemblies.json:665–685`、`game/art_kit/B_media/thermal/luminous_transport.glsl:31–51,80–114`、`luminous.gdshader:81–122`。
- **病因**　原位火上部仍有连续放热，强偏移和噪声阈值却能把腰部切断。取用时每份火同时追逐小半径目标，原本不同的运动很快被抹平。强牵引曾令移动部分约 97% 的放热挤在一两格。多股火在一个薄面相交时，格内单一重心和片状明暗进一步放大了纸片感。原白模与实色共用切口，不能单独证明运动成立。
- **重构**　按[火流 R1–R4](combustion.md#flame-motion)分开收束与搬运，世界在已有气域上保留局部相对运动。沿实际速度输运细节，控制边缘对主形的影响。继续用三维体积和深度截断，白模、实色各自验证，另看未经光学的分布。改输入、侧视、停供与松手，查运动和预算。
- **留存**　保留原图录与本机原速片，另见[第 319、322、329 组同机位前后对照](../evidence/flame_motion/previous.jpg)。原始取用、供给权限及既有强收拢输入继续作对照。禁止按组号修火根、补轨迹、强制加厚薄片或拿装饰焰舌代替能被再次取用的火。

<a id="r107"></a>
## R107 · 火流在强供给下散成亮珠，薄障碍有渗漏

- **位置**　R2 复核时的 `game/world_law/capabilities/quadrature/live_flame.hpp:79–89,138–150`、`air.hpp:560–604`，`game/art_kit/B_media/thermal/luminous_transport.glsl:61–91`。第 335 组右盆第 96 步和第 341 组板前长期受推的局部。两项可分别在无障碍强供给和无创生的薄墙前复现。
- **病因**　同位置反复供给的近邻并合没有考虑一份采样已代表多大的火量。第 335 组第 29 步右侧单点一度聚集约 13.9 kJ，离开后靠自身撑起亮珠。薄板处，沿整段长度取比例的退距会在低速时舍入到封闭面的另一侧。旧光学核也没有接收封面信息。两者在原始分布中可分开判断。
- **重构**　先限制过重采样的并合，必要时在同一开放格内拆分供给积分，保持位置一阶矩、速度、总余量和资格。先核对原始分布再调发光。沿气域共用格面逐面截断，用入射侧空间退距处理贴壁滑移。光学从同一开放面裁剪。对照双炉强弱、线源、换板宽、撤板、横移和全高墙。
- **留存**　[原始对照与复测](../evidence/flame_motion/README.md#limits)保留打回帧。继续使用同一套初态，不改木料、板厚、作用路径或机位掩盖问题。未通过的亮珠与穿墙不得当作分叉或绕流样本。

<a id="r108"></a>
## R108 · 五米线源在大尺度下排成平行细束

- **位置**　[S1 同步原始运动与白模](../evidence/flame_motion/scale/baseline.jpg)第 28、84、128 步。改前 `game/world_law/capabilities/quadrature/live_flame.hpp:53–72,100–153`、`flame_flow.hpp:65–116`、`combustion.hpp:183–217`，光学观察 `game/art_kit/B_media/thermal/luminous_transport.glsl:59–103`。
- **病因**　源的积分点冒出同向细束，纵向火苗在同一位置反复出现。局部只看一格邻居，转动只纠正当前切向速度，缺转弯所需的侧向干预。不同流向被同一目标逐份抹平。散失直接随绝对相对风速的平方增加，前段还未转回就很薄。亮边在动不能证明主流已经卷起。
- **重构**　保留单纯切向转动可脱手的性质。局部共享引导趋势、按真实速度差看卷动与拉薄，直接观察停供后的余势。再用有界路径切向与独立法向边界检验弯道、越界与碰撞。先查运动，再查体积。普通木火、急转和侧视共同对照。
- **留存**　保留[原始供给](../evidence/flame_motion/scale/wave-inputs.json)、[原手势](../evidence/flame_motion/scale/wave-desk.json)、[原编排](../evidence/flame_motion/scale/wave-rules.json)及[无读回帧时](../evidence/flame_motion/scale/baseline.csv)，更换输入后不得把差异全归到内核。

<a id="r109"></a>
## R109 · 同一空气格内的薄壁漏挡

- **位置**　S3 初检时 `game/world_law/capabilities/quadrature/air.hpp:172–214,611–655` 的格面检测，`live_flame.hpp:125–145,156–216` 的分散、滑移、汇合和 `combustion.hpp:82–116,183–216` 的通路查询。见[同机位原帧](../evidence/flame_motion/scale/before_wall.jpg)，列为原柱、十分之一厚度、加密原柱。
- **病因**　格面截断能挡住跨格流动，格面和真实柱面之间仍有空隙。第 352 组以 17.8 cm 格距检查，活火中心最深进入柱体 5 cm。把柱子沿 X 缩至 5.8 cm，最多有 11.31% 的在场余量落入实体内部。单靠图片上被柱子挡住的颜色无法判定。
- **重构**　将现有近邻障碍查询交给露面、源口与运动共用。在格面限定的路程内，另取线段与实际凸面的首次相交和法向。分散、汇合不穿过实体。沿接触面滑移后再查第二段。若实体移入占据旧位置，旧量按损失记账。
- **留存**　不移动原柱、不增厚薄壁。复查原格距、加密、薄壁、撤柱和普通火。以进入实体的份额和撤柱后空处恢复为依据，另看成像。保留旧帧与复测差异。

<a id="r110"></a>
## R110 · 宽幅火势呈两片斑驳厚带

- **位置**　2026-12-20 S4 第 360 组约第 111 步。`game/data/magic_v0_5/flow/assemblies.json:970–972`、`game/art_lab/atomic_studio/hydric/phase_desks.json:6211–6219`、`game/world_law/capabilities/quadrature/flame_flow.hpp:80–109` 与 `combustion.hpp:563–581`、`game/art_kit/B_media/thermal/luminous_transport.glsl:57–113`、`luminous.gdshader:104–141`。
- **病因**　两段供给本已横跨近十米，难以看清小范围供给如何展开。26.2 cm 格距下两次速度差取样都退到一格，局部交错的发光位置和速度又按格平均。扰动同一团块同时控制发光和消光，厚实橙带里亮点重复，中性视图也继承这层造型。人物与地面受光不足以说清火势的体量。
- **重构**　按 [F-A、F-B](combustion.md#flame-study) 先查动态标杆与粗采样损失，分开发光结构、消光、环境响应。将同一批活火读数分别按原始份额与按格汇总送到离线渲染，检查交错、撤供与方向变化。后续在同一世界和光学管线上复验。
- **留存**　保留 S1–S4 代码、配置和原帧供对照，禁止拿离线影片、单帧升质或镜头朝向补丁代替实机通过。后续替换须另行授权。

<a id="r111"></a>
## R111 · 离线火焰的轮廓与重建失真

- **位置**　F-A／F-B 工作缓存位于本机 `.local/pyro_studies/`。初版炉火 `hearth/inlets.blend`、`breaker` 的斜口、`wave4`、`wave6` 和 `vigil6` 的近地激励、`vigil5` 的分段起笔见各自的 `sim.json` 和源场景。试验性材料扰动见 `breaker/texture-study.mp4`。激励的替代源见 `tools/asset_pipeline/fire_studies/bake.py:89–162,163–246,268–377`，底界见同文件第 386、403、420 行。重建核打包初试见 `rejected/binding/{hearth5,jet5}`，外边界漏光见 `rejected/rim` 的 `wave7` 第 141 帧。主机端边界和纹理次序见同目录 `pyramid.py:12–37,134–153`，对应 `recover.metal:61–85,106–141,143` 起的预测、单次展开与校正。
- **病因**　发火截面过满会盖住火根。横浪的斜口离地，改为贴地后开放的底界又允许原始火向地板下卷，布景挡住它也不能解决问题。回引的高分辨率草稿与喷涌初稿 `jet5` 在第 149 帧也出现了同一问题。发射带上几束火的固定起始延误会让手边重复点火。额外平流噪声只能打碎边线。将粗格中的方向信息合并存放时，初版主机与着色器对预测场的槽位约定不一致，导致大片失光，直接放大的对照列不受影响。另一次对照中，粗格插值把极少量火摊到了原本为空的封闭边界层。
- **重构**　分开炭缝、让贴地供火在模拟阶段就遇到封闭底界、从同一手势逐步拉开各束，查看无布景体积。取消噪声材料分支。重建时按均值残差、一次项、两组二次项、预测、输出的顺序绑定，先对已知片段比对布局变更前后的结果，再从第一帧重新解码全片。把模拟域固定的六面边界随格距记录，直接、单次与连续重建均排除封闭边界层。
- **留存**　离线草稿以各自的 `inlets.blend`、`sim.json`、`variations.jpg`、`archive.json` 和代表帧留档。初交样片与噪声试验只存本机，不进入游戏或正式研究片。清理仅限本轮可再生成的临时缓存。以正侧两向原速、根部、转向和断供复核，保持 F-A 的激励与 F-B 的解码隔离。

<a id="r112"></a>
## R112 · 局部火流在折返前收成硬管

- **位置**　F-C 首轮留在本机 `.local/pyro_studies/realtime/initial/`。见 `g.json`、`i.json`、`wave.json`、`jet.json` 及同名运动和释放记录。原 `game/world_law/capabilities/quadrature/flame_flow.hpp:62–135`、`live_flame.hpp:151–220`、`combustion.hpp:489–494,555–585` 与 `game/art_kit/B_media/thermal/luminous_transport.glsl:55–118`、`luminous.gdshader:74–141` 均留原件。
- **病因**　缩小供给后能看清同向输入的直束、喷口长时间不变的分缕与过快丢失的边缘。粗格的两次邻域估计重合。外层的拉伸、迎风和低密度同时使余量快速衰减，向前输运的细焰在回卷前就已散失。把两处微弱的末端算入宽度会高估体量。合并前的实际释放还有位置与速度，提交后每格仅一个发光位置与漂移，无法区分重叠与交错。
- **重构**　先在相同预算、不同供给和方向下查原始运动。分开邻域尺度、检查内部剪切和稀薄处消散，保留撤力与断供对照。沿现有只读体积通路接入实际释放，分开随流形变、发光与吸收。继续使用三维体积的背面入口与场景深度裁剪。正侧面、薄板与空历史都要复核。
- **留存**　上述原件及对照记录隔离在研究目录。复用原世界、准入、通用受力与独立表现资产，不引入延续、镜头条件、按时刻补火或替代结算。旧检视输入继续可用。

<a id="r113"></a>
## R113 · 粗格固定分叉与逐份释放的颗粒

- **位置**　R112 备份的 `combustion.hpp:149–189`、`live_flame.hpp:103–147`。本机 `.local/pyro_studies/realtime/initial/fractions/` 留存 F-C 第一次逐份投放、同名计算与白模着色器。
- **病因**　连续窄口向固定格心供给，出射中心和方向随格子相位偏移。只在格内扩两点仍能看见稳定的平行分叉。逐份读出后稀薄处的单一核在白模里像一粒一粒的棉球。强收束下还会留下平行的硬指状痕迹。
- **重构**　对小开口以正负成对的点和中心还原开口分布，保留总量、中心与宽度。用实际释放、邻近速度和短期随流坐标重建边缘。在原三维载体中使用场景深度和遮挡，不向世界回写。换格距和喷射方向查分叉，关掉随流形变查亮边是否脱离分布。
- **留存**　原投放和直接积分只作对照。先看白模的连贯性、断供后的透空和背面，不以雾、亮点或后期模糊盖掉光滑管状与串珠。

<a id="r114"></a>
## R114 · 逐射线重算形变

- **位置**　`.local/pyro_studies/realtime/per_ray/luminous.gdshader` 的 `fibre`、`shape` 和 `fragment`，同目录留有计算、载体、首轮原速各帧耗时与白模、实色图板。
- **病因**　卷边已经出现，但同一区域在很多可见光线内反复执行三层形变。1280 宽的大面积横浪已明显超预算。局部速度不连续时细纹会扯成毛丝，低功率孤点仍过亮。
- **重构**　在三维空间对当前支撑内的卷边求值并复用。向光线提供连续标量，保留独立吸收、透空与深度裁剪。以同机位、同刻和原速运动比较缓存密度、边缘和成本。
- **留存**　逐射线版本仅作本机上限对照。切换观察机位不推进历史，不用屏幕贴片或随距离改变真实火量。

<a id="r115"></a>
## R115 · 火到近处，热还在按格心分

- **位置**　F-D 前 `game/world_law/capabilities/quadrature/combustion.hpp:99–145,286–289,385–455,532–537` 与 `live_flame.hpp:151–182`。本机 `.local/pyro_studies/handoff/before/` 保留原件、332 及只改输入和格距的三次观测。
- **病因**　332 原动作本来就错失了大部分有效接触。加快运送后同一处木屑仍会因空气格距改变而获得不同的近场加热。原来一整步只把热落在终点，同格按释放重心分辐射，相邻空气按格平均温度对流。可见表面、供火位置还会随邻格中心的遮挡错位。不能把木料恰好没点着当作病因，也不能对准落点强制引燃。
- **重构**　以真正走过的自由段和滑移段对暴露面分摊有限的热，按面积、距离、驻留和遮挡取舍。从同份释放扣除，余量交给原空气和辐射。薄料换厚料、湿料、隔板，改变速度和格距。实色先看接触位置，再隐去明焰核验材料痕迹，查撤力后新旧来源。
- **留存**　原组、旧证据和既有条款原位保留。新旧数据是不同版本的观测。禁止给特定对象加温、替换为着火模型、按帧生成第二处火或把火光写回世界。


<a id="r116"></a>
## R116 · 薄屑代替柴薪与三盆靠得过近

- **位置**　`.local/pyro_studies/handoff/contact/` 保留本机首次近热交接的 `b7.json`、两帧实色、`p0–p4` 五种厚度的材料记录与改动前代码。`combustion.hpp:250–317`、`stock.hpp:173–189`。
- **病因**　火确实烧到了新木料，但热立刻摊到整段材料。刚能靠 2.4 mm 薄屑点燃的动作对更厚的木料只留下很低的体温，受热面缺乏表现。为了接力而将盆底都铺成薄纸片，会让后两次取火失去可信的来源。原机位第一盆出框，第二次抓取还可能碰到第一处补生。
- **重构**　只保留一份材料能量，估计其中最近落在表层、尚未摊匀的部分。用材料受热史驱动受热面、干燥和起燃。保持薄料、厚料、湿料和非燃料的差别，改变间距并做一次取空与撤供。白模先对照原始分布，保留失败和自然熄灭。
- **留存**　上述工坊试摆只留作诊断。不能把接力成功归功于第一盆的火绕道飞来，也不能用伴光或粒子掩盖裸露的空盆。


<a id="r117"></a>
## R117 · 炉膛里的空气格替代了木料表面

- **位置**　`.local/pyro_studies/handoff/skin/` 记录同一组牵引动作换格距的 c0–c4 及粗格 d0。原 `air.hpp:243–260`、`live_flame.hpp:146–169`、`combustion.hpp:112–146`、`flame_flow.hpp:50–60`。
- **病因**　炉底占据格心并不代表整格都是实心。火的真实位置在格心之外，仍被关闭的气流面提前挡住，或者因格心在炉膛内被删除。格距一换，初始火量和受热位置一起改变。
- **重构**　让可移动的火按实际形体与地面扫掠。只把与空气交换的部分分配到可达气格，原始释放仍在实际位置。检查跨格距、薄挡板、空取和反面镜头。观察分辨率不足的边缘，保留适用尺度。
- **留存**　保留原场和测量。不得靠关碰撞、写死炉口高度、把发射点升到相机能看到的位置消除漂浮。


<a id="r118"></a>
## R118 · 火盆下方漏出明焰

- **位置**　`.local/pyro_studies/handoff/optics/` 中的 f0 第 30、101、131 步与修改前源文件。`combustion.hpp:685–706,734–745`、`luminous_transport.glsl:89–97,123–148`、`luminous_volume.gd:227–233`。
- **病因**　实际火份均在炉底以上。气格中心被遮住却仍有一侧能容火时，重建放开了整个气格，平滑把火伸到了支承的另一面。仅做屏幕深度裁切不能挡住从下方和侧面看到的假火。
- **重构**　对有释放且靠着闭面的格，用实际阻挡几何提供格内可达范围，只限制重建，不搬动火、不改原始直方图。复看低机位、隔板、白模、余火与撤手，核对同一份世界记录。
- **留存**　留原始观测与同机位实色。禁止按炉具、世界高度、取景方向或燃料类型裁火。

<a id="r119"></a>
## R119 · 格心压掉狭窄供给，薄板背后意外生火

- **位置**　`.local/pyro_studies/handoff/baffle/` 的 wx0–wx7 固定喷口、27 mm 挡板、薄木与单侧供给。改前 `combustion.hpp:195–207,484–506,620–625`、`air.hpp:740–759`。保留同机位图与材料读数。
- **病因**　创生仍按气格中心拒收，移动计算域原点几厘米会使真实空隙中的喷口凭空消失。另一个相位下火停在板前，气格中心却在板后。把余热直接交给格心、按两个格心之间的通视分摊辐射，会让板后的木料提前起燃。
- **重构**　创生与普通供火按可达的真实位置入场。余热交给释放处一侧的可达空气。辐射到达同一小范围的暴露面时查实物遮挡。复查两侧、移除挡板、移动网格与越过板顶。区分足以绕行的远端和实心区，不禁止附近点火。
- **留存**　保留薄板错例。不能靠压低火力、禁止背面选取、增加指定挡板厚度、锁格距或延时解禁过关。

<a id="r120"></a>
## R120 · 跨格重建还会把火画在薄板背面

- **位置**　`.local/pyro_studies/handoff/occlusion/` 中 wx2、wx5 的第 42、81 步与其他格距的对照。改前 `luminous_transport.glsl:36–56,111–127,149–162`。
- **病因**　R119 修正后板后未生火，板内无运动火份。此前的格内限制只在光源格生效，扩散到邻格时仍按格心间闭面选边，出现一侧极薄、另一侧空亮。
- **重构**　共享格内遮挡，跨格滤波也要查释放一侧的出口。保持格心气流屏障、原始分布、当步释放和运动历史互相独立。用移格、对侧、空板、完整炉底和不同距离复看。
- **留存**　保留错侧实色、同刻余量与热记录。不能通过更换挡板模型、加粗、换机位或者给屏幕分区解决。

补充复看。原出口只取子格中心，wx5 只剩最外一层空隙时亮度几乎丢失。改在格面判断出口后，极低机位仍能看到斜壁外侧少量不应存在的火舌。`occlusion/plate5-0081.jpg` 和 `tinylit-0130.jpg` 留作对照。局部限制受遮挡位置的光学展宽与细褶偏移，免得一次细化又把上方的亮锋抹到支承外。

<a id="r121"></a>
## R121 · 隔板背面的伴光亮斑

- **位置**　`game/art_kit/D_events/thermal/radiance.gd:24–31,97–112,121–140`。第 396 组从背面看第 41、86 步，见本机 `.local/pyro_studies/handoff/lamps/`。
- **病因**　板后无活火，木片也没有释放。受阻的发光分布贴在薄壁一侧，少数伴光按重心追随，固定的光源半径、阴影偏置和近裁切会与壁面重叠。出现小亮圈，让人误判火穿过了挡板。需分开检视火、环境光与表面本色。
- **重构**　先独立去掉伴光，检查投影与光心到表面的距离。按实际放热附近的遮挡为伴光留出投影空间，避免把采样重心直接当作安全灯位。只处理只读光学近似，不影响火的运动、分布或入热。对照正反侧、移走挡板、近景火盆、开阔大火与真实帧时。
- **留存**　保留错侧亮斑、原脚本和对应的释放记录。不能削薄热量、改挡板、换机位或通过全场关灯掩盖问题。

**复看**　光心在壁前约 1 mm。单独调阴影偏置仍有亮圈，撤去伴光或把每盏灯收为点采样后亮圈消失。保留原来的数盏灯和跟随，各自取一个光点，由火本身的空间分布提供不同照射方向。撤掉额外 13 cm 光源半径，避免二次展宽。不需要碰撞侧推灯位或增加投影次数。靠近物体时阴影会更硬，不能保证多个完全分隔的小火都有独立照明。

<a id="r122"></a>
## R122 · 长时间回放时丢失中间画面

- **位置**　`game/art_kit/A_carriers/thermal/luminous_volume.gd:173–190,209–235` 和 `game/art_kit/B_media/thermal/luminous_folds.glsl:12–31`。实时时钟观察中，一步一画面的 372 组有时变成两三步一画面。原件与开关灯、减阴影、去体积、反复播放的时序留在本机 `.local/pyro_studies/handoff/work/`。
- **病因**　每次发布都为整个气域做高分辨率焰面细化。即便只有一处小火，也写满约 1908 万个位置。真实播放还叠加显示等待、调度和多步追赶。不含等待的单步速度不能证明画面流畅。去掉伴光曾有改善，单独撤阴影未能稳定复现。
- **重构**　用本步真实释放的索引缩小光学细化范围，保留卷边所需的采样邻域，并把上步遗留的范围一并刷新。低分辨率输运和历史仍覆盖全域。复核放热、白模和实色在相同输入与机位下是否一致，另测真实时钟。
- **留存**　原版与计时保留。不能按检视组关灯、压缩世界步、改变火能触及的位置或用离线原速片替代运行性能。

**复看**　372 的精细更新范围平均占原来 25.2%。实色、焰面与放热图在原始像素上分别一致。[实时时钟](../evidence/flame_handoff/README.md#cost)的三次复测中，大火展开后的每个世界步均有对应画面。开头和开面板时仍有长帧，其他负载与并发尚未排除。记录保留，流畅度继续复评。

<a id="r123"></a>
## R123 · 三盆接力依赖逐站削薄，携带变成紧团

- **位置**　`game/art_lab/atomic_studio/hydric/specimens.json:93–103`、`input_tracks.json:2–10` 与 `game/data/magic_v0_5/flow/assemblies.json:1248–1250`。原片为[第 372 组](../evidence/flame_handoff/README.md)。
- **病因**　木料厚度 51、7.5、2.4 mm。接收者越往右越容易受热，燃料和燃烧面积也越小。首次圈入约 97% 活火，再拉向 7.1 cm，约 0.2 s 内九成余量半径从 51 cm 降到 9 cm。落点压到木料上方几毫米。几何收束掩盖了材料对接和内部运动问题，换成相同厚料时传递失败。
- **重构**　同材同尺寸检视自然接触，局部选取与随动边界、引导分开，按局部共同运动施力。强收拢仍可主动选择。验证错过、旁落、空抓和换向，先看原始速度与白模，再看落点和新焰。
- **留存**　原三盆、牵引参数、手势和影片保留为强收拢对照。新结果不得回填旧输入。原生源备份在本机 `.local/pyro_studies/recovery/before/`。

## R124 · 横扫起点同时折返，左边突然生出成片新火

- **位置**　`game/data/magic_v0_5/flow/assemblies.json:1026,1030,1251–1252`、`game/art_lab/atomic_studio/hydric/input_tracks.json:11–25`、`game/world_law/runner_ops/mixture_operations.gd:29–45`。第 469–489 和 532–533 帧。
- **病因**　整条回路同时受力，原火冠已处在回程。新火在两个相距较远的区域首步投入约 64 kJ。分布本身跳变，光学无法修复。第 654 步撤供后只剩原片约一成活火。
- **重构**　用移动范围或简单轴控制实际到场的火，分别检查已有火、单独供给、两者并用。持续供给按实际开度起落，区分瞬发与逐渐投入，检查累计扣款与停供余势。
- **留存**　旧全域引导、瞬时开启和原片留作对照。禁止用画面淡入、补尾或补热填缝。

## R125 · 只施风触发的自然传火受格距决定

- **位置**　`game/world_law/capabilities/quadrature/air.hpp:330–345`、`flame_flow.hpp:41–132`、`live_flame.hpp:55–60,129–206`、`combustion.hpp:110–178,405–555`（回补前）。两堆干木中心相距 0.48 m，仅向空气施力，格距 15、20、24 cm 时有持续出火、微弱反应、未接住三种后果。
- **病因**　粗格近壁速度、活火混合与合并尺度、照面和入热叠加。大面只有面心接热，擦过边角易漏。格距变化可同时改变到场量与受热量，原来的三盆对照未将两者隔离。
- **重构**　保持真实开口和阻挡，按世界距离与暴露几何核查到场、近处放热和受热。固定输入更换空气步距、相对网格位置和方向，对照无风、反风、隔板、近处和远处。检查原速贴面、木料表面和撤风后的新火。
- **留存**　保留回补前源与实验读数，保留原先强接触对照。不得按编号、风向、采样档或燃料名字指定点火。


<a id="r126"></a>
## R126 · 按下与拖动同帧时，空抓能从经过的地方取走火

- **位置**　`game/art_lab/atomic_studio/hydric/motion_grip.gd:53–64` 旧实现，`game/world_law/dag_process_runner.gd:238` 附近。第 427 组同一显示帧按下并向深度方向移动 1 m，两个相反手势。
- **病因**　输入只等了一次施法绑定。动作在随后的有效时段才读取域内份额，第二次位置有机会覆盖按下位置。空抓和抓中对调，分辨率与材质无法修复。
- **重构**　由运行器提供首个已执行时段的只读状态。手势先保留原参照，在实际执行后提交累计位移。按时段交接，不能依赖命中或非零回执。另查快速松手、空处经过、普通区域干预。
- **留存**　旧输入与运行器代码在本机 `.local/pyro_studies/recovery/before/`，手势读数在同目录上层的 `opening/`。复核后起手在火上约 178 kJ，空处为零。

<a id="r127"></a>
## R127 · 切换检视台的加载耗时进入了第一批世界步

- **位置**　`game/art_lab/atomic_studio/hydric/phase_front_studio.gd:230–232,468–477,800–816`。真实时钟从小气域切换到 437，初始帧后第一幅已经到了第 5 步，下一幅到了第 9 步。
- **病因**　首次绘制回调就放开自动推进。换台创建大体积等准备耗时能留给引擎下一轮物理追赶，多个世界步挤进第一幅活动画面。逐步录制不暴露此问题。
- **重构**　开启准备等待的检视台在首幅显示后还要等引擎处理一批物理回调。准备期间保持第零步，手动单步与暂停可取消等待。只改工坊开始时机，不减世界步、不改变动作时长。按真实时钟换台复核第一步和连续播放。
- **留存**　`.local/pyro_studies/recovery/before/phase_front_studio.gd` 与 `opening/437.time` 保留初始状态。继续对照实时时钟与无等待逐步录制。
- **复查**　首次显示后先让引擎处理准备期间积累的回调。再次切入 437 时，首次绘制约 81 ms，首个活动步约 105 ms 后出现，从第 1 步起共观察到 396 步。另有运行中的长帧，详见[实时复测](../evidence/flame_recovery/README.md#cost)。

<a id="r128"></a>
## R128 · 湿木受热时汽雾显出空气域的边

- **位置**　`game/art_kit/B_media/thermal/luminous_transport.glsl:189–205` 与 `luminous.gdshader:55–59`。405 约 6.4 秒，湿木下风处，可见于[原速对照](../evidence/flame_recovery/wind.mp4)。
- **病因**　烟汽的消隐和火焰共用最后两格的窄过渡带。浓雾低空平流时，域外没有可接续的形态，局部仍可读出平直的边缘。
- **重构**　复查出域通量、下游接续和开放边的光学积分。用大、小域近远侧视比较，先判定是否需要跨域接续。保留受阻面和地面的真实轮廓，不能对着一个镜头加遮罩。
- **留存**　保留原材质和湿木对照。汽雾质量待专题，不随传火改光学。

<a id="r129"></a>
## R129 · 近临界接火的空气采样分歧

- **位置**　`game/world_law/capabilities/quadrature/air.hpp:366–370`、`combustion.hpp:119–140,343–360,520–630` 和 `live_flame.hpp:145–211`。412 的单取输入由 90 cm 斜向 30 cm，15、20、24 cm 三档只在中间档留下火。见[单取复核](../evidence/flame_recovery/once.mp4)。
- **病因**　实际暴露的表面与所在格中心未必同处在开敞一侧。气速、气体余热和按格聚合的辐射仍影响来火、在表面停留的时间和木料后续自持。需拆开来火差异和受热差异，不能把临界样本一律判成点着。
- **重构**　对照同一温度、木料和运动下的有效面积、近处到热、辐射与空气换热。用未参与调参的厚度、朝向、风力和手势复核。只在多类输入都受益时才更换通用近似。不调单组燃点、发射方向或抓取半径。
- **留存**　初次三档复核与新输入分别在本机 `.local/pyro_studies/recovery/changes.csv` 和 `blind.csv`。先保留直接手势的失败片。
- **复查**　同一只火盆的 120 个受热位置与暴露面积不变，三档分别有 71、0、78 个位置落在格心被固体占据的格里。只到可达外侧取风，固定手势分歧从 6/40 变为 5/40，也出现新翻转。临时关闭空气热浮升能消除一组反例的分歧，同时削弱其他材料的热羽交接。对弱风统一衰减后固定手势分歧为 4/40，随机输入合计为 4/80，但引入单取左右互换的新分歧，固定自然组的末段出火量差异变大。三种试验均未写入运行库。后续应把落火以前的运动差异和落火后的短时受热分开量，不按接火率选近似。

- **火流 W5 复查**　[同一对斜向手势重放新旧版本](../evidence/flame_waves/README.md#limit)。A 三档均能持续，B 仅有一档持续，且从 20 cm 换到了 24 cm。R129 仍待处理。

<a id="r130"></a>
## R130 · 高处供火与火流自身的展开混在一起

- **位置**　`game/art_lab/atomic_studio/hydric/input_tracks.json` 的 `two_stops`，`game/data/magic_v0_5/flow/assemblies.json` 的 `guided_pulls`、`straight_turn`、`turn_draw`。`game/world_law/capabilities/quadrature/flame_flow.hpp:121–184`、`live_flame.hpp:147–221`，D-R 版本。
- **病因**　372 组高于 3 m 向左折返的放热里约 67.5% 出生高度已达 2 m。固定来源以后，长期向同一转轴和半径驱动容易留下规整的弧。交换运动与输入后主轮廓跟输入走，428 的水平段主要余量厚度却随运动从约 25 cm 增到 56 cm。速度相对空气的大小也在促进向外扩张，未区分整体平移和局部挤压。
- **重构**　按[W1–W5](combustion.md#flame-waves)固定供给，局部施力，分别检查相向速度差、开敞方向、穿行、停供与既有火的再次选取。用旧运动跑相同的新输入，避免把换手势的收益算给运动。
- **留存**　保留 365、372、428–440 的输入与[原片](../evidence/flame_recovery/README.md#turn)，D-R 原生源留在本机 `.local/pyro_studies/waves/before`。旧输入允许重放，不作为新能力的验收捷径。

- **火流 W3 复查**　[新旧输入对照](../evidence/flame_waves/README.md#control)分开了拐弯与局部运动。固定供给下低处变紧、上缘增厚，强引导仍可能留下规整的弧。

<a id="r131"></a>
## R131 · 木料一处受热后过早整面出火

- **位置**　D-R 版 `game/world_law/capabilities/quadrature/combustion.hpp:315–362,584–634`。工坊 400、403、422。
- **病因**　受热足迹已参与表层热容量，出料速率上限和分配仍取整份材料点的暴露面积。交叉换旧燃烧和运动后，冷木能否自持随燃烧模块改变，已经烧热的左炉却未必出料更多。不能据此统一削弱所有火。
- **重构**　从现有接触与材料状态恢复有效出火区域，保持干湿、消耗和自持的连续性。用整块已经烧热与局部刚引燃、近处和远处、挡板和无风对照。核实火根是否真的落在受热一侧。
- **留存**　保留上述原生源和[原片及采样分歧](../evidence/flame_recovery/README.md#sample)。不能以自动点燃、根据木料尺寸修正画面或放宽遮挡替代。
- **火流 W5 复查**　[单根长木与整体预热](../evidence/flame_waves/README.md#wood)的出料面积已有差异，局部热史仍以材料点为单位。

<a id="r132"></a>
## R132 · 短光程的水与冰同呈蓝色，火光进不了材质

- **位置**　F-E 交付版 `game/art_kit/B_media/matter/interface_optics.gdshaderinc:8–21,82–117,219–301,315–354`、`ice_optics.gdshaderinc:61–134`、`interphase.gdshader:2,130–138,253–258`，`game/art_lab/atomic_studio/hydric/phase_slate.gdshader:115–120`。跨材料原片约 1.6、6.6、11.6 秒。
- **病因**　水中 30 cm 已压掉约 98% 的背景红通道，冰反复叠加偏蓝体色、纹理和棚光。相界只借主光可见度，局部光进了人物、地面却无法照到同一位置的冰面。地面以同一种蓝色把不同相态投成色块。
- **重构**　按[三批路线](phase_continuity.md#light)复用分相路径，按真实界面取法线、透色、接环境与局部光。保留白模、旧输入、改向、无火、局部冻结和熔融金属对照。拒绝调整运动与镜头来遮掩材质缺陷。
- **留存**　[原片](../evidence/free_hand_play/README.md)与本机 `.local/phase_light/before/` 的替换前源码独立保留。用户已同意三批改造，旧研究雕塑的单体着色不随本轮清理。

<a id="r133"></a>
## R133 · 聚拢后的水流卷成整块，弱光中消失，火焰无前后

- **位置**　冰水光学版 `game/art_lab/atomic_studio/hydric/hand/stations.json:6–7,22–24`、`game/art_kit/B_media/matter/interface_optics.gdshaderinc:22–38,124–211`、`moving_interfaces.glsl:99–130`、`game/art_kit/B_media/thermal/luminous.gdshader:30–96`。原片 2–5 秒。
- **病因**　抵重与向单中心收水共键。侧向余势与持续径向纠偏能产生稳定弯团。暗背景透射和近乎统一的亮边削弱内部流向，整体速度也会扰动表面。透明火舌未进入水的背景读取。运动、取面和合成要分别查证。
- **重构**　按[L 五批](liquid_motion.md#water-motion)分开操纵，保留通用取面和相变数据，对照沿程光和离面、固定机位与环绕、静水与整体平移、火在水两侧。按实际分布判断是否需要改求解。
- **留存**　[原操作、原图、时序和成本](../evidence/phase_light/README.md)留存，工作区改前副本放在 `.local/water_motion/before/`，用户授权本批替换，旧实验不作新实施合同。

- **2026-12-21 复查**　[中间样本](../evidence/water_motion/notes.jpg)中强旋卷与窄出流同轴时出现成排齿痕，均匀入口改为在整个释放区间错开。强拉伸仍可能显露间距。第一版减弱横向制动后，第 84 组水尾跟不上水头。[同输入复核](../evidence/water_motion/arc.jpg)按局部曲率和引导范围共同恢复纠偏，保留宽直流横向余势。未改检视组轨迹。明焰在前时遮住水符合前后关系，厚重叠处仍有高亮吞没细节。实时流束的厚薄对比、同时存在的薄翼和次股仍弱于离线造型。保留原件和此次对照，未作审美签收。

<a id="r134"></a>
## R134 · 薄水成排漏光，暗部难辨内流，离面细点缺少尺度层次

- **位置**　[L-E 原片](../evidence/water_motion/README.md)与本批原样重放。原位 `game/art_kit/B_media/matter/moving_interfaces.glsl:89–133`、`interphase.gdshader:27–99`、`interface_optics.gdshaderinc:24–52,183–221` 和 `game/art_kit/A_carriers/droplets/crest_glints.gd:54–98`。持续前送第 122 步的水腹下缘、短撤后第 122 步的远股、81 托水底缘分开判断。
- **病因**　只投影相界样本也能看到周期性的稀疏带。白模里有些小孔夹在几排跨距很大的实际水量之间，有些位置仍有两向支撑。小邻域偏心、薄层两面求差和方向符号翻转可能使后者漏光或偏灰。前者不能由画面单方盖住。旧色层主次集中在迎光碎纹与背景透射，暗面不易读出水在经过。旧细点只有一档自由飞行，剪切与卷气门槛低，匀速和剧烈变向的离面差异弱。
- **重构**　按 [L-F 至 L-H](liquid_motion.md#water-particles)先对齐分布、纯白模、清透大面和原速。相界只在自由液侧有可靠支撑时改拟合，命中、法线、背面光程分别撤项。B03 用现有材料坐标和局部流向组织较宽的透色与受光，薄缘少量断银。用已有珠、丝种子独立检视局部随流、收颈和脱离，真实分散水照常投影。用 85 开口、薄冰和撤卷回查。
- **留存**　原始文件和首轮实机分开放在 `.local/water_body/original/` 与 `.local/water_body/A/`。保留 L-E 原交付、旧原子与对照入口。此次仅授权 F–H 试制，不清除旧件，不作审美签收。

**2026-12-22 · L-H 回查**　[分布、旧白模、新白模和大面](../evidence/water_body/section_flow.jpg)里，短撤的局部漏光收窄，供水稀疏的孔仍在。另有一处在前一轮误判的造型原因。[F7 截面实测](../evidence/water_body/README.md#outlet)显示长带从扁椭圆口就已形成，换成圆口也可能因偏轴旋卷在远段拉扁。保留原输入作输运反例。新主体与新离面原子分开交[四路](../evidence/water_body/four.mp4)评议，强旋卷的断层、近看碎块感、过肩遮挡仍在。未删除原件。

<a id="os-motion-block"></a>
## OS-A01 · 持杆分姿中的肘窝自交

- 定位在 [M01 分姿库](../../../tools/asset_pipeline/old_sea_world/c2/motion/studies/M01.motion.json) 的 A04 第 4 帧和 A07 第 10 帧，片段从第 316 和 633 行起。A09 也经过同一姿态。[三角面、位置和前后帧](../evidence/old_sea/world/c2/motion/records/M01-contact.json) 和 [实机两侧对照](../evidence/old_sea/world/c2/motion/plates/M01-turn.jpg) 随原动作留存。
- 首次分姿将腕固定在行进根的高度，左转时胸带右肩向前，握点仍往后收。站姿肩腕距 291 mm，步行第 4 帧缩为 200 mm，左转第 10 帧仅 136 mm。两段实长约 491 mm 的手臂被迫过折。三级雕刻或换光不能释开互穿的上臂和前臂。
- 从 R08 量出右腕相对右肩的向量，持物时给杆底留出地面余量，由上身和肩的实位带动握点。保留掌内杆轴和肘长，由肘尖的方向控制外展。左右转分别查，以空手对照，查脚底、右肘、握点和全杆与人体的三角面，不以右转通过代替左转。
- M01 只作分姿退修证据，M00 原帧、R08 和空手版不动。在独立子版重新核对实骨、皮肤、同机位及连续转面。审美结论由用户签收。

同一分姿库 A06 第 19 帧同时有左指与左大腿接触，位置约为世界坐标 (170, -257, 740) mm。[M01b 回查](../evidence/old_sea/world/c2/motion/records/M01b-contact.json) 表明原右肘修订没有改变它。收步时髋已移向支撑腿，手臂还在甩回，从直线缩回会扫到髋腿。保留两版，子版单独留出左手回摆弧。复查前后帧和相邻片段，禁止藏手或改细大腿。

[M03 动作库](../../../tools/asset_pipeline/old_sea_world/c2/motion/studies/M03.motion.json) 第 244 行开始的 A03 第 10 帧是连动后发现的另一例。右肩已经向前，握点的跟随却随迈腿才开始，肩腕距一度回到 220 mm。[逐帧回查](../evidence/old_sea/world/c2/motion/records/M03-start.json) 定位到 23 对上臂和前臂面相交。M03 保留。以右肩实位从换重起便带动握点，按腕的可达范围和杆尾相对地面高度选携带角。单独回放第 9–11 帧，再查两侧起停和回身，不通过加密插值绕开问题。

<a id="os-motion-linear"></a>
## OS-A02 · 原生保持体积与线性蒙皮的肘窝差异

- [首版逐点结果](../evidence/old_sea/world/c2/motion/records/linear.json)。[M04](../evidence/old_sea/world/c2/motion/records/M04-source.json) 的 A03 第 11 帧，二级第 1422 点。第一次交接使用 [motion_exchange.py](../../../tools/asset_pipeline/old_sea_world/workbench/studio/motion_exchange.py) 中 `shell` 的骨架修改器及 `animation` 的四条角度修形。GLB 右前臂表面距 Blender 原位 16.171 mm。读回 Godot 权重、姿态和形变再按线性混合复算，差 16.145 mm。手腕与杆的骨位仍对齐。
- 原修改器启用 Preserve Volume。接近直角屈肘时，两侧骨的线性混合收缩转面。共用原权重、旋转和四条修形仍然收瘪。第一版在 A04 左脚支撑最初几帧也会浮起约 1 mm。不能在原雕刻上再加一层肉，也不能只用骨头的位置验收。
- 在原工作台的交接副本里估算两种蒙皮的差，逆回绑定姿势，压成片段可带走的附加形变通道。以关节和权重为依据，保留原四个修形。先用通用试件，再逐帧逐点在原姿势与导出件之间核。查帧间、换动作、镜像侧、引擎回读和开销，近景并排看。单次拟合只能覆盖当前交接动作的范围。
- 保留 [R08](../evidence/old_sea/world/c2/studio-finish/README.md)、原权重和 M04 动作层。首版留线性模式、交接摘要、同帧对照和逐点结果。仅在独立导出目录修订，不能替换源母版或动已冻结的人物档案。
- 2026-12-22 补验。通用 [motion_volume.py](../../../tools/asset_pipeline/old_sea_world/workbench/studio/motion_volume.py) 在[独立试件](../evidence/old_sea/world/workbench/motion/README.md#volume)上验证后，人物二级副本用 16 条附加形态键交接。[右肘同姿势](../evidence/old_sea/world/c2/motion/plates/volume.jpg) · [整身逐点结果](../evidence/old_sea/world/c2/motion/records/transfer.json) · [测量边界与原件存档](../evidence/old_sea/world/c2/motion/process.md#measurement)。二级全身最大点差移到 A09 第 33 帧左小腿约 0.655 mm。原线性版本仅留作对照。

<a id="os-motion-loop"></a>
## OS-A03 · 在跨片尾支撑上改变步距

- 2026-12-22。位置为 [motion_contact.py](../../../tools/asset_pipeline/old_sea_world/workbench/studio/motion_contact.py) 原 371–415 行 `restride`，输入为 [A04](../../../tools/asset_pipeline/old_sea_world/c2/motion/Mage.motion.json) 第 414 行起，一级缩到 0.88。第 37 帧与下一轮第 1 帧在行进根局部的两踝均相差约 41.67 mm。先前非循环的停步没有暴露它。原速 A04 不用缩步，原始根下的同处差小于 0.001 mm。
- 一次实际支撑横跨两个周期，旧处理把片尾与片头当两次接触，各自取区间中点分摊行程。脚底不滑的两个短段接起来仍会跳。试验又错误开启了仅用于踩平的跟掌调平，会改变踮脚和髋高。两个原因要分开看。提高握点 30 mm 是另一项输入，手不动时 A01 的杆尾会落入地面约 30 mm，不能直接沿用原片。
- 只给标成循环的行进片按一周期的场地位移展开相邻支撑，合并片尾与片头，在两次支撑间平滑过渡。相位不动，保留原骨长、足跟进掌以及脚趾推离。先关闭跟掌调平单测，再对同一输入修复前后复看。验证两种身高的非循环段、跨界和不跨界的循环、不同起点、短步和长步，并重查杆与膝。遇到新的握高须另定待机与提落杖。
- 失败样本和改前数据仅存于对照档案。原 R08、M04、交接件和独立试件都不改，不把换握或缩步试验写进角色动作库。

- 补验后保留[调平退回件](../evidence/old_sea/world/c2/motion/records/returned-close.motion.json)和[仅余接缝问题的退回件](../evidence/old_sea/world/c2/motion/records/returned-pre.motion.json)。两者可在按原握点挂杆的 R08 空白副本导入。修订在 `cycle_offsets`、`restride` 及 `ground_skin` 的平地渐入。以[同角度和相邻帧](../evidence/old_sea/world/c2/motion/plates/cycle.jpg)对照[循环复查](../evidence/old_sea/world/workbench/motion/results/stride-cuts.json)。

<a id="os-motion-carry"></a>
## OS-A04 · 行走时持杖臂显得僵硬

- 位置在 [M04 动作层](../../../tools/asset_pipeline/old_sea_world/c2/motion/Mage.motion.json) 的 A04 第 414 行起。A01 第 1 帧、A11 第 10 帧、A04 第 1 与 28 帧保留[同机位右侧、斜前、右后](../evidence/old_sea/world/c2/motion/plates/arm-review.jpg)。用户指出手臂和关节角度不自然。
- 前臂向上，握柄的手背突然转向下方。支撑交换时上臂、肘和腕的相对姿态变化小，前臂像持续托着杆。过于依赖从肩到握点的固定关系来避开肘内侧和小腿。放松手指或修表面无法解决这条折线。
- 下次修订先保留 05 的脚位、身体重心和杆长。并排设计静立承杖、步行提携、跑步携行。用锁骨带上臂，让肘在肋侧前后让位，前臂旋转配合握杆，腕背顺着前臂。允许重新找握高、杆斜度与落点，再从身体和握手带动整杆。正侧和背面一起看，先看原速的待机、走、跑、减速、停，再查腕背、肘、腋下与杆尾。
- M04 留作当前可走对照，原有 05 母版与 12 条动作不覆盖。已按委托在 M05–09 另存跑步和衔接。[同一行程、同机位的新版与 M04](../evidence/old_sea/world/c2/motion/index.html#arm)待评。保留前两次几何退修的记录。

<a id="os-gaits-fold"></a>
## OS-A05 · 快跑折腿与空手侧夹臂

- [M05 分姿](../evidence/old_sea/world/c2/motion/gaits/README.md)中的 B02 第 3、13 帧在膝后交面。B01 第 23 帧与 B02 第 1、19 帧在左侧腋下附近有小范围交面。[位置与三角形](../evidence/old_sea/world/c2/motion/gaits/records/M05-return.json)来自一级实面。分姿留存于 [M05 动作层](../../../tools/asset_pipeline/old_sea_world/c2/motion/gaits/M05.motion.json)。
- 第一次给腾空后腿的脚跟回收轨迹过高，支撑腿接重时髋又降低，腘窝软组织相交。左臂往前与胸廓同时内转，肩带至上臂的夹角太小，前臂和手在胸前显得收紧。
- 在不改腰腿静止形体、支撑脚、髋部节奏与腾空时长的前提下重新定摆脚后上方的弧，左肩先展开再送，调整摆臂方向与掌指收拢。按相同机位看肩前、腰侧和膝后。
- M04 与分姿原样保留。M06 调整左臂与摆腿，M09 重排快跑时的滚脚与屈膝。[并排环看](../evidence/old_sea/world/c2/motion/index.html#circle)。未改肩胛和膝部原始修形。

<a id="os-bend-hand"></a>
## OS-A07 · 内侧手回摆擦进髋部

- [M07 动作层](../../../tools/asset_pipeline/old_sea_world/c2/motion/gaits/M07.motion.json) 第 4401、4729、4849 行。B25 第 11、14 帧，B29 第 12、37 帧，B30 第 22 帧，[实面积交位置](../evidence/old_sea/world/c2/motion/gaits/records/M07-return.json)。对应慢跑向左转和折返时的内侧手。
- 胸廓先行并向弯内压，左上臂却沿直线跑的平面回摆。指尖经过髋侧时横向余量被倾角吃掉，左无名指和小指进入侧腰。支撑脚与验杆没有造成这个交面。
- 保留接地、上身内倾和右手携杆，在弯中让左肘随肩外展，前臂稍晚让出腰侧。回到直道再收，比较同机位的左后方与正面。只对这几次手指掠过髋部复核实面。
- M07 和连拍留存。M08 另存 B25、26、29、30 的内侧让肘层，复看原交面位置已分开。[M09 入弯对照](../evidence/old_sea/world/c2/motion/gaits/plates/transfer.jpg)保留此修订，M04 和 M06 原样保留。

<a id="os-run-track"></a>
## OS-A08 · M09 从背后看收腿外拐

- [M09 动作层](../../../tools/asset_pipeline/old_sea_world/c2/motion/gaits/M09.motion.json)第 2126、2245、4477 行。B01 慢跑、B02 快跑以及带入跑姿的衔接和弯道。原速从背面观察，逐帧对照 B02 第 2 和第 12 帧左右收腿。
- 用户指出大腿外摆。原稿把站姿的屈膝方向沿用到跑步，又在脚离地后向外划弧并外旋。跟抬高时，腿折叠得越深，膝盖越往外绕。右侧偏差更大。B02 第 12 帧右髋、膝、踝中心距前进中线约 69、179、77 毫米。踝在膝内侧，脚着地时的脚尖角度不能解释这一折。
- 从支撑到离地重排屈膝方向和足跟回程。固定承重时的原脚印、前掌滚动和步频。结合实际前进方向保留弯道内倾，传给起停和换速。看背、正和侧后，检查会不会碰膝、夹腿、滑脚或在换步时跳回旧姿。
- M09 母片、分层库和旧影片原样留存。另存 [M10](../evidence/old_sea/world/c2/motion/gaits/stride/README.md)，禁改 33b、R08、05、上身携杖和根行程。M04 仍供持杖对照。

<a id="os-run-turn"></a>
## OS-A09 · 把直路收膝照搬到弯中会蹭腿

- [M10 片库](../../../tools/asset_pipeline/old_sea_world/c2/motion/gaits/M10.motion.json)第 4665、4994、5248、5399 行。B25、B28 第 17 帧及 B30、B31 第 29 帧，关闭末层「弯心接重」时可复看。[初稿交面位置](../evidence/old_sea/world/c2/motion/gaits/stride/records/inside.json)保留原生一级三角面定位。
- 内腿接住向心倾斜的躯干，外腿却按直线路径通过。内侧脚印留在原地，两侧大腿经过时挤在一起。
- 内膝随受力朝弯心调整，外腿在髋下沿稍长的弧线通过。权重在接重时渐强，到直路时回零，保留根、原脚印和内侧肘部让位。复看两种方向、两侧脚入弯的直角和折返。
- 第一遍留在动作层。仅叠加过弯修订，复看原交面位置及前后帧。M09 存档不动。

<a id="r135"></a>
### R135　雪团落点方格与遮住片粒的粉团

- 位置与原帧见 [466 再冻](../evidence/snow_frost/grid-before.jpg)、[472 飘雪](../evidence/snow_frost/puffs-before.jpg)。首版 `game/world_law/capabilities/loose_snow.gd` 约 244–263 行整份落入中心格，`game/art_kit/B_media/ice/ice_terrain_phase_v2.gdshader` 163–187、326–336 行在薄层直接截断，`game/art_kit/B_media/air/fines.gdshader` 33–53 行以整份截面计算粉尘消光。
- 同份雪在飞行时有宽度，落地时却丢失覆盖，融水继承了离散方印。细粉用全部存量产生厚烟，反而掩盖雪粒。
- 保持原 GLB 与载体分离。落地按足迹与支持格交叠分摊并守恒，表皮从实际厚度连续提取薄边。雪粒仍用不透明载体，独立透明细粉按离地和速度降权。白模先看雪层和撤粉后的雪片，再同机位撤风、撤热、检查再冻和零输入。
- 旧样本单独留档，沿已授权 S1–S3 原位修交接和可见响应，禁止删除、替换原模型或按检视组遮掩。

<a id="r136"></a>
### R136 · 浅水偏蓝、汽化穿洞与下坠的团雾

- **位置**　[477 原速](../evidence/snow_frost/cycle.mp4)及[四路](../evidence/snow_frost/snow.jpg)。退回时 `game/art_kit/B_media/matter/interface_optics.gdshaderinc` 232–294、`ice/ice_terrain_phase_v2.gdshader` 330–336、`air/suspension.gdshader` 50–69。物质域 `game/world_law/capabilities/quadrature/transport.hpp` 818–898、`front.hpp` 236–245、`parcel_quadrature.gd` 497–562、`thermal_plume.gd` 92–114、164–221。续 [R12](#r12--汽化与冷凝雾暂缓)。
- **原因**　浅光程已大幅混入蓝色绘制和固定反光。贴底平铺时三维压缩响应不足以填补干区，原片受热中心半径 12 cm 内约 1.49 kg 降至 33 g 后不恢复，撤冷仍如此。局部产汽去向没有反馈到液面。失热把整团浮力翻向下方，随后整团回液，噪声阈值压过真实密度和运动。
- **修法**　按真实光程与背景分离反光、透色和随流笔触。原生邻域根据支撑和水位变化移动持有质量与焓的份额。产汽读数供液面、沸泡与离面细节独立读取。悬浮与沉降分开，雾由已有体积重建，削弱噪声切割。逐件看白模和参考光，换底色、冷源、热端、风与障碍，核对撤项及中断。
- **留存**　[旧证据](../evidence/snow_frost/README.md)、输入 465–478 和原始素材保留作对照。仅按已授权 R1–R5 在原实现上修订，不覆盖旧片、不用表面填洞或针对机位改结果。

<a id="r137"></a>
### R137 · 薄水聚团、湿面盖底与柱边滞雪

- **位置**　[四个中间稿](../evidence/water_heat/rejected.jpg)。原生层 `game/world_law/capabilities/quadrature/` 的 `transport.hpp` 767–853、`material_cells.cpp` 191 附近、`air.hpp` 822–841。表现层 `game/art_kit/B_media/` 的 `matter/moving_interfaces.glsl` 488–556、`matter/interphase.gdshader` 118 附近、`ice/ice_terrain_phase_v2.gdshader` 325 附近、`droplets/boil_caps.gdshader` 24–57 和 `matter/interface_optics.gdshaderinc` 166–192。
- **原因**　边缘牵引过强时薄水内缩成珠，平铺叠层把采样间距留在静面上。湿区单独着色先后呈现蓝漆和白粉。柱边靠空气占格裁行程，实际在柱外的 13.084 g 雪可停到第 1180 步。初版沸泡下半球和宽亮环又让弱热看起来过强。
- **修法**　用支撑、水头差和邻近的自由边界约束原有份额，低速贴底才连续重建。湿面沿用原石纹与光照，按实际水、冰和雪分开改反射。落物沿已有障碍做真实扫掠和法向滑移，风压仍按原空气网格。沸泡只在有水的上界面露出，随真实出汽量控制纹路。换精度、底色、热量、柱位和风力，停热后继续观察，核对落雪没有悬停。
- **留存**　保留退回画面、原片与旧组输入。限 R1–R5 原位迭代，无定时消雪、换镜头修接触或给干区补色。

<a id="r138"></a>
### R138 · 厚水底沿分成两圈

- **位置**　[485、486 第 2 步白模与光程](../evidence/water_heat/rejected_depth.jpg)。`game/art_kit/B_media/matter/moving_interfaces.glsl` 386–391、487–499、554–566。
- **原因**　厚水外缘的局部水深也会很小。把这一圈切给薄层重建后，与上方体水的交界处会凹入，出现不应有的第二道沿。实色可透出地板，白模和光程更容易识别。
- **修法**　从原有邻域取竖向占据，区分独立薄水与较高水柱的底部。后者保留三维边界。复查同底面不同存量、空中与地面、换采样、局部蒸干。
- **留存**　保留上图和输入，不给厚水贴假边或修改物质存量。修订限于原界面重建。

<a id="r139"></a>
### R139 · 抬高视野后余雾缩成两团

- **位置**　[498 原稿与白模](../evidence/water_heat/rejected_cloud.jpg)第 159 至 248 步。`game/art_kit/A_carriers/matter/phase_volume.gd` 124–155、`B_media/air/suspension.gdshader` 44–83。原机位上边界外也会出现。
- **原因**　石棱两旁确有两路湿气，离开强剪切后伸长轴逐渐回零，等周支撑把少数高含水份额画成静止而过亮的圆斑。析水过程中同量凝水的光学覆盖也没有变化。
- **修法**　保留两路的实际中心和运动。用湿份、局部伸展和已混合的尺度估计失去浮升后的光学扩散，归一体积权重。聚成较大滴时逐渐减小单位质量的遮光，保留随动的稀薄边缘。对读不加笔触的体积和原速，复查近景、弱冷和吹过石棱，不写回失热与落点。
- **留存**　保留上图，同输入重放并对账。仅调整体积光学，禁止按高度、镜头、组号或停热时间清雾。

<a id="r140"></a>
### R140 · 雪床再冻露出十字形网格

- **位置**　[465–468 第 313 步](../evidence/water_heat/rejected_bed.jpg)与 [S1 原稿](../evidence/snow_frost/bed.jpg)。`game/art_kit/B_media/ice/ice_terrain_phase_v2.gdshader` 168–193、342–350。
- **原因**　16 厘米的存量格内先插值厚度、再做很快饱和的透光覆盖，把几个有厚冰的格子扩大到双线性足迹边缘。湿膜与冰的颜色修正后，露出的台阶更显眼。真实存量没有跨界流动。
- **修法**　分别从每格持有的水和再冻冰求光学覆盖，用归一化的邻近足迹重建。零存量区不能被视觉细节染色，雪、冰和湿膜不互借高度。对照 465–468、497 和 477 的白模、实色与逐步物质量。
- **留存**　保留上图，原温度、持有量、位置和作用范围不动。仅修地表显示。

<a id="os-torso-hair"></a>
### 旧海 · R09 体量分布与发尾

- **位置**　`tools/asset_pipeline/old_sea_world/c2/studio-finish/edits/R09.json` 第 3 行，`FemaleMage-C23-R09.blend` 编辑层 22、Hair_Nape / Rapids / Cascade 等。见[撤发图](../evidence/old_sea/world/c2/studio-finish/r09/plates/body.jpg)。
- **原因**　外侧投影集中，胸下弧过于齐整，放大局部导致胸廓与腋前缺少连贯过渡。旧过肩与背后发卷较短，随头与躯干直接蒙皮，跑停缺少独立余势。
- **重构**　在派生层重做胸前与侧下方截面，再改相邻体态。以 05 重排长卷，保留编发。分开检查轻量化、肩前贴合、转头和急停。
- **保留**　R08、R09、原动作包、33b 母版和原比较入口留作只读对照。新件独立送评，禁止回写原件。

<a id="os-skirt-drive"></a>
### 旧海 · 制衣试件跨步挤褶

- **位置**　[独立试件](../evidence/old_sea/world/workbench/tailoring/README.md)，`workbench/recipes/fixtures/hem.json` 末段 binding，`game/art_lab/old_sea/motion/wardrobe.gd` 的 _bind 与 _project。慢跑与收步的斜后视角。
- **原因**　环形下摆内外侧同受两腿的反向旋转牵拉。中心线上一个位移不能同时避开两个膝，风向把后侧推入身体，裙布在胯下扭成裤管。
- **重构**　独立的围度约束，以骨盆带动上沿，分高度在局部坐标取两腿的共同外包范围，按前后左右分别留量。相同动作和风重看，保留普通权重导出。
- **保留**　原三组纸样和第一轮画面不动。试件单独发布到新目录，不能把试件当人物版型。

<a id="os-dress-sketch"></a>
### 旧海 · 服装图的持杖侧与扣位

- **位置**　[袖初稿](../evidence/old_sea/world/c2/design/dress/studies/sleeves.png)左右两幅的右肩，[动作初稿](../evidence/old_sea/world/c2/design/dress/studies/stride.png)首列的右前臂与杆，第三列的拖尾。
- **原因**　局部绘画丢掉了身体左右关系，远侧肩扣移到了近侧。单张造型缺少对握位的限制，反向弯臂，飘起的后襟盖住了后腿真实范围。
- **重构**　按八向右侧图核对扣在远肩，用 05、步行、快跑、收步四个实帧定位相同的持杖手与杖轴。保留局部绘画和实帧两组证据。只在二维稿中修订，不反推手骨、接触或真实布形。
- **留存**　两张初稿留在 [C2.4 评图记录](../evidence/old_sea/world/c2/design/dress/README.md)，06A、08A 读独立修订稿，原件不作造型依据。待用户评议。

<a id="os-d01"></a>
### 旧海 · C2.5 内层贴合

- **位置**　[衣装 D01](../evidence/old_sea/world/c2/wardrobe/process.md)，`tools/asset_pipeline/old_sea_world/c2/wardrobe/atelier.py` 的 base_sheet、simple_sleeve、boot_style。781 背面肘和后腰、右侧足缘。
- **原因**　圆形截面跟随骨段，软组织与靴楦侧缘超出圆截面，肩部收领太早。
- **修订**　按真实检视衣的局部支撑面调整截面，保留肩颈延展、肘尖和鞋楦余量。再去 M10 查动作。后续层的局部压入按相同原则分析。
- **留存**　母版不动，本机保留首版工程与同机位图，另存修订，最终服装须独立送评。

### 旧海 · C2.5 腰头与长摆

- **位置**　[衣装 D02](../evidence/old_sea/world/c2/wardrobe/process.md) 的 781 正面与 B02 第 9 帧。制衣原件 atelier.py 的 base_sheet、pleated 以及动作台 wardrobe.gd 的 _wrap。
- **原因**　短衣下缘宽过裙腰，环形支撑按静止轴取高度，实际试身腰到地偏移随高度变化。整圈向一侧推使后靴穿出。
- **修订**　收起内衣至裙腰，按实测骨盆变换标定围线。分区让出膝和踝的行程，前后抬摆取决于实际伸展。对同一动作连看并保留旧输入。
- **留存**　母版、原试件、D02 与动作包独立不覆盖。仅对声明了试衣坐标的长摆启用。

### 旧海 · C2.5 第一轮搭片

- **位置**　[衣装 D04](../evidence/old_sea/world/c2/wardrobe/process.md) 的 laps、overpanels，下垂手侧与贯穿长摆的杖侧。
- **原因**　两片在腰缘同时外扩，内片波峰越过外片。长摆只从腿向外让，未留手与杆的内压通道。
- **修订**　从原内衣重排外扩高度，按切面收手侧，补软边接触，查多向走跑、换步与原试杆。
- **留存**　初版独立保留，变更仅用于当前穿衣副本。不得为一帧移动手骨。

### 旧海 · C2.5 肩披与发尾

- **位置**　[衣装 D05](../evidence/old_sea/world/c2/wardrobe/process.md)，atelier.py 的 stole、pin_face，781 正背与 M10 站立。
- **原因**　发束按未着衣的表面拟合，斜披的低谷贴回原腰带以内，扣与前褶高度重叠。
- **修订**　仅在服装副本按头颈以下的前后侧增加随衣形键，保留原骨组。压低领边，在右腰外保持回接连续，检查背面、撤发、回身和上臂活动。
- **留存**　R14 母版、发组与 D05 原件保留。

### 旧海 · C2.5 外襟手修

- **位置**　[衣装 D07](../evidence/old_sea/world/c2/wardrobe/history/D07.jpg) 的 atelier.py 中 overpanels.face 和 laps.half，781 左前和右侧，B02 前跨。
- **原因**　两层经向不同，内襟的长褶峰和外襟的斜褶谷相遇，髋侧内收进一步缩小间隙。
- **修订**　以实际穿着的内襟为支撑，按同高同方位的外缘给前襟增加余量，保留上口，复看走跑和静态侧面。
- **留存**　保留 D07 的裁片、落布、形变与工程。修订另存。

### 旧海 · C2.5 试穿包 D09

- **位置**　[试穿视频](../evidence/old_sea/world/c2/wardrobe/action/D09.mp4)，D09 对应 publish-before-sole.py 的 costume 和 motion/wardrobe.gd 的 _hem，快跑第 7–9 秒。
- **原因**　首轮通用减面使左右短靴各产生一对重复三角面。还原靴拓扑后可发布。初版运动把膝踝从骨轴到关节的全部位移加在已经有余量的裙围上，待机时也鼓出尖角。后足折起时靴底仍会切过侧后缘。
- **修订**　保留鞋底原网。根据膝踝与静态围量的差值逐段分配，离地后让后脚对更高位置的裙围有影响。按原速、慢放和相位比较，不改 M10。
- **留存**　保留失败参数、可打开的 D09、原随动代码和双视角视频。

<a id="dress-d10"></a>
### 旧海 · C2.5 穿衣白模 D10 整体退回

**用户退回整套造型。** [原始正侧背](../evidence/old_sea/world/c2/wardrobe/opening.jpg) · [运动](../evidence/old_sea/world/c2/wardrobe/walk.mp4) · [纸样](../evidence/old_sea/world/c2/wardrobe/details/paper.json) · [设计的牵拉与暗部](../evidence/old_sea/world/c2/design/dress/sheets/07.jpg)。白模已缺少布重、层次和清楚的支点。前胸像贴壳，后襟平，裙摆膝前尖、后侧抬平，袖随臂成块，靴和边口缺工艺。前几次局部修订不足以改变结论。

| 退回部分与当时位置 | 机制及证据边界 | 重构与反查 |
|---|---|---|
| 制版与落布 [atelier.py 80–102](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/atelier.py#L80)、179–196、277–290、801、855、1068 | 22 区用四边形，采样后另由 design 指定 XYZ。右袖同一边折线累计长由纸面约 569 mm 变成摆片约 1211 mm。11 件跑了短程求解，混合一步中前襟、披、袖只保留 5.6%、8.5%、7.9% 的求解位移。该系数不能代表最终真实度。 | 先查曲边、省量、实际弧长与针位，按纸面设原长。保留未混合的原解，换材质、布量、支点对照。若形体需靠整片拉回维持，退制版。 |
| 造型与发布 [atelier.py 295–330](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/atelier.py#L295)、[wardrobe.py 60 起](../../../tools/asset_pipeline/old_sea_world/workbench/studio/wardrobe.py#L60) | D07 把两套设计函数的差值存作 manual。等距波浪替代了牵拉与压缩细分。七件有厚度、六件回折，无滚边。自动减面无法决定转折走向。 | 保留分层高模、低网和单面代理。侧光看收褶、平静区和折根，撤掉饰边看剪影。白泥通过后才考虑不透明的布面、织边与独立金属分材质，禁止靠贴图或双面补洞。 |
| 变形与评议 [wardrobe.gd 原 225–274](../../../game/art_lab/old_sea/motion/wardrobe.gd#L225) 和 [D09–10](../evidence/old_sea/world/c2/wardrobe/process.md) | 三层共用环支撑，开口响应趋同。旧绑定拒绝修形网格。固定片段、交面数和可重建没有证明自由姿态与造型质量。 | 各层独立支撑，保留形态键，按姿势渐入。分别关修形、随动与接触看局部，查正反转、斜下与低角度。区分真实开口、压叠、外露和原动作问题。 |

**隔离**　[原工程](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/FemaleMage-D10.blend)、D00–10、历史录像与上游试件保持原位只作追溯。禁止拿 D10 修皮、替换母版或宣称签收。仅授权[工作台与独立试件](old_sea_workbench.md#dress-upgrade)。另获批准后才从 R14b 副本开始[新制衣](old_sea_character_production.md#dress-rebuild)。

<a id="dress-samples"></a>
### 旧海 · 第二轮独立试身的退回样本

适用范围为独立木架，与人物版分开。见[首轮落布、过渡版和改裁](../evidence/old_sea/world/workbench/tailoring/drape/past/history.jpg)。早期试件更改过支架和取景范围，不能拿轮廓大小推算收缩量。源配方保留在图片旁，旧落布工程留于本机 `.local/old_sea_workbench/drape/<轮次>/`。

| 故障位置和证据 | 形体病因 | 处理与复查 |
|---|---|---|
| [bias-e](../evidence/old_sea/world/workbench/tailoring/drape/past/bias-e.json) 与 [bias-llinen](../evidence/old_sea/world/workbench/tailoring/drape/past/bias-llinen.json) 的夹持片。见 [cutting.py 从 143 行](../../../tools/asset_pipeline/old_sea_world/workbench/studio/cutting.py#L143) | 直接拉挂缺少汇聚，强行收短又把布挤回横架背面。扣位与固定区错开。 | 按布长排折，预折后移动针区，错开横架，铜扣、扣座和夹口独立。换三种材料，侧后检查布与杆。局部拉伸仍待改善，不能把该针区直接移植到人肩。 |
| [split-e](../evidence/old_sea/world/workbench/tailoring/drape/past/split-e.json) 腰口和 [sleeve-e](../evidence/old_sea/world/workbench/tailoring/drape/past/sleeve-e.json) 袖衩。见 [cutting.py 从 204 行](../../../tools/asset_pipeline/old_sea_world/workbench/studio/cutting.py#L204) | 梯形片直接围成锥面，布料周向错配，初始剪切传到开口。腰环遮挡及固定端高度也不吻合。 | 按锥面展开裁扇片，复查纸面与落布边长、衩止、固定端和斜下剪影。两件分别留存改裁过程。 |
| 外层代理减面与 [split-t 后下方穿出](../evidence/old_sea/world/workbench/tailoring/drape/past/side.jpg)。见 [cloth_exchange.py 从 23 行](../../../tools/asset_pipeline/old_sea_world/workbench/studio/cloth_exchange.py#L23) 与 [cloth_surface.gd 从 59 行](../../../game/art_lab/old_sea/motion/cloth_surface.gd#L59) | 减面会产生反向重合三角。仅挡住木腿，或只对最近一个内层点做避让，都可能让旁边的褶峰越过外层。 | 发现重合即保护对应顶点并重新简化，边界环不匹配就中断。内外片各自运动，以内层同侧多点和腿部包络共同支撑。复核第 36 帧后下方及换脚、急停。开口和裙脚正常露内层。 |

**隔离范围**　以上各版只保留作失败对照。不接入角色工程，不覆盖原件。新试件采用不透明分区检视色，厚边有实体。局部检查中仍需关注斜披固定区、开袖高举时的折转与大步下摆。

<a id="dress-g02"></a>
### G01–02 局部试衣 · 中间版退修

位置前缀为仓库的 `.local/old_sea_characters/dress/g02/`，编号带 A、B 两套后缀。制作代码在 [g02](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/g02/README.md)。原解与高模、游戏面分开记录。只退回下列中间状态，用户尚未评议最终局部。

| 原件和定位 | 现象及成因 | 修订与反证 |
|---|---|---|
| p1A、p1B 的 S1.blend，p1A/lay_in.py 第 56、117、124 行 | [上沿低、肩臂脱开](../evidence/old_sea/world/c2/wardrobe/g02/history/cuts.jpg)。绕披引导与实际肩、腰深度不符，松量累积后靠短端承担拉伸，局部单边比到 1.66、1.72。 | 重排左肩针床、右腰短端和腋前固定区。按同姿态的侧向与前向实长复核，留原解。 |
| p2A、p2B 的 S1.blend，p2A/lay_in.py 第 56、130、137 行 | [下半袖鼓起](../evidence/old_sea/world/c2/wardrobe/g02/history/cutside.jpg)。短而宽的自由区在肘下挤成袋，B 袖局部拉伸比反升到 1.59。 | [第三裁](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/g02/garment.py#L80)收窄下角并延长自由边，回看原解和回折。腰部的个别边仍紧，不能宣称实裁合格。 |
| d1A、d1B 与 d2A、d2B 的 S4.blend，d1A/sculpt.py 第 36 行、d2A/sculpt.py 第 37 行 | [肩扣下的受力不清，肘下钝](../evidence/old_sea/world/c2/wardrobe/g02/history/profile.jpg)。固定是点位，缺乏压面，补了支撑后扣面又被遮。 | 先重设局部针床、内袢和扣面深度，再调肘下轮廓。换侧光看开口和扣下褶。 |
| d3A、d3B 的 S4.blend，d3A/supports.py 第 16 行，m1A/fit_motion.py 第 56、82 行 | [前发埋进厚褶，环过松](../evidence/old_sea/world/c2/wardrobe/g02/history/hair.jpg)。沿用裸检视衣发束净空，袖环半径没按握杆截面收紧。m1 无身体体积修正。 | 在副本加[可撤净空](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/g02/supports.py#L120)，缩内袢，恢复体积修正。d4、m2 的褶根仍偏平，后续 d5 重排分褶和肩下暗谷。 |
| m3A/motion/body.glb，m3A/fit_motion.py 第 25、114 行 | [第 212、231 帧肩后穿出](../evidence/old_sea/world/c2/wardrobe/g02/history/clearance.jpg)。肩带与上臂权重交接处不随肩峰体积变化，靠前臂屈曲修形不能补偿。 | [m4 袖山活动量](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/g02/fit_motion.py#L83)绑定上臂局部 Y 轴转动，原动作、相机和身体不变。复查右后与侧面，另看回臂退量和收步。 |

**隔离与停点**　以上原件都留在各自的 p、d、m 版本目录，m3 原片另在 m3-film。不得拿中间版替换母版或进入全身装配。[d5 和 m4](../evidence/old_sea/world/c2/wardrobe/g02/review.html)只供局部选型。长角后摆偏硬、短袢外露和代理未触发仍留在评议项。

<a id="dress-g10"></a>
### 旧海 · 全身试衣中退回的中间件

以下均相对 `.local/old_sea_characters/dress/g10/`。源、解与同帧影像分开保留。[制作记录](../evidence/old_sea/world/c2/wardrobe/g10/README.md)中只把重做后的版本交给人评议。原件原位隔离，禁止回写 R14b、Hair-M10 或 G02。

| 原件和定位 | 直观看到的问题与原因 | 重做及复核 |
|---|---|---|
| p1、p2 的 fold 和 lap 原解及 r1、r2 的 S1.blend，p1/draft.py 第 113 行、p2/draft.py 第 113、151 行 | 手指挂住侧角，撤出手部碰撞后外片又从内裙两侧同时起算。初始交叠使布面向不同方向弹开。 | p3 按穿着次序使用下层实际位置，先避开内裙再叠前片。手从外侧压入。留侧后与正面检视。 |
| d1/S4.blend 和 f1/full.blend，d1/pleats.py 第 122–137 行，f1/finish.py 第 86–109 行 | 各层独立修形后下片穿破外层，腰头离体，腰带被吞掉。 | d2 按内裙、内襟、反襟逐层求净空，再压收腰头，保留主褶和边口。对照腰侧和背后。 |
| m1/motion/body.glb，m1/finish.py 第 27、110 行靴底封口和趾权，m1/wardrobe.gd 第 135–168 行 | 走路杖穿前襟，收臂时左手陷进髋，抬脚能看到脚掌。原裙围按理想截面分开摆，外压后又被膝盖顶回。大底封口跨过趾关节，趾权过迟。 | 鞋底改横断面弯折，量原趾权后重绑。三层共用下摆支撑，按实裁外廓在腿部让位后检查杖和手。重看 96、237、250 帧及低角度与撤接触。 |
| m2/motion/body.glb 与 m2/wardrobe.gd 第 174–190 行 | 杖和左手显出，靴底闭合。但 187 和 250 帧把腰下的布压穿了，内层支撑没有在外压时保住。f3/full.blend 的左肩局部也被内衫顶出。 | 按腰头、髋、自由摆的余量限制内压，肩顶回到原体表复核。旧版和原因一起保留，分开看压入与反向穿出。 |
| m2/hip.gd 第 174–194 行与 d2/pleats.py 第 7 行 | 限制髋部位移后，斜侧仍露出内衣，第 96 帧尤明显。回量 920 mm 高度，内裙局部原本已经小于人体，活动代理无法既把手让出又恢复内侧净空。 | 停止试调同一处限幅，回到 781 的真实腿骨与髋部表面，重新确定内层下限。手、杖分开对待，保留斜侧复验。 |
| d3/S4.blend、f4/full.blend、m3/motion/body.glb，d3/pleats.py 第 24、60 行 | 左髋和肩顶净空改善，跑动中握杖侧仍有短段遮没。侧观反襟在腰下近 860 mm 高度离内裙约 85 mm，髋前像有硬凸台，牵拉线少。 | 从原解的轮廓层收回这段松量，保留膝上的活动空间，再分组处理折线。复查三种速度与左右斜面。 |
| m4/motion/body.glb，m4/finish.py 第 84 行与 m4/motion.py 第 112 行 | 体积补偿启用后，右后 141 帧能看见肘尖。衬衣只继承原体权重，原体另有屈曲和体积形态键。前几轮未开启体积补偿，正面没发现。 | 在发布副本按静止网格建立一次对应，贴袖用同一组动作权重恢复形态。复看肘后和抬腕。保留未传递的整段。 |
| m5/wardrobe.gd 第 174–195 行和 m5/motion/body.glb | 96 帧蓝裙上可见靴口亮点，222 帧小腿与裙相交，杖尾碰下摆。膝足中心插值漏掉小腿斜穿的实际位置，鞋帮比骨轴宽。 | 保留片中这两帧，低位支撑再看膝踝线段与靴口半径，检查另一侧和收步。 |

<a id="dress-g10-motion"></a>
### 旧海 C2.5 全身试衣 G10 的运行时裙摆退回

**2026-12-22，P07.07。** 用户指出裙摆像一整块板。旧档已记约第 297 帧侧观有折板感。此项直接否决动态交接。退回范围为现有下摆驱动及依赖它的全身运动结论，静态裁片、雕刻、靴、人体和原动作保持原档。对照[侧后图](../evidence/old_sea/world/c2/wardrobe/g10/hem.jpg)、[原片](../evidence/old_sea/world/c2/wardrobe/g10/motion.mp4)和[旧开关](../evidence/old_sea/world/c2/wardrobe/g10/switches.jpg)。

1. **定位**　源目录 `tools/asset_pipeline/old_sea_world/c2/wardrobe/g10/` 下 [draft.py 第 358 行](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/g10/draft.py#L358)负责定姿求形。[motion.py 第 174–195、209–227 行](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/g10/motion.py#L174)给腰下三片相同设置并复制给织线。检查本机 `.local/old_sea_characters/dress/g10/m5/motion/motion.json`，`extra.wardrobe` 只有 `items` 和 `obstacles`，无 `surfaces`。灰蓝内裙、左内襟、右反襟和对应三道织线的髋部配置与障碍物列表一致。[wardrobe.gd 第 232–236、295–315 行](../../../game/art_lab/old_sea/motion/wardrobe.gd#L295)在该条件下复用同组环。另查该文件第 44–145、174–215、337–395、526–567 行。
2. **原因**　定姿落布只给出静态褶形。运动时同一高度取双腿各方向让位范围，加一条分段随动链，再对手、杖和腿局部修正。9 层每层 12 个截面点不具备 108 份独立惯性，更没有三片各自的运动历史。于是局部接触带动整段，层间无法独立滑移和回落。此前为了压住 m1 的互穿回到[已在 D10 否决的共用支撑](#dress-d10)。原评审只查穿出改善和整体开关，遗漏了要求每层实际独立运动的反例。
3. **重构及反证**　先在[现有 F4、F5](old_sea_workbench.md#cloth-handoff)打通角色发布路径，比较同一输入下的离线连续参考、旧环和逐片代理。拆分固定区、自由边、可滑动接触和同片显示传递。删层、错映射和旧包均须显式识别。再按[下身优先](old_sea_character_production.md#dress-reset)单膝顶起、单角牵拉、换脚、反转、急停，原速对照 96、222、237、297、422、455 和 476 附近及未参与调整的输入。单侧受力仍整圈齐抬，直接退回。禁止用加大振幅、固定延时、按帧修形、改步幅、改镜头或补材质过关。
4. **隔离**　保留原目录下 d4、f5、m4、m5、原配置、片段和失败档。m5 只作对照，不覆盖父版或替换默认入口。新版在准予施工后从可编辑父版另存。没有复现原速下的改进与复开记录前，不得恢复动态交接状态。

<a id="dress-p08"></a>
### 旧海女法师 P03–08 的试件与整人返修

2026-12-22。本机试体在 `.local/old_sea_workbench/p03/`，人物版本在 `.local/old_sea_characters/dress/p08/`。各行保留原包或旧影像，修订在副本上做。文件行号指本轮存档或对应修复入口。

| 原件、定位 | 可见病因 | 重构、反证与隔离 |
|---|---|---|
| P03 的 [横杆试件](../evidence/old_sea/world/workbench/tailoring/p03/limit.jpg) 和 [肩挂](../evidence/old_sea/world/workbench/tailoring/p03/shoulder.jpg)，[接触投影第 424–447 行](../../../game/art_lab/old_sea/motion/cloth_surface.gd#L424) | 杆的初始段已经贯通裙体，单向投影无法恢复进入方向。腰挂参数换到上胸也未保证肩部贴合 | 先核穿着、挂点和初始净空，再做真实手杖由外压入和抽离，肩挂须按支点重新制版。两项保留为边界，不按人物通过 |
| r1/body.glb 和 r2/body.glb，[同帧第一排](../evidence/old_sea/world/c2/wardrobe/p08/faults.jpg)，[发布器第 124–141 行](../../../tools/asset_pipeline/old_sea_world/workbench/studio/panel_skin.py#L124) | 第一版只把首个材质面转到新支撑，包边留在原位置，迈步时有一条悬空的边 | 遍历每个材质面和列出的织线，以同片坐标重算权重。开口处分片，保留撤饰和 222 帧两版对照。r1、r2 只作接口档，不取作人物母版 |
| r7、r8 的 sculpt.py 与 cloth_surface.gd，见 [褶形第 15–55 行](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/p08/sculpt.py#L15) 和 [投影第 337–355、410–447 行](../../../game/art_lab/old_sea/motion/cloth_surface.gd#L337) | 腰口压住外襟后，硬褶随髋抬，搭接处金线串层，转向时杆附近闪蓝。只对每层作独立外推会压穿内层 | 回定姿收隐折、修前后片间距。分开下层与搭襟相邻区，按掌和杆的压入方向让位。保留旧档，复核 222、297 和侧后 32 向，不用换步幅掩盖 |
| r12/paint.py 第 43 行，[当前第 47–53 行](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/p08/paint.py#L47)，[唇部近看](../evidence/old_sea/world/c2/wardrobe/p08/colour-pass.jpg) | 唇色中心取高 1.5041 m，实际唇缝约 1.498 m，色带错位改变了口型观感 | 依静止面的唇缝和唇角重新定位着色，原脸只读。保留 r12、r13 及撤色近景，新头必须重新定位 |
| 坡阶第一版 [反向与脚跟图](../evidence/old_sea/world/c2/wardrobe/p08/review.jpg)，[dress_pose.gd 第 21–44、137–175 行](../../../game/art_lab/old_sea/motion/dress_pose.gd#L21) | Blender 正 Y 到 glTF 负 Z 的换轴使网格和行走剖面相反。踝点高度单独对地也会在跨级时埋趾 | 以同一组断面建可见网格，校正朝向。分别取脚跟、趾端及踏步边缘，往返复看。保留正反向对照，台阶边缘滑移待复核，不外推到任意地面 |
| first-light/move.mp4 与同目录 cloth_surface.gd、drag.gd、heel.gd、crown.gd、shear.gd。[靴底第 554–566 行](../../../game/art_lab/old_sea/motion/wardrobe.gd#L554)，[逐片第 326–345、397–423 行](../../../game/art_lab/old_sea/motion/cloth_surface.gd#L397) | 只取踝到趾骨漏掉鞋底外伸。补覆盖后，受压内片仍能切向越过相邻衣边。第 224 帧的后跟和金边先后穿出 | 加入实际鞋跟至趾端的接触范围，仅受压时限制跨层滑移。保留[三次调整和 223 帧残留](../evidence/old_sea/world/c2/wardrobe/p08/heel.jpg)。下一次先区分织线、边厚或外片对应，查相邻姿势及换向再决定是否改裁量。禁止按帧抹点。first-light 与 delivery 分存，未获审美签收不替换旧档 |

<a id="dress-form-return"></a>
### 旧海女法师 · 05 定姿全套试样退修

**2026-12-23 · L00 只作技术反例。** [装配源](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/form/assemble.py#L37)的 `load_master` 初稿只改了练习杆可见性。实际 `05 · axis    ⌀21.369` 自带 `hide_render` 和 `hide_viewport` 动画。781 重开时渲染重新启用练习杆，原杆与正式杖同轴，视口却仍只显示一件。禁止把 L00 当母版。保留在 `.local/old_sea_characters/dress/form/attempts/versions/L00/`。后续从 R14b 重新取轴，在副本中解除旧杆的场景链接，控制器保留原件引用，按原脚点与轴放正式 Staff。重开检视必须只有一件杖，原动作、源文件和握点不动。详见[第一次看样](../evidence/old_sea/world/c2/wardrobe/form/README.md)。

**同批整身控制网退修。** [试改索引与四面原图](../evidence/old_sea/world/c2/wardrobe/form/history.md#changes)按当时的来源和部件定位。小写编号指 `.local/old_sea_characters/dress/form/working/studies/<编号>/study.json` 第 1 行的 `pieces[id]`，保留当时检到的交叠和[完整源件包](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/form/studies.tar.xz)。大写编号指同批工作台完整版本。以下都是定姿造型阶段的问题。

| 定位 | 回穿或失形的原因 | 另版处理和复查 |
|---|---|---|
| f01–03 的 A1–3、B1、D1–2，c02–04、c06–07 的 C1–6 和 D1–3 | 足、臂、髋沿不同曲线取样，局部直连会切过皮肤和相邻回边。束腰三层独立围合后内外顺序互换 | 重放鞋头、腰口和折回行。L02 至 L04 按固定顺序逐层撤件，检查左手和腰前剖面。后查到的内袖自身折返由 L08 另改 |
| e01 前披 E1，b01–04 肩后 F1、F2 | 正面沿肩扣起线，背面先沿发束让位。单看两幅投影看不到同一高度的衣面互穿 | 回到真实肩坡，重排肩领和两披交接，区分右腰收点与自由角。L05、L06 加发和撤发复看 |
| g01–05、g07–08。尤其 [L07 的 G1](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/form/nets/L07.json#L26) 与其引用的 [A1](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/form/nets/L02.json#L9)、[F2](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/form/nets/L06.json#L135) | 左袖沿外缘绕臂，在肩后和下角倒折。补查非邻接面后同时发现底衫肘后和短披有回穿。只查不同物件会漏掉这些问题 | L07 保留为退修，L08 重排三件的内外行、肘窝和髋外叠口。在二级面加回临时薄边，分开查自交和异件交叠 |
| r01–04 的 G2、F2、A1、C5，s01–02 的 C4、C5、E1、F1、G1、G2，t01 的 F1，u01 的 G2 | 右肘弯折使袖头顶上肩后短片。照单张投影收轮廓时，背披在约 1103、499 mm 处、袖口在 825–975 mm 处出现折返。u03 左开袖在斜后还留下尖角 | 保存[L09 初合](../evidence/old_sea/world/c2/wardrobe/form/design/L09-notes.jpg)和 [L11 两袖](../evidence/old_sea/world/c2/wardrobe/form/design/L11-notes.jpg)批注对应的改前版，拆开处理高回边、肩袖和背披。L12 重排两袖控制行，复看斜后、低角及转台。225° 的袖披叠影仍留给用户判断 |

**隔离条件。** 各次退修副本、原网和画面不覆盖、不删除，不作为正式纸样或可动衣装。L12 另存送评，保留原头身、握杖和站位。只验证第 781 帧的立体穿法，不能据此撤销 P08 和 G10 的退回。未经用户确认和新派工，不替换旧运行包。

<a id="dress-p08-cut"></a>
### 旧海女法师 P08 整套穿着退回

2026-12-23。用户指出款式、厚重感、衣料和头发与原设不符。[对照与撤项](../evidence/old_sea/world/c2/wardrobe/p08/inspection/README.md)复现了制版和运行两阶段的问题。此前仅追查 G10 共环和 P08 穿层，遗漏了 P07.05 已列出的髋前硬台。下列判断限定到女版全身组合。处理方案待派工。

| 定位及反例 | 病因 | 重开位置和可见验收 |
|---|---|---|
| G02 第三裁与 G03–05 的 [draft.py 第 57–156 行](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/g10/draft.py#L57)、[第 249–269 行](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/g10/draft.py#L249) · [背面](../evidence/old_sea/world/c2/wardrobe/p08/inspection/cut-back.jpg) · [正面](../evidence/old_sea/world/c2/wardrobe/p08/inspection/cut-front.jpg) | 局部前披收窄成尖角，袖底变窄。背披在腰内结束，扇形双襟绕髋，对下层取外包络。上下边没有连续斜落，腰带横露，前开口扩大，背后成方片。肩扣和金线对上不能证明款式对上 | P07.02 对照 C0 和 C2.4 的 01、04、05，先在同一全身图逐条追踪可见布边、收量处和内外次序。P07.04 试挂完整背斜线、错层下襟及肘后开角。无花纹的正背、两侧和斜后都要认出窄蓝缝、局部露腰和自由角，撤一层能指出边属于哪片 |
| 本机 `g10/d4/lap.npz`、[pleats.py 第 132–204 行](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/g10/pleats.py#L132)、[第 280–332 行](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/g10/pleats.py#L280)、[sculpt.py 第 21–48 行](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/p08/sculpt.py#L21) · [主褶前后](../evidence/old_sea/world/c2/wardrobe/p08/inspection/s2-s4.jpg) | 整理轮廓后沿径向叠加大褶，又对下层外扩避让。近腹的峰抬高，缺少相称的内折。S2 到 S3 右反襟在 860 mm 截面最前缘前移约 57.5 mm。雕边和后期小幅修形延续了错误轮廓 | P07.05 退回 P07.04。先从纸样余量、腰口收褶和真实支点求垂落，保留内折、重叠和悬空区。再塑主褶，比较原解、整形和主褶的同侧剪影。保持人体、腰带和左襟，单撤右襟。无支点的凸台复现即停 |
| P08 `delivery/player/body.glb`、[三片配置](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/p08/layers.json#L9)、[cloth_surface.gd 第 314–356 行](../../../game/art_lab/old_sea/motion/cloth_surface.gd#L314)及[第 367–423 行](../../../game/art_lab/old_sea/motion/cloth_surface.gd#L367) · [静息对照](../evidence/old_sea/world/c2/wardrobe/p08/inspection/sash.jpg) | 三片都有独立支撑，但静止目标包含外推，层间与腿部预留叠加。回复力维持定姿的褶峰。A01 开随动时同截面右反襟前后又各外移约 20、52 mm | 造型成立后回 P04 逐片静置。校准参考形、局部接触厚度和卸力后的自由下垂，检验无风静息、抬单膝、跑停、换向。禁止用关闭碰撞、缩身体或换镜头掩饰 |
| [paint.py 第 69–147 行](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/p08/paint.py#L69)、[调色第 9–34 行](../../../game/art_lab/old_sea/motion/old_sea_palette.gd#L9)、[着色第 43–55 行](../../../game/art_lab/old_sea/motion/old_sea_paint.gdshader#L43)及[第 90–121 行](../../../game/art_lab/old_sea/motion/old_sea_paint.gdshader#L90) · [撤布图](../evidence/old_sea/world/c2/wardrobe/p08/inspection/textile.jpg) | 织纹、残差法线和金线已加载。浅色布面使用相近的粗糙度和同型掠射高光。大块明暗跟着鼓起的面走，袖、披、衬之间薄厚不清 | P08.02 先验全身白模。再回 P08.06 区分披布、内裙、绉带和绣线，按纱向和主次褶组织笔触、粗糙度及背光响应。撤金线换侧光、逆光，近景和跟随距离都需分出材料和层次 |
| [发束截面与纹理第 15–43 行](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/p08/locks.py#L15)、[发束约束第 108–154 行](../../../game/art_lab/old_sea/motion/locks.gd#L108)、[披袖分配第 129–173 行](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/g10/motion.py#L129)、[开袖第 570–614 行](../../../game/art_lab/old_sea/motion/wardrobe.gd#L570) · [发型](../evidence/old_sea/world/c2/wardrobe/p08/inspection/hair-close.jpg) · [侧风](../evidence/old_sea/world/c2/wardrobe/p08/inspection/gust.mp4) | 发根和大束过实，粗束内多是平行纹理。发梢、袖角和下襟有局部随动，披片只有骨骼带动，发束不读取移动披面。两个检视风开关各自工作 | 先保留编发锚点，重分松束、空隙、发梢与受光。再让发梢、自由披角、袖和裙读取同一局部相对风，各自滞后、避让和回落。正反风、急停、转身及无风复看，发根和腰带应稳定 |

**隔离与交接。** 保留 C0、C2.4、原头身、05、原动作、法杖、G02 局部比较、G10 各版和 `.local/old_sea_characters/dress/p08/delivery/` 全包。P07.04–05 的本次整衣结果、P08.02 整体穿着和 P08.06 衣发外观作反例。保留其他独立件的原记录。未经授权不替换、删除或用作后续角色的成衣母版。分件显隐与真正换装的差别见[加载第 36–78 行](../../../game/art_lab/old_sea/motion/stage.gd#L36)、[装配校验第 226–259 行](../../../game/art_lab/old_sea/motion/wardrobe.gd#L226)。将来验换装时，应让同一人体和动作连续换回原套，核对附属织线、挂点、材质、遮挡与碰撞随套装一起卸载和恢复。

<a id="dress-stride-return"></a>
## L12 制版与运动白模退修 · 2026-12-23

本机位置相对 `.local/old_sea_characters/dress/stride/`。获准的 [L12](../evidence/old_sea/world/c2/wardrobe/form/README.md) 保持原样。下列试片、日志、解算参数和同机位反例原位保留，禁止用失效件接下游。重开过程跟随[第二次看样](../evidence/old_sea/world/c2/wardrobe/stride/README.md)记录。

| 精确位置 | 判退依据 | 回退及核对 |
|---|---|---|
| `01-cut/B1.npz` 缝点 192 / 4109、`issues/02-B1.log`、[落布入口](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/stride/fall.py#L75) | 两侧各 957 mm，摆片重合。左髋上方与垂臂间隙不够，解开临时固定后弹簧缝被分开 25.4 mm。工作台拒存，不把裂缝事后焊死 | 回 2.1 校腰线、手与躯干之间的布量，分别让开身体和手臂。保留两条真实配边。原料、受力、解算后缝长和张口再核 |
| `02-solo/G1.npz`、`G2.npz`、`stills/solo-probe/270.png`、[共版与摆片](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/stride/lay.py#L50) | 直接按参数格对应两侧屈肘与垂臂，右袖局部初长偏大，移去临时固定后肘际挤成乱褶，左后角卷起。背披单片与短披未经叠穿仍相交 | 保留共版，重新按纸面尺度分配折量、从臂袢向后让出宽面。复落单片再按层穿着，看两袖、后角和背披自由边。不得用调材质掩盖 |
| `03-single/B1.npz`、`04-light/B1.npz`、`stills/soloB/0.png` 对 `stills/lightB/0.png` | 侧缝已合，长时保留缝合弹簧和相邻重复自由度，缝侧下缘外翻，变薄加剧。两片尚有重叠自碰，不能以缝合间隙小判定垂落成立 | 先沿配边收针，在工作台完成合缝与纸样映射后，再让共边网格独立垂落。复看前后宽度、近侧内折、前臂下方和摆底，若仍外翻则回到摆量和归拢方式 |
| `05-release/B1.npz` 的 `joined`、`fitted` 和 `stills/releaseB/0.png` | 撤去缝合弹簧后，左下角仍外扯，手指下有干涉。先前将余量直接加在已有起伏的截面上，侧缝落在深折，过长的横向余量向两侧拔出。缝合方式不足以解释整体外撑 | 停止调缝合力。回到 2.1 重新按平滑的腰髋和折后弧长配布，把腰、髋、摆三处松量分开。相同最窄手距与腰位，先看内裙单穿，同侧静止后再查跑步开量 |
| `08-stack/D1.npz` 至 `D3.npz`、`C5.npz`、`stills/raw8-off/0.png`、`stills/raw8/225.png` | 腰头逐件向上碰到已穿衣层的开放边，反襟向上翻，腰带面局部拉长逾一半，前缘破碎。持杖袖按左右屈肘轮廓平均下来，下角变圆。胸前靠腋下一边悬空 | 回 2.1 共用一条实量腰头，单独裁入褶、叠放和交叉带。按 06A 的折角重新画袖底，调整暗袢到前臂中部，检查侧面、掌边、前后对角和松手下垂。保持同一张袖样 |
| `10-wrap/C3.npz` 的开边点 65、`stills/raw10/45.png` 和 `stills/raw10/90.png`、`10-wrap/D2.npz` | 里襟先越过小指的内侧，后穿的短片被夹在指缝外。松开后自由角从约 624 mm 卷至 705 mm，像一个兜。腰封下沿的三个内层在转交处尚未收住，反缠侧局部伸长过大 | 从手内侧穿过两片，摆片时用原掌和指腹内侧约束穿入方向。放手后只留真实手指和下层布作碰撞。腰头接缝按实际带宽调整，两层缠带再穿。侧、前斜和撤袖后核对 |
| `motion/M01` 的 `fabric.B1`、`runs/P03b/0-0000.jpg`、`1-0222.jpg` 与 `1-0296.jpg`、[旧通用响应](../../../game/art_lab/old_sea/motion/cloth_surface.gd#L288) | 仍用髋周径向推力和固定静息预留。前臂外侧约束在窄髋间把裙面推过人体，跨步时后靴和膝侧穿出，褶的光影与大转角脱节 | 原样本及共享代码保留。用同一 B1 和原控制器，按实量支点、腿对衣面的局部触压与卸力求位移，再用相邻支撑的方向带动法线。撤随动、单侧抬腿、原速连续起停和转向复核 |
| `runs/swing1/0-0222.jpg`、`1-0225.jpg`、`2-0096.jpg`，`stages/swing1/rehearsal.gd` 第 67–106、165–190 行 | 位移按当前高度反查小腿，后跟抬到比膝高时同一条线上没有单一解，造成后缘折回。侧向收束过早，大腿穿出。支点只平移，折起的褶面仍带着静止的法线 | 沿纸面布长找腰到膝、踝的切线和卸力点，保留近腿受力与远腿垂落的差别。用相邻支点的局部方向重建翻转。暂留内裙独穿，复查 96、222–226 与 296 的正、侧、低后角 |
| `runs/swing2/1-0066.jpg`、`1-0144.jpg`、`1-0216.jpg`、`stages/swing2/rehearsal.gd` 的 `arc` 与 `drive_lining` | 修掉后缘的回折，但按靴的整段横距弯曲，忽略了裙面原来已有的纵深和两腿之间的松量。下摆像撑起来的帐篷。侧髋近腿仍有穿点 | 以实际踝、靴和裙身的余量重算受力段。贴腿点随腿，后侧离开后逐渐回落。用实际骨骼和褶面还原最窄路径，检查小步、跨步、脚交叉与进弯 |
| `runs/swing3/2-0144.jpg`、`0-0237.jpg`、`stages/swing3/rehearsal.gd` 的 `clear_thigh` 与 `drive_lining` | 回收整段横距后进弯的后靴从褶谷穿出，靴跟尚未离开，后缘先垂下。原侧向约束只管大腿，膝外侧、小腿肚与靴的方向都没有对应接触面 | 停止仅调角度，回 2.4 由 05 原身、靴形和支撑边建立分段近场接触。按自由边长度分配卸力，实查脚踝上抬经过的空间。后缘和脚掌下缘同时看，不能遮掉靴或身体 |
| `runs/swing4/1-0225.jpg`、`2-0296.jpg`、`stages/swing4/rehearsal.gd` 的 `arc`、`body_press`、`staff_press` | 分段接触使踝能退出，但高后踢时各褶到达切点后突然改成竖直，侧边有一道硬折。转向时固定杖侧预留比实测杖和右髋的间距还大，反而将内裙压进髋部 | 让反折长度随承重和卸力连续变化，按裁片邻接关系分摊切向伸长。复查杖身真实直径，局部压缩搭叠余量。用同侧转向和低后角复看 |
| `runs/hitch5/0-0082.jpg`、`1-0086.jpg`、`2-0100.jpg` 与 `runs/swing5/skeleton.dat` 在 58、82、102、434 的原支撑。`stages/swing5/rehearsal.gd` 的 `body_press`、`staff_press` | 已能退出靴跟，但从左斜后撤回普通步行时，小腿向外跨过原褶谷，最近点的方向可能已经朝内。前臂是反向的外部接触。按点检查细杖也漏掉插值区间的穿过 | 按 05 近侧小腿和踝的真实横移先带走同侧褶谷，再约束厚度。手侧从外朝内约束，杖约束随可用间隙收窄。将这几段补作常规对照，保留逐帧支撑记录 |
| `runs/swing6/1-0100.jpg`、`1-0434.jpg`、`stages/swing6/rehearsal.gd` 的 `staff_press`、`motion/M01` 内裙顶点 21924 与 21987 | 空手侧不再大面积穿出，但持杖侧仍有明显亮蓝缺口。查回支撑，最窄处两支点沿前后相距约 106 mm，转姿后超过 290 mm。谷底与棱线共用位移，向内推棱线也把谷底推穿 | 停止加大碰撞量，回查 2.4 蒙皮采样。沿同一落布面重布支撑，补足深褶，用该折的两个方向传压力，窄隙内允许折叠幅度减少。先对 05、同侧换脚和收步，再复看整段 |
| `runs/swing7/0-0082.jpg`、`stages/swing7/rehearsal.gd` 的 `body_press` 与 `palm_press` | 重布支撑后杖侧已连续，另一侧膝上仍有一小段穿褶。快跑空手侧在髋旁的实测最近间隙仅约 2 mm，按腕厚单向内推会推入身体 | 膝上受压方向按胫股交界补足。用髋外侧界限和手内侧共同限制薄片，半步、回摆及停步确认原始髋位和手型。保留同侧证据，不更改步幅 |
| `runs/loose1/3-0096.jpg`、`3-0220.jpg`、`1-0296.jpg` 和 `stages/loose1/rehearsal.gd` | 左内襟和内裙均只对腿响应，两张独立网格不会自动相互承托。迈腿时髋侧露出下层，后片被内裙长褶穿过 | 以已经走过原速的内裙为底，从实际支点变形取得邻近布面的倾斜与压力。外片各有速度，允许离开、压紧和切向滑移。先对原始叠穿再检查撤项 |
| `runs/carry1/3-0082.jpg`、`runs/double1/3-0220.jpg`、`stages/double1/rehearsal.gd` 的 `link_support` 及右反襟点 6413 | 传递了下层的转向，但髋部邻点受力差导致左襟侧缘露出内裙。背部叠边只受最外邻点支配，卸力时尖角张过头。细杖从八支撑插值间短暂穿入右反襟 | 压力覆盖整组参与插值的局部折面，叠边用受压差及与下层的原始间隙约束。前口开量服从脚步。继续交出无外襟、单襟和两片齐穿的同帧对照 |
| `runs/double2/1-0102.jpg`、`3-0220.jpg`、`stages/double2/rehearsal.gd` 的 `staff_press` | 杖杆本身已经在反襟外，压力却只加宽了反襟的受力区。内裙褶峰在杖两边短暂越过外面，形成蓝点。后腰上缘仍有小擦点 | 让杆接触和褶峰收束按同一覆盖域由外向内传递，保留各片实际厚度差与离开时的速度。腰封里的小擦点保留原解，到 S2 和嵌入边一起收顺 |
| `runs/outer1id/1-0102.jpg`、`0-0296.jpg`、`1-0434.jpg`、`stages/outer1/rehearsal.gd` 的 `train`。同解白泥见 `runs/outer1` | 短披、上襟、回片递归继承下层的完整位移和惯性，每多一层就再延迟一次。收步时前缘超出内裙约 114 mm，像一个鼓包。杖压处反襟盖到上襟外面 | 回到第一层受力，外片从同一处实际运动取得支点，按实际邻接片附加单向接触。回撤时各自结算一次余势。杖对多层按可用间隙压缩，检查相邻片和撤掉短片的同帧对照 |
| `runs/outer2/1-0222.jpg`、`3-0220.jpg`、`1-0434.jpg`，`stages/outer2/rehearsal.gd` 的 `train` | 消除了多数透色，仍没有 C2.4 08A 要的前膝和身后长角。只加左右拉量，反襟斜搭变成横向鼓出的圆片，未沿底布真正滑行。杖尾还有细小擦碰 | 回查开口在原始裁片上的路径。把从前向侧、再向后的可滑区域注册到内裙实解的邻近面，惯性决定滑动量。改换急停和步幅，核实松开、止动、层间先后及原地归零 |
| `runs/slide1/1-0219.jpg`、`1-0225.jpg`、`3-0237.jpg` 与 `stages/slide1/rehearsal.gd` | 前襟已能绕过前膝，但身后褶线在小腿上方突然拐折，前摆仍像一堵竖面。按折后位置求局部方向，会把一条经线错误分配到相邻两腿。还要检查收步与杆侧 | 以真实裁片索引恢复合缝前的经向，以原靴为下限，未承压的经线可随移动向后拖。撤掉前襟、换起脚并重看侧角的斜走向、鞋口、转向和松驰 |
| `runs/slide2/1-0220.jpg`、`1-0225.jpg`、`3-0225.jpg`、`stages/slide2/rehearsal.gd` 的 `drive_lining` | 经向已一致，前下缘的向后拖量却超过了高抬小腿到前膝的间隙，足跟已经通过时仍能把布拉进胫骨，造成反向鼓起。右侧收步的窄缝还会擦到腿 | 回当前胫骨线取下界。拖曳只用实际剩余间隙，把前角收低一部分。下摆离地由接触、承重和前进引起。杆侧按小腿与杆两头校距 |
| `runs/slide3/1-0434.jpg` 与 `stages/slide3/rehearsal.gd` 的 `staff_press`，B1 的 22671 顶点 | 侧面前膝已连续。收步时内层仍有一道暗褶被杖杆的宽受力域压进右小腿。杆离问题点约 66 mm，实际紧贴的地方在折面另一端。静息时受力范围还扫过一条空褶 | 受压时同时检查小腿及杆在相同高度的可用宽度，离杆中心线越远越早松开。收住过宽的静息受压域。复看杖侧低角、原地落定和内裙单穿 |
| `runs/slide4/1-0434.jpg`、`stages/slide4/rehearsal.gd` 的 `staff_press` | 内裙让得过早，谷底回到小腿外侧，但反襟、上襟仍按窄槽走，收步时绽出蓝色缺口。静息时杆在外侧约 50 mm，并没有触布，仍有邻点吃到压力 | 回查多层交接。让共同接触区由同一根杆与同一条腿决定，按各片离外侧的次序分配间隙。杆与腿回到无荷载位置后，宽受力区一并撤掉，保留实际接触 |
| `runs/slide5/1-0432.jpg`、`1-0296.jpg` 和 `stages/slide5/rehearsal.gd` 的 `train` | 杆侧内裙和小腿间隙已恢复，但 C4 仍在 C2 下方漏一小片。对照两片在同一杆横截面的实际位置，受压处 C4 约 20 至 22 mm，C2 约 19 mm，两层顺序会反过来 | 停止只改内外推量。回查受压区的宽度、外片剩余松量与层序。仅在实际近接时让两片共享承压的切平面，离杆后释放。复核提杖转向和收步 |
| `runs/mantle1/0-0220.jpg`、`2-0225.jpg` 与 `stages/mantle1/rehearsal.gd` 的 `bodice`、`drape`，`runs/stride1/0-0436.jpg` | 背长披已跨过腰封，前披左胸处出现灰点，背上小片和长片交界露线。胸廓与锁骨之间按高度混合，不足以还原底衫在转肩时的位移。收步时右上襟也有细小透色 | 保留 S1 顶点和同方向整段。前披用底衫实际骨权重和胸廓变形带动，肩扣与下角分别保留。借 S2 查前胸、腰口、背披边及右上襟的实际叠放余量，重穿再看 |
| `12-hand/F1.npz`、`G2.npz`、`C5.npz`、`stills/S1/180.png` 与 `270.png`、`runs/early/1-0144.jpg`、`stages/early/rehearsal.gd` 的 `sleeve` | 原解在背披离开后腰、肘窝与受压腰襟处留下孤立的折点。反弯肘时，袖窿的布和肘后自由角跟转接近，横折突出。原解没有主动造型，不能把这些压点当成主褶，部分切边也尚参差 | S2 将肩、前臂里袢和后角分别展开，贴回受压点，保持放量方向，修顺自由边。S3 仅沿受力线分峰谷。再按原节奏穿回肩、袖、背披与发，复拍前侧、后侧、收步和提杖，退回点保留在 S1 |
| `16-soft/G1.npz` 的里袢点 175–178、`stills/16-soft/0.png`、`stills/16-soft-off/90.png`、`stages/16-soft/shape.py` 的 `ease` | 袢点保留在约 995 mm，相邻自由边一次上提接近 20 mm，空手袖口出现缺口。髋部、前襟与背回片的边在收顺时局部越过下层。只约束采样顶点到最近三角面的距离，漏过了下层的裁片边 | 以纸面到袢点的距离渐变收放量，保持口门两端光顺。按原解的穿入次序处理侧向挤压，增加三角面相交后的反向间隙和侧缘复查。撤袖、撤发、复查掖入处和开口 |
| `18-fold/G1.npz`、`G2.npz`、`F1.npz`、`stills/18-fold/225.png`，`stages/18-fold/pleat_lines.py` 的 `LINES` | 两袖横向堆了三排近似等距的峰，像塞入填充物。抬手点向下的张力没有延续到自由边。披片的峰在肩缝内提前到达，左袖与披片形成最长约 11 mm 的穿合 | 把起褶点拉回扣与袢，两处短压褶留在屈肘处，余量沿经线向下放开，峰形沿重力错开。肩缝经过之后再出现披片主峰，重检 225°、肩顶及两侧 |
| `19-drop/C4.npz` 的左界约 x=−218、z=428–519，`stills/19-drop/270.png` 与 `stages/19-drop/pleat_lines.py` 的 `linework` | 持杖袖的长褶能顺肘向下，但到自由边全部消失，前斜披的峰仍像平行软管。肩顶已恢复到接合边范围。右上襟在反面分峰时与反襟一处相交，检查上层顶点时都还在外侧 | 改为肩扣聚拢、腰袢下释放的主线，区分压褶和垂褶的起止。让部分主峰走到自由边，分散袖尖布量。针对下层尖峰从三角面中央穿过的情形，增加反向接触检查 |
| `runs/rewear1/0-0237.jpg`、`2-0000.jpg`、`3-0228.jpg` 和 `stages/rewear1/rehearsal.gd` 的 `sleeve`、`train`、`staff_press`。20-sweep 运动网格 C1 顶点 831 | 主褶重穿时，小臂抬高会把空手袖内侧折回自身，静息的短肩披穿过持杖袖后。左内襟沿内裙滑过时，衣片目标跑到下一道褶谷内，背披尖另有回片、上襟的交叉。快速转向处的上襟和杖杆也有几毫米交叉 | 暂停修改 S3，回查 2.4 受力。用上臂和小臂的实际开角调节里袢附近布长，将肘前剩余布让向袖外，袖鞍背边仍属于肩。按底褶的实际倾角、披下活动面和杖径处理压力，腰封里不接受自由边滑移。分层复核并留最难的交接 |
| `runs/rewear2/3-0144.jpg`、`3-0216.jpg`、`1-0225.jpg`、`2-0235.jpg` 与 `stages/rewear2/rehearsal.gd` 的 `drive_lining`、`crook`、`glide` | 后跟举高时，内裙把踝高传给整条相邻布纹，退出太迟，C2.4/08a 的长角和露靴被压成一个团。G1 肘内折回到片内。C1 已遮住下方一处尖峰，但随 C3 滑到另一侧，F1 没有接到活动的 C4 和 C6 | 停止叠加各片的固定间距。回到内裙看腿部扫过和后跟真正出边的先后，在实裁网格上取同布纹的袖口和后鞍，引入运动中的下层包络。按原镜头重新穿回。保留本次穿法和分色原照 |
| `runs/instep1/0-0224.jpg`、`1-0216.jpg` 和 `stages/instep1/rehearsal.gd` 的 `drive_lining` | 后跟已经能从边下退出，但最高点附近的纵褶压成一串横折，裙面前下方仍像被脚尖拉着。前侧用鞋尖最远位置同时约束膝以下全长，后侧用踝的高度压短原垂长 | 保留能露出后靴的接触弧，余量沿脚跟上方往后放，近脚低处随小腿和实际接触让开。减去悬空处的脚尖强制位移，侧下角受行进阻力拖向身后。单穿复查前胫和后靴 |
| `runs/instep2/1-0222.jpg` 与 `stages/instep2/rehearsal.gd` 的 `body_press`。左侧小腿外沿约 y=422–550 mm | 后边放长、前摆卸力后，前膝外下方的内褶向后错过支撑，窄褶谷穿过了距胫骨外缘约一厘米的区域 | 保持后侧释放。在胫骨扫过的切面查净宽，按腿侧和实际小腿倾角处置，手杖侧仍受杖身限制。保留前脚落地视图 |
| `runs/rewear3/1-0225.jpg`、`3-0235.jpg` 和 `stages/rewear3/bind.py` 的 `slip_map`，`stages/rewear3/rehearsal.gd` 的 `train` | 内裙单穿能露后靴，但外襟侧缝随前襟开合，快跑时原宽约 14 cm 的一段侧下沿只剩 5 cm。背披末端跟随内裙向上翻。C4、C6 可能穿出披面。袖口折回按前项继续退修 | 重新量侧下沿实际滑程，区分前开口和侧下角。将背披腰下改为由自身垂长与惯性确定余量的自由边，对运动着的下层作局部接触。分色单穿，复核落脚和侧后。保留 B8 裸露内裙与此稿 |
| `runs/rewear4/2-0225.jpg`、`3-0235.jpg`、`1-0228.jpg`，`stages/rewear4/rehearsal.gd` 的 `sleeve`、`train` 与 `staff_press` | 滑程缩短后前襟层次恢复，G1 肘内翻折减少，但当左肘向后时袖背被肩缝牵住，露出里面的底衫。右杖可在 102 处压入 C4，F1 腰下和 C6 仍有透色 | 袖的鞍形固定只到腋下，肘背随实际肘心，附加前后约束。杖的接触要覆盖褶峰和实际插值宽度。增加能读到邻片运动的压合，侧下角余长在下层放行后释放。保留分色序列 |
| `runs/rewear5/1-0102.jpg`、`2-0096.jpg`、`3-0222.jpg`，`stages/rewear5/bind.py` 的 `panel` 与 `rehearsal.gd` 的 `sleeve`。C4 插值点 1835 | 举肘折回与上襟漏色已大幅减小。持杖袖背边与短披的分界在前送时脱开。杖压处离杆轴最近 6.8 mm，附近三个控制点本身净空足够，但两边相距过远的控制点在同一面内贡献了向外的插值 | 回到 F4 临时权重。按实测曲率缩短压杖区、披角和袖弯的采样跨度，使相邻压痕共面。肩的前送与后摆采用不同接触方向。原权重、网格和视角保留 |
| `runs/rewear6/1-0102.jpg`、`1-0296.jpg`、`1-0434.jpg` 与 `stages/rewear6/rehearsal.gd` 的 `staff_press` | 右袖后肩与前臂回复，杆轴与上襟也已分开。杖两侧仍有硬折，压杖凹痕最外沿可见 C2 露出。内裙在接重时还会吃入小腿，短时被外襟盖住。压痕对内外层采用同样宽度，膝和髋可用空间不同 | 改为一个由杆形与支撑面定出的共同压区。给内层分配更宽的缓冲，按髋部和小腿的可用宽度收束。撤掉外层复查同一段，保留这版轴线、网格与原速输入 |
| `runs/clay7/1-0225.jpg`、`1-0235.jpg`、`runs/rewear7/1-0102.jpg` 与 `stages/rewear7/rehearsal.gd` 的 `drive_lining` | 上襟压杖已恢复，但白模能看出后跟最高时，距地约 92 cm 的后腰也向后抬。腰下布长消失在髋后，导致披角像搭在一块硬托上。提杖袖自由角与肘几乎齐速。434 收步内裙与胫骨还擦过约 0.5 mm | 回内裙把受力重新按布纹弧长分配，最高点留在后跟上方。前膝不负担悬空处的余布。给袖角自身速度与垂长，核收步。保留分色和白模两轮，遮挡处不作已解决处理 |
| `runs/instep4/1-0237.jpg`、`stages/instep4/rehearsal.gd` 的 `body_press` | 最高点已离开后腰，换脚时前胫上端仍有短时擦碰。下层单穿检查暴露，叠穿时基本不可见 | 按上段小腿横向和前向半径保留插值余量，不增整圈宽度。原版单穿和后续整套分开保存 |
| `runs/rewear8/3-0222.jpg`、`3-0235.jpg`、`stages/rewear8/rehearsal.gd` 的 `sleeve` | 快跑时腰后与内裙的压缩改善，单点位移的袖梢却有短暂的折尺形。几段自由边到达位移上限的时间不同，最末端近乎水平，边外仍向下垂 | 用内袢到下角的垂长求整体摆角，弧线随肘实际加速、相对气流和重力改变。局部随动只处理弯曲和横摆，消除齐平截断。保留同一后摆视角与早期急折 |
| `runs/rewear9/3-0222.jpg` 和 `1-0235.jpg`、`stages/rewear9/rehearsal.gd` 的 `trail_angle` | 整体摆角保住了布长，但左袖从肘到尖几乎拉直，右袖的前臂和下角仍有同时转向的观感。旧棚光的背光与左侧同亮，肩下的布纹难读 | 在肘后折点将布重与自由角分开，末段在重力下自然回垂，先臂后角。保留原棚光和已有原解。新的参考灯给两次试穿同步复拍，观察阴面肩袖的曲率和弯折 |
| `runs/cycle10/0-0236.jpg` → `0-0237.jpg`、`0-0230.jpg` 及 `stages/cycle10/rehearsal.gd` 的 `body_press`、`staff_press` | 逐帧沿同一片追踪，快跑前膝送出的一瞬，内裙一处从前后坐标约 4 mm 变成 223 mm，左短披随之跳。静帧和端点净空查不出。前胫支撑只在膝越过阈值时整块生效，杖边的压力也在离开后立刻消失 | 回到 2.4 内裙和杖。按膝的扫速及腿所在的连续弧面分摊受力，杆边储存可释放的局部压痕。重放同一段和不同步长，复核接近、离开与自然落定全过程。保留本轮连续双视角成片 |
| `runs/instep5/1-0218.jpg`、`1-0219.jpg` 与 `stages/instep5/rehearsal.gd` 的 `drive_lining` | 膝前的瞬移已减小，靠近下摆处却在鞋靠近时才前移。侧面形成过紧的 S 形折线。后拖的边未收到上方膝盖已在前送的拉力 | 由纵向布长传递膝的前移，下端在悬空时可落后但不能向后空悬到胫骨穿过的位置。以同一经线的中段和下边同时审查，不靠剪去片段处理 |
| `runs/instep6/1-0216.jpg` 与 `1-0217.jpg`、`stages/instep6/rehearsal.gd` 的 `_tailored` 按 z 正负钳位的分支 | 膝下端已能收到纵向拉力，位移穿过零点时，旧的一侧约束仍突然切成另一侧。局部改形只能把跃变从脚背移回前一刻 | 停止修改腿的局部包络。重做内裙的时间积分，把移动的压力目标和实际不可穿透的腿分开。接近、受压、脱开沿用同一组位移和速度，取消按前后符号切换的钳位 |
| `runs/instep7/1-0217.jpg` 和 `stages/instep7/rehearsal.gd` 的 `body_press` | 去掉前后切换后，最下端已经连续位移。前膝和它下面约 10 cm 的布仍会拉出尖锐转角。后跟轮换时，先脱开的后边急坠后又被另一只脚托起 | 按膝下还剩的布长约束可回折的斜率，保留胫骨真正经过的位置。限制刚脱离后跟时由支撑点拉下的速度，让悬空的布依重力自行落回。检查后跟露出和落脚到静息的时间 |
| `runs/instep8/1-0217.jpg`、`1-0228.jpg` 与 `stages/instep8/rehearsal.gd` 的 `drive_lining`、`body_press` | 纵向连接保持了前摆，但膝的预留距离在快速迎面时过大。迈出后脚时离地速度变化集中在靴通过一个窄范围的瞬间。背缘从上一次抬腿回落偏慢 | 按靴尖方向和抬脚所经过的宽度连续放行。离开后恢复自然下落，减少前送时的提前量。用单穿与重新叠穿两条路径检查 |
| `runs/rewear11/0-0222.jpg`、`1-0296.jpg`、`2-0225.jpg` 与 `stages/rewear11/rehearsal.gd` 的 `train`、`fit_bones`、`indent` | 膝部接触在时间上已分散。拉力传到腰封下，收口缝随邻点发生相对转动，左前露出小片蓝色。杖压的回弹减轻，右上襟和背披在退出压区时却有几毫米反叠。空中后摆仍有一段堆在臀后 | 收口与腰封共用实际髋部变换，从缝外渐放。受杖时按同一压区重新分配内外层退让。核对后踢相位布长和抬升量，避免后腰跟着靴抬升。保留原分色帧和骨位 |
| `runs/rewear12/0-0222.jpg`、`3-0225.jpg` 与 `stages/rewear12/rehearsal.gd` 的 `fit_bones`、`drive_lining` | 归齐腰线时将 05 髋基底正向乘了两遍，静息已露体。后踢弧线在鞋后终点仰起，后段翻出尖角，背披下缘反被外襟压住 | 使用髋基底的逆变换，把 05 缝线固定在真实腰封上。放松区宽度按实际束腰范围重取，后摆将抬升峰留在足跟上方，保留峰后的向下弧。保留 12 的错误样 |
| `runs/rewear13/0-0222.jpg` 和 `1-0434.jpg`，`stages/rewear13/rehearsal.gd` 的 `sew_order`、`link_support`、`indent` | 腰封收口已恢复，账内还缺了两道压合。斜搭下沿在屈髋时扎入右上襟，左短披的一角从外面露出。杖压在后侧时没有把夹在内裙和反襟间的左襟尾算入，两片的先后颠倒。靴跟最上方只剩小片蓝色上翘 | 按实际穿法补上 C3、C5 接触顺序。处理斜搭固定在外襟上的短搭接，独立的下缘自由摆动。杖边依实有衣层从内向外分配可用距离，到腿部的余量窄时压平褶量。保留 13 的分色和静息对照 |
| `runs/rewear14/0-0222.jpg`、`1-0231.jpg`、`runs/press14/0-0225.jpg` 及 `stages/rewear14/rehearsal.gd` 的 `train` | 调整压合次序后杆侧露底缩小，腰前仍有小处翻错顺序。斜搭与上襟在同一腰折上用了不同的倾斜量和回转中心。把它们整体推远会添回硬台 | 回查 05 腰袢以下的转折与各层权重。用屈髋实际角度在腰下形成一条有落差的弯折，向下渐放，独立支撑、自由角行程和静息下的间隙不变。原速整段与局部穿叠并存 |
| `runs/rewear15/0-0222.jpg`、`stages/rewear15/rehearsal.gd` 的 `fit_bones` | 对屈髋角做近似转折后，前斜搭遮挡有所缓解，却在另一侧露出蓝色内裙。屈髋角只能给出力的方向，裁片之间真正的压住位置取决于各片自身的网格与形变。继续微调共同角度会让误差在几层间来回转移 | 停止按屈髋角改衣形。返回 F4，给束腰下短片重新分配权重，从原件表面取得实际接触位置与相邻三角形下的支点，按已变形的内层传递压合，外侧自由缘可离开。对照无覆盖与运动大步，保留原记录 |
| `runs/rewear16/1-0102.jpg`、`0-0229.jpg`、`1-0296.jpg`、`stages/rewear16/bind.py` 的 `seam_pressure` 与 `rehearsal.gd` 的 `tucked_edge` | 按原网格投影消除了短斜搭的大部分穿插，但把已让开杖身的布重新推回了杆内。贴腰处 C5 到杆轴甚至不足 2 mm。动作正面仍有一处青色短披过上襟 | 保留 B11 独立短片和映射。压合先完成，杖的法向退让最后执行。隔着多层的压区由同一根杆和小腿共同确定，收口处逐渐退出。核对最靠近杖的实际衣面及低角后缘，保留肩袖原穿法 |
| `runs/rewear17/1-0434.jpg`、`1-0296.jpg` 和 `stages/rewear17/rehearsal.gd` 的 `staff_press`、`tucked_edge` | 杖身已与五片外层分开，但出弯和落杖时，局部压痕离开杖的一侧仍能看到几毫米的反襟窜色。刚性先后顺序导致一项投影可以抹掉另一项。内裙在收步时也会擦到小腿 | 用实际压紧程度限制沿贴片法向的修正，只把还能走的距离传过去。透气褶在压区同时变薄，小腿侧给内裙留下横向退路。保留 16、17 的相反顺序和最差片段 |
| `runs/rewear18/1-0225.jpg`、`1-0296.jpg`、`runs/halfstep/0-0450.jpg` 及 `stages/rewear18/rehearsal.gd` 的 `drive_lining`、`train` | 杆与布的总体先后恢复。侧面看后靴抬到最高时，背披上半段和后腰有突出的折面，换成半步长仍在。沿纵向量布，跟部压力过早分到腰下，叠穿各层继续增加了相同方向的抬升。杖旁短搭片仍有约数毫米反叠 | 把压力留在跟部附近的经线上，后腰解放的垂长交回中段。让斜披在下层张力改变时还能沿切向下滑。检查半步、反转和急停，同时复核短斜搭所在的压区。保留 30 与 60 次采样的整体轮廓 |
| `runs/rewear19/2-0225.jpg`、`1-0224.jpg`、`runs/turn19/0-0282.jpg` 和 `stages/rewear19/rehearsal.gd` 的 `train` | 腰后恢复顺落后，后跟最高时斜披在另一面压进外襟，蹬地前后有一截色边。按腰下长度一律卸高，没有区分已腾空的余布和脚跟正托着的布 | 依局部承托量保留弧顶上的高度，肩腰和自由角继续下滑。用同向快跑和临时反转重看。留存两段原输入和分片图 |
| `runs/rewear20/1-0227.jpg`、`2-0225.jpg` 和 `stages/rewear20/rehearsal.gd` 的 `train` | 只按抬高量卸力缩短了反叠时段，正好位于后跟上方的外襟已经接近水平。用站姿的向后方向解压，只会把披角继续往后推 | 从折回处的实际承托片取向上的包络，承托范围外仍能下落。上下层不共用一个高度场，保留本次的侧面、背面和高点前后帧 |
| `runs/sway/1-0222.jpg` 至 `1-0225.jpg`、`stages/sway/rehearsal.gd` 的 `drive_lining` 及 `stages/sway/contact.gd` 的 `beneath` | 背披与外襟在跟部的先后恢复了。整段白泥重看，比定姿多出来的腰臀厚度依旧明显。后跟牵动的经线过早离开臀部，腰头以下每层的褶峰和厚度都沿它向外走 | 回到内裙本身。按经向距离保留贴近臀部的一段，越过这一段才让后脚加载。保留真实腿、靴和杖，重查腰后斜率、抬脚和反转 |
| `runs/threads/0-0000.jpg` 至 `1-0501.jpg`、`stages/threads/inspection.gd` 的 `put` | 在同一个 Metal 进程连续装载第四组场景时，衣片和杖出现黑色剪影，头手仍有明暗。此前三组及独立进入分色时未出现。原因未定位，不能把剪影当分色证据 | 保留该次拍摄与压片，只重开同一资源和相同输入，逐片确认能读出对应颜色。复查可操作入口反复切换。不得用后期上色替代 |
| `runs/wear/1-0036.jpg` 至 `1-0042.jpg`、[A1 里衫的权重绑定](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/stride/bind.py) 的 `put_piece` 及 `motion/pose_transition.gd` 的过渡 | 里衫复用人体的 18 通道，但动作衔接仍会给身体叠上上一姿的余量。首轮提杖时源权和里衫权最多差约 0.022。整身图难以分辨，这条记录针对接触依据 | 只在新的试穿副本逐步读取过渡后的人体权，提供单独关掉里衫修形的复查。原骨、原动作、两套原解、第一轮实录隔离保留。运动重录和旧片分开 |
| `runs/{stairC,stairH,stairplain,offC2,offC5,offC6}/0-0000.jpg`、`runs/{fastened,ring0,ring1,ring3}` 和各自 `source.json` | 多次卸装后，同类黑影偶发于第一帧或连续保留。运动数据仍连续，显示已不能辨认衣层。反复使用同一穿着切材质时未观察到这种现象 | 首帧问题在同一版本、同姿下等渲染就绪补拍，原始影片不动。环看和关布摆单独重录。保留输入、失效片与补录名，交付前复看每段明暗 |
| `runs/{weightless,miss,offC3,offC6}/1-0222.jpg` 与同名 `source.json` | 继续跨场次切换，局部黑影仍会出现在发组，虽然衣层正常，但同光撤项证据已不匹配。独立打开分片和反复切分色均未复现 | 按组独立打开相同工程，带原动作预热材质，取同样的输入和灯光再拍。保留原受影响帧，不在图上补色 |
| `runs/loft/1-0432.jpg`、`runs/reversing/1-0221.jpg`、`stages/loft/rehearsal.gd` 的 `indent` 和 C2 试穿面 5620 点附近 | 两段原速里杆线完整。用五组杖网格逐面复核，在贴近小腿的弧边发现两次极浅接触，反转收步时一点在表面内约 0.13 mm。C2 把腿侧的退让量照搬到比内裙稀的支撑上，显示面在点间还会内弯 | 在受杆压的共同弧面减小 C2 的侧向退让，随距杆距离连续减弱。原有小腿空间、杆、动作与切片均留住。核杆、靴、反襟下面的里襟和新输入，再决定是否换。两段旧实录留存 |
| `runs/hems/1-0435.jpg`、`runs/retreat/1-0221.jpg`、`stages/hems/rehearsal.gd` 的 `indent` | 将 C2 整道压痕抬高后，杆侧已留出空间，低于杖侧压点的自由角却局部压进内层。卸压边界在叠穿时必须一致 | 回到整叠裁片传递杆压。只把共同弯曲区受插值影响的内层和反襟一同收进，保留下部自由余量。复查靴口、站立回落和反方向的输入。留存这一版及相邻帧 |
| `runs/seamsBlue/1-0433.jpg`、`runs/seamsInner/1-0433.jpg`、`runs/seamsOuter/1-0433.jpg` 和 `stages/ease/rehearsal.gd` 的 `body_press`、`indent` | 反襟已让出杖位。去掉遮挡看内裙，收步时小腿仍从内裙露出一点，原来的腿侧承托先算，杖压后算。原身这处离杖轴仅约 24 mm，整叠仍沿用宽松处约 30 mm 的里层预留。只改反襟无法解决互相挤压 | 留下整套、仅撤外层、只看内裙三张实录。回查 R14b 实际小腿外形和杆的共同夹缝，在进入夹缝时按可用净宽分给各层，离开后卸力。检查杖、内外叠压、贴腿和原速收步，不改手、膝或杖的动作 |
| `runs/calfWhole/1-0433.jpg`、`runs/calfThree/1-0433.jpg`、`runs/calfSingle/1-0434.jpg` 与 `stages/calfWhole/rehearsal.gd` 的 `share_space` | 由原小腿截面取出的夹缝足够解释收步时的拥挤。只移承托点能让出最窄帧，小腿滚过后侧时压面仍竖直，次帧又擦进内裙。控制点间的褶谷会从反襟翻出，整身看成灰蓝小点 | 保留此支。用杆和小腿最近处的实际公切方向分配压面，让局部支撑的法向在受压时也随之改变，检查起压、换向和卸力时的相邻面。继续保留真实杆、手和小腿 |
| `runs/tangentWhole/1-0433.jpg` 与 `1-0435.jpg`、`runs/tangentSingle/1-0434.jpg` 和 `stages/tangentWhole/rehearsal.gd` 的 `measure_stack` | 小腿表面与杆的擦碰已消失，两个支撑间的内裙谷仍越过反襟，杖侧卸力时底摆露出小三角。最窄处能共用压面，超出接触范围后各层在一步内各自恢复，三层的压力边缘不一致 | 让贴杆折叠以实测受压面为共同起点，邻近布长分担转折，撤力时让压面跟杆短时回松。按同一解查整装、去外层、只留内裙和变向。保存原方向与局部放大 |
| `runs/P03/1-0222.jpg` 和 `2-0222.jpg` 以及 `runs/P03/source.json` 的 `views` | 初次用旧试架挂 B1 时只有正面视口实际出了人物。侧后两幅只有背景，同批视口场景没有正确显示人物。成片已在相同人体、试件和动作输入下重开为 P03b，自动整理过程图时仍可能引用错误的槽位 | P03 仅列正面时间序列。与 P03b 用同帧正面直接对照，另一向只取有人的 P03b，明确补录来源。全部原始失败图保留，逐次在册中核实三格 |
| `runs/s3lessC1/3-0385.jpg` 以及 `stages/s3lessC1/rehearsal.gd` 对应的单撤 C1 试穿记录 | 独立录制到第 420 帧后提前退出，未写出后续采样或来源清单，退出时仍有资源占用报告。缺少收步片段，无法用它核实这片布对后续叠层的影响。退出原因未能确定 | 留存首轮文件，不与别的试穿拼接。以同一白模、同一输入和机位从零重开整段，核对最后时刻、来源清单和四向图像后整组引用 |

<a id="dress-dynamics"></a>
## 旧海女法师 · S3 与 3.3 试穿的衣发运动退回

<a id="dynamics-prototypes"></a>
### 动力学试件及重新装配退修

试件从 `.local/old_sea_workbench/dynamics` 起，人物从 `.local/old_sea_characters/dress/refit` 起。首次重穿的工具与编译件在 `masters/R01`。下列原件、当次输入和观测仅作反例，不得原位覆盖、删除或作为新项目的默认模板。修正均另出版本，先复核试件再试穿。

| 精确位置与反例 | 第一处失真 | 重建与独立复核 |
|---|---|---|
| 试件 `research/R0/contact.cpp:235–245`，同目录 D2a、D2b | 拉角遇固定端附近的接触，重心权很小的自由角单独承担校正，反推距离会放大。纸面抗拉不足无法解释单角弹射 | 给局部接触校正加有效质量下限，缝线与一圈邻接共同排除重复自撞。保留释放后的真实余速，复看两种材料的折角和缝线 |
| 试件 `fixtures/a/split-u`，`runs/start-split-u` 第 112 帧，首版少了 `masters/R01/dynamics/publish.py:299–302` 的显示褶量 | 低面不交仍能在外层看见里片。高面离开了承托三角形，单用布厚会漏掉褶峰 | 分别量正反两面的实际残差，随当地法向计入接触。新包重开三件，检查整片、卷边、撤层及异形悬挂。早期 a、b、c 另存 |
| 人物 `actors/R00` 与 `runs/R00-clay/front/0222.jpg`，`masters/R01/dynamics/publish.py:172–187,249–254` | 仅内裙已能看到膝前穿出和后摆堆折。直胶囊低估大腿、膝、靴尖的实际截面。撤件时只断树连接，GLTF 仍试读孤立网格 | 依照蒙皮采样关节弯曲前后体积，分别检查腿、靴及身体到显示面的间距。撤件副本需去掉旧网格挂接。复核撤层时加载、原速跑动与收步 |
| 人物 `actors/R01`、`runs/R01-pins/front/0007.jpg` 和 `0222.jpg`，`masters/R01/dynamics/publish.py:209–245` | 05 原显示面腰际已有局部互穿。独立缩边后，承托面又产生跨层交叉，双面排斥从错误一侧起步。斜披还缺少里衫的实际支承。首轮不能用作运动定稿 | 从成形游戏面核准承托点、衣片顺序和初始间隙。按实物重取扣、腰和腋下缝接。不上滑道或运动修形。先内层，再整套分色和低角，最后复核原光原速 |
| 人物 `actors/R02`、`runs/R02-press` 与 `actors/R04`、`runs/R04`。见 `masters/R02/dynamics/surface.py:72–192`、`masters/R05/dynamics/publish.py:216–286` | 单看膝前改善，叠穿仍能见腰带与上端各自滑动。把腰带系在骨盆而将布边悬在另一个坐标系，会在转动时挤折顶部。部分碰撞截面覆盖到衣服之外 | 按真实腰带重新装配固定端，分段量取运动截面，只对初装做三角接触与边交检测，保存调整前后。比较自由落布、屈膝和快跑 |
| 人物 `actors/R05` 至 `R07`、`runs/R05-w`、`runs/R07-F`。见 `masters/nearestF/native/contact.cpp:195–420,544–605` | 风已能带动布，发卷内的亮丝仍整束跟随。衣片掠过彼此时，压缩处的点面、边边支承会朝相反方向用力。低面和最终显示面都须检查 | 从真实流线分出有独立质量和弯曲的末段。由实面计算风载与遮蔽。统一接触法向，以实际分色、侧风反转、停风、走跑和撤件分别验收 |
| 人物 `runs/R07-F` 第 282 帧后、`runs/R08/reach/0206.jpg`。见 `masters/nearestF/native/contact.cpp:321–421,448–480`、`actors/R08/fitting.json` | 折回时旧法向反复作用在已经滑离的相邻面，同一布片会在连续快跑中挤成团。增加接触厚度反而提前触发。不能用袖摆长度下限或回到初始形状挡住这一帧 | 只让实际扫过的接触保留来向，允许绕过开边和重新分离。重跑整段至收稳，低看前后，比较布片实际面积与自然下垂。保留 `runs/LocalA` 作为只合并近邻仍失效的中间样本 |
| 人物 `actors/R09…R11/fitting.json`、`runs/R11`，`masters/R09/dynamics/surface.py:22–49` | 缩边后的面积损失会把实际纸样的松量抹掉。仅把接触厚度增大，背面与腰下反而互相挂住 | 用缝合映射核算真实纸样、成形面、受力面面积，从经纬及松量重建休止长度。固定动作与风，同看内层、搭接和前后原速 |
| 人物 `runs/R12-s/close/0135.jpg`，`masters/R12/dynamics/tuft.py:47–118` | 发束有了真实根部，少数独立散丝却跟了旁边的主卷，侧风下根部会游离 | 从原网的连通片和发根各自建立引导线，和主卷一起接触。相同反风、停风、根部旋转后看贴合与回落 |
| 试件 `flip/layout1`、`flip/layout1rev`，人物 `masters/R13/dynamics/native/contact.cpp:142–194,310` 及 `runs/LipA` | 仅凭初始相对位置会把绕过开边的布拉回原侧。只传播近邻曾在整装时挤塌；无相交不等于来向正确 | 从接近中的实际三角面求来向，仅在接触连贯、一致期间共享，分离后释放。反转入射方向和创建顺序，检查重逢后所在一侧，再跑完整动作 |
| 人物 `runs/R13-60/low/0368.jpg`、`0444.jpg`、`0548.jpg`，`masters/lipB/dynamics/surface.py:73–93`、`publish.py:342–391` | 快跑后片有点状透色。有些地方是受力三角形已经穿过；另一些地方受力网并未相交，显示点却绕相邻的不同支点各转一遍，位置偏出接触厚度 | 保留原裁片与当次输入。测最近同片三角形与法向余量，以重心坐标传位置，局部旋转只传细褶。对照未压平的原面、分色辨层、低角及停下后的形态，分别记录两种相交 |
| 人物 `actors/R15…R16`、`runs/R15-60/mesh.f32` 末段；`masters/R15/dynamics/native/solver.cpp:279–284` 及 `contact.cpp:689–748` | 两侧袖在共同试穿坐标系放置后，起始肩后受力面交叉消失。但给褶面更多空间，急停后的局部就出现抖动。位置投影额外引入的分离速度会传到下一步，挤得越紧，回弹越假 | 只在确实承压的相对法向做非弹性冲量，区分已有分离速度和求解时新增的速度。查静止末段、连续走跑、绕边改侧、提放和反向风。保留松量与厚度对照 |
| 人物 `runs/R18-air/mesh.f32` 660 帧后，`runs/R19-air/mesh.f32` 503 帧后；`masters/DampB/dynamics/native/contact.cpp:143–184,244–260,290–324` | 褶面可压实后腰侧平静下来，反折的布尖却会穿过相邻层并持续卡住。两张受力面在折回时法线近乎相反，接触只统一了同向面的来向 | 给同向、反向表面分别保留实测来向，反向时两个表面的符号转换也相应改变。需要退后再接触、反转网格绕序和整套曲线对照。保留不含贴图的原始轨迹，不得靠多加刚度阻止折返 |
| 人物 `runs/R19-turns/mesh.f32` 第 859 帧起，`masters/opposed/dynamics/native/contact.cpp:143–193,295–338` | 转身反折时邻片越过直角，过期的接近方向仍在两侧挤压。C5 投影前的三角总面积最低只余初始的 45.7%，F1 在 881 帧附近也受挤 | 接触失去局部几何支持时清理历史，超过实体接触半径的相反证据不再仲裁。另存 `masters/Roll`，重放 1,230 帧观察所有片及翻面、调换输入顺序，最低 94.8%。面积只能发现塌陷，仍查透色和折角 |
| 试件 `edits/20261223-141539-236789/fit/fitting.json` 的 holds | Blender 中同一组挂点重复标定，原有约束行重排，顺序求解会逐渐分叉 | 未变的挂点保留顺序，新挂点才追加。重开空编辑、重新选原点、另存到 `edits/20261223-141621-680018/fit` 核对二进制。旧输出隔离留存 |
| 人物 `runs/Match/reach/0000.jpg` 至 `0501.jpg`，同组另外三机位、第二批第四组 `runs/Hidden/reach/0444.jpg` 及 `runs/Match/compare-dark.mp4` | 多组同进程切换后，最后一组通用白模材质全黑，局部专用材质正常。该组光色不可比，尚不能定位到具体渲染资源 | 原帧和误片保留。单独进程重建视口，保持原灯、片段、输入、视角，逐帧核对轨迹与材质再用。从默认试衣间启动检查相同明暗，不把渲染异常计入物理差异 |
| 试件 `offsets/metres/native/solver.cpp:129–174,223–286`、`offsets/metres/offset-1024.npz` 与 `boost.npz` | 同步平移试幕、风区和挂点，在横移 1,024 m、纵移 512 m 的位置，132 帧内最大偏差达到 134 mm。绝对世界坐标中先求很小的增量，再差分取速度，单精度消去误差会放大。给布与空气共同初速也有约 2.08 mm 均方根偏差 | 保存原库和轨迹。采用仅平移的局部惯性系，维护世界原点、参考速度与地面相对位移，一起换算来流和运动边界。原地、平移、等速、落地和连跑分别复查，不得把人体加速抹掉或重置历史 |
| 试件 `offsets/inertial/native/contact.cpp:143–191,301–334,615–627`，人物 `runs/Local-Turn/mesh.f32` 与 `runs/IS-turn/back/1229.jpg` | 一公里的偏差减到毫米以下，但同一急转输入因舍入差异暴露不稳定接触。第 374 帧开始背披和反襟相交，收稳后背披困在腰内。原判向只在两面法线相反时放弃失效证据，面对折回和另一绕序就会误判。单看面积不足以发现 | 初速和局部坐标保留。对两种绕序作同等处理，根据真实支承、接触区域与重新靠近的方向决定是否沿用历史。复查对调绕序、开边后侧重接触、相同姿态的跨步频回落和转身。反例留在独立批次 |
| 试件 `offsets/cross/native/contact.cpp:315–340`、`trajectories/Turn/edges.npz` | 单点扫过三角面时，无条件用交点强制覆盖已接触的方向。褶内的两个面会相互向内推进，跨层相交成片增长 | 保留对等绕序和相邻面接触的依据，撤回单个交点强改整对来向。看成片相交能否在解除推动后自行解开，持续穿入即退回。工作台试算与原生版本另存 |
| 试件 `offsets/repair/native/contact.cpp:807–819` 及其 `trajectories/Turn/edges.npz` | 在同一步末尾重建已穿入边的判向，丢失累积冲量后再施力，叠压处持续获得错误的内向校正。相交数和耗时一起扩大 | 避免在同一步反复换边。先保留来向证据，再按局部几何与接触厚度裁定其有效范围。点已脱离接触后不得沿旧方向拉回。原轨迹统计只作反例 |
| 试件 `offsets/support/native/material.cpp:42–57` 和 `trajectories/NoAir/edges.npz` | 两种来向对等后，关空气回落仍能让过度剪切的三角形挤成近似线段，相邻法线失去稳定性。此时判向本身已不可靠 | 在内力计算中给单个材料三角形加极端面积压缩保护，沿三顶点面积梯度按质量分摊。无需指定世界方向，整片旋转、折叠和弯曲仍自由。另存 `offsets/biaxial`，同机位查关空气回落、原速折返及不同装配顺序。各次计算仅作诊断 |
| 试件 `runs/Final-D6-F3-bias-q/0/0000.jpg`、`Final-D6-F4-bias-q/0/0000.jpg` 与 `Final-D7-longReleased/0/0072.jpg` | 同一进程连续复用空检视台，部分通用材质在新场景初帧或整段为黑。开关求解前后都遇到过，不能以雾面黑影验收 | 与人物同批次的黑帧分别保存。原生引擎单独装入同一张试架，待材质完成绘制后才记录初始姿态。比对整条物理轨迹及影像，禁止手工给画面补色 |
| 人物 `masters/NoCrush/current/Trace/reach/0606.jpg` 与同批 `Walk/mesh.f32`，`masters/NoCrush/native/solver.cpp:332–361`，`masters/NoCrush/publish.py:375–435` | 出弯时内片和外片的受力面没有交线，两个回装面在膝前出现约 4 × 7 cm 的交界。约束中允许压实低于网格尺度的细褶，回装的法向起伏仍保留全高。第 540 帧有另一类真实受力面交叉，收缩细褶不能解决 | 原网、姿态、影片与程序保留。把厚度消耗传回对应材料点，只更新受压细褶的剩余高度。原速复看抬膝、回落、边缘和独立试件，确认受力点轨迹不变。真实网交叉另从接触法向与局部扫过检查，不能用显示映射改掉真实位置 |
| 试件 `offsets/crease/material.cpp:102–121` 和 `offsets/double/material.cpp:102–121`，各自 `trajectories/{Turn,Crosswind}/edges.npz` | 用材料厚度与邻面高推算最小转弯半径，再强行限制铰链角度。单段直跑改善，但对折穿过 ±π 后释放角度过猛，会把相邻叠层推进折缝。第二版加大限角后挤叠继续扩大 | 两个原型保留在试件目录，不收进材料默认值。维持自然抗弯，检查接触双方的相对位移、局部撞击来向和穿点恢复。用换挂、反绕、关空气、连续折返与停稳后的真实交线复验 |
| 人物 `plate21/LongColour/rear/2076.jpg…2699.jpg` 及 `masters/Loft21/native/contact.cpp:138–192,273–339,790–815` | 连续 45 秒的随机换向中，减速折叠让分属两片布的边和面相穿。邻面翻过使原来向失效，再次按新面推开，最终背片困在腰内，回稳后也没解开。压实显示褶峰对此无效 | 原库、原输入和轨迹保留。在小步末检测新相交的独立材料面。按接触连通域与质量估算共用的平移和转动，仅暂时限制这次相撞区域的相对运动。已穿插时仍放开恢复。用相同长段、无气流、反向风、松挂点和多机位检验，不准按衣片身份排列 |
| 试件 `offsets/{solid,level,full}/contact.cpp` 的 `impacts()` 与各自 `trajectories/{Crosswind,Long,NoAir}/edges.npz` | 用支撑方向补整块平移，会在别处把层次带进身体。扩大局部共同运动的范围和迭代次数，在长折返或无空气回落中也能造成持续卡住。单段的最小相交数有误导性 | 分别留存。采用 `offsets/zone` 的局部质量加权近似，运动边界和钉点仍由自身约束，区域每小步释放。保留所有对照及残留交线的弱例。除连续回落还要看不同层、来风和不同持点 |
| 人物 `masters/Plane21/Crosswind/0756.jpg`、`masters/Plane21/native/contact.cpp:779–845,934–959` 与试件 `offsets/shafts/near80/{input,output}.npz` | 横风跑动时细杆穿过后摆，部分区段持续到停下。原算法只在一次迭代早期建立线对边、端点对面与点对杆的接触。受力网的三点仍可能分居障碍轴的两侧，后续拉伸、互推和共同运动也能再次把内部移过轴。无人物细杆斜扫过矩形布同样能卡住 | 保留原库、轨迹、影像和独立反例。按小步开始时凸单元到障碍的分离方向，在实际逼近和新穿越时约束整个相遇单元，再核对薄层、快速返回、反向绕序、另一半径与释放。任何按道具、动作、持手预置的避让轨迹或放大碰撞体都退回 |
| 试件 `offsets/shafts/{barrier,jointgauge,prethin}/contact.cpp` 的 `separate` 和 `impacts`，并见各自 `trajectories/Crosswind/{edges,axis}.npz` | 按整个褶高撑出距离会把薄层夹死。把压力传给整块相连区域也会把内层推出。只在两片布相撞之前算一次避让，后续校正仍能使布重新穿过细杆 | 保留各版和独立斜杆原帧。宽度小于局部单元最长边时，按实心部分和不可压的材料厚度对相遇三角形求局部分离面，每次接触迭代和末尾均核对。连续换向比较受力面、可见面与停止后的层间状态。褶高仍可压，不拉已离开的片 |
| 人物 `take/Trace/front/{0528,0588}.jpg`、`take/Trace/low/0864.jpg`、`take/Walk/mesh.f32`、工作台 `dynamics/native/contact.cpp` 的 `impacts()` 和 `separate()` | 层间高速折回时仍可出现局部短时相交。第 588 帧腰侧两片的受力面已经有交线，放回细褶后也有。不能仅由原光里看不见蓝点就推断无交叉。细杆保护与布面复核均按有限小步，不能保证全路径连续无交 | [保留同帧分色和原光](../evidence/old_sea/world/c2/wardrobe/refit/steps/limits.jpg)。保留原姿势、数值包、装配与无剪切的连续段。若继续处理，先把多片受夹场景复成独立单元，复核相邻约束重投后的交线及末端残留，再比较局部连续碰撞时间与受力网分辨率。不得逐帧移动显示面或放大支架。此条不删除原件，不自动派下一阶段 |
| 人物 `runs/Live21/room.json`，`masters/Serial21/native/contact.cpp:392–445,490–586,592–782`，`game/art_lab/old_sea/stride/stride.gd:283–294` | 窗口 1920×1080，人物视口 1920×858。连看、送风、逆转和停风混用时，接触密集后的单次求解可超过一个显示周期，下一帧补积压会进一步增加等待。去掉首 90 帧后的帧间隔 P95 为 102.12 ms。只在静风里验收会漏掉这个问题 | 先在副本把活动障碍、各点和边的候选查询按独立区间并行，仍按原顺序合并候选、定向和解约束。用原时刻的送风输入逐帧对照受力面、回装和褶高，再回到操控台测量。保留 `masters/Serial21` 的源码与运行库、`runs/Live21` 的输入和窗口记录。不得跳帧、特判片段、删碰撞或换小模型来改成绩 |

**2026-12-23。** 用户认可局部材质方向，指出跑动中“人为设置把它提起来、鼓起来了”，缺少“风吹过，衣袖飘飘，发丝飞舞”。前次确认对应当时的白模范围。保留 [S3](../evidence/old_sea/world/c2/wardrobe/stride/README.md)、[Fit05](../evidence/old_sea/world/c2/wardrobe/fibula/README.md)、动作时序与原件，旧运动只读作为反例。禁止用涂层、姿势修形、换机位或播放缓存遮掩。共用工具走 [D1–D7](old_sea_workbench.md#dynamics)，新试穿另存，回到 [2.4–2.5](old_sea_character_production.md#dynamics-review)。

| 精确位置与反例 | 第一处失真 | 重建与独立复核 |
|---|---|---|
| `game/art_lab/old_sea/stride/rehearsal.gd:279–360,732–768,829–924,1236–1249,1277–1314`，`fibula/film/walk.mp4` 第 98、148、222、230 帧 | 用前进速度、腿姿和脚跟高度给内裙指定抬高量，沿预设滑道将承托带到外层。关惯性仍有目标。对齐腰部，第 222 帧原高低于 22 cm 的 159 个支撑都升逾 5 cm。固定同帧状态仅去掉速度项，部分目标下降近 13 cm | 保留 F1–F3 版型与光学。换成有质量的布面，以真实缝接、拉伸、剪切、抗弯、接触与摩擦传力。先单角、单侧抬腿和换挂，继而叠穿、原速快跑、收步。检查同速平移、撤风与层间滑移 |
| `game/art_lab/old_sea/stride/rehearsal.gd:963–1006,1069–1198,1243–1266`，`motion/locks.gd:17–20,111–154`，`fibula/shoulder.gd:1–3`（后两项从 `game/art_lab/old_sea/` 起） | 袖角共用两个摆角，速度直接加推力，衣片路径不取环境风。发束用胸前和背侧限位，散发紧随母束。站姿左右各 4 m/s，发尾换向而 12 片支撑未动 | 袖、披和其他薄面同解。发束用有原曲率的引导线。共享局部相对气流、挂点运动和碰撞。撤风、反向、非均匀气流，检查散发脱离母束、停风回落与发衣接触。原蒙皮、着色器和回看入口保留 |

<a id="dress-fibula"></a>
## 旧海女法师 · 第三次看样退修

以下短路径相对于 [本机试件目录](../../../.local/old_sea_characters/dress/fibula/)。各次工程、源程序和当次实物单独保留。仅在[局部工单](../evidence/old_sea/world/c2/wardrobe/fibula/README.md#start)范围另存。不得回写 S3 或解除工作台的母版保护。

| 位置与原件 | 病因 | 重做与隔离 |
|---|---|---|
| `versions/A01/visibility-draft/dress.py:79–86`、`issues/A01-source.log` | 试装时直接隐藏 S3 五片，纸样登记的可见状态与工程不符。工作台阻止了存档，未产生可用的试装工程 | 保留失败程序和原片。原母版不动。用原工作台的 `tailoring.edit` 在副本中同步显隐，确认原 S3 数据和新雕层可各自重开 |
| `plaster/A01/pin/0.png`、`90.png`、`upper/45.png` 和 `versions/A01/source/tension.py` 中 `BUNCH`、`press` | 原 S3 的袖与前披在扣下仅碰在一点。对两边单独挤褶会留下竖暗缝。过肩五道短峰高度接近，侧面像锯齿。扣背也缺实际承托 | 按原纸样纵向把前披的边掖进袖下，袖侧放出一层卷口。压低过肩峰，错开峰顶。单独做扣背与内座。在相同正面、俯视、侧面和低角比较。保留 A01 与其白泥原件，不动 S3 |
| `plaster/A02/pin/0.png`、`60_-21.png` 与 `versions/A02/source/tension.py` 的 `turn_in` | 过肩的峰值下降，暗缝变短。近看袖前沿在前披外侧换边，背披肩头也会从袖山穿过。沿平面单向挪边没有给布厚和原叠穿留量 | 保留 A02 黑缝和侧后原件。先回到 F1 在下、G1 在上的肩缝顺序。用原肩的空间切面定袖头余量，在腋侧开口前渐放，揭开袖检查，再定扣座 |
| `plaster/B01/drape_rake/45.png`、`roll/0.png`，`versions/B01/source/weft.py` 中 `FALL[G1]` 与 `direction` | 左肘三道横褶挤成短硬棱。用每处的尖锐法线牵引新褶，肩胛已有折角会反折，F1 小范围穿过 F2 和右上袖角 | B01 原样保留。沿纸样把肘弯接到下垂线，松开挤褶。用承托面一段邻域的共同方向起褶，减轻已压合部分。重看两侧肩后、肘下和叠穿内侧 |
| `plaster/B02/over_bald/130.png`、`bust_bald_rake/45.png`，`versions/B02/source/tension.py` 的持杖侧袖头 | 肘褶和披层已理顺。撤发看见原先 G2 前唇与里衣、后唇与短披间的高差，向下看露出一块突兀的黑三角。头发不能充当遮缝片 | 保留开口和袖山受力点，按里衫与短披的厚度收回袖头、折入止口。在 130° 和持杖反侧撤发复查。保留 B02 与上游 S3，不改内衫和人体 |
| `plaster/B04/edge/35_-30.png` 和 `versions/B04/source/selvage.py` 的 `turn`，`Hem_F1`、`Hem_G1` 等返回段 | 斜下能看见里口。按同一宽度沿切线往回折，急弯里会翻到布表，肩后原先不足 1 毫米的叠穿也容不下两道折返。低网和换光会放大破面 | B04 里口原件保留。回到布面沿肩缝留量，内折宽度和厚度改由各处弯曲和缝位决定。斜下、背侧加撤项，复核内折与本片、里衫、邻片 |
| `versions/B05/Hem_G1.npz` 对 `G1.npz`，纸样横向 0 附近、纵向 0.24，`source/selvage.py` 的内折尾段 | 翻边外口已连续。左上臂前沿向里转得比边界法线快，窄弯最后两排在布内混入主面。右肩顶由高褶撑起的两段短暗口仍在 | 保留 B05 反面。按肩缝压合段重新收窄内折，同时将持杖肩沿真实里衣起伏压回。复看内折和持杖肩前后，不扩展到内衫 |
| `versions/B06/Hem_F1.npz`、`plaster/B06/right_bald/135.png` 与 `source/selvage.py` 的 `turn`、`mounting` | 三级细分后背披尖角内折末两排穿回。此前只看边界切向弯曲，漏了从布边向里一段的法线突变。肩后暗三角的视线越过短披直接打在远侧袖内壁，局部向下压袖顶只能缩短暗口 | B06 作为对照。回到折边和层间搭接的上游，按纸样内侧的真实弯折统一收窄。将袖后沿向内搭上短披，再从同一方向撤发查真实承托。保留袖腋下开口 |
| `versions/B07/source/selvage.py` 中 `mounting` 的 G2 后沿，`plaster/B07/right_bald/135.png` | 大块暗口已转成短缝，内折不再翻到表面。新搭接压在原短披的最高处，G2 横向 .91–.96 的袖顶与 F2 上缘相交 | 把短披这一段收进袖头下面，顶褶与短披各分一段量。检查撤发、再装与动作侧看。B07 保留作层次次序对照 |
| `versions/C01/Lock_Cascade.npz`、`Lock_Rapids`、`Lock_Current`、`Lock_Nape` 与 `plaster/C01/curl/270.png` | 从 33b 恢复发圈后，肩前大卷、背披右侧和深层发尾仍按原先白模表面落下，部分发尾会埋入新的斜披。发梢同宽近似并排 | 保留 C01 恢复截面对照。分开头顶和肩下，从左右披面的实际余量理顺卷束和伴随细丝。把偏移还原到原骨的静置空间，复看动中放开再落回。短散发另外存层 |
| `plaster/C03/curl/0.png` 与 `versions/C03/source/tendril.py` 的 `FRONT` 和 `spray` | 胸前有两组等重小卷交成叉，耳侧的细丝间距太匀。小卷起点按外观指定，个别离原发面数毫米，动作里可能显出悬根 | 让起点与同一截面的承托点共用权重，按弧长再分出。减一层跨胸的细丝，收掉规则的并排弧。C03 多束版保留 |
| `versions/D01/source/reduction.py:37`、`maps/D01/interrupted.log` | 首轮从 E1 直接减到目标量，工作台报有向边重复。仅锁外轮廓还可能在窄褶内部得到反向或叠在一起的三角 | 第一轮未出图，不接烘焙。按 F3 的失败保点，在问题三角周围回留原采样，复核纸样朝向和所有开边，另存游戏面。保留中止记录和原高模 |
| `versions/D02/source/reduction.py:30–53`、`maps/D02/interrupted.log` | 保回问题顶点会改变下一轮坍缩的次序。局部反面数起初下降，后来在别处重复出现。用空间中的近似度重建连接，不能同时保证二维纸样的朝向 | 停止反复加面。保留 F3 按空间与法线选择的点。在各自不相交的纸样上用 Blender 约束三角化，还原首尾开边和折线，再回到真实 781 位置。前两次中止记录留存 |
| `versions/C04/source/clasp.py` 的 `insert`、`palettes/Press01/interrupted.log` 与 `plaster/D03/jewel/68_-5.png` | 6.74 mm 的截面同时来自轮廓节点和均匀加点。微小浮点差到贴图中消失，产生一圈零面积三角。游戏面叶脊侧看也过软 | 保留 C04、首轮 D03、烘焙中止记录。退到扣的原截面，按每段的长度重采样，缩短低网跨叶脊的跨度。其他原件不改。重做扣面对应、法线及同灯近照 |
| `plaster/D04/jewel_normal/68_-5.png`、`edge_normal/0.png` 与 `versions/D04/source/reduction.py`、`dress.py` | 叶脉恢复，斜视扣边左侧的受压转折仍露出三角，翻边两侧有短碎亮面。低网按整片减面，没有单独保护受压处，白泥里重算的法线也与烘焙切线基准不同 | 保留 D04 以及 D04R 单褶复烘。先保留扣周、内外侧第一排和织带转角，游戏面按烘焙法线装入白泥。重复同光、侧下、实机检查 |
| `runs/Raw01A/chest/0000.png`、`0152.png`、`plaster/D05/fore_normal_rake/0.png` 和 `versions/C05/source/tension.py:52–74`、`weft.py:7–20` | 正面斜光能追到胸前两颗小突点，S3A 同帧无此形，C05 上也有。垂褶和扣下挤褶共用很短的起笔，宽褶在几毫米内突然抬升，局部明暗脱离主线。加密和转移法线也会把问题带下来 | 先存 C05、D05、Fit01。回到 3.1，按宽度与高度分别延长自由褶头的起伏，保持压扣处不松。复用 D05 点序，重取受影响的面、卷口与发束，按相同动作和侧光复看。先不着色 |
| `runs/Light01/front/0000.png`、`ear/0000.png`、`plain-fore/0000.png` 和 `versions/Light01/source/paint.cpp:65–116`、`tress.gdshader:42–78`、`atelier.gd:70–103` | 底色随机短痕的明度差接近实际垂褶，正逆看肩像毛皮。头发背向的散射和侧亮一起覆盖了暗部，浅卷和编发都变黄。撤了金线现象仍在。白模 Raw02 没有这层脏感 | 封存 Tint02 和 Light01。拉长沿经向的色面，把亮笔留给真正转折处。分开看相同贴图下的散射与布光，再单换底布。缩小发束透亮和宽高光的范围，保留根部暗面。回到原画正背、三灯和撤饰复看 |
| `runs/Light03/{pin,band,fore}/0000.png`、`runs/Angle03/wing/0234.png` 和 `versions/Light03/source/paint.cpp:77–116`、`linen.gdshader:74–97` | 底布恢复长褶，近看仍偏绒，袖边的两条色线等宽，强光下像印在同一面。C0 的锐笔和几段挑亮沿布纹走，金边有疏密 | 保留 Light03 的灯和动作作对照，织线按边弧长单独排梭。褶向转折用图案内的斜笔、细线和不均匀的微表面斜率，暗部收窄。金线关闭时仍须保留织带，正侧逆光看反面和袖尖。封存此版，不动已收住的主褶 |
| `runs/Light04/{fore,ear,grazing-pin}/0000.png`、`runs/Desk02/hair.png` 和 `versions/Light04/source/{linen.gdshader:63–96,tress.gdshader:57–79,shoulder.gd:10–22}` | 改织法后正面长褶仍有深灰条，侧光的大卷沿同一个轴整块发亮。原 314° 的发束预置还常与完整杖尖重叠 | 保留原相机原帧。布料用单独的薄层背散射，侧重褶面明暗和暖灰反照。发丝方向按原束曲率分散，保留遮挡处的发根暗值。新增从持杖侧能看到发尾的预置，原来被挡的角度继续保留抽查。按三灯、正背和原速复验 |
| `runs/Hair04/base-tight/0000.png`、`hard/0225.png` 和 `versions/C06/source/tresses.py:105–132`、`versions/C06/source/tendril.py:20–42` | 收起散发后，侧看肩前最后一大卷有一宽段直到尖端才变窄，着色时反射成整片。C06 白泥的 270° 同样能看到，问题早于着色 | 回 3.1，在 Cascade 的第五束保留肩上段和原中心，提前收细截面，沿下段分出不同宽度与落点的小卷。保留原骨链和上次主卷。另生成高、低发束，复核 781 静态和抬臂快跑，衣网沿用已有物。C06、D06、Fit02 和 Hair04 只作对照 |
| `runs/Light07/day-{pin,back,front}/0000.png` 和 `versions/Light07/source/{paint.cpp:51–56、78–96、121–127,linen.gdshader:66–77,atelier.gd:95–107}` | 暖天光下扣面与亮边一起变浅。背披受直射时双线内侧的稀织区与宽褶混在一起，缩小后冷暖笔触过软。正侧逆光仍能读出主形，先查表面分层 | 保留 Light06 的三盏标准光与 Light07 的暖天光，复拍同姿。铜面分开做暗底和抛亮的脊。沿纸样让短笔在长笔中断开，在原图集空通道存纤维转光。离开扣和金线再看一次。保留 Tint05 和这两版，禁止调曝光替代织物变化 |
| `runs/Angle08/{face,under}/0296.png`、`runs/Fold08/{oblique,crown}/0231.png` 与 `versions/Fit03/source/mount.py:39–47、69–78` | 快跑抬臂时左袖从扣前经过。另在弯中第 296–297 帧，折到肩上的 G1 将铜圈右下角切出小缺口。原纸样上的八点支撑把邻近的上臂前摆也给了扣边的短褶，S3 的素面扣上不易发现。按扣平面重建实机蒙皮，偏差出现在约 27–40 mm 内的布 | 保留 Fit03、Angle08 和原解。只重分左袖扣下至肩头这一段的支撑，仍用同片原支点，回折边共享对应权重。真实重穿后看从正扣、仰看、翻肘、转弯到回身。扣座不外抬，不给片段打补丁。全衣与发束的位置和原骨架不重设 |
| `runs/Angle09/face/0296.png`、`runs/Angle09/under/0074.png` 和 `versions/Fit04/source/mount.py:39–69` | 铜圈完整，邻近的薄褶出现小尖角和三角形暗点。将固定缝强行加到八路权重中，接近缝处会替换最远一路，沿同一裁片的导数出现跳变。极端抬臂时在扣下到袖峰之间有局部翻面 | 停用追加关节的分配法。回到 G1 原纸样的支撑坐标，改变缝到自由区之间的取样位置和连续权重，在全套原姿势上检查扣面余量和褶边翻折。Fit03、Fit04 及两段同机位都留存，第三次造型保持不变 |
| `runs/Light08/{rise/0231.png,day-fore/0000.png,side-arm/0000.png}` 与 `versions/Light08/source/linen.gdshader:104–107` | 铜底和纹路分开了。宽褶上亮笔的背阴侧和受光面一起发亮，袖子转过去时短横线比真实折返更抢眼 | Tint06 织纹保留。收窄亮笔的反射范围，按入射方向压暗背光侧反射。保留暖的透光，检查缩小后的正侧背、撤金线、未加笔触和按新步序抬臂。留存 Light08 与同材质的两次试穿 |
| `runs/Light09/{pin,band,day-pin}/0000.png` 和 `versions/Light09/source/linen.gdshader:66–75` | 光照端已分开处理，片元着色却在给薄层系数赋值前读取了它，实机出现金线失色。整扣仍在，不能据此确认撤线效果 | 封存 Light09。先给全部工艺分支设置系数，再连续检查有线、无线、只留座、还原。检查相同图集与灯光、转身及换光后的实物 |
| `runs/Y4/{first,v3,v5,t296}.png`、`versions/Light11/source/shoulder.gd:38–63` 及 `game/art_lab/old_sea/motion/desk.gd:254–261` | 沿用运动台的 4× 多重采样。实机 1920 × 1080、前视单人，内置连看时渲染设备的分配约 620 MiB。三张 BC7 含 mip 约 64 MiB。单独上传首图另有约 64 MiB 的分配持续保留，分帧上传无改善。另有 S3 既有动作支撑的长帧。按时钟导出的影片不能证明交互帧时 | 保留 Light11 和原始 4× 同机位影像。在检视副本局部提供 2× 试走与 4× 近看，比较发梢、扣边和起停。不得改共享入口、砍运动支撑、删衣层或以平均速率代替整帧与显存验收。原始高密度支撑仍限试穿 |
<!-- fibula-end -->

<a id="optical-form-rework"></a>
## Ⅴ · 造型第一批 · 首轮白模退回

[原四格](../evidence/optical_form/construction/first_clay.png) · [首轮原稿与取样原件，仅留档](../evidence/optical_form/construction/first_clay_sources.tar.gz)。以下行号指首轮原件。只动在制的光学画法，不删旧资产、不改代理、折点、真实透过与导电。

| 首轮位置 | 违例和病因 | 在制修正与复查 | 留存边界 |
|---|---|---|---|
| `game/art_kit/B_media/optical/StrokeWidth.tres:5–6` | 六个控制点声明为五个，运行曲线在 0.75 后停在 0.54，整段笔尾只靠透明度截断。两种载体同时出现平头，宽窄不连续 | 让导入曲线保留第六点，查实际落点和原尺寸去色笔尾。两种截面、两件载体都须自然收尖 | 首轮仅保留作退回证据，不能从平口补亮片 |
| `game/art_kit/B_media/optical/branch.gdshader:53–60`、`stroke.gdshaderinc:20` | 偏锋的最亮部分偏离中线。按中心距离读图，支端接上了几何点却没接上窄脊，造成视觉假断口 | 从同一截面提取峰位，在实际共点附近按弧长将笔锋收回到连接处。收窄、撤支、不同角度及彼此无连接的折线都要复核，禁止补新线或灯点 | 旧取样与输入封存在上面的原件中。通过单件白模再作实色，审美待评 |
| [暗底复看](../evidence/optical_form/construction/edge_sampling.png)、[有背景](../evidence/optical_form/construction/first_color.png)的 [第二版原件](../evidence/optical_form/construction/edge_sampling_sources.tar.gz) `stroke.gdshaderinc:14–39` | 两端宽度趋零时，缩小过滤把片形平均值带到纹理外，在空中留下几块横条。横条与原画无关，且几道弧线和背后的圆形铭牌争主体 | 对截面和小片都按局部坐标限定取样支撑。收尖时整笔按像素覆盖连续降权，边界以外严格为零。白模、暗底与石壁同时核查，撤掉抢形的背景铭牌再看左右主次 | 此版保留为过滤失误记录，纹理本体与旧场景资产未删除。不得用加雾、泛光遮掩 |
| [偏锋内角原尺寸](../evidence/optical_form/construction/corner.png) · [取样原件](../evidence/optical_form/construction/corner.gdshader.txt) 中 `trace_line` 的 `u = mix` | 内弯两侧到像素的最短距离相同，垂足沿程却不同。越过分界线，峰位与宽度会跳一次，出现台阶 | 仍取真实折段的横距。内弯沿程在相邻有向段的角平分处汇到同一个顶点，外弯保留端点覆盖。按原图、挤窄、侧视和无支输入复看，不移动接点 | 保留原片与原计算，不用另贴一片遮缝 |

<a id="g1-travel"></a>
## Ⅴ · G1 检视笔触在投送时盖过主体

**2026-12-25 · 制作者对旧版组合用法的退修建议。** [原速 C/D 下排](../evidence/coil_snap/ice.mp4)约 2.75 秒，[长短按同刻](../evidence/coil_snap/duration.jpg)见[A01 取舍单](generative_presentation.md#a01-review)。

1. **位置**　[检视台建笔与叠画](../../../game/art_lab/atomic_studio/hydric/structure_rig.gd#L259) 259–265、289–301 行，[准备张力与重音](../../../game/art_kit/C_dynamics/coil_snap.gd#L33) 33–53 行，[行迹画法](../../../game/art_kit/A_carriers/optical/branch.gd#L96) 96–107 行。
2. **病因**　逐件取的是真实轨迹。检视台统一配色，多条投影在前后物件之间交叠。延后的一拍同时增加笔宽与亮度，准备张力又参与重音强度，容易把独立运动看成连接，把准备充分看成多给了力。C/D 同时换了笔触与材质，贡献大小仍须分开测。
3. **复核办法**　先核同一步原绘制者只画一次，分别关检视笔触和材质节奏。先评白模真实运动，标准光下再逐项恢复。若单独保留行迹供诊断，另看独立笔触从无到有的连续响应。只改副拍时，核对姿态、费用与接触不变，主势与内空仍能读清。仅换颜色或统一调暗无法检验时机。
4. **留存**　原片、旧图与检视工具原位保留。只限制这套叠画作为通用成品的用途。未判退独立线条资产、原网格或材料本构，未授权改造、替换或删除。

<a id="dense-front"></a>
## Ⅴ · 厚火多层重叠时内卷读不清

**2026-12-25 · 近墙火球试形，制作者退回这一用法的高值表现。** 归热羽本域独立维护，与聚放是否成立分开。仅试验并排候选，保留原资产与原值。

1. **位置**　[体积折叠](../../../game/art_kit/B_media/thermal/luminous_folds.glsl#L68) 68–83 行把已有内容写入细场。[原光学积分](../../../game/art_kit/B_media/thermal/luminous.gdshader#L19) 19–29、85–111 行分带、累积、消光和压肩。[普通操纵](../../../game/art_lab/atomic_studio/hydric/free_hand.gd#L123)另有高光压缩。
2. **病因**　早样在第 85、121 步沿世界深度取同一薄层。关细折时只见宽腹，开细折后仍有卷纹，开关 G1 强调均可见。实色沿视线叠加时，多个穿过亮带的面共同抬高背火一侧。仅开现有压肩仍偏平，单独提高消光可局部显出前后，但也伤及薄缘。此证据只定位了深层叠光的贡献，没有排除细场高值限幅。
3. **重构试验**　保留原载体、三维细场、`unshaded / blend_mix`、深度遮挡和实际照明。先看运动分布与独立白模，固定采样、原曝光、炉火与冲量，再逐项对照亮带宽度、穿层衰减与显色。根据局部场值和路径厚度决定透光，不规定暗缝位置。用普通炉火和持续出流复核薄缘，交原画法、候选、候选关局部强调与伴随层的同机位对照，核热、冲量及退火。
4. **隔离留存**　保留 `Luminous.tres` 与旧积分可复查，候选仅作可退回的介质观察选项。不得按装配、机位、案例编号换画法，不删旧样，不据此宣布介质通过。

**复验。** [首版材料对照](../evidence/gather_release/README.md#medium)在第 79、128 步重新取薄层，另验炉火、长流和同一发的原速三态。候选 [FoldedEmission](../../../game/art_kit/B_media/thermal/FoldedEmission.tres) 仅按工坊选项启用。运动与热记录相同。高值限幅、分带和薄缘仍需复核，未签收。

<a id="flat-flight"></a>
## Ⅴ · 空地第二版压扁与烟花状展开

**位置与证据。** [旧投送输入](../../../game/data/magic_v0_5/flow/assemblies.json#L1207)、[轴向引导](../../../game/world_law/capabilities/quadrature/mechanics.hpp#L47)、[斜撞转向](../../../game/world_law/capabilities/quadrature/live_flame.hpp#L164)、[亮痕取样](../../../game/art_kit/D_events/thermal/incandescence.gd#L89)与[端点](../../../game/art_kit/D_events/thermal/incandescence.gdshader#L72)。行号指返修前状态。[收束对照](../evidence/ground_burst/cause.jpg) · [去亮痕](../evidence/ground_burst/layers.jpg)。

**病因。** 第 125–133 步横向九成余量半径从约 0.60 m 缩至 0.12 m，中心与边缘还在轴向拉开。撤收束又会展开成竖轮。撞击时将单份速度改向并额外偏重两翼，腹部过早离开。加速燃烧逐段画线和最新端亮头又把这个空扇读成了烟花。只减亮度不能修正大形。

**重构与隔离。** 用户已要求返修。保留[原片与数据](../evidence/ground_burst/README.md)及窄锋适用的旧路径输入。先试有限厚度、相对运动与实际受阻的层次。急放花已有余量，不按法术、组号或落点切换资产。保留真实显色与光照分工，去色和关闭瞬光亮痕后复查厚度、受阻、翻卷与散失。保留旧证据，打空、弱输入和持续来流分别复核。

**第三版已交工坊，待评。** [同空域新旧对照](../evidence/rolling_bloom/comparison.jpg)第 135 步的九成余量半径以各自当前平均速度为轴，约 0.17 → 0.45 m。落地后校验[原始分布、去色、瞬光和实色](../evidence/rolling_bloom/layers.jpg)。[半侧遮挡](../evidence/rolling_bloom/fork.jpg)由实到处分两次急放。[受阻本构](combustion.md#obstructed-release)与[沿路运动](../../v0.5/flow_contract.md#spatial-guide)分层。未删旧记录。

<a id="travel-flash"></a>
## Ⅴ · 飞行中先铺开，撞墙缺少爆点

**2026-12-25　用户退回[首版](../evidence/gather_release/README.md#path)的后半段。** 聚集沿用。此处限制的是把沿面展开当作爆炸的用法。

1. **位置**　[510 初态](../../../game/art_lab/atomic_studio/hydric/phase_desks.json#L7909)、[首版投送参数](../evidence/gather_release/README.md#inputs)、[原有切向引导](../../../game/world_law/capabilities/quadrature/mechanics.hpp#L41)第 41–52 行与[首版扫碰](../../../game/world_law/capabilities/quadrature/live_flame.hpp#L178)原第 178–213 行。体积在[光源重建](../../../game/art_kit/B_media/thermal/luminous_transport.glsl#L198)中先压缩动态范围，[积分](../../../game/art_kit/B_media/thermal/luminous.gdshader#L85)按层累积。
2. **病因**　首版有前向推送，未处理离手留下的横向速度。第 130 到 136 步火腹已在展宽。接触仅去法向速度并小幅提高耗散，每份都朝上散。第 140 步石面受热很高，却没有显著的放热峰。现有光学高端还会合并强弱差。只把尾部画白不能修复动力差异。
3. **返修路线**　先在相同总力与功率上限下试独立的横向响应。按入射面、速度和现有余量试局部急放，检查接触前后的运动、退火与热账。再审三维去色体积。必要时在原有 `unshaded / blend_mix` 积分和独立投光中恢复局部强弱与明暗先后。移墙、撤墙、轻擦、换来源。另验持续出流和弱火，不以屏幕闪白代证。
4. **隔离**　首版输入、实况、原速与材质继续保留。聚火不借本项重做。原有单向引导、慢火和沿壁展开仍有独立用途。用户审美签收前不删除、覆盖原证据或宣布替代版通过。

**返修交接。** [同机位前后对照](../evidence/ground_burst/review.html#wall)和[空地版](../evidence/ground_burst/review.html)已交工坊。实作采用[可撤的路径收束](../../v0.5/flow_contract.md#spatial-guide)、[局部受阻反应与独立短曝光](combustion.md#obstructed-release)。沿用原有体积画法，另对实际发光位置和路径作加法曝光。白心与细亮痕的力度待用户评议。

<a id="os-finish-t0"></a>
### OS-FINISH-T0 · 三件独立工艺样的首轮，2026-12-24

本机根 `.local/old_sea_workbench/finishing/`。以下输入、原样、工具包与图像留存，不覆盖，不用于女法师。改动在 [F6–F10](old_sea_workbench.md#finishing) 的另存版次复核。读图不足仍回所在层，未经授权不清除旧件。

| 定位 | 可见原因及对应关系 | 另存做法与回看 |
|---|---|---|
| `scratch/fold00/recipe.json` 的 trace 末端、`fold01/forms.json` 的首片、`inlay00/forms.json` 的扣面。[forge.py](../../../tools/asset_pipeline/old_sea_world/workbench/finishing/forge.py#L142) 的减面入口 | 斜角侧向留量不足，路径终点越出 0–1 域。空间误差最小的折边也可能翻转二维面，原保护会退回全部 487424 个面 | 边上留实际收针长度。原形有规则经纬时沿两轴选折根，保留开口与高模索引。自由件保护边界和翻面。重排后逐片查重叠、穿洞和贴合 |
| `scratch/fold02/bake.json` 第 3–33 行与 `first/fold02.jpg`，[surface.cpp](../../../tools/asset_pipeline/old_sea_world/workbench/finishing/surface.cpp#L32) 的域声明 | xatlas 按声明内地址复用实例。临时矩形复用一个地址，细线和整片分到相近面积，浪费大面积细节 | 保留每个矩形的独立缓冲。换面积再查外框占用和实际像素，确认窄域 mip 留量后另做图集 |
| `first/inlay01.jpg` 的石心、`first/plate.gdshader` 第 36–57 行、`scratch/inlay01/recipe.json` 的 cabochon | 回转体经线向极点聚拢。把整圈当作等宽笔触场使纹理呈放射状，色料密度和高光跟着失真 | 原参数保留给烘焙。通过数据另指定静止物料平面，令物料随网格，保留独立切线基。换光检查斜面和石心，撤嵌件查底座 |

#### OS-FINISH-T1 · 雕刻层的复开方向

1. 留存 `.local/old_sea_workbench/finishing/sets/01/{inlay,fold,swatch}/` 及 `edits/20261224-002124/edition`。首轮扣面在手工复开试验中缩入底座，见 `first/buried.jpg`。影响[写入](../../../tools/asset_pipeline/old_sea_world/workbench/finishing/forge.py#L83)与[旧海坐标](../../../tools/asset_pipeline/old_sea_world/workbench/studio/surface.py#L1)。
2. 控制网和笔道法线用 Blender 局部轴，工作台读写多分辨率层采用翻转 Y 的毫米坐标。首样位移的 Y 方向与笔压相反。重开验证时以 Blender 毫米直接喂给旧坐标接口，把整张雕刻面镜到背后。开间正确、点序相同都不能证明凸凹方向。
3. 只在跨接口时将目标和笔道法线变换到同一坐标系。把原笔道、手工改动与当前基网分开核对。另存改一片叶，复开后查变更范围、外缘不动、凸起方向、法线烘回和撤石后的承托。侧光和背面同看。
4. 这些样件不进人物，源文件与复开样均原位只读，随后只验新版本。第一版留作失效对照。

#### OS-FINISH-T2 · 织带反面

- `.local/old_sea_workbench/finishing/sets/03/fold/recipe.json` 的 trace 与[背视](../evidence/old_sea/world/workbench/tailoring/finishing/early/fold-back.jpg)，[挂接](../../../tools/asset_pipeline/old_sea_world/workbench/finishing/forge.py#L291)。
- 翻口为实体弯折，织线仍压在单层布面。背后出现零星断线，斜看尤其明显。抬起整条线会改坏接触，按相机裁切也不能得到真实背面。
- 从原片参数域做独立反面贴边，两口收拢，保留逐点回投。改变长度后重新量贴边宽度，沿背面与斜下复核。撤饰保留里口，再单独撤掉贴边。
- 03 原包和转台留存在对应目录，单独另存换版。只在独立布样试验，不给人物增加衣层。

<a id="os-colour-vram"></a>
#### OS-FINISH-T3 · 看样切换画幅时显存越界

1. 首版 `.local/old_sea_characters/dress/colour/meter/first/colour.gd` 第 19 行及 `switch.json` 第 204 帧。沿用了[原控制台](../../../game/art_lab/old_sea/motion/desk.gd#L251)的伸缩视口与[显隐](../../../game/art_lab/old_sea/motion/desk.gd#L482)。未读回图像、同一次连续试走，单次显存峰值 669.33 MiB。
2. 控制条与人物视口同属纵向排列，收起时多重采样视口从 1920 × 858 变成 1920 × 1080。切换帧纹理读数由 196 升至 316 MiB，随后回落。画幅变化导致渲染目标分配短时重叠。不可通过删试色色稿、减衣片、降采样或只报稳定段来解决。
3. 仅在试色入口固定渲染目标，控制条让出的是显示窗口。以窗口实际高度换算原始镜头的范围。检查开合画面中心、视场、拖动、显隐、不同光和切换前后重新播放时的逐帧峰值。
4. 首版与原记录留在 `first/`。旧试衣间、动作工作台、原始帧和装束不改。新入口单独回看。

<a id="os-colour-sole"></a>
#### OS-FINISH-T4 · 低后方看见左脚掌穿出靴底

1. [同帧对照](../evidence/old_sea/world/c2/wardrobe/colour/plates/15-sole.jpg)取自 `.local/old_sea_characters/dress/refit/actors/Refit21/body.glb` 中的 `MotionPart_000` 与 `Fit_A3`。Walk 第 540 个运动步，零基、9.00 秒，方位 142°，仰 11°。检查[短靴绑定](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/stride/bind.py#L108)第 108–119 行。[仅保留左靴](../evidence/old_sea/world/c2/wardrobe/colour/frames/issue-540-left.png)和[仅保留右靴](../evidence/old_sea/world/c2/wardrobe/colour/frames/issue-540-right.png)可辨左右。
2. 靴底原来是独立楦面，按高度和纵向位置在小腿、足和趾骨之间分配权重。人体保留自己的权重和足底轮廓。两者没有持续的包络约束。原版靴下也可见趾形，换成分区色后靴内出现人体识别色。只撤人体时棕色鞋底完整。可定位到两层相对位置失守，尚不能从投影量出深度，未断定静态余量和推蹬变形各占多少。另见[腰侧已有交叠](#dynamics-prototypes)和[本次复查](../evidence/old_sea/world/c2/wardrobe/colour/plates/16-lap.jpg)。
3. 获派 4.1.5 后在原足底、原步幅下另存鞋楦。先看两脚休息、承重、足跟离地和蹬趾时的人体与楦底剖面，先分静态和变形问题，再调整内底余量及趾弯区权重。按前掌与跟部支承检查鞋底和地面。回到 05、走跑、急停与反向起步同时看闭合、弯曲和足底接触。撤材质仍须成立。禁止按时刻藏脚、按视角遮挡或改全身高度。
4. 该处未处理。原试穿包和本轮所有问题帧留存。`.local/old_sea_characters/dress/colour/details/` 保留同输入复算和单件显隐。此项只影响鞋靴交付，不作为本轮进入造型的授权。

<a id="os-sculpt-contact"></a>
#### OS-SCULPT · 试色后整身高模的穿着检查

1. 原件为 `.local/old_sea_characters/dress/refit/actors/Refit21/{body.glb,reference.npz,supports.npz}` 的 A1、B1、C1–6、D1–3 和 E1。见[穿插帧](../evidence/old_sea/world/c2/wardrobe/colour/plates/16-lap.jpg)、[碰撞体与材料](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/refit/fitted.json)及 [D3 嵌入](../../../tools/asset_pipeline/old_sea_world/workbench/dynamics/publish.py#L375)的 `map_sheet`。足部另见[上一条](#os-colour-sole)。
2. 用实际骨矩阵、修形和衣片支撑还原动态显示面。回到 05 的 Spine1 局部，从 x=33、z=−12 mm 向前。静止 y=1050 mm，内衫约 96，束腰 D1 约 111，外襟 C4、C5 已至 117、123。几层上口在固定端外错穿。Walk 540 步，y=1115 mm 的斜披约 91，内衫约 95。贴里按多骨和形态键运动，D1–3 由 Spine1 支撑，原障碍未覆盖这条贴里轮廓。单调颜色和材质会留下真实的面交叉。
3. 保持原动作和外形控制，按穿法重新压合腰口缝份，由真实内衫和束腰截面生成贴体边界交回同一 D3 接触求解。检查固定边、受力面和细面各自的净空。前后柱形剖面与分色实机并看，撤金线、反向走跑和横风仍须成立。鞋靴另拟合足底和权重。
4. 旧包、旧动作和图板原位保留。新件只在 `.local/old_sea_characters/dress/sculpt/` 另存。以下试改的具体文件相对此目录。版本冻结于 `masters/<版号>/`，原始交接按工序留存。

**4.1.8 · S89 看样残留。** `masters/S89/sculpt/inlay.py:230–246`、`stills/S89/Squeeze/Walk/hip/00445.jpg`、`review/S89/legReversal.json` 和横风 223 的耳侧细绺。原靴底与腰侧可见露里消除。左手与髋间的剩余空间小于几层衣料，松线袢限制张开但不能保证每根手指都在褶外。内裙受压处仍有膝腿交线，松发与珠面存在亚毫米交叠。若继续返修，按掌指、膝腿与饰件的实测包络重核局部缝量和受力面，先撤片后整装复查不同操控。保留整装和无袢对照，待看样，不按帧修形。

**4.1.8 · S85–86 袖下侧褶。** `stills/S84/Squeeze/Crosswind/hip/00663.jpg`、`theatre/S81/Crosswind/mesh.f32` 和 `masters/S86/sculpt/seam.json` 的左腰省道。S85 与 S86 继续用同一支承，腰侧原问题已收，横风改向时仍见指掌穿过 C1。沿 B1 和 C1 相邻点看，两片布的间隔从 20 mm 一度拉至 177 mm。保留 S86 完整整装、先前原始受力记录和同机位镜头。在内系下沿比较线袢限距、原来不系两者，固定端仍由各自裁片负责，仅拉直时承力。若妨碍垂布或改坏原片，保留 S86。

**4.1.8 · S84 省道两端。** `forms/S84/B1-00-内裙.npz` 与 `review/S84/legWalk.json` 的 454、496 步。腰头交线已解除，后侧省缝过渡到宽面的边缘仍有一簇 A1 / B1 接触，按腰部剖面测得重合约半毫米。`stills/S84/Squeeze/Walk/hip-all/00445.jpg` 仍见另一种问题，即抬膝带起的松褶接触手指。原解不动，衣身局部收紧处保留平缝，内外片在放量处补回实际倒缝厚度。对照 781、动作和脱手，保留 S84 剥层。

**4.1.8 · S81–82 腰口。** `stills/S82/Squeeze/Walk/hip-in/00486.jpg` 看上去已平整，逐面核对仍在后侧 1001–1032 mm 高处留下里衫、身体贴身层和蓝裙的交线。`masters/S81/sculpt/inlay.py:357–363` 到腰头后仍允许活动面影响底边，接在暗系上端与腰头原收量交错。保留 S81 的运行解，单独使腰封下缘的收缝连续接回躯干，复核转身时上下两端。

**4.1.8 · S80 两个缝面交界。** `masters/S80/sculpt/inlay.py:353–361` 上端仍把所有外襟按同一锚骨收走，局部系紧处和已经随 18 路修形的下腰重叠。相交集中到 968–1015 mm 及前侧边界。初始 A1 与 B1 也有一段未覆盖的短交线。按立裁后的 A1 实际外表面量口，暗系向腰头渐变，固定区不再重复收。紧缝不依靠高密度自由解，减小区域，复查左膝运动带到的外层和原手势。S80 三段原始输入和求解原位留存。

**4.1.8 · S79 缝面随动。** `masters/S79/sculpt/inlay.py:50–78` 的暗系以及原下腰接触壳只把静态点分给多根骨，`masters/S79/dynamics/native/solver.h:41–54` 只跟骨旋转。在抬腿侧，原人体通过 18 路修形维持体量，实测制版高 830–1067 mm 的部分顶点相对制版姿势有约 8.6 mm 的修形变化。衣侧跟上骨但丢掉这段位移，S79 的内层随抬腿穿回。保留 S78 片、S79 原解、4410 二进制。将同一供体的稀疏形变增量和挂点一起传给工作台与 Godot，按子步插值，加回原点，在形变前后与原人体逐点复核；旧包读法不动。

**4.1.8 · S76 至 S78。** `logs/S76.log` 单侧截面未闭合，S77 增设对侧。`masters/S77/sculpt/inlay.py:38–70` 与 `stills/S78/Squeeze/Walk/hip/00540.jpg`。上端暗系进入裁片，立面在收褶位置恢复连续，局部复核显示固定缝份仍照自由褶压薄，出现贴里交线；原掌三角壳松手时又挂住了 C1 的活动下部。保留上一次剖面的制版用途，暗系处核对受力点到衣面余量，运动边界回光滑掌形。S76 编制日志、S77 原解、S78 腰下剥层保留。

**4.1.8 · R6 改做左腰暗系。** `masters/R6/native/contact.cpp:602–635` 用相同移动量约束自由接触簇，已有双侧承压的布在刹停时好转，快跑掌下仍会触及两层。`theatre/fast6/Walk/mesh.f32` 将相同子步频率提升到 540 Hz，几何上仍容不下自由鼓起的厚度。停止改最后一次推位和频率。回到 C2.4 的 02、05，依左腰内系把近身的上段侧褶做成有实际缝合面的省道，复核横切线与下方的活动余量，不改人体、动作或杖。R4–6 仅作工作台原生试件保留，原模型暂不采用。

**4.1.8 · S74–75 与 R4、R5。** `stills/S74/Squeeze/Walk/hip/00486.jpg` 为三角壳对照。`masters/R4/native/envelope.cpp:46–118` 的凸边界参与约束，接触簇合并后却可重新穿过，`masters/R5/native/solver.cpp:310–318` 末次追加推开能清除指尖问题，却把接触位置向内转移到躯干，松手后仍能检测到交线。`forms/S75` 逐面核对。保留两组原生解、源件和输入。不能将最后一个部位优先作为规则，回到共享接触的承压和滑移，允许极窄处压缩，复查进入、卸力和另一次相反方向的运动。

**4.1.8 · S73 掌侧深褶。** `masters/S73/sculpt/inlay.py:27–54` 同次收量后，C1、C3 的初始受力面与掌壳不再相交，但外侧低边在远离大腿处失去压量，C3 显示面还有约 0.7 mm。`theatre/S73/Walk/mesh.f32` 在屈指扫动时，接触壳与外襟有新交线。`masters/S73/dynamics/native/contact.cpp:519–618` 按局部相交求刚体簇，手指既不能随簇移动，又会转过多片布，挤压后失去原来的内外关系。压量改由与掌的距离和相对空隙共同限制，再用本机原输入比较可变凸体和三角壳。旧版原位保留。

**4.1.8 · S72 初始穿插。** `masters/S72/sculpt/inlay.py:97–121` 与 `panels/S72/guard0.npz` 实测。用手模原权重合成的连续外包面复核初始位置，C3 静态显示面相对内掌有约 4.4 mm 越界、受力点约 6.8 mm，C1 个别受力三角也与掌相交。`masters/S72/sculpt/fold.py:47–73` 所用的腕部量体止于前臂，分配不到指腹下缘。此时即使用面接触也已在错误一侧。将量体延到掌外廓，在制版姿势一次分配三层余量，同时给受力面和雕刻底面。S72 原始边界及整段保留。若进入运动后仍漏过，复核接触算法本身。

**4.1.8 · S70–71 松开滞后。** `masters/S71/sculpt/seam.json:2–6,113–119`、`stills/S71/Squeeze/Walk/hip/00485.jpg` 至 `00488.jpg`。加密的 B1 贴里交线减小，但 C1 在弯指下翻过拳峰后才松开。实测掌缘有近 9 mm 没有被原胶囊覆盖，屈指端和掌心之间缺连续接触面，细分后更易挂入。S71、S67 同机位保留。回查支承层，以手本身的蒙皮与曲面建一张连续接触壳，和腰里一样进入面间求解，先核收指最窄处再看整套松手和转身。

**4.1.8 · S69 支点压缩中止。** `masters/S69/sculpt/press.py:139` 从 `masters/S68/dynamics/surface.py:50–155` 的细分面取样，又施加一次 Loop 后，个别 B1 顶点有 22 路贡献。`masters/S69/finishing/loft.py:101–120` 直接取最大八路会丢失超过十分之一，已按原阈值中止。保留腰缝四路不变，改在同片受力面内按仿射相关性消去多余支点，复算权重和、一阶矩以及运动中的位置。S68 原解、S69 部分雕刻与失败记录原位留档，先对照再决定加密范围。

**4.1.8 · S66–S67 弯指深入。** `masters/S66/sculpt/seam.json:108–126`、`stills/S67/Squeeze/Walk/hip/00486.jpg`、`Squeeze/Crosswind/hip/00627.jpg`。指弧缩短了接触时间，C1 等面在被两侧同时夹住时仍横跨指节。B1、C1 的受力点距约 43、39 mm，近掌屈指末段宽约 12–17 mm。粗面及其插值能同时跨过掌缘和髋部，单改掌指碰撞形状会把压力转到贴里。保留前两个版本，回到受力三角，沿原裁片加密小范围高曲率接触，复查原 781、面积、质量传递和转身释放。保留原步幅和手势。

**4.1.8 · S65 指弧。** `masters/S65/sculpt/seam.json` 末段手掌、长指和拇根支承，`theatre/S65/Walk/mesh.f32`，对应共姿 `stills/S64/Squeeze/Walk/hip-in/00486.jpg`。上胯支承改善腰下，手被压到蓝裙时中指等末节仍超过以近节为轴的掌型边界。按各末节在 781 的重心和厚度连成两道横弧，观察原速释放和反向来风。左手关节行程不变。保留 S65 原模拟。

**4.1.8 · S64 夹层与腿。** `masters/S64/sculpt/seam.json:110–130,310–345,424–470`、`stills/S64/Squeeze/Walk/hip-in/00486.jpg` 及 `theatre/S62/Walk/mesh.f32`。前股漏点已收，最窄处指尖与髋侧不足以容纳未经压缩的各层。完整内穿时手指末节还在布内。左上髋向前转时，横向简化半径也会少几毫米；另在上膝和右腿屈折内侧找到接触带外缘。保留 S62–64 的间距、交线和撤袖。依实际 781 人体重新量侧面和屈折体积，按连续指节作接触输入，仍须看掌外缘、受挤层序和松手之后。动作姿势与角色本身不改。

**4.1.8 · S63 腰下。** `masters/S63/sculpt/fold.py:82–116` 与 `forms/S63/A1-00-贴袖.npz`。高近 950–960 mm、后斜约 150° 处，里衫沿收短后的行重取半径不全，仍带着较低处的臀围，越出 B1 约 3 mm。下缘五个点因大幅度收量被小褶限幅压回，另有原贴里平边误卷。将整段按同一条经线的高度差取新截面，保留针脚原件。先审 781 的实际收口再回动力。保留 S62 与 S63。

**4.1.8 · S61 校正归属。** `actors/S61/zones.json:96–99,192–195,261–265` 中 A1 和 `skin` 的贴身层 `lining` 共用分区色，麦黄点不能单独证明是 A1。`masters/S61/sculpt/seam.json` 第 1 组前髋支承以远端结束，`actors/S61/fitting.json` 的原腿段没有覆盖股前外缘。对 `theatre/S61/Walk/bones.f32`、`mesh.f32` 恢复逐面求值，463 帧右腿前部实际交线对应制版高约 672–716 mm（右大腿贴身层与 B1），528 帧左侧约 731–752 mm。两处低于 A1。A1 本身的髋下另与贴身层相交。此处更正上条初诊，存原图与交线。分别按两侧前股截面延续承托，贴里用贴身层连续插值沿髋部重收，分开复看三者，保留原动作与 R14b。

**4.1.8 · S61 分层复查。** `insides/S61/Walk/under/00463.png`、`00528.png` 及 `00543.png`。撤下 C1–C6 后在抬膝一侧能见到一小片 A1。`masters/S61/sculpt/fold.py:143–148` 让最下缘向上收 19 mm，但它还跟随更低位置的原腿根权重，`masters/S61/sculpt/inlay.py:59–92` 的接触壳取自原截面。制版最下面一圈与运动中的支承、裙面在弯折处实际不重合。完整穿搭中有外片盖住，不能当成解决。留 S61 整装、撤片、横风和二次转身。按截面核对真实交线，重做贴里入裙处在髋上的收束与骨重对应，再撤外片查两侧和近后角。不得按帧缩放里衫。

**4.1.8 · S58 束内互卡。** `masters/S58/dynamics/native/contact.cpp:687–722、775–803、947–962` 里，随同一束扫出的多根松丝共享根点，却互相按完整硬绳挤出。另有小障碍端部与曲线中段的接触缺项。`curls/S58/Walk` 收步处的伸长在分开线径后仍会发生。同输入下保留头、衣、首饰而撤束内硬接触，恢复自然下落。保留 S58。按同一束的作用范围声明松丝，主支承、其他束、点面和小件端部仍查接触。原试穿保持原格式和行为。

**4.1.8 · S55 细绺伸长。** `masters/S55/sculpt/seam.json:7–12`、`masters/S55/dynamics/fabric.py:242–277` 和 `dynamics/tuft.py:158–195`。取实际导段复核，8.4 mm 的同径支承也分给同根的极细丝。肩、后脑、耳饰与发束相挤时，单靠邻段长度约束难以传到发根，加密后仍有伸长。分开量主绺和同根散丝，按每束弧长沿用单向拉直约束，原近倒脚、冲刺、发尾回落与侧风复验。留 S52 和 S55 全套及实际帧，禁写动作相位或按角度避开。

**4.1.8 · S52 鬓丝的中段。** `masters/S52/sculpt/seam.json:3–7`、`masters/S52/dynamics/tuft.py:154–208`。后脑支点移高后，耳边最细两丝也能被主束带到珠侧。支点在珠外，但导段长 10.5 mm，长于珠身直径，弯折时少数截面穿过接触曲面。保留 S52 与 `curls/S52`，按原支承角色和珠径重分耳旁细卷的弧长，原路径、横风和新操控再看。

**4.1.8 · S48 肩前回折。** `masters/S48/sculpt/braid.py:99–119` 仍把旧发根权重的衰减带延至锁骨附近。两条引导本身均已到肩后，走跑侧视的发身仍在耳下先向前再回折，横风右鬓第 4 绺外圈偶尔擦进珠子约 0.3 mm。对照 `masters/S48/sculpt/plait.py:7–12` 的实际发径，在制版上沿新导线提早过渡，重调该绺由粗到细的分配，原视角与侧风复验。S48 整装与 `curls/S48` 原样留在试穿区。

**4.1.8 · S45 回到承托。** `masters/S45/sculpt/braid.py:64–104`、`panels/S40/fitting.json:1835–1880` 和 `curls/S45/Walk/top/00528.png`。坐标统一后，肩外引导在加速时贴袖回弯，接触半径 3.5 mm，受托的长卷本身半径可达 18–23 mm。原有曲线末端的硬权重也不能总代表整绺实际位置。回到 781 原截面量体，核对束径、抗弯和每绺到承托曲线的实际距离。原头、刘海、松绺与腰部参数保持。保留 S43–45 的实机原图。

**4.1.8 · S44 卷尾。** `masters/S44/sculpt/braid.py:73–122` 及 `curls/S44/Walk/outside/00528.png`。同圈跟随去掉了长刺，但给主线分组时尚在导入坐标量距离，实际引导线在 781。两组弧线在肩上分流，外侧细线承担太宽的可见主卷，夹出反钩，二次覆丝另选主线也会飘离。统一用 781 比距离，细丝继承母绺，按承托范围复量肩前导线的有效截面和发根过肩段。保留 S44 和原活跃引导。

**4.1.8 · S43 窗口。** `views/miniS43/first.png` 至 `large.png`。`game/art_lab/old_sea/sculpt/sculpt.gd:44–66` 首试沿用 2× MSAA，1080p 工作台切换后显存观测约 669 MiB。高密度衣片和回装线已占大半，两个多采样缓冲还在吃显存。单独调整检视的采样方式和画布，保持实际密面，复看 1080p 的双线、头发、移动和窗口开销。保留起始窗口图及观测，正式拓扑预算不在此申领。

**4.1.8 · S43 肩前长绺。** `masters/S43/sculpt/coiffure.py:101–136、213–249`，`masters/S43/dynamics/tuft.py:88–114`，`stills/S43/Walk/head/00528.png` 和 `theatre/S43/Walk/fasten/00521.jpg`。肩前低面按空间近邻分配，相邻支承在转向时分开，密截面沿圆周取到了不同母束，过肩弯曲时夹出长刺。沿材料长度选整绺母线，保持同一圈在一条线的同一位置，分开粗束、梢端和真实分支。复看过肩转折、俯视和侧风，不改变衣发动力或剪掉发束。旧高模、四组运动观测和 781 均保留。

**4.1.7 · S42 松卷下半段。** `masters/S42/sculpt/coiffure.py:104–134`。改后抑制了长弦偏差，沿珠子实测半径复看 Walk 687 和 Crosswind 649，右侧主卷宽面各有一处不足 0.4 mm 的擦入。在造型层收右鬓厚绺的中截面，向根和梢两端自然退尽，保留原弯度、受力和长度。原输入及侧面近景留存。

**4.1.7 · S39 长弦。** `panels/S39/fitting.json:1891–1898、2191–2209`。厚度改为 8.4 mm 后，左侧分开，右侧在 Walk 503、711 的引导段已绕开吊坠，密面弧在两端间向内补回，顶点仍进珠体。沿实际主卷留出更密的曲率支承，缩短同材料独立绺的导段，维持根、端、弯曲与扭转。保留 S39 输入及两路曲线，不做帧修正。

**4.1.7 · S37–38 接触尺寸。** `panels/S37/fitting.json` 的 `fibres.ringlet.thickness` 与 `accessories[].branches`、`masters/S37/dynamics/tuft.py:150–190`。完整导丝的半厚只有 1.3 mm，不能包住主绺和相邻导点间的弧高。珠坠按实形已有接触，密面仍会穿过它。测原截面和导线之间的距离，为独立发绺按原弯曲性校厚，复核近脸空间、侧风与走停。S37 保留两段全输入和原引导线，S38 保留未经改厚的装饰版。

**4.1.7 · S36 耳下空间。** `masters/S36/sculpt/jewel.py:50–81` 和 `masters/S36/sculpt/inlay.py:118–131`。`stills/S35/Walk/earR/00476.png` 是投影遮挡，但同组松绺在 Walk 522、Crosswind 613 的采样点已进单珠内，旧支承只量了颈和头，首饰只挂了骨骼。沿原挂点、珠身和环扣剖面为已有接触输入补短段，核对相邻导丝各束的实际厚度及不同操控。保留原头、原动作和完整前后组，不按步点或视角拧发尾。

**4.1.7 · S35 冠辫搭接。** `masters/S35/sculpt/coiffure.py:72–99、160–184`、`stills/S35/Spot/103-map.png、127-art.png`。左鬓上方来自耳后的卷结在最宽处从浅色上覆绺侧面钻出，截断发流。加小绺仍见齐口。回到原母束截面，重梳发根收进主卷的位置，把过耳的明绺挑到卷结外侧再渐收，背面的两束同查。保留 S33 和 S35 彩色、白模及发组分离检视。

**4.1.7 · S32–33 袖后屈摆。** `masters/S32/sculpt/mantle.py:119–125、141–159`、`takes/S32/Crosswind/nape/00074、00861.png` 与 `stills/S33/Walk/near/00479、00524.png`。斜向来风叠合前摆时，开袖上臂后侧余量消耗殆尽，另有肩胛外弧的贴里露点。取上臂局部轴，复核贴里半径，按袖山本有的依附增少量承托，向前臂和自由边全退。肩背外弧再查斜向。留原风输入和分色逐帧。

**4.1.7 · S31 肩后外端。** `masters/S31/sculpt/mantle.py:141–148` 和 `stills/S31/Walk/nape-id/00297.png`。承托恢复了大面，肩峰与袖根交接处仍有小片浅麦色，F1 外侧在向后三角肌过渡的弧上缺余量。按肩线截面延长托起段，在裁片上补弧，并复查上臂摆动、风停与长尾。留 S30、S31 的分组显隐及同机位实机。

**4.1.7 复看上身 · S28–30 左肩后。** `masters/S28/sculpt/mantle.py:90–147` 的日轮下固定有效，`stills/S30/Walk/back、back-id、A1/00222、00476、00588.png` 显示斜背披离开扣座后，在手臂前摆时沉入斜方肌和肩峰。撤掉里衫仍可见贴身层。单靠前方扣区、发束遮挡或变色无效。按颈侧至肩峰实测肩线和贴里外表面，调整同一背披的受托带和衔接，保留原设计起伏及全身。按原姿势、原握位、背侧俯视、侧风再检，源件与原发束版保留。

**4.1.6 · S26 扣下断层。** `masters/S26/sculpt/mantle.py:136–147` 将活动布残差权与肩骨的绝对坐标直接混合，在 `stills/S26/Walk/buckle/00476.png` 形成圈状错位。扣面没有穿插也必须退回。复用 F4 `finishing/sewn.py:9–36` 恢复挂点的原点偏移，扣缘以外逐渐归还布的支持，侧看衣片与背销。S25 和 S26 同机位、相同输入留存，不改变原动作、领口位置或扣径。

**4.1.6 · S25 日轮扣口。** `masters/S25/sculpt/mantle.py:104–131` 恢复了原画高模和动态衣片原有的插值，保住了扣心，压在金属底座下的窄边仍混入外面的自由布，`stills/S25/Walk/buckle/00222、00476、00588.png` 可见前披和开袖遮过扣面。按原 H1 座面、销轴和各片的接触深度做实物铆接，压区跟肩扣，离开卷边再交还布。另把 `jewel.py:65–71` 的短环上弧从钩线上错开，保留珠帽连接。原版、侧视、撤扣和换向留到复验，不前移金属件。

**4.1.6 · S23 织边。** `masters/S23/sculpt/weaving.py:14–18、91–130` 和 `stills/S23/Trim/left-id.png`。仅沿下摆取距，斜开口遇折角截断。C3、C4 逼近纸样角点的细三角片在凸起和浮点回读后有局部翻向。沿开衩两侧各自的回边收针，角平滑拼接，在最终写出精度下再限横向滑移和抬升。留白泥、撤线和原版走跑复核，保留未延伸稿。

**4.1.5 · S21 穿带。** `masters/S21/sculpt/shoe.py:274–309`、`stills/S21/Shoes/090-lit.png` 可看到软舌前区扁带站得高，绊环脚随中段抬起，绕带端头有缝。扁带沿靴舌和绕带厚度分层落下，绊环两脚单独压入皮面，绕带末端掖入同一张口。留这版侧视和屈踝姿态，近看和走动看完再换。

**4.1.5 · S19 鞋内。** `masters/S19/sculpt/shoe.py:17–31、76–94、121–157` 和 `stills/S19/Walk/Left/00540.png` 原样留。分掌后外底不再被脚掌穿出，但中底上盖平跨足底，沿条往内伸得过深，足面误取小腿牵引，在趾蹬校形与踝屈同时出现时挤入足背（左 494、580，右 602）。沿足底回折做凹床，沿条止在楦外，按足背实测胫骨贡献重分软口。重查原速、单脚和剖面前保留鞋楦，不准删脚或改步态。 另查到 S19 的沿条外展向量叉乘顺序相反，需让沿条朝楦外卷。

**S14 · 里衫夹层。** `stills/S14/Walk/under/00528.png` 与 `rear-under/00540.png` 仍有小漏点，后者沿贴里挽边，变化后高约 794 mm。`masters/S14/sculpt/seam.json` 首个接触环比衣面内缩 1.5 mm，受力点间的弦与动作修形也会吞掉余量。保留实测垂手夹层，先补回支承间距，复核抬腿受压面，避免用外襟掩盖问题。

**S13 · 垂臂与下摆。** `masters/S13/sculpt/fold.py` 的 `shirt / hip`、`stills/S13/Walk/rear-under/00540.png` 及 `under/00528.png`。大面积穿插已收住，旧贴里末端略超出第一道支承，下摆边有小点；781 站姿左前臂本体与髋间最小样点距约 4.6 mm，袖内侧厚度已经用掉这段空隙，撤件后看不到被遮挡的交线。取身体与手臂真实横切，压薄夹层，贴里按有包边的长度内收，复看原姿和迈步。保留对应原件。

**S11 · 回到 D3。** `masters/S11/sculpt/fold.py` 的 `hip / blue`；`stills/S11/Walk/under/00222.png`、`rear-under/00540.png`。静止时的围量与肘部已修。动态时下摆由多骨带动，抬膝时与单一骨盆刚体可相差十余厘米。内裙受力面只认识分离的腿和髋胶囊，无法感知两腿之间的贴里。保留全长 A1、腰和髋侧可撤件证据。用真实贴里截面和原蒙皮贡献构成连续接触面，先留原解再改接触装配。

**S10 · 内肘挤折。** `masters/S10/sculpt/fold.py` 的 `shirt` 及 `stills/S10/Underdress/wristR.png`，肘弯暗破口来自向相反方向的局部法线被同时推高。旧低密度面已有窄折和瘦长三角，直接抬高也使带边生出短尖。保留 S10，先对布面方向沿拓扑扩散，对过紧的内弧减压，再按新旧有向面积检查真实面、重新翻口，不靠关背面剔除解决。

**S09 · 单独看里衫与裙。** `stills/S09/Underdress/waist-hand-lit.png` 及 `waist-rear-lit.png`，`masters/S09/sculpt/inlay.py` 第 23–43 行只校正腰口，上髋仍沿旧裙的静息半径。0.927 m 处从髋心向侧边，贴里约 174 mm 而蓝裙只到约 171 mm。选择由上胯多道剖面分配里衫至内裙最小余量，外片一起保留顺序，另查动中折量和紧身层转移；保留 S09 和撤襟原图。

**S08 及 S07 留下的掌缘。** `masters/S08/sculpt/seam.json` 第 53–89 行带缘已补足，`stills/S08/Walk/left/00540.png` 蓝缝消失。`takes/S08/Crosswind/fork/01002.png` 以及 `stills/S07/Crosswind/open-lit/01002.png` 表明侧风后停步时外襟越过小指、手背。保留新带缘，按屈掌中心和拇指根部重新量支承，沿合掌用圆滑相接的体积，避免散指卡进织物。两版及开袖撤件检查都留存。

**S07 · 腰封上沿。** `stills/S07/Walk/left/00540.png` 可见斜披左侧漏出一小片深蓝。对照 `masters/S07/sculpt/seam.json` 的 `bandSupport` 末圈，止于 1109 mm，D2 / D3 交叉上沿达到 1128 / 1124 mm；在确切三角交线处 E1 与 D2 相交，高度约 1122 mm。保留 S07 合掌与层间顺序，按实际最高翻口补足带缘包络和次褶余量，再从侧前和前后方向回看。保留带缘前后版本。

**S06 与接触分支 R1 / R2。** `masters/S06/sculpt/seam.json` 的指尖分段、`masters/R1/native/solver.cpp` 第 261–262 行、`masters/R2/native/contact.cpp` 的 `impacts`。`takes/S06/Crosswind/fork/00796.png` 显示刚性小半径挤入重叠区；仅更改末次顺序会在指尖过窄时让手没入衣襟，全簇平推又把接触动量传到不该拉动的区域。S06 与 R1、R2 留作退回比较。用握拢的掌指面量级保留扫过接触，在层间结算前统一完成逐点推开，另核原片运动和承托，不把分段指尖硬绑到裙面。

**S05 · 屈指硬壳试件。** `masters/S05/sculpt/inlay.py` 第 59–87 行、`seam.json` 末尾掌指环截面；`takes/S05/Crosswind/fork/00796.png` 等。指尖贴近体表时，刚接触面无法替皮肤让位，卷住外片并拉出里衫。退回硬壳，在原有软接触半径内分掌、掌缘和屈指。重新检查挤压结束后两片能否分离，勿将刚壳导入后续整装版。

**S04 · 保留时间细分对照。** `masters/S04/sculpt/seam.json` 第 2 行；`takes/S04/Crosswind/right/00625.png` 白襟仍从开袖露出，且内裙与反搭在受力面仍有错层。240 Hz 四轮可以改变挤压结果，但没有改变套在掌指上的两段长胶囊偏离屈指的问题。按原手形与原手骨制作分段掌缘，回原步长同输入比较；保留 S04。

**S03 · 横风换向。** `masters/S03/sculpt/inlay.py` 第 59–86、111–130 行及 `seam.json` 的分支、支承解决原低腰异常；`takes/S03/Crosswind/fork/00664.png` 左髋仍可见一块内裙蓝。624–630 手掌与髋侧挤压，压入后 B1 / C1 / C3 的受力三角也发生穿越，分开后层序未恢复。先保留此套动作、密度和轮廓细分时间步与接触，核对掌指体积和髋侧余量，再看衣片双面。旧对照保留，不在蓝裙上开洞或按帧处理。

**S02 · 腰侧仍有窄而长的尖角。** `masters/S02/sculpt/inlay.py` 的 `make`、`stills/S02/Walk/front-id/00540.png` 和旧 [bind.py](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/stride/bind.py#L59) 59–95 行。外襟上口初穿恢复，内衫 A1 却沿用了靠全身欧氏距离选六个点的修形转移。例如腰部点 4448 约 38% 来自左前臂和旋转骨，摆手时拖拽腰片。腰下固定区绕 Spine1 转动，与实际腰椎带动的里衫相对滑移。须按衣面连通区隔离贴里权重和修形，腰口按实际腰骨重配。足够接近髋前、上臂和胸口的区域另查运动边界。保留原件、S02 包及位置轨迹。

**S01 · 压窄支撑面使内裙与襟互穿。** `masters/S01/sculpt/inlay.py` 第 22–53、67–78 行，`panels/S01/{shirt,turns}.npz` 与 `stills/S01/Walk/front-id/00540.png`。整圈受力点向窄缝压拢，粗三角长弦已在初始化时切穿相邻的内衫边界和外襟。运动后腰侧露出成片的蓝。保留原 21 的受力间距与夹层来向，窄缝改在真实束带端缝合，腰上和腰下分开做边界。静止先核三角交叉，再看整段。留原包与同一段 1004 帧支撑。

<a id="os-clasp"></a>
### OS-CL · Gaze02 斗篷扣处跳褶

**2026-12-25 · 用户指出扣边衣料连续抖动。** [静息原片](../evidence/old_sea/world/c2/wardrobe/gaze/films/wait.mp4)约 3 秒看人物左肩日轮扣朝领口的双线。制作机 `.local/old_sea_characters/dress/sculpt/actors/Gaze02/dynamics.f32` 的 4411 数据，前斜披 E1 的 37 号点连着扣座，39、42 为邻近活动点，背披 F1 的 0、1、55 为固定点，56 在其间活动。以上为各片从零起的制版位置。参见[原肩扣缝合](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/sculpt/mantle.py)第 135–169 行、[胸前支撑](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/sculpt/drape/cloth.py)第 96–99 行和[衣内接触](../../../tools/asset_pipeline/old_sea_world/workbench/dynamics/native/contact.cpp)第 914–988、1077–1104 行。

**病因。** 旧整装的左胸上端和锁骨外侧支撑占入左肩固定缝口。贴身点按[原挂点](../../../tools/asset_pipeline/old_sea_world/workbench/dynamics/native/solver.cpp)第 330–338 行跟随肩部，贴身面受到支撑顶压时，只能由邻近的活动端反复让位、回弹。当前披投影落在紧靠针脚的边上，极小的活动端权重也会承受很大的分离位移。背披还受到开袖的反向压迫。在单一骨姿、无风和关闭层间接触的分别复放中仍能复现前披跳动。单撤左胸上端阻挡，前披恢复平稳，后肩仍抖。原片的金线与白布同跳，扣饰本身随肩稳定。

**重配和留存。** 保留原姿态、针脚、自由片、金线、材质和接触，按里衫与扣下的实际空间重新配胸肩承托，复核背披与袖山叠放。逐步查看固定姿态、静息、走转、提落、换风与收步，核对两侧和背面。去掉支撑仅用于定位，不作交付。Gaze02 原件、解压包、原片与试件保留，修订另存，不进入 4.2。

**肩后余量和试件 05。** [肩弧](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/sculpt/mantle.py)第 144–164 行给背披外侧留有绕过上臂的量。[垂线](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/sculpt/drape/silhouette.py)第 101–105 行沿用减弱次褶的做法，将这段肩弧也减至 28%。快跑回身时，贴身衫 A1 在背披 F1 的肩峰外侧露头，切断双线。试件 05 另把[上臂承托](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/sculpt/drape/cloth.py)第 123–133 行的高端移到肩骨并减小半径 7 毫米，连看 Review 第 547 步在开袖 G1 外侧新露里衫。留存于制作机 `dress/sculpt/studies/Clasp`。保留上臂本身的随动和支撑，在原版型上按肩弧、肩峰和扣下折返分别放量。翻口随原片，双线和去金线面共享同一段形变与法线，复查原速与侧后视角。版型回改另存，保留原 Drape02、Gesture04 与 Gaze02。

**Gaze03 · 另存待看样。** [肩弧与承托](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/sculpt/gaze/shoulder.py)将前胸支撑的高端、锁骨两端与针脚配到同一左肩空间。原上臂承托沿轴下移，保留上臂随动，扣旁折边加回双层布的重量与抗弯。E1、F1、G1 的修改以 `R2_肩弧与扣下翻口` 随 781 制版另存。保留前肩固定缝口和后披自由段，未改通用解算。复查 [静息同机位](../evidence/old_sea/world/c2/wardrobe/clasp/pairs/sequence.jpg)、[回身侧后](../evidence/old_sea/world/c2/wardrobe/clasp/pairs/back.jpg)与[换风再起](../evidence/old_sea/world/c2/wardrobe/clasp/films/turn.mp4)，未再观察到原连续跳褶与肩后露里。[记录](../evidence/old_sea/world/c2/wardrobe/clasp/README.md)区分同输入复看与新增风序。

<a id="os-gaze"></a>
### OS-E · Gesture04 注视与合睑

1. **位置**　[整头装配](../../../tools/asset_pipeline/old_sea_world/c1/r09/fitting.py) 第 139–176 行。[Gesture04](../evidence/old_sea/world/c2/wardrobe/gesture/README.md) 的 body.glb 第 0、2–7 号网格与 motion.json 的 Head。R09 的 head.gd 第 12–15、51–53 行是眼妆浓度。
2. **成因**　角膜与虹膜随头骨，朝向变化完全由颈头带动。原 18 个修形只覆盖肢体，睑缘没有闭合行程。要保持脸型和眼裂，不能直接缩窄眼白或把高光贴在虹膜上。
3. **修订路径**　只在另存件上按原球心转动虹膜与角膜，保留泪阜位置。按 33b 两侧真实睑缘的开量分别处理上睑下覆、下睑上托和睫根随动。注视取自人物意图和原有头部姿态，合睑有独立时间过程。正斜侧和仰角查半闭、全闭、回开，再看转向和反向输入。
4. **保留**　Gesture04、R09 及 33b 原件和默认入口不动。新增层能撤下对比。只按[高模收尾](old_sea_character_production.md#gaze)交样，不替用户签收。

**闭眼试件与背光。** 另存试件 Eye02 的 `pipeline/lids.py` 第 66–80 行在睁眼褶线上均匀补厚，闭眼后折线和开眼时的暗色仍很重。Eye03 同文件第 71–84 行以同一球面深度展开褶皱，外眼角处把皮肤压入角膜，斜看闭眼时露出一点亮白。以 Eye02／Eye03 的正斜、侧仰和白模为反例，沿原眼框实测不同截面的外轮廓，限制后缩，随上睑展开释放褶内原有的遮蔽。检查两端、半程与闭合，保留睫毛、泪缘及两片真实角膜。Eye05 在折返背向海窗时，原 [water.gdshader](../../../game/art_lab/old_sea/c1/r09/water.gdshader) 第 2、9–20 行只收直射光，主光离开角膜后两眼发涩。收尾件的角膜单独对检视台已有环境色和能量响应，按真实曲面反射方向取天光明暗。保留直射、阴影和原虹膜。关眼动可回原材质。旧整装与各试件、局部近景保留在制作机，不改 R09 入口。

**反向风下的杖与衣。** [Gesture04 的手部接触层](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/sculpt/gesture/contact.py) 第 10–23 行读取并沿用 4411 原表，制作机 `dress/sculpt/actors/Gesture04/dynamics.f32` 从零计第 36 条为 StaffSocket 同骨段。两端原半径 11 毫米，杆身表面含细节局部略超出；受力布片和双金线之间还有雕刻起伏。复现输入 Landing 的第 307 步、Gust 650 一带右袖，Breakers 657、Round 778–792 一带斜襟，原速中布沿有时切进木杆。Return 第 329、333 步指尖只是一瞬，Breakers 437 的衬裙贴膝从外层未见露肤。另存试穿时先仅补杆身接触余量，对比同输入正反面、背向风、无风停驻与换序急停，排除隔空或把布面架起的做法。保留原动作、表面、手部接触、风场、阻尼、全套原件及试件，不能按风向和段名修位置。

**杖身余量试穿。** P24、P46 都仅扩大第 36 条的两端，分别到 13.4、15.6 毫米。实际杆身外圈约 10–12 毫米。整件衣料会继承早先每次接触的差异。P24 在 Breakers 810–816 的内裙与膝部出现连续交叠，P46 在 1308–1320 的左掌与袖边出现连续交叠。因此保留 Gesture04 的接触表和原受力过程。只在还原高模细褶时，依同一时刻的真实杖轴、半径和布面位置，给过深的细节留局部厚度，金线与布面同移，向外及向轴心平滑收敛。原解和修后形态都需看袖缘、斜襟与落地，换反向输入再查。不能把这层厚度当作新的物理响应，不能在停走、改灯或转动镜头时改结果。保留试件、原输入和最弱的 Reversal 363。

**高模细褶试件 Relief01。** `scene/relief.gdshaderinc` 第 19–37 行在轴心 6 毫米内过早收限，Reversal 363 的衣角与第二组新风向 Undertow 447–448 仍可短暂切入。以雕刻层的压缩曲线处理，保留正的径向斜率和近轴上限，检查金线与底边是否分离，不能扩大整件衣服的碰撞壳。原片和试件随案保留。

**慢看闭眼。** Gaze01 的 `pipeline/lids.py` 第 83–98 行保住了外眼角，但上睑覆盖后，睫根上方至眉下的过渡在睑褶处局部仍过陡。正视、低角与白泥都能观察到一道硬影。保留首轮成片和可编辑母本，只在睑板下落时分段展开外层软组织，内层厚度、睫根、原眼型与瞳色不动。复看多向、逆光、半合和回开，避免靠减全脸光影掩盖折线。

**换向时的指背。** Fine01 的 `scene/finishing.gd` 第 39–51 行只还原了杖边布厚。原整装与本轮第一次极端输入中，左手指侧擦过 G1 开袖，右手握杖的两处指节会从 G2 垂袖冒出小点。Reeds 第 992–994 步在正斜面可见，Undertow 第 580、581 步及 Round 752 也需核对。由手部表面、关节姿态与衣料解出的实际位置辨别穿出和遮挡。仅在袖面还原末端软组织所占的厚度，双金线、正反面和底布共用同一连续变形。不能挪手、扩大整手阻挡或挑帧藏袖。保留原解、近照和初件，按左右手、换向、静止和新输入复查。若出现布面鼓起或僵直，回到原解。

**指节间的布面。** Fine02 的 `scene/relief.gdshaderinc` 第 46–50 行将并拢的两根手指分开处理。Reeds 第 993 步换角后原先的两个露肤点变成布面两个小尖包。保留两侧同帧和这一版，把握杖时中指、无名指的支撑连成共用圆脊。材料顺着指节过渡，空手张开时各指独立。仍由实际关节驱动，逐步查是否出现无故的脊线或遮挡。

**换序再查掌侧。** 新加的三段中，Narrows 第 625–627 步换脚回身，Fine03 的 `scene/finishing.gd` 第 10–23 行只照顾到空手的指尖和小指侧，拇指根部的掌垫还会蹭入袖面。按原掌缘截面补齐另一侧的软组织支撑，让金线和底布仍然一起贴合。保留原解、这次输入和对照，不挪动手腕。复查久站、反向起步以及其余原始输入。

**试穿窗口的回开残影。** 原 [R09 检视台](../../../game/art_lab/old_sea/c1/r09/portrait.gd) 第 34–35 行开启时间抗锯齿。将首个整装包解压从静息开始，固定 1440 × 900 的窗体逐步看第 176–197 步。上眼皮升起时保留了合眼的暗边，眼神光也会短暂变暗。白泥和不混前帧的实拍里没有同样的拖影。保留原包和同帧样本，只在 Gaze02 入口比较原有四倍多重采样与适量提高内部采样的细节。以睫毛、发际与面颊连续清晰为准，复查手动眨眼、原速回开和全身。原 R09 入口、眼皮形态与时序不改。

**收尾样件 Gaze02。** [眼睑与注视](../evidence/old_sea/world/c2/wardrobe/gaze/pairs/looks.jpg)和[原速近景](../evidence/old_sea/world/c2/wardrobe/gaze/films/arc.mp4)可与 33b 原眼位互查。[试穿窗口](../evidence/old_sea/world/c2/wardrobe/gaze/pairs/clarity.jpg)保留四倍多重采样，关闭跨帧混合，按窗体高度补细节。[布面](../evidence/old_sea/world/c2/wardrobe/gaze/pairs/contact.jpg)按现时的杖轴、指节和掌缘还原。28 组同输入未见原手指和杖身持续勾入。保留初态和两次小腿与内衬短暂相交的记录，不改步态。详见[复看条件](../evidence/old_sea/world/c2/wardrobe/gaze/README.md#return)。制作机 `dress/sculpt/studies/Gaze02` 保留试件、同帧近景和首个窗口包，Gaze01 工作件与 Gesture04 原入口保留。待用户看样。

<a id="os-gesture"></a>
### OS-H · Drape02 的手势与杖重

1. **位置**　[原动作层](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/sculpt/drape/movement.py) 20–54、57–83、125–178、181–237 行。制作机 dress/sculpt/actors/Drape02/body.glb 的 A11、A12、B02 等段，见[提杖](../evidence/old_sea/world/c2/wardrobe/drape/pairs/staff-up.jpg)与[空手](../evidence/old_sea/world/c2/wardrobe/drape/pairs/hand-run.jpg)。
2. **成因**　握型主要随步速档之间的过渡改变，提杖或落杖时腕在转，十五个右手指关节各自保持局部角。左腕和各指主要服从同一条前后弧，快跑时左肘、腕、指末节在同一拍换向。改上臂姿态后肩胛与前臂辅助旋转仍沿用旧曲线。站立与奔跑都容易看成端着手。
3. **重作**　按[五项任务](old_sea_character_production.md#hand-acting)另存原骨架通道。先从掌指、虎口、肩肘腕和旋转分配入手，对照杖杆半径及承重变化，再穿回原袖。既看同输入同机位，也换转向、起步脚和风向检验。收势后重新提杖，不重置布。
4. **留存**　保留 Drape02 整装、44 段动作、源件、图册、可操作包与试穿档案。只修改派工内的上肢动作及配套检视，不替换原版。保留退修试件与问题帧，独立交用户评议。

**合装中的手与袖。** 手势试件 Hand04 在 B02 携杖时右杖线太靠近外襟，Hand06 在 B12 接 A04 时开袖追到小指。Hand09 的 Crossing 连续输入在第 382、831 步仍能从侧面看到袖边或斜襟压入收拢的手指。原 [试衣数据读法](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/sculpt/drape/cloth.py#L15) 第 15–48 行，Drape02 的 `dynamics.f32` 第 37–42 号接触段为指尾、指中横桥和拇指。原横桥之间的指节屈伸后，布面仍可从中间进入。先修回摆弧和持杖的横向间距。只在另存的整装上对照沿近节至末节补接触的效果，沿用原手指摩擦、袖口和衣料。对照不改手部接触的试件，查正反风、收步和再提，保留试件、局部近景及原包。

**掌缘复查。** Hand10 只让开摆弧。左食指退出斜襟，AfterRest 第 1793 步右袖仍会越过握杖的中指。Hand11 沿手指补足接触，Reversal 第 205 步左袖仍能吃进小指根。原接触 72–74 号支撑了掌心、指中和拇指侧，小指根在第 72 号支撑的外侧。沿左手掌外缘补至小指第二节，保留旧支撑。复看快跑贴袖和静息掌侧余量，并与 Hand10、11 分开留存。

**转身遮挡。** Hand15 的连看在第 588 步，左开袖挡住掌面。近表面抽查指向拇指根部与袖约 1.7 mm 的局部交叠，持续约一个求解步。该处在原 74 号掌侧支撑的腕端以外。Hand16 只动提杖离地前的原接触和起止姿势，之后同一转弯里的袖形已不同。不能靠一组顺利回摆推断另一组也成立。对照补在鱼际处的短支撑，换急转、换风向、停后再起，普通掠镜与真穿插分开看。

**取舍。** 对 Hand15 只加鱼际短支撑（Hand15Pad），原位置的擦入未复现，但同样的额外支撑用在 Hand16 的起落节奏上，Hand17 在连续变向的停步后搭住前臂，缩短支撑的 Hand18 仍使袖尖在手前滞留。Slew 第 1261 步可从正、侧、后看到差别。先用 Hand16 的十段补足另存 Gesture01，保留原 74 号掌侧支撑。保留各试件、同输入回看及原 Drape02。

**掌根复核。** Gesture01 的 Slew 强风换向接 B31 折返，在第 499 步从袖口内侧能看到一小块掌根从金边内探出。对照[手部接触](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/sculpt/gesture/contact.py)第 41–49 行、原 72 和 74 号。逐指近查漏掉了腕与拇指间归属手掌的面。将复查扩到整手三角面，另试只随掌骨的短支撑，收在腕到掌根的厚度过渡处，避免沿拇指伸出、托住袖口。不得按帧或按风向修袖。原 Gesture01、Hand16–18 和反向近景留档，重跑折返与长停回垂后再选。

**手掌另一侧。** [折返内侧](../evidence/old_sea/world/c2/wardrobe/gesture/plates/palm-heel.jpg)左为 Gesture01，右为短支撑 Hand19。Hand19 与 Hand20 在 Slew 都能分开腕侧与袖边，Hand19 的左开袖在收步后更早滑回臂后。Hand19 另存 Gesture02。复查 Round 第 745、748 步及 Reversal 第 840–841 步，掌缘靠小指侧仍与翻边的薄面短时相交。第 43–44 行掌缘支撑的近端离掌根过远。另试向手腕移近并让支撑跟随小鱼际的外形，比较其对手指、双袖展开和长停后回垂的影响。保留原件和各次试穿。

**连续收步再提。** Gesture02 在 Crossing 第 831 步的斜襟已分开，左开袖却从掌前经过，在第 1079 步前侧仍遮住手背，换到持杖侧可见手掌。将整侧支撑一次向外扩大（Hand21）使部分折返的落袖变慢。Hand22 的掌缘合身，但换向风中食指仍有擦入。优先让近腕处承托小鱼际，收窄靠小指根的一端，复看第 43–44 行前后接缝、整套连看、横风折返和停步再提。保留各原件，既不缩袖也不加定时复位。

**两侧一起看。** Hand23 的左侧通过了 Crossing 收步，但 Slew 第 434 步右袖在握杖手无名指处擦入。Hand24 在 Reversal 第 689 步掌缘仍与袖有交叠。回到 Hand22 沿小鱼际的接触，保持掌指原形，只比较 [contact.py](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/sculpt/gesture/contact.py#L32) 第 32–44 行食指中段及指尾的覆盖。Hand25 在 Lift 再次收步时左袖端偏高，Hand26 保留这一段的回垂。以 Hand26 另存 Gesture03，继续按相同输入复看。

**原地起转。** Gesture03 的 A07–A10 单片从提杖待行开始。实际在倚杖时直接要求转向，[原控制器](../../../game/art_lab/old_sea/motion/whitebody_walk.gd#L245)还要从手腕较低的姿势过渡。此时 [seams.py](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/sculpt/gesture/seams.py#L12) 按各关节分别接姿，丢掉了杖底离地的弧线。Round 第 65–70 步、Relift 第 413–418 步和 AfterRest 第 1901–1904 步可复现，最深的杖底标记低于地面约 3.7 mm。保留 Gesture03 与原轨迹。接姿后在原地转身段按握杆的进出姿势修回抬腕弧线，复求臂弯并保留掌向、握点及杖轴。复看直接回身、提到一半打断、已提杖再转和停步换向。禁改地面、下肢和控制器，禁按镜头或帧号抬杆。

**Gesture04 交看样。** Hand27 在 [seams.py 的 lift_arc](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/sculpt/gesture/seams.py#L76) 按两端共同提杖姿势接回杖底的垂直弧线，仅调整四段原地转向的右上臂、前臂、腕和对应的肘部修形。保持掌向和杖在掌中的相对位置。保留 Hand26 的手袖接触，未改其它片段。试穿台复看原地两向起转、提到一半换向、落杖后转向以及二次起步。旧稿中被地面截去的金属包边重新完整，见[侧面](../evidence/old_sea/world/c2/wardrobe/gesture/plates/lift-arc.jpg)、[斜前](../evidence/old_sea/world/c2/wardrobe/gesture/plates/lift-side.jpg)。[掌根](../evidence/old_sea/world/c2/wardrobe/gesture/plates/final-heel.jpg)、[掌缘](../evidence/old_sea/world/c2/wardrobe/gesture/plates/end-edge.jpg)及[换风后垂袖](../evidence/old_sea/world/c2/wardrobe/gesture/plates/after-heel.jpg)分别保留旧试穿与返修。强风下仍会从前方短暂遮手，不能据此保证任意接触均无擦入。各试件留在人物制作区的 `studies/Gesture04/`，Drape02、Gesture01–03 原整装和可编辑工作件保留。

<a id="os-robe-motion"></a>
### OS-RM · 长袍受力与持杖动作

1. **范围**　工具根 tools/asset_pipeline/old_sea_world/c2 下 wardrobe/sculpt/mantle.py 39–87、89 起与 press.py 178–228，motion/gaits/M10.motion.json 6、646 起。试穿包 .local/old_sea_characters/dress/sculpt/actors/R09/motion.json 172、217、289 行对应蓝裙、短反襟与空手袖。见[层叠](../evidence/old_sea/world/c2/wardrobe/sculpt/plates/06-layers.jpg)、[慢跑](../evidence/old_sea/world/c2/wardrobe/sculpt/frames/after/Checks/front/00297.jpg)、[快跑](../evidence/old_sea/world/c2/wardrobe/sculpt/frames/after/Turn32/08/00528.jpg)与[收步](../evidence/old_sea/world/c2/wardrobe/sculpt/motion/13-recovery.mp4)。
2. **成因**　开袖覆盖肩肘，白襟次褶延伸进自由面。原运动在掌髋之间留下的间隙装不下全部衣层。回腿和手臂上摆同时牵动内裙与袖，低握向前倒杖。走跑与折返后短襟最低点仍比静止高约 10–12 cm，横风停下能落回。衣片翻卷有记录，复放相同输入，只撤 R09 杖杆接触，连看结束短襟会降回原位，换到折返反会卷得更高。杖与衣层的牵制会改变结果，单独撤杖不能消除翻卷。
3. **重作**　从受力片、开口和次褶分布改起，保留同一搭接与装饰。原骨架编辑支承、肘腕、提踵、杖轴和换向。按材料空间处理垂落与层间滑移，交[四项复核](old_sea_character_production.md#robe-motion)。用换侧、撤袖、收步与反向风分辨遮挡、接触及滞后。
4. **留存**　S89、R09、M10、旧录像与独立入口均保留。只另存获派的 01–04。不得拿单次截图替换旧版或默认签收。

**01–04 整装复查 · 2026-12-24。** 试穿 11 的背襟内折还会翻进腰侧。试穿 13 即 Drape01 把内侧承力处放到折口上方一层，保留两层间的活动量。[同一收步](../evidence/old_sea/world/c2/wardrobe/drape/pairs/recovery-study.jpg)留两次试穿。另在 Drape01 连续转向的第 362、610 步看见膝侧浅点。对应本机 `actors/Drape01/body.glb` 的 skin 第 2 面组与 fabric.B1、`dynamics.f32` 的大腿末端及小腿接触体（从零起 1–3、7–9）。高屈膝时贴身练功服的修形超过旧接触外廓。保留 Drape01，单独改 [cloth.py](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/sculpt/drape/cloth.py) 的膝前和小腿承托。按关节与材料取位，复查两侧高抬膝、白泥、分色、换风折返和停步。禁按画面隐藏里层或把外露染蓝。

**Drape02 · 2026-12-24。** [膝前分色](../evidence/old_sea/world/c2/wardrobe/drape/pairs/knee-mask-study.jpg)与[右膝试色](../evidence/old_sea/world/c2/wardrobe/drape/pairs/knee-right-study.jpg)复看，原来两次露里的浅点已消失。试穿 16 的 G1 在肩后与 F1 搭接不足。连转遇逆向横风时，第 363 步开袖越过上臂，露出整片内袖。保留[斜前](../evidence/old_sea/world/c2/wardrobe/drape/pairs/shoulder-study-front.jpg)和[斜后](../evidence/old_sea/world/c2/wardrobe/drape/pairs/shoulder-study.jpg)对照。试穿 17 即 Drape02。见 [cloth.py](../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/sculpt/drape/cloth.py) 51–99、155–161、201–203 行。按膝和小腿承托贴身裤，肩后两道布与布之间的线襻分别留 23、36 mm 余量，借开袖实际拉伸承力。已复查换侧与停风，[抬袖仍有活动范围](../evidence/old_sea/world/c2/wardrobe/drape/phases/sleeve.jpg)。保留试穿件于本机 `dress/sculpt/studies/Drape02/actors/`，不替换 S89、R09 或 Drape01。[局部挤叠、复放与整装限制](../evidence/old_sea/world/c2/wardrobe/drape/README.md#settle)随候选交看。

<a id="os-face-89"></a>
### OS-F89 · 整装近景头面与眼神

1. **位置**　[正面](../evidence/old_sea/world/c2/wardrobe/sculpt/frames/after/Heads/000-lit.jpg)与[斜侧白泥](../evidence/old_sea/world/c2/wardrobe/sculpt/frames/after/Heads/035-clay.jpg)。S89/body.glb 的 MotionPart_000、006–007，来源见同包 motion.json 第 9–12、108–124 行。game/art_lab/old_sea/sculpt/finish.gd 第 31–34 行调用 motion/finishing/colours.gd 第 86–121 行，blocks.gdshader 第 9–24 行统一反射。
2. **原因**　颧下斜面在白泥仍可见，口角收束生硬，额角主束起厚。试色覆盖直接替换眼球原低粗糙度，虹膜色阶又被归并。白泥与试色共用遮蔽，不能单凭这两张图判断脸长、暗纹来源或贴合误差。
3. **重构**　先在同一试穿包隔离覆盖，再用保留拓扑的可撤层改眼眶、颊、口鼻、颌和额角。眼表读取原顶点色及真实照明，绕看与换灯检查。白泥撤发、侧掠光和回装后均复核。按[清单](old_sea_character_production.md#portrait-rework)送审。
4. **保留**　原头、原整装、原配色与衣发运动均不覆盖，不以返修候选替换默认审片或签收正式材质。

**R07 第二遍整装回查。** 试件 r2b 的 `MotionPart_000` 颈部在 1.438 m 高度以下回到原灰分区，`008–009` 眉头部分埋入（`tools/asset_pipeline/old_sea_world/c1/r07/assemble.py` 初稿 28–37 行和 `portrait.py` 初稿 54–62 行）。检视材质读取整个表面时仅写了头区，眉毛上移时没有随额面前出。另存下一遍，先在原全表面给回 05 肤色，只在头面叠色，按眉头实际表面补偿深度。正面换光查眉尾与颈界，留存初稿和试装片供查错。

**第三遍退回。** 用户反馈不协调、缺少柔和感、与参考人相差远。第三遍保留在 `.local/old_sea_characters/r07/pass3/`。该版 portrait.py 第 31–64 行以局部抬睑、独立颊峰和小范围口角改形为主。整装正面瞳孔露得太全，面中与下脸仍各自突出，鼻下和唇角出现硬折。退回 33b，按 C0 和 r03 先定眶、颊、口鼻至颏的连续剖面，再调局部和发际。保留旧形旧光，原画方向与平视、斜侧、反向光同时评议。

**另存候选。** [R07 第八遍](../evidence/old_sea/world/c1/r07/README.md)保留原有眼位和骨权。前三遍及后续中间件留在本机，S89 仍可独立复开。冷光颧下阴影、仰角鼻底和眼神仍需评议，未替换母版。

**R07 多视角复看。** [左右侧与双斜](../evidence/old_sea/world/c1/r07/angles.jpg)显示原先仰角低估了唇部前突。见 `tools/asset_pipeline/old_sea_world/c1/r07/portrait.py` 第 60–75、77–97 行。颊面推进与口角上提相叠，鼻尖与下巴同时后移，侧面嘴唇更抢眼。若再返修，以 33b 中性脸逐层查单独的颊面和睑缘，先守住侧面鼻唇颏的前后关系，再看双斜口角是否自然收住。保留两版和原看样记录，未替换任何源件。

**R08 素面试雕。** 本机留存 `.local/old_sea_characters/r08/r1.blend` 至 `r4.blend` 及同名造型源。r1.py 第 64–85 行以正中线保护侧貌，人中柱和唇垫仍抬高侧面轮廓。r2.py 第 43–49 行下睑外半止得太齐，r3.py 第 32–39 行连眼窝内壁一起后推，闭合眼球与内壁相交。r4.py 第 92–94 行口角旁的颊面位移收得太急，出现短折。保留 33b，扩大侧貌保护，随原眼球间隙衰减、沿眶缘消散下睑体积、口周宽缓过渡。以同光双斜、仰视、侧面轮廓、眼球与眼窝相交检查再评。旧眉睫仅用在父版，不能在新额面沿用原深度。

**R08 眼部试件。** 下列位置均相对本机 `.local/old_sea_characters/r08/`。每版原工程和造型源各自留存，只用于回查。保留 33b 的原眼球、眉和睫，不将试件带回整装。

| 试件和位置 | 原因 | 另版修法与复查 |
|---|---|---|
| `e2.blend`，`e2.py` 第 124–136 行 | 泪阜用独立椭球，亮边与内眦断开 | 下缘收进睑缘，外侧沿眼表回折。正面、斜侧分开开关泪阜和泪线这一组，检查眼球交叠 |
| `f1.blend`，`f1/fibres.py` 第 22–24、47 行 | 以眼部的前后范围采眉尾，外侧额面超出范围时返回零，眉梢折进头内 | 沿额颞面重投，漏采中止并标出问题。复核双侧每束从根到梢的内外关系 |
| `f3.blend`，`f3/eyes.py` 第 87–96 行 | 复制原眼球做透明壳，隆起回到球面的地方曲率突变，斜侧亮点拉长 | 用三次衰减让隆起在边缘斜率、曲率回到球面，保留视轴。近看反向光和转面 |
| `f5.blend`，`f5/fibres.py` 第 70–92 行 | 上睫中段沿原束下折，正面在瞳孔上方露出一排短钩 | 减浅中段根部弧度，让外侧呈扇形。查眼睑正面、外眦斜侧和收梢 |
| `f7.blend`，`f7/fibres.py` 第 145–152 行 | 眉睫驱动只读形态键数值。面部单层静音时数值仍在，眉根留在旧位置 | 同时读取数值和静音标志。逐层比较归零与静音的结果，复开再查中间强度和恢复候选 |

**R09 · 33b 材质与阴影。** 以下本机试件相对 `.local/old_sea_characters/r09/`，保留原图与当时源码。各轮使用新的输出名，均不覆盖 R08、S89 和正式角色入口。构建或视觉复核不过的版本不装入交付件。

| 试件和位置 | 原因 | 另版修法与复查 |
|---|---|---|
| `v1/attribute.png`，`v1/source/host.py` 第 19、28 行与 `enamel.py` 第 44 行 | 发束出现彩色方格。UV 与顶点色同名，Blender 自动给后者加后缀，Cycles 的颜色节点读到错误属性 | 发束坐标、染色分名并验证属性域。正、侧、背面在 Cycles 检查发流，Godot 分别使用 UV 和 COLOR |
| `v1b/b_front.png`、`b_east.png`，`v1b/source/enamel.py` 第 116–118、131–138 行与 `sittings.py` 第 36、53 行 | 发色叠加时用偏亮的增益，受光面趋橙，肤色笔纹被过强的散射抹平，瞳孔内的反射缩小后不易读 | 下调发束固有色和增益，缩短散射距离、分开嘴唇和眼下的光泽，调整窗面立体角。正面看眼神，侧面查发束层次，逆光看皮肤 |
| `v2/c_west34.png`、`c_front.png`，`v2/source/complexion.py` 第 41–47 行与 `host.py` 第 42–50 行 | 侧颊二维噪声投影拉长为横纹，原有发束表面有发流，额头和编发外缘仍是硬切面 | 用沿颊弧的坐标和相交笔向。沿实际额面生短发，按每绺自己的截面和弧长添破边细丝。在双斜、逆光与整装运动中核验 |
| `stage1/g_0.png`、`stage1/ge.png`，`stage1/source/windows.gd` 第 6–13、46 行，`skin.gdshader` 第 32–33 行 | 鼻内与上睑漏光。M6 正交检视下大光源角度使毫米级小投影消失，局部斜率又无法说明内壁能接到多少环境光。白泥与无散射复查均可见。Z 也和原台随转键冲突 | 留小尺度阴影，以中性面半球可达率调低凹处间接光及直射溢出。正面、反向、鼻底复查。换键保留原控件 |
| `v3/high_portrait..day-sun.png`，`v3/source/enamel.py` 第 120–121、148–149 行和 `stage1/source/fibre.gdshader` 第 19–23 行 | 斜侧皮肤连续亮带，发束边缘出现亮针。固定亮膜跨过颊鼻，细丝的法线起伏放大了薄边反射 | 收窄皮肤亮膜覆盖，发束分开细丝、主体的高光和粗糙度，换光、转头与缩小复查。保留近摄的真实窗面反光 |
| `stage2/h_day.png`、`stage2/h_west.png` 与 `v4/f_west34-cloud.png`，`stage2/source/fibre.gdshader` 第 11–24 行、`v4/source/palette.py` 第 20–28 行 | 试穿角膜已随灯反光，眼白受睑缘遮挡仍不够。发丝亮点断续刺眼，受光侧呈整条反光。侧颊部分笔触过长 | 按睑缘表面与眼球的距离保留接触暗部。按切向分开放宽反射与透亮的细丝，减轻颊侧同向排线。逆转光位并缩小复核 |
| `stage4/j_front.png` 和 `stage4/j_low.png`，`stage4/source/skin.gdshader` 第 65–75 行、`fibre.gdshader` 第 35–52 行 | 薄散射过宽，正面颌缘过平，鼻腔深处过暗。反向光穿过每一束厚发造成橙色雾面 | 减小漫反射的绕射近似，用实际内凹程度连续调节遮蔽。对厚束和细发分开处理透光，换边、逆光与运动同查 |
| `v6/n_portrait..day.png` 和 `v6/n_back.png`，`v6/source/enamel.py` 第 156–169 行 | Cycles 两种散射直接相加，暗侧也有橙色铜丝。上身检视不使用这套节点 | 用混合的反射和透射代替能量相加，降低透色饱和度。逆光与暗侧各检查一次 |
| `stage6/warm3_angle.png`、`stage6/sky3_low.png` 和 `stage6/world3.png`，`stage6/source/lighting.json` 第 2–35、70–147 行 | 斜后方强暖光越过耳前弧线，在颊侧投出一大片亮斑。移远到后方后，过强的能量仍会吃掉白袍背面的褶纹 | 同时收窄入射角与能量，保留天空补光。复查正斜、仰视、后脑和整背。旧灯参数和整图只在本机留档 |
| `stage6/maa018.png` 与 `stage6/taa018.png`，`stage6/source/portrait.gd` 第 35 行开关对照 | 步行中单帧多采样仍会让亚像素眉睫、细发断成亮点。过多平滑又让转头时睫毛变软 | 只在头面试穿台保留时域抗锯齿，复查同一动作帧和连续转头。保留旧帧和默认 S89，记录清晰度与开销取舍 |
| `stage7/reloaded.png` 与 `stage7/freshshader.png`，`stage7/exact.gdshader` 第 59–80 行 | 开发进程强制替换缓存脚本与材质后有一次皮肤只受环境光。调法线、散射与重建同资源材质均无效，同一份着色器另载即恢复。未定位引擎内部原因 | 保留失败样本，交付入口不做资源热替换。用全新进程复开，连续切灯、单色皮肤、白泥、分区、妆色与撤回，看首尾的明暗及姿势 |
| `stage7/surface.glb`、`stage7/export.py` 第 51–54 行 | 通用包带有遮蔽数据，材质只声明了粗糙度与金属度。独立导入器读不到红通道的环境遮蔽 | 同一张图的红通道接入 glTF 的 Occlusion。复开包校对通道和外部资源依赖。通用材质仍只作静态交换 |
| `stage8/vanilla_front.png`、`stage8/optic0.png`，`stage8/source.py` 第 71–73 行，原包 `builds/portable/FemaleHeadR09.glb` | 通用交换材质在虹膜内碗上产生一圈反光。近白的透明外层又把瞳孔提灰。只提亮整层会失去清晰的深瞳孔 | 降低虹膜镜面反射，将窄反光移到凸角膜。用较暗的薄层近似透明反射，保留不支持折射扩展的查看器中的可见性。重导入正斜、换光和近景复核，保留旧包 |
| `builds/eyes/FemaleHeadR09.glb`、`stage9/without.py` 第 149–151 行、`stage9/hair.glb` 和 `stage9/all.log` | 法线贴图缺少显式切线时，接收端会自行补算。全头统一计算又遇到发束封口多边形，普通 GLB 中发束没有法线贴图 | 另取同一张脸的 Blender 切线和配对顶点流，仅对皮肤合回。保留封口和原始眼发数据，检查实际三角面与 UV、法线、交换约定及原生渲染 |
| `stage10/lit.blend` 中的 `03 · 眼表`，`stage10/eyegraph.log` 第 1–3 行与 `stage10/eevee.png` | Cycles 玻璃直接交给 EEVEE 默认预览时没有穿透角膜，反出整块蓝灰色，把虹膜挡住。只调灯会让问题在其他光位重现 | 另存试件。为 EEVEE 加独立的透明与镜面输出，保留 Cycles 原有折射和透过阴影。重开检查预览、正斜眼睛和原生渲染，通用包与 Godot 仍各用自己的材质 |
| `stage10/wet.blend` 与 `stage10/eeveewet.png`，`stage10/layersread.log` 第 4、6、8 行 | 眼表已通透，原检视用 EEVEE 场景关闭阴影，窗格反光的灯还会照亮鼻内与远侧发束 | 原试件留存。预览恢复投影和面光尺寸，镜面窗格关闭漫反射，检查 Cycles 光路、双斜和近景 |
| `builds/final/FemaleHeadR09.blend`，`stage11/prev_detail.png`，`stage11/enamel.py` 第 150–156 行和 `stage11/host.py` 第 88–95 行 | EEVEE 在 1128 像素宽的局部眼睑出现白点，低分辨率和同视角 Cycles 未见。集中于带有表下散射的皮肤，需拆开实时光照、取样与散射核检查 | 保留试件，对比采样、光照上限、散射开关与同尺寸正反光。只修实时预览，核对眼部和鼻唇放大、正常大小与 Cycles |

<a id="os-atelier"></a>
### OS-AT · 4.2 首样的鼻翼、碎发、腕口和肩褶

1. **位置。** 制作机 `.local/old_sea_characters/dress/sculpt/studies/Atelier/` 内 Proof、Cloth01、相应的 -Master 和 Cloth01-Source。后者留本轮 `tools/asset_pipeline/old_sea_world/c2/wardrobe/sculpt/atelier/` 返工前的源，`anatomy.py:69–91,106–146`、`contour.py:138–167`、`cloth.py:41–92`。Auditions 内 01high、02sample、03game 的 Still 116（eyes、closed、hand）与 176（clasp）并排。
2. **成因。** 鼻孔内外壁在正向轮廓里相近，缩减时仅靠法线与位置保不住暗部转向。额前绒发和大束同算，先损失了小截面。衣片铺回纸样后，仅在 781 大形和材料边取样，长三角跨过局部挤褶，袖口和入扣处沿褶脊的转光被截断。
3. **返修。** 分开鼻翼、眼口、发根与大束的选点，按形变和折口补游戏点。用同片的制版坐标核高低面偏差并补样，最后用切线法线还原未改外轮廓的凹凸。原着色、撤去烘焙和正式材料逐层看。同机位复看合眼、斜侧鼻底、手腕和双金线，补提杖、转身和逆光。
4. **隔离。** 两个试件仅在上列研究目录，保留源与复看条件。授权范围在 4.2–4.4，重建另存，不覆盖高模和退回原件，禁止从试件发布。

#### OS-AT.2 · 强制远档的鼻唇折面与内衫笔触

- 制作机同目录 `Cloth03/Field/body.glb` 的 Portrait33b、`Auditions/06cut/cut2/00116.jpg` 和 `05oil/hand/00116.jpg`。对应 `Cloth03-Source/anatomy.py:68–96` 与 `Cloth03-Source/atelier/weave.gdshader:42–60`。
- 眼睑和颈圈的必留点与整头缩减目标挤占同一批三角面，余下面跨过了鼻翼、唇角和额头转面。内袖和蓝裙也照用了白披的破色密度，近看压住了细褶。
- 远档单独保留颊鼻与口周的支撑，给眨眼与稀疏的鼻底环留余量。分衣料控制厚涂强度，用强制远档近看、合眼、背光和正常游玩距离一起复核，再看自动进退。不得靠禁止放大掩盖。
- 保留 Cloth03、制版、脚本与图样，只从新版本继续，禁止从该版发布。

#### OS-AT.3 · 三档内裙接触

- 同一研究目录 `Cloth04/{,Figure/,Field/}body.glb`，Fit_B1 的槽 0、1 与 MotionPart_000 贴身层。源码副本 `Cloth04-Source/cloth.py:22–34,74–89` 和该版 `atelier/weave.gdshader:3`。留存 `Cloth04-Source/overlap` 的动作、步号和世界坐标。
- 代理相同，显示层跨过小腿弧度的长边却因三档的三角面跨度而不同。首姿与大幅折膝时，原有腿部受力面没有覆盖细褶还原后的余量。单独加大全局碰撞半径会改变其他布面和发束。
- 只对紧邻腿部的内裙统一布点与翻边，在原有最后一层服装厚度处理中补上随膝、小腿与踝转动的渐变厚度。动态与外裙保持原解。复核同一套脚步及变风和三档连续切换，重查内侧实际三角面。
- 保留 Cloth04、源件和目测近景。4.4 另出一版，不从此处发布。

#### OS-AT.4 · 编辑本的衣片明暗碎斑

- 同目录 `Edit01/Atelier.blend` 与 `Edit01/studio.py:145`、`Edit01/preview.png`。三档的布和织边均涉及。实机同角度正常。
- 工作台把游戏绑定姿态的分裂法线直接当作 Blender 编辑面自定义法线。大幅相对转动后局部着色朝向变化，白披出现深灰碎斑。仅显示底色及相同网格改用变形后重算法线时均消失。
- 衣片和相邻缀线在编辑本按形变后的几何做平滑，头脸、眼、头发与硬件保留原法线。重开三档查姿态、视窗和眼周，正式着色仍以 Godot 的同片转印为准。
- 留首个编辑本和返修前脚本，另制编辑本。不得将编辑视窗颜色反写为实机的贴图。

#### OS-AT.5 · 强制放大的远档虹膜

- 同研究目录 `Cloth05/Field/body.glb` 的 Globe.R.001、Globe.L.001 槽 0 与 Portrait33b，`Cloth05-Source/anatomy.py:85–89,101–107`。看 `Auditions/29lit/lid/2-0/00116.jpg` 对同角度 0-0 与 1-0。
- 虹膜分色存在顶点上。最远档只顾瞳孔、外缘高反差，保下的中间点多在偏暖的内圈。插值把暖色放大，蓝灰部分过窄。强制贴近时鼻翼内壁也显折面。17 米处不易分辨，三档对读仍要保持同一人。
- 全身和远景共享虹膜分色密度，鼻翼内壁多留支撑。沿用原颜色、光学层、闭眼修形和视线。强制放大看睁眼至闭眼，再回 17 米复看。
- 隔离留存 Cloth05 和原制版、编辑本、首轮解压试装与原图。另存游戏版后核对近、中档与所有动作、布发、配色源件。

<a id="os-harbour"></a>
### OS-HB · 运行版首次采样和中庭布光试样

首版留在本机 `.local/old_sea_characters/dress/sculpt/studies/Harbour/Rooms/Optics/`。以下行号指该处 R1，原始整装 Atelier 和原中庭未改。

#### OS-HB.1 · 细丝闪点与睑缘

- `R1/harbour.gd:52–55,147–159`。同次自然合眼见 `blink1-184.jpg` 到 `blink1-190.jpg`。同帧 `blink2`、`blink3` 是 4× MSAA 加 FXAA 的原生及 1.25 倍采样。另留 `aa0-2.jpg`、`aa2-2.jpg` 与 `shade1.jpg` 的远景筛查。
- 睫毛、眉弓、额发为实体细束。单采样在亚像素轮廓会漏拍。时间抗锯齿能稳定远处轮廓，快速开睑时新露出的区域缺少可靠的前帧信息，离眼很近仍有短促的黑点。仅看静态睁眼不能发现。
- 正式视角保持 1080p 原生、现场光和完整发饰。近观单独复核多重采样与原有边缘过滤，进出近景保留同一副骨架与模拟。复看自然眨眼、转身横杖、连续推拉与停走。单列高开销的近景与切换。
- 这些是本次选型试样，隔离留图与原脚本。禁止以减少睫毛、改眨眼时序或放大远景人物代偿。

#### OS-HB.2 · 光雾与眼部反光

- `R1/court.gd:57–63,123–124,172–177`，`x3.jpg`、`x5.jpg`。此前试光 `q1.jpg` 为 2.6 米高度、0.81 高度密度，`q6.jpg` 回到贴地薄雾。灯位对照 `L1.jpg` 至 `L6.jpg`。
- 灰雾在低处过厚会盖住深色杖杆和鞋跟。原随行光过高，角膜能反射的亮部多落在上睑后，远处窗格锐度和前景相近，抢了眉眼的明暗关系。
- 保留薄地雾和真实投影，随行光在世界中固定相对方位，仅随人物平移。复核同一角膜在转头和换光时反光位置的连续性。长焦可用光圈和实距景深分开前后层，不给眼球补固定亮点，不对指定机位移动照明。
- 留首轮曝光与灯位。修改仅作用于独立看样室，角色本体与关卡灯光不带这些设定。

#### OS-HB.3 · 断栏与折返

- 本机同目录 `R3/court.gd:16,24–26`。试走 Quay 的 `walk/00640.jpg` 与 `old/00640.jpg`。原件坐标见 `game/art_lab/courtyard_slice/CourtyardMasonry.tscn:508–516`。
- 独立动作台的脚下是连续平面。原起点在石室的左半边，快跑向左折返时，根落在断栏内，鞋跟和裙底与石块重叠。两版同样穿越，起因在走区选址。
- 让同一套输入从有足够净空的地砖起步。所有机位和两版共用同一世界位置，重看左折、刹步和起点周围的障碍。手动长程与独立展室分开说明，场景走区不代替 C6 碰撞。不改速度、足锁、转弯半径，不隐藏断栏。
- 留存 R3 的输入及前后原帧。既有中庭、动作与路径全部保留。

#### OS-HB.4 · 原速拖影与切换瞬时占用

- `R3/harbour.gd:55–59,169–185`。比较 `walk` 与 `old` 同名的 00520、00640、00720。四种采样和连续切换记录见 `opt*.jpg` 及 `allocation.txt`。
- 远景的时间积累在静息时能稳住发丝，跑动时手、杖尾、裙边移得快，前一帧的颜色留在错位像素。进出近景切换时，多重采样与时间抗锯齿会重建视口附件，新旧缓冲短时并存。
- 在相同成像尺寸下比较固定的帧内采样、细丝覆盖、阴影与资源驻留。验收要看移动中张开的袖角和杖端、近景睑缘和取景推拉的分配尖峰。按角色所需整理内存，无权靠减分辨率或改动作过线。
- R3 和首次成本原样隔离保留。沿用原画稿、动作、相机和原资产，采样选项限独立展室。

#### OS-HB.5 · 独立窗口推拉余量

- 同处 `R4/traveller.gd:19–24,89–102`、`R4/surfaces.gd:18–28`、`R4/cuts.gd:29–61` 与 `R4/View.command`。首次从独立解压窗口连续操作见 `equipped` 和 `repeat`。Sail 主窗口推拉峰值 600.34375 MiB，只测子视口时未计入这部分开销。首次 Quay 在 12.24 秒有一次 274.73 毫秒间隔，复开同处未复现，不能据此认定是动作片段问题。
- 主窗口的呈现和切换也占驻留。素颜所有妆色权重都为零，仍加载试妆图。三个文件中同名衣片有相同的顶点、索引与权重，装载时却各建一份。无帧率上限时，显示帧数显著多于每秒 60 次的完整姿态，有持续重复绘制。
- 素颜延迟加载试妆，原试妆入口不变。仅在逐面数据相同且没有独立修形时复用显示网格。独立试走按 60 Hz 呈现，同步复测不限速、交叉推拉、换光、连续手动操作和重复启动，区分初次着色准备与持续开销。仍用原级别、原生 1080p 和完整动作。
- 原窗口样本、代码与帧记录已隔离。不得用原地改源、高速段减算、丢步或取较好一轮替代弱段记录。

#### OS-HB.6 · 独立窗口的操作提示与初次运行

- 同处 `R5/project.godot:5–27`、`R5/harbour.gd:78–118`。见 `timed/scene.log` 的第一次 L、首轮 Quay 与下轮 Quay1，及 `compact`。三档推拉已降至 591.81 MiB。保持操作提示后，从双眼切斜阳时还会抵达 600.22 MiB。
- 视口内部的测量遗漏了独立窗口和文字层的常驻资源。大批量二维绘制的默认缓冲超过这个检视窗的需求。冷启动后的首次走动也仍见一次约 0.29 秒的呈现间隔。停顿前后衣发单步正常，第二圈同段未复现。需分开测启动准备、绘制与姿态结算。
- 单独试小型二维批次和传输缓冲，确认图层、中文提示内容与三维绘制不变。启动期检查中庭材质变体的准备，动作开始后不按机位或片段预判走向。实机重测开关提示、换光、未缓存新实例和连续两圈。
- R5 的窗口样例与全部时序保留。只允许变更独立版配置，正式工程的渲染预算和共用设置保持原值。
