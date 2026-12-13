# 仓库资产清点与取舍

> 这是前一轮快照。新增的工坊、耦合关系与取舍请从[连续液体盘点](continuity_audit.md)进入。本页用于追溯原场景的依赖与回退。

2026-12-12 工作区快照，清理前基线 `d82cbb1de583c8062f06ec214f2d192033545034`。[逐文件 CSV](asset_inventory.csv) · [清理记录与恢复点](cleanup_record.md) · [施工顺序](execution_roadmap.md)

**最值得继续投入的是水流的局部状态与物质交接。** 现有工程能分别表示水还在流、外层结壳、内部凝固以及实体脱离。这给美术留下了真实的变化空间。最容易被高估的是「有水流、有冰块、有桥板，就有可承重冰桥」。三者之间还缺经过验证的接续。

## 先分清三种盘点

| 要回答的问题 | 证据 | 本轮处理 |
|---|---|---|
| 文件在哪，移动后会影响谁 | [文件快照](asset_inventory.csv)、导入设置、原始目录、资源依赖和动态构造的路径 | 逐文件查找，跟踪两个场景入口，完整归档旧观星台的模型与纹理 |
| 能实现什么变化 | [能力目录](registry_v2.csv)、[覆盖矩阵](corpus_coverage_matrix.md)、读取与写入状态的真实代码 | 登记现成读数、接续缺口、下次需要单独验证的动作 |
| 画面是否值得留下 | 工坊白模、同机位并排图、逐件连续变化、真实世界复核和用户签字 | 读已有退回记录。本轮没有新增审美结论，也未把任何能力改成已通过 |

## 一　范围与数量

清理前 Git 基线共 1,125 个文件。`game` 774 个、`archive` 155 个、`docs` 134 个、`tools` 55 个、`tests` 4 个、根目录 3 个。已保护的本地试验、诗性语言讨论稿和忽略目录单列，不计入此基线。早期资料 `archive/pre-v0.3` 的 97 个文件原样封存。

清理后游戏树在相同口径下有 **748 个文件**。其中 465 个主文件、128 个 `.import`、148 个 `.uid`、6 份 Markdown 和 1 个 `.gdignore`。主文件含 **43 个 GLB、70 张 PNG、21 个 WAV、32 个场景、33 个资源预设、32 个着色器、11 个着色器包含文件**，以及脚本、数据、参考 JPG 和工程文件。部分 PNG 和 JPG 位于忽略导入的概念图目录。

CSV 另列制作工具 28 个、制作源件 3 个、制作参考 54 个、历史证据 67 个、移存的旧场景主文件 9 个，共 **626 行数据**。生产资料范围为 `tools/asset_pipeline`、`tools/art_assets`、`archive/vfx_source`、`docs/art_assets/evidence`、`docs/art_research` 和 `docs/v0.3/evidence`。保留的规范文档、旧版本史料和编译器源码通过各自目录管理，不重复列入美术清单。

### 两个入口能找到什么

数字按主文件计。包含下文说明的条件依赖。单个文件只落在一格，源文件大小不含边车，不能据此推算显存。工坊指 [IceAtomStudio](../../../game/art_lab/atomic_studio/IceAtomStudio.tscn)，中庭指 [CourtyardSlice](../../../game/art_lab/courtyard_slice/CourtyardSlice.tscn)。

| 范围 | 主文件 | 两处 | 仅中庭 | 仅工坊 | 未连到两处 | MiB |
|---|---:|---:|---:|---:|---:|---:|
| A 载体 | 72 | 34 | 6 | 23 | 9 | 22.3 |
| B 介质 | 96 | 40 | 30 | 0 | 26 | 57.2 |
| C 变化 | 32 | 11 | 20 | 1 | 0 | 1.5 |
| D 事件 | 14 | 13 | 1 | 0 | 0 | 0.3 |
| E 导演 | 15 | 1 | 8 | 0 | 6 | 0.4 |
| 建筑 | 23 | 6 | 15 | 1 | 1 | 31.0 |
| 舞台与读数 | 8 | 0 | 8 | 0 | 0 | 0.1 |
| 场景装配与检视 | 18 | 0 | 15 | 2 | 1 | 12.1 |
| 角色、原图与音频 | 37 | 0 | 24 | 0 | 13 | 25.4 |
| DSL 与游戏数据 | 97 | 0 | 31 | 0 | 66 | 0.5 |
| 世界、角色运行时、几何、工程设置与图标 | 53 | 0 | 45 | 0 | 8 | 0.7 |
| **合计** | **465** | **105** | **203** | **27** | **130** | **151.6** |

