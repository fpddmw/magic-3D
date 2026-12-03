# `v0.5` 工程基座与下一阶段交接总纲（Engineering Foundation）

> 状态：**基线已对齐、全量验证可复现**｜定位：**后续工程研发、端到端焊合、交互 UI 与性能收官的唯一技术交接入口**  
> 关联规范：[魔法语言学与可编译构筑规范（`v0.5`）](magic_language_and_compilation_spec.md) · [Milestone 1 词库与语料规范](lexicon_and_corpus_v1.md) · [视觉风格与垂直切片规范 v0（`v0.4`）](../v0.4/visual_style_spec_v0.md)

---

## 一、仓库目录所有权与权威边界矩阵

所有并行研发与 Gate 收敛通道严格按以下目录边界分工，禁止跨区修改或触碰冻结资产：

| 目录 / 路径 | 权威角色与当前定位 | 改动权限与并发边界 |
|---|---|---|
| [`docs/v0.5/`](README.md) | `v0.5` 魔法语言、编译规范、Milestone 1 词库/语料与工程基座总纲 | 主设计文档与交接基座；重要修改须随基线提交同步 |
| [`docs/v0.4/`](../v0.4/visual_style_spec_v0.md) | 礼拜堂中庭 2.5D 垂直切片视觉、镜头、照明、材质与 M6 帧时/显存门禁 | 视觉呈现唯一总规范；审美最终签字归属用户 |
| [`docs/v0.3/`](../v0.3/魔法形而上学.md) · [`tools/magic_dsl_v0_3/`](../../tools/magic_dsl_v0_3/admission.py) | `v0.3` 形而上学、符文契约、6 面 DSL schema 与非线性 `tariff` 底座 | **完全冻结参考底座（0 diff 守卫）**；不得破坏 `v0.3` 既有契约与 `test_magic_v03.py` |
| [`game/data/magic_v0_3/trials/aim_transfer/`](../../game/data/magic_v0_3/trials/aim_transfer/admitted.json) | 受保护本地试验产物（`admitted.json / provenance.json / record.json`） | **严禁暂存、提交、改动或删除** |
| [`tools/magic_dsl_v0_5/`](../../tools/magic_dsl_v0_5/README.md) · [`game/data/magic_v0_5/`](../../game/data/magic_v0_5/language/lexicon_v1.json) | `v0.5` 离线编译器、`ClauseLinker`、DAG 导出器、52 词双层词库、47 题语料、法坛离线契约台与 5 份准入 DAG 样例 | 离线语言/编译专属通道（纯 Python CPU） |
| [`game/world_law/`](../../game/world_law/world_ledger.gd) | 稀疏四账本（`WorldRecord / EffectRecord / RelationRecord / AccountRecord`）+ 世代号与句柄托管、物理代理（纯重力 `selector`、压缩、非网格断裂、热相变、承重）、`DAGProcessRunner` | 共享世界物理与运行时执行专属通道（严格单结算者、0 mg 守恒、禁止法术名分支） |
| [`game/runtime/`](../../game/runtime/courtyard_actors/courtyard_mage.gd) | 法师三档施法/持续引导/240Hz 披风受风、石甲骑士受创与 `poise_break`、`solid_template` 断裂组装 | 运行时角色主时钟与节拍触发层（绝不反写物理结算） |
| [`game/art_kit/`](../../game/art_kit/spells/spell_stage.gd) | 8 层只读舞台 `SpellStage`、`SpellReadoutBus`、零泄漏 3 段音频 `spell_audio_player`、去扁平化 `DslSpellAdapter`、`F01–F16 / H01–H07 / atoms_v0_4` 资产族 | 艺术兑现只读消费层（严禁在表现配置中暗写物理预算） |
| [`game/art_lab/`](../../game/art_lab/courtyard_slice/courtyard_slice_stage.gd) | `CourtyardSlice` 可玩中庭、`CourtyardWorkbench` 实景调参台，及 `ActorBench / SpellBench / KitBench / LightingBench / wa_b1 / wa_b2 / wa_s7` | 场景装配、互动演武与专项验真台专属通道 |
| [`docs/art_assets/evidence/`](../art_assets/evidence/courtyard_slice/README.md) | 仅存可读对比图、JSON 审计报告与 Markdown 证据摘要（大体积原始抓帧压缩包归档至本地 `.local/archived_diagnostics/`） | 由唯一串行 `Gate` 线程统一归档与白名单提交 |

---

## 二、当前基座已建成与已验真的核心能力

