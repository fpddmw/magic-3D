# 历史盘点 · 76 项资产组与代码审计

> 本文保留旧版本的分类与结论。现有文件、引用和处置见[本轮清点](asset_inventory.md)。

- **审计角色**：Track 1（`Asset-Inventory-Auditor` · 现有演出资产多模态清点官）
- **仓库基线**：`feat/world-assembly-0.1 @ 0eab170`（严格只读 `game/`，未启动 Godot，未写入 `.local/worktrees`）
- **依据规范**：
  - [docs/art_assets/v2/atomic_presentation_blueprint.md](./atomic_presentation_blueprint.md)（v2 五大原子库、100 项规范、`L1–L4` 与双轨四态）
  - [docs/art_assets/v2/registry_v2.csv](./registry_v2.csv)（`atom.A01..E19` 共 100 项机器台账）
  - [docs/art_assets/v2/execution_roadmap.md](./execution_roadmap.md)（`P0a–P0d` 垂直解耦、`P0-T01..T09` 与 `G01–G16`）
  - [docs/v0.4/visual_style_spec_v0.md](../../v0.4/visual_style_spec_v0.md)（`52.5° / FOV 30° / 18m` 相机、明暗对照厚涂风格化与锁定色板）
- **结构化机器台账**：[docs/art_assets/v2/inventory_audit.json](./inventory_audit.json)
- **多模态对比图板目录**：`docs/art_assets/evidence/v2_inventory/`（`board_01` – `board_07`，无头 Blender 4.5.3 LTS Cycles CPU + OpenVDB/RGB-Alpha 提取拼接）

---

## 一、审计方法、分级标准与全局汇总

### 1.1 多模态审查方法与 Blender 遥测口径说明

1. **四视图去色白模 + 拓扑诊断渲染**：使用无头 Blender 4.5.3（Cycles 16 spp + OIDN）对 `families/`、`chunks/`、`hosts/H01/models/*`、`atoms_v0_4/*.glb`、`props/*.glb` 及角色 `.glb` 共 37 个实体模型批量导出 **四联图板**（`52.5° 实战俯视白模`、`90°/侧面厚度 + 材质槽标注`、`3/4 近景线框`、`红色边界边/顶点色诊断`），并合并为 6 张高分辨率网格对比板（`board_01`–`board_05b`）。
2. **序列帧与贴图去通道显影**：提取全部 Mantaflow 8×8 流体图集、热力序列帧、F13 通道贴图、X06/X13 遮罩与 `media/{ice,rock,water,pressure,thermal}`、`props/textures/rock_face_03` 全部表面纹理（含单独 Alpha 蒙版显影条带），装配为 `board_06` 与 `board_07`。
3. **glTF 拆分法线导致的 `boundary_edges` 口径修正**：glTF 导出硬边与 UV 接缝时会拆点，导致部分真实闭合多面体（如 `cleavage_library.glb`、`cistern.glb`、`j09_bridge_panel.glb`、`v04_basalt.glb`）在 Blender 原始 `bm.edges` 统计中也会出现 `boundary_edges > 0`。因此本审计 **严禁仅凭脚本数字下结论**，全部以 **图板目视侧面厚度 + 线框穿帮 + View-4 红边诊断** 作为最终几何判定依据。

### 1.2 三级判定红线

| 分级 | 准入标准 |
| :--- | :--- |
| **`KEEP`** | 直接满足 `visual_style_spec_v0` 厚涂粗倒角/冷青灰-冷青白审美、无硬编码冲突颜色、符合 v2 空间域与存在论边界，可直接或仅需外挂五接口包装即可入驻 `P0c Atomic Studio`。 |
| **`REFACTOR`** | 核心造型、厚涂着面算法、物理逻辑或台架交互骨架扎实有复用价值，但存在明显缺陷：缺少 `fracture` 第二断面槽、`VCol G` 湿苔通道污染、硬编码青玉/暖橙颜色、`0.46s` 全局缩没、非池化 `OmniLight3D / AudioStreamPlayer3D`、或遭运行时池绕开降级。 |
| **`REBUILD`** | 违反存在论或核心美学红线，不可通过小修挽救：光滑假球（`F01_core`）、零倒角原盒（`F11_Column`、`H01_block_chunks`）、误借布幔/纸片冒充厚固体（`F11_FrozenPanel`、`F03/F08 chunks`）、变形 UV 球冒充岩石或极点破损尖刺（`H01` 4 件自然石与 2 件木件）、写实照片纹理（`rock_face_03`）、静态死拓扑（`F13_branch_net`）、无实体仅贴花（`H07_anchor`、`X03`）及手搓方块人/欧拉角动画（`humanoid_proxy`、`poses.gd`）。 |

### 1.3 清点单元分类统计（共 76 项）

| 分类 | 总数 | `KEEP` | `REFACTOR` | `REBUILD` | 核心结论 |
| :--- | :---: | :---: | :---: | :---: | :--- |
| `families`（家族载体） | 14 | 0 | 9 | 5 | `F03/F04/F08/F16/ice_floe/F10` 骨架可用；`F01_core` 光滑球、`F11_Column/FrozenPanel`、`F13_branch_net`、`H07_anchor` 必重做 |
| `chunks`（断裂切片） | 3 | 0 | 0 | 3 | `F03/F08/H01` 三套 `.glb` 几何全部太薄/无倒角，**保留 `manifest.json` 双槽与凸包机制** |
| `hosts_h01`（H01 宿主石木与脚本） | 12 | 0 | 6 | 6 | 4 自然石=变形 UV 球、2 木件=断口极点尖刺（全重做）；5 建筑石保留轮廓需减面+加断面槽+修 `VCol G` 误着苔 |
| `atoms_v0_4`（v0.4 物理原型原子） | 8 | 2 | 6 | 0 | **全库精华**：`compressed_matter_core` 与 `cleavage_library.glb` 达标 `KEEP`；其余 6 项均被 `EffectPool` 绕开，解耦后复用 |
| `effects`（瞬态特效原语） | 9 | 0 | 7 | 2 | `X03` 自毁假裂纹、`X05` 借用火星混用尾迹必废；其余需剥离内置灯/声/`queue_free()` 并接入池化租约 |
| `media`（六介质表现包与场景） | 10 | 4 | 6 | 0 | 冰/岩/水主材质纹理与 8×8 热力序列帧均为 `KEEP`；旧散片与自建灯场景 `REFACTOR` |
| `props`（实景石作Props与纹理） | 6 | 0 | 5 | 1 | 5 件石作模型几何/粗倒角/`UV2` 优秀，全被 `rock_face_03`（Poly Haven 暖棕照片纹理，`REBUILD`）拖累 |
| `spells`（法术运行时与序列帧） | 4 | 1 | 3 | 0 | 4 张 Mantaflow 8×8 灰阶流体图集 `KEEP`；运行时 4 脚本存在系统性降级与单施法死锁 |
| `materials`（共享基础着色器） | 1 | 1 | 0 | 0 | `cleaved_stone / swept_light / optical_shell` 内核扎实可直接复用并扩展色板 |
| `lighting`（风格化光影与机位） | 1 | 0 | 1 | 0 | `52.5° / FOV 30° / 18m` 与 `AgX` 环境准确；缺 `phenomenon_id` 令牌仲裁 |
| `actors`（角色模型与动作原型） | 2 | 0 | 1 | 1 | 角色与武器 `.glb` 面数合标（~10k），仅需清掉残留 `Icosphere`；手搓方块人与 `poses.gd` 全部重做 |
| `art_lab`（现有检视与测试台架） | 6 | 5 | 1 | 0 | 5 座核心工坊结构可直接拼装为 `P0c Atomic Studio` 壳与真实夹具 |
| **合计** | **76** | **13** | **45** | **18** | **复用率约 76%（`KEEP + REFACTOR` 58 项），18 项必须推倒重做** |

### 1.4 `registry_v2.csv` 100 项规范原子覆盖度统计

