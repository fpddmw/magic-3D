# 海岸与遗迹两级模块化资产架构规范（`L1` 原子构件 → `L2` 场景预制）

> 本文只约束海岸与遗迹场景构件。L1、L2 在此指模块层次，与[原子演出](atomic_presentation_blueprint.md)的覆盖等级分开。原场景任务拟系统性淘汰此前一次性烘焙的巨型场景单体（Setpieces）与跨类别粘连模型，建立与 Astra（[build_belfry.py](../../../tools/asset_pipeline/build_belfry.py) / [build_vespers.py](../../../tools/asset_pipeline/build_vespers.py)）一致的工业化**两级模块化资产管线**。

---

<a id="playable-candidate"></a>
## 旧海岸作为工程参考时的边界

[《旧海之下》试玩支线](execution_roadmap.md#playable-world)使用独立布局，具体采用哪些构件按[资产交接与复用检验](old_sea.md#handoff)逐件判定。以下一至五节保留旧海岸构件和漫游版本的制作记录。拼装、通行和空场性能记录不能代替新场景的艺术签收或证明已接入魔法。

- **拼装粒度与受力粒度分开看。** [整墙](../../../game/art_kit/architecture/shoreline/kit_masonry/WallAshlar3m.tscn)按一只静态盒碰撞，[散石](../../../game/art_kit/architecture/shoreline/kit_masonry/MasonryAshlarBlock.tscn)的可见模型和静态碰撞分属两个节点分支。选用前要核对实体归属、真实接合和移交后的碰撞。不能从可见砖缝直接推断逐砖可拆。
- **可见水面与可用水量分开看。** [场景中的渠面与池面](../../../game/art_lab/shoreline_world/ShorelineWorld.tscn)只提供外观。[直渠](../../../game/art_kit/architecture/shoreline/kit_waterworks/CanalRunnelStraight3m.tscn)有槽底与侧壁，[钙华池](../../../game/art_kit/architecture/shoreline/kit_geology/TravertinePoolBasin.tscn)的整块盒碰撞占据池腔。若选用，先核对容积、进出口和[物质域可接受的边界](../../../game/world_law/capabilities/solid_sections.gd)，再确定接入范围。

---

## 一、此前 19 件资产退回与拆解的根因分析

| 失效模式 | 涉及旧资产 | 工程根因 | 彻底修正原则 |
|---|---|---|---|
| **实体石块树冠与石材着色器错配** | `ruin_embracing_tree_a.glb`、`windbent_coastal_tree_b.glb` | 为避免制作透明叶簇图集与植被着色器，用 `polyhedron_rock` 切削实心多面体叠加 `paint.gdshader` 充当树叶，树冠像悬浮绿色石饼，无光影通透感 | 树干/枝桠走 3D 树皮流形；树冠叶片改用 **4 象限烘焙水粉叶簇图集 + `foliage_canopy.gdshader`（`alpha_to_coverage` + 穹顶法线传递 + `BACKLIGHT` 次表面透光 + 微风摆动）** |
| **跨物种/跨界域硬件粘连** | `ruin_embracing_tree_a.glb`（树根焊砖）、`coastal_reed_sedge_kit.glb`（石+苔+三类植物焊死）、`valley_flank_ridge.glb`（山体+草皮+界碑焊死）、Batch 3–4（常春藤焊死进墙体） | 把特定摆位假设与多种完全不相关的物质绑定在同一 `.glb` 内，导致树无法种在平地、水草无法下水、墙体复制连藤蔓完全同步 | **四类资产绝对解耦，原点归零**：石块、砖墙、水渠/地砖、植物严格分置四个独立 `kit_*` 目录，零跨类焊接 |
| **巨型单体建筑不可复用** | `sanctuary_broken_spire.glb`（`37.6 m`）、`sanctuary_ring_arcade.glb`（写死 `R=33 m`）、`sanctuary_oculus_gate.glb`、`cloister_blind_arcade.glb` 等 | 对着概念图烘焙整栋双层带屋顶带拱门的巨型 `.glb`，一旦需要不同半径圆环、方院、矮钟楼或不同破损节奏就必须重造 `.glb` | 把柱、基座、柱头、整墙、断墙、尖拱、飞扶壁、檐口、女儿墙、山墙、屋顶板、破损屋面、散砖与装饰全部拆为 `L1` 标准构件；建筑在 Godot `prefabs/*.tscn` 内由 `L1` 构件乐高拼装（`L2`） |

---

## 二、两级模块化架构与统一尺寸契约

所有 `L1` 构件放置在 `game/art_kit/architecture/shoreline/` 下四个严格隔离的纯类目子目录中，`L2` 预制体放在 `prefabs/`（**纯 `.tscn`，零新增 `.glb`**）：

- **`kit_masonry/`（`21` 件纯砖石、青铜与屋顶建筑原子，零植物）**：统一 `3.00 m` 标准开间模数（`x ∈ [-1.50, +1.50]`）、`3.60 m` 墙高与 `4.00 m` 柱高模数；复用 `res://art_kit/architecture/belfry/paint.tres`。
- **`kit_waterworks/`（`7` 件纯铺装、明渠、分水池、挑流嘴、台阶与流水落瀑片原子，零植物）**：与 `kit_masonry/` `3.00 m` 模数严格对齐，`y = 0.0` 为行人基准面，铜渠内底统一定标 `y = -0.24 m`、槽宽 `0.88 m`；新增 `WaterSpoutPlume.tscn`（`water_spout_plume.glb`，165 顶 / 280 三角面 / `degen = 0`，直接复用 `belfry/painted_module.gd` 挂载 [waterfall_plume.tres](../../../game/art_kit/architecture/shoreline/materials/waterfall_plume.tres)，`shadows_disabled` 且仅由 `flow_speed`/`flow_path_m` 驱动、零 `TIME`）；其余构件复用 `belfry/paint.tres`。
- **`kit_geology/`（`7` 件纯崖岩、叠页岩、海岸砾石、钙华阶与海岸盆地地形基底，零植物零人工砖）**：底部中心/自然搁置原点，全周向 `360°` 雕塑可自由旋转缩放；新增 `ShorelineBasinLandmass.tscn`（`shoreline_basin_landmass.glb`，`280 m × 250 m` 连续弧形浅滩、潮汐沙洲、湿沙浪涌带与起伏草甸山坡 + `-colonly` Jolt 碰撞体，直接复用 `belfry/painted_module.gd` 挂载 kit 内的 [shoreline_terrain_splat.gdshader](../../../game/art_kit/architecture/shoreline/materials/shoreline_terrain_splat.gdshader) 与 [shoreline_terrain_splat.tres](../../../game/art_kit/architecture/shoreline/materials/shoreline_terrain_splat.tres)，保证 `game/art_kit/architecture/shoreline/` 零反向依赖 `art_lab/`）；其余岩体使用 `shoreline/trim_paint.tres`。
- **`kit_flora/`（`9` 件纯单物种植物与攀爬根藤原子，零石头零砖块）**：配套 `1024×1024` 四象限水粉植物透贴图集（`foliage_atlas_albedo.png` + `foliage_atlas_normal.png`，已通过 `VRAM Compression + Mipmaps` 审计，其中 `Q2b` 重绘为 42 根暮色苔绿—金穗细弯草茎）与专属 `foliage_canopy.gdshader`（`bmesh` 显式写入 `FoliageUV`/`Pigment` 解决 Blender 4.5 导出全图集退化 UV 问题，支持 `MultiMeshInstance3D` 按簇微调冷暖苔金）；新增轻量化草海/沙丘苇羽单元 `FloraMeadowGrassClump.tscn`（10 卡 / 120 面）与 `FloraDunePlumeTuft.tscn`（10 卡 / 120 面）。
- **`prefabs/`（`12` 组纯 `.tscn` `L2` 拼装预制件，总计 `44` 件 `L1` + `12` 套 `L2`）**：含残断高架水渠（`Prefab_BreachedAqueductSpan.tscn`）与海上平顶圣路方柱（`Prefab_SunkenProcessionalPillar.tscn`），全部通过组合上述 `L1` 构件实现直院、方院、高架渠、`32–33 m` 环形圣所、八角断塔与海岸带，无需再造任何巨型 `.glb`。

---

## 三、施工与验收三阶段清单

1. **阶段 1（已完成）**：清理旧 19 件单体与脚本 → 交付 `kit_masonry/`（`21` 件）与 `kit_waterworks/`（`7` 件，含 `WaterSpoutPlume`）共 `28` 件 `L1` 建筑与水工原子 + [L1 砖石与水工全览对比板](../evidence/shoreline/modular_l1_masonry_waterworks_audit.jpg)。
2. **阶段 2（已完成）**：绘制透贴水粉植物图集与着色器 → 交付 `kit_geology/`（`6` 件）与 `kit_flora/`（`7` 件）共 `13` 件自然地貌与植物原子 + [L1 地貌与植物解耦对比板](../evidence/shoreline/modular_l1_geology_flora_audit.jpg)。
3. **阶段 3（已完成）**：在 `prefabs/` 中纯靠 `L1` 实例拼装出 `12` 套可复用的 `L2` 建筑与场景预制件 → 交付 [L2 预制与一库多用拼装验证板](../evidence/shoreline/modular_l2_prefabs_and_kitbash_proof.jpg) 与 `audit_slice_imports.py` 零违规复核（`68/68` 通过）。

---

## 四、`Batch 6` 360° 开放世界实机组装与 Apple M6 性能门禁（`ShorelineWorld.tscn`）

基于上述 `41` 件 `L1` + `12` 套 `L2` 预制件（及只读复用的 `belfry/`、`valley/`、`BasinGuide.tscn` 资产），在 [ShorelineWorld.tscn](../../../game/art_lab/shoreline_world/ShorelineWorld.tscn)（`433` 个节点，`52` 处去重场景资源引用）中完成 **Batch 6A–6C** 360° 开放世界实机组装：

- **统一明暗对照黄昏天穹与无环镜面水体（零 `TIME` 驱动）**：
  - `sky_shoreline_twilight.gdshader`（`radiance_size = 3`，`256×256` 动态球形天空）：前瞻 `-Z` 蒙纱暖月与 `180°` `+Z` 峡谷余晖山口统一对齐。
  - `water_mirror_sea.gdshader` + `waterfall_plume.gdshader`：移除循环 `World3D` 平面 `SubViewport`，改用 Godot 4.5 Forward+ `SSR` + 球形天空反射 + 10 盏星灯解析高光（[shoreline_world.gd](../../../game/art_lab/shoreline_world/shoreline_world.gd)）；波纹与落瀑完全由 `ambient_breeze`、`canal_flow_m_s` 与 `ripple_sources` 驱动（`ambient_breeze = 0` 且 `canal_flow_m_s = 0` 时静水平整如镜）。
  - 远景生态只读复用 `valley/pennon.glb` 飘旗与 `valley/swift.glb` + `roost.gd` 盘旋飞鸟（海湾断塔 9 只、山谷引水渠 7 只）。
- **双模式玩家机位与 Jolt 3D 多层可行走性**：
  - [shoreline_player_rig.gd](../../../game/art_lab/shoreline_world/shoreline_player_rig.gd) 搭载 `BasinGuide.tscn` 法师，`[WASD+Space]` 移动/跳跃，`[V]` 在 **360° 自由环视第三人称**（`FOV 46°`, `dist 4.6 m`）与 **52.5° 俯视 2.5D 战术视角**（`FOV 30°`, `dist 18 m`）间平滑切换，`[C]` 切换 `PURE_CLAY` / `STYLED`，`[0..6]` 切换预设视点，`[H]` 显隐 HUD。
  - Jolt 实测双层楼梯连续攀登：`WestStairFlight1` 平台实测 `y = 1.8009 m`，经 `WestStairFlight2` 至二层回廊实测 `y = 3.6009 m`，零物理警告。
- **Apple M6 Metal（`1920×1080`, `VSync Off`, 120 实机帧）性能与规范审计**：
  - 平均帧耗：**`8.35 ms`**（~`120 FPS`，远优于 `≤ 14.7 ms` 目标与 `≤ 16.6 ms` 上限）；`P95`：**`9.90 ms`**。
  - 平均 Draw Calls：**`472`**，总图元：**`3,630,437`**，显存占用：**`332.7 MiB`**（远低于 `≤ 600 MiB` 红线）。
  - `audit_slice_imports.py --scope game/art_kit/architecture/shoreline`：`68/68` 通过、`violations = 0`；水着色器零 `TIME`、GDScript 零内联 `Shader.new`。
  - 全景同机位 `PURE_CLAY` vs `LIT` 终验图板：[Batch 6C 360° 开放世界 6 机位对比总板](../evidence/shoreline/batch6c_final_open_world_audit.jpg)。

---

## 五、`Batch 7` `280 m × 250 m` 弧形沙滩、潮汐沙洲、草甸山坡与 `MultiMesh` 风吹草浪扩建

为彻底打破早先 `22 m × 78 m` 窄石板走廊的空间局限，在保留上述完整 360° 遗迹与水工主体基础上，通过严格解耦的三层系统将可自由探索陆地扩建至 **`280 m × 250 m`**：

1. **连续海湾盆地地形与高精度深浅海图（[build_shoreline_terrain.py](../../../tools/asset_pipeline/build_shoreline_terrain.py)）**：
   - `eval_basin_terrain(x, z)` 统一生成东西延伸各 `140 m` 的**弧形湿沙海滩**、左右两道**涉水潮汐沙洲**（`y ≈ -0.03 m` 微微探出 `-0.32 m` 海面）、以及向两侧与内陆绵延抬升至 `+16 m` 的**起伏草甸山坡**；同步精确开挖中央青铜渠/铺装基槽与 `z = 21 m` 侧门草坪平地，并让 `+3.60 m` 二层回廊外缘平顺对接山坡高地。
   - **湿沙反光与近岸浅海着色**：`shoreline_terrain_splat.gdshader` 用双尺度 `37°` 旋转采样彻底消除大地形平铺格子感，并与水线湿沙带联动产生低粗糙度水膜反光；`water_mirror_sea.gdshader` 采样 `shoreline_bathymetry.png` 在浅滩与沙洲边缘呈现冷碧绿浅水吸收及可控浪沫线（零 `TIME`）。
2. **`MultiMesh` 解耦风吹草甸（[shoreline_grass_field.gd](../../../game/art_lab/shoreline_world/shoreline_grass_field.gd)）**：
   - 依附精确地形曲面与建筑避让掩码，GPU 实例化铺设 **`8,800` 丛 10 卡草甸簇 + `2,400` 丛 10 卡海滨苇羽芦荻**（合计 `11,200` 簇），由 `ambient_breeze` 统一驱动随风摇曳且 `PURE_CLAY` 模式自动切回剪裁白模卡面。
3. **打开回廊、直通沙滩与山坡的探索动线**：
   - 打通左右前景侧门与二层高台外侧（`z = 45..51 m`）通向草坡的路径，移除 `z = 1.5, 4.5 m` 外侧石砖使湿沙滩与苇草直接环抱钙华水池，将门前阻塞砾石移至侧墙脚 `z = 24.2 m`，并在西沙洲添置倾斜望海残柱灯塔、东浅滩添置涉水断桥与钙华潮汐池、东西草坡山脊添置古橡树与山丘遗迹；Jolt 3D 实测可从 `+3.60 m` 二层石廊（实测楼梯中台 `1.8000 m`、上台 `3.6010 m`）直接走上 `+5.09 m` 草甸高坡（`(-26.84, 5.09, 54.46)`），亦可直接穿过 `z = 21.0 m` 西侧门走入西侧湿沙滩涉水（`(-35.26, 0.79, 5.30)`）。
4. **Apple M6 `1920×1080`（`VSync Off`, 120 帧）扩展世界性能实测与证据板**：
   - 平均帧耗 **`7.69 ms`**（~`130 FPS`），`P95 = 8.86 ms`，Draw Calls `378`，图元 `4,553,514`，显存 **`337.0 MiB`**（`audit_slice_imports.py` 73/73、`shoreline 7/7` 合规，`violations = 0`；`ZERO_ART_LAB_REFS_IN_KIT`；`ZERO_DRIVER_INVARIANT_OK`；无任何常驻测试脚本）。
   - 6 机位 12 帧（全唯一 SHA-256）`PURE_CLAY` vs `LIT` 扩建对比总板：[Batch 7 沙滩与草甸开放世界对比总板](../evidence/shoreline/batch7_open_world_beach_meadow_audit.jpg)。
