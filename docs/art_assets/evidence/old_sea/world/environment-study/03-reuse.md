# 03　仓库里已经能生产什么

[总览](README.md) · [02 成熟方案](02-methods.md) · **[逐件来源、尺寸、碰撞与引用 · 44 件及 12 组](03-parts.md)** · [04 地理图](04-site.md)

**决定。** 保留旧库、生成源、导入侧车和引用路径。先借旧砌石、工坊杂砂岩样本与两种草形做跨输入对照。旧落石另作普通刚体和交接边界对照。旧地图整体、整盒池和旧地形假设不随件进入新场地。这里对原用途没有判退，也没有验证资产授权链、重导结果或运行时闭合性。

## 会让后续返工的四个具体差异

| 读到的事实 | 推论与处理 |
|---|---|
| [旧库砌石](../../../../../../game/art_kit/architecture/shoreline/kit_masonry/MasonryAshlarBlock.tscn)导出外包约 0.845 × 0.369 × 0.440 m，盒形 0.840 × 0.360 × 0.440 m。W1 [P 西平座](../../../../../../tools/asset_pipeline/old_sea_world/coast.py#L28)宽深 0.72 × 0.50 m，白模松石宽深 0.62 × 0.42 m | 正中放置旧砌石，外包沿 X 共超出约 0.125 m。外包不能断言接触或倾覆。**把悬挑当试验变量**，先在足够大的平座用原尺度，再改支承。不要把旧件缩成白模 |
| [旧落石](../../../../../../game/art_kit/architecture/shoreline/kit_geology/RockTalusBoulderM.tscn)外包 1.721 × 1.120 × 1.360 m，底界 Y −0.140。原碰撞盒高 0.98，中心 +0.48。两件都是网格与物理主体分支并列 | 旧落石超出小座很多，另选宽阔岩台或码头。不能只令两件原点同高。单看旧盒和网格下界已相差约 0.13 m。工坊直读 GLB 作为普通刚体。三块同存的外壳不能整体作为一块共享实体移交 |
| [直渠](../../../../../../game/art_kit/architecture/shoreline/kit_waterworks/CanalRunnelStraight3m.tscn#L7)壁中心 X ±0.60，壁厚 0.30，底板宽 0.94。[钙华池](../../../../../../game/art_kit/architecture/shoreline/kit_geology/TravertinePoolBasin.tscn#L7)仅有 3.55 × 0.84 × 2.65 的整盒 | 渠的碰撞净宽 1.20 − 0.30 = 0.90 m，底板两侧各有 0.02 m 横向搭接。旧海 P 要 1.20 m 净腔。保留独立底壁的组织与矿缘研究，不能拿外宽或盒顶填腔。见[剖面](05-pool.svg) |
| [旧草场脚本](../../../../../../game/art_lab/shoreline_world/shoreline_grass_field.gd#L5)直接读两件 GLB，另有旧盆地高程、法线与建筑排除区。[旧湖水](../../../../../../game/art_lab/shoreline_world/shaders/water_mirror_sea.gdshader#L99)按 280 × 250 m 旧盆地映射深度 | 草场与湖面都不能整套搬入。借两种草形、叶材质、环境参数和零扰动行为。重新从当前有效地形与实际边界取位置。两个草的薄场景无显式上级引用也不代表 GLB 闲置 |

### 同名的检视组与模型

[工坊组合表](../../../../../../game/art_lab/atomic_studio/hydric/specimens.json#L17)中的 `talus` 是一组不同试件。表内叫 `talus` 的模型设有 `rigid: true`，走[普通刚体](../../../../../../game/art_lab/atomic_studio/hydric/structure_rig.gd#L106)，碰撞取凸包。组内的 `ashlar` 与 `stratum` 可以走[材料入口](../../../../../../game/art_lab/atomic_studio/hydric/structure_rig.gd#L204)。工坊按样本尺寸重设三轴比例，不能据此认定原尺寸、旧场景碰撞或断面已合格。

| [源件对应](../../../../../../game/art_lab/atomic_studio/hydric/structure_rig.gd#L16) | 顶点 V / 无向边 E / 三角 F | 按共边分组的面数 | V − E + F | 纸面用途 |
|---|---:|---:|---:|---|
| 旧库砌石 `ashlar` | 24 / 66 / 44 | 44 | 2 | 有工坊移交先例。原尺与原座待核 |
| [杂砂岩样本](../../../../../../game/art_kit/A_carriers/matter/stock/greywacke.glb) `stratum` | 50 / 144 / 96 | 96 | 2 | 借工坊原物作另一种形体。它在 44 件之外 |
| 旧库落石 `talus` | 150 / 432 / 288 | 88、88、112 | 6 | [生成源](../../../../../../tools/asset_pipeline/build_shoreline_geology_kit.py#L154)合放主石和副石。留作拒绝整件移交的反例与外观参考 |

直接读取三个 GLB 的索引和局部 `POSITION`，合并同坐标顶点，核两两反向的共享边，沿边求连通分量。另以坐标保留 6 位和 5 位小数复算，三件计数均未变。这只查源几何的必要条件。[现行准入](../../../../../../game/world_law/capabilities/quadrature/stock.hpp#L5)还要在实际变换后核支撑平面、体积和库存。单壳与欧拉数 2 不保证凸性或通过。普通碰撞允许的近似不能拿来补出可借用的料。详见[实体交接](06-handoff.md#stone)。

## 从作者工具追到宿主

| 来源、已存在的能力 | 继承粒度 | 明确隔离 |
|---|---|---|
| [W0 地理记录](../site.md#survey) → [Survey](../../../../../../tools/asset_pipeline/old_sea_world/survey.py#L68) → [分组生成](../../../../../../tools/asset_pipeline/old_sea_world/build.py) → [写入六个分场景](../../../../../../tools/asset_pipeline/old_sea_world/pack.gd) → [独立入口](../../../../../../game/art_lab/old_sea/OldSeaWorld.tscn) | 沿用坐标、样线、切孔、几何接头和已测通行条件。生成结果可重建 | 临时网格、白模调色、图层启停与材质覆盖只限 W1。构件母件和手工场景不能放进会被重写的结果 |
| [旧海岸水工及构形基础](../../../../../../tools/asset_pipeline/build_shoreline_kit.py)、[地质](../../../../../../tools/asset_pipeline/build_shoreline_geology_kit.py)、[砌体](../../../../../../tools/asset_pipeline/build_shoreline_masonry_kit.py)、[植物](../../../../../../tools/asset_pipeline/build_shoreline_flora_kit.py)、[地形贴图及旧盆地](../../../../../../tools/asset_pipeline/build_shoreline_terrain.py)、[预制组合](../../../../../../tools/asset_pipeline/build_shoreline_prefabs.py) | 原路径引用独立资源。可复用尺寸化构造、材质通道和子件组合方法。原生脚本与导出件分别回查 | 生产脚本会写既有资源。此次只读。GLB 不能还原全部构造意图。没有确认每件另有可编辑 .blend，未用同名文件替代来源 |
| [旧眺望入口](../../../../../../game/art_lab/overlook_world/OverlookWorld.tscn)与[旧海岸入口](../../../../../../game/art_lab/shoreline_world/ShorelineWorld.tscn) | 观察远近分组与多件复用。[环境风输入](../../../../../../game/art_lab/shoreline_world/shoreline_world.gd#L192)可对照树、草、水如何共用来风 | 前者的近、中、远资产只作层级参考。后者仍由[默认场景](../../../../../../game/project.godot#L10)调用。场景内材质写入与地理参数不外溢 |
| [旧池面](../../../../../../game/art_kit/B_media/water/water_surface.gdshader#L96)与[工坊的固液光路](../../../../../../game/art_kit/B_media/matter/interface_optics.gdshaderinc) | 可从既有屏幕取样、厚度、材料坐标和界面响应出发。分别查[运动与输入](07-look.md#water) | 前者有时间漂移，后者依赖真实材料场且保留工坊参考光。静水和外景光方向要另验 |
| [人物工作台](../../../../../../tools/asset_pipeline/old_sea_world/workbench/README.md)和[版本记录规程](../../../../v2/old_sea_character_production.md#record) | 借同机位对照、换光、重开源件、父版与失败版并存的做法。优先原生 Blender 操作 | 当前工具有角色部位、视角和身份校验。未验证能直接载入环境，勿改人物工作台，勿复制一套环境工作台 |
| [原有砌体表现](../../../../../../game/art_kit/architecture/belfry/painted_module.gd)、[合批](../../../../../../game/art_kit/architecture/baked_masonry.gd) | 前者覆盖子网格材质，后者可按材质与烘焙图集整理永久静态几何。先比稳定墙段 | 无差别覆盖会抹掉需要独立表现的石、铜和湿痕。合批用到光图 UV2 和特定地板裁剪逻辑，不能默认用于活动块或孔洞 |
| [中庭](../../../../../../game/art_lab/courtyard_slice/courtyard_slice_stage.gd#L369)、[工坊](../../../../../../game/art_lab/atomic_studio/hydric/structure_rig.gd#L145)、[已有交付](../../../material_handoff/README.md#L41) | 中庭验证过八件既有落石的绑定与重开。工坊有普通刚体和共享材料两条对照，场景可以借其调用顺序 | 中庭的局部观察不证明旧海原碰撞替换。工坊会按样本要求改变比例、放统一底床并提供灯光和输入。不得照搬这些条件 |
| [物质宿主](../../../../../../game/world_law/capabilities/material_world.gd)、[原物交接](../../../../../../game/runtime/material_member.gd)、[空间参照](../../../../../../game/runtime/spatial_hand.gd) | 前两者用于验证场地与材料交接。后者是将来复用指向的候选 | 共享世界不反向依赖地图。自由操纵仍按[主线停点](../../../../v2/execution_roadmap.md)看实际交付。此次不接人物、施法或输入 |

<a id="viaduct"></a>
## 一份桥段在三个地方的真实引用

这件桥段位于 [valley/viaduct.glb](../../../../../../game/art_kit/architecture/valley/viaduct.glb)，在 44 件附表之外。源头的[石作构形与导出](../../../../../../tools/asset_pipeline/build_belfry.py#L87)保存顶点色，按边组倒角、三角化。[河谷桥段](../../../../../../tools/asset_pipeline/build_river.py#L97)用同一套做法生成 5 m 重复跨和拱上小柱。[中景残端](../../../../../../tools/asset_pipeline/build_overlook_mid_far.py#L360)另做破口，保留与完整跨的端部关系。已有源件和接头可以分别沿用。

| 实际场景 | 同一桥段的文本实例 | 组合差异 |
|---|---:|---|
| [旧海岸](../../../../../../game/art_lab/shoreline_world/ShorelineWorld.tscn#L1445) | 8 | 两侧各 4 跨。[装配源](../../../../../../tools/asset_pipeline/build_shoreline_world.py#L426)在中间另接一组残缺水道 |
| [眺望场景](../../../../../../game/art_lab/overlook_world/OverlookWorld.tscn#L758) | 4 | 整跨接单独的残端。中远景[统一覆材并关影](../../../../../../game/art_lab/overlook_world/overlook_world.gd#L206) |
| [工坊蓄水廊](../../../../../../game/art_lab/atomic_studio/hydric/CisternGallery.tscn#L365) | 2 | 作为 Vista 下的两处远景。这里的引用不代表桥已经接入物质系统 |

计数只读这三份文本场景中指向同一资源的实例声明，不把资源声明自身算入，不断言运行时同时出现 14 跨。**最值得继承的做法是在不同场景引用同一份原件，局部残损由另一件衔接。** 旧海两廊的曲率、接头和通行口径不同，不能直接拼这座旧桥。

### 还有哪些做法要留在原来的适用范围

- [眺望入口](../../../../../../game/art_lab/overlook_world/OverlookWorld.tscn#L24)另列近 10、中 5、远 3 份专用 GLB。可回到[近岸挑岩](../../../../../../tools/asset_pipeline/build_overlook_near.py#L341)、[拱](../../../../../../tools/asset_pipeline/build_overlook_near.py#L439)、[柏树](../../../../../../tools/asset_pipeline/build_overlook_near.py#L889)和[中景岩面](../../../../../../tools/asset_pipeline/build_overlook_mid_far.py#L549)看制作分工。它们是不同内容的空间分组，不能作为同一构件无缝切档的证据。[双层远山](../../../../../../tools/asset_pipeline/build_overlook_mid_far.py#L956)的半径范围 332–364 m、440–482 m，且给特定方向留谷口。直接放在 A 附近会侵入旧海路线的距离范围。旧海远景要从本图视线与可达范围重算。
- [原建筑套件](../../../../../../tools/asset_pipeline/build_architecture_kit.py#L26)有单独母图、条带、倒角和静态光图流程。[墙体导入设置](../../../../../../game/art_kit/architecture/meshes/wall_masonry_intact.glb.import#L36)调用[后处理](../../../../../../game/art_kit/architecture/architecture_import.gd#L5)，会按件名指定静态材质，给特定地板加整片承托。旧海岸 44 件的导入侧车中该脚本路径均为空。不把整片走面套给可撤石或空池。若需复作旧套件，先核[本地母图依赖](../../../../../../tools/asset_pipeline/build_architecture_kit.py#L618)。两份 v1 文件在本机有路径记录，未验对应版本和生成结果。
- [已有预制脚本](../../../../../../tools/asset_pipeline/build_shoreline_prefabs.py#L90)写薄场景，[旧海岸场景源](../../../../../../tools/asset_pipeline/build_shoreline_world.py)负责组合。保留这种职责分离。能由原路径实例引用解决的换用，不复制可编辑源和导出件。关停旧地图与处置共享件分别提案。

## 一次取用需要保护什么

1. **源件。** 同一构件优先引用一处。保留源脚本、原网格、.import、UID、材质依赖及调用者。改位置用实例变换，改局部风化用实例参数。要改拓扑时先辨别是否值得成为独立变体。
2. **依赖。** 旧场景、草场直读、工坊直读是不同使用方。迁移前应查隐式加载、二进制、动态引用、旧工程复作和外部许可，分开复测。当前不做搬迁、批量重导、清库或默认入口切换。
3. **处置。** 不适配 P 区不等于原件失效。真正判退时按[退回台账](../../../../v2/rejected_assets_tech_specs.md)记录精确位置、病因、重构方案与隔离条件，交 Gate 决定。此表不发放清理许可。
4. **记录。** 本附表是研究时点的读取结果，无运行时依赖。生产阶段只在[原三份记录](../../../../v2/old_sea.md#handoff)填写场地、已验证构件和试装结果。
