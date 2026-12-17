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
| 正式镜头、光照、场景与性能 | [视觉与切片规范](docs/v0.4/visual_style_spec_v0.md) |
| 工作区、协作和交付纪律 | [AGENTS.md](AGENTS.md) |

## 从实机看起

[第四批结构参与世界 · 118–141](docs/art_assets/evidence/structure_world/README.md) · [51 秒实机](docs/art_assets/evidence/structure_world/structure_world.mp4) · [同机位白模与参考光](docs/art_assets/evidence/structure_world/overview.jpg) · [单变量对照](docs/art_assets/evidence/structure_world/change_one_input.mp4) · [四段技术清单](docs/art_assets/v2/structure_and_custody.md#live)

[第三批固体造型与生长 · 实机图录](docs/art_assets/evidence/solid_morphology/README.md) · [39 秒实机](docs/art_assets/evidence/solid_morphology/solid_morphology.mp4) · [并排撤项](docs/art_assets/evidence/solid_morphology/change_one_input.mp4) · [Godot 与 Blender 同一边界](docs/art_assets/evidence/solid_morphology/cycles.jpg)

[第二批固液相变 · 运动中的冻结和回融](docs/art_assets/evidence/phase_continuity/README.md) · [看冰壳内的水](docs/art_assets/evidence/phase_continuity/through_ice.mp4) · [改变一项输入](docs/art_assets/evidence/phase_continuity/change_one_input.mp4)

[第一批液体运动 · 看 69 升水连续改形](docs/art_assets/evidence/liquid_motion/one_batch.mp4) · [六种水形及局部取热](docs/art_assets/evidence/liquid_motion/liquid_motion.mp4) · [白模、撤项对照与操作](docs/art_assets/evidence/liquid_motion/README.md)

[固液相界检视台操作](game/README.md#固液相界检视台) · [连续接触与脉冲对比](docs/art_assets/evidence/thermal_interfaces/contact.jpg) · [白模、影片与验证边界](docs/art_assets/evidence/thermal_interfaces/README.md)。工坊可复现局部世界行为，正式关卡与玩家构筑另验。

## 运行

从仓库根目录运行，以下命令使用本机 Godot。首次导入与各场景按键说明见[游戏说明](game/README.md)。

| 场景 | 定位与状态 | 启动路径 |
|---|---|---|
| **海岸与遗迹开放世界（默认主场景）** | 模块化两级建筑/地貌/植被 + 360° 自由视角 & 俯视 2.5D 切换 | `res://art_lab/shoreline_world/ShorelineWorld.tscn` |
| **开阔废城俯瞰（方案 A）** | 断崖河谷 / 沉没下城 / 倾颓大教堂 360° 自由视角 | `res://art_lab/overlook_world/OverlookWorld.tscn` |
| **礼拜堂中庭切片** | 2.5D 俯视战斗、受击与预设法术热键垂直切片 | `res://art_lab/courtyard_slice/CourtyardSlice.tscn` |
| **固液相界与结构工坊（主台）** | 第 1–141 组液体运动、相变、生长与世界结构参与 | `res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn` |
| **F10 连续流体工坊** | 连续水团与第三人称石池/借雨/涌泉检视 | `res://art_lab/atomic_studio/hydric/ContinuityStudio.tscn`（及 `CisternStudy.tscn` / `PrecipitationStudy.tscn`） |
| **单原子检视台** | 冰/水/石/表现原子的白模与参考光独立对照 | `res://art_lab/atomic_studio/IceAtomStudio.tscn` |

```sh
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot

# 默认主场景（ShorelineWorld）
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080

# 方案 A 开阔废城俯瞰
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 res://art_lab/overlook_world/OverlookWorld.tscn

# 礼拜堂中庭切片
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 res://art_lab/courtyard_slice/CourtyardSlice.tscn

# 固液相界与结构主工坊（第 139 组，按 --desk N 切换）
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 139 --pause --clay

# F10 第三人称石池流体 / 借雨检视
"$GODOT" --path game --rendering-method forward_plus res://art_lab/atomic_studio/hydric/CisternStudy.tscn
"$GODOT" --path game --rendering-method forward_plus res://art_lab/atomic_studio/hydric/PrecipitationStudy.tscn

# 单件资产检视
"$GODOT" --path game res://art_lab/atomic_studio/IceAtomStudio.tscn
```

## 分批实机回看

<details>
<summary>展开检视记录与历史对照，部分影片只在本机保存</summary>

**[固液相变回补 · 34 秒同机位实机](docs/art_assets/evidence/thermal_interfaces/thermal_interfaces.mp4)**　[连续接触与旧脉冲](docs/art_assets/evidence/thermal_interfaces/contact.jpg) · [拱起修正](docs/art_assets/evidence/thermal_interfaces/front.jpg) · [水面、池底与冰下推流](docs/art_assets/evidence/thermal_interfaces/README.md) · [技术路线和交付清单](docs/v0.5/thermal_interfaces.md) · [F10 第 61–80 组](game/README.md#固液相界检视台)

**[Ⅵ-A · 物质编排与接力](docs/v0.5/material_processes.md)**　[44.5 秒同机位实机，本机影片](docs/art_assets/evidence/material_processes/material_processes.mp4) · [第 40–60 组与白模](docs/art_assets/evidence/material_processes/README.md) · [随物与原地](docs/art_assets/evidence/material_processes/handoff.jpg) · [断裂与回融](docs/art_assets/evidence/material_processes/break.jpg) · [装配源](game/data/magic_v0_5/flow/sequences.json) · [文件清单](docs/art_assets/v2/material_processes_delivery.csv)

**[Ⅴ · 固体的形成、演出与跨材料交接](docs/art_assets/evidence/material_response/README.md)**　[同输入新旧对照](docs/art_assets/evidence/material_response/compare.jpg) · [开关定向](docs/art_assets/evidence/material_response/control.jpg) · [风雪](docs/art_assets/evidence/material_response/winter.jpg) · [熔流](docs/art_assets/evidence/material_response/metal.jpg) · [六批交付单](docs/art_assets/v2/material_response.md) · [实机操作](game/README.md#固液相界检视台)。第 31–39 组接在原有相界台上。可在本地观看[白模和参考光](docs/art_assets/evidence/material_response/formation.mp4)、[风雪原速](docs/art_assets/evidence/material_response/winter.mp4)与[环境和材料对照](docs/art_assets/evidence/material_response/response.mp4)。单活动域，审美待评议，未做整关预算验收。

**[Ⅳ · 固体进入共享世界](docs/art_assets/evidence/structure/README.md)**　[40 秒同机位实机，本机影片](docs/art_assets/evidence/structure/structure.mp4) · [落点与融孔对照](docs/art_assets/evidence/structure/intervention.jpg) · [断面与再接](docs/art_assets/evidence/structure/weld.jpg) · [自由改落点](game/README.md#固液相界检视台) · [技术交接](docs/art_assets/v2/structure_and_custody.md)。第 22–30 组可踩踏、受载、融穿和断裂，独立碎块可以交给 Jolt 再被换热接回。单域实机，浅冰密集破裂仍偏重，视觉待评议。

**[固液主干 · 空间、来料和材料响应](docs/art_assets/evidence/foundation/README.md)**　[17.6 秒操作对照](docs/art_assets/evidence/foundation/controls.mp4) · [约 30 秒实机](docs/art_assets/evidence/foundation/showcase.mp4) · [白模与参考光同步](docs/art_assets/evidence/foundation/paired.mp4) · [开关局部定向](docs/art_assets/evidence/foundation/gate.jpg) · [只改取热](docs/art_assets/evidence/foundation/path.jpg) · [打开检视台](game/README.md#固液相界检视台) · [技术清单](docs/art_assets/v2/matter_foundation.md)。原位冻结延续水形，普通供冰按接纳量增厚。只有单独加入方向干预，合适的来料才会长出晶刃。单活动域实机，影片在本机，待审美评议。

**[Ⅲ · 晶刃生长、冻接与回融](docs/art_assets/evidence/accretion/README.md)**　[实机原速](docs/art_assets/evidence/accretion/showcase.mp4) · [白模与参考光并排](docs/art_assets/evidence/accretion/paired.mp4) · [《冰崩》](docs/art_assets/evidence/accretion/ridge.jpg) · [任意点选旧冰面](docs/art_assets/evidence/accretion/reaim.jpg) · [打开检视台](game/README.md#固液相界检视台) · [四批路线与清单](docs/art_assets/v2/accretion_front.md)。第 7–14 组接在原有固液相界上。单活动域，影片留在本机，待审美评议。

**[Ⅱ · 存水起浪、冻结和落地](docs/art_assets/evidence/impulse/README.md)**　[原速](docs/art_assets/evidence/impulse/surge.mp4) · [只改换热的同机位慢放](docs/art_assets/evidence/impulse/comparison.mp4) · [四组输入](docs/art_assets/evidence/impulse/inputs.mp4) · [进入检视台](game/README.md#固液相界检视台) · [工程交接](docs/art_assets/v2/phase_front.md)。第 1 组从有限存水起步，撤力后冲入冷区。其余组的[悬水与融口排水](docs/art_assets/evidence/phase_front/README.md)保留首轮记录。单活动域，待审美评议。

**[冰的实时表现 Ⅰ · Blender 与 Godot 同机位](docs/art_assets/evidence/solid_optics/comparison.jpg)**　[白模、近景与曲面复用](docs/art_assets/evidence/solid_optics/README.md) · [12 秒实机环绕，本机影片](docs/art_assets/evidence/solid_optics/orbit.mp4) · [独立检视](game/README.md#冰的实时表现) · [五批路线和交付清单](docs/art_assets/v2/solid_optics.md)。Ⅰ验证冰的光学，造型沿用离线参照。

**[B1 留档 · 冰晶簇从地面长出，8 秒实机](docs/art_assets/evidence/crystal_growth/cluster.mp4)**　[冰缝如何冻接、融开与再接，19.7 秒](docs/art_assets/evidence/crystal_growth/interface.mp4) · [同机位白模与材质](docs/art_assets/evidence/crystal_growth/README.md) · [打开检视场景](game/README.md#冰晶生长与冻接) · [B1–B5 路线和清单](docs/art_assets/v2/crystal_growth.md) · [DSL 复拼](docs/v0.5/flow_contract.md#局部生长与水的接力)。本机影片。B1 视觉已退回，原 B2–B5 暂停。

**[A 归档 · 冰缝怎样冻住、融开再接上 · 32.5 秒实机](docs/art_assets/evidence/formation_history/formation_history.mp4)**　[旧版与当前版](docs/art_assets/evidence/formation_history/contact.jpg) · [白模、对照与实机读数](docs/art_assets/evidence/formation_history/README.md) · [F10 操作](game/README.md#冰的接缝与形成历史) · [三批计划与交接清单](docs/art_assets/v2/formation_history.md)。影片保存在本机。

**[上一版 · 冰的生长、融断与金属重熔 · 25 秒实机](docs/art_assets/evidence/solid_growth/solid_growth.mp4)**　[同量供给的五种结果](docs/art_assets/evidence/solid_growth/growth.jpg) · [同机位白模与材质](docs/art_assets/evidence/solid_growth/README.md) · [F10 操作](game/README.md#冰的生长与跨材料冻融) · [DSL 组合](docs/v0.5/flow_contract.md#固相供给和按相接手) · [技术交接](docs/art_assets/v2/solid_growth.md)。影片按仓库惯例存放在本机。

**[悬水结冰、落地断开和局部融化](docs/art_assets/evidence/matter_phase/freeze.mp4)**　[同机位看冰如何改变来水](docs/art_assets/evidence/matter_phase/flow_pair.mp4) · [水汽如何凝回水滴](docs/art_assets/evidence/matter_phase/cycle.mp4) · [剖面与操作](docs/art_assets/evidence/matter_phase/README.md) · [第四阶段清单](docs/art_assets/v2/matter_phase.md)

**[借一场雨 · 11.4 秒实机](docs/art_assets/evidence/flow_precipitation/rain.mp4)**　收拢空中的雨，停供，移到池上方，牵开后松手。[同一场雨与晴天造雨的并排录像](docs/art_assets/evidence/flow_precipitation/pair.mp4) · [F10 操作](game/README.md) · [液体阶段交接](docs/art_assets/v2/liquid_handoff.md) · [从已学条款重组](docs/v0.5/flow_contract.md)

**[空间涌泉 · 实机](docs/art_assets/evidence/flow_supply/outlet.mp4)**　从干池旁的光隙涌出，改变出口朝向，停供后继续牵引空中的水。[只换受力的并排录像](docs/art_assets/evidence/flow_supply/pair.mp4) · [画面与测量边界](docs/art_assets/evidence/flow_supply/README.md) · [启动与操作](game/README.md) · [供给与出口清单](docs/art_assets/v2/flow_supply.md)

**[水里的气泡 · 16 秒](docs/art_assets/evidence/flow_resolution/air.mp4)**　左边看水，右边只看同一时刻的气泡。先看 8 L，再看 960 L。停供后，水里还有哪些地方会把空气卷进去？

**[石池实机 · 18.9 秒](docs/art_assets/evidence/flow_resolution/cistern.mp4)**　从有限水源取水，牵开、分离、汇合、落地、再提起，最后大部分回到原池。[同机位白模与参考光](docs/art_assets/evidence/flow_resolution/comparison.jpg) · [只换光学](docs/art_assets/evidence/flow_resolution/optics.jpg) · [F10 操作](game/README.md) · [复拼条款](docs/v0.5/flow_contract.md) · [六项交付清单](docs/art_assets/v2/flow_resolution.md)

第一批留档　[四种约束同屏](docs/art_assets/evidence/flow_constraints/boundary.mp4) · [内流剖面](docs/art_assets/evidence/flow_constraints/circulation.mp4) · [两批清单](docs/art_assets/v2/flow_constraints.md)

**[语言提案《河流记得旧路》](docs/v0.5/world_response_design.md) · [断渠实验与制作交接](docs/art_assets/v2/river_study.md)**　横版样场里，按 `P` 看同一位置落下的两只空心铜球。试试只撤掉一小段支撑，或者让上游的水慢下来。[同机位六帧](docs/art_assets/evidence/sluice/river.jpg) · [四种操作](docs/art_assets/evidence/sluice/river_choices.jpg)。主场景仍为斜俯视中庭。横版实验直接调用世界能力，暂限液态，未接入诗句编译。

</details>

## 查旧资料

[世界结构](docs/03_世界结构与废城探索.md) · [动作设计](docs/04_动作底盘、战斗与演出导演.md) · [早期技术选型](docs/05_Godot4技术架构与验证切片计划.md) · [旧资产目录](docs/art_assets/README.md) · [语言研究](docs/magic_language/README.md) · [沉星评议](docs/art_research/studies/01_revised/gravity-review.md) · [早期归档](archive/pre-v0.3/README.md)
