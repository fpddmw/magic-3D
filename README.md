# 废城中的语义魔法

玩家用诗性语言指明对象、关系和变化，自己发现怎样利用它们。河水能否成为一座桥，取决于那里有多少水、什么地方结了冰、两岸能否托住它。

**[借一场雨 · 11.4 秒实机](docs/art_assets/evidence/flow_precipitation/rain.mp4)**　收拢空中的雨，停供，移到池上方，牵开后松手。[同一场雨与晴天造雨的并排录像](docs/art_assets/evidence/flow_precipitation/pair.mp4) · [F10 操作](game/README.md) · [液体阶段交接](docs/art_assets/v2/liquid_handoff.md) · [从已学条款重组](docs/v0.5/flow_contract.md)

**[空间涌泉 · 实机](docs/art_assets/evidence/flow_supply/outlet.mp4)**　从干池旁的光隙涌出，改变出口朝向，停供后继续牵引空中的水。[只换受力的并排录像](docs/art_assets/evidence/flow_supply/pair.mp4) · [画面与测量边界](docs/art_assets/evidence/flow_supply/README.md) · [启动与操作](game/README.md) · [供给与出口清单](docs/art_assets/v2/flow_supply.md)

**[水里的气泡 · 16 秒](docs/art_assets/evidence/flow_resolution/air.mp4)**　左边看水，右边只看同一时刻的气泡。先看 8 L，再看 960 L。停供后，水里还有哪些地方会把空气卷进去？

**[石池实机 · 18.9 秒](docs/art_assets/evidence/flow_resolution/cistern.mp4)**　从有限水源取水，牵开、分离、汇合、落地、再提起，最后大部分回到原池。[同机位白模与参考光](docs/art_assets/evidence/flow_resolution/comparison.jpg) · [只换光学](docs/art_assets/evidence/flow_resolution/optics.jpg) · [F10 操作](game/README.md) · [复拼条款](docs/v0.5/flow_contract.md) · [六项交付清单](docs/art_assets/v2/flow_resolution.md)

第一批留档　[四种约束同屏](docs/art_assets/evidence/flow_constraints/boundary.mp4) · [内流剖面](docs/art_assets/evidence/flow_constraints/circulation.mp4) · [两批清单](docs/art_assets/v2/flow_constraints.md)

**[语义原生魔法总纲](docs/v0.5/world_response_design.md) · [断渠实验与制作交接](docs/art_assets/v2/river_study.md)**　横版样场里，按 `P` 看同一位置落下的两只空心铜球。试试只撤掉一小段支撑，或者让上游的水慢下来。[同机位六帧](docs/art_assets/evidence/sluice/river.jpg) · [四种操作](docs/art_assets/evidence/sluice/river_choices.jpg)。主场景仍为斜俯视中庭。横版实验直接调用世界能力，暂限液态，未接入诗句编译。

## 接手先读

| 任务 | 入口 |
|---|---|
| 接手液体与局部相变 | [阶段停点与下一张工作单](docs/art_assets/v2/liquid_handoff.md) · [3C 逐项交付](docs/art_assets/v2/flow_precipitation.md) · [增量清单](docs/art_assets/v2/precipitation_delivery.csv) |
| 查找资产、使用位置与清理依据 | [演出总入口](docs/art_assets/v2/README.md) · [前期盘点](docs/art_assets/v2/continuity_audit.md) · [文件清单](docs/art_assets/v2/continuity_inventory.csv) · [回退记录](docs/art_assets/v2/cleanup_record.md) |
| 决定下一个样本 | [总蓝图](docs/art_assets/v2/atomic_presentation_blueprint.md) · [施工顺序](docs/art_assets/v2/execution_roadmap.md) · [横版水冰研究](docs/art_assets/v2/side_view_water_ice_study.md) |
| 确定能研究、编译、执行什么 | [语言规范](docs/v0.5/magic_language_and_compilation_spec.md) · [工程交接](docs/v0.5/engineering_foundation.md) · [词库和语料](docs/v0.5/lexicon_and_corpus_v1.md) |
| 核对镜头、美术、性能与验收权 | [视觉规范](docs/v0.4/visual_style_spec_v0.md) · [已退回项](docs/art_assets/v2/rejected_assets_tech_specs.md) · [仓库协作约定](AGENTS.md) |
| 追溯冻结的世界法则 | [形而上学](docs/v0.3/魔法形而上学.md) · [符文与编译契约](docs/v0.3/符文与编译契约.md) · [Magic DSL](docs/v0.3/Magic_DSL.md) |

## 运行

从仓库根目录运行，以下命令使用本机 Godot。首次导入与按键见[游戏说明](game/README.md)。

```sh
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot

# 单件资产检视
"$GODOT" --path game res://art_lab/atomic_studio/IceAtomStudio.tscn

# 借雨，E 关入口，F 撤力。O 与 Shift O 比较面源和聚拢
"$GODOT" --path game --rendering-method forward_plus res://art_lab/atomic_studio/hydric/PrecipitationStudy.tscn

# 第三人称流体实验，按 T 回到单件检视台
"$GODOT" --path game res://art_lab/atomic_studio/hydric/CisternStudy.tscn

# 横版断渠样场，按 P 回放操作
"$GODOT" --path game res://art_lab/atomic_studio/sluice/RiverStudy.tscn

# 现行中庭
"$GODOT" --path game res://art_lab/courtyard_slice/CourtyardSlice.tscn
```

## 查旧资料

[废城设计总纲](docs/01_设计哲学与总纲.md) · [世界结构](docs/03_世界结构与废城探索.md) · [动作设计](docs/04_动作底盘、战斗与演出导演.md) · [旧资产目录](docs/art_assets/README.md) · [语言研究](docs/magic_language/README.md) · [沉星评议](docs/art_research/studies/01_revised/gravity-review.md) · [早期归档](archive/pre-v0.3/README.md)

旧资料用于查设计来由。当前场景和工程入口以上表为准。
