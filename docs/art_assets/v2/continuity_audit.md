# 连续液体开工盘点与能力交接

2026-12-12 · [技术蓝图和验收](continuous_water.md) · [逐件清单](continuity_inventory.csv) · [前一份盘点](asset_inventory.md) · [不合格资产记录 R05](rejected_assets_tech_specs.md#r05--凝聚液体被预制外轮廓锁死)

## 后续交付 · 入流与回池

[流体版本文件单](fluid_delivery.csv)记录本轮实际改接的游戏文件和实机证据。[能力交接单](hydric_batch.md)列可复核的行为。运动现由 FluidMotion 负责，LiquidParcels 保留液水账本和批次归还。F10 从原石池按份移交，允许部分回池和再取水。第一版整体旋转的退回依据见 [R06](rejected_assets_tech_specs.md#r06--f10-旋转时像画了银线的玻璃)。下方的数量、一次划拨和复用决策均按白模开工时记录保留。

## 盘点边界

以下数量和[交付散列](continuity_delivery.csv)对应白模阶段的快照。后续 F10 水材质变更见[笔触交接与实机复核](continuous_water.md#笔触怎样跟着水走)和[能力交接单](hydric_batch.md)。白模录像及原始观测仍保留。

以本轮改动前的本地工作区为准，基线提交为 `d82cbb1`。已纳入未提交的修改与新增文件，排除忽略项、已不存在的文件及本轮交付物。共有 1,423 个实存文件。游戏目录 984，文档 190，归档 181，工具 61，既有测试 4，根目录 3。原件都留在原位置。

逐件表覆盖 **605 个游戏主文件和 34 个制作脚本**。游戏侧排除了 204 个 UID、168 个导入描述、6 份说明和一个忽略标记。原有 465 个游戏条目仍能找到，452 个散列相同，13 个变化，140 个新增。美术管线脚本限 `tools/asset_pipeline` 和 `tools/art_assets`，28 个原样，6 个新增。散列记录开工前内容，无法用它复现未提交工作区。旧表的来源、场景引用与处置说明继续保留，不能把旧引用当作新增文件的依赖证明。

| 范围 | 件数 | 怎么交接 |
|---|---:|---|
| 演出库 | 364 | 沿用载体、介质、动态、环境、施法、舞台分工。包含脚本与依赖，不能折算成已通过的原子数 |
| 世界、运行时、几何 | 59 | 分别为 51、7、1。留存已结算的因果和读数入口 |
| 工坊与其他美术资源 | 79 | 分别为 42、37。工坊负责施加输入与观察，不能持有第二份水 |
| 数据与工程配置 | 103 | 101 份数据、工程配置和图标。词汇、语料和冻结版 DSL 原封保留 |
| 制作脚本 | 34 | 保留作者源与旧件复现路径。本轮没有新增 Blender 输出 |

按用途复核的结果为 10 件复用候选、116 件参考、20 件原位隔离对照、434 件延续旧判、58 件新增待审和 1 件历史故障。分类按路径、依赖和职责整理。对本轮用到的关键路径做了代码与实机复核，其他文件没有逐件重验画质。游戏目录的 79 个 GLB、71 张 PNG、56 个场景等均在表内，器件数与玩法能力数分开计算。

## 白模阶段新增与改接

[交付文件单](continuity_delivery.csv)只登记这次的游戏文件和证据，含路径、职责、大小与 SHA-256。游戏主文件从 605 个增至 616 个。新增 11 个，分别为世界能力 1 个、投影与载体 3 个、求场和材质 3 个、检视台 4 个。另有 3 个既有主文件做了小范围改接。没有新增 GLB、动作片段、法术配方或全局运行时。UID 和导入描述随原文件保留。主关卡、冻结规范与能力注册表保持原状。

## 白模阶段复用决策

| 打勾 | 既有位置 | 本轮取用 | 明确舍弃的假设 |
|---|---|---|---|
| [x] | [WorldLedger](../../../game/world_law/world_ledger.gd)、[MaterialFlow](../../../game/world_law/capabilities/material_flow.gd)、[WaterInlet](../../../game/world_law/capabilities/water_inlet.gd) | 从现有蓄水池一次转入一笔液水，沿用批次、扣量与世界代次 | 绘制一帧就产生一笔水，或从球径反算库存 |
| [x] | [AdvectedGatherStream](../../../game/world_law/capabilities/advected_gather_stream.gd) | 共用密度、重力。原有在途分箱保留 | 拿一条固定脊线概括所有局部邻接 |
| [x] | [总线](../../../game/art_kit/stage/spell_readout_bus.gd)、[原装配器](../../../game/art_kit/stage/spell_readout_presenter.gd) | 增量扩充 flow_transfer，原装配器跳过这种读数 | 在同一批次上叠加旧流股和新表面 |
| [x] | [单件装配](../../../game/art_kit/A_carriers/hydric/part.gd)、[采样域](../../../game/art_kit/A_carriers/hydric/shelf.glb) | 复用材质实例、承载光线入口的包围体。检视台另借同一网格显示水平基准面 | 以包围体外形作为可见液面或碰撞 |
| [x] | [检视台](../../../game/art_lab/atomic_studio/ice_atom_studio.gd)、[背景](../../../game/art_lab/atomic_studio/hydric/scrim.gdshader) | F10 进出单件，沿用原场所和背景 | 用旧工坊接收体菜单选择成品形态 |
| [ ] | [OpenWaterReach](../../../game/world_law/capabilities/open_water_reach.gd)、[浅水](../../../game/world_law/capabilities/shallow_reach.gd)、[池](../../../game/world_law/proxies/water_pool_proxy.gd)、[断面读取](../../../game/art_kit/A_carriers/water/channel_skin.gd) | 仅参考已有开渠、坡度、水深和速度。F8 仍有独立用途 | 本次尚未证明长河连续进出、地形反馈和局部水体之间能交换所有权 |
| [ ] | [旧工坊](../../../game/art_lab/atomic_studio/hydric/HydricStudio.tscn)、[制作源](../../../tools/asset_pipeline/build_hydric.py) | 20 项对照详见 CSV。保留球形近似、尖晶、反力与原装配链 | 不能通过打磨旧球壳获得分裂和摊开。冰和受力反馈另审，不随液体验收 |
| [ ] | [H01 宿主](../../../game/art_kit/A_carriers/H01/host.gd#L111) | 全项目编辑器导入报告第 111、133、135 行的 MOUNT 未声明。开工散列和旧清单一致 | 独立液体可运行，不能据此宣告整个工程无导入故障。保留原件供宿主链修复 |

## 白模阶段提出的后续能力

- [x] 交付一条从库存、运动、局部投影到单次提取的闭合路径。验收按[操作与证据](continuous_water.md)核对，F10 白模只占能力表的一部分。
- [ ] 跨入口交接。物质来源与空间入口分开。取现有水要扣源库存，显式创生要扣账户预算。高空落下与杖端汇出只改变入口位置、速度和通量。接收方只认移交成功的批次和动量。现有 `borrow` 和 `manifest` 分开保留。F10 当前只实测了前者。
- [ ] 外部接触和多批次。允许新水混入、从局部流出、移交下游或碰到移动地形前，先补逐份质量与所有权回执、接触面和方向，再谈长距离输运。
- [ ] 美术与相变分别排期。液体外观需要共享材质坐标、切向速度和厚度。热量、冰壳、断裂、承重必须另有物理结算。没有在此轮安排诗句、法术表、预制形状库或新关卡。