### A. `v0.5` Milestone 1（语言定型）与 Milestone 2/3 离线/世界基座
1. **双层自然中文词铭与 47 题语料**：定稿 `lexicon_v1.json`（7 大语义域、**30 始源词 + 22 研究派生词 = 52 词**，具完整非循环 `derived_from` 谱系）与 `corpus_v1.json`（`J01–J20`、`T01–T18`、`A01–A09` 共 47 题自然中文意向与反事实）；`corpus_validator.py` 与 `altar_service_harness.py` 守住玩家显式对象/机制约束。
2. **`v0.5` 确定性编译器与 `ClauseLinker`（`tools/magic_dsl_v0_5/`）**：
   - `LearnedClause` 显式提出 + 独立性校验 + 双边界（`semantic_boundary / execution_boundary`）+ 规范化哈希去重；
   - `ClauseLinker` 支持因果链、声明修饰槽位（`追随 / 岩石`）、独立并行与场内活体句柄/锚珠 `Knot` 二次接力，**拒绝未研究的新 `{A, B}` 共同组织**，全量走 `v0.3` 6 面再准入与非线性 `tariff`（零 10% 临时税）；
   - `exporter.py` 已产出并校验 5 份 `magic_dag_v0_5` 样例（Python `v0.5` **`38/38`**、`v0.3` **`16/16`**）。
3. **共享世界 `DAGProcessRunner`、`WorldLedger` 托管与代理债务清偿（`game/world_law/`）**：
   - `pure_gravity_well_proxy.gd` 将纯重力牵引/悬浮从 `AnomalyWellProxy` 压缩粉碎级联中拆出，落实 `selector`（`rock` 限定不拉金属/木头/角色，`17/17`）；
   - `dag_process_runner.gd` + `world_ledger.gd` 落地多节点 DAG 调度、实体世代号（generation）存活与控制权交接校验、句柄引用计数、原子扣费及断蓝/失控下游中止；无头 Jolt 已跑通三规律串联（牵引→悬浮→追随锚珠投射）与场上活体接管（`v0_5_dag_runner.gd` **`41/41`**，质量误差 `0 mg`）；
   - `shard_partitioner.gd` 落地非网格固体局部崩裂 rollout（`S7 56/56`、`S11 18/18`）。

### B. `v0.4` 礼拜堂垂直切片、演出与资产基座
1. **角色与 240 Hz 物理衣摆接入中庭**：`courtyard_mage.gd` / `stone_knight.gd` / `courtyard_slice_stage.gd` 已接通 `T1/T2/T3` 施法、持续引导（`channel_loop → release / interrupted`）、骑士重失衡 `poise_break` 与 `F03/T3` 法术风场驱动披风（`ActorBench` 侧风/引导 Metal P95 `6.37 ms` @ `289.69 MiB`）。
2. **法术三段真音效与零泄漏隔离**：`spell_audio_player.gd` + `S14` 总线播放已有 `.wav`（`draw / impact / tail`），且经 `--verbose` 验证无头武库（`25/25`）与原生 1080p Metal 穿行（`65/65`）退出均为 **0 脚本/着色器错误、0 实例残留、0 资源未释放**。
3. **`DslSpellAdapter` 债务清偿与旧链路兼容隔离**：废除 `commit_release` 扁平化与硬编码 `14000 N·s` 自报价；确立 `cast_admitted` 正式准入路径（拒绝 `SpellPresentationSpec` 物理越权），并将中庭旧 `cast_dsl()` 演示收敛到 SHA-256 校验过的 `v0.3` 目录 + `tariff.json` 折算（无头 `atoms-proof 43/43`、Metal `56/56`）。
4. **全仓贴图与烘焙管线合规**：100 张生产纹理 100% 启用 VRAM 压缩与 mipmap（`audit_slice_imports.py` 0 违规）。

---

## 三、基线回归校验标准指令（复现入口）

> 说明：Python 套件依赖 `jsonschema`（见 `tools/magic_dsl_v0_3/requirements.txt`）；若系统 `python3` 未装该包，请启用已安装依赖的虚拟环境解释器 `$PY`。