- **`HAS_KEEP_BASE`（25 项，已有达标底座可直接承接或微调挂接）**：`atom.A08, A12, B01, B02, B03, B05, B06, B07, B08, B09, B12, B14, C10, C13, C14, C18, C19, C20, C29, D01, D02, D03, D06, D07, D09`。
- **`NEEDS_REFACTOR`（46 项，已有几何/代码原型但须去硬编码、补断面槽/池化/门禁）**：`atom.A03, A04, A06, A07, A11, A13, A14, A15, B15, C04, C05, C06, C07, C09, C11, C12, C15, C16, C21, C24, C25, C26, C28, C31, C32, C34, C35, D08, D10, D11, D12, D13, E01, E02, E03, E04, E09, E10, E11, E12, E13, E14, E15, E16, E17, E18`。
- **`NEEDS_REBUILD`（8 项，现有资产违背红线且无其它 `KEEP/REFACTOR` 兜底，须重制）**：`atom.A01`（凝铸实体锋刃与破地晶簇母体）、`atom.B10`（草木与生机藤蔓）、`atom.C01`（晶体连续凝结与破土生长）、`atom.C33`（草木顺势抽枝）、`atom.E05`、`atom.E06`、`atom.E07`、`atom.E08`（施法/松手/受击打断/回正高精动作）。
- **`NET_NEW_GAP`（21 项，仓库现存完全空白、P1–P2 必须纯新建）**：
  - **P1 关键路径缺口（8 项，`GS4_water_mud` 7 项 + `P1_curtain_load` 1 项）**：`atom.A02`（有厚度连续流体弧面）、`atom.A05`（连续流体幕/分水壁）、`atom.B04`（泥浆高粘表现包）、`atom.C02`（清水涌生汇入）、`atom.C03`（泥浆成团拱起）、`atom.C08`（泥浆塌陷粘附）、`atom.D04`（泥点飞溅）、`atom.D05`（泥滩厚沉积）；
  - **P2 新介质与物理交互缺口（13 项）**：`atom.A09`（流体/浆体团核）、`atom.A10`（路径流带/旋柱）、`atom.A16`（双端门框载体）、`atom.B11`（金铁）、`atom.B13`（雷霆电弧）、`atom.C17`（液团并合）、`atom.C22`（熔岩结壳）、`atom.C23`（固壳撕裂露芯）、`atom.C27`（分岔流道改道）、`atom.C30`（外术断绝交接）、`atom.C36`（双端门径放行）、`atom.D14`（导电亮核余弧）、`atom.E19`（重压/寒霜/厚泥阻滞步态）。

---

## 二、多模态读图实证日志（8 份图板逐一核验）

### 2.1 `board_01_families_fronts_veils.png` — 前沿、波动与幕布家族

- **目视结论**：
  1. `F03_narrow_edge` 与 `F03_wide_crescent`（均 `2,660 tris / 1,524 verts`，厚度 `0.0915m`，含 `UV2`、`VCol` 与 `4 ShapeKeys`）：52.5° 俯视与近景 3/4 呈流线型单向新月锋面，拓扑规整（红线区标出开放后缘与翼尖）。`F04_wave`（`3,200 tris`，直径 `2.04m`，厚 `0.2138m`，`2 SK`）为带径向厚度阶梯的闭合环面，存在 1 条径向 UV/法线接缝。两者 **仅可承载 `atom.A03/A07` 开放空气/波动前沿，严禁直接冒充 `atom.A01` 闭合厚固体弧**。
  2. `F08_ArcVeil` 与 `F08_FlatVeil`（均 `17,156 tris / 8,584 verts`，`0 boundary_edges` 闭合双面波浪布幔，含 `5 SK`）：波褶在 52.5° 下光影可读性良好，适合 `atom.A06` 薄层护盾/风幕，但单幕面数偏高且完全不具备砌筑/冰体厚重边缘。
  3. `F08_thermal_wicks`（`144 tris / 288 verts` 退化点线簇）：白模下呈多根零体积水平线段，完全依赖 `fire_veil.gdshader` 运行时沿视线膨化，不可作普通无光白模检视。

### 2.2 `board_02_families_pillars_nets_sigils_v04.png` — 核体、冰柱、枝网、符印与 v0.4 原型

- **目视结论**：
  1. **`F01_core.glb`（`REBUILD`）**：`89,404 tris / 47,947 verts` 极高密叠球（`Core / SoftCorona / Lens / PressureShell`，`2.42m` 立方框），View-1 与 View-4 下呈完美台球圆度，密密麻麻的纬线极点挤死线框且 `0` 材质槽、`false VCol`，完全违反 `A08`「严禁光滑球」红线。
  2. **`v04/basalt.glb`（`KEEP`）**：与 `F01_core` 形成鲜明对照——仅 **`3,441 tris`**（约为 `F01_core` 的 1/26），却由多块错落、带有明显粗倒角切面的玄武岩板块咬合包裹核心，去色 52.5° 下棱面明暗对照极强，是 `atom.A08` 理想底座。
  3. **`v04/cleavage_library.glb`（`KEEP`）**：16 件切面母体（`Stone_00..07`、`Timber_08..11`、`Ice_12..15`，共 `6,736 tris`，平均 `252–684 tris/件`），侧面厚度扎实，平劈与斜劈倒角清晰，并完整携带 `VCol`，应直接作为 `atom.C10 / D07` 与后续 `H01` 重拓扑模板。
  4. **`F11_Column`（`REBUILD`）**：`224 tris`，`1.6×1.4×1.8m` **100% 零倒角 90° 直角方盒**（每面只是 5×5 均分网格），毫无冰晶或石柱体量剪影；**`F11_FrozenPanel`（`REBUILD`）**：`16,868 tris` 直接搬运了 `FlatVeil` 的柔性布褶，拿布褶冒充冻结冰板严重穿帮。
  5. **`F13_branch_net.glb`（`REBUILD`）**：`26,880 tris` 静态三叉枯枝硬模型，固定死拓扑既无法表达任意 `(node_id, edge_id)` 电网/黏网图，面数也过高。
  6. **`F16_sigil.glb`（`REFACTOR`）**：`4,200 tris`，由 7 组薄至 `0.009m` 的立面刻纹片构成（带 `wrap_relic` 形变键），刻线造型干净，需补充地面环线与金石刻度槽。

### 2.3 `board_03_chunks_exploded.png` — 三套预设断裂碎片库

- **目视结论**：**三套切片几何全部判为 `REBUILD`，仅保留其 `manifest.json` 双材质槽（槽 0 外表 + 槽 1 `fracture` 断面）与 `SolidTemplate` 凸碰撞体架构**：
  1. `F03_arc_chunks.glb`（`3,802 tris`，7 块）：切分自 `F03_wide_crescent`，保留了 **`0.0915m` 的极薄壳厚**，在 52.5° 下像撕碎的纸板弧片而非闭合冰刃块。
  2. `F08_panel_chunks.glb`（`21,064 tris`，9 块）：直接按 3×3 硬切了波浪布幔 `FlatVeil`，碎块没有厚壁截面与倒角，View-2 侧面看如同飘浮塑料薄膜。
  3. `H01_block_chunks.glb`（`84 tris`，5 块）：与 `F11_Column` 同样是 **零倒角纯正方切块**，几何精度过于粗糙，必须换用 `cleavage_library` 风格化斜劈棱块。

### 2.4 `board_04_props_masonry.png` — `props/` 建筑石作与 J09 桥板体系

- **目视结论**：`props/` 全组 5 件模型的 **白模造型、粗倒角（≥ 0.06m）与 `UV2` 全库第一梯队**，侧面实体厚度达 `0.435–1.55m`，52.5° 去色下体量清晰：
  - `cistern.glb`（`14,874 tris`，`2.46×4.16×0.70m`）与 `cistern_wall.glb`（`1,312 tris`，`0.47×1.23×0.70m`）：蓄水石槽与断壁接口精准，可直接承接 Studio 水渠夹具；
  - `j09_bridge_panel.glb`（`3,310 tris`，`2.46×2.48×0.435m`）：弧形四砌筑块石桥板，砖缝倒角在 52.5° 下极其醒目，但仅单材质槽，需加第 2 槽表达 `B15` 接缝咬合/新裂；
  - `j09_bridge_pier.glb`（`2,126 tris`，`1.75×1.65×1.55m`）与 `plinth.glb`（`9,728 tris`，`2.10×2.10×0.80m`）：八角阶梯桥墩与雕纹石座厚实庄重。
  - **统一缺陷**：5 件全部绑定了 Poly Haven 暖棕照片纹理 `rock_face_03` 且 `VCol` 仅为 `R=G=B` 灰度 AO。**换贴图 + 补 `VCol` 与断面槽后即可直接服役 `P0c` 与 `P1`。**

### 2.5 `board_05a_h01_hosts_architectural.png` & `board_05b_h01_hosts_natural_timber.png` — `H01` 全部 11 件石木宿主

- **目视结论（揭露关键穿帮与 Shader 冲突）**：
  1. **5 件建筑构件（`board_05a`，`REFACTOR`）**：`cornice` / `sill_fragment` / `voussoir`（均 `6,880 tris`）与 `fluted_drum` / `leaf_capital`（均 `9,632 tris`）主体剪影与雕线装饰辨识度高（尤其 `fluted_drum` 凹槽与 `voussoir` 楔形）。但 `View-3` 线框揭示：所有构件端面与顶面采用密集极点三角扇布线，单块石高达 `6.9k–9.6k tris`（远超 `cleavage_library` 的 `<700 tris` 预算），且均仅有 1 个材质槽、无 `UV2`。
  2. **2 件木构件（`board_05b`，`REBUILD`）**：`scarf_beam`（`6,880 tris`）与 `tenon_rail`（`6,880 tris`）两端断口处因细长圆柱极点收敛拉扯出多根 **针状畸形尖刺**，线框破损穿帮，无法表达木纤维断裂。
  3. **4 件自然石（`board_05b`，全部 `REBUILD`）**：`granite_erratic`、`limestone_spall`、`shale_fan`、`veined_flint` **全部为完全同构的 `4,960 tris / 2,592 verts` 变形 UV 球**！`View-3/4` 清晰显示极点同心圆褶皱与一条贯穿赤道/子午线的 UV 接缝；52.5° 去色下呈软塌椭球/扁面包感，毫无厚涂岩石的硬朗解理棱面。
  4. **重大 Shader-VCol 冲突发现**：`H01` 全系 11 件模型的 `VCol` 实测普遍呈灰白色调（`G ≈ 0.85`），而 `media/rock/rock_stone_stylized.gdshader:L12` 无条件将 `COLOR.g` 读作湿苔覆盖率并同步把 `ROUGHNESS` 降至 `0.16`——这意味着 **现行代码会把所有干燥 `H01` 石木整块染绿变反光**，极其致命。

