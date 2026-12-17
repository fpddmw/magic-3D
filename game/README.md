# 游戏运行与资产检视

Godot 4.5 Forward+，Metal / Vulkan 与 Jolt 3D。主场景由 [project.godot](project.godot) 指向 [ShorelineWorld.tscn](art_lab/shoreline_world/ShorelineWorld.tscn)。以下从仓库根目录启动。其他环境把 `GODOT` 换为本机可执行文件。

```sh
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot
# 首次检出或需要重建导入缓存时执行
"$GODOT" --headless --path game --import
```

## 海岸与遗迹开放世界（默认主场景 · ShorelineWorld）

[两级模块化规范与验收](../docs/art_assets/v2/shoreline_modular_kit_spec.md) · [Batch 7 沙滩与草甸对比总板](../docs/art_assets/evidence/shoreline/batch7_open_world_beach_meadow_audit.jpg) · [L2 拼装验证板](../docs/art_assets/evidence/shoreline/modular_l2_prefabs_and_kitbash_proof.jpg)

```sh
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 \
    res://art_lab/shoreline_world/ShorelineWorld.tscn
```

- **移动与视角**：`WASD` + `Space` 移动与跳跃；`V` 在 **360° 第三人称自由环视**与 **52.5° 俯视 2.5D 战术视角**间切换；鼠标滚轮缩放距离。
- **检视控制**：`0–6` 切换预设视点；`C` 一键切换 `PURE_CLAY` 全局白模；`H` 显隐 HUD。

## 开阔 3D 废城俯瞰场景（方案 A · 第三人称自由视角）

[施工与验收台账](../docs/art_assets/v2/overlook_world_plan.md) · [白模对照](../docs/art_assets/evidence/overlook_world/clay_vs_lit.jpg) · [360° 四宫格](../docs/art_assets/evidence/overlook_world/vista_360_board.jpg)

```sh
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 \
    res://art_lab/overlook_world/OverlookWorld.tscn
```

- **移动与环视**：`WASD` 沿镜头水平方向行走、`Shift` 奔跑；左/右鼠标拖拽（或方向键、`Q`/`E`）360° 自由环视，鼠标滚轮缩放距离（`2.4–12.0 m`）。
- **视角与检视**：`0` 切回第三人称自由跟随、`1–5` 切换主视野 / 上廊俯瞰 / 悬崖深谷 / 180° 反向 / 近景水池特写；`C` 一键切换 `PURE_CLAY` 全局白模；`H` 开关左上角帧时 HUD。

## 固液相界检视台

