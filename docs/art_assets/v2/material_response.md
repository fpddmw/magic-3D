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

- [x] 有来源的雪、受扰松雪、表面挂霜或薄湿层分别标明物质量和视觉边界。雪能显出局部空间作用，区域以外仍按环境运动。表面响应随覆盖、风、冷热和可用材料而变，无水无供给的干处不补质量。
- [x] 区分可继续操控的存量、真实脱落体和只作反馈的微粒。对比有无作用、撤力与回融。允许相同环境输入在不同材料和几何上重放。

[天气输入](../../../game/art_lab/atomic_studio/hydric/weather_inputs.gd)提供已有积雪、上游、局部风和热源。[松雪输运](../../../game/world_law/capabilities/loose_snow.gd)复用 `SnowField` 与分散份额，接入基础风、局部卷吸、重力、迎风阻力和有限面扫掠。雪粒的实际份额可以落回支持面、再被卷起、移出或融化。[空中雪粒](../../../game/art_kit/D_events/D06_ice_flakes/LooseSnow.tscn)只采样这些份额，[地表](../../../game/art_kit/A_carriers/ice/terrain_phase_overlay_atom.gd)读取落雪厚度与湿膜。晶尖少量表霜属于光学细节。雪上的热源、供冰口和天气存量三者分账。

[同机位](../evidence/material_response/winter.jpg) · [分别撤风和热](../evidence/material_response/snow.jpg) · [同一片雪放到两种冷固体上](../evidence/material_response/deposit.jpg)

### Ⅴ-E　尺度与代价

- [x] 对比小型悬水、存水、浪形和厚实结构，增加斜俯实机检视。孤立小块不拖低主体分辨率。优先复用静置缓存和碰撞表示，压低密集破裂时的开销。显示降级不得改变体积、孔洞、质量和伤害。
- [x] 与Ⅳ同条件分开测独立视口、物质步、显存和长帧。8 L、现有存水与大供给均按授权量。玩法参数可调，整关 1080p 60 FPS、单项成本及跨域验证分别记录。

[相界显示](../../../game/art_kit/A_carriers/matter/interphase.gd)复用未变的体积和切面。沿占据跨度足够大的轴寻找真实空隙，优先给质量大的区域 128 × 112 × 112 的主窗口，另有最多两个 64³ 窗口。精确晶面按完整顶点包围范围分组。薄层先插值有向中面，再求双侧外缘，减少斜面断纹。按屏幕足迹过滤光学细节。[地面遮挡](../../../game/art_kit/B_media/matter/local_occlusion.gdshaderinc)与积雪共享查询。窗口是显示缓存，连通、荷载、位姿和相变仍读原生状态。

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