### 2.6 `board_06_fluid_flipbooks_and_masks.png` & `board_07_media_and_prop_textures.png` — 流体图集与介质纹理

- **目视结论**：
  1. **`spells/textures/fluid_{ribbon,burst,chill,ring}_8x8.png`（4 张 `1024×1024`，`KEEP`）**：Mantaflow+OpenVDB 烘焙的 64 帧全不重复中性灰阶序列帧（每格 `128×128`，已设 `compress/mode=2, mipmaps=true`）。`ribbon` 丝缕、`burst` 团簇爆散、`chill` 寒雾沉降与 `ring` 环冲波轮廓清晰，可安全实时染色复用。
  2. **`media/thermal/textures/{brazier_fire_8x8,steam_plume_8x8}.png`（2 张 `2048×2048`，`KEEP`）**：RG 通道打包热辐射密度与法线信息，火舌尖锐有油画笔触感，蒸汽云团体积充盈。
  3. **`media/thermal/lookdev/fire_4x4.png`、`thermal/flame.png(256px)`、`thermal/scorch.png(512px)`**：`fire_4x4` 为预着橙色不能无损变色；`flame/scorch` 像素粗糙且缺乏矢量锐边，不作 `v2` 正式发射器贴图。
  4. **`families/F13_branch_net/P18_{color,channels}.png`（`1024×128`）**：图板明显可见波浪状高频摩尔条纹，配合 `F13` 静态高模须一同重构。
  5. **`media/ice/*_stylized`、`media/rock/slate_brush_stylized + fresh_split`、`media/water/*`（含 Alpha 显影条带）与 `pressure/refraction_ripples.png`（`KEEP`）**：风格完全对齐锁定色板与厚涂粗笔触；Alpha 条带证明 `ice/powder.png` 含清晰枝晶霜花、`H07/field_notches.png` 为环形刻度齿、`water/wet_albedo.png` 为锐利液斑遮罩、`water/foam_crest.png` 为浪脊碎沫。
  6. **`props/textures/rock_face_03_{diff,nor_gl,arm}_2k.jpg`（`REBUILD`）**：高饱和暖黄褐实拍照片碎石纹理，与冷青灰厚涂体系截然冲突，必须整套剔除。

---

## 三、全量 76 项资产逐件分级与 `atom.A01..E19` 双向映射表

### 3.1 `families/`（14 项）与 `chunks/`（3 项）

| 清点 ID | 文件路径 | 分级 | 核心实测规格 / 代码问题 | 映射 `atom.*` | 整改 / 挂载指令 |
| :--- | :--- | :---: | :--- | :--- | :--- |
| `fam_F01_core` | `families/F01_core/F01_core.glb` + `core.gd` | **`REBUILD`** | 89,404 tris 光滑叠球，0 槽无 `VCol`；`core.gd:L101` 自建灯 | `A08, A12, C18` | 废除球体网格，由 `v04_compressed_matter_core`（3.4k tris 棱壳）接管 |
| `fam_F03_narrow_edge` | `families/F03_arc_blade/F03_arc_blade.glb#narrow_edge` | `REFACTOR` | 2,660 tris，0.0915m 单槽开放前锋；`arc_blade.gdshader` 写死青玉色 | `A03, C04, C05, C06` | 仅作 `A03` 开放锋面；剥离 jade 硬编码及退场自建网格，入 Studio |
| `fam_F03_wide_crescent` | `families/F03_arc_blade/F03_arc_blade.glb#wide_crescent` | `REFACTOR` | 2,660 tris，0.0915m 宽弦弧；`front_carrier.gd:L71` 退场自建多片 | `A03, C04, C05, C06` | 剥离 `arc_blade.gdshader` 硬编码青玉色与 `0.46s` 缩放退场 |
| `fam_F04_wave` | `families/F04_wave/F04_wave.glb` + `wave.gd` | `REFACTOR` | 3,200 tris，0.2138m 闭合环（1 径向缝）；共用 `arc_blade.gdshader` | `A07, C05, C06, C29` | 剥离青玉配色、确认 `0/2π` 缝无撕裂后作为 `A07` 主载体 |
| `fam_F08_ArcVeil` | `families/F08_open_veil/F08_open_veil.glb#ArcVeil` | `REFACTOR` | 17,156 tris 闭合双面弯幔，`5 SK`；`veil.gd:L131` 用未赋初值 `progress` | `A06, C11, C12, C24, C25, C26` | 降面并限作 `A06` 薄幕，修 `veil.gd:L131` 与对接 `structural_tear_puncture` |
| `fam_F08_FlatVeil` | `families/F08_open_veil/F08_open_veil.glb#FlatVeil` | `REFACTOR` | 17,156 tris 闭合双面直幔 | `A06, C11, C12, C24, C25` | 同 `ArcVeil`；严禁充当 `A04` 固体冰墙/桥板 |
| `fam_F08_thermal_wicks` | `families/F08_open_veil/thermal_wicks.glb` | `REFACTOR` | 144 tris 退化线段簇；`veil.gd:L188` 运行时加载且含自建灯 | `A06, B05, C13, C14` | 剥离内置 `ThermalLight` 交 `E11`，预热纳入池管理 |
| `fam_F10_array` | `families/F10_array/` + `host_array_driver` | `REFACTOR` | 多实体阵列布局驱动，缺少质量惯性滞后与障碍避让 | `C34, C16` | 绑定真实刚体尺寸与 `C34.a–c` 质量倾侧/沉滞曲线 |
| `fam_F11_Column` | `families/F11_ice_pillar/F11_ice_pillar.glb#Column` | **`REBUILD`** | 224 tris 零倒角 90° 方盒，`pillar.gd` 缩放生长、无断面槽 | `A04, C01` | 彻底重制高粗倒角多面体晶柱并补 `exterior + fracture` 双槽 |
| `fam_F11_FrozenPanel` | `families/F11_ice_pillar/F11_ice_pillar.glb#FrozenPanel` | **`REBUILD`** | 16,868 tris 直接照搬 `FlatVeil` 布幔冒充固体冰墙 | `A04, C01` | 废除布幔置换，重制闭合厚板块并接入双槽 `ice_surface / ice_fracture` |
| `fam_F11_ice_floe_code` | `families/F11_ice_pillar/ice_floe.gd` + `pillar.gd` | `REFACTOR` | 仅可参考冰面着色与霜边；`pillar.gd:L103,122` 错误从水底上浮，且孤立八角板不可冒充全池连续结冰 | `A13, C20` | **严禁拿孤立八角静态板冒充水渠结冰**；`A13+C20` 必须采用二维水面连续枝晶前沿蔓延 + 局部冰厚场 `h_ice(x,z)` 直抵石岸并可封满全池，旧 `ice_floe` 仅作着色器参考 |
| `fam_F13_branch_net` | `families/F13_branch_net/F13_branch_net.glb` + `branch.gdshader` | **`REBUILD`** | 26,880 tris 静态 1 干 3 支模型 + `P18` 摩尔纹，无法表达导电/藤网图 | `A11, C28, C33, C35` | 改为 `(node_id, edge_id)` 实例池化节段管道，重置通道贴图 |
| `fam_F16_sigil` | `families/F16_sigil/F16_sigil.glb` + `sigil.gdshader` | `REFACTOR` | 4,200 tris，0.009m 7 笔立面刻纹；`sigil.gdshader:L31` 默认硬编码暖橙发光 | `A14, B14, C29, C32` | 清除暖橙默认发光，补充地面界域环与封存刻度环变体 |
| `fam_H07_anchor` | `families/H07_anchor/H07_anchor.tscn` | **`REBUILD`** | 无 3D 实体几何（仅隐藏贴花 + `field_notches.png`） | `A15, C29` | 新建 `Knot` 实体金石锚珠模型并绑定宿主表面与丝脉节点 |
| `chk_F03_arc_chunks` | `chunks/F03_arc_chunks/F03_arc_chunks.glb` | **`REBUILD`** | 3,802 tris（7 块），沿用 `0.0915m` 纸片厚且无粗倒角 | `A01, C10` | **离散凸包碎块仅用于已成型固体在超限撞击或主动拆片（`C10`）瞬间的刚体分裂，严禁在 `C01` 生长阶段按块开关 `.visible` 显隐**；保留 `manifest.json` 双槽与凸包管线，重做厚实棱面碎冰 |
| `chk_F08_panel_chunks` | `chunks/F08_panel_chunks/F08_panel_chunks.glb` | **`REBUILD`** | 21,064 tris（9 块），零厚波纹布片硬切，不可作墙体碎块 | `A04, C10` | **离散凸包碎块仅用于 `C10` 断裂瞬间，严禁在生长阶段按块显隐**；保留 `manifest.json`，重做厚实砌筑石/冰板碎块几何 |
| `chk_H01_block_chunks` | `chunks/H01_block_chunks/H01_block_chunks.glb` | **`REBUILD`** | 84 tris（5 块），零倒角纯方块 | `A04, A08, C10` | **离散凸包碎块仅用于 `C10` 断裂瞬间，严禁在生长阶段按块显隐**；保留 `manifest.json`，参照 `cleavage_library.glb` 重做粗倒角劈裂石块 |

