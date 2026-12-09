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
