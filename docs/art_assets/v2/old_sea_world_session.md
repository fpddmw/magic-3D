# 旧海之下 · World Session 分段派工

[支线范围](execution_roadmap.md#playable-world) · [分工与清单](old_sea.md) · [插接与回传](old_sea.md#handoff) · [六张原图](../../art_research/studies/old_sea/README.md)

World 负责长期实景试场、人物和七组环境标杆。主线独立推进[魔法底层互动与演出](execution_roadmap.md#motion)。以下是同一会话的工作约定。用户只需描述想做的事，执行者自行读取、填写和检查，不要求用户复制提示词。

<a id="character-start"></a>
## 工作台与人物开工规程

先读 [AGENTS.md](../../../AGENTS.md)、[文档分工](../../../README.md#文档分工)、[设计总纲](../../01_设计哲学与总纲.md)、[主线计划开篇](execution_roadmap.md)和[人物停点](execution_roadmap.md#character-plan)、[World 分工](old_sea.md#owners)。恢复会话也要核对。**讨论、写文档、建工具、做人物分开判断。** 本页的模板、历史派工和旧文件都不授权制作。

| 当前委托 | 先打开 | 只按什么验收 |
|---|---|---|
| 基础设施 | [工作台规格](old_sea_workbench.md)、[实际入口](../../../tools/asset_pipeline/old_sea_world/workbench/README.md)、相应样本和原始工程 | 换输入、撤项、重开，主动制造一次应被拒绝的操作。工具记录放在工作台证据目录 |
| 人物造型 | [生产规程](old_sea_character_production.md)、[C0 原图](../evidence/old_sea/world/c0/README.md#approved)、最近一次可用父版的源件与图、[退回原因](rejected_assets_tech_specs.md#os-c1-faces) | 本阶段实际造型与演进记录。图不足就补图，形不成立就退修。发现工具缺口只记复现条件 |

同一条消息明确委托两项时，分成两份记录，分别收尾。只获一项时不顺带做另一项。用户指定检查或讨论即停在该处。以下文字供执行者直接使用。

**人物工作分解**　先定位[工作包](old_sea_character_wbs.csv)和[执行规则](old_sea_character_production.md#character-wbs)，再打开相应原件与否决项。用户不必提供编号。P03 只交工具，P04 才接真实角色，P09 只为第二角色重做应当独立的部分。执行者在原档案填写，不能等用户指出表里已经能查到的错误。

**P08 退回后的女装**　先按[整套造型与四次看样](old_sea_character_production.md#dress-form)核对 P12 的获派小节。旧 G02 的局部选择不得替代整套背面。第一阶段只在 05 的同一副本上检查穿法、轮廓和层次，记录先验、首个偏差、具体改动和最弱方向。停止在整套白模送评。后续技术预演、正式装配和用户决定分别记录。

```text
先写工作包、委托停点、已核实的父版和绝不能再出现的旧问题。
我能否给出一个可见的改变和一个足以否决它的反例？
先在最小局部看反例。若工具和角色用的驱动不同，我先定位断点。
我会核对实包、撤一项、换一次输入，再看同机位原速对照和最差视角。
发现旧病复发即退回。把原因、版本、受影响项和下一步写回原档案。
收尾分别说明工具验证到哪、角色真正用到哪、哪里仍没解决、谁作了哪项决定。
```

**涉及动作时**先查[本批范围](execution_roadmap.md#character-plan)、[共用工具](old_sea_workbench.md#animation)和[动作规程](old_sea_character_production.md#motion)。沿用已交接的共用能力。修改工具时再按受影响范围复核跨身高与跨来源。按[八道工序](old_sea_character_production.md#combat-process)整组推进获派片段，分姿即进入引擎，评审和停点按本轮委托。分清人体白模、穿衣复验、实景接入和审美签收。旧版「临时动作」记录只代表当时的验证范围。

**复用顺序**　[共用操作](old_sea_workbench.md#body-integration)先在现有工作台、无身份样本和第二种输入上做通。人物只带入底网、设计约束、编辑与取舍。不要给下一个人物另建一套控制、裁片或档案入口。若通用能力还缺，记下从原入口怎样复现，按实际授权区分工具改动和人物改动。

**涉及 C2 时**先读[旧资产清点与迈步问题](../evidence/old_sea/world/c2/inventory/README.md)。工具查[实读范围](../evidence/old_sea/world/workbench/body-research/README.md)和[全身工具](old_sea_workbench.md#body)，只用独立试件。展示时先写明头身来源和用途，指出与人物母版分开的存放位置。新建的 hm08 自带头形，「保护当前头形」只作用于试件本身。人物查[全身生产规程](old_sea_character_production.md#body)，明确头版、支撑脚、持杖手、肩扣方向与检查相位。二维讨论稿标清推断和画面矛盾，停在图稿。旧 C2 生成入口会覆盖原工程和导出件，清点只重开原件，不能运行该入口。

**重开整身**　[分层整身与制衣](../../../tools/asset_pipeline/old_sea_world/workbench/README.md#layers)从原「全身造型」入口继续。[工具整合证据](../evidence/old_sea/world/workbench/production/index.html)的 `5–9` 是首页按键。上文的 hm08 说明限于原通用试件。使用已选人物时按对应工程的源件和保护记录另存，禁止用新建的库内头身代替已确认的版本。

### 工具任务提示词

```text
我只做本轮获派的工具能力。开工先写下使用者要完成的一个动作、可用旧样本、
第二种输入、预期失败的操作和停点。先从现有 Blender 面板和批量入口复现。
我在样本副本上改动。保存后关闭、重开，核对形体、附件、原件和证据是否对应。
再换输入，故意给错版本或少给一项材料，观察能否指出错误并保留草稿。
交操作路径、同机位前后图、失败例、能复用到哪里和未解决问题。交到获派项即停。
不能把旧人物的造型通过、改名、试色或新捏一组角色列作本轮成果。
```

**全身人物开工前**　先看[两路退回](rejected_assets_tech_specs.md#os-c2-body)与[校准体退回](rejected_assets_tech_specs.md#os-c2-calibration)，区分[八组图](old_sea_character_production.md#body-prep)、原件核查、重新适配、[人体分版](old_sea_character_production.md#body-sculpt)和穿装。明确头模、足底、支撑侧、持杖手及允许改变的量。C2.1 只交设计依据、图板与取舍。单独获派的原件核查保留雕刻层和普通细分同机位对照，既不决定选底也不试装角色。

### 人物任务提示词

```text
我只做获派的人物和阶段。先亲自打开设计原图、可用父版和上次退修图，
写明目标、允许改的结构、必须守住的关系、本步所需视角和停止条件。
先记依据再改形。用新版本保存，用同机位并排图检查主视图和最容易露出问题的视角。
我逐张看轮廓、关键点高度与角度、转面和阴影。工具能出图不代表我已经看过。
我记录最差视角、遗漏、反例和保留或退回理由。调参、顶点平滑与实际雕刻分别记。
缺父版、缺必要对照、图模不符或发现未解决的结构性退步时，保留草稿，
先在本轮范围内补证或修形。不得用试色、发型、表情、换镜头或功能演示遮盖问题。
我依次完成改前、制作、出图、自审、退修判断和归档。二维稿保留输入、提示词、读图偏差和采用依据。
我用生产规程的版本记录交接。只交亲自审过的结果。未通过的尝试明确标退修，
到用户要求的停点就停。只有用户能签收造型。我不代签，也不另起工作台开发任务。
```

**恢复与收尾**　工具任务复查[工具实测与边界](../evidence/old_sea/world/workbench/README.md)，人物任务从[版本记录](old_sea_character_production.md#record)核对最后保留版与未完草稿，不能按文件修改时间自动选底。第一次做设定用确认的原图作起点。没有可追溯历史的旧成品只列为旧样本。先补完当轮范围内缺失的工作，再在专题记录证据，更新[支线停点](execution_roadmap.md#character-plan)。所有制作仍受仓库写入边界、审美签收与不合格资产留档规则约束。

## 空间与地图的历史派工

下列两段分别用于 W0 和 W1。旧版把 W0 与 W1 连做的派工文本已撤回。

### W0　先看图纸

```text
你负责《旧海之下》的 World Session。本轮仅做 W0 空间设计。

先读 AGENTS.md、README.md 的文档分工、docs/01_设计哲学与总纲.md、docs/art_assets/v2/execution_roadmap.md 的开篇和试玩支线、docs/art_assets/v2/old_sea.md。逐张打开 docs/art_research/studies/old_sea/README.md 里的六张原图。

在 docs/art_assets/evidence/old_sea/world/site.md 交总平面、纵横剖面、两道水位、往返路线、三向视线、边界、构件尺寸和旧资产复用判断。岸边望湖与原地转身共用站位，登顶回望应能辨认来路和旧海岸。预留有真实底壁、出口和下游的水域。注明纸面估算和仍需实机验证的部分。

仅同步获派的支线文档和图纸。旧场景与代码只读，不开新线程或工作树，不写 Git。交图后停下讨论，用户确认前不建场景、不启动 W1。
```

### W1　仅在用户确认 W0 后使用

以[场地单](../evidence/old_sea/world/site.md)中用户确认的修订和意见为准。[评图选择](../evidence/old_sea/world/site.md#review)是供讨论的方案。只有下列任务获派后才写游戏文件。

```text
先复读项目协作约定、支线排期、空间技术约定、获确认的 W0 图纸与六张定调图。交付一张能亲自从内陆走到湖心遗迹顶上、再走回来的第三人称 3D 白模地图。全程可横移、绕行、回头，脚下踏实。保留辽阔水天、可替换结构、有限水域和独立石件的空间。禁止用背景图、隐形路、传送或锁镜头凑效果。

只写 game/art_lab/old_sea/、game/art_kit/environment/old_sea/、tools/asset_pipeline/old_sea_world/ 和 docs/art_assets/evidence/old_sea/world/。环境建模与试装由 World 统筹，本轮用独立可运行的白模。主线会话负责通用物质、运动干预、魔法演出和 DSL，双方不等待对方的生产进度。旧场景只读。不要改默认入口、共享代码或主线，不另开线程或工作树，不做 Git 写入。Godot 优先无焦点运行。

交付 OldSeaWorld.tscn、启动与操作说明、三向概念图与实机对照、同机位白模与参考光、连续往返证据、帧时和场地交接单。说明可走边界与未解决的问题。完成 W1 后停下给我看，暂不铺正式资产或接入魔法。
```