**[第 4 批结构参与世界 · 118–141](../docs/art_assets/evidence/structure_world/README.md)**　[51 秒实机](../docs/art_assets/evidence/structure_world/structure_world.mp4) · [白模与参考光](../docs/art_assets/evidence/structure_world/clay_light.mp4) · [只改一个输入](../docs/art_assets/evidence/structure_world/change_one_input.mp4) · [技术路线](../docs/art_assets/v2/structure_and_custody.md#live)

首次运行先按本节下方命令构建原生库。示例从两处错位支脚开始，观察材料接合、在上方续长和偏载后的脱落。

```sh
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 139 --pause --clay
```

按空格播放，`C` 切换白模和参考光，`I` 按连通体着色，`H` 隐藏操作面板。`.` 单步，`Shift+.` 十步。切换到相邻输入用 `[` 和 `]`。要改变落点，移动施力参照后按 `E` 新增配重。支座操作按登记顺序，`U` 切末个，`Shift+U` 切首个。

- **118–121、141**　118 等角色走上去再用 WASD。119 少供料。120 和 121 同一落差只改落点，141 的角色落在两片上。122、123 看第二颗球是否通过。124、125 只改撞击高度。
- **126–130**　126、127 在第 378 步看局部开裂，继续十步看哪一组仍然连着。128 在配重静止后按 `U`，再与 129 自动撤支、130 保留支座局部加热比较。
- **131–133**　从第 240 步观察裂缝。133 在第 622 步后按 `K` 可以阻止余下的主动取热。保留取热时，等到第 635 步附近再按 `I` 看连接。694 步后撤托，再落下配重。
- **134–140**　134、135 用 `O` 开关刚体委派。136、137 看根部与上部如何分别受力。138 在冻结的水上继续供冰。139、140 连续对照小球是否穿过和上方晶枝何时脱落。

118–141 默认接入结构。要直接复用没有启用结构的旧组，将启动参数改成 `--desk 110 --world`，再看 111。原组只提供接合条件，能否通行还取决于净空、厚度、支撑和载荷。

**[第 3 批固体造型与生长 · 102–117](../docs/art_assets/evidence/solid_morphology/README.md)**　[实机](../docs/art_assets/evidence/solid_morphology/solid_morphology.mp4) · [撤项](../docs/art_assets/evidence/solid_morphology/change_one_input.mp4) · [自己复拼](../docs/v0.5/flow_contract.md#solid-growth)

使用下方构建命令后，将最后的参数换为 `--desk 106 --pause --clay`。空格起停，`.` 走一步，`Shift+.` 走十步，`C` 在白模与材质之间切换。`H` 隐藏面板。用 `--clean` 直接看证据中的取景。按 `[` 和 `]` 换组，按 `PgUp`、`PgDn` 翻页。重新点选组号恢复这组初始设置。

- 102–105 看截面如何影响体积。105 先停供，再换向，再供料，最后撤托。试着在第一次停供时用 `G` 关受力。
- 106、107 看地面增生。106 开始前按 `J` 关定向，保留来料。另开一轮用 `--flow-lps 22` 减少供量。108、109 比较限定厚度和放开厚度。110、111 看第二处支点提前断供留下的缝。
- 112–114 看水沿面再冻。112 前进 26 步后按 `K`，保留最初的冰，撤去之后的主动换热。113 看倾斜面与挂水。114 按三次 `Tab` 切到分相，`X` 剖开，Shift 加滚轮移动切面。青绿表示液体，灰蓝表示冰。
- 115 先看第 95 步的原位冻结，再看补料、换向、停供。第 236、265、288 步可对照局部融化和再冻。116、117 比较创生和库存。117 加 `--flow-empty` 可看缺水。库存与创生两路有各自通过准入的供给上限。

**[第 2 批固液相变 · 第 89–101 组](../docs/art_assets/evidence/phase_continuity/README.md)**　[完整实机](../docs/art_assets/evidence/phase_continuity/phase_continuity.mp4) · [剖面](../docs/art_assets/evidence/phase_continuity/through_ice.mp4) · [只改一项](../docs/art_assets/evidence/phase_continuity/change_one_input.mp4) · [相态筛选](../docs/v0.5/flow_contract.md#flow-phase-filter)

按下方命令重建原生库，启动参数用 `--desk 89 --pause`。按三次 `Tab` 切到分相，`X` 剖开，空格走停。按 `.` 单步。按 `[` 和 `]` 换组，`PgUp`、`PgDn` 翻组页。普通左拖滑条会接管输入。在按图自动演进的组，**按住 Shift 开始左拖滑条**只改这一条的操作上限，保留其余录入动作和入口开关。开度为零不跳过前置过程的计时。重新点组号恢复初始输入。

- 89 先播放一遍。重新选组并暂停，将 `heat` 用 Shift 左拖至零，再看第 210 步。另一轮只关 `again`，看第 242 步。三次分别看到开口排水后再冻、留芯、排水后仍流动。
- 90–94 依次复看涌柱、弯流、旋环、水幕和浪。93 与 100 改变移动边界的时机，92 与 101 改变第一次取热的强度。95、98、99 对照接触、脉冲与错开。
- 96 在第 198 步暂停，Shift 左拖 `heat` 到零，比较撤去第二次供热后的再聚。此对照较慢。97 在下落前只关 `heat`，看完整冰体如何落地。需要改动锚点时用 `B` 接管。

**[第 1 批液体运动 · 第 81–88 组](../docs/art_assets/evidence/liquid_motion/README.md)**　[连续改形](../docs/art_assets/evidence/liquid_motion/one_batch.mp4) · [改一项输入](../docs/art_assets/evidence/liquid_motion/change_one_input.mp4) · [自己复拼](../docs/v0.5/flow_contract.md#flow-motion)

按下方命令重建原生库后，将末尾改成 `--desk 87` 直接看同一批水连续接力。也可以从 IceAtomStudio 按 `Shift+F10` 进入相界工坊，用 `PgUp`、`PgDn` 翻页点组号。

- 81–86 依次看聚水、涌柱、复弯、环流、展幕与卷浪。试 `--desk 81 --flow-litres 8`、`--desk 84 --flow-lps 27` 改库存和供量。借水组加 `--flow-empty` 会报告缺水。启动时可加 `--pause --clay` 看白模。
- 85 在开口出现时按 `B` 接管，按 `P` 切到副锚。右拖移动，`Shift` 加右拖转向，`Ctrl` 加滚轮改深度。观察旧开口能否被后续来水补上。`V` 接管并开关入口，`G` 切换施力，`Enter` 松手，`Delete` 中断。接管会停止后续工坊输入。
- 88 在浪面局部取热。按 `K` 后按 `R` 用原操作重放，比较没有冷源的同一张图。参考光下按 `Shift+Tab` 看液相速度及屏幕投影方向，`C` 切白模，`X` 剖面，`Y` 切正式俯角。

**[Ⅵ-A 回补 H1–H5](../docs/v0.5/thermal_interfaces.md)**　[34 秒实机](../docs/art_assets/evidence/thermal_interfaces/thermal_interfaces.mp4) · [白模、剖面和观察](../docs/art_assets/evidence/thermal_interfaces/README.md) · [离线复拼](../tools/magic_dsl_v0_5/README.md#heat-at-an-interface)

在仓库根目录执行。更新原生源码后先重建与 Godot 版本匹配的库。首次导入见本页开头。已经运行的实例需要重启才能重新加载原生库。

```sh
export GODOT="$PWD/.local/godot/Godot.app/Contents/MacOS/Godot"
game/world_law/capabilities/quadrature/build.sh
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 68
```

- 比较第 47、68 组的落点脉冲与持续接触，再看第 69、70、79、80 组的角色转向、干地、弹起和换人。按 `I` 可在已连接刚体世界的组查看连通体。用 `K` 关闭施法换热，`Delete` 撤销已启动的构筑。原有的冰不会随之删除。
- 第 61–64 组在同一处从水面、底面、体积和已有相界取热。第 65–67 组继续推水、增厚或融孔。`C` 切白模，`Tab` 三次分相，`X` 剖开。参考光下按 `Shift+Tab` 到液相速度。深蓝接近静止，青色约 0.07 m/s，金色约 0.30 m/s 及以上。
- 第 71–73 组只放入库存和普通物体。看左侧物温与接触状态。第 74 组先结冰再放热物，第 75 组换成金属。第 76–78 组建议附加 `--pause`，按八次 `.`，再切分相和剖面观察完全浸入水中的作用区。
- `R` 重放，`[` 和 `]` 换组，空格暂停，`Shift+.` 前进十步，`H` 收起面板。`--flow-empty` 会让依赖现场存水的输入停在缺水提示。`--flow-study` 接受另一张准入图，原组只提供初始世界和可用绑定。

[Ⅵ-A 技术路线与复拼](../docs/v0.5/material_processes.md) · [实机短片、白模与观察记录](../docs/art_assets/evidence/material_processes/README.md) · [界面](../docs/art_assets/evidence/material_processes/studio.jpg)

`--desk 40` 从悬水开始。水聚起后按 `B` 接管，在水团仍受承托时按 `Enter`。第 41 组换为原地取热，适合重复同一输入。另一轮按 `Delete` 撤销，已进入世界的水继续下落。`--desk 45 --flow-empty` 可以撤走外界降雨。`--flow-empty` 去掉现场初始库存和降雨，仍保留构筑明确取得的创生权。`--flow-study` 接受外部完整图，入口条件仍由所在组提供。

[Ⅴ 六批交付](../docs/art_assets/v2/material_response.md) · [白模、参考光和影片](../docs/art_assets/evidence/material_response/README.md) · [操作面板](../docs/art_assets/evidence/material_response/studio31.jpg) · [雪量与局部风](../docs/art_assets/evidence/material_response/studio34.jpg) · [熔融金属](../docs/art_assets/evidence/material_response/studio36.jpg)

**从第 31 组开始。** 在仓库根目录运行下方命令，或在 IceAtomStudio 按 `Shift+F10`。先按 `C` 看白模，再按 `C` 和 `R` 看相同输入的参考光。按 `J` 后按 `R`，同一入口会长成宽脊。页底点组号恢复物理开关。`]` 依次进入停供续长、转向续生、雪与回流。第 34 组按 `\` 再按 `R` 只去掉局部风。第 36 组在原有固体上接力浇注，换到 37、38 可比较相同圆口的两种材料。

```sh
.local/godot/Godot.app/Contents/MacOS/Godot --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 31
```


[Ⅳ 固体进入共享世界](../docs/art_assets/evidence/structure/README.md) · [40 秒同机位实机](../docs/art_assets/evidence/structure/structure.mp4) · [操作面板](../docs/art_assets/evidence/structure/studio.jpg) · [四批清单](../docs/art_assets/v2/structure_and_custody.md)

**查看上一批的受载与断裂。** 选第 23 组，运行下方命令，空格继续，在台内时间 3.3–3.8 秒暂停。按住 `Option / Alt` 左击右支座上方的冰面，金色释放标记会跟着移动。空格继续。按 `R` 恢复跨中落点，再比较两次。点击改变下一颗竖直落下的配重的水平位置，保留质量、高度和其余录入。按 `B` 接管后不再有预定落锤，用 `E` 手动放置。

```sh
.local/godot/Godot.app/Contents/MacOS/Godot --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 23 --pause
```

**再试第 28 组。** 保持自动输入，按 `I` 看两块先分开、补料后同色、加热后再分开。关 `K` 后按 `R`，热端不再融去补料。约 6.85 秒撤力后薄接头仍可能断。第 22–30 组默认耦合世界。先前 1–21 组保留原模式，在命令末尾加 `--world` 可让同一输入参加结构求解。

[固液主干检视记录](../docs/art_assets/evidence/foundation/README.md) · [同机位操作对照](../docs/art_assets/evidence/foundation/controls.mp4) · [白模与参考光](../docs/art_assets/evidence/foundation/paired.mp4) · [面板](../docs/art_assets/evidence/foundation/studio.jpg) · [方向开关](../docs/art_assets/evidence/foundation/gate.jpg) · [路径取热](../docs/art_assets/evidence/foundation/path.jpg) · [供料与接续的装配方式](../docs/v0.5/flow_contract.md#已有表面与定向供料)

[Ⅲ 早期实机](../docs/art_assets/evidence/accretion/README.md) · [同机位白模和参考光](../docs/art_assets/evidence/accretion/paired.mp4) · [自行选面续长](../docs/art_assets/evidence/accretion/reaim.jpg) · [Ⅲ 技术交接](../docs/art_assets/v2/accretion_front.md) · [装配附着与取水](../docs/v0.5/flow_contract.md#已有表面与定向供料)

[存水起浪与换热对照](../docs/art_assets/evidence/impulse/README.md) · [首轮悬水和开孔](../docs/art_assets/evidence/phase_front/README.md) · [输入记录](art_lab/atomic_studio/hydric/phase_desks.json) · [复拼一张新图](../docs/v0.5/flow_contract.md#连续出口与固液相界) · [技术交接](../docs/art_assets/v2/phase_front.md)

从 [IceAtomStudio](art_lab/atomic_studio/IceAtomStudio.tscn) 按 `Shift+F10`，或直接打开 [PhaseFrontStudio](art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn) 按 F6。原来的 F10 连续流体检视仍可用。独立启动用下方命令，默认第 31 组看恒流凝生。`--desk 15` 看普通增厚。`--desk 16` 看同一入口的局部定向，`--desk 18` 看路径引流和冻结，`--desk 11` 看融开与再接，`--desk 2` 看闭壳排水。本批精细域内部版本为 `0x49493409`。请按本节构建命令更新原生库，再从声明和初态重放。旧版中间状态不可直接读取。

```sh
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 16
```

本机使用 Godot 4.5.1 Forward+、Metal 与 Apple Silicon。已有本机原生库。首次检出缺库或改动数值核时，使用下方命令从源码构建。需要 C++17 编译器。构建脚本也列出 Linux x86_64 目标，本批没有在该平台实测。若首次导入还没有生成 `moving_interfaces.glsl` 的计算着色器缓存，请用支持 Forward+ 的编辑器打开一次工程。

```sh
GODOT="$PWD/.local/godot/Godot.app/Contents/MacOS/Godot" game/world_law/capabilities/quadrature/build.sh
```

| 操作 | 效果 |
|---|---|
| `1` 至 `6` | 重开涌浪、悬水、水柱、分流、浅滩、偏流，同时恢复施力、换热和定向开关。初始为原速。第 1 组自带现场存水，录入结束后继续运动。第 2–6 组在记录末尾暂停 |
| `7`、`8`、`9`、`0` | 浪脊取水、冰崩、悬水附晶、柱侧附晶 |
| `[`、`]` 或底部按钮 | 循环 141 组。`PageUp` 和 `PageDown` 只切换底部检视组列表。第 11–14 组为冻接回融、冰沿增厚、水幕覆冰和浪脊创生。第 15–21 组依次为展宽、局部定向、升流、循流、横生、融孔和深涌。第 1、7、14、21 组到录入末尾后仍会运动 |
| 第 22–30 组 | 过桥、压裂回融、撤去支点、融孔穿落、晶簇受载、晶刃折断、断口再接、冰壳落地、踏上浅冰 |
| 第 31–39 组 | 恒流、停供续长、转向、雪与回流、熔流冷铸、接续浇注、同圆口凝冰与凝铸、凝铸落体 |
| 第 40–45 组 | 松手随物换热、原地换热、持续截雨、只截当前、随动汇聚、停供后结冰 |
| 第 46–52 组 | 角色、配重、绕行，沿介质连续或间歇取热，回看路径、连接两端 |
| 第 53–60 组 | 冰与金属回融、切向与向内凝生、施加载荷与撤去载荷、只选一次与沿途纳入 |
| 第 61–101 组 | 界面换热与连续接触、液体运动和固液相变连续性 |
| 第 102–141 组 | 102–117 检视凝生与附着。118–141 加入通行、冲击、局部损伤、回融再接及运动托管 |
| `Enter`、`Delete` | 接管后松开当前活动节点，或撤销整图。松手可启动已声明的后继，撤销不启动后继 |
| `Z` | 水系逐件看碎冰屑、霜粉，天气场另有空中雪粒和地面积雪，再按回到综合。`C` 可看各自的白模。与换热、供料和载荷独立 |
| `Q`、`,`、`M`、`N` | 在相界台分别切换碎屑、霜粉、声音与雪的展示。隐藏雪仍有质量。检查声响请回到正常参考光并播放。按键只用于资产检视 |
| `\` | 在有天气的组切换局部风。与 `K` 分开，可以保留基础降雪和大气运动只看其中一个变化 |
| `E`、`Shift+E`、`WASD` | 在施力参照上方增加 76 公斤配重或放置 1.80 米、74 公斤的检视角色，手动行走。手动走位只覆盖角色的录入移动 |
| `U`、`Shift+U`、`O`、`I` | 有支座时切换末个或首个支座，开关按块委派 Jolt，切换连通体着色。暂停时力学变化在下一物理步生效 |
| `Shift+左键`、`Ctrl/Command+Shift+左键` | 前者把出口放在点中的冰面并接管，后者放置当前用 P 选中的参照，例如热端。朝向取命中面的法向。点选本身不供料 |
| `F` | 翻页看可接手同批物质的构筑，点右侧按钮接力。已形成的物质继续留在现场 |
| `空格`、`.`、`Shift+.`、`T` | 暂停或继续、推进一步或十步、切换速度。一步固定为 1/60 秒 |
| `R`、`B` | 保留 G、K、J 和局部风的状态重放、接管后续输入。暂停也能接管。右侧只列可接手同一批物质的构筑 |
| `G`、`K`、`J` | 分别开关机械作用、冷热交换和定向凝结，继续回放其余输入。J 只影响图中已装配的方向作用。重力、接触和介质间传热继续计算 |
| `V` | 有取水或创生入口时接管并开关供给。第 1、21 组直接操作现场存水 |
| `P`、右拖、`Ctrl+滚轮`、`Shift+右拖` | 选择作用参照，平移、调整纵深或转向。热端圆圈表示作用半径，冷端框显示冷区与取景焦平面的交线 |
| 左拖、中拖、滚轮、`Home`、`Y` | 环绕、平移、推拉、复位、切至 52.5° 俯角。俯角检视仍保留当前放大倍率 |
| `C`、`Tab`、`X`、`Shift+滚轮`、`L`、`H` | 白模、循环检查各相与光程、切剖面、移动剖面、换光、隐藏或显示面板。F10 返回上一层 |

**只改一项的重放**　第 16 组先按默认录入看一遍，再按 `J` 和 `R`。偏好关闭后，供料仍会把宽面推高。第 18 组先观察撤力后的落地与排水，再按 `K` 和 `R`。没有换热时弯曲的水流会散落。点组号可恢复初始开关。暂停后按 `B`，手调供量和定向，或用 `P` 选择热端再贴到刚长出的冰面，单步检查。

**从自己选的位置续长**　按 `8`，等到 4.70 秒暂停，按住 Shift 点主刃的宽面。右侧用 `F` 找到「附着 · 展宽」并点选，打开抵消自重和减速，供给上限拉到约八成，给热或取热保持关闭。按 `Shift+.` 数次看新料延伸，按 `V` 关阀。左拖换面，按 `C` 对照白模。想保留冰球的弧面，可在第 9 组结壳后换「沿面 · 创生」，让定向保持关闭。移动或旋转入口只改变后续来料。选择「凝生」则允许在没有旧冰的地方用授权来源投料。

**观察来源和支撑**　按 `7` 看初始 68 L 存水，再看第 14 组等量的授权创生。留意左侧的取入、创生和取热。第 7 组按 `K` 后 `R`，失去取热时没有可用的旧冰，也无法把取水变成新固体。第 8 组按 `G` 后 `R`，观察失去托举对高刃的影响。第 11 组可在首次冻接后用 `B` 接管，移动热端或单独开启给热。

**第 1 组的对照**　按 `1` 看默认输入，按 `K` 再按 `R` 只关换热重放。再按 `1` 恢复，按 `G` 再按 `R` 看仅有存水和冷区的结果。左上显示每步施力回执的冲量大小之和、累计取热与累计创生。右侧的百分比和功率表示输入开度和上限。按 `Tab` 三次看分相，浅蓝为冰，青绿为水。取景之外的操作可用 `Home` 恢复。加 `--flow-empty` 冷启动应显示无存水。

**第 2 组的对照**　加上 `--desk 2 --pause`，按 19 次 `Shift+.` 到第 190 步。直接继续会在下一步打开热端。在同一处按 `B` 再继续，热端保持关闭。两组都已先撤掉对液芯的托举。按 `Tab` 三次，再按 `X` 比较水位。孔偏向一侧，可左拖转动剖面。

附加参数 `--clean`、`--clay`、`--pause` 控制初始检视。`--flow-litres` 和 `--flow-lps` 调整检视域容量与供给上限，不会放宽已准入构筑。换容量会同时改变局部采样间距和检视用的导向尺度。`--flow-empty` 清空现水池。`--flow-study` 读入单独导出的 JSON，停用自动输入。按键仅在本检视台生效。

## 冰的实时表现

[Godot 与 Blender 同机位](../docs/art_assets/evidence/solid_optics/README.md) · [五批路线与清单](../docs/art_assets/v2/solid_optics.md) · [《冰崩》源文件](../docs/art_research/studies/ice_sculpture/Calving.blend)

打开 [OpticalStudy](art_lab/atomic_studio/hydric/solids/OpticalStudy.tscn) 按 F6，或在仓库根目录启动。独立运行采用 1920 × 1200 视口。默认隐藏读数。

```sh
"$GODOT" --path game --rendering-method forward_plus --resolution 1600x1000 \
    res://art_lab/atomic_studio/hydric/solids/OpticalStudy.tscn
```

- 按 `H` 看尺寸、光学参数与按键。`1–7` 依次回到主图、水平、侧翼、俯视、背面、近景与斜上方。左拖环视，滚轮调整距离。
- `C` 切换白模。`Tab` 在冰脊、大曲面、五分之一线性尺度的曲面间循环。两件曲面复用已有的 [drop.glb](art_kit/A_carriers/hydric/drop.glb) 并自动取景。`D` 看光程，红色代表视线折入后的累计冰厚，绿色代表射向棚灯的累计冰厚。
- `L` 将棚光转 60°。`W / A / S` 每次增加 0.05 湿润、夹气、细裂强度，按住可连续调节。`Shift` 反向转灯或减量。`R` 保留试件，复位材质、灯和镜头。
- 这三件都是静态校准件。正式法术不引用这些外壳或灯光。旧 F10、物理与 DSL 保持原状。

## 已合并或退役的旧研究入口

> 原 `CrystalStudy`、`NucleusStudy`、`InterfaceStudy`、`SolidStudy`、`MeltStudy`、`PhaseStudy`、`ThermalContact` 等 F10 阶段包装场景已于 2026-12-17 统一收口并退役，全部 1–141 组均可在上文 [PhaseFrontStudio.tscn](art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn) 通过 `--desk N` 直接载入与对照；原静态证据与操作记录保留在 [cleanup_record.md](../docs/art_assets/v2/cleanup_record.md) 与 Git 历史中。

## 借雨与造雨 · F10 降雨检视

[连续录像](../docs/art_assets/evidence/flow_precipitation/rain.mp4) · [两组对照](../docs/art_assets/evidence/flow_precipitation/pair.mp4) · [逐步复现](../docs/art_assets/evidence/flow_precipitation/README.md) · [液体总交接](../docs/art_assets/v2/liquid_handoff.md)

在编辑器打开 [PrecipitationStudy](art_lab/atomic_studio/hydric/PrecipitationStudy.tscn) 按 F6，或从根目录启动。

~~~sh
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 \
    res://art_lab/atomic_studio/hydric/PrecipitationStudy.tscn
~~~

开场已有雨在落，默认会开始截取。先按 **Z** 看近景，约三秒后按 **E** 关闭截取。看在途的水继续汇合，然后按 **F** 松手。按退格重开。要让雨先落一会儿，重开时马上按 E，等看清雨滴后再按一次。每次构筑有 30 秒维持上限。

| 操作 | 观察 |
|---|---|
| M | 借用自然雨。WASD 在参考光下横移收集范围。左拖另移受力目标，Shift 左拖在水平面内移动 |
| [ 与 ] | 自然雨强每次减、增 24 mm/h，范围 0–600。降到零后旧雨仍有飞行时间 |
| O 与 Shift O | 付费面源。O 只供给，Shift O 接上抵重、内限和导向。要从空场比较两种输入，选好后各按一次退格 |
| E、K、F | 分别切入口、切持续作用、释放或重施。停止截取后天气仍在。关力时已有水继续受重力 |
| 8，再按 1、2、4 | 在当前批次上换到牵分图，分别切换牵开、压向平面、背向分离。此时没有取水条款 |
| 逗号、I、C | 只调雨滴显示密度，轮看单件，切白模。Z 近看，滚轮缩放，右拖环视 |
| /、退格、L | 装卸半幅石盖并重开、原设置重开、切容量重开。P 暂停，H 隐藏界面，T 切到参数台 |
| 5、9、Y、0 | 池水、活动涌泉、定点涌泉、启动时读入的图。换物质批次会重建实验，相同批次尽量沿用在场的水 |

从 F10 其它检视台切到同一批也可按 M 或 O。**已有池水、自然降雨、显式创生分别记账**。启动命令末尾可加 `-- --rain-mm-h 0` 看晴天借雨，或加 `-- --flow-cover` 看遮挡。`--flow-empty` 只清空初始池水。面源直接向下出水，收入多少还取决于下游作用。按键只属于检视台。主场景没有新增战斗按键。

## 空间涌泉 · F10 干池实验

```sh
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 res://art_lab/atomic_studio/hydric/OutletStudy.tscn
```

也可在编辑器里打开 [OutletStudy.tscn](art_lab/atomic_studio/hydric/OutletStudy.tscn) 按 F6。这个场景继承原检视台，预装 [jet.json](data/magic_v0_5/flow/admitted/jet.json)，左池空，工作容量 64 L。没有角色或道具。开场留意第一股水如何卷回，再试以下操作。[实机录像](../docs/art_assets/evidence/flow_supply/outlet.mp4) · [同机位对照](../docs/art_assets/evidence/flow_supply/compare.jpg)

| 想看什么 | 操作 |
|---|---|
| 只有初动量时会怎样 | 退格重开，随即按 K 关掉持续受力。水依然涌出，重力和碰撞仍在。再按 K 恢复 |
| 出口和牵引点分开移动 | 在场景里用 WASD 平移活动出口，Alt 加左拖可升降，Alt 加滚轮转动方向。单独左拖移动目标。按住 Shift 把拖动平面改为水平 |
| 同一批水转交别的作用 | 第二股涌出时按 E 关口，待水尾脱离再按 8。按 1、2 或 4 切换牵开、压向平面或分离。F 释放整张图，观察落水和湿膜 |
| 固定点与活动点 | Y 切到低速定点涌水，9 切到活动点，0 返回载入图。它们保留同批次的现水和账户余额。要从空场看，切换后按退格。退格会保留当前图，若刚用 8 接手，须先用 9 或 Y 选回有入口的图。若只想换位置绑定，见[同条款复拼](../docs/v0.5/flow_contract.md) |
| 空池借水 | 5、6、7 需要池水，此场景会提示池中无水。按 9 回来。要从有水的池子开始，启动下文的石池场景。跨来源批次会重开实验 |
| 分层复核 | P 暂停，N 开关全部出口光效，Shift 加 N 单独开关光屑。I 逐件查看，C 白模，Z 近看。T 在检视台与参考光场景之间切换，H 隐藏操作条。光源单件仅在有受光面的场景中可看 |

`--flow-empty` 把普通实验的左池设为空。涌泉入口默认容量 64 L，借池入口默认 960 L，雨区默认 8 L。新入口可以覆盖 `--flow-litres`、`--flow-lps` 和 `--flow-study`。创生按一秒可填满工作域的流量和已准入的峰值取小，瞬时开度另受阀门调制。容量、单次施法允许创生的总量和当前水量分别计算。

## 连续流体 · F10 检视与第三人称石池

```sh
# 第三人称，从角色肩后看水
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 res://art_lab/atomic_studio/hydric/CisternStudy.tscn

# 同一研究图，取 8 L，按每秒 2 L 供给。按 Z 近看，U 对照气泡。
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 res://art_lab/atomic_studio/hydric/CisternStudy.tscn -- --flow-litres 8 --flow-lps 2

# 单件检视，显示力场和水量
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 res://art_lab/atomic_studio/hydric/ContinuityStudio.tscn
```

石池、空间涌泉和雨区都是 F10 的不同开场。也可在 IceAtomStudio 按 F10 进入，Mac 可用 fn 加 F10。需要支持计算着色器的 Forward+ 设备。主场景和默认相机未变。

**石池看水**。先看左池有没有供水。按 Z 近看中间如何翻卷，等尾流离开池面后再等几秒。按 P 停住，用 U 轮换同一瞬间的正常材质、关掉离散气泡、只显示气泡。最后按 P 恢复。看水从拉伸到断开时先切 C，再切回参考光。见[16 秒同帧气泡对照](../docs/art_assets/evidence/flow_resolution/air.mp4)和[本轮清单](../docs/art_assets/v2/flow_resolution.md)。

`--flow-litres` 接受 1 至 960 的数值。石池未给出时取 960 L。`--flow-lps` 接受大于 0 且不超过 500 的数值，仍受准入图约束。省略时默认图按容量等比例开阀，初始用时约 2.9 秒。两个参数都可以和 `--flow-study` 一起给出。极低流量下，法术期限可能先于蓄满到来。

**石池操作**。开场自动从左池取水，满档约 2.9 秒到达活动域容量。约 1.5 秒按 E 关供，观察尾端离开池面。按 X，右拖到接近俯视，读[水面与剖面](../docs/art_assets/evidence/flow_constraints/circulation.mp4)。按 3 再按 E，只有新进的水改变偏向。退格可重开实验。

**操作参考[本轮石池录像](../docs/art_assets/evidence/flow_resolution/cistern.mp4)**。等取水结束，依次按 1、4、5，每次停约一秒。看中段变细、分成两团，再让它们相遇。按 F 撤力，看水落地。再按 F 重新施法，缓慢拖到原池上方，Shift 加左拖校正前后，按 F 松手。实际有多少回去取决于速度、落点、池沿和留下的水膜。鼠标和时机会改变结果。

**试拼另一张图**。[从条款生成 JSON 并启动](../docs/v0.5/flow_contract.md)。也可将已导出的图赋给 `ContinuityStudio` 的 `study`。自选图不要求特定的规则名。同一来源批次的示例与自选图共用水源、活动域与法力。按 0 回到已装入的自选图。

| 操作 | 作用 |
|---|---|
| 5、6、7、8 | 内限、外避、掠面、牵分。切换构筑重新准入，同一来源批次内保留现水与速度。8 只用现水 |
| G、B、J | 开关重力补偿、单侧边界和导向。6 的 J 改为向下驱动。开关只在对应条款存在时可用，任意命名的自选条款用滑杆 |
| E、3 | 供水开关、反向后续进水的偏心。沿口轴涌出时偏心为零。已蓄满时须先还水或重开实验。8 无入口 |
| 1、2、4 | 切到 8，并切换轴向牵引、向平面收束、反向分离。三者可叠加。8 初始只开重力补偿 |
| F、R | F 结束持续作用，再按会重新施法。R 在借水时切回 5，在创生时恢复当前或上一份供给图，复位约束与镜头，保留现水和开关供水状态 |
| 左拖、Shift 加左拖 | 沿经过施力中心的平面移动。Shift 加左拖改沿水平面移动 |
| 右拖、滚轮 | 环看、远近 |
| T、I | T 切换检视台与肩后。I 轮流看整体、流体、水源、飞沫、湿膜。借水时肩后多一档角色手势，创生时可查辉线、折光、光屑和照明 |
| WASD、空格 | 肩后移动，空闲时空格闪避。检视台 A、D 调力轴倾角，空格等同 F |
| X、C、V | 过施力中心的速度剖面、白模与材质、体积与扫掠及水深贡献。无流体时从单件模式切回。在检视台单看 D03 时 C 显示膜厚 |
| P、H | P 暂停世界步和角色，仍可转动相机。H 隐藏界面 |
| Z、滚轮 | Z 切换近看，按实验的物理尺度取景。滚轮可继续调节。肩后和检视台都支持 |
| U | 正常 → 关闭离散气泡 → 只看离散气泡。切换只改变显示，气泡仍在输运。按 P 可以同帧核对 |
| L、退格 | L 在 960、8、64 L 之间换量。退格沿用当前容量。两者都开新实验，重发初始库存与法力，保留镜头和显示模式。显式传入的每秒升数仍生效 |
| F10 | 回到 IceAtomStudio |

[并排看边界的影响](../docs/art_assets/evidence/flow_constraints/boundary.mp4) · [台面操作](../docs/art_assets/evidence/flow_constraints/desk.mp4) · [单件复核清单](../docs/art_assets/v2/flow_constraints.md) · [上版证据](../docs/art_assets/v2/continuous_water.md)

## 检视独立原子

```sh
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 res://art_lab/atomic_studio/IceAtomStudio.tscn
```

| 按键 | 作用 |
|---|---|
| `1`、`2`、`3`、`4` | 冰母件、地表覆层、渠道水冰、在途水流 |
| `5`、`6`、`7` | 石作、载体与断裂、局部事件 |
| `[`、`]` | 切换当前模式的子状态 |
| `V`、`C` | 切换白模与参考光，切换近景 |
| `F10`、`Shift+F10` | 连续流体与第三人称石池（`ContinuityStudio`）、固液相界主工坊（`PhaseFrontStudio`） |

在模式 4 按 `I` 轮换三列、侧视单件和斜俯视单件。单件下按 `[` / `]` 比较液态、薄壳和固态。按 `V` 看白模与参考光。这里是固定输入的单件检视。

> **已退役旧工坊**：横版 2.5D 明渠/水车线（`sluice/` 下的 `RiverStudy`、`MillStudy`、`SluiceStudy` 及其独占脚本与水体片元）及 F9 旧球体工坊（`HydricStudio`、`cohesive_volume.gd`）已于 2026-12-17 退役清理，历史证据（[sluice](../docs/art_assets/evidence/sluice/)、[river_study.md](../docs/art_assets/v2/river_study.md)、[mill_study.md](../docs/art_assets/v2/mill_study.md)、[belfry_study.md](../docs/art_assets/v2/belfry_study.md)）与 Git 提交记录均保留供回查；被 3D 场景复用的 `belfry/` 与 `valley/` 建筑构件原位保留。

## 运行现有中庭

```sh
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 res://art_lab/courtyard_slice/CourtyardSlice.tscn
```

| 按键 | 作用 |
|---|---|
| `W A S D`、空格 | 移动、翻滚 |
| `1–4` | 弧刃、牵石、冻结水面、引力 |
| `5–8` | 熔岩炉、失重域、超重域、风撬 |
| `9`、`0`、`-`、`=` | 择冰悬停、碎冰齐射、借水冰障、温脉融蒸 |
| 鼠标右键 | 在指针位置施放当前预设。持续引导可松开结束 |
| `Esc`、`R`、`H` | 中断、重置中庭、显隐提示 |
| `P`、`E` | 切换测试挡板、朝指针方向推动配重 |

[中庭脚本](art_lab/courtyard_slice/courtyard_slice_stage.gd) 定义按键，[会话入口](art_lab/admitted_spell_session.gd) 解析预设与 DAG 别名。`3` 的 `j08` 对应 `freeze_water_surface`。战中调弦、研究期诗句和正式横版操作仍属设计计划。

旧场景调参台、专项 Bench 和常驻回归脚本已撤下。查验现行命令见[工程交接](../docs/v0.5/engineering_foundation.md)，查找资产见[目录](art_kit/README.md)和[清单](../docs/art_assets/v2/asset_inventory.csv)。
