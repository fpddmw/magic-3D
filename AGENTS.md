# 项目协作约定

本仓库开发庄严奇幻废城中的 3D 动作冒险。核心是以规律生成魔法，慢拍动作、艺术编排与共享世界共同使构筑能在游戏中被读懂和利用。

## 当前主线与唯一开工入口

- **研发主线**：以 [共享世界与魔法构成收束实施计划](docs/v0.4/world_assembly_plan.md)（`world-assembly.0.1`，Batch 0 → Batch 4）为当前唯一工程施工总图；[研发演进与切片计划](docs/v0.3/演进与切片计划.md) 与 [原子资产族与薄编排契约](docs/art_assets/README.md) 保留为原子资产管道规范与实验基线。
- **单工作区并发铁律**：所有研发/资产会话均直接在仓库根目录并发推进（禁止新建 `.local/worktrees/...` 隔离工作树）；并行通道严格隔离目录所有权且禁止执行 `git` 写入操作，由每批唯一 `Gate` 线程统一验收与显式提交推送。
- **世界法则与编译底座**：保留 [魔法形而上学 v0.3](docs/v0.3/魔法形而上学.md)、[20 枚符文与编译契约](docs/v0.3/符文与编译契约.md)、[Magic DSL v0.3](docs/v0.3/Magic_DSL.md) 与六面契约。普通世界与魔法造物共享稀疏 `WorldRecord / EffectRecord / RelationRecord / AccountRecord` 与类型化 `ChannelReceipt`，`WorldLaw`、`ArtKit` 与玩家资源严格分账，禁止法术名分支、模型自报价、动画关键帧写物理结算及 `hit → delete` 式统一特判。
- **引擎与产品指标**：Godot 4.5 Forward+（Metal / Vulkan）+ Jolt 3D，面向苍穹外景与挑高室内；目标含四层视听与动作质感、M6 与中端独显 1080p 60 FPS、战斗显存上限 2.5 GB。
- **历史档案边界**：[magic_language 活动稿](docs/magic_language/README.md) 中的 `A7/C5` 程序几何舞台语法与 [天体研究 01_revised](docs/art_research/studies/01_revised/gravity-review.md)（含 `b06de8c` 与 `5e182ab`）均保留为历史研究与退回证据，不再作为当前施工规格。
- **证据与仓库纪律**：严格区分设计候选、纸面映射、待验证合同、实机观测、人工审美评议、模型首答与玩家实测。保护用户修改及 [历史归档](archive/pre-v0.3/README.md)；重要规范改动须提交并同步 GitHub，给出固定版本。
