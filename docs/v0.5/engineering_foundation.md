# `v0.5` 工程基座与下一阶段交接总纲（Engineering Foundation）

> [液体阶段交接](../art_assets/v2/liquid_handoff.md) · [3C 借雨与造雨](../art_assets/v2/flow_precipitation.md) · [实机与同机位对照](../art_assets/evidence/flow_precipitation/README.md) · [逐件指纹](../art_assets/v2/precipitation_delivery.csv) · [六项基座](../art_assets/v2/flow_resolution.md)。下一步先定义可跟踪的物质子集，再验证局部相变和支撑。自由水幕仍待后续。

> 2026-12-13 补充 · [液体受力与运行期端口](flow_contract.md)。F10 使用明确研究的 17 条条款、11 份组装及可选自选图。单入口沿用 `DslSpellAdapter.cast_admitted`，宿主手动同步 runner 与液体步。已有 DAG 口径及中庭热键保持不变。第二批仅见[生产单](../art_assets/v2/flow_constraints.md)。

> 2026-12-12 工作区交接　现状以磁盘入口、导出清单和可读代码为准。此前的基准与专项验收留作历史记录，随 `d82cbb1` 撤下的脚本不再列作可执行命令。
> 关联规范：[魔法语言学与可编译构筑规范（`v0.5`）](magic_language_and_compilation_spec.md) · [Milestone 1 词库与语料规范](lexicon_and_corpus_v1.md) · [视觉风格与垂直切片规范 v0（`v0.4`）](../v0.4/visual_style_spec_v0.md)

---

## 一、仓库目录所有权与权威边界矩阵

所有并行研发与 Gate 收敛通道严格按以下目录边界分工，禁止跨区修改或触碰冻结资产：

| 目录 / 路径 | 权威角色与当前定位 | 改动权限与并发边界 |
|---|---|---|
| [`docs/v0.5/`](README.md) | `v0.5` 魔法语言、编译规范、Milestone 1 词库/语料与工程基座总纲 | 主设计文档与交接基座；重要修改须随基线提交同步 |
| [`docs/v0.4/`](../v0.4/visual_style_spec_v0.md) | 礼拜堂中庭 2.5D 垂直切片视觉、镜头、照明、材质与 M6 帧时/显存门禁 | 视觉呈现唯一总规范；审美最终签字归属用户 |
| [`docs/v0.3/`](../v0.3/魔法形而上学.md) · [`tools/magic_dsl_v0_3/`](../../tools/magic_dsl_v0_3/admission.py) | `v0.3` 形而上学、符文契约、6 面 DSL schema 与非线性 `tariff` 底座 | **完全冻结参考底座（0 diff 守卫）**；不得破坏 `v0.3` 既有契约与 `test_magic_v03.py` |
| `game/data/magic_v0_3/trials/aim_transfer/` | 受保护的本地试验产物 `admitted.json / provenance.json / record.json` | 严禁暂存、提交、改动或删除 |
| [`tools/magic_dsl_v0_5/`](../../tools/magic_dsl_v0_5/README.md) · [`game/data/magic_v0_5/`](../../game/data/magic_v0_5/language/lexicon_v1.json) | `v0.5` 离线编译器、`ClauseLinker`、DAG 导出器、52 词双层词库、47 题语料、法坛离线契约台与 29 份准入 DAG 样例 | 离线语言/编译专属通道（纯 Python CPU） |
| [`game/world_law/`](../../game/world_law/world_ledger.gd) | 稀疏四账本（`WorldRecord / EffectRecord / RelationRecord / AccountRecord`）+ 世代号与句柄托管、物理代理（纯重力 `selector`、压缩、非网格断裂、热相变、承重）、`DAGProcessRunner` | 共享世界物理与运行时执行专属通道（严格单结算者、0 mg 守恒、禁止法术名分支） |
| [`game/runtime/`](../../game/runtime/courtyard_actors/courtyard_mage.gd) | 法师三档施法/持续引导/240Hz 披风受风、石甲骑士受创与 `poise_break`、`solid_template` 断裂组装 | 运行时角色主时钟与节拍触发层（绝不反写物理结算） |
| [`game/art_kit/`](../../game/art_kit/README.md) | [唯一舞台](../../game/art_kit/stage/spell_stage.gd)、读数总线、适配器、A–E 与建筑 | 只读消费世界状态，按[原子总蓝图](../art_assets/v2/atomic_presentation_blueprint.md)交付 |
| [`game/art_lab/`](../../game/README.md) | 中庭、单原子检视台和[会话入口](../../game/art_lab/admitted_spell_session.gd) | 场景装配、交互与独立检视 |
| [`docs/art_assets/evidence/`](../art_assets/evidence/gs1_ice_v2/README.md) | 现存冰水证据与旧盘点图板。历史记录不能替代当前审美签字 | 仅由 Gate 汇总归档 |

---

## 二、已经具备的能力和待补的交接

