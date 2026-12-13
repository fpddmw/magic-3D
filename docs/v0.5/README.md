# Magic 3D · `v0.5` 规范总览与版本索引

[2026-12-13 · 液体组合契约](flow_contract.md)　`FlowHandle` 分开表达存量取用、在途截取、显式创生与已有液体受力。沿用离线组合、整图准入、世界账本和呈现读数。[F10 供给与出口](../art_assets/v2/flow_supply.md) · [雨区与交接](../art_assets/v2/flow_precipitation.md) · [液体阶段交接](../art_assets/v2/liquid_handoff.md)

> 2026-12-12　词库、语料、离线链接和世界执行已有基座。近期优先验证[原子演出与接续](../art_assets/v2/README.md)。诗性语言研究沿用整句意向、玩家指代与确定性准入的分层。战中调弦、真实模型接入和横版正式切片仍待验证。

[语义原生魔法总纲](world_response_design.md)讨论玩家如何借句、指物、改写关系和决定松手时机。[明渠实验](../art_assets/v2/river_study.md)记录可运行的物质实验。二者仅用于设计与取证，未改变已准入的语言规范。

## 一、核心文档入口

1. **[魔法语言学与可编译构筑规范（`v0.5`）](magic_language_and_compilation_spec.md)** — **当前语言、语义转译、确定性编译与执行演化唯一总规范**。确立“战前备战绑定快捷键为主 + 战中 `Q` 调弦零模型重连为辅”的双循环交互、`五层不同源架构`、`Lexeme → LearnedClause → AdmittedRecipe` 三层知识模型、`ClauseLinker` 能力与禁区、DAG `ProcessRunner` / `WorldLedger` 与四大实施里程碑。
2. **[`v0.5` 工程基座与下一阶段交接总纲](engineering_foundation.md)** — **当前基线总盘点与后续四项工程施工契约（`Contract 1–4`）**。含目录边界、当前代码、待补接口与可复核命令。
3. **[Milestone 1 · 语义域双层词库与 47 题自然语料规范（`lexicon_v1` + `corpus_v1`）](lexicon_and_corpus_v1.md)** — **定稿 52 词双层自然词表（30 始源词 + 22 研究派生词）** 与 47 题自然中文语料（`J01–J20`、`T01–T18`、`A01–A09`）映射规范。
4. **[视觉风格与垂直切片规范 v0（`v0.4`）](../v0.4/visual_style_spec_v0.md)** — **当前视觉渲染、相机、材质与性能门禁唯一总规范**。规定透视斜俯视 2.5D 镜头、明暗对照厚涂风格化、Apple M6 1080p 60 FPS（`≤ 16.6 ms` / 目标 `≤ 14.7 ms` / 显存峰值 `≤ 600 MiB`）与礼拜堂中庭 6 步切片门禁。

## 二、版本演进与权威边界

| 版本 / 目录 | 定位 | 当前状态 |
|---|---|---|
| **`docs/v0.5/`** | 魔法语言、三层知识体系、`ClauseLinker`、DAG 执行与 `AltarService` 演进路线 | **当前规范，实际进度见工程交接** |
| [`docs/v0.4/`](../v0.4/visual_style_spec_v0.md) | 礼拜堂中庭垂直切片视觉风格与物理能力基线（Batch 0–2 封存至 `@ 8dd974a`） | **视觉门禁并行生效**；Batch 3–4 遗留规划已由 `v0.5` Milestone 2–4 承接重构 |
| [`docs/v0.3/`](../v0.3/魔法形而上学.md) | 世界法则形而上学、[符文与编译契约](../v0.3/符文与编译契约.md)、[Magic DSL v0.3](../v0.3/Magic_DSL.md) | **世界法则与稀缺守恒底座冻结保留**；早期“20 枚固定单字词盘/直接拟合词根”候选由 `v0.5` 取代 |
| [`docs/magic_language/`](../magic_language/README.md) | `A/B/C/D` 专项预研与 [38 题测试语料](../magic_language/corpus/README.md) | 历史研究归档；38 题语料在 Milestone 1 中重写为自然中文语料；`A7/C5` 保持降级不回流 |

## 三、`v0.5` 四阶段原计划（按工程交接核对现状）

1. **Milestone 1 · 自然语料与语义域词库**：零引擎改动；以自然、具传承感的中文重述 `J01–J20`、`T01–T18` 与吸引 9 级语料，产出语义域词库 `lexicon_v1` 规格。
2. **Milestone 2 · 技术债务清偿与 `admission v0.5`**：拆分 `AnomalyWellProxy`（纯重力 vs 压缩粉碎）；用真多节点 DAG `ProcessRunner` + `WorldLedger` 替换 `dsl_spell_adapter.gd` 扁平化与硬编码自报价；剥离 `SpellPresentationSpec` 物理越权字段；补齐三阶段对象边界与锚珠（`Knot`）寻址。
3. **Milestone 3 · `LearnedClause + ClauseLinker` 最小闭环**：跑通 3 条核心独立规律（`取得并牵引岩石`、`维持物体悬浮`、`定向投射物体` + `追随`）、战中 `Q` 调弦面板、世界现存句柄二次接力与 6 组严格反事实回归。
4. **Milestone 4 · `AltarService` 真模型转译与中庭实装**：接入法坛研究期真实 LLM 转译与独立性/去重校验，并在礼拜堂中庭实装固定坐标共振星图与锚珠引用，守住 M6 性能红线。
