# 冰的形成、冻融与跨材料交接

> 本文记录上一次交付。按整组计算包络和统一削尖的做法已经退回，原片供同机位比较。当前形态、接触与断裂见[形成历史 A–C](formation_history.md)和[接缝实验](../evidence/formation_history/README.md)。

2026-12-14 · F10 / AtomicStudio 研究交付 · [实机与原子对照](../evidence/solid_growth/README.md) · [操作](../../../game/README.md#冰的生长与跨材料冻融) · [复拼命令](../../v0.5/flow_contract.md#固相供给和按相接手) · [逐件清单](solid_delivery.csv) · [蓝图](atomic_presentation_blueprint.md) · [施工顺序](execution_roadmap.md)

## 本批回答了什么

在干池上方直接生长的晶簇和从池水冻出的冰，都可以停掉原来的图，交给同一套按相选择、受力和换热操作。两者保留各自的批次、形状和历史。还可以换成一份金属熔体，沿用供给、局部取热、结构形成与重熔。运行时没有按构筑名分派形状或播放时序。玩家语言、战斗期链接边界和主场景未改。

- [x] **独立固相**　[同量生长](../evidence/solid_growth/growth.jpg) · [白模与参考光](../evidence/solid_growth/clay.jpg) · [粗细采样](../evidence/solid_growth/sampling.jpg)。单轴、扇形、薄截面并列、朝锚点弯曲来自同一条款。额外一组把后三个已声明的选择组合起来，不注册新构筑。
- [x] **原位冻融**　[悬水和连续来水](../evidence/solid_growth/matter.jpg) · [过程](../evidence/solid_growth/transition.jpg)。已有水受热账和存量约束。保留未冻液芯与暖侧流动。独立冷、热区域可以移走。
- [x] **同批接手与受力**　[两种来源、两种落地方式](../evidence/solid_growth/relay.jpg)。停止前图，局部融开后水和剩余固体各自运动。完全凝固的单个连通体能交给 Jolt 再交还。
- [x] **另一种材料**　[液体和固体单件](../evidence/solid_growth/matter.jpg)与[金属重熔](../evidence/solid_growth/transition.jpg)。熔体用同一套换热与结构逻辑，热色和金属反射单独处理。
- [ ] **用户审美评议**　尤其看冰的厚薄、直接生长与原位冻结是否像同种物质、薄层液体的反光和熔体冷却后是否有重量感。现有证据限检视台。

## 一条质量路径

1. **从哪里来**　[条款](../../../game/data/magic_v0_5/flow/clauses/deposit_solid.json)只描述获准用途、供给和修饰槽。存量从池里取、从雨区截取，或直接对已有份额作用。显式创生须取得独立的创生授权、绑定真实出口，按实发毫克扣款。`front` 选固态初值，其入场热差同时参与外部功率限额和定价。无创生权的接力图不能补料。
2. **怎样形成**　[生长](../../../game/world_law/capabilities/solid_accretion.gd)从起点分布与截面出发，把本步实际分到的质量除以固相密度和有效截面积，得到可延伸长度。收窄与转向沿已走弧长积累。入口停供只停止延伸，已形成的材料仍在场。锚点只引导后续方向。到达空间界限、碰到阻挡或用完采样余量就停止对应供给。原位冻结直接从[现有热状态](../../../game/world_law/capabilities/parcel_phase.gd)求出各处固相标记，无定向截面也能存在。
3. **怎样接手**　`MaterialHandle` 在原有 `flow` 地址上校验所有者、代际、批次与材料。`phase` 筛当前份额，区域或随物决定在哪些位置或哪些已标材料上作用。`support_solid` 只抵消固相重力，`warm_solid` 只向固相供热，`cool_liquid` 只向液相取热。温度与潜热在同一基准上累计。融水有足够质量和空间时从原份额成对脱离，带走原速度、热与选择标记。在采样不足时保留混相，全部融化后清掉旧截面。
4. **谁负责运动**　[连接与断裂](../../../game/world_law/capabilities/solid_network.gd)使用质量、方向、真实截面、接触和材料强度。`K` 撤去约束，仍按本域计算撞击。`L` 仅在单个全固连通体、原图已释放且无其他占用时通过[托管](../../../game/world_law/capabilities/solid_custody.gd)交给 `RigidProxy`。转移同一批的实有质量与运动，原域的截面和热状态作为随体数据留存。托管时原域不再结算受力、换热或供给。返还前复查原地址与当前控制票，写回刚体姿态、线速度和角速度产生的分点速度，再启用接力图。
5. **画面读什么**　[读数总线](../../../game/art_kit/stage/spell_readout_bus.gd)传递物质和结构的连续状态。[截面投影](../../../game/art_kit/A_carriers/matter/section_projection.gd)按相邻段处理接缝，原地冻结则按连通部分估计包络切面，薄层考虑接触距离。[体积场](../../../game/art_kit/B_media/matter/support_field.glsl)分别投影固相、液相的实际份额，沿用已有的界限载体。固相采用 112 × 120 × 80 的局部场。[冰的材质](../../../game/art_kit/B_media/matter/solid_surface.gdshader)沿视线累加实际穿过的厚度，裂口留空，霜、夹杂和湿边跟随材料坐标。[金属光学](../../../game/art_kit/B_media/matter/conductor.gdshaderinc)从温度、表面状态和视角产生热色与反射。几何、颜色和灯光无权改写质量。

## 如何登记下一种材料

| 入口 | 需要提供的内容 |
|---|---|
| [材料对](../../../game/data/magic_v0_5/flow/materials.json) 与[物理登记表](../../../game/world_law/capabilities/medium_physics_registry.gd) | 稳定的物质名，液相和固相的物理档案，直接凝生的单位质量热差，是否具备水膜通路。不能借用水的雨区、潮湿和排水权限 |
| [运动参数](../../../game/world_law/capabilities/metal_motion.tres) 与[相变参数](../../../game/world_law/capabilities/metal_phase.tres) | 按物质名提供 `<id>_motion.tres`、`<id>_phase.tres`。密度、压力与耗散，入口温度、熔点、比热、潜热、固相密度、导热近似与强度。核对单位热差与定价一致。打包时需带上这两份动态加载的资源 |
| [语义边界和能力](../../../game/data/magic_v0_5/flow/clauses) 与[组合](../../../game/data/magic_v0_5/flow/assemblies.json) | 为该物质明确允许的来源、相态、作用和选择器。现成的水条款不会自动取得对另一种物质的权限 |
| [光学登记](../../../game/art_kit/B_media/matter/phase_optics.gd) 与独立材质 | 先在白模查体积与接触，再确定透射、热辐射、粗糙度和折射等视觉响应。不能把金属画成不透明的水球来代替其本构 |

这里的金属是小规模合金样材，入口 1400 K，熔点 1240 K。金色是本次选用的光学标定。未模拟特定贵金属、塑性屈服、氧化、沸腾或飞溅焊接。新材料仍需验证本构适用性。

## 尚未解决

- [接力对照](../evidence/solid_growth/relay.jpg)的 C 和 D 两行暴露了不同的接触结果。Jolt 托管期使用近似的凸段或球形碰撞，暂时禁用二次断裂。原域会按受力断开。两者不同时求解，也尚未达到相同碰撞结果。
- 本批验证已持有批次。任意外部 `BodySet` 还缺少可还原的物质历史和局部几何，不能靠 `ice` 标签或外观直接导入。多来源合流、部分交权、跨权属焊接、人物通行和按实际支点验收承重均未完成。
- 每活动域最多 128 份。大幅降低采样后曲端长度与棱线有差异。液膜边缘和金属小滴仍可能显得过圆。现有录像用固定步长取帧，不能作 60 FPS、整关并发或显存验收。
- [汽化与冷凝雾 R12](rejected_assets_tech_specs.md#r12--汽化与冷凝雾暂缓)继续暂缓。保留[第四阶段原件 R13](../../../archive/vfx_source/river_prototypes/F10_solid_R13.zip)、[第一次截面白模 R14](../../../archive/vfx_source/river_prototypes/F10_solid_R14.zip)和[析因记录](rejected_assets_tech_specs.md#r14--连通切面首次白模斜面露出接缝)。