### 3.2 `hosts/H01/` 11 件石木模型 + 宿主脚本（12 项）

| 清点 ID | 文件路径 | 分级 | 三角面 / 包围盒(m) / 拓扑特征 | 映射 `atom.*` | 整改要点 |
| :--- | :--- | :---: | :--- | :--- | :--- |
| `h01_cornice` | `hosts/H01/models/cornice.glb` | `REFACTOR` | `6,880 tris` / `1.09×0.70×0.56` / 极点过密、单槽、无 `UV2`、`VCol G≈0.85` | `A15, B02, C16, C34` | 减面消极点、补 `UV2`+断面槽、清零干石 `VCol G` |
| `h01_fluted_drum` | `hosts/H01/models/fluted_drum.glb` | `REFACTOR` | `9,632 tris` / `0.83×0.83×0.85` / 柱身凹槽佳、单槽、端面高密 | `A15, B02, C16, C34` | 减面至 ~1.5k tris、补断面槽与 `UV2`、清 `VCol G` |
| `h01_leaf_capital` | `hosts/H01/models/leaf_capital.glb` | `REFACTOR` | `9,632 tris` / `1.02×1.01×0.70` / 雕叶剪影佳、端面过密、单槽 | `A15, B02, C16, C34` | 减面、补断面槽与 `UV2`、清 `VCol G` |
| `h01_sill_fragment` | `hosts/H01/models/sill_fragment.glb` | `REFACTOR` | `6,880 tris` / `1.64×0.56×0.41` / 窗台残件剪影好、缺劈断面 | `A15, B02, C16, C34` | 减面、两端拆入 `fracture` 断面槽、清 `VCol G` |
| `h01_voussoir` | `hosts/H01/models/voussoir.glb` | `REFACTOR` | `6,880 tris` / `0.92×0.73×0.60` / 楔石咬合轮廓极佳、缺断面槽 | `A15, A04, B02, C16, C35` | **优先重构件**：补两楔面 `fracture` 槽供 `C35` 与 `J09` 咬合 |
| `h01_scarf_beam` | `hosts/H01/models/scarf_beam.glb` | **`REBUILD`** | `6,880 tris` / `2.11×0.30×0.38` / 断口呈星形极点针刺破损 | `A15, B10, C16, C34` | 重建棱面木梁体与纵向木刺 `B10` 断面槽 |
| `h01_tenon_rail` | `hosts/H01/models/tenon_rail.glb` | **`REBUILD`** | `6,880 tris` / `1.62×0.41×0.34` / 断口星形极点尖刺穿帮 | `A15, B10, C16, C34` | 重建榫头木构件与 `B10` 断裂断面槽 |
| `h01_granite_erratic` | `hosts/H01/models/granite_erratic.glb` | **`REBUILD`** | `4,960 tris / 2,592 verts` 变形 UV 球（子午缝+极褶） | `A15, B02, C16, C34` | 废除 UV 球，按 `cleavage_library` 重制 `400–800 tris` 粗倒角花岗岩块 |
| `h01_limestone_spall` | `hosts/H01/models/limestone_spall.glb` | **`REBUILD`** | `4,960 tris / 2,592 verts` 完全同构变形 UV 球 | `A15, B02, C16, C34` | 重制斜劈层状石灰岩块（含断面槽 + `VCol G=0`） |
| `h01_shale_fan` | `hosts/H01/models/shale_fan.glb` | **`REBUILD`** | `4,960 tris / 2,592 verts` 压扁变形 UV 球（软面包感） | `A15, B02, C16, C34` | 重制阶梯片状页岩扇块（粗倒角硬阶梯轮廓） |
| `h01_veined_flint` | `hosts/H01/models/veined_flint.glb` | **`REBUILD`** | `4,960 tris / 2,592 verts` 变形 UV 球 | `A15, B02, C16, C34` | 重制带明显贝壳状解理切面的燧石块 |
| `h01_host_script_shader` | `hosts/H01/host.gd` + `hosts.json` | `REFACTOR` | `host.gd:L30` 硬写单一 `material_overlay` 且接触处直调 `MOUNT.at_contact` | `A15, C09, C10, C34, D07, D11` | 改用预热叠加/音频池，补 `fracture` 槽切换与新 `models/` 登记 |

### 3.3 `atoms_v0_4/`（8 项）、`effects/`（9 项）、`props/`（6 项）

