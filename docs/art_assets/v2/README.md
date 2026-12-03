# Magic 3D · 原子化魔法演出工程体系 `v2.0（P0a 校准基线）`

> 状态：**`P0a` 规范校准与 `L1+L2` 契约冻结稿（已清偿 `de9c113` 独立复审提出的 7 项契约债务；零运行代码改动，待复审通过后按 `P0b` 启动）**  
> 依赖基线：`feat/world-assembly-0.1 @ a6cd63a5370931c3b07a650974028b172de34f54`

---

## 导航总览

| 文档 / 数据文件 | 定位与阅读对象 | 机检 / 权威角色 |
|---|---|---|
| [**p0a_revision_notes.md**](p0a_revision_notes.md) | **P0a 独立复审修订对照清单** | 逐条列出针对 `de9c113` 审阅意见的契约补丁与机检收敛结果 |
| [**atomic_presentation_blueprint.md**](atomic_presentation_blueprint.md) | **总规范（架构、四级覆盖模型、双轨签字、四重身份并发、增量固体事务、100 投资单元目录）** | 确立 `atom.* / curve.* / mode.*` 命名空间隔离、质量导向创作自由与 `new_expensive_resources_during_cast == 0` 口径 |
| [**registry_v2.csv**](registry_v2.csv) | **机读 100 项艺术能力投资单元台账（`A16 / B15 / C36 / D14 / E19`）** | 含 `canonical_id / sub_atoms / accepts_state_kind / produces_visual_kind / visual_lanes / tri-readouts` 与双轨状态字段 |
| [**corpus_coverage_matrix.md**](corpus_coverage_matrix.md) | **覆盖规划与 `L1+L2` 契约验证矩阵（52 词 × 47 题 × 21 DAG × 6 盲测）** | 明确区分 `L1+L2`（当前已通过机检）与 `L3/L4`（待实机与审美签字） |
| [**corpus_coverage_v2.json**](corpus_coverage_v2.json) | **机读 `L1+L2` 覆盖规划与反事实保真数据** | 逐题保留 `corpus_v1.json` 原始预期与反事实变更，零相容性错位 |
| [**execution_roadmap.md**](execution_roadmap.md) | **收束版分期路线图（`P0a → P0b → P0c → P0d → GS1–GS4`）** | 8 模块并发改造清单、`GS1-WL` 增量固体分工、`P0-T01..T09` 与 `G01–G16` 门禁 |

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
2. `lexicon_v1.json` 全部 **52** 个词元 `100%` 映射；
3. `corpus_v1.json` 全部 **47** 题、`admitted_dags/` 全部 **21** 份 DAG 与 **6** 个未见盲测 `U01–U06` 达到 **`L1 + L2` 零错配**（A/B/C/D 相容性、子原子期别与原始反事实逐字保真 100% 校验）；
4. 蓝图、覆盖矩阵与 `execution_roadmap.md` 的 `P1_CORPUS_SPELLS` 及 `P0a–P0d` / `P0-T01..T09` 严格同步。
