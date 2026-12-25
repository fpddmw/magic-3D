# v0.5 · 工程基座与交接

[语言与编译规范](magic_language_and_compilation_spec.md) · [项目主线](../art_assets/v2/execution_roadmap.md) · [物质与世界响应](../art_assets/v2/matter_foundation.md) · [运行入口](../../game/README.md)

## 先区分三条证据

- **语义研究与离线编译。** 离线候选、链接器、准入与导出可核对已声明的操作。契约样本不证明真实 LLM 能稳定解释新意图，也不证明游戏内已有编辑器。
- **常规 DAG 与物质过程。** [常规图](../../game/data/magic_v0_5/admitted_dags)和[物质检视图](../../game/data/magic_v0_5/flow/admitted)分开统计。前者有中庭预设入口，后者由工坊绑定现场与受控物质域。共用准入和执行原则，不能假定两边可直接互换。物质图仍须按 [flow.1](flow_contract.md)、[flow.2 与 flow.3](material_processes.md#organize-boundary) 和[换热扩展](thermal_interfaces.md)核对版本、账户权限和宿主。
- **游戏与表现。** 运行时执行一份既有准入文档，只能证明这条输入路径。工坊明确给定的初态、操作、供给权、机位和重放都不属于玩家语义。世界更新、工坊可见、正式机位可读和玩家会用分别验收。

<a id="organization-delivery"></a>
### 形式与结构编排的交接

[已有组织子集](material_processes.md#organize-boundary)目前仅支持受限的 `0.5.flow.3`（同锚准备与单次 `coil_snap` 后继），`0.5.flow.2` 仅覆盖水/冰材料过程。面向全魔法的新一代架构原则与讨论稿见[架构总纲](../art_assets/v2/generative_presentation.md#work)；具体 DSL 扩展方案待架构定版后单开设计，版本占位与工坊手势均不代表接口已交付。

| 一次构筑经过的地方 | 必须得到的证据 |
|---|---|
| 已学条款与 ClauseLinker | 原用途、双边界与可调槽仍在。改局部名不改行为。只改变嵌套位置能改变合法动作的起止和参与者 |
| 离线准入、导出与 Godot 再准入 | 重建同一拓扑、父子槽、端口、版本、最大展开、控制数与费用。旧版保真，篡改作用、时窗、绑定或价款可定位拒绝 |
| 现有 LiveCast、DAGProcessRunner、WorldLedger 与物质域 | 合法事件只消费一次。照同一步事实限制作用，追到真实受体与剩余份额。授权区、支撑和目标分开，改阵不重开提交 |
| 现有读数、表现计划与绘制者 | 原路径画实物，已准入宿主承接图形。相同回执换视觉后，费用、接触、身份与世界步不变。关闭工坊专用提示仍可见 |

**换一层再追一遍。** 保留同一份构筑，分别换相容的用途、父槽或输入性状，追到实际消费处。真实目标、窗口、控制权与作用变化要重新全图准入。仅改变有效宿主内的画法，核实没有新增世界作用。拿走验收程序提供的初态与操作记录后，原结构仍能从普通入口装配。只见两段片相似，不能证明共用实现。介质重建和着色失真回本域维护，不增加组织节点。

新组合按[主线停点](../art_assets/v2/execution_roadmap.md#subject-work)分批以跨介质实机验证，不能一次宣称全部到位。工坊可提供现场和输入，正式装备、动作、目标机与玩家试验各自记证据。新组合不得另开执行图、结算时钟或跨库总脚本。

## 一、仓库目录所有权与权威边界矩阵

所有并行研发与 Gate 收敛通道严格按以下目录边界分工，禁止跨区修改或触碰冻结资产：

| 目录 / 路径 | 权威角色与当前定位 | 改动权限与并发边界 |
|---|---|---|
| [`docs/v0.5/`](README.md) | `v0.5` 魔法语言、编译规范、Milestone 1 词库/语料与工程基座总纲 | 主设计文档与交接基座；重要修改须随基线提交同步 |
| [`docs/v0.4/`](../v0.4/visual_style_spec_v0.md) | 礼拜堂中庭 2.5D 垂直切片视觉、镜头、照明、材质与 M6 帧时/显存门禁 | 视觉呈现唯一总规范；审美最终签字归属用户 |
| [`docs/v0.3/`](../v0.3/魔法形而上学.md) · [`tools/magic_dsl_v0_3/`](../../tools/magic_dsl_v0_3/admission.py) | `v0.3` 形而上学、符文契约、6 面 DSL schema 与非线性 `tariff` 底座 | **完全冻结参考底座（0 diff 守卫）**；不得破坏 `v0.3` 既有契约与 `test_magic_v03.py` |
| `game/data/magic_v0_3/trials/aim_transfer/` | 受保护的本地试验产物 `admitted.json / provenance.json / record.json` | 严禁暂存、提交、改动或删除 |
| [`tools/magic_dsl_v0_5/`](../../tools/magic_dsl_v0_5/README.md) · [`game/data/magic_v0_5/`](../../game/data/magic_v0_5/language/lexicon_v1.json) | `v0.5` 离线编译器、`ClauseLinker`、DAG 导出器、52 词双层词库、47 题语料、法坛离线契约台与 常规及物质准入样例 | 离线语言/编译专属通道（纯 Python CPU） |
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
| [离线链接](../../tools/magic_dsl_v0_5/linker.py) 与[导出](../../tools/magic_dsl_v0_5/exporter.py) | `LearnedClause` 独立性、边界、候选装配、再准入与确定性导出。常规 DAG 与物质图分开存放 | 不能在战斗中发明未研究的共同组织。研究候选与可直接施放的完整文档要分开记录 |
| [执行器](../../game/world_law/dag_process_runner.gd) 与[账本](../../game/world_law/world_ledger.gd) | 多节点调度、扣费、选择器、实体地址与托管。重力、压缩、材料作用与断裂由世界负责 | 账本持有世代不等于每个表现包都能追踪到同一件实物。核对 `publish_body_custody` 的逐体关联 |
| [中庭会话](../../game/art_lab/admitted_spell_session.gd) | 预热执行器池，按预设 ID 读取准入文档，使用同一套世界和舞台 | 12 个快捷测试位与可读取的 DAG 总量不同。场景目标覆盖和实时锚珠须分别验证 |
| [读数与表现](../../game/art_kit/stage/spell_readout_presenter.gd) | 在途水流、原位相变、固体交接有各自的消费路径 | 短缺口插值、流体转实体、支点与受载还需从玩家视角验证。详见[结构与托管](../art_assets/v2/structure_and_custody.md) |

### 接口复核方法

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

## 四、Contract 1–4 工程范围与原验收目标

四项合同用于定位责任与验收。下方 Step 4B 是既有入口，其余施工目标保留原案。按[主线计划](../art_assets/v2/execution_roadmap.md)决定何时恢复，不能按编号直接开工。旧数据和尖峰记录不代表当前性能。

1. **Contract 1 · `v0.5` 端到端唯一协议焊合（Milestone 2 收官）**
   - **Step 4B 基座**：已接通 `magic_dag_v0_5 → DslSpellAdapter.cast_admitted → DAGProcessRunner → SpellReadoutBus → SpellStage`。中庭读取准入文档、生命周期和世界回执。后续实机验收使用第三节取证办法。

2. **Contract 2 · 游戏内 `ClauseLinker`、`Q` 调弦面板与锚珠二次接力（Milestone 3 可玩闭环）**
   - **施工目标**：在 Godot 侧实现零 LLM、纯确定性的 `ClauseLinker`（校验端口兼容性、禁止未研究的新 `{A, B}` 共同组织、全量再准入）；补齐战前 `1–4` 快捷栏绑定 UI、战中 **`Q` 键可逆时间膨胀调弦面板**，以及标定/投掷锚珠 `Knot` 或点选场上现存浮石/法术关系句柄的二次接力实战操作。

3. **Contract 3 · 研究期真实 LLM `AltarService` 与北坛共振星图（Milestone 4）**
   - **施工目标**：接入受 `altar_service_harness.py` 约束的真实大模型语义转译服务（严禁在战斗期触发），并在礼拜堂北祭坛实装双字词铭选盘、三类表层连线（`CoGroup / DirectedRel / CausalChain`）、玩家意向输入与候选 `LearnedClause` 显式学习界面。

4. **Contract 4 · 接力视觉可读性套件与 M6 尖峰帧消融（垂直切片终验签字）**
   - **施工目标**：制作锚珠（`Knot`）、外术控制脉息（`H06 / F13`）、寄托刻度（`F16`）与承载临界裂纹（`X13`）视觉表现，按需补充 `F02 / F05 / H05` 母体；彻底压平中庭初次压缩/多碎片入场的 `64 ms` 长帧尖峰，使桌面聚焦态 1080p `P95 ≤ 16.6 ms`，最终由用户实机体验并签字验收。