「未连到两处」内有 66 份保留数据、12 份原图、8 项底座或工程入口、2 份隔离目录资料。剩余 **42 项待复核**，可直接筛选 `disposition = 复核入口`。其中 B 介质占 26 项。应从已有材质的复用需求查起。比如流体单件直接加载 `water_ice_stream_phase_v2.gdshader`，不经过同目录的 `water_stream_phase.tres`，两者的处置自然不同。

### 待复核的 42 个文件要怎样处理

| 数量 | 凭什么保留 | 再次打开的时机 |
|---|---|---|
| 5 | F16 规格、H01 清单、冰件清单、离线流体烘焙记录和动作间隙合同 | 与生成脚本、原件或动作制作一同追溯，不要求在游戏中加载 |
| 5 | 光学 `behavior.json` 和光学、水、岩、热的 `profile.json` | 查材质迁移史。不能代替现行世界法则登记或批准新介质 |
| 4 | H01 旧场景、宿主脚本、受力着色器及拖石声 | 与当前单独加载的五块石作区分。做刚体接力时再验证需要哪些反馈 |
| 9 | 水、冰、岩、热的局部音频 | 有明确的世界事件后，相同混音条件下逐件听审，避免重复配音 |
| 6 | 旧 `stems.gd`、D01、D04、房间底噪场景、脚本与音频 | 切片声光复核时再决定。与现用音频池存在素材交集 |
| 13 | 两件冰水候选、岩石断面三图、热材质及接触四件、水面两图、建筑 ORM、一件去色后处理 | 先验证与现用材质共用哪些通道，确认替代关系以后再决定是否移存 |

## 二　按用途决定下一步

| 类别 | 具体原件 | 留下什么，以及怎样判断 |
|---|---|---|
| 第一批复核 | [在途输运](../../../game/world_law/capabilities/advected_gather_stream.gd)、[体积水流](../../../game/art_kit/A_carriers/water_volumetric_stream_v2.gd)、[水冰材质](../../../game/art_kit/B_media/ice/water_ice_stream_phase_v2.gdshader) | 复用已有局部状态与路径。先查侧面轮廓和真断口，再决定重画哪些笔触。完整步骤见[研究稿](side_view_water_ice_study.md) |
| 用于对照 | [渠道水冰场](../../../game/art_kit/A_carriers/ice/canal_phase_field_atom.gd)、[地面覆层](../../../game/art_kit/A_carriers/ice/terrain_phase_overlay_atom.gd)、[冰母件库](../../../game/art_kit/C_dynamics/ice_kit_mesh_library_v2.gd) | 对照平面结冰、落地附着与实体融蚀。五个雕塑母件只承担合适的实体形态，不按时间拼成桥 |
| 第二个样本 | [中庭实物](../../../game/art_lab/courtyard_slice/courtyard_slice_stage.gd)、[托管读数](../../../game/world_law/dag_process_runner.gd)、[载体池](../../../game/art_kit/A_carriers/form_carrier_pool.gd) | 石头保持现有刚体。`publish_body_custody` 的位置、速度、质量数组缺逐体地址与世代配对。`bodies()`、`filament()` 仍为空，容量表也没有对应槽。先验证实物身份和撤力交还，避免另造替身 |
| 保留制作基准 | 12 个建筑 GLB、4 个角色与手持物 GLB、两套动作库、照明、音轨、旧中庭烘焙 | 保留尺寸、材质来源和斜俯视对照。侧面背光、前后遮挡、脚底接触和镜头外区域要重审。中庭光照贴图无须迁到新场景 |
| 暂缓扩产 | 热流图集、压力、岩石、完整导演反馈、全套角色动作和新法坛 | 先验证水冰和另一种物质。不同本构仍独立，不能把水的载体换皮复用到风或火 |
| 原位隔离 | [R01–R04](rejected_assets_tech_specs.md) 涉及 F08、粉碎流、场景局部水雾、F03 与 F04 | 载体池仍预载若干旧件。隔离指暂停作为合格范本，不保证运行时完全不可达。R03 只涉及场景局部，R04 共用纹理不连带判废 |
| 归档与保护 | [旧观星台](../../../archive/vfx_source/observatory_legacy/README.md)、[旧图板](../evidence/gs1_ice_v2/README.md)、[旧盘点](inventory_audit.md) | 按原用途追溯。上一轮的评议不自动沿用到横版 |

## 三　如何复核清单