| 清点 ID | 文件路径 | 分级 | 核心发现与指标 | 映射 `atom.*` | 整改 / 挂载要点 |
| :--- | :--- | :---: | :--- | :--- | :--- |
| `v04_compressed_matter_core` | `atoms_v0_4/compressed_matter_core/` (`basalt.glb`) | **`KEEP`** | 3,441 tris 棱面玄武碎壳 + 5 相演化 + `VCol`；`L151–170` 直改 S14 音总线 | `A08, B02, B12, C18` | 屏蔽直接 S14 写操作后直接入 Studio 与取代 `F01_core` |
| `v04_procedural_clipped_shards` | `atoms_v0_4/procedural_clipped_shards/` (`cleavage_library.glb`) | **`KEEP`** | 16 件 252–684 tris 粗倒角母体 + 实时平面封口；`L133` 动态 `new MeshInstance3D` | `C10, D06, D07` | 静态库直接入 `KEEP`；动态切块出力改接预热池与双槽 |
| `v04_optical_field_lens` | `atoms_v0_4/optical_field_lens/` | `REFACTOR` | 深度安全 `CompositorEffect` 引力/曲率透镜；`L80` 动态改写相机 | `A12, B07, C19` | 收敛至 `FormCarrierPool` 预热槽位并补局部 3D 包络代理 |
| `v04_irregular_fracture_cavity` | `atoms_v0_4/irregular_fracture_cavity/cavity.gd` | `REFACTOR` | 真几何凹腔+碎边，契合 `D08`；`L56,72` 运行时编译 Shader 且遭 `EffectPool` 绕开 | `D08, C10` | 预编译变体着色器，替换 `EffectPool` 中的圆形 Decal |
| `v04_structural_tear_puncture` | `atoms_v0_4/structural_tear_puncture/` | `REFACTOR` | 8 洞撕裂开孔 + `opening_radius()`；`L87` 拼串编译、自带声源未走 `E15` | `C25, D08, D11` | 预编译、`AudioStreamPlayer3D` 移交 `E15`、补 `C26` 缩回渐愈 |
| `v04_comminution_gravel_stream` | `atoms_v0_4/comminution_gravel_stream/` | `REFACTOR` | 640 实例 `MultiMesh` + 14 帧世界拖尾；遭 `EffectPool:L216` 降级为单 `Quad` | `C16, C18, D07` | 恢复挂载、接入 `C16` 真刚体过滤与 `lease_generation` |
| `v04_energy_release_shock` | `atoms_v0_4/energy_release_shock/` | `REFACTOR` | 真能量 `J` 驱动 3 态喷发；`L17–19,67` 内置非池化灯/声并直改 `S14` | `C31, D13, D10` | 拆灯/声交 `E11/E14/E15`，补 `stored_release==0 J` 静音门控 |
| `v04_interphase_byproducts` | `atoms_v0_4/interphase_byproducts/` | `REFACTOR` | 56 实例导数蒸汽 + 湿度门控；遭 `EffectPool:L216` 降级为单 `Quad` | `B09, D09` | 恢复池化挂载，专责 `D09/B09` 相变白气 |
| `fx_X01_X02_inflow_birth` | `effects/X01_X02_inflow_birth/` | `REFACTOR` | EffectPool 唯三直用场景（`birth`）；`L31` 直改 `S14` 且带 `$D01` 灯 | `C04, C16, D13, E11, E14` | 剥灯与 `S14` 直写；`ground_kick` 改用快照而非动态 `raycast` |
| `fx_X03_ground_fissure` | `effects/X03_ground_fissure/` | **`REBUILD`** | 仅 8 行 `0.92s` 线性淡出 + `queue_free()` 假平面片 | `D08, D11` | **彻底废弃**，由 `cavity`（`D08`）与 `X13_load_cracks`（`D11`）替代 |
| `fx_X05_motion_wake` | `effects/X05_motion_wake/X05_motion_wake.tscn` | **`REBUILD`** | 14 粒混借 `X06` 火星片且未停发保尾池化 | `D01, D06` | 拆分为按 `B01/B02/B06` 介质专有停发保尾池化尾迹 |
| `fx_X06_contact_spark` | `effects/X06_contact_spark/` | `REFACTOR` | `accent_sparks.png` 火星斜切片清晰；自带灯/声及 `queue_free()` | `D12, D10` | 剥离灯/声与自毁逻辑，仅受切向摩擦冲量阈值驱动（`D12`） |
| `fx_X07_pressure_dust_ring` | `effects/X07_pressure_dust_ring/` | `REFACTOR` | EffectPool 唯三直用（`dust_ring`）；空中/湿面未禁扬尘且带 `queue_free` | `D01, D13` | 接入地面干燥度门控，剥离自毁，并与 `D13` 释能环解耦 |
| `fx_X13_load_cracks` | `effects/X13_load_cracks/` | `REFACTOR` | `load_crack_mask.png` 放射裂纹极清晰；被绕开为圆 Decal 且 `presenter:L241` 滥用 | `D11, C24` | 恢复 `material_overlay` 专供受力实体（`load_ratio > 0.70` 且非光幕） |
| `fx_X_infall_stream` | `effects/X_infall_stream/` | `REFACTOR` | 贴地尘线与刚体流丝逻辑准；`L28` 动态 `duplicate` 且被降级为 `Quad` | `C16` | 发射器池化并强制过筛 `RigidBody3D`（严禁绑 `FlowState`） |
| `fx_X_path_pulse` | `effects/X_path_pulse/` | `REFACTOR` | 4 脉头+阻塞截停控制扎实；`L23` 运行时 `new ShaderMaterial` | `A11, A14, C28, C29` | 预热 overlay 材质，对接 `conduction_pulse / relation_custody` |
| `fx_dust_grains_and_solid_feedback` | `effects/dust/grains.tscn` + `solid_feedback.gd` | `REFACTOR` | Jolt 冲量区分刮擦与断裂符合 `G03`；`L33` 动态 `instantiate` 节点 | `D06, D07, C09, C10` | 保留物理判定核心，将视觉粒子与音频改由池租赁 |
| `prop_cistern` | `props/cistern.glb` | `REFACTOR` | `14,874 tris` / `2.46×4.16×0.70m` / 粗倒角、`UV2`、Bed/Waterline 接口全 | `A04, A13` | 剥离暖棕照片纹理，改绑厚涂石板材质与三通道 `VCol` |
| `prop_cistern_wall` | `props/cistern_wall.glb` | `REFACTOR` | `1,312 tris` / `0.47×1.23×0.70m` / 断面紧凑倒角足、带 `UV2` | `A04` | 同上（换厚涂材质+`VCol`） |
| `prop_j09_bridge_panel` | `props/j09_bridge_panel.glb` | `REFACTOR` | `3,310 tris` / `2.46×2.48×0.44m` / 四段弧砌桥板、4 凸碰撞体、`UV2` | `A04, B02, B15, C24, C35` | 换厚涂材质，增补 `B15` 接缝咬合与新裂断面第二槽 |
| `prop_j09_bridge_pier` | `props/j09_bridge_pier.glb` | `REFACTOR` | `2,126 tris` / `1.75×1.65×1.55m` / 八角阶梯敦实剪影+`UV2` | `A04, A15` | 换厚涂材质与三通道 `VCol` |
| `prop_plinth` | `props/plinth.glb` | `REFACTOR` | `9,728 tris` / `2.10×2.10×0.80m` / 雕纹石座厚重庄严+`UV2` | `A15, A14` | 换厚涂材质，挂入 `P0c Atomic Studio` 担任基准台座 |
| `prop_textures_rock_face_03` | `props/textures/rock_face_03_{diff,nor_gl,arm}_2k.jpg` | **`REBUILD`** | 2048px Poly Haven 暖棕实拍照片纹理，违反冷青灰厚涂红线 | `B02` | 彻底替换并删除对其引用，改绑 `slate_brush_stylized` / `trim_albedo` |

### 3.4 `media/`（10）、`spells/`（4）、`materials/`（1）、`lighting/`（1）、`actors/`（2）、`art_lab/`（6）

| 清点 ID | 文件路径 | 分级 | 核心发现与整改动作 | 映射 `atom.*` |
| :--- | :--- | :---: | :--- | :--- |
| `med_ice_pack` | `media/ice/{ice_surface_stylized,ice_fracture}.tres` + `textures` + `audio` | **`KEEP`** | 阶梯冷青白+硬晶面+枝晶 `powder(A)`+3 段实录冰声；待 GS1 签字 | `B01, D06` |
| `med_ice_fx_scenes` | `media/ice/{frost_attach,frost_trail,ice_shatter_burst}.tscn` | `REFACTOR` | 粒子被 `EffectPool` 降为棱锥且 `frost_attach` 2.4s 自毁；全入池停发保尾 | `D06` |
| `med_rock_pack` | `media/rock/rock_stylized.tres` + `textures` + `audio` | **`KEEP`** | 冷板岩+新劈灰岩断面+3 段实录岩声；校准宿主 `VCol G=苔`（干石置 0） | `B02, D07` |
| `med_rock_chip_burst` | `media/rock/rock_chip_burst.tscn` + `powder_card.tres` | `REFACTOR` | 被降为棱锥且 `Mist` 错借用 `rock/powder_card`；分别解耦入池 | `D07, D01` |
| `med_water_pack` | `media/water/water_surface_stylized.tres` + `wet_film` + `audio` | **`KEEP`** | 深度安全折射+`#0d2930`吸收+岸边泡沫+锐利 `wet_albedo(A)`+3 段水声 | `B03, D03, D02` |
| `med_water_particles` | `media/water/{foam_attach,melt_drip,water_pour_splash,ripple}.tscn` | `REFACTOR` | 未接入 `SpellStage` 预热池，须绑定接触事件后受控触发 | `D02, C07, C21` |
| `med_pressure_pack` | `media/pressure/{dissipate.gdshader,refraction_ripples.png,audio}` | `REFACTOR` | 屏幕安全 RG 折光图可用；但在 `EffectPool` 遭降级且被青玉覆盖 | `B06, C06` |
| `med_thermal_flipbooks_shaders` | `media/thermal/{brazier_fire_8x8,steam_plume_8x8,blackbody,freeze_front}` | **`KEEP`** | 2048px 8×8 热烟帧+黑体梯度+`UV2.x` 冻结前锋+3 音频；弃 256/512px 散图 | `B05, B09, C13, C14, C20, D09` |
| `med_thermal_scenes` | `media/thermal/{ThermalBrazier,ember_ignite,steam_evaporate,scorch,...}.tscn` | `REFACTOR` | `ember_ignite/thermal_light` 自建灯绕开 `E11`，`scorch` 贴花须入池并受湿度抑制 | `B05, C13–15, D09, D10, E11` |
| `med_optical_pack` | `media/optical/{behavior,profile}.json` + `materials/{optical_shell,swept_light}` | `REFACTOR` | 内核算法优但缺 `#120b20` 深紫黑本影与淡金无影参数化预设 | `B07, B08, C11, C12` |
| `spl_fluid_flipbooks` | `spells/textures/fluid_{ribbon,burst,chill,ring}_8x8.png` | **`KEEP`** | 4 张 1024px 64 帧零重复中性灰阶序列帧（`cm=2 mip=true`） | `B05, B06, B09, D01, D09` |
| `spl_palette_and_audio` | `spells/{spell_palette,spell_audio_player}.gd` | `REFACTOR` | 补 `mud/lava/wood` 色板条目；音频 16 路池加 `lease_generation` 并改按 `phenomenon_id` 压场 | `E14, E15` |
| `spl_shaders_core` | `spells/{spell_fluid_volume,umbra_projection,spell_ground_decal,...}.gdshader` | `REFACTOR` | `fluid` 与 `umbra` 佳；`ground_decal` 禁代 `D05/D08`；`sigil_guides` 须升级 | `B07, B14, D03, D10, E12` |
| `spl_runtime_pools_and_adapter` | `spells/{form_carrier_pool,lifecycle_effect_pool,dsl_spell_adapter,spell_readout_presenter,spell_stage,spell_readout_bus}.gd` | `REFACTOR` | 系统性降级/锁死源头（详见第四节），按 `P0b–P0d` 纵向重构 | *(架构底座，打通全库)* |
| `mat_shared_shaders` | `materials/{cleaved_stone,swept_light,optical_shell,lunar_surface,field_folds,vestment}.gdshader` | **`KEEP`** | 三平面裂岩、12 点样条流光与深度安全双层球壳内核直接复用 | `B02, B07, B08, B14, A12, C19, C29` |
| `lit_rigs` | `lighting/{StyleLightRig,StyleCameraRig}.tscn` + `courtyard_style_env.tres` | `REFACTOR` | 机位/阴影/AgX 配置精准；`begin/end_takeover()` 为单覆盖锁，须改令牌表 | `E09, E10, E11, E12` |
| `act_choreography_proxy` | `choreography/poses.gd` + `runtime/courtyard_actors/humanoid_proxy.gd` | **`REBUILD`** | 方块拼人与数组查表欧拉角，蓝图 4.1 红线明令全面废除；保留 `humanoid_rig_adapter` | `E01–E08, E17, E18` |
| `act_character_glbs` | `assets/models/characters/{mage,stone_knight,mage_staff,stone_greatsword}.glb` + `astronomer.glb` | `REFACTOR` | 角色 `9,874 / 9,968 tris`、武器 `1,800 / 2,100 tris` 合标；**清理 2.0m 残留无材质 `Icosphere`（80 tris）** | `E01–E04, E13, E16–E18` |
| `lab_asset_viewer` | `art_lab/asset_viewer/{AssetViewer,HostViewer}.tscn` | **`KEEP`** | 自带 Gray/P01/P04/P15、25/55/85% Cut 按钮与 `AB CUTS` RGB8 同帧连续性门禁 | *(Studio 核心交互壳)* |
| `lab_courtyard_workbench` | `art_lab/asset_viewer/CourtyardWorkbench.tscn` | **`KEEP`** | 自带 52.5°/18m 灯光雾效滑杆与预设；补「去色盲测」与「关 Glow」开关 | *(Studio 实景光照壳)* |
| `lab_atom_bench_v04` | `art_lab/atom_bench_v0_4/AtomBenchV04.tscn` | **`KEEP`** | 带水渠/火盆/石柱校准庭院与 0..9 物理驱动示范夹具 | *(Studio 实景夹具)* |
| `lab_medium_bench` | `art_lab/medium_bench/MediumBench.tscn` | **`KEEP`** | 双视角水渠/三联介质标本台；扩展 1 槽高粘泥浆用于 `GS4` 盲测 | *(Studio 介质对比台)* |
| `lab_actor_bench` | `art_lab/actor_bench/ActorBench.tscn` | **`KEEP`** | 四动作模式+240Hz 披风验证；清理 `_build_spell_core:L322` 高亮假球 | *(E 系列验收工坊)* |
| `lab_lookdev_and_spell_bench` | `art_lab/{lookdev/MaterialStudio,spell_bench/SpellBench,ab_atoms/atomic_bench}.tscn` | `REFACTOR` | 剥离 `AdmittedSpellSession` 单锁与 UV 假石，将机位与真法律夹具并入 Studio | *(并入 Studio 实景模式)* |