```sh
# 1. Python v0.5 语言、编译器与 v0.3 回归
"$PY" -B -m tools.magic_dsl_v0_5.corpus_validator
"$PY" -B -m tools.magic_dsl_v0_5.altar_service_harness
"$PY" -B -m tools.magic_dsl_v0_5.exporter --check
"$PY" -B -m unittest discover -s tools/magic_dsl_v0_5
PYTHONDONTWRITEBYTECODE=1 "$PY" -B -m unittest discover -s tests -p 'test_magic_v03.py'

# 2. Godot 导入与贴图审计
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot
"$GODOT" --headless --path game --import
python3 tools/asset_pipeline/audit_slice_imports.py --scope game

# 3. CPU 无头 WorldLaw & DAG Runner 回归
for s in batch0 batch1 batch2_thermal batch2_support s7_structural_detachment s11_solid_fracture_rollout gravity_selector_boundaries v0_5_dag_runner; do
  "$GODOT" --headless --path game --fixed-fps 60 --audio-driver Dummy --script "res://world_law/tests/$s.gd"
done

# 4. 演出、中庭无头与原生 1080p Metal 回归
"$GODOT" --headless --path game --fixed-fps 60 --audio-driver Dummy --script res://runtime/courtyard_actors/test_courtyard_actors.gd
"$GODOT" --headless --path game --fixed-fps 60 --audio-driver Dummy --script res://art_lab/spell_bench/verify_spell_bench.gd
"$GODOT" --headless --path game --fixed-fps 60 --audio-driver Dummy --script res://art_lab/spell_bench/verify_spell_atoms.gd
"$GODOT" --headless --verbose --path game --fixed-fps 60 --audio-driver Dummy --script res://art_lab/courtyard_slice/verify_courtyard_v0_4_arsenal.gd
"$GODOT" --path game --verbose --rendering-method forward_plus --rendering-driver metal --disable-vsync --max-fps 0 --resolution 1920x1080 --position 0,0 --audio-driver Dummy --script res://art_lab/courtyard_slice/verify_courtyard_slice.gd -- metal-walkthrough
"$GODOT" --path game --rendering-method forward_plus --rendering-driver metal --disable-vsync --max-fps 0 --resolution 1920x1080 --position 0,0 --audio-driver Dummy --script res://art_lab/courtyard_slice/verify_courtyard_slice.gd -- atoms-proof
```

---

## 四、后续四大工程施工契约（清晰接力起点）

从当前干净基座出发，后续工作按以下四份契约依次推进（契约 1 与契约 2 可由正交通道严格按目录并发推进）：

1. **Contract 1 · `v0.5` 端到端唯一协议焊合（Milestone 2 收官）**
   - **当前断口**：`tools/magic_dsl_v0_5/exporter.py` 输出的 `magic_dag_v0_5` 扁平包、`DslSpellAdapter.execution_descriptor`（`recipe + budget_envelope`）与 `DAGProcessRunner._parse`（`admission_recipe + rules + quote`）三方字段格式尚不统一；`DAGProcessRunner` 动作适配器目前仅接入重力/投射与构形，尚未挂载冻结、机械承载、分段锋面、热工与传导。
   - **施工目标**：锁定唯一规范化的 `magic_dag_v0_5` 运行时协议；补齐 `WorldLaw` 既有能力到 `DAGProcessRunner` 的适配；打通 `Python 导出 JSON → DslSpellAdapter.cast_admitted → DAGProcessRunner → SpellReadoutBus → SpellStage` 在中庭实机释放。

2. **Contract 2 · 游戏内 `ClauseLinker`、`Q` 调弦面板与锚珠二次接力（Milestone 3 可玩闭环）**
   - **施工目标**：在 Godot 侧实现零 LLM、纯确定性的 `ClauseLinker`（校验端口兼容性、禁止未研究的新 `{A, B}` 共同组织、全量再准入）；补齐战前 `1–4` 快捷栏绑定 UI、战中 **`Q` 键可逆时间膨胀调弦面板**，以及标定/投掷锚珠 `Knot` 或点选场上现存浮石/法术关系句柄的二次接力实战操作。

3. **Contract 3 · 研究期真实 LLM `AltarService` 与北坛共振星图（Milestone 4）**
   - **施工目标**：接入受 `altar_service_harness.py` 约束的真实大模型语义转译服务（严禁在战斗期触发），并在礼拜堂北祭坛实装双字词铭选盘、三类表层连线（`CoGroup / DirectedRel / CausalChain`）、玩家意向输入与候选 `LearnedClause` 显式学习界面。

4. **Contract 4 · 接力视觉可读性套件与 M6 尖峰帧消融（垂直切片终验签字）**
   - **施工目标**：制作锚珠（`Knot`）、外术控制脉息（`H06 / F13`）、寄托刻度（`F16`）与承载临界裂纹（`X13`）视觉表现，按需补充 `F02 / F05 / H05` 母体；彻底压平中庭初次压缩/多碎片入场的 `64 ms` 长帧尖峰，使桌面聚焦态 1080p `P95 ≤ 16.6 ms`，最终由用户实机体验并签字验收。
