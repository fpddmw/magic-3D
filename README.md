# Magic 3D · 废城中的语义魔法

在本作中，玩家以自然中文词汇与规律认识世界、构筑魔法；同一套共享物理法则与稀疏账本同时约束普通物件与魔法造物，让战斗中的构筑与接力既能读懂，也可被利用。

项目当前由**两条并行主线**推动并汇聚于同一套共享世界底座：
1. **`v0.5` 魔法语言、可编译构筑与规律递进体系**（战前侦察配招为主、战中 `Q` 调弦零模型确定性重连为辅，`Lexeme → LearnedClause → AdmittedRecipe`，多节点 `DAGProcessRunner` + 运行期 `WorldLedger` 托管）；
2. **`v0.4` 礼拜堂中庭 2.5D 垂直切片**（Godot 4.5 Forward+ Metal / Vulkan + Jolt 3D，明暗对照厚涂风格化，Apple M6 1080p 60 FPS 预算门禁）。

---

## 快速启动（从仓库根目录执行）

```sh
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot

# 1. 启动礼拜堂中庭可玩垂直切片（1920x1080 Metal）
"$GODOT" --path game --rendering-method forward_plus --rendering-driver metal \
  --resolution 1920x1080 res://art_lab/courtyard_slice/CourtyardSlice.tscn

# 2. 启动中庭实景调参台（滑杆调光/雾/色板 + 即时试放）
"$GODOT" --path game --rendering-method forward_plus --rendering-driver metal \
  --resolution 1920x1080 res://art_lab/asset_viewer/CourtyardWorkbench.tscn

# 3. 验证 v0.5 离线语言词库与确定性编译器（需安装 jsonschema 的 Python 解释器）
python3 -B -m tools.magic_dsl_v0_5.corpus_validator
python3 -B -m unittest discover -s tools/magic_dsl_v0_5
```

> 具体游玩键位与各专项验真台入口参见 [游戏运行与操作说明](game/README.md)；完整回归与后续施工契约参见 [工程基座与交接总纲](docs/v0.5/engineering_foundation.md)。

---

## 核心文档导航

| 关注主题 | 唯一权威入口 |
|---|---|
| **仓库协作铁律与并发纪律** | [AGENTS.md](AGENTS.md) |
| **工程基座、能力盘点与下一阶段施工契约** | [v0.5 工程基座与交接总纲](docs/v0.5/engineering_foundation.md) |
| **魔法语言学、三层知识模型与编译器演进** | [魔法语言学与可编译构筑规范（v0.5）](docs/v0.5/magic_language_and_compilation_spec.md) · [v0.5 总览](docs/v0.5/README.md) |
| **52 词双层词铭（30 始源 + 22 派生）与 47 题语料** | [Milestone 1 词库与语料规范](docs/v0.5/lexicon_and_corpus_v1.md) · [tools/magic_dsl_v0_5](tools/magic_dsl_v0_5/README.md) |
| **2.5D 垂直切片视觉圣经与 M6 性能门禁** | [视觉风格与垂直切片规范 v0](docs/v0.4/visual_style_spec_v0.md) · [中庭切片实机证据](docs/art_assets/evidence/courtyard_slice/README.md) · [角色披风与动作证据](docs/art_assets/evidence/actor_bench/README.md) |
| **世界法则、稀疏账本与 `v0.3` 冻结底座** | [魔法形而上学 v0.3](docs/v0.3/魔法形而上学.md) · [符文与编译契约 v0.3](docs/v0.3/符文与编译契约.md) · [Magic DSL v0.3](docs/v0.3/Magic_DSL.md) |
| **原子资产台账与混合美术生产管线** | [原子资产体系总览](docs/art_assets/README.md) · [校准版双账目录](docs/art_assets/catalog.md) · [机读制作台账](docs/art_assets/ledger.csv) |
| **废城设计总纲与操作档案** | [设计哲学与总纲](docs/01_设计哲学与总纲.md) · [世界结构与废城探索](docs/03_世界结构与废城探索.md) · [动作底盘与导演](docs/04_动作底盘、战斗与演出导演.md) · [游戏操作](game/README.md) |
| **历史档案与已退回实验记录** | [历史语言研究归档](docs/magic_language/README.md) · [沉星退回记录](docs/art_research/studies/01_revised/gravity-review.md) · [早期历史归档](archive/pre-v0.3/README.md) |
