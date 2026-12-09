# Magic 3D · 原子化魔法演出工程体系 `v2.0（P0a-r2 常识连续演化与全源复用基线）`

> 状态：**`P0a-r2` 规范校准与 `L1+L2` 契约冻结定稿（确立全源解耦复用、存量硬封顶、厚度同源及「空间约束 × 四大物质本构族 × 共享世界扰动」本构正交律；`game/` 运行代码与冻结 `v0.3` 保持 `0 diff`）**  
> 依赖基线：`feat/world-assembly-0.1 @ 0eab1701b59bc3657c773041740169e1767cd2bd`

---

## 导航总览

| 文档 / 数据文件 | 定位与阅读对象 | 机检 / 权威角色 |
|---|---|---|
| [**p0a_revision_notes.md**](p0a_revision_notes.md) | **P0a / P0a-r2 独立复审与第一性原理彻查对照清单** | 逐条列出针对 `de9c113` 审阅与 `0eab170` 实机退回所做的全部契约收敛 |
| [**inventory_audit.md**](inventory_audit.md) | **现有演出资产 76 项多模态盘点与分级报告**（[JSON](inventory_audit.json)） | 记录 Blender 四联图板遥测、`KEEP/REFACTOR/REBUILD` 清单与禁用孤立冰板/块显隐提示 |
| [**atomic_presentation_blueprint.md**](atomic_presentation_blueprint.md) | **总规范（四铁律、四级覆盖、双轨签字、四重身份并发、100 单元目录）** | 确立触发源无关复用、存量硬封顶、厚度同源、`atom.* / curve.* / mode.*` 隔离与 `new_expensive_resources_during_cast == 0` |
| [**registry_v2.csv**](registry_v2.csv) | **机读 100 项艺术能力投资单元台账（`A16 / B15 / C36 / D14 / E19`）** | 含 `canonical_id / sub_atoms / accepts_state_kind / produces_visual_kind / visual_lanes / tri-readouts` 与全源护栏 |
| [**corpus_coverage_matrix.md**](corpus_coverage_matrix.md) | **覆盖规划与 `L1+L2` 契约验证矩阵（52 词 × 47 题 × 21 DAG × 8 盲测）** | 明确区分 `L1+L2`（已机检）与 `L3/L4`（待实机与审美签字），含 `U01–U08` 跨系统盲测靶标 |
| [**corpus_coverage_v2.json**](corpus_coverage_v2.json) | **机读 `L1+L2` 覆盖规划与反事实保真数据** | 逐题保留 `corpus_v1.json` 原始预期与反事实变更，及 `U01–U08` 盲测数据 |
| [**execution_roadmap.md**](execution_roadmap.md) | **收束版分期路线图（`P0a → P0b → P0c → P0d → GS1–GS4`）** | 8 模块并发改造清单、`GS1-WL` 双权威底座（二维冰厚场+连续包络）、`P0-T01..T10` 与 `G01–G16` 门禁 |
| [**rejected_assets_tech_specs.md**](rejected_assets_tech_specs.md) | **不合格资产析因、隔离台账与重构技术方案** | 不合格资产处置前置门禁：记录病因分析、重构拓扑/Shader 规格与验收标准；未留档严禁删除 |
| [**ice_hydromancy_visual_craft_spec.md**](ice_hydromancy_visual_craft_spec.md) | **模块化精雕烘焙母件库、第一性原理连续同构 $\text{H}_2\text{O}$ 全物态相变与 Stage R1 单消费者收敛规范（`v2.7`）** | Batch 2B 已过审；已收口至干净 `A/B/C/D/E` 原子基座与单一 `SpellStage` 呈现管线 |

---

## 快速校验命令（只读机检一致性）

```sh
# 常规模式（支持后续 art_approved -> world_integrated -> production_ready 状态演进校验）
python3 -B tools/asset_pipeline/validate_atomic_blueprint_v2.py

# P0a 初始基线锁死模式（额外断言 100 项初始 status 均为 candidate）
python3 -B tools/asset_pipeline/validate_atomic_blueprint_v2.py --require-baseline-candidate
```

该校验脚本强制断言：
1. `registry_v2.csv` 精确包含 **100** 个 `atom.*` 投资单元，分型输入/输出、写权限通道与状态机演进规则全部合法；
2. **全源复用与常识连续性护栏**：仅 9 个施法者动作允许在 `required_readouts` 中要求 `cast_lifecycle`，其余 91 项禁止要求；`solid_section_visibility` 仅限 `C10` 断裂瞬间使用；全库零残余 `25%/55%/85%` 阶段硬编码或块显隐冒充生长描述；
3. `lexicon_v1.json` 全部 **52** 个词元 `100%` 映射；
4. `corpus_v1.json` 全部 **47** 题、`admitted_dags/` 全部 **21** 份 DAG 与 **8** 个未见盲测 `U01–U08`（含子原子检查）达到 **`L1 + L2` 零错配**；
5. `atomic_presentation_blueprint.md` 与 `registry_v2.csv` 逐行全列 1:1 同步、`corpus_coverage_matrix.md`、`execution_roadmap.md`（`P0-T01..T10`）及 `AGENTS.md` 入口挂载严格一致。

---

## 原子化资产管理与单原子验收约定

本目录与各原子线施工均与根目录 [AGENTS.md](../../../AGENTS.md) 保持 1:1 一致：

1. **反“规定特效套餐”与本构正交原子化**：严禁按特定法术或剧本硬编码特效套餐，亦严禁“拿同一套死网格换贴图”糊弄水火风冰。正交等于**「抽象空间/力学约束 × 四大物质本构族（刚性固体 / 凝聚流体 / 无形场与大气前沿 / 浮力热羽与脉冲能量）× 共享世界借力」**；每个原子必须是干净独立的 Godot 资产单元（`.glb` + 压缩贴图 + `.gdshader`/`.tres` + 标准化连续状态参数接口），不捆绑伴随粒子、不偷建灯/声、不编手搓几何/内联着色器糊弄物、不写跨原子奇观大总管脚本。
2. **减法清库与反造轮子**：达标资产按 `A/B/C/D/E` 原位拆解归类，仅已履行第 4 条留档程序且确认废除的占位与废案方可物理删除；严禁在旁另造平行轮子。
3. **单原子独立验收（「审骨先于修皮」）与零常驻测试脚本**：废除“在礼拜堂拼凑法术连招动画并截图”的验收方式，仅在 `AtomicStudio` 中逐件单独检视——强制先切 `PURE_CLAY` 核验几何骨相与所属四大本构族是否成立，过关再验厚涂光影与 `0 → 1` 正交参数响应；仓库内严禁常驻 `verify_* / capture_* / profile_*` 测试脚本，最终审美通过权唯一归属用户签字。
4. **不合格资产「先析因留档，再做处置」**：凡肉眼或实机认定不合格的资产，必须先在 [rejected_assets_tech_specs.md](rejected_assets_tech_specs.md) 写清精确文件/行号、根本病因、可执行重构技术方案与验收门禁并完成隔离，否则严禁直接删除，亦严禁对其做盲目减面/强补贴图等表面抛光。
