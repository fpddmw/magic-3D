# 废城中的语义魔法

一款以魔法构筑为核心的 3D 奇幻废城动作冒险。玩家选择如何干预世界，观察结果，自己发现用途。河水能否成为一座桥，取决于现场有多少水、哪里先结冰、两岸能否托住它。

**[主线计划与当前停点](docs/art_assets/v2/execution_roadmap.md) · [游戏设计总纲](docs/01_设计哲学与总纲.md) · [魔法现象与能力需求目录](docs/02_魔法现象与能力需求目录.md) · [协作约定](AGENTS.md) · [运行与检视](game/README.md)**

## 文档分工

遇到分歧，按问题找下表的原文。阶段计划只管先后和交付范围，专题规范只管各自的设计边界。带日期的交付单、清点表和录像记录当时的范围。研究提案、未勾选清单与旧文中的“下一步”均不自动立项。

| 要决定什么 | 维护位置 |
|---|---|
| 玩家体验、自由的边界、如何取舍 | [设计总纲](docs/01_设计哲学与总纲.md) |
| 哪些力量值得开放、限制或留作神迹 | [十四个领域的需求目录](docs/02_魔法现象与能力需求目录.md) · [44 组自由魔法的能力与演出反查](docs/art_assets/v2/free_magic_review.md) |
| 当前做什么、何时进入后续阶段 | [主线计划](docs/art_assets/v2/execution_roadmap.md) |
| 意图如何到达 DSL，什么能准入 | [语言与编译规范](docs/v0.5/magic_language_and_compilation_spec.md) · [契约索引](docs/v0.5/README.md) |
| 准入后谁来执行，如何查代码和接力 | [工程基座](docs/v0.5/engineering_foundation.md) · [物质与世界响应](docs/art_assets/v2/matter_foundation.md) |
| 怎样生成、制作、拆分、验收 | [演出总蓝图](docs/art_assets/v2/atomic_presentation_blueprint.md) · [技术专题与证据索引](docs/art_assets/v2/README.md) · [退回台账](docs/art_assets/v2/rejected_assets_tech_specs.md) |
| 魔法的形式、结构与通用演出架构 | [架构总纲与原则](docs/art_assets/v2/generative_presentation.md#work) · [六轴讨论稿](docs/art_assets/v2/generative_presentation.md#axes)。实际排期与停点只看[主线停点](docs/art_assets/v2/execution_roadmap.md#subject-work) |
| 从画面查现有实现、分清已复用与待验证 | [魔法主体清点](docs/art_assets/v2/generative_presentation.md#reuse-map) · [新介质如何接入](docs/art_assets/v2/matter_foundation.md#reuse-by-behavior) |
| 正式镜头、光照、场景与性能 | [视觉与切片规范](docs/v0.4/visual_style_spec_v0.md) |
| World Session 的《旧海之下》试玩支线怎样交接与验收 | [两会话技术约定和清单](docs/art_assets/v2/old_sea.md#owners) · [六张定调图](docs/art_research/studies/old_sea/README.md) · [World Session 分段派工](docs/art_assets/v2/old_sea_world_session.md) |
| 工作区、协作和交付纪律 | [AGENTS.md](AGENTS.md) |

## 从实机看起

先看画面，再查改了什么输入、结果能否继续利用。工坊证据只覆盖各自的检视条件。正式关卡、自由构筑和玩家体验另验。

| 想看什么 | 同机位原图 | 操作、输入与限制 |
|---|---|---|
| 同一群冰石转到中途，只撤限界与全部松手差在哪 | [白模和实色](docs/art_assets/evidence/ice_orbit/main.jpg) · [反向倾斜](docs/art_assets/evidence/ice_orbit/reverse.jpg) | [原速、逐步对照与火流反查](docs/art_assets/evidence/ice_orbit/README.md) · [亲手撤力](game/README.md#ice-orbit) |
| 同一群冰石，限界、定距和向心牵引如何改变间距 | [三种约束](docs/art_assets/evidence/motion/composition.jpg) | [复拼与反例](docs/art_assets/evidence/motion/README.md#fresh) · [接管](game/README.md#motion) |
| 一股火如何翻卷，停供后还能收回多少 | [运动、放热、焰面和实色](docs/art_assets/evidence/flame_waves/layers.jpg) | [放开、抓空和再施力](docs/art_assets/evidence/flame_waves/README.md#catch) |
| 水浪只撤绕转会怎样，为什么水口容易铺扁 | [绕转开关](docs/art_assets/evidence/water_body/unwind.jpg) | [截面和出水方向](docs/art_assets/evidence/water_body/README.md#outlet) · [亲手控制](game/README.md#free-hand) |
| 浪脊冻结后，继续供料会长成什么 | [浪脊的四个时刻](docs/art_assets/evidence/solid_morphology/wave.jpg) | [换源、撤供与局部取热](docs/art_assets/evidence/solid_morphology/README.md) |
| 少量积水怎样受热，雾、雪和霜如何分开 | [同一机位前后](docs/art_assets/evidence/water_heat/compare.jpg) | [完整循环与边界](docs/art_assets/evidence/water_heat/README.md) |
| 给定弧面和折线后，哪些笔触能复用 | [光面与分枝](docs/art_assets/evidence/optical_form/color.jpg) | [输入与实时生成的分工](docs/art_assets/v2/generative_presentation.md#batch-1) |

[按问题找更多工坊和原图](docs/art_assets/v2/README.md) · [查旧版与退回记录](#分批实机回看)

## 运行

首次导入、原生模块和操作说明见[运行与检视](game/README.md)。下表区分游戏场景、自由操纵和单件检视。

| 场景 | 定位与状态 | 启动路径 |
|---|---|---|
| **海岸与遗迹开放世界（默认主场景）** | 模块化两级建筑/地貌/植被 + 360° 自由视角 & 俯视 2.5D 切换 | `res://art_lab/shoreline_world/ShorelineWorld.tscn` |
| **开阔废城俯瞰（方案 A）** | 断崖河谷 / 沉没下城 / 倾颓大教堂 360° 自由视角 | `res://art_lab/overlook_world/OverlookWorld.tscn` |
| **礼拜堂中庭切片** | 2.5D 俯视战斗、受击与预设法术热键垂直切片 | `res://art_lab/courtyard_slice/CourtyardSlice.tscn` |
| **固液相界与结构工坊（主台）** | [检视组配置](game/art_lab/atomic_studio/hydric/phase_desks.json)含第 1–509 组，覆盖材料、运动、空气、燃烧和交接 | `res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn` |
| **第三人称自由操纵** | [移动、瞄准、改变作用与撤手](game/README.md#free-hand) | [FreeHand.command](tools/FreeHand.command) |
| **光面与分枝单件检视** | [白模、实色、切换输入](game/README.md#optical-form) | `res://art_lab/atomic_studio/optical/FormStudio.tscn` |
| **F10 连续流体工坊** | 连续水团与第三人称石池/借雨/涌泉检视 | `res://art_lab/atomic_studio/hydric/ContinuityStudio.tscn`（同目录还有 `CisternStudy.tscn`、`PrecipitationStudy.tscn` 和 `OutletStudy.tscn`） |
| **单原子检视台** | 冰/水/石/表现原子的白模与参考光独立对照 | `res://art_lab/atomic_studio/IceAtomStudio.tscn` |

<details>
<summary>从仓库根目录启动场景和检视台，按需选用其中一条命令</summary>

```sh
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot

# 默认主场景（ShorelineWorld）
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080

# 方案 A 开阔废城俯瞰
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 res://art_lab/overlook_world/OverlookWorld.tscn

# 礼拜堂中庭切片
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 res://art_lab/courtyard_slice/CourtyardSlice.tscn

# 主工坊（第 210 组冰石回环，用 --desk N 换组）
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 210 --pause --clay

# 自由操纵和单件造型检视
./tools/FreeHand.command
"$GODOT" --path game res://art_lab/atomic_studio/optical/FormStudio.tscn

# F10 第三人称石池流体 / 借雨检视
"$GODOT" --path game --rendering-method forward_plus res://art_lab/atomic_studio/hydric/CisternStudy.tscn
"$GODOT" --path game --rendering-method forward_plus res://art_lab/atomic_studio/hydric/PrecipitationStudy.tscn

# 单件资产检视
"$GODOT" --path game res://art_lab/atomic_studio/IceAtomStudio.tscn
```

</details>

## 分批实机回看

<details>
<summary>固液主干、接触、结构与材料交接</summary>

[普通石材、冰和金属 · E 实机图录](docs/art_assets/evidence/material_handoff/README.md) · [层岩受击](docs/art_assets/evidence/material_handoff/split.webp) · [热坯卸载与重熔](docs/art_assets/evidence/material_handoff/metal.webp) · [接触换热](docs/art_assets/evidence/material_handoff/pour.webp) · [台阶分流](docs/art_assets/evidence/material_handoff/steps.webp)

[结构、断裂与再生 · B–D 实机图录](docs/art_assets/evidence/structure_evolution/README.md#repair) · [融水去了哪里](docs/art_assets/evidence/structure_evolution/repair/gravity.webp) · [断后补水与再承载](docs/art_assets/evidence/structure_evolution/repair/return.webp) · [白模、参考光与连通体](docs/art_assets/evidence/structure_evolution/repair/sections.jpg) · [晶簇的第二次碰撞](docs/art_assets/evidence/structure_evolution/residual.jpg)

[实体与接触 · A 实机图录](docs/art_assets/evidence/contact_support/README.md) · [窄支点上的平衡](docs/art_assets/evidence/contact_support/balance.webp) · [同机位前后](docs/art_assets/evidence/contact_support/revision.jpg) · [改变一个输入](docs/art_assets/evidence/contact_support/support.jpg) · [白模与参考光](docs/art_assets/evidence/contact_support/boundaries.jpg) · [工坊操作](game/README.md#固液相界检视台) · [旧第四批退回说明](docs/art_assets/v2/rejected_assets_tech_specs.md#r53)

[第三批固体造型与生长 · 实机图录](docs/art_assets/evidence/solid_morphology/README.md) · [39 秒实机](docs/art_assets/evidence/solid_morphology/solid_morphology.mp4) · [并排撤项](docs/art_assets/evidence/solid_morphology/change_one_input.mp4) · [Godot 与 Blender 同一边界](docs/art_assets/evidence/solid_morphology/cycles.jpg)

[第二批固液相变 · 运动中的冻结和回融](docs/art_assets/evidence/phase_continuity/README.md) · [看冰壳内的水](docs/art_assets/evidence/phase_continuity/through_ice.mp4) · [改变一项输入](docs/art_assets/evidence/phase_continuity/change_one_input.mp4)

[第一批液体运动 · 看 69 升水连续改形](docs/art_assets/evidence/liquid_motion/one_batch.mp4) · [六种水形及局部取热](docs/art_assets/evidence/liquid_motion/liquid_motion.mp4) · [白模、撤项对照与操作](docs/art_assets/evidence/liquid_motion/README.md)

[固液相界检视台操作](game/README.md#固液相界检视台) · [连续接触与脉冲对比](docs/art_assets/evidence/thermal_interfaces/contact.jpg) · [白模、影片与验证边界](docs/art_assets/evidence/thermal_interfaces/README.md)。工坊可复现局部世界行为，正式关卡与玩家构筑另验。

</details>

<details>
<summary>更早的检视组、退回记录与旧片名</summary>

以下编号只属于各自专题。右栏列出本次清点时工作区缺少的旧片，目录相对 `docs/art_assets/evidence/`。可先看中栏保留的图、参数和交接记录。

| 当时的范围 | 现存资料 | 原目录与片名 |
|---|---|---|
| 固液换热，61–80 组 | [连续接触与旧脉冲](docs/art_assets/evidence/thermal_interfaces/contact.jpg) · [拱起修正](docs/art_assets/evidence/thermal_interfaces/front.jpg) · [水面、池底与冰下推流](docs/art_assets/evidence/thermal_interfaces/README.md) · [技术路线和交付清单](docs/v0.5/thermal_interfaces.md) · [F10 第 61–80 组](game/README.md#固液相界检视台) | `thermal_interfaces/` `thermal_interfaces.mp4` |
| 物质编排与接力，40–60 组 | [Ⅵ-A · 物质编排与接力](docs/v0.5/material_processes.md) · [第 40–60 组与白模](docs/art_assets/evidence/material_processes/README.md) · [随物与原地](docs/art_assets/evidence/material_processes/handoff.jpg) · [断裂与回融](docs/art_assets/evidence/material_processes/break.jpg) · [装配源](game/data/magic_v0_5/flow/sequences.json) · [文件清单](docs/art_assets/v2/material_processes_delivery.csv) | `material_processes/` `material_processes.mp4` |
| 跨材料演出，31–39 组 | [Ⅴ · 固体的形成、演出与跨材料交接](docs/art_assets/evidence/material_response/README.md) · [同输入新旧对照](docs/art_assets/evidence/material_response/compare.jpg) · [开关定向](docs/art_assets/evidence/material_response/control.jpg) · [风雪](docs/art_assets/evidence/material_response/winter.jpg) · [熔流](docs/art_assets/evidence/material_response/metal.jpg) · [六批交付单](docs/art_assets/v2/material_response.md) · [实机操作](game/README.md#固液相界检视台) | `material_response/` `formation.mp4`、`winter.mp4`、`response.mp4` |
| 早期结构，22–30 组 | [Ⅳ · 固体进入共享世界](docs/art_assets/evidence/structure/README.md) · [落点与融孔对照](docs/art_assets/evidence/structure/intervention.jpg) · [断面与再接](docs/art_assets/evidence/structure/weld.jpg) · [自由改落点](game/README.md#固液相界检视台) · [技术交接](docs/art_assets/v2/structure_and_custody.md) | `structure/` `structure.mp4` |
| 空间、来料与响应 | [固液主干 · 空间、来料和材料响应](docs/art_assets/evidence/foundation/README.md) · [开关局部定向](docs/art_assets/evidence/foundation/gate.jpg) · [只改取热](docs/art_assets/evidence/foundation/path.jpg) · [打开检视台](game/README.md#固液相界检视台) · [技术清单](docs/art_assets/v2/matter_foundation.md) | `foundation/` `controls.mp4`、`showcase.mp4`、`paired.mp4` |
| 晶刃与冻接，7–14 组 | [Ⅲ · 晶刃生长、冻接与回融](docs/art_assets/evidence/accretion/README.md) · [《冰崩》](docs/art_assets/evidence/accretion/ridge.jpg) · [任意点选旧冰面](docs/art_assets/evidence/accretion/reaim.jpg) · [打开检视台](game/README.md#固液相界检视台) · [四批路线与清单](docs/art_assets/v2/accretion_front.md) | `accretion/` `showcase.mp4`、`paired.mp4` |
| 存水起浪与冷区 | [Ⅱ · 存水起浪、冻结和落地](docs/art_assets/evidence/impulse/README.md) · [进入检视台](game/README.md#固液相界检视台) · [工程交接](docs/art_assets/v2/phase_front.md) · [悬水与融口排水](docs/art_assets/evidence/phase_front/README.md) | `impulse/` `surge.mp4`、`comparison.mp4`、`inputs.mp4` |
| 冰的光学，离线造型 | [冰的实时表现 Ⅰ · Blender 与 Godot 同机位](docs/art_assets/evidence/solid_optics/comparison.jpg) · [白模、近景与曲面复用](docs/art_assets/evidence/solid_optics/README.md) · [独立检视](game/README.md#冰的实时表现) · [五批路线和交付清单](docs/art_assets/v2/solid_optics.md) | `solid_optics/` `orbit.mp4` |
| B1 视觉退回，原 B2–B5 暂停 | [同机位白模与材质](docs/art_assets/evidence/crystal_growth/README.md) · [旧入口去向](game/README.md#已合并或退役的旧研究入口) · [B1–B5 路线和清单](docs/art_assets/v2/crystal_growth.md) · [DSL 复拼](docs/v0.5/flow_contract.md#局部生长与水的接力) | `crystal_growth/` `cluster.mp4`、`interface.mp4` |
| A 归档，接缝与形成历史 | [当时的修订对照](docs/art_assets/evidence/formation_history/contact.jpg) · [白模、对照与实机读数](docs/art_assets/evidence/formation_history/README.md) · [旧入口去向](game/README.md#已合并或退役的旧研究入口) · [三批计划与交接清单](docs/art_assets/v2/formation_history.md) | `formation_history/` `formation_history.mp4` |
| 早期冰与金属回融 | [同量供给的五种结果](docs/art_assets/evidence/solid_growth/growth.jpg) · [同机位白模与材质](docs/art_assets/evidence/solid_growth/README.md) · [旧入口去向](game/README.md#已合并或退役的旧研究入口) · [DSL 组合](docs/v0.5/flow_contract.md#固相供给和按相接手) · [技术交接](docs/art_assets/v2/solid_growth.md) | `solid_growth/` `solid_growth.mp4` |
| 早期悬水、融化与凝结 | [剖面与操作](docs/art_assets/evidence/matter_phase/README.md) · [第四阶段清单](docs/art_assets/v2/matter_phase.md) | `matter_phase/` `freeze.mp4`、`flow_pair.mp4`、`cycle.mp4` |
| 借雨和晴天造雨 | [借雨对照](docs/art_assets/evidence/flow_precipitation/compare.jpg) · [逐步复现](docs/art_assets/evidence/flow_precipitation/README.md) · [F10 操作](game/README.md#借雨与造雨--f10-降雨检视) · [液体阶段交接](docs/art_assets/v2/liquid_handoff.md) · [从已学条款重组](docs/v0.5/flow_contract.md) | `flow_precipitation/` `rain.mp4`、`pair.mp4` |
| 空间涌泉与撤力 | [画面与测量边界](docs/art_assets/evidence/flow_supply/README.md) · [启动与操作](game/README.md#空间涌泉--f10-干池实验) · [供给与出口清单](docs/art_assets/v2/flow_supply.md) | `flow_supply/` `outlet.mp4`、`pair.mp4` |
| 8 L 和 960 L 的夹气 | [夹气对照](docs/art_assets/evidence/flow_resolution/air.jpg) · [读数与限制](docs/art_assets/evidence/flow_resolution/README.md) | `flow_resolution/` `air.mp4` |
| 石池取水、分合与再用 | [同机位白模与参考光](docs/art_assets/evidence/flow_resolution/comparison.jpg) · [只换光学](docs/art_assets/evidence/flow_resolution/optics.jpg) · [F10 操作](game/README.md#连续流体--f10-检视与第三人称石池) · [复拼条款](docs/v0.5/flow_contract.md) · [六项交付清单](docs/art_assets/v2/flow_resolution.md) | `flow_resolution/` `cistern.mp4` |
| 约束和内部运动 | [四种约束](docs/art_assets/evidence/flow_constraints/boundary.jpg) · [内流剖面](docs/art_assets/evidence/flow_constraints/circulation.jpg) · [两批清单](docs/art_assets/v2/flow_constraints.md) | `flow_constraints/` `boundary.mp4`、`circulation.mp4` |

早期横版断渠实验直接调用液态世界能力，未接诗句编译。[语言提案《河流记得旧路》](docs/v0.5/world_response_design.md) · [制作交接](docs/art_assets/v2/river_study.md) · [同机位六帧](docs/art_assets/evidence/sluice/river.jpg) · [四种操作](docs/art_assets/evidence/sluice/river_choices.jpg)

</details>

## 查旧资料

[世界结构](docs/03_世界结构与废城探索.md) · [动作设计](docs/04_动作底盘、战斗与演出导演.md) · [早期技术选型](docs/05_Godot4技术架构与验证切片计划.md) · [旧资产目录](docs/art_assets/README.md) · [语言研究](docs/magic_language/README.md) · [沉星评议](docs/art_research/studies/01_revised/gravity-review.md) · [早期归档](archive/pre-v0.3/README.md)