### 3.5 `registry_v2.csv` 全 100 项 `atom.A01..E19` 覆盖索引

> 状态约定：`KEEP` = 已有达标底座（`HAS_KEEP_BASE`，25 项）；`REFA` = 已有可用底座待重构（`NEEDS_REFACTOR`，46 项）；`REBL` = 现品必重做且无替补（`NEEDS_REBUILD`，8 项）；`GAP` = 仓库无现存实现（`NET_NEW_GAP`，21 项）。

| 编号 | 阶段 | 名称 | 状态 | 主要关联资产 ID | 编号 | 阶段 | 名称 | 状态 | 主要关联资产 ID |
| :--- | :---: | :--- | :---: | :--- | :--- | :---: | :--- | :---: | :--- |
| `atom.A01` | P1 | 凝铸实体锋刃与破地晶簇母体 | `REBL` | `chk_F03_arc_chunks` | `atom.C15` | P2 | 火焰失供渐熄余烟 | `REFA` | `med_thermal_scenes` |
| `atom.A02` | P1 | 厚连续流体弧面 | `GAP` | — | `atom.C16` | P2 | 离散物料向心赴位 | `REFA` | `h01_*`, `v04_comminution`, `fx_X_infall_stream` |
| `atom.A03` | P1 | 开放传播前沿 | `REFA` | `fam_F03_narrow_edge`, `fam_F03_wide_crescent` | `atom.C17` | P2 | 清水液团汇聚并合 | `GAP` | — |
| `atom.A04` | P1 | 闭合固体板桥盾 | `REFA` | `prop_{cistern*,j09_*}`, `h01_voussoir`, `F11*`, `chk_*` | `atom.C18` | P2 | 真实压缩核演进 | `KEEP` | `v04_compressed_matter_core`, `v04_comminution` |
| `atom.A05` | P1 | 连续流体幕/分水壁 | `GAP` | — | `atom.C19` | P2 | 场域透镜深化恢复 | `KEEP` | `mat_shared_shaders`, `v04_optical_field_lens` |
| `atom.A06` | P1 | 开放薄层幕/护盾片 | `REFA` | `fam_F08_{ArcVeil,FlatVeil,thermal_wicks}` | `atom.C20` | P1 | 原位冻结推进 | `KEEP` | `med_thermal_flipbooks`, `fam_F11_ice_floe_code` |
| `atom.A07` | P2 | 闭合环形前沿 | `REFA` | `fam_F04_wave` | `atom.C21` | P1 | 固体局部融流排出 | `REFA` | `med_water_particles` |
| `atom.A08` | P2 | 闭合固体核聚合 | `KEEP` | `v04_compressed_matter_core`, `fam_F01_core`, `chk_H01` | `atom.C22` | P2 | 高温浆体表面结壳 | `GAP` | — |
| `atom.A09` | P2 | 连续流体/浆体团核 | `GAP` | — | `atom.C23` | P2 | 固壳局部撕裂露芯 | `GAP` | — |
| `atom.A10` | P2 | 路径流带与旋柱 | `GAP` | — | `atom.C24` | P1 | 受载挠曲临界传导 | `REFA` | `prop_j09_bridge_panel`, `fx_X13_load_cracks`, `F08*` |
| `atom.A11` | P2 | 分支网络与韧网 | `REFA` | `fam_F13_branch_net`, `fx_X_path_pulse` | `atom.C25` | P1 | 薄幕韧网局部穿孔 | `REFA` | `v04_structural_tear_puncture`, `F08*` |
| `atom.A12` | P2 | 空间包络场域透镜 | `KEEP` | `mat_shared_shaders`, `v04_optical_field_lens` | `atom.C26` | P1 | 局部破口恢复再合 | `REFA` | `fam_F08_ArcVeil` |
| `atom.A13` | P1 | 贴地与水渠表层片 | `REFA` | `fam_F11_ice_floe_code`, `prop_cistern` | `atom.C27` | P2 | 流体沿路径改道 | `GAP` | — |
| `atom.A14` | P2 | 地面立面刻纹载体 | `REFA` | `fam_F16_sigil`, `fx_X_path_pulse`, `prop_plinth` | `atom.C28` | P2 | 雷霆劈落导电脉冲 | `REFA` | `fx_X_path_pulse`, `fam_F13_branch_net` |
| `atom.A15` | P1 | 宿主包覆与锚珠 | `REFA` | `h01_*`, `prop_{j09_pier,plinth}`, `fam_H07_anchor` | `atom.C29` | P2 | 寄托刻印感知中继 | `KEEP` | `mat_shared_shaders`, `fam_F04/F16/H07`, `X_path_pulse` |
| `atom.A16` | P2 | 双端门框净空截面 | `GAP` | — | `atom.C30` | P2 | 外术断绝权属交接 | `GAP` | — |
| `atom.B01` | P1 | 寒冰与霜结表现包 | `KEEP` | `med_ice_pack` | `atom.C31` | P2 | 封存卸载定向反投 | `REFA` | `v04_energy_release_shock` |
| `atom.B02` | P1 | 岩石与砂砾表现包 | `KEEP` | `med_rock_pack`, `mat_shared_shaders`, `v04_core` | `atom.C32` | P2 | 蓄力封存刻度可见 | `REFA` | `fam_F16_sigil` |
| `atom.B03` | P1 | 清水表现包 | `KEEP` | `med_water_pack` | `atom.C33` | P2 | 草木顺势抽枝滋长 | `REBL` | `fam_F13_branch_net` |
| `atom.B04` | P1 | 泥浆高粘复合表现包 | `GAP` | — | `atom.C34` | P2 | 受控实体动态表现 | `REFA` | `fam_F10_array`, `h01_*` |
| `atom.B05` | P2 | 火焰与炽热表现包 | `KEEP` | `med_thermal_flipbooks`, `spl_fluid_flipbooks` | `atom.C35` | P1 | 断面咬合择料弥缝 | `REFA` | `h01_voussoir`, `prop_j09_bridge_panel` |
| `atom.B06` | P1 | 空气压力旋风包 | `KEEP` | `spl_fluid_flipbooks`, `med_pressure_pack` | `atom.C36` | P2 | 双端门径审验放行 | `GAP` | — |
| `atom.B07` | P2 | 折光幽暗寂静表现包 | `KEEP` | `mat_shared_shaders`, `med_optical_pack`, `spl_shaders` | `atom.D01` | P1 | 干燥接触压力扬尘 | `KEEP` | `spl_fluid_flipbooks`, `X07`, `X05`, `med_rock_chip` |
| `atom.B08` | P2 | 辉光护持虚影包 | `KEEP` | `mat_shared_shaders`, `med_optical_pack` | `atom.D02` | P1 | 清水飞沫细丝溅射 | `KEEP` | `med_water_pack`, `med_water_particles` |
| `atom.B09` | P1 | 迷雾蒸腾水汽包 | `KEEP` | `med_thermal_flipbooks`, `spl_fluid_flipbooks`, `v04_byproducts` | `atom.D03` | P1 | 真实湿膜与薄水痕 | `KEEP` | `med_water_pack`, `spl_shaders_core` |
| `atom.B10` | P2 | 草木生机藤蔓包 | `REBL` | `h01_scarf_beam`, `h01_tenon_rail` | `atom.D04` | P1 | 泥点与厚团飞溅 | `GAP` | — |
| `atom.B11` | P2 | 金铁表现包 | `GAP` | — | `atom.D05` | P1 | 泥滩与挂壁厚沉积 | `GAP` | — |
| `atom.B12` | P2 | 熔岩高温浆壳包 | `KEEP` | `v04_compressed_matter_core` | `atom.D06` | P1 | 冰晶细屑与裂冰声 | `KEEP` | `med_ice_pack`, `v04_clipped_shards`, `med_ice_fx` |
| `atom.B13` | P2 | 雷霆电弧表现包 | `GAP` | — | `atom.D07` | P1 | 岩屑石粉与断石声 | `KEEP` | `med_rock_pack`, `v04_clipped_shards`, `v04_comminution` |
| `atom.B14` | P2 | 奥术契约界域纹 | `KEEP` | `mat_shared_shaders`, `fam_F16_sigil`, `spl_shaders` | `atom.D08` | P1 | 断裂残缘空腔反馈 | `REFA` | `v04_irregular_fracture_cavity`, `v04_tear_puncture` |
| `atom.B15` | P1 | 联结咬合韧丝包 | `REFA` | `prop_j09_bridge_panel` | `atom.D09` | P1 | 热交换白气蒸腾 | `KEEP` | `med_thermal_flipbooks`, `spl_fluid_flipbooks`, `v04_byproducts` |
| `atom.C01` | P1 | 晶体连续凝结与破土生长 | `REBL` | `fam_F11_Column`, `fam_F11_FrozenPanel` | `atom.D10` | P2 | 燃烧余烬持久焦痕 | `REFA` | `med_thermal_scenes`, `X06`, `v04_shock`, `spl_shaders` |
| `atom.C02` | P1 | 清水沿面涌生汇入 | `GAP` | — | `atom.D11` | P1 | 临界应力纹呻吟声 | `REFA` | `fx_X13_load_cracks`, `v04_tear_puncture`, `h01_host` |
| `atom.C03` | P1 | 泥浆成团拱起汇入 | `GAP` | — | `atom.D12` | P2 | 金铁碰撞刮擦火星 | `REFA` | `fx_X06_contact_spark` |
| `atom.C04` | P1 | 压力聚势卷压旋柱 | `REFA` | `fam_F03_*`, `fx_X01_X02_inflow_birth` | `atom.D13` | P2 | 能量释放冲击脉冲 | `REFA` | `v04_energy_release_shock`, `X01`, `X07` |
| `atom.C05` | P1 | 分段前沿传播 | `REFA` | `fam_F03_*`, `fam_F04_wave` | `atom.D14` | P2 | 导电接触亮核余弧 | `GAP` | — |
| `atom.C06` | P1 | 压力局部涡散衰减 | `REFA` | `fam_F03_*`, `fam_F04_wave`, `med_pressure_pack` | `atom.E01–E04` | P1 | 微术/挥斩/提拉/前推 | `REFA` | `act_character_glbs`, `act_choreography_proxy` |
| `atom.C07` | P1 | 清水脱控破面坠流 | `REFA` | `med_water_particles` | `atom.E05–E08` | P1–2 | 聚势/松手/受击/回正 | `REBL` | `act_choreography_proxy` |
| `atom.C08` | P1 | 泥浆脱控塌陷粘附 | `GAP` | — | `atom.E09–E12` | P1–2 | 顿镜/抬镜/灯控/本影 | `REFA` | `lit_rigs`, `X01`, `med_thermal_scenes`, `spl_shaders` |
| `atom.C09` | P1 | 刚体脱控交还世界 | `REFA` | `h01_host_script_shader`, `solid_feedback` | `atom.E13` | P1 | 气尘与 240Hz 披风风场 | `REFA` | `act_character_glbs` |
| `atom.C10` | P1 | 脆木纤维局部裂解 | `KEEP` | `v04_clipped_shards`, `v04_cavity`, `chk_*` | `atom.E14–E15` | P2 | 低通压场与三段声律 | `REFA` | `spl_palette_and_audio`, `X01` |
| `atom.C11` | P2 | 光学幻象沿缘显形 | `REFA` | `fam_F08_{Arc,Flat}Veil`, `med_optical_pack` | `atom.E16` | P2 | 移动引导上下半身分离 | `REFA` | `act_character_glbs` |
| `atom.C12` | P2 | 光学边界局部解除 | `REFA` | `fam_F08_{Arc,Flat}Veil`, `med_optical_pack` | `atom.E17` | P1 | 承受者定向受击倾侧滑退 | `REFA` | `act_character_glbs`, `act_choreography_proxy` |
| `atom.C13` | P2 | 火焰择薪聚生引燃 | `KEEP` | `med_thermal_flipbooks`, `med_thermal_scenes`, `wicks` | `atom.E18` | P1 | 高冲量韧性失衡跪地硬直 | `REFA` | `act_character_glbs`, `act_choreography_proxy` |
| `atom.C14` | P2 | 火焰持续翻卷偏折 | `KEEP` | `med_thermal_flipbooks`, `med_thermal_scenes`, `wicks` | `atom.E19` | P2 | 重压寒霜厚泥阻滞步态 | `GAP` | — |

