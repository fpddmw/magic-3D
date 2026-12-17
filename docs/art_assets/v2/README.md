# v2 · 原子演出与物质技术索引

[主线计划](execution_roadmap.md) · [演出总蓝图](atomic_presentation_blueprint.md) · [物质与世界响应](matter_foundation.md) · [DSL 契约](../../v0.5/README.md) · [检视台操作](../../../game/README.md) · [协作纪律](../../../AGENTS.md)

## 按问题找技术和证据

从[自由层技术附录](free_magic_review.md)反查 44 组现象所需的行为和演出，再到[固液检视清单](matter_foundation.md#review)找已有样本与待验差异。附录中的候选关联不能替代下表的实机证据。

| 需要查什么 | 技术与批内清单 | 白模、实机或原始记录 |
|---|---|---|
| 液体运动与自由塑形 | [L01–L06](liquid_motion.md) | [81–88 对照、录像与读数](../evidence/liquid_motion/README.md) · [检视基线](matter_foundation.md#review) |
| 运动中冻融与再次接续 | [P01–P08](phase_continuity.md) | [89–101 对照、录像与读数](../evidence/phase_continuity/README.md) · [界面换热基线](../evidence/thermal_interfaces/README.md) |
| 固体造型、供料和附着 | [S01–S08](solid_morphology.md) | [102–117 白模、撤项与离线对照](../evidence/solid_morphology/README.md) · [早期凝生与竞争](../evidence/accretion/README.md) · [造型参照](form_studies.md) |
| 形体、光学与离线参照 | [R01–R07](form_studies.md) · [Ⅰ 光学](solid_optics.md) | [离线雕塑](../evidence/form_studies/README.md) · [同机位对照](../evidence/solid_optics/README.md) |
| 内部运动、表面交接和采样 | [连续表面](continuous_water.md) · [受力](flow_constraints.md) · [采样与光学](flow_resolution.md) | [剖面](../evidence/flow_constraints/circulation.mp4) · [不同尺度](../evidence/flow_resolution/README.md) |
| 库存、出口、创生与截取 | [供给](flow_supply.md) · [雨区](flow_precipitation.md) · [原液体交接](liquid_handoff.md) | [出口](../evidence/flow_supply/README.md) · [借雨与造雨](../evidence/flow_precipitation/README.md) |
| 成形、冻结、增厚与回融 | [Ⅱ](phase_front.md) · [Ⅲ](accretion_front.md) · [共用分工](matter_foundation.md) | [有限存水](../evidence/impulse/README.md) · [相界](../evidence/phase_front/README.md) · [定向生长](../evidence/accretion/README.md) · [撤项对照](../evidence/foundation/README.md) |
| 接触、承力、断裂与运动托管 | [Ⅳ](structure_and_custody.md#live) | [118–141 通行、破坏和再接](../evidence/structure_world/README.md) · [旧 22–30](../evidence/structure/README.md) |
| 生长节奏、反馈与跨材料外观 | [Ⅴ](material_response.md) | [造型与演出](../evidence/material_response/README.md) |
| 编排、交接和换热途径 | [Ⅵ-A](../../v0.5/material_processes.md) · [H1–H5](../../v0.5/thermal_interfaces.md) | [过程对照](../evidence/material_processes/README.md) · [连续接触](../evidence/thermal_interfaces/README.md) |

交付文件指纹按各专题所链的 `*_delivery.csv` 回查，记录交付当日的文件。不要在更新规范时重算旧批次指纹。影片部分仅存本机，范围和限制以对应记录为准。

## 生产与历史资料

- [生产约束](atomic_presentation_blueprint.md)与[视觉规范](../../v0.4/visual_style_spec_v0.md)分别负责原子和正式游玩画面。[水冰工艺](ice_hydromancy_visual_craft_spec.md)与[GS1–GS4](gs1_gs4_modulation_and_spectacle_contract.md)保留专项验收约束，原型路径按上表复核。
- [现存文件盘点](continuity_audit.md) · [清库记录](cleanup_record.md) · [退回与重构台账](rejected_assets_tech_specs.md)。早期[相变](matter_phase.md)、[生长](solid_growth.md)、[形成历史](formation_history.md)和[退回的 B1](crystal_growth.md)用于追查来由。
- [横版水冰](side_view_water_ice_study.md)、[明渠](river_study.md)、[第三人称场景](overlook_world_plan.md)、[海岸模块](shoreline_modular_kit_spec.md)各自保留实验范围。[旧圆管](mill_study.md)和[封闭水口](belfry_study.md)保留退回证据。实验镜头、独立场景任务和旧排期均不改变主线。

## 怎样阅读这些数字

- [上一轮开工表](continuity_inventory.csv) 覆盖游戏目录的 **605** 个主文件和 34 个制作脚本。[前表](asset_inventory.csv) 的 465 个游戏主文件用于对照，原图、旧场景和历史证据保留在前表。
- [能力台账](registry_v2.csv) 记录 **100** 项拟投资能力，均为 `candidate`。一个能力可以用到若干文件，同一文件也可能服务多个能力。
- [覆盖矩阵](corpus_coverage_matrix.md) 和 [机读映射](corpus_coverage_v2.json) 记录 **52 词、47 题、29 份原准入 DAG、8 个盲测** 的名义与契约覆盖。21 份是旧规划口径。另有[物质检视图](../../../game/data/magic_v0_5/flow/admitted)，未并入语料统计。世界因果实测与用户审美签字分别记在 L3、L4。
- [旧盘点](inventory_audit.md) 及其 [数据](inventory_audit.json) 中的 76 项用于追溯旧资产组的去向。[P0a 修订记录](p0a_revision_notes.md) 保留当时的设计依据。

## 复核契约

在仓库根目录运行以下命令。第一项校验映射与契约，第二项额外锁定初始候选状态。两者均不检查画面或整局游玩。

```sh
python3 -B tools/asset_pipeline/validate_atomic_blueprint_v2.py
python3 -B tools/asset_pipeline/validate_atomic_blueprint_v2.py --require-baseline-candidate
```
