# Magic 3D · 原子化魔法演出工程体系 `v2.0`（唯一权威设计入口）

> 状态：**第一性原理定稿候选基线（已完成 100 项资产定义、52 词 × 47 题 × 21 准入 DAG 全量映射与分期工程规划；待审定后按 `P0` 启动实施）**  
> 依赖基线：`feat/world-assembly-0.1 @ a6cd63a5370931c3b07a650974028b172de34f54`

---

## 导航总览

| 文档 / 数据文件 | 定位与阅读对象 | 机检 / 权威角色 |
|---|---|---|
| [**atomic_presentation_blueprint.md**](atomic_presentation_blueprint.md) | **总规范（架构、本体论、五库定义、制作工艺 SOP、`Atomic Studio`、M6 预算）** | 替代早期分散构想，确立**现象本位生命周期 + 100 项五库正交体系 + 防程序员美术铁律** |
| [**registry_v2.csv**](registry_v2.csv) | **机读 100 项原子资产台账（`A16 / B15 / C36 / D14 / E19`）** | 全仓唯一资产 ID、分期、黄金样板批次、空间域、只读读数与反事实验收契约源 |
| [**corpus_coverage_matrix.md**](corpus_coverage_matrix.md) | **52 词 × 47 题自然语料 × 21 准入 DAG × 6 陌生意向全覆盖证明** | 用逐词、逐题、逐 DAG 的原子组合链与反事实响应，从第一性原理证明体系覆蓋完备性 |
| [**corpus_coverage_v2.json**](corpus_coverage_v2.json) | **机读覆蓋率与反事实映射数据** | 与 `lexicon_v1.json` / `corpus_v1.json` / `admitted_dags/*.json` 逐条交叉校验 |
| [**execution_roadmap.md**](execution_roadmap.md) | **工程施工路线图（`P0 → GS1–GS4 黄金样板 → P1–P3`）** | 精确指向 `a6cd63a` 改造文件与行段、旧资产迁移对照与 `G01–G16` 禁用清单 |

---

## 快速校验命令（只读机检一致性）

```sh
python3 -B tools/asset_pipeline/validate_atomic_blueprint_v2.py
```

该校验脚本强制断言：
1. `registry_v2.csv` 精确包含 **100** 个唯一制作与验收单位（`A16/B15/C36/D14/E19`，`P1=45 / P2=43 / P3=12`）；
2. `lexicon_v1.json` 全部 **52** 个双层词铭 `100%` 落入合法原子组合；
3. `corpus_v1.json` 全部 **47** 道自然语料题（`J01–J20 / T01–T18 / A01–A09`）与 `admitted_dags/` 全部 **21** 份准入 DAG `100%` 拥有完整 `A–E` 规划与反事实闭环，且阶段计算与引用的原子最高期别严格一致；
4. Markdown 全表与 CSV / JSON 原生数据 `1:1` 零漂移。