1. 以 `git ls-files -z` 取得受控树，对照磁盘存在性和本次移存路径。记录主文件仓库相对路径、字节数和 SHA-256。将 `.uid`、`.import` 折到 `sidecar`。边车有独立用途，迁移时逐一随行。CSV 是本次快照，后续批次按同口径更新。
2. 读取 Godot 的 `ResourceLoader.get_dependencies`、场景和资源引用、GDScript 加载路径与类名、着色器包含、GLB 外部图像和导入脚本。忽略缓存、自引用和目录前缀。`direct_sources` 为直接来源，以 `game/` 为起点，竖线分隔。
3. 复核字符串构造的 DAG 别名与目录、角色与动作、H01 型号、曲线和观星台音频。`conditional_sources` 列出按名称可选的候选来源。有目录查找能力不代表全部绑定热键。
4. 分别从中庭、工坊遍历。`路径` 表示能沿资源或代码引用到达，含预载、可能走不到的分支与导入期关系。`条件` 表示必须经过至少一条条件边。`-` 表示在此范围内未查到路径，或根本在游戏树外。在 `/tmp` 从受控游戏文件另作临时副本，不带原工程缓存。完成导入后，两处入口各无头运行三帧。没有执行所有分支或检验画面。
5. 按用途人工复核。`水冰复核` 仅为下一轮可查找的范围，含候选事件与辅助件。`Rxx 涉及目录` 便于定位，定性只以退回台账具体对象为准。删除须另核退役依据、完整归档、生产脚本及活跃依赖。

## 四　仅在本机找到的制作输入

**可运行游戏不等于可从头生产。** 另有 9 个值得单列的本地输入，未计入 CSV。两张 v1 石材母图用于[建筑生产](../../../tools/asset_pipeline/build_architecture_kit.py)，v2 地砖图是额外留存版本。四件模型原坯由[角色生产脚本](../../../tools/asset_pipeline/rig_and_bake_characters.py)读取。两份动作源件的摘要与[动作来源记录](../../../game/assets/animations/LICENSES.md)一致。

这些文件都在 Git 忽略目录，不能把 `.local` 整体当作缓存清掉。此处仅记录原位指纹，未搬迁、上传或另做备份。摘要用于核对来源，无法代替原件。

<details>
<summary>展开本机制作输入的相对路径与指纹</summary>

| 本机路径 | 字节 | SHA-256 |
|---|---:|---|
| `.local/arch_build/masters/flagstone_master_v1.jpg` | 594,241 | `b01295147f320cbf1ae1a6c58bfb3d44be392fbf72f2a5ebe60680cd2f9fee2a` |
| `.local/arch_build/masters/flagstone_master_v2.jpg` | 570,521 | `334292a829ca81fc19ae62a47f56214abefaa4a7718e127cfa88f8692414ca3f` |
| `.local/arch_build/masters/trim_master_v1.jpg` | 663,446 | `d32cac5752f6610a1f50cd0dc750a98a67bb7ffc49d199a6794ba5f1dc50bce8` |
| `.local/char3d/raw_meshes/mage_body_raw.glb` | 5,731,580 | `a8e0e3ffec7dec9dc42113944a0ce9056f2524cdb2f4bc0f2144efea8ea239af` |
| `.local/char3d/raw_meshes/mage_staff_raw.glb` | 664,432 | `bb4bbeba3e9984a6c177fc7cf9e92522a74e6039a9d4231014abffff2a572691` |
| `.local/char3d/raw_meshes/stone_greatsword_raw.glb` | 1,091,824 | `a3e8d05c5e32bdd6032d62203cd7b595076ef1087fcf0be7dc1c6dba7b467f40` |
| `.local/char3d/raw_meshes/stone_knight_body_raw.glb` | 8,219,876 | `73e706e63b476deebb282061ce9c95a04f3cb52bfc438d0058d58a8726994289` |
| `.local/motion_lib/ual1/glTF/AnimationLibrary_Godot_Standard.gltf` | 2,459,987 | `0ff075c7ad6855c5c2c37a171592ee8f0d6ab2f58259e2be77a9b63dd8027765` |
| `.local/motion_lib/ual1/glTF/AnimationLibrary_Godot_Standard.bin` | 1,587,224 | `6e65377d81558333c4093dbb144a48fd19019343d82b1a3a7992a98ec0e0543c` |

</details>

## 五　下次从哪里接手

看[生产工具去向](cleanup_record.md)再重烘。打开[检视台](../../../game/README.md)看单件，按[路线图](execution_roadmap.md)留下来源、现场输入、机位、同机位对照、实际异常和用户判断。审美签字和世界集成分别记录，不能用文件个数替代其中任一项。
