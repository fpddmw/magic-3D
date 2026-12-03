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
| [`game/art_kit/`](../../game/art_kit/spells/spell_stage.gd) | 三轴池化舞台 `SpellStage`、`SpellReadoutBus`、16 路预热 `spell_audio_player`、`DslSpellAdapter`、`F01–F16 / H01–H07 / atoms_v0_4` 资产族 | 艺术兑现只读消费层（严禁在表现配置中暗写物理预算） |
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
2. **Step 4B 运行时唯一入口**：`CourtyardSlice` 与 `SpellBench` 各在场景初始化时装配一个 `HallWorld`、一个可复用的 `DAGProcessRunner` 和一个预热的 `SpellStage`。`CourtyardWorkbench` 的施法按钮调用所挂载中庭的同一个入口。各次施法提交原始 `magic_dag_v0_5` 准入文档和场景位置绑定，经 `DslSpellAdapter.cast_admitted()` 执行。动画节拍通过 `notify_beat()` 进入执行器，维持松手和中断分别调用 `request_release()`、`cancel()`。
3. **三轴表现装配**：介质外观、载体形态、生命周期反馈由同一准入 DAG 确定。`SpellReadoutBus` 转发并冻结世界快照，舞台由 `published` 与 `advance(dt)` 推进。初始化预热 40 个载体槽、166 个效果槽与 16 路已有 WAV 的 3D 音频，F11 水线冰盖共享带八个变形目标的单位网格。压缩的辐射与红移读数驱动场景灯光和 S14 混音，退场后低通连续恢复。施法分配断言覆盖对象池增长与冰盖重烘焙。
4. **场景所有权**：中庭辅助脚本只登记水池、普通物件、魔力账户与交互靶，按已结算回执更新水面和骑士反馈。原生碎片通过 `HallWorld.shard_surface_hook` 接入材质。旧的三个 ArtLab 执行脚本与法术 `.tres` 已移除，`f03 / b1 / j08 / t3` 仅映射到准入 DAG ID。
5. **贴图与烘焙管线**：100 张生产纹理通过 VRAM 压缩与 mipmap 审计。`capture_courtyard_stage2a.gd` 与 `profile_courtyard_casts.gd` 可分别验证抓帧输入和计时输入。原生画质和帧时需要 Metal 运行采样。

Step 4B 无头门禁覆盖七种介质与七种载体。复用矩阵 `61/61`，池容量验证 `54/54`，中庭武库 `42/42`，中庭集成 `26/26`。600 个连续采样中，红移低通从 20 kHz 降到 480 Hz 并在退场后恢复。当前中庭 B1 样本结算了三条投射回执，落地碎石的测得位移约 6.1 mm。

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

# 4. 单路径演出与中庭集成门禁
for s in \
  art_kit/spells/verify_readout_pools \
  art_lab/spell_bench/verify_orthogonal_atom_reuse \
  art_lab/spell_bench/verify_spell_atoms \
  art_lab/spell_bench/verify_sustained_matrix \
  art_lab/spell_bench/verify_transition_continuity \
  art_lab/spell_bench/verify_spell_bench \
  art_lab/courtyard_slice/verify_courtyard_comminution \
  art_lab/courtyard_slice/verify_courtyard_v0_4_arsenal \
  art_lab/courtyard_slice/verify_courtyard_slice; do
  "$GODOT" --headless --verbose --path game --fixed-fps 60 --audio-driver Dummy --script "res://$s.gd" || exit 1
done

# 5. 原生抓帧与性能取证
"$GODOT" --path game --verbose --rendering-method forward_plus --rendering-driver metal --disable-vsync --max-fps 0 --resolution 1920x1080 --position 0,0 --audio-driver Dummy --script res://art_lab/courtyard_slice/capture_courtyard_stage2a.gd
"$GODOT" --path game --verbose --rendering-method forward_plus --rendering-driver metal --disable-vsync --max-fps 0 --resolution 1920x1080 --position 0,0 --audio-driver Dummy --script res://art_lab/courtyard_slice/profile_courtyard_casts.gd
```

---

## 四、后续四大工程施工契约（清晰接力起点）

从当前干净基座出发，后续工作从 Contract 1 的单路径基座进入交互与实机验收。

1. **Contract 1 · `v0.5` 端到端唯一协议焊合（Milestone 2 收官）**
   - **Step 4B 基座**：已接通 `magic_dag_v0_5 → DslSpellAdapter.cast_admitted → DAGProcessRunner → SpellReadoutBus → SpellStage`。程序化演武与中庭共用准入文档、生命周期和世界回执。后续实机验收使用上述 Metal 抓帧与计时入口。

2. **Contract 2 · 游戏内 `ClauseLinker`、`Q` 调弦面板与锚珠二次接力（Milestone 3 可玩闭环）**
   - **施工目标**：在 Godot 侧实现零 LLM、纯确定性的 `ClauseLinker`（校验端口兼容性、禁止未研究的新 `{A, B}` 共同组织、全量再准入）；补齐战前 `1–4` 快捷栏绑定 UI、战中 **`Q` 键可逆时间膨胀调弦面板**，以及标定/投掷锚珠 `Knot` 或点选场上现存浮石/法术关系句柄的二次接力实战操作。

3. **Contract 3 · 研究期真实 LLM `AltarService` 与北坛共振星图（Milestone 4）**
   - **施工目标**：接入受 `altar_service_harness.py` 约束的真实大模型语义转译服务（严禁在战斗期触发），并在礼拜堂北祭坛实装双字词铭选盘、三类表层连线（`CoGroup / DirectedRel / CausalChain`）、玩家意向输入与候选 `LearnedClause` 显式学习界面。

4. **Contract 4 · 接力视觉可读性套件与 M6 尖峰帧消融（垂直切片终验签字）**
   - **施工目标**：制作锚珠（`Knot`）、外术控制脉息（`H06 / F13`）、寄托刻度（`F16`）与承载临界裂纹（`X13`）视觉表现，按需补充 `F02 / F05 / H05` 母体；彻底压平中庭初次压缩/多碎片入场的 `64 ms` 长帧尖峰，使桌面聚焦态 1080p `P95 ≤ 16.6 ms`，最终由用户实机体验并签字验收。
