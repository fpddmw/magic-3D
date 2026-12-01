# 项目协作约定

本仓库开发庄严奇幻废城中的 3D 动作冒险。核心是以规律生成魔法，慢拍动作、艺术编排与共享世界共同使构筑能在游戏中被读懂和利用。

## 当前主线与唯一开工入口

- **研发主线**：以 [视觉风格与垂直切片规范 v0](docs/v0.4/visual_style_spec_v0.md) 为当前唯一工程与美术施工入口——推进**明暗对照厚涂风格化 × 俯视 2.5D 礼拜堂中庭垂直切片**（先灰盒与风格帧 Gate #1，再环境对齐与角色/石甲骑士、三法术 F03/B1/J08 分层重构、60–90 秒可玩切片终验）。[共享世界与魔法构成收束实施计划](docs/v0.4/world_assembly_plan.md)（`world-assembly.0.1`）已封存 Batch 0–2 基线，**Batch 3–4 与 `WorldLaw / Magic DSL` 在垂直切片验收通过前保持冻结**。
- **单工作区并发铁律**：所有研发/资产会话均直接在仓库根目录并发推进（禁止新建 `.local/worktrees/...` 隔离工作树）；并行通道严格隔离目录所有权且禁止执行 `git` 写入操作，由唯一 `Gate` 线程（`Slice-Gate`）统一验收与显式提交推送；复用既定长期持久化会话（常规工程/脚本/回归/门禁默认使用 `gpt-6.2-sol + xhigh`；多模态视觉对齐、3D 建模/UV2、厚涂材质与 VFX 视觉精修经用户派工单明示批准后按预算使用 `gpt-6.2-astra + xhigh`，严禁未经批准擅自新建线程或切至 `astra`）。
- **世界法则与编译底座**：保留并**冻结** [魔法形而上学 v0.3](docs/v0.3/魔法形而上学.md)、[20 枚符文与编译契约](docs/v0.3/符文与编译契约.md)、[Magic DSL v0.3](docs/v0.3/Magic_DSL.md)、`game/world_law/` 与 `tools/magic_dsl_v0_3/`。普通世界与魔法造物共享稀疏 `WorldRecord / EffectRecord / RelationRecord / AccountRecord` 与类型化 `ChannelReceipt`，禁止法术名分支、模型自报价、动画关键帧写物理结算及 `hit → delete` 式统一特判；`runtime/` 采用动画片段作为主时钟并通过节拍标记向 `WorldLaw` 提交触发。
- **引擎、镜头与审美约束**：Godot 4.5 Forward+（Metal / Vulkan）+ Jolt 3D，采用**透视斜俯视 2.5D 相机**（常态俯角 `50–55°`、`FOV ≈ 30°`、距离 `16–20 m`、1080p 角色高 `110–140 px`；T3 预兆短暂抬角至 `~35°` 见天）与**明暗对照厚涂风格化**（`LightmapGI` + 高度/体积雾 + `AgX` + `reflection_count=4` + 贴图强制显存压缩与 mipmap）。落实三条代理铁律：**① 每次视觉交付必附同机位并排对比图；② 审美通过只能由用户签字；③ 分层毫秒预算守住 Apple M6 1080p 60 FPS（整帧 ≤ 16.6 ms，目标 ≤ 14.7 ms，显存峰值 ≤ 600 MiB）**。
- **历史档案边界**：[magic_language 活动稿](docs/magic_language/README.md) 中的 `A7/C5` 程序几何舞台语法与 [天体研究 01_revised](docs/art_research/studies/01_revised/gravity-review.md)（含 `b06de8c` 与 `5e182ab`）均保留为历史研究与退回证据，不再作为当前施工规格。
- **证据与仓库纪律**：严格区分设计候选、纸面映射、待验证合同、实机观测、人工审美评议、模型首答与玩家实测。保护用户修改及 [历史归档](archive/pre-v0.3/README.md)；重要规范改动须提交并同步 GitHub，给出固定版本。
