# 项目协作约定

本仓库开发庄严奇幻废城中的 3D 动作冒险。核心是以规律生成魔法，慢拍动作、艺术编排与共享世界共同使构筑能在游戏中被读懂和利用。

## 当前双轨主线与唯一开工入口

- **魔法语言、编译与执行主线（`v0.5`）**：以 [魔法语言学与可编译构筑规范（`v0.5`）](docs/v0.5/magic_language_and_compilation_spec.md) 与 [v0.5 工程基座与交接总纲](docs/v0.5/engineering_foundation.md)（索引见 [v0.5 总览](docs/v0.5/README.md)）为**魔法系统唯一设计与工程演进入口**。确立以下收束准则（已完成 Milestone 1 双层 52 词自然词铭与 47 题语料定稿、离线 `LearnedClause`/`ClauseLinker` 编译器、纯重力解耦及多节点 `DAGProcessRunner` 底座；后续按工程基座 Contract 1–4 推进端到端焊合与实机 UI）：
  - **交互现实与双循环**：鉴于键盘快捷栏有限而词汇丰富，战斗以**战前侦察环境介质/怪物规律、预配构筑并绑定有限热键（80%+ 主循环）**为主；战中通过走位/掩体腾挪空间后呼出 **`Q` 调弦面板（可逆时间膨胀）**进行**零 LLM、完全确定性**的 `LearnedClause` 重连或未绑定配方调用（20% 次循环）。战斗期严禁任何 LLM 调用。
  - **五层不同源架构**：`玩家语言层`（自然中文、语义域词汇、三种表层结构 `共同组织 / 有向关联 / 因果接续`，禁止单字硬凑与生造伪词）→ `研究期语义转译层`（仅法坛研究期 LLM 理解意向并构思候选，严禁违背玩家明示对象/范围限定）→ `六面 DSL 与确定性准入层`（检查 `selector`、全局约束、非线性 `tariff` 与全量再准入）→ `共享世界执行层`（奥卡姆剃刀仅作用于此；以多节点 `DAG ProcessRunner` + 运行期 `WorldLedger` 托管取代扁平化、自报价预算与特判）→ `艺术兑现层`（只读消费 `SpellReadoutBus` 与回执）。
  - **三层知识递进与确定性链接边界**：`Lexeme（认识词汇）→ LearnedClause（显式提出 + 独立性/去重校验 + 语义/执行双边界）→ AdmittedRecipe（全量再准入与非线性定价，零“10% 临时税”）`。禁止从成品 `RuneContributions` 中盲目切片；`ClauseLinker` 只做因果接续、已声明修饰槽位装配、独立能力并行及世界现场存活物体/法术关系句柄二次接力（含锚珠 `Knot` 寻址），**严禁战中隐式猜测未研究过的新 `{A, B}` 共同组织**。
- **视觉与垂直切片主线（`v0.4`）**：以 [视觉风格与垂直切片规范 v0](docs/v0.4/visual_style_spec_v0.md) 为**视觉呈现、相机、资产与性能门禁唯一施工入口**，基于 [共享世界与魔法构成收束实施计划](docs/v0.4/world_assembly_plan.md)（`world-assembly.0.1`）已封存的 Batch 0–2 物理因果能力，推进明暗对照厚涂风格化 × 俯视 2.5D 礼拜堂中庭垂直切片。
- **单工作区并发铁律**：所有研发/资产会话均直接在仓库根目录并发推进（禁止新建 `.local/worktrees/...` 隔离工作树）；并行通道严格隔离目录所有权且禁止执行 `git` 写入操作，由唯一 `Gate` 线程（`Slice-Gate`）统一验收与显式提交推送；复用既定长期持久化会话（常规工程/脚本/回归/门禁默认使用 `gpt-6.2-sol + xhigh`；多模态视觉对齐、3D 建模/UV2、厚涂材质与 VFX 视觉精修经用户派工单明示批准后按预算使用 `gpt-6.2-astra + xhigh`，严禁未经批准擅自新建线程或切至 `astra`）。
- **世界法则与编译底座**：保留并**冻结** [魔法形而上学 v0.3](docs/v0.3/魔法形而上学.md)、[符文与编译契约 v0.3](docs/v0.3/符文与编译契约.md)、[Magic DSL v0.3](docs/v0.3/Magic_DSL.md) 与 `tools/magic_dsl_v0_3/`（零破坏守卫）；`game/world_law/` 在此不变量底座上按 `v0.5` 工程基座演进。普通世界与魔法造物共享稀疏 `WorldRecord / EffectRecord / RelationRecord / AccountRecord` 与类型化 `ChannelReceipt`，禁止法术名分支、模型自报价、表现层写物理预算、动画关键帧写物理结算及 `hit → delete` 式统一特判；`runtime/` 采用动画片段作为主时钟并通过节拍标记向 `WorldLaw` 提交触发。
- **引擎、镜头与审美约束**：Godot 4.5 Forward+（Metal / Vulkan）+ Jolt 3D，采用**透视斜俯视 2.5D 相机**（常态俯角 `50–55°`、`FOV ≈ 30°`、距离 `16–20 m`、1080p 角色高 `110–140 px`；T3 预兆短暂抬角至 `~35°` 见天）与**明暗对照厚涂风格化**（`LightmapGI` + 高度/体积雾 + `AgX` + `reflection_count=4` + 贴图强制显存压缩与 mipmap）。落实三条代理铁律：**① 每次视觉交付必附同机位并排对比图；② 审美通过只能由用户签字；③ 分层毫秒预算守住 Apple M6 1080p 60 FPS（整帧 ≤ 16.6 ms，目标 ≤ 14.7 ms，显存峰值 ≤ 600 MiB）**。
- **历史档案边界**：[magic_language 活动稿](docs/magic_language/README.md) 中的 `A7/C5` 程序几何舞台语法（以及 `v0.3` 早期“20 枚固定词盘/单字词根”）与 [天体研究 01_revised](docs/art_research/studies/01_revised/gravity-review.md)（含 `b06de8c` 与 `5e182ab`）均保留为历史研究与退回证据，不再作为当前施工规格；`docs/magic_language/corpus/README.md` 38 题语料转入 `v0.5` Milestone 1 自然语料重述任务。
- **证据与仓库纪律**：严格区分设计候选、纸面映射、待验证合同、实机观测、人工审美评议、模型首答与玩家实测。保护用户修改及 [历史归档](archive/pre-v0.3/README.md)；重要规范改动须提交并同步 GitHub，给出固定版本。