| 位置 | 已经具备 | 容易误判的边界 |
|---|---|---|
| [词库和语料](lexicon_and_corpus_v1.md) | 30 个始源词、22 个派生词和 47 题自然语料 | 可以用来比较不同表达。诗句形式、意象与解锁曲线仍待试验 |
| [离线链接](../../tools/magic_dsl_v0_5/linker.py) 与[导出](../../tools/magic_dsl_v0_5/exporter.py) | `LearnedClause` 独立性、边界、候选装配、再准入与确定性导出。磁盘有 29 份 DAG | 不能在战斗中发明未研究的共同组织。研究候选与可直接施放的完整文档要分开记录 |
| [执行器](../../game/world_law/dag_process_runner.gd) 与[账本](../../game/world_law/world_ledger.gd) | 多节点调度、扣费、选择器、实体地址与托管。重力、压缩、材料作用与断裂由世界负责 | 账本持有世代不等于每个表现包都能追踪到同一件实物。核对 `publish_body_custody` 的逐体关联 |
| [中庭会话](../../game/art_lab/admitted_spell_session.gd) | 预热执行器池，按预设 ID 读取准入文档，使用同一套世界和舞台 | 12 个快捷测试位与可读取的 DAG 总量不同。场景目标覆盖和实时锚珠须分别验证 |
| [读数与表现](../../game/art_kit/stage/spell_readout_presenter.gd) | 在途水流、原位相变、固体交接有各自的消费路径 | 短缺口插值、流体转实体、支点与受载还需从玩家视角验证。详见[水冰研究](../art_assets/v2/side_view_water_ice_study.md) |

### 本轮工程优先级

保持 `AdmittedRecipe → DslSpellAdapter.cast_admitted → DAGProcessRunner → WorldLedger / 回执 → SpellReadoutBus → SpellStage`。先用已有数据核对一个局部变化，缺什么再补哪一层。AI、DSL 和计费不得携带镜头、贴图、颜色或播放参数。正式视角仍由 v0.4 规范约束。

| 缺口 | 先找的证据 | 排除的捷径 |
|---|---|---|
| 研究结果进入游戏 | 同一份候选经独立复核、再准入、导出与绑定后，能按原对象限制施放 | 把研究快照当成准入结果 |
| 实体交接 | 撤力、换手、原施法结束和目标销毁后，核对世界地址、世代、归属、速度和质量 | 根据数组顺序或画面距离认领实体 |
| 水冰续接 | 真实流动、壳与芯的差异、短断口、支点消失。分开记录预览、物理与同机位成像 | 预览状态替代世界事件、承重或控制权限 |

## 三、可以从仓库根目录复核的入口

Python 解释器需装有 [jsonschema 依赖](../../tools/magic_dsl_v0_3/requirements.txt)。以下只读校验分别核对语言、导出、覆盖契约和导入设置。

```sh
python3 -B -m tools.magic_dsl_v0_5.corpus_validator
python3 -B -m tools.magic_dsl_v0_5.altar_service_harness
python3 -B -m tools.magic_dsl_v0_5.exporter --check
python3 -B -m unittest discover -s tools/magic_dsl_v0_5
python3 -B -m unittest discover -s tests -p 'test_magic_v03.py'
python3 -B tools/asset_pipeline/validate_atomic_blueprint_v2.py
python3 -B tools/asset_pipeline/audit_slice_imports.py --scope game
```

原生游戏与工坊走[两个实际入口](../../game/README.md)。需要临时世界回归、抓帧和帧时检查时，脚本只在 `/tmp` 使用并及时移除。原生图像按同机位成对保存，标明设备、版本、输入、屏占与曝光。历史中庭的尖峰帧、着色与引导数据可查 `d82cbb1` 的本文件，不能作为本轮测量值。

---

## 四、后续四大工程施工契约（清晰接力起点）

四项合同保留为工程范围。近期先按[演出施工顺序](../art_assets/v2/execution_roadmap.md)验证可见变化与接续。调弦 UI、研究期真模型与正式关卡迁移尚未排入首件工作。

1. **Contract 1 · `v0.5` 端到端唯一协议焊合（Milestone 2 收官）**
   - **Step 4B 基座**：已接通 `magic_dag_v0_5 → DslSpellAdapter.cast_admitted → DAGProcessRunner → SpellReadoutBus → SpellStage`。中庭读取准入文档、生命周期和世界回执。后续实机验收使用第三节取证办法。

2. **Contract 2 · 游戏内 `ClauseLinker`、`Q` 调弦面板与锚珠二次接力（Milestone 3 可玩闭环）**
   - **施工目标**：在 Godot 侧实现零 LLM、纯确定性的 `ClauseLinker`（校验端口兼容性、禁止未研究的新 `{A, B}` 共同组织、全量再准入）；补齐战前 `1–4` 快捷栏绑定 UI、战中 **`Q` 键可逆时间膨胀调弦面板**，以及标定/投掷锚珠 `Knot` 或点选场上现存浮石/法术关系句柄的二次接力实战操作。

3. **Contract 3 · 研究期真实 LLM `AltarService` 与北坛共振星图（Milestone 4）**
   - **施工目标**：接入受 `altar_service_harness.py` 约束的真实大模型语义转译服务（严禁在战斗期触发），并在礼拜堂北祭坛实装双字词铭选盘、三类表层连线（`CoGroup / DirectedRel / CausalChain`）、玩家意向输入与候选 `LearnedClause` 显式学习界面。

4. **Contract 4 · 接力视觉可读性套件与 M6 尖峰帧消融（垂直切片终验签字）**
   - **施工目标**：制作锚珠（`Knot`）、外术控制脉息（`H06 / F13`）、寄托刻度（`F16`）与承载临界裂纹（`X13`）视觉表现，按需补充 `F02 / F05 / H05` 母体；彻底压平中庭初次压缩/多碎片入场的 `64 ms` 长帧尖峰，使桌面聚焦态 1080p `P95 ≤ 16.6 ms`，最终由用户实机体验并签字验收。