---

## 四、代码级退化与资产绕开审计（Exact File / Line Report）

当前最阻碍既有资产兑现性能的瓶颈 **不在美术资源数量，而在 `game/art_kit/spells/` 运行时池与适配器的系统性绕开、锁死与硬编码**：

| 文件与精确行号 | 符号 | 严重度 | 退化 / 绕开机制说明 | 违背门禁与 `atom.*` |
| :--- | :--- | :---: | :--- | :--- |
| `form_carrier_pool.gd:L69-93, L132-145, L256-301` | `_build_units / _build_slot / bodies / filament` | **致命** | 运行时自建 `TorusMesh(unit_guide_ring)` 与 6 边 `CylinderMesh(unit_filament)` 并挂 `SHADING_MODE_UNSHADED`，完全绕开真实刚体宿主包覆（`A15`）与 `F13_branch_net` 精细拓扑。 | `A11, A15, C16, C34, G08` |
| `form_carrier_pool.gd:L120-128` | `_build_slot (surface_sheet / core_orb)` | 严重 | `&"surface_sheet"` 写死绑定 `Media.Ice + "FrozenPanel"`；`&"core_orb"` 硬塞 `#120b20 / #d2e2ff` 并强制把灯置 0，完全绕开 `CompressedMatterCore` 5 相演化。 | `A08, A13, C18, G16` |
| `form_carrier_pool.gd:L246-253` | `front()` | 严重 | 将 `blade` 的 `unfold_root_to_tip` 与 `sweep_bend` 全部清零并执行统一 `Vector3.ONE * radius` 均匀缩放，抹杀推进前摇姿态差异。 | `A03, C04, C05` |
| `form_carrier_pool.gd:L336-367` | `retire / advance` | **致命** | 除冻结 `surface_sheet` 外一律置 `tail_s = 0.46` 并全局缩成 `slot.tail_scale * 0.001`，抹杀所有消散、破散、涡散差异；且缺乏 `lease_generation`。 | `P0-T04, G02, G06, G07, C06, C09` |
| `lifecycle_effect_pool.gd:L13, L37-82, L84-99` | `REUSABLE_ATOMS / warmup` | **致命** | `const REUSABLE_ATOMS := {&"birth":6, &"dust_ring":10, &"steam":6}` 全库 22 场景仅复用 3 个；`guide` 用 `TorusMesh` 顶替 `F16_sigil`；`fluid` 全退化为单张 `QuadMesh`；预建 8 个裸 `OmniLight3D` 绕开 `E11`。 | `A14, B05, B09, E11` |
| `lifecycle_effect_pool.gd:L199-227` | `atom()` | **致命** | 批量退化路由：`fissure / scorch / load_cracks / irregular_cavity` 全被降成圆形地面 `Decal`（`mark()`）；`infall_stream / pressure_dissipate / comminution / byproducts` 全降为单 `QuadMesh`；其余 `ice_shatter / rock_chips / ember_ignite / frost_attach` 等一律压成 18 粒无光照三棱锥 `PrismMesh(0.11×0.035×0.042m)`！ | `C10, C16, D06–D11` |
| `lifecycle_effect_pool.gd:L26-31, L124, L147-148, L241-245` | `_epoch / _lease / begin_cast / retire` | **致命** | 仅靠全局单一递增 `_epoch` 区分租约，缺每槽 `lease_generation`；`retire()` 强推 `0.45s` 线性淡出，并发必串线误消。 | `P0-T01, P0-T04, G11, G15` |
| `dsl_spell_adapter.gd:L15-19, L103-135` | `cast_admitted / compile_presentation` | **致命** | `runner.running` + `!stage.can_begin_presentation()` 锁死单施法；`compile_presentation()` 将 `freeze/solidify/melt` 统统硬写为 `surface_sheet + Media.appearance("ice")`，连“融化”都画成结冰。 | `P0-T01, G11, C21` |
| `dsl_spell_adapter.gd:L136, L160-180` | `_tint_impact_carriers()` | **致命** | **严重违纪**：在编译期逆向读取 `impact_point` 下游介质，把上游发射端空气弧 (`arc_front`) / 环波 (`radial_wave`) 强行偷染成火焰或冰色调。 | `G10, B06, C05` |
| `spell_readout_presenter.gd:L51-70, L168-178, L333-336, L395-403` | `begin / apply / _lifecycle / _restore_environment / retire` | **致命** | 单 `_cast_id / _plan`；任一法术结束或退场均调 `_restore_environment()` 关闭主光接管，直接误灭并行法术主光。 | `P0-T01, P0-T02, P0-T03, G11` |
| `spell_readout_presenter.gd:L82-91, L241-252, L260-278, L316-324` | `apply / _sample_form / _contact / _stored_release` | 严重 | `L83–85` 断裂改贴花+棱锥；`L241–243` 未分纯光幕与承载幕即生 `load_cracks`（破 `G09`）；`L248–251` 核体线性缩放；`L263–271` 无冲量门限即爆碎屑+印记（破 `G03`）；`L318–322` 未判能量余额 > 0 即放尘环与热爆团（破 `G12`）。 | `G03, G09, G12, C10, C18, C31, D13` |
| `spell_stage.gd:L15,50-75` & `spell_readout_bus.gd:L24-44,61-64` & `admitted_spell_session.gd:L58-60` | `cast_active / publish / clear / start` | **致命** | `cast_active` 单布尔锁 + `readout_bus.clear()` + 单 `cast_id` 过滤器彻底阻塞双术并发，缺乏独立于 `cast` 的 `world_id` 持久驻留绑定器。 | `P0-T01, P0-T03, G11` |

