# Ⅴ　固体的形成、演出与跨材料交接

2026-12-16 UTC · [总路线](solid_optics.md) · [形成历史](formation_history.md) · [空间、供给与材料响应](matter_foundation.md) · [Ⅳ 结构与托管](structure_and_custody.md) · [构筑边界](../../v0.5/flow_contract.md)

**交付状态**　Ⅴ-A 至 Ⅴ-F 已落在同一份 Godot 单活动域。新增第 31–39 组是可打断、改参和撤项的检视输入。没有增加成品法术、诗句到形态的映射或演出时间轴。审美评议与整关预算分别保留。

[实机图录、影片、测量与限制](../evidence/material_response/README.md) · [全部交付文件及 SHA-256](material_response_delivery.csv) · [操作](../../../game/README.md#固液相界检视台) · [外部构筑复拼](../../v0.5/flow_contract.md) · [返工记录 R30–R35](rejected_assets_tech_specs.md)

## 艺术目标

让人看清一股力量从哪里先起，怎样争得空间，在哪里受阻，停下以后还在发生什么。主形有方向和分量，中形有错层、附生、遮挡和空隙，小尺度保留通透的静面和局部冷白。晶面可以平直，成片的晶体要有不同命运。沉积物的粗糙程度随真实来料、接触和湿润变化。冰壳继承原来的水形。需要能立住的踏面仍可平整。以当前画面的形、节奏与世界反馈验收，不把任何概念图、轮廓、峰数或施法帧表放进生成器。

在原有 F10 相界和 v0.5 准入图上推进。构筑决定空间、供量、作用和来历。材料承担成核、接纳、竞争、传热和力学。艺术只读世界回执，人物、法术名、检视组号、相机均不参与求解。不同物质共用形成与交接机制，材料可以有不同本构和光学。保留旧检视输入作反例。

## 技术路线与交付单

### Ⅴ-A　大形与中形

- [x] 原生几何沿用同一份料的薄层、有限晶面和真实接触。用局部可达面积、方向、周围材料与剩余空间组织厚根、宽面、薄楔、截顶和次级生长。接上后保留旧面的来历。凸块之间的凹处、断口和通路必须有空间意义。
- [x] 普通沉积、强定向和原位冻结分开对照。检查背面、侧面、俯角和异形宿主。闭合、自由表面、受力与光程使用同一副边界。

[入口分配与接纳](../../../game/world_law/capabilities/quadrature/accretion.hpp)按有限口径积分，先确定旧的承接面、空隙和可用量。邻近区域按湿润、坡度和局部凹凸分摊普通层。新增一层时才按表面坐标和重力定下局部生长轴，内面保持固定。原地冷却沿用液体形态。只有方向偏好和材料各向异性都允许的那一份，才参与[晶面求交](../../../game/world_law/capabilities/quadrature/deposition.hpp)。足部、侧面、斜终面和裂理面各自有推进速度，旧截面作为边界留下。邻面接触会限制后续接纳。侧方或被阻挡的前沿要找到有接触截面的可用位置才能续长。

[原位冻融](../evidence/material_response/phase.jpg) · [换宿主](../evidence/material_response/contact.jpg) · [撤定向](../evidence/material_response/control.jpg) · [白模改前和改后](../evidence/material_response/compare.jpg)

### Ⅴ-B　生长动力与节奏

- [x] 以局部可用料和成核条件形成先后。竞争、遮挡、邻接和受阻改变后续分配。允许集中突破和较迟出现的次生面，保持单步上限和相变守恒。
- [x] 恒定入口、转向、停供、再次接手。普通生长不能强制收尖，断供后不补欠料，暂停和不同播放速度不改变世界时间。白模静帧、原速运动先于光效。

[Ledge](../../../game/world_law/capabilities/quadrature/deposition.hpp)把可接纳体积对应的推进距离变成各面单调的支持距离。材料坐标决定面内扩展与轴向推进的相对速度。每处有自己的宽度、相位和横向竞争。失去供应就没有推进量。入口转动时，送料与选面共享同一接纳角。仍有交叠的旧面可以延续，越过可达范围才重新成核。停供后在途液体和余速仍会演化。`phase_desks.json` 只录阀门、空间参照、供给和作用开度等外部输入，原生层没有组号、相机、招式、目标峰值或指定生长秒数。

[恒流](../evidence/material_response/growth.jpg) · [停供和续长](../evidence/material_response/relay.jpg) · [转向和背面](../evidence/material_response/turn.jpg) · [外部图只改分布](../evidence/material_response/recipe.jpg) · [窄口与宽口](../evidence/material_response/width.jpg)

### Ⅴ-C　新面、应力与瞬态反馈

- [x] 复用相界的随体记录，区分旧面、新生面、薄霜、湿边和暴露的破面。真实接触和破坏才驱动冰粉、碎屑和声音，方向与尺度来自发生处。独立展示原子，能分别关闭。已被物理表示的块不重复生成。
- [x] 断供、干放、安静时不循环闪烁。核对一处点接触、柱体受冲击和承重开裂。声音不驱动物理。检查停发留尾、暂停、重放与回收。

[观测](../../../game/world_law/capabilities/quadrature/surface_observation.hpp)在原查询 3 追加逐点前沿和比焓、相邻步间的新增量、断面及占据范围。[精细域适配](../../../game/world_law/capabilities/parcel_quadrature.gd)按物质版本缓存结果。[回执总线](../../../game/art_kit/stage/spell_readout_bus.gd)校验后分发，位置、质量、能量与接触只有世界可写。同版重复读取不重放。跳步不倒推特效。局部同时凝结和回融时，正差按固相净增量封顶，存在少报。

[冰表](../../../game/art_kit/B_media/matter/solid_skin.gdshaderinc)沿新面推进、旧剖面、湿润和断口读光。[事件采样](../../../game/art_kit/D_events/D06_ice_flakes/surface_contacts.gd)先保留切口，再分层抽取最多 192 个增长点，读取真实冲量。分别驱动独立[碎冰屑](../../../game/art_kit/D_events/D06_ice_flakes/IceChips.tscn)、[霜粉](../../../game/art_kit/D_events/D06_ice_flakes/IcePowder.tscn)和[冰响](../../../game/art_kit/D_events/D06_ice_flakes/IceResonance.tscn)。微粒按世界步和重力走有限轨迹，不带可借质量。声音采用三段原创生长声、撞击与断裂声，独立六声部 3D 播放。切换物质代次先释放上一批的轨迹与声音。

[开关瞬态](../evidence/material_response/events.jpg) · [逐件看](../evidence/material_response/atoms.jpg) · [横向撞击](../evidence/material_response/impact.jpg) · [断面接续](../evidence/material_response/join.jpg)

### Ⅴ-D　雪与环境响应

本节记录预置雪源的历史工坊交付。空地初雪、有限水源成雪与迎风挂霜的接续见[本轮三批清单](#snow-frost)。

- [x] 有来源的雪、受扰松雪、表面挂霜或薄湿层分别标明物质量和视觉边界。雪能显出局部空间作用，区域以外仍按环境运动。表面响应随覆盖、风、冷热和可用材料而变，无水无供给的干处不补质量。
- [x] 区分可继续操控的存量、真实脱落体和只作反馈的微粒。对比有无作用、撤力与回融。允许相同环境输入在不同材料和几何上重放。

[天气输入](../../../game/art_lab/atomic_studio/hydric/weather_inputs.gd)提供已有积雪、上游、局部风和热源。[松雪输运](../../../game/world_law/capabilities/loose_snow.gd)复用 `SnowField` 与分散份额，接入基础风、局部卷吸、重力、迎风阻力和有限面扫掠。雪粒的实际份额可以落回支持面、再被卷起、移出或融化。[空中雪粒](../../../game/art_kit/D_events/D06_ice_flakes/LooseSnow.tscn)只采样这些份额，[地表](../../../game/art_kit/A_carriers/ice/terrain_phase_overlay_atom.gd)读取落雪厚度与湿膜。晶尖少量表霜属于光学细节。雪上的热源、供冰口和天气存量三者分账。

[同机位](../evidence/material_response/winter.jpg) · [分别撤风和热](../evidence/material_response/snow.jpg) · [同一片雪放到两种冷固体上](../evidence/material_response/deposit.jpg)

### Ⅴ-E　尺度与代价

- [x] 对比小型悬水、存水、浪形和厚实结构，增加斜俯实机检视。孤立小块不拖低主体分辨率。优先复用静置缓存和碰撞表示，压低密集破裂时的开销。显示降级不得改变体积、孔洞、质量和伤害。
- [x] 与Ⅳ同条件分开测独立视口、物质步、显存和长帧。8 L、现有存水与大供给均按授权量。玩法参数可调，整关 1080p 60 FPS、单项成本及跨域验证分别记录。

[相界显示](../../../game/art_kit/A_carriers/matter/interphase.gd)复用未变的体积和切面。沿占据跨度足够大的轴寻找真实空隙，优先给质量大的区域 128 × 112 × 112 的主窗口，另有最多两个 52³ 窗口（原 64³，水流 L 批复测后缩小）。精确晶面按完整顶点包围范围分组。薄层先插值有向中面，再求双侧外缘，减少斜面断纹。按屏幕足迹过滤光学细节。[地面遮挡](../../../game/art_kit/B_media/matter/local_occlusion.gdshaderinc)与积雪共享查询。窗口是显示缓存，连通、荷载、位姿和相变仍读原生状态。

[空间索引](../../../game/world_law/capabilities/quadrature/cells.hpp)按接触、接合和湿润分开筛邻居。[载荷计算](../../../game/world_law/capabilities/quadrature/section_forces.hpp)提前汇总局部力矩。[刚体交接](../../../game/world_law/capabilities/quadrature/rigid_sections.hpp)保留已用的时间份额，避免交回当步再积一次完整位移。[尺度与接触](../evidence/material_response/scale.jpg) · [独立视口数据与长帧](../evidence/material_response/README.md)

### Ⅴ-F　跨材料

- [x] 熔融金属通过同一入口、输运、换热、形态继承、连接、托管和回融路径。独立的金属光学给出热芯、折反光、冷壳与失温，检查没有冰霜与冰声泄漏。
- [x] 同入口换材料、撤热、退料时保留自然差异。记录资源来源、冷却和回融后的质量。核对既有活动域和构筑没有被新通路取代。

[窄口](../../../game/data/magic_v0_5/flow/admitted/narrow_flow.json)是现有创生、抵消重力、取热和给热条款的重组。新增的截面选择见 [release_metal](../../../game/data/magic_v0_5/flow/clauses/release_metal.json)。受载、解体和转交按相同的连通体判断。[导体边界](../../../game/art_kit/B_media/matter/metal_boundary.gdshaderinc)读取实际比焓、相态及表面朝向，分别处理热辐射、环境反射和冷壳。没有让金属借用冰的透射层。热芯明度和色调属于风格化光学，没有热辐射反向加热邻物的能力。

[熔流与再浇](../evidence/material_response/metal.jpg) · [换材料](../evidence/material_response/swap.jpg) · [分块托管与回融](../evidence/material_response/return.jpg)

## 交接

- [x] Atomic Studio 每件先看纯白模和关掉附属反馈的运动，再看相同世界步、相同观察角的白模与参考光。附换参照或撤项对照、运行说明、文件清单、实测局限和待办。
- [ ] 用户审美评议。过关只由用户确认。
- [ ] 整关 1080p 预算、多次施法并存的成本、跨活动域相交和玩家实测。这些结论无法从独立检视台得出。

### 文件和接口

- 入口为 [PhaseFrontStudio](../../../game/art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn)。[检视录入](../../../game/art_lab/atomic_studio/hydric/phase_desks.json)描述现场。[构筑](../../../game/data/magic_v0_5/flow/assemblies.json)给出合法输入。[世界层](../../../game/world_law/capabilities/quadrature/material_cells.cpp)只识别物质、空间、边界、接触和收支。运行中不请求模型。水系或金属的表现差别在回执下游。
- 查询 3 的每个原始采样为 64 B，结构诊断按需另附 32 B。新增逐采样 32 B 表面观测，逐固相 UID 的 24 B 前次比较记录，48 B 变化记录及成对的范围向量。末尾三个无符号计数分别是固相记录、变化记录和向量数。变化记录写位置、新增毫克、方向、推进速率、速度和断面编号。编号非零时新增量为零，速率位表示应力。比较记录和显示窗口不进入持久物质状态。原生查询 15 只负责线段对当前固体的扫掠查询。必须同步更新脚本和原生库，不能用旧二进制读取新回执。
- [四件 Blender 源件](../../../archive/vfx_source/river_prototypes/F10_surface_atoms.blend)按集合分开，切换可见集合即可逐件编辑。对象属性 `runtime_asset` 指向导出的 GLB。主体冰、金属和破面都由正在变化的物质边界生成。网格文件只提供碎屑、霜粉载片、雪粒和沉积支撑面。声音为原创单声道 WAV。安装后无需 Blender 或声音合成依赖。
- [退回证据](rejected_assets_tech_specs.md)中 R30–R35 保留了齐尖、雪盘、焦糖状高光、斜面断纹、转动串珠和重复硬起音的原始输入、原因与重制办法。交付清单以本轮开始时的工作区为基线，历史输入和同目录其他工作均保留。

### 尚未覆盖的边界

- 雪床当前需要静止平面，单个来源批次。停在倾斜冰面上的小份额仍在分散存量里。没有把它焊入承重截面，也没有把雪的融水自动接到正在操控的另一批次。风雪遇热金属的双向换热、堆雪承重和运动基底需单独接入。
- 金属已能凝铸、铺展、受载、回融和转交。结构沿用现有承载、破裂与刚体近似。塑性屈服、铸造收缩和氧化没有实机结论。气化仍按原记录暂缓。
- 质量和动量不依赖渲染细度，但孤立块超过窗口数量、薄层接近采样极限、碎裂过密时仍会看到细节损失或长帧。显式供给、功率、负载和造价保留为检视参数。没有用离线参考的吨位锁定玩法。

<a id="water-heat"></a>
## R1–R5 · 从积水到雪霜的复核

玩家能从底色读出哪里有薄水，看到热端附近的补水与逸汽，改风和冷端后利用落水、积雪或附着霜。按[主线](execution_roadmap.md#next-main)执行。[R136](rejected_assets_tech_specs.md#r136) 记录原片退回。

- [x] R1 [清水光程与湿膜](phase_continuity.md#water-light)已在 [479–486 的不同底色与存量](../evidence/water_heat/README.md#clear)及 [497 融雪、再冻](../evidence/water_heat/bed.jpg)交叉检视。
- [x] R2 [局部补水与找平](liquid_motion.md#levelling)已复核原 477、局部耗尽、贴棱回流和[隔开与相通](../evidence/water_heat/wall.jpg)。水少、热端强时仍可露底。
- [x] R3 [单侧热端、沸泡和撤热](phase_continuity.md#boiling)交付[不加热、弱热、强热、移动热端](../evidence/water_heat/heat.mp4)。热量经真实接触与材料运动传递，液面演出只读取已发生的汽化。
- [x] R4 [悬雾、雨雪分离与体积成像](air.md#fog-release)已核对[改风与主动取热](../evidence/water_heat/air.mp4)、[同一次分层](../evidence/water_heat/layers.mp4)及[冷面错开](../evidence/water_heat/offset.jpg)。
- [x] R5 保留 465–478 输入，交付[477 原速](../evidence/water_heat/cycle.mp4)、[498 完整余势](../evidence/water_heat/side.mp4)、[同机位新旧](../evidence/water_heat/compare.jpg)、[两轮四路](../evidence/water_heat/four.mp4)及[批次与成本](../evidence/water_heat/README.md#check)。工坊复核结束，待用户评议。

**构筑与使用边界**　[原构筑](../../../game/data/magic_v0_5/motion/assemblies.json#L216)仍组合液体供热、区域取热、推动和转动空气。四项都可以撤去。供热不会指定何处炸泡或生成降雪。支持面、受体热库、地表融冻沿用原工坊条件。主线没有新增法术、语义条款或战斗权限。更换原生库后再运行[检视台](../../../game/README.md#water-heat)。[退回与中间稿](rejected_assets_tech_specs.md#r136)保留。

<a id="snow-frost"></a>
## 雪与霜的局部循环

2026-12-22 · **S1–S3 原片退回。以下保留当时的交付记录。** [完整循环](../evidence/snow_frost/cycle.mp4) · [四路同机位](../evidence/snow_frost/four.mp4) · [画面、帧时和限制](../evidence/snow_frost/README.md)。 [排期与返回点](execution_roadmap.md#next-main) · [空气检视输入](../evidence/air/chapters.csv) · [已有雪床对照](../evidence/material_response/snow.jpg)。上文的 Ⅴ-D 是固体专题旧批次，主线 Ⅴ 是有限玩家试玩。

### 实际交接和本轮差异

以下勾选表示对应工坊实现与证据已经交付，审美、全帧上限和玩家可用性分别待评。设计清单的适用范围依以下实装记录。

- **S1 · [465–468](../evidence/snow_frost/bed.jpg)**　[空床与热库](../../../game/art_lab/atomic_studio/hydric/weather_inputs.gd#L54)先登记静止支撑和来源批次，零积雪不发料。[落地分摊](../../../game/world_law/capabilities/loose_snow.gd#L261)沿用雪床坐标和飞行足迹。[局部再冻](../../../game/world_law/capabilities/loose_snow.gd#L312)只对可湿面调用既有相变。读出兼容旧双通道，扩展网格传雪深、存留水膜、薄冰厚度，末通道保留。旧组仍支持独立融水。参见 [R135 首版返工](rejected_assets_tech_specs.md#r135)。
- **S2 · [469–472](../evidence/snow_frost/snow.jpg)**　从原冷凝出口记录分散水滴的形成和混合宽度。[后续取热](../../../game/world_law/capabilities/parcel_phase.gd#L432)只覆盖仍独立飞行的凝水。先给相交云团冷凝，余额在接收能力内按质量分摊给可冻结的凝水，再交原固液前沿。悬雪与落雪均继承原批次，控制资格仍需按现有选择子复核。沿用雪粒模型，调整片粒疏密与掠光，削弱粉尘。未制作新雪片网格。
- **S3 · [473–476](../evidence/snow_frost/face.jpg)**　[湿气接触](../../../game/world_law/capabilities/thermal_plume.gd#L250)按部分冷凝云团的覆盖半径、受体最近表面与迎面通量取出已有凝水。冷量充足的部分附着，余量进水膜。完全脱离云团的雨滴仍走普通落滴接触。实际覆盖采用静止箱形碰撞受体的局部斑块，不解析石材每条凹槽。[局部换热](../../../game/world_law/capabilities/phase_change.gd#L336)沿用原膜内相变和升华，返回原湿气持有者。新[附着读出](../../../game/art_kit/A_carriers/ice/rime_contact.gd)和[霜羽材质](../../../game/art_kit/B_media/ice/rime_contact.gdshader)复用两张冰霜贴图并附在原模型上，未改全局固体皮肤。纹样只占外观，干冷浅痕始终零质量。
- **477–478 · [只移开石棱](../evidence/snow_frost/offset.jpg)**　477 使用已准入的 `condense_volume`，现场按钮控制供热、取热与送风，转动施力参照后松手。地面融冻和局部退霜由有余额的工坊热库驱动。尚未接通战斗中直接指认独立雪床和霜面的权限。组合更换冷热位置时修复了[原生连通编号压缩](../../../game/world_law/capabilities/quadrature/boundary.hpp#L50)的旧上界问题，必须同步重编模块。
- **交付边界**　单域单批、静态平面、一处指定冷受体。新凝水分流需现场接入同批悬雪接收者，保留旧工坊独立路径。减少显示粒数不改变物质，未验收超出分散容量、多来源合流、任意曲面或移动物上的累积。首次长帧、暖机尖峰和远距薄层辨识记录在[实机页](../evidence/snow_frost/README.md#cost)。本轮到此，待评议后接主线 Ⅴ。

### 玩家能看见、改变和留下什么

在一块原本无雪的石地上，让一股湿气穿过石隙。取热较少，水滴在石面留下湿痕。把取热区挪到空中，来料足够冷的部分变成成团飘落的雪。把取热集中在石面，撞在那里的细滴沿迎风棱长出白霜，石后留下缺口。中途转风，旧霜留在原处，新的霜从别处长起，已经落下的松雪却会再被吹走。局部加热，在雪里开一条暗湿的路，再把这条路冻亮。第二次吹风，雪走、霜留、冰面露出来。

验收时让观察者在关掉文字和示踪后，先指出哪一片还能吹动、哪里刚融过、下一股湿气会落在哪里，再动手验证。接触、供给和热量改变结果。任何输入都不预选画面。首轮只做一个活动域、一个水批次、一块静止平雪床和一个有迎背面的静止冷受体。预置库存与现场成雪分开跑。

### 现成资产与最小增量

| 部位 | 直接沿用 | 本轮增量 |
|---|---|---|
| 物质和热 | [WorldLedger](../../../game/world_law/world_ledger.gd) 的来源与分账、[液体份额](../../../game/world_law/capabilities/liquid_parcels.gd)、[相变热账](../../../game/world_law/capabilities/phase_constitution.gd)、[表面相变](../../../game/world_law/capabilities/phase_change.gd) | 补凝水转分散固相、冷面捕获两个交接。原批次、当前位置、速度、选择资格和形成史跟着走。相变本身不补动量，接触造成的动量变化留在接触回执里 |
| 空气和雪床 | [湿气冷凝](../../../game/world_law/capabilities/thermal_plume.gd#L177)、[分散份额](../../../game/world_law/capabilities/dispersed_liquid.gd)、[LooseSnow](../../../game/world_law/capabilities/loose_snow.gd#L40) 的阻力、卷吸、遮挡与落回，[SnowField](../../../game/world_law/capabilities/snow_field.gd) 的雪量、孔隙和融化 | 空床接收、真正来料入账、局部融化后湿量同步。只用同一空气、同一接触判定和原有沉积分布 |
| 空中原子 | [湿雾](../../../game/art_kit/A_carriers/air/Suspension.tscn)、[水珠投影](../../../game/art_kit/A_carriers/droplets/drop_projection.gd)、[松雪](../../../game/art_kit/D_events/D06_ice_flakes/LooseSnow.tscn) 与 [snow_grain.glb](../../../game/art_kit/D_events/D06_ice_flakes/snow_grain.glb)、[细粉](../../../game/art_kit/A_carriers/air/Fines.tscn) | 调整雪粒聚散、大小、转动和掠光。主形靠雪团和疏密空隙，近处才读出片粒，细粉只在卷起边缘点到为止。关细粉仍能辨别雪和雨 |
| 地表 | [已有地表载体](../../../game/art_kit/A_carriers/ice/terrain_phase_overlay_atom.gd#L143) 与[四通道材质](../../../game/art_kit/B_media/ice/ice_terrain_phase_v2.gdshader#L163) | 修复实测雪深路径清掉薄冰与霜的问题。连续读出湿暗、冰亮、霜白和积雪厚边。上层雪遮住底色，吹开后露出真实底层。融边由雪深与湿量控制 |
| 附着霜 | [冰材质](../../../game/art_kit/B_media/ice/ice_stylized_solid_v2.gdshader)、[固体表皮](../../../game/art_kit/B_media/matter/solid_skin.gdshaderinc)、[雪霜颗粒](../../../game/art_kit/B_media/ice/textures/ice_snow_rime_grain_v2_5.png)和[散射细纹](../../../game/art_kit/B_media/ice/textures/ice_frost_scatter_cracks_v2_6.png) | **必做的新美术**是贴着受体生长、消退的霜羽纹样与材质响应。在已有材质入口共用局部覆盖、方向和粗糙度计算。大形沿真实沉积区域，中形有交叠枝片，细节只破亮边。固定在受体局部坐标，停供后不随风转贴图 |

默认零新增雪粒模型。现件在白模和正式机位都无法读出片状轮廓时才补一件独立 Blender 雪片，先按[退回台账](rejected_assets_tech_specs.md)留证。冰粉、碎冰和冰声仍各自只认原有接触回执。霜羽分叉、粒子闪点和画面中的粒数没有质量、碰撞和施法资格。不加天气管理器、第二套粒子物理、整场暴雪动画或新制作软件。

**分流只看材料经历和相遇顺序。** 首轮用“水汽在空中凝出的、尚未并回连续水体的分散水”作为松散结晶的适用范围。先在空中冻结的份额随风沉降，先遇到表面的液态份额在接触处换热，已经铺成膜再冻的部分形成薄冰。沿用原形成记录，必要时只在凝水交接时保留这一区别，合流后随实际混合更新。不能用来源法术、粒径采样、屏幕尺寸或编号决定去向。替换供热者并保持材料经历一致时，结果应一致。

### S1　空地接雪，露出可以再冻的水

- [x] **S1.1 复核旧样本。** 从[相界检视台](../../../game/art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn)第 34 组和空气 239、266 组复跑预置雪、撤风、撤热与卷吸。沿用旧组图录作历史参照，本轮同机位与帧时另录。
- [x] **S1.2 解开初始库存和支撑面。** [天气输入](../../../game/art_lab/atomic_studio/hydric/weather_inputs.gd#L54)原先要求初始积雪，`LooseSnow.bind` 也曾要求已有单批雪。把静态接收范围与首笔存雪分开，在首次有效来料时沿用其批次建立存量。空地允许零，禁止用一毫克垫底。先用有限上游库存下雪，停供、吹空、再接雪，不重复建床或发料。
- [x] **S1.3 接回表面。** 沿用 [SnowField.melt](../../../game/world_law/capabilities/snow_field.gd#L560)。可湿面入原水膜，其他面沿用独立融水记录，两条去向互斥。格内 `wet_mg` 只定位已入账的湿量，排走、再冻、融回后同步刷新。核对[可流动水膜](../../../game/world_law/capabilities/material_flow.gd#L50)与表面相变对挂霜的扣减口径，湿膜只扣膜内已冻的量，另存的附着霜不能再吃掉一遍液水。保留实测雪深下的冰霜覆盖。用已有 `surface_deposit.depth_grid` 和表面读出对齐同一受体坐标，湿量独立变化时也刷新。
- [x] **交付与判退。** 四路同机位看原有预积雪、空地来雪、同输入撤风、同输入撤热。原速连续吹出雪脊，融开一段再冻，再吹一次。空地自行发白、雪一走冰也消失、湿边永不退或未落地就计入雪床都退回。本批只证明库存到雪床和融水接续。

### S2　让同一份有限水在空中分出雨和雪

- [x] **S2.1 找准交接位置。** 复跑 247、248 的湿雾与 271、249 的冷区错开和相交。[取热分配](../../../game/world_law/capabilities/parcel_quadrature.gd)和[云团冷却](../../../game/world_law/capabilities/parcel_phase.gd)先完成原有冷凝。`fog_mg` 是同一份云团的读数，不能再发一笔水。沿用已凝成的分散滴，只有继续取走所需显热与凝固潜热的那部分才转入松雪。仅冷凝仍落水，主体水束及其甩出的水滴继续走原相界。
- [x] **S2.2 共用输运。** 在原分散滴交接处按真实受冷份额拆分，转交给 S1 同一批次的悬雪。保留位置、速度与来源，随后阻力不同才逐渐分开。先核接收与热账再一次提交，原滴、悬雪、落雪不能同拍重复推进。现场模式不发 `winter/0`，不启用库存降雪。容量不足时保留原持有者和未结算量，按相容份额合并或续接，换采样密度复核，不能把容量变成雨雪分界。
- [x] **S2.3 分出艺术形态。** 让同一团里先后变冷的份额留下空隙，雪团顺风拉开、转向有迟滞，停风后仍有下坠和离散。水滴保留紧亮短痕，雪片用漫反射片面和少量断续掠光。沿用[空中读出](../../../game/art_kit/A_carriers/droplets/airborne_marks.gd)，暂停不滚动，关闭颗粒不改落点。
- [x] **交付与判退。** 同机位四路逐项改冷区或取热量，看错开、只凝水、雨雪并存、充分成雪。原速中途撤冷、转风、断供，已离开的雪继续落，余水能接回 S1。撤去湿气来源核对零新增。切换粒数后雪量不同、整团瞬换、旧滴和新雪同时占有同一份水都退回。

### S3　迎风挂霜，与积雪同场收束

- [x] **S3.1 分清三种表面结果。** 干冷只沿用 `dry_frost_coverage` 的零质量浅痕，不能取水。已有水膜受冷走透明薄冰。真正到达冷面的悬浮细滴，按接触位置、来向、可用水和局部剩余取热量形成白色附着霜。未冻部分按原接触去向继续，掠过、背风或仅处在冷区都没有捕获保证。已在空中结成的松雪仍走原沉降路线。
- [x] **S3.2 只结算一次。** 复用[既有挂霜账](../../../game/world_law/hall_world.gd#L515)的 `rime_lots` 和 `host_frost_mass_mg`，从已有表面区域扩展必要的局部份额与沉积方向。局部退霜扣对应区域，沿用[现有升华去向](../../../game/world_law/capabilities/phase_change.gd#L111)，核实返回的水汽可接回原冷凝入口。若只回到受体的水汽记录，补这一处交接，原记录扣出后再由云团持有。融雪、融薄冰才回液水。旧 `crystallize_vapor_layer` 的比例分配只作旧路回归，同一份供给禁止两路并跑。此次不扩展直接凝华规律。
- [x] **S3.3 做霜羽与消退。** 先看附着范围与空隙，再加枝片和细纹。生长方向来自各处沉积当时的来向，后续转风只改变新增长。局部退霜露出原有材质和湿亮。禁用[旧演出](../../../game/art_kit/stage/spell_readout_presenter.gd#L290)的固定权重作为新覆盖依据。对照干面、湿膜和松雪，保证远处也能凭轮廓、光泽和受风反应分辨。
- [x] **交付与判退。** 同机位四路看干冷、湿膜冻结、湿气撞暖面、湿气撞冷面。再录一个从空床开始的连续原速现场，穿隙、转风、局部加热、再冻和再吹，中间不重置。临时换一次障碍位置或冷热顺序，保留一个未经预排且能沿回执解释的样本。霜爬满未接触背面、转风后整片搬家、只靠粒子读出雪或热后凭空消失都退回。到此停止扩项。

### 构筑与执行边界

[现有组合](../../../game/data/magic_v0_5/motion/assemblies.json#L174)只作为拆装检验输入。用原编译、准入和 [DAGProcessRunner](../../../game/world_law/dag_process_runner.gd) 换对象、位置、时序和撤力条件，表现只读世界状态、回执与 `SpellReadoutBus`。

| 想改变的量 | 首选复用 | 验证边界 |
|---|---|---|
| 水源、热区与相遇位置 | `condense_volume` 中的 `heat_liquid`、`extract_heat`、`air_push`、`air_turn@pivot` 分别撤项 | 原 `Exchange` 按有资格的域、可用热量和真实接触结算。一个热额度在冷凝、空中冻结、表面捕获间只花一次。受体要有实际可接收热量的余量，耗尽后继续来水只会变湿。仅把区域移开就要改变结果 |
| 风向、卷吸、停风 | `transport_air`、`air_shear`、`pressure` 的已有操作 | 同一空气作用湿气、飞雪和落地松雪。撤力不清场。风不会自行提供水或取热 |
| 局部再冻或回暖 | [chill_at](../../../game/data/magic_v0_5/flow/clauses/chill_at.json)、[temper_local](../../../game/data/magic_v0_5/flow/clauses/temper_local.json)及既有表面换热 | 先核液态、固态、受体句柄与权限。液水资格不延伸到任意积雪。取用前重新检查来源、代次、可移动液水和余量。不能取的部分保持原归属 |

工坊 `heater_w`、预置料和风开关只供对照。S3 至少复拼一次经准入的取热与改风并中断，分开列出工坊输入、实际执行和仍缺的对象绑定。有接收端缺口先补已有换热或输运的接收端，未获准入不得绕过。无须为下雪、挂霜、霜羽方向或粒子密度增加 DSL 词条。

### 三批共用的实机记录与退出条件

1. 在 [PhaseFrontStudio](../../../game/art_lab/atomic_studio/hydric/phase_front_studio.gd) 和[原检视输入](../../../game/art_lab/atomic_studio/hydric/phase_desks.json)内换条件。已有第 34 组从仓库根目录运行 `.local/godot/Godot.app/Contents/MacOS/Godot --path game --rendering-method forward_plus --resolution 1920x1080 res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 34 --mute --clean`。`C` 看白模，`R` 重放，反斜杠只撤局部工坊风。空气组另看 `F7` 湿雾、`F8` 细粉。显隐和撤物理输入分别录制。
2. 新增或改动原子先在 AtomicStudio 逐件白模或无光覆盖检视，再看标准光、连续响应、暂停与回退。每批保留上述同机位四路图和 1× 实机，锁定输入、镜头、曝光与时刻，标清唯一改动。近景查接触，正式透视斜俯视查辨识。先肉眼复核，再交用户评议。旧图、脚本和数值均不代替实机签收。
3. 核对同一来源的水体、气、水滴、悬雪、积雪、表面附着物和离域去向。按持有者只计一次，读出、子项和累计流量不加总。撤一项、换先后、重置、重复融冻并换采样，检查质量、热支出、接触与运动连续。检查脚本只在临时目录运行并清理。
4. Godot 4.5 Forward+ / Metal + Jolt，目标机 Apple M6，1080p、60 FPS。分开记录冷启动、相同现场关闭演出、完整并发与连续多轮后的整帧 P95、P99、峰值和显存，列清超预算时刻。整帧目标 ≤14.7 ms，上限 16.6 ms，峰值显存 ≤600 MiB。优先收细粉、透明覆盖与重复上传，绝不靠少算实际来料过线。
5. 三批只回答能否形成、受扰、留下和再利用。质量重复、隐性丢料、权限绕过和不可读的交接在对应批修。证据、未过项与适用尺度交回[主线](execution_roadmap.md#next-main)，审美和性能单列。没有第四批天气扩建。复杂地形、多批混合、移动基底、承重雪、足迹、摩擦、全域气候和角色结霜均等具体玩法提出需要。
