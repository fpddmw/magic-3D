# 02　哪些成熟做法值得借

[送评总览](README.md) · [01 画面对读](01-views.md) · [03 现有能力](03-reuse.md) · [08 怎样比较](08-trials.md)

**2026-12-21 文献与接口实读。** 选型首先看能否改动原件、迁往别处、撤去一个作用。其次看在本项目 1080p 连续转身时，相对简单做法多保住了什么。下列“取舍”都是旧海的纸面判断。外部案例只借方法，未下载模型、移植源码、安装插件或复用第三方图像。GDC 会话页标到摘要层，不能从简介推定其算法细节或本机性能。

## 1　地貌编辑要能回到原来的坐标

**从道路改动检验生产方式。** Guerrilla 的 [Horizon Zero Dawn 布置系统](https://www.guerrilla-games.com/read/gpu-based-procedural-placement-in-horizon-zero-dawn)让美术定义布置规则，并在玩家附近动态求值，例子涉及改道和移动植被线。旧海优先借用“改一段路，附近分布跟着改”的作者体验。先让现成地形与路线在离线阶段给出禁入边界，保存手工覆盖。在重新接近时临时重造可取走的东西，会与已有世界身份冲突。普通远草可以重建，搬过的石头不可以。

| 备选 | 经查可用的办法 | 落在旧海的代价和选择依据 |
|---|---|---|
| W1 地形继续承担全部结构 | [现有源](../../../../../../tools/asset_pipeline/old_sea_world/terrain.py)能沿样线切分地表 | 最少新依赖，适合宽缓地段。单一高程没有同一平面坐标的上下两层。用它表达拱下与掏空岩缘会丢失净空 |
| 可编辑地形组件 | [Terrain3D v1.1.0-stable 发布页](https://github.com/TokisanGames/Terrain3D/releases/tag/v1.1.0-stable)列出 Godot 4.5 和 macOS。[项目](https://github.com/TokisanGames/Terrain3D)标 MIT，[平台说明](https://terrain3d.readthedocs.io/en/stable/docs/platforms.html)另列 macOS 二进制加载注意事项 | **保留备选。** [1.1 导入说明](https://terrain3d.readthedocs.io/en/stable/docs/import_export.html)推荐 EXR 或 R16，导入位置对齐区域，异尺寸补齐，R16 需另记高程范围。旧海厘米 PNG、原点和开孔不能直接假定兼容。须另审二进制来源与许可，证明导出再读仍对准接头，比较地形反复编辑的净收益。当前没有安装需求 |
| 现有高程配独立复杂网格 | [HeightMapShape3D](https://docs.godotengine.org/en/4.5/classes/class_heightmapshape3d.html)是规则格，支持在 GodotPhysics 与 Jolt 中以 NaN 挖孔，另置碰撞。可继续沿用 W1 切孔三角面，也可将规则内区与非规则边缘分开比较 | **首选沿用已有切孔，复杂部位另装。** 不把 NaN 当任意曲线裁切。只有碰撞生成成为瓶颈才试规则格。旧海池壁只有 0.30 m 厚，原高程源的 0.60 m 间距无法独立界定池腔。[Jolt 的内部边处理](https://docs.godotengine.org/en/4.5/tutorials/physics/using_jolt_physics.html)也不能替代不同物体之间的几何对齐 |

## 2　岩石与厚涂的成本应花在轮廓和可携带的细节上

- **地貌。** Ghislain Girardot 在 [Shardbound 场景制作复盘](https://80.lv/articles/technical-challenges-of-game-environment-production)中以平铺底层、独立雕刻的模块岩石和过渡层组织崖壁。借用大面与接近时显形的岩块分工。旧海可从背面和水里看岩脚，二维过渡只能留给细小色差。大崩口、掏蚀、落脚厚度要由网格给出。选择手雕时看最弱的侧逆光，选择程序时看多块并排是否同一模具。两者都对照现成岸岩。
- **绘制。** [风格化建筑的作者复盘](https://80.lv/articles/creating-a-stylized-fantasy-house-in-blender-and-3dcoat)先用条带贴图确定材料区域，再人工修绘，细节集中在焦点。借给压顶、铜边、砌体。绕行会改变焦点，磨痕应服从接触关系。会移交的石头先验证随体矿纹，再决定哪些独立 UV 细节有必要保留。[Godot 4.5 纹理导入](https://docs.godotengine.org/en/4.5/tutorials/assets_pipeline/importing_images.html)要求按实际 3D 用途查压缩与 mip。叶缘、斜向细线和金属高光应在运动中复核。
- **交付。** [Blender 4.5 glTF](https://docs.blender.org/manual/zh-hans/4.5/addons/import_export/scene_gltf2.html)说明导出会三角化，UV 断处和硬边可拆点，曲线需转换。保留可编辑母版，独立 GLB 是交付件。比较导出后表面槽、尺度、接头、闭合性和断前外形，不能用 Blender 的点数或名称作运行时身份。既有石材和地形有不同的通道需求，详见 [07](07-look.md)。

## 3　弧形建筑先验闭合，再投入雕刻

Bethesda 开发者的 [Skyrim 模块设计复盘](https://www.gamedeveloper.com/design/skyrim-s-modular-approach-to-level-design)将模块占地和不同子组绕回原处的闭合试验放在生产前期。旧海把平面网格换成已定的中心线、局部切向、两端标高与行道净宽。南北两条不同坡势都要回到 T，还要保住下面的第 5、7 跨。单独两块能拼接只证明局部。

| 选择 | 适用位置 | 风险与下一步 |
|---|---|---|
| 纯手摆单块 | 高辨识度残端、近景破面 | 艺术控制最直接。重复修正两廊的标高、曲率与接头成本高，需保留母件引用和人工调整 |
| 沿线排列独立实例 | 拱脚、拱券、压顶、踏段的重复关系 | 首选已有测线计算位置，人工确定母件、大形、节奏和例外。[Blender 实例](https://docs.blender.org/manual/en/4.5/modeling/geometry_nodes/instances.html)可共享几何，[实现实例](https://docs.blender.org/manual/en/4.5/modeling/geometry_nodes/instances/realize_instances.html)会增加实际几何处理量。只在需要改变单体形状时转实。只有源端反复调曲率明显受限才比较 Geometry Nodes |
| 整跨合并 | 永久稳定且已验证的远形 | 能减少绘制提交，失去局部修改和撤件自由。先从同一放置关系派生，保住拱洞和缺口。可接管部分排除在外 |

[Godot 导入配置](https://docs.godotengine.org/en/4.5/tutorials/assets_pipeline/importing_3d_scenes/import_configuration.html)允许用继承场景保存本地修改，但不能删掉继承来的基底节点。独立换件优先采用薄场景引用 GLB，接触主体在需要的层级装配。整面墙的砖缝无法产生一组可分别接管的实体。

## 4　草海要兼顾叶尖、风向与远处的大明暗

[Sucker Punch 的程序草 GDC 摘要](https://gdcvault.com/play/1027033/)给出 GPU 单叶生成与独立运动的上限参照。[团队的风与特效复盘](https://blog.playstation.com/2021/01/12/how-stunning-visual-effects-bring-ghost-of-tsushima-to-life/)说明风感依赖许多受体协作。旧海先让已有草簇与树冠服从同一世界方向和时刻，近处保留独立穗与根部权重。只有掠视下草簇成排、交叉面显著且缩小分块或重做簇形仍无效，才值得比较逐叶方案。背景风和具备物质作用的局部空气分别申明来源。

[MultiMesh](https://docs.godotengine.org/en/4.5/tutorials/performance/using_multimesh.html)整组裁剪，[网格 LOD](https://docs.godotengine.org/en/4.5/tutorials/3d/mesh_lod.html)依据屏幕尺度并以物体包围盒近点选档，同组实例共用一档。故按区域与密度组织，先比现有整组与分块，计过绘和提交。再用[可见范围与滞回](https://docs.godotengine.org/en/4.5/tutorials/3d/visibility_ranges.html)比较远簇或地表接续。不能只看实例总量。[遮挡剔除](https://docs.godotengine.org/en/4.5/tutorials/3d/occlusion_culling.html)优先在有厚实体挡视线的拱下验证，湖面开阔处须证明净收益。

## 5　水的深浅、反射与可用量有三种证据

[Far Cry 5 的水体演讲摘要](https://www.gdcvault.com/play/1025033/Advanced-Graphics-Techniques-Tutorial-Water)将多种水域的合成与水面像素开销一起讨论。旧海取其测量方法，在 A 平望、H 俯看、近池满屏水三种情况下各测增量。不同视角共用实际岸线与底床，不搬入另一套水体模拟。

1. **透底。** 对照[深度重建](https://docs.godotengine.org/en/4.5/tutorials/shaders/advanced_postprocessing.html)与[屏幕取样限制](https://docs.godotengine.org/en/4.5/tutorials/shaders/screen-reading_shaders.html)。按 Forward+ 投影还原命中点，区分竖向深度与沿视线穿水距离。屏幕颜色拷贝遗漏透明对象，还可能带入前方的不透明物。先验天际线、逆光石桩和近岸接缝，不把这一帧的图像读数用作物质边界。
2. **倒影。** [Godot 环境说明](https://docs.godotengine.org/en/4.5/tutorials/3d/environment_and_post_processing.html)指出屏幕空间效果缺少屏外信息。[Epic 的平面反射对照](https://dev.epicgames.com/documentation/en-us/unreal-engine/planar-reflections-in-unreal-engine)说明额外视图会增加场景绘制。旧海把天空回退设为低成本基线，只在主湖比较一个降分辨率、排除自反与递归的公共反射视图。查建筑移出主画面、掠射遮挡和低频刷新。Epic 的功能和计时不能当成 Godot 已有实现。
3. **局部光照。** [Godot 4.5 反射探针](https://docs.godotengine.org/en/4.5/tutorials/3d/reflection_probes.html)可限定捕获物，盒投影可改善局部视差。[更新模式](https://docs.godotengine.org/en/4.5/classes/class_reflectionprobe.html)有按需一次与持续两类。靠近池壁时先比天空和只含稳定几何的局部环境，确认反射中没有被拿走或移动的旧件。低频刷新也要记录初次与更新时的开销。局部探针不能精确复现横跨湖面的长倒影。
4. **活动区。** 明确切除背景水面，实水由主线表现读取库存、界面与运动。外观可衔接，不能靠反射、湿线或可见水面提供一份新来料。[06 交接图](06-handoff.md)单独处理实水。

## 6　天光、物质与移动成本的交点

[《对马岛之魂》光照讲义](https://www.advances.realtimerendering.com/s2021/jpatry_advances2021/index.html)将天空、大气与场景光照放在同一模型下讨论。[Guerrilla 的 Nubis 研发回顾](https://www.guerrilla-games.com/read/nubis-authoring-real-time-volumetric-cloudscapes-with-the-decima-engine)展示从原型走向可创作的云景。旧海先在固定天气下统一天色、天空反射、太阳与雾的方向关系。整场换光后再判断是否需要真实体积云。

- [Sky shader](https://docs.godotengine.org/en/4.5/tutorials/shaders/shader_reference/sky_shader.html)同时涉及天空和环境辐射图，直接读时间会触发逐帧更新。先做可静置的整场条件。薄雾与[体积雾时间重投影](https://docs.godotengine.org/en/4.5/tutorials/3d/volumetric_fog.html)对比时尤其检查快速火光的拖影。
- [LightmapGI](https://docs.godotengine.org/en/4.5/tutorials/3d/global_illumination/using_lightmap_gi.html)烘焙需 UV2，动态件不得留静态暗影。移交原物的断面标记也占 UV2，按对象用途决定通道归属。独立日照条件要核对间接光和阴影是否仍相容。
- [Godot 碰撞形状](https://docs.godotengine.org/en/4.5/tutorials/physics/collision_shapes_3d.html)区分静态凹面和运动物体的凸体组合。再核对项目自己的[物质边界](../../../../../../game/world_law/capabilities/solid_sections.gd#L188)，后者适用范围更窄。没有任何外部渲染案例能替旧海证明接管、撤力和再次取用。

## 7　分块、加载和实物离场是三项决定

[独立场景](../../../../../../game/art_lab/old_sea/OldSeaWorld.tscn#L7)目前引用 Ground、Shore、Roads、Arcade、Landmarks 和 Levels。六个压缩结果在本次清点时共 10,569,411 字节，约 10.08 MiB，其中 Ground 约占 81%。这是磁盘文件量。13 × 13 是生成地形的分块，运行时仍按这六个场景组织。[入树时](../../../../../../game/art_lab/old_sea/old_sea.gd#L19)逐件挂材质、造静态碰撞。不能从磁盘占比推算启动耗时、显存，更不能把它称为已完成的按需加载。

| 先判断瓶颈 | 最轻办法与更重候选 | 必须保住什么 |
|---|---|---|
| 首次读场景慢，还是创建碰撞慢 | 分开记录读资源、实例化、入树、造碰撞和第一次绘制。固定结构先比较已有预制碰撞与启动生成。若读资源确实挡住流程，才试 [ResourceLoader 后台加载](https://docs.godotengine.org/en/4.5/tutorials/io/background_loading.html)。提早取未完成结果仍会阻塞，[活动场景树操作受线程安全限制](https://docs.godotengine.org/en/4.5/tutorials/performance/thread_safe_apis.html) | 当前道路、脚下和正在接触的边界不能迟到。后台读资源不代表碰撞已可用，应分别核对入树和碰撞生效的时间 |
| 首次看见某种材质或投影时停顿 | 对照第二次同路线运动。查看[管线预编译与监测](https://docs.godotengine.org/en/4.5/tutorials/performance/pipeline_compilations.html)，确认是否与新管线首次使用同步，再决定是否提前准备 | 首次和稳态分开记录，不能先暖机再隐去首次慢帧。闭塞的拱下与开阔水面分别观察 |
| 远景绘制过多，还是驻留过大 | 充分用裁剪、可见范围、网格简化与分块实例后仍有证据，才评资源分批驻留。可先释放可重建的纯显示层。远形来自同一布局 | 已移开的石件不能从远形再出现。局部对象仍在运动、受力或托水时，视距不能让其消失或冻结。没有通用离场协议就不卸载这些有效实体 |
| 世界精度 | [Godot 大世界坐标](https://docs.godotengine.org/en/4.5/tutorials/physics/large_world_coordinates.html)给出步行场景尺度与精度的取舍。W0 网格覆盖约 1,560 × 1,500 m。先保留现状，分别查远点细接缝、局部坐标变换和原生材料精度 | 湖面参照超出可走区域，不足以单独要求双精度引擎、浮动原点或全量转换。若同一小件换位置就改变接触，先保留复现 |

**研究结论**　先保留原工具和可替换单件。需要新增依赖的地方给出触发条件，后续验证优先比较已有的低成本方案。外部实现的速度、内容和许可均不自动随方法转移。