---

## 五、P0c Atomic Studio 挂载与复用直接施工表

> 下表可直接交予 `P0c Atomic Studio` 开发通道作为「零浪费组装台账」，区分 **台架外壳与夹具（5 项）** 与 **资产本体挂接（12 项）**。

### 5.1 Studio 外壳与物理校准夹具（5 项）

| 组别 | 源场景路径（`res://`） | 承担角色 | 对接 `atom.*` | 现状 | 直接挂载施工动作 |
| :--- | :--- | :--- | :--- | :---: | :--- |
| 外壳 | `res://art_lab/asset_viewer/AssetViewer.tscn` | 交互检视与 `25/55/85%` RGB8 连续性门禁壳 | `A03, A07, C05, C06` | `KEEP` | 保留 Play/Pause、时间滑杆、三机位与 `AB CUTS` 对比器，把硬编码 F03/F04 换为五接口插件槽 |
| 外壳 | `res://art_lab/asset_viewer/CourtyardWorkbench.tscn` | 实景 52.5°/18m 灯光、雾效与相机校准壳 | `E09, E10, E11, E12` | `KEEP` | 直接作为「实景样本」视图，增设顶部「去色盲测」与「关 Glow」全局一键 Toggle |
| 夹具 | `res://art_lab/medium_bench/MediumBench.tscn` | 水渠深度阶梯与三联介质去色对比台 | `A13, B01–B04, C20` | `KEEP` | 复用为 `GS1` 冰与 `GS4` 清水盲测基准；在水渠旁扩建第 4 槽承载 `B04` 高粘泥浆 |
| 夹具 | `res://art_lab/atom_bench_v0_4/AtomBenchV04.tscn` | 火盆/水渠/石柱庭院与 `0..9` 物理驱动夹具 | `A08, C18, C24, C25, D08, D13` | `KEEP` | 复用标准测试庭院布置与 10 档物理读数生成器 |
| 夹具 | `res://art_lab/actor_bench/ActorBench.tscn` | 角色动作、节拍与 240Hz 披风风场验收台 | `E01–E04, E13, E17, E18` | `KEEP` | 删去 `_build_spell_core:L322` 高亮测试球后直接服务 `GS3` 动作与受击签字 |

### 5.2 立即可挂资产与经微创剥离即可复用项（12 项）

| 组别 | 源资产路径（`res://`） | 承担角色 | 目标 `atom.*` | 现状 | 挂载前最小剥离动作 |
| :--- | :--- | :--- | :--- | :---: | :--- |
| 介质包 | `res://art_kit/media/ice/{ice_surface_stylized,ice_fracture}.tres` | `GS1` 寒冰外表面 + 断面双槽标准包 | `atom.B01` | `KEEP` | 槽 0 挂 `ice_surface_stylized`，槽 1 挂 `ice_fracture`，直接入 `GS1` 盲测 |
| 介质包 | `res://art_kit/media/rock/rock_stylized.tres` + `cleaved_stone.gdshader` | `GS3` 岩石与断面标准包 | `atom.B02` | `KEEP` | 挂载前确认所有测试宿主顶点色 `G`（苔）通道清零（干石 `G=0`） |
| 介质包 | `res://art_kit/media/water/water_surface_stylized.tres` + `wet_film.tscn` | `GS4` 清水与持久湿膜标准包 | `atom.B03, D03` | `KEEP` | 直接挂入 `MediumBench` 水槽与地形湿膜样条通道 |
| 图集库 | `res://art_kit/spells/textures/fluid_*_8x8.png` + `media/thermal/textures/*_8x8.png` | 通用 Mantaflow 8×8 灰阶流体与热烟帧 | `B05, B06, B09, D01, D09` | `KEEP` | 接入 `spell_fluid_volume` 调参面板作为中性体积原语 |
| 高模库 | `res://art_kit/atoms_v0_4/compressed_matter_core/CompressedMatterCore.tscn` | 棱面玄武压缩核与 5 相滑杆样本 | `atom.A08, C18` | `KEEP` | 屏蔽 `L151` 直写 S14 音总线后直接挂入 Studio，并替代 `F01_core` |
| 切块库 | `res://art_kit/atoms_v0_4/procedural_clipped_shards/cleavage_library.glb` | 16 件硬切面岩/木/冰母体基准库 | `atom.A15, C10, D07` | `KEEP` | 直接挂载充当 `D07` 碎块模板与 `H01` 自然石重拓扑样式对照 |
| 载体 | `res://art_kit/families/F03_arc_blade/F03_arc_blade.tscn` | `GS2` 开放气压锋面主载体 | `atom.A03, C04–C06` | `REFACTOR` | 清除 `arc_blade.gdshader` 青玉硬编码，改绑 `B06` 折光与五接口后挂载 |
| 载体 | `res://art_kit/families/F04_wave/F04_wave.tscn` | 闭合环形压力/声息前沿载体 | `atom.A07, C05, C06, C29` | `REFACTOR` | 同 `F03` 剥离青玉着色并核验 `0/2π` 径向缝过渡 |
| 载体 | `res://art_kit/families/F08_open_veil/F08_open_veil.tscn` | 开放薄层幕与可穿孔护盾样本 | `atom.A06, C11, C12, C24, C25` | `REFACTOR` | 修 `veil.gd:L131` `progress` 变量并对接 `structural_tear_puncture`（禁作固体墙） |
| 载体 | `res://art_kit/families/F11_ice_pillar/ice_floe.gd` | 水渠表层原位冻结浮冰板 | `atom.A13, C20` | `REFACTOR` | 移除 `pillar.gd` 水底上浮插值，使顶面锁定水面仅向下增厚（`G04`） |
| 载体 | `res://art_kit/families/F16_sigil/F16_sigil.tscn` | 立面与地面金石刻纹载体 | `atom.A14, B14, C29` | `REFACTOR` | 去掉 `sigil.gdshader:L31` 默认暖橙自发光，挂至 `plinth` 验证包覆 |
| 石作 | `res://art_kit/props/{plinth,cistern,cistern_wall,j09_bridge_panel,j09_bridge_pier}.glb` | Studio 基准台座与 `J09` 桥板/水渠道具 | `atom.A04, A15` | `REFACTOR` | **仅剥离 `rock_face_03` 暖棕写真贴图**，改绑厚涂 `trim_albedo / slate` 即挂 |
