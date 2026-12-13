# 魔法演出基座

> [液体阶段交接](liquid_handoff.md) · [3C 借雨与造雨](flow_precipitation.md) · [实机与同机位对照](../evidence/flow_precipitation/README.md) · [逐件指纹](precipitation_delivery.csv) · [六项基座](flow_resolution.md)。下一步先定义可跟踪的物质子集，再验证局部相变和支撑。自由水幕仍待后续。

[气泡与内流](../evidence/flow_resolution/air.mp4) · [石池连续操作](../evidence/flow_resolution/cistern.mp4) · [采样与光学指纹](resolution_delivery.csv) · [v0.5 复拼与执行](../../v0.5/flow_contract.md) · [两批生产单](flow_constraints.md) · [第一批指纹](flow_delivery.csv)

2026-12-13　F10 已串起[连续液体](../evidence/flow_resolution/README.md)、[供给和出口](flow_supply.md)、[分散液体与在途截取](flow_precipitation.md)。从[借雨主片](../evidence/flow_precipitation/rain.mp4)看一次未经剪切的交接。审美待评。

**第一批留档** [肩后连续操作](../evidence/flow_constraints/cistern.mp4) · [四种边界输入](../evidence/flow_constraints/boundary.mp4) · [带读数操作](../evidence/flow_constraints/desk.mp4) · [内流剖面](../evidence/flow_constraints/circulation.mp4) · [同机位前后](../evidence/flow_constraints/comparison.jpg) · [旧运动研究](continuous_water.md)

[语义原生魔法总纲](../../v0.5/world_response_design.md)保留长期目标。[F8 明渠](river_study.md)保留长程输运研究。F9 旧水冰工坊仅作对照。[旧圆管](mill_study.md)和[封闭水口](belfry_study.md)保留为退回证据。

2026-12-12 清点以 `d82cbb1` 为起点。现行关卡仍是斜俯视中庭。第三人称仅在 F10 验证近距离材质和交互，横版明渠单独保留。没有迁移主场景，没有批准整库重制。仓库约定以 [AGENTS.md](../../../AGENTS.md) 为准。

## 从这里开始

| 想做的判断 | 打开 | 读完后能决定什么 |
|---|---|---|
| 从哪份水开始试相变 | [液体阶段交接](liquid_handoff.md) · [实验与计量](../evidence/flow_precipitation/README.md) | 查最小选择、守恒、支撑与不得直接跨过的边界 |
| 仓库究竟有什么 | [盘点与取舍](continuity_audit.md) · [逐文件清单](continuity_inventory.csv) · [清理与回退](cleanup_record.md) | 查原件、来源、哪个入口可能用到它、下一步怎样复核 |
| 哪些作品值得做 | [总蓝图开篇](atomic_presentation_blueprint.md) | 以世界的可见变化安排制作，按原子独立交付，按因果验收 |
| 明天先做什么 | [施工顺序](execution_roadmap.md) | 每一步的输入、交付、退出条件和不值得继续投入的情形 |
| 手绘到底画哪些东西 | [水抬升、结壳与承重的横版研究稿](side_view_water_ice_study.md) | 看具体分层、坐标、状态来源、断流退路及前景遮挡 |
| 哪些是遗留问题 | [退回与重构台账](rejected_assets_tech_specs.md) · [工坊入口](../../../game/README.md) | 查原位隔离对象，再进检视台审单件 |

## 怎样阅读这些数字

- [上一轮开工表](continuity_inventory.csv) 覆盖游戏目录的 **605** 个主文件和 34 个制作脚本。[前表](asset_inventory.csv) 的 465 个游戏主文件用于对照，原图、旧场景和历史证据保留在前表。
- [能力台账](registry_v2.csv) 记录 **100** 项拟投资能力，均为 `candidate`。一个能力可以用到若干文件，同一文件也可能服务多个能力。
- [覆盖矩阵](corpus_coverage_matrix.md) 和 [机读映射](corpus_coverage_v2.json) 记录 **52 词、47 题、29 份原准入 DAG、8 个盲测** 的名义与契约覆盖。21 份是旧规划口径。另有 [11 份液体检视图](../../../game/data/magic_v0_5/flow/admitted)，未并入语料统计。世界因果实测与用户审美签字分别记在 L3、L4。
- [旧盘点](inventory_audit.md) 及其 [数据](inventory_audit.json) 中的 76 项用于追溯旧资产组的去向。[P0a 修订记录](p0a_revision_notes.md) 保留当时的设计依据。

## 拆分职责

[语言与编译](../../v0.5/magic_language_and_compilation_spec.md) 决定玩家如何表达和保存意向。[工程交接](../../v0.5/engineering_foundation.md) 决定世界执行与接力。[视觉规范](../../v0.4/visual_style_spec_v0.md) 控制相机、照明与预算。这里负责把已发生的事画清楚。

[冰水工艺](ice_hydromancy_visual_craft_spec.md) 与 [GS1–GS4 调制合同](gs1_gs4_modulation_and_spectacle_contract.md) 保留材料与演进约束。新研究稿只安排取证次序，沿用 `SpellReadoutBus → SpellStage`。独立原子不得私建光、声、伴随粒子或改写账本。先在 AtomicStudio 审白模，再审连续变化与同机位并排图。最终审美由用户签字。

## 复核契约

在仓库根目录运行以下命令。第一项校验映射与契约，第二项额外锁定初始候选状态。两者均不检查画面或整局游玩。

```sh
python3 -B tools/asset_pipeline/validate_atomic_blueprint_v2.py
python3 -B tools/asset_pipeline/validate_atomic_blueprint_v2.py --require-baseline-candidate
```
