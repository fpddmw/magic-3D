# 全身建模的开源选型与本机核对

2026-12-21　·　[工具方案](../../../../../v2/old_sea_workbench.md#body)　/　[旧 C2 清点](../../c2/inventory/README.md)　/　[人物规程](../../../../../v2/old_sea_character_production.md#body)

**建议先试 MPFB 同源人体，另用 Blender Studio 的写实人体和手足做独立对照。** 用 Blender 裁片和布料工具研究穿法，保留可手修的大褶。临时骨架先试 MPFB 随包的 Mixamo 命名方案，正式动画再考虑 Rigify。现有的两处风险都能在衣装精修前暴露。一是头部展台的平口不适合作为肩颈交界。二是拿着杖走时，手、袖子和后披会争用同一片空间。

**证据分级。** 下文的「实读」指读到具体文件和数据。「映射」指用本项目函数查名字。「查文档」只说明上游设计。三类都不能代替变形试作、在角色身上看动作或用户签收。本轮没有安装插件、引入人体网格、生成新骨架或改动工作台。下载的原包只在临时目录读取。保留来源、散列和少量测量数据。

## 人体　各自擅长什么

| 来源 | 实际核到哪里 | 适用与取舍 |
|---|---|---|
| [MPFB 2 固定版本](https://github.com/makehumancommunity/mpfb2/tree/232321450cb8f1090efb30dd70465c6749dc94d6) | 实读 hm08、女性宏形、区域目标目录、三组骨架与原始权重。与[仓库来源清单](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/library/README.md)中的 273 份 MPFB 输入逐项核对 | 先试。能沿用真实点序、双手和肩颈相邻面。头和身体还能回到同一版原始坐标。自动形变、弯肘曲面和握杖形变尚未验证 |
| [Blender Studio Human Base Meshes v1.4.1](https://www.blender.org/download/demo-files/) | 实读[官方包](https://www.blender.org/download/demo/asset-bundles/human-base-meshes/human-base-meshes-bundle-v1.4.1.zip/)内 `human_base_meshes_bundle.blend`。女性写实主体 10,582 点、10,590 面，带 UV 和多级细分。风格化主体 12,502 点、12,500 个四边形，另有独立写实手和足。见[实读表](studio.json) | 用写实版比较锁骨、腕踝与手指的布线。风格化版检验工具是否依赖固定点序。若 MPFB 在相同姿势下持续塌肩或指缝闭死，再比较独立全身适配成本。另一套拓扑没有现成的 33b 颈部对应 |
| [CharMorph](https://github.com/Upliner/CharMorph) | 查文档，参数塑形、衣饰贴合和遮罩有参考意义。[许可文件](https://github.com/Upliner/CharMorph/blob/master/license.txt)区分插件、具体角色和 MB-Lab 数据 | 保留贴合与遮罩分开的思路。先不接入第二套角色管理器。所选角色的网格、拓扑和再分发条件要单独核对 |
| [MB-Lab 原仓库](https://github.com/animate1978/MB-Lab) | 2024-07-21 归档。[维护者说明](https://github.com/animate1978/MB-Lab/discussions/410) | 历史参考。当前没有为它维护额外运行环境的收益 |

**区分代码和数据。** [MPFB 许可 B、C 节](https://github.com/makehumancommunity/mpfb2/blob/232321450cb8f1090efb30dd70465c6749dc94d6/LICENSE.md#c-the-license-for-the-bundled-assets)把插件代码列为 GPLv3，随包底网、目标、骨架等列为 CC0。核对原始 [base.obj](https://github.com/makehumancommunity/mpfb2/blob/232321450cb8f1090efb30dd70465c6749dc94d6/src/mpfb/data/3dobjs/base.obj) 文件头。保留贡献者和来源。社区另下的服装、动作及贴图逐件查。本次只读随包数据，未调用上游插件。

Blender 官方下载页的 1.4.1 包、包内 README 和所查人体集合的资产元数据都标 CC0。README 内写 1.4，另一个名为 License 的内嵌文本单独提及 Rain Rig 与 CC BY 4.0。记录两者，不把其他工程或[课程文件](https://studio.blender.org/training/realistic-human-research/use-of-base-meshes/)一并推定为 CC0。本机 Blender 4.5.3 关闭自动执行后报告 `mask_arms`、`mask_legs` 显示驱动无效。只读原始控制网，不评价遮罩效果。Skeleton 集合是解剖网格。该文件中实际 Armature 和 Action 均为零。

<a id="neck"></a>
## 头身交界　点号能找回，形状还需重接

[颈部测量表](hm08.json)　·　[33b 可编辑工程](../../../../../../../tools/asset_pipeline/old_sea_world/c1/r06/FemaleHeadR06.blend)　·　[原始裁切](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/sources.py#L40)

[![颈口 46 个点的同坐标正视和俯视](neck.svg)](neck.svg)

俯视能看出，颈口左右总宽只从 154.18 mm 变为约 155.53 mm，前后却从 95.43 mm 变为 120 mm。只按正面宽度去接，会漏掉前后轮廓的改变。图中的每个点可在测量表按原始点号找回。

1. 固定 `232321450cb8f1090efb30dd70465c6749dc94d6`。`base.obj` 的 19,158 点含定位辅助几何。只取 `body`，得到 13,380 点、13,378 个四边形。按原工作台转换为毫米，施加 `caucasian-female-young`。复用原始四角均高于 525 mm 的裁切，头部 4,364 点、4,340 面，剩余 9,038 面。工作台头库的零位、点号、四边形数组三者逐项相同。
2. 分别统计两个面集的无向边，取共有且各出现一次的边。按相邻关系走完一圈，得到 46 条边、46 个不同的点。用保留的源点号对应 33b 的 `Face`。二者面序一致，基形单轴最大偏差低于 0.00001 mm。关闭显示细分只读当前形键，沿用同一原点和轴，不另拟合。
3. 原来一圈高程约 −152.7 至 −136.2 mm。现在一圈在 −185 mm 附近。对应点三维位移最小 34.46、中位 39.00、最大 51.42 mm。这是**同一坐标下的造型差异**。没有把两个模型装起来测缝宽，也未决定女性身高。

**如何试接。** 在全身副本上先保留一份原始整身连通网。沿原点号带回上部已确认形体。保住眼位、耳根、颏底、下颌角和后枕。按侧面颈弧、喉下和斜方肌的走向回退展台平口，衔接到锁骨和胸廓。禁止整体缩放头来凑肩宽，禁止用头发展示时遮住断面。头不动时看锁骨上窝。点头、转头和抬手时用斜后方掠光再看一次。若点序不一致，停止直接写点，另立显式对应并保留原件。

## 衣装　从布片的约束到稳定的大褶

| 来源 | 可吸收的部分 | 取舍与最小复查 |
|---|---|---|
| [Blender Cloth 形状](https://docs.blender.org/manual/en/4.5/physics/cloth/settings/shape.html)与[碰撞](https://docs.blender.org/manual/en/4.5/physics/cloth/settings/collisions.html) | 查手册。疏网裁片、缝合弹簧、固定权重、人体碰撞与必要的自碰撞 | 优先。用同一片斜布先看肩扣单点，再加腰束，看张力方向如何变。线不齐先看缝边对应与比例。定下大褶后保留原片与落布副本，再修形、厚度和双金线。模拟只作离线找形 |
| [MPFB 衣装](https://static.makehumancommunity.org/mpfb/docs/assets/creating_clothes.html)与[附属物权重](https://static.makehumancommunity.org/mpfb/docs/rigging_mesh_assets.html) | 查文档。沿用 [MakeClothes 的分区对应](https://static.makehumancommunity.org/assets/creatingassets/makeclothes/clothes.html)思想，区分贴身段和离身段 | 袖里、靴筒可比较随体调整和手调。靠近的指缝、腋下和双腿分区，防止最近面选错。披布和袖口自由边不可整体吸到皮肤。需要跨人体反复贴合时再评估引入格式 |
| [Seamly2D](https://github.com/FashionFreedom/Seamly2D) | 查文档。GPLv3+ 参数化纸样工具，按尺寸生成纸样 | 两人衣装共用同一裁片且需要多次放码时再试。首轮在 Blender 内画片，用 100 mm 校准边检查交换尺度。外部二维步骤需保留缝线配对和经向 |
| [GarmentCode](https://github.com/maria-korosteleva/GarmentCode) | 查[项目代码许可](https://github.com/maria-korosteleva/GarmentCode/blob/main/LICENSE)与 PyGarment 的组件、裁片、边、缝合关系 | MIT 代码可供研究。先采用可读的裁片关系表。暂不接入整套生成和仿真环境，也不引入数据集。窄条金边和艺术化大褶仍由角色作者处理 |

**首个对比要能解释画面。** 同一长度的无装饰布片一端别在肩上，另一端先自然垂下，再压进腰带。保持身体、相机与灯不变。若腰带撤去后下摆仍被原位置拉住，查固定组和缓存。抬臂后布片贴到对侧手腕，先查对应组。若只有模拟结果成立，换帧或导出就丢失轮廓，暂缓织纹和金边。

## 绑定和动作　哪一步已经跑过

**本机只做名称兼容性与既有动作检查。** 读取 [MPFB 骨架说明](https://static.makehumancommunity.org/mpfb/docs/characters/rig.html)和固定版 `data/rigs/standard/` 原始 JSON。通过 Godot 4.5.1 无头调用[已有映射](../../../../../../../game/runtime/courtyard_actors/humanoid_rig_adapter.gd#L74)。三套外部输入只向空的 Skeleton3D 填名称，去掉导入不支持的冒号，未设置变换、层级或蒙皮。旧 C2 直接读取已导入的骨架。另查[项目正文](../../../../../../../game/runtime/courtyard_actors/humanoid_rig_adapter.gd#L173)要求的 22 项。见[逐骨记录](names.json)。

| 来源 | 原始骨名数 | 自动命中项目所需 22 项 | 观察和下一步 |
|---|---:|---:|---|
| MPFB `mixamo` | 52 | 22 | 另命中 30 个手指段。优先研究该命名和权重，补查 Root、骨轴、掌心与脚趾。只用 MPFB 随包定义，无需在线服务 |
| MPFB `game_engine` | 53 | 0 | 命中 Root，其他名称如 `calf_l` 缺项目别名。必要时在离线副本给一份明确映射 |
| MPFB `default` | 163 | 0 | 适合保留解剖细节作参考。映射成本较高。未改名情况下的数值不评价骨架质量 |
| 旧 C2 | 72 | 19 | 缺 UpperChest、LeftToes、RightToes。独立检视器依然能运行。它满足引擎必需项，未满足本项目更完整的要求 |

- **权重。** [三份权重表](hm08.json)均覆盖现有 13,380 个皮肤点。对于 `mixamo`，9 个点有 5 个正权重。若导出采用四影响，比较减权前后最差点所在部位的屈伸和旋转，不能仅凭网格完整推断不会塌陷。身形与关节须同步校准。权重初值不能替代肩、腕、胯和指根的手修。
- **控制与交付。** [Rigify](https://docs.blender.org/manual/en/4.5/addons/rigging/rigify/basics.html) 在本机 Blender 4.5.3 的安装树中可见，未生成控制器。正式动作需要手脚反向运动学时再试。控制器与元骨架留在源文件。只向[glTF](https://docs.blender.org/manual/en/4.5/addons/import_export/scene_gltf2.html)输出经核对的变形链、必要父级与挂点。按 [Godot 重定向](https://docs.godotengine.org/en/4.5/tutorials/assets_pipeline/retargeting_3d_skeletons.html)核对静止变换、根轨与缩放。对同一只手同时比握点、杖尾、拇指和肘尖。仅改名仍可能出现转腕反向。
- **旧项目接点。** [导入标记](../../../../../../../game/assets/models/characters/character_import.gd#L10)有恢复关节下标记节点的处理，但不会自动保证新目录也挂了此导入脚本。[右手接口](../../../../../../../game/runtime/courtyard_actors/humanoid_rig_adapter.gd#L368)优先找 `StaffSocket`。只有旧检视器使用 `StaffGrip`。每次只用一条[附着路径](https://docs.godotengine.org/en/4.5/classes/class_boneattachment3d.html)，避免重复减握高。[旧衣摆驱动](../../../../../../../game/runtime/courtyard_actors/humanoid_rig_adapter.gd#L252)期待四条指定链，不能用 `Skirt_*` 同名猜配。先独立检查，再决定 C3 辅助骨。
- **动作来源。** 本机已有 [Quaternius Universal Animation Library](https://quaternius.com/packs/universalanimationlibrary.html) 的免费标准版。复核[既有管线固定的三项散列](../../../../../../../tools/asset_pipeline/retarget_character_motions.py#L749)，实际读到 [46 段](motion-input.json)，含 `Idle_Loop`、`Walk_Loop`、`Walk_Formal_Loop` 和 `Jog_Fwd_Loop`。只作为不同输入，不把库中动作等同于角色演出。该缓存仅在制作机。若将来重定向，复制到独立试件验证，避免旧批处理写入原角色和共享动作库。

**暂不采用的做法。** 不下载成品法师来贴当前的脸。不让全身工具依赖一个具体头型，不把外部插件装进游戏。后续如果需要携带上游文件，按具体版本复核许可、依赖、修改说明及分发范围，先保留最小输入与来源清单。
