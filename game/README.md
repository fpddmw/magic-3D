# 游戏运行与资产检视

Godot 4.5 Forward+，Metal / Vulkan 与 Jolt 3D。主场景由 [project.godot](project.godot) 指向中庭。以下从仓库根目录启动。其他环境把 `GODOT` 换为本机可执行文件。

```sh
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot
# 首次检出或需要重建导入缓存时执行
"$GODOT" --headless --path game --import
```

## 开阔 3D 废城俯瞰场景（方案 A · 第三人称自由视角）

[施工与验收台账](../docs/art_assets/v2/overlook_world_plan.md) · [白模对照](../docs/art_assets/evidence/overlook_world/clay_vs_lit.jpg) · [360° 四宫格](../docs/art_assets/evidence/overlook_world/vista_360_board.jpg)

```sh
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 \
    res://art_lab/overlook_world/OverlookWorld.tscn
```

- **移动与环视**：`WASD` 沿镜头水平方向行走、`Shift` 奔跑；左/右鼠标拖拽（或方向键、`Q`/`E`）360° 自由环视，鼠标滚轮缩放距离（`2.4–12.0 m`）。
- **视角与检视**：`0` 切回第三人称自由跟随、`1–5` 切换主视野 / 上廊俯瞰 / 悬崖深谷 / 180° 反向 / 近景水池特写；`C` 一键切换 `PURE_CLAY` 全局白模；`H` 开关左上角帧时 HUD。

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
| `F8`、`F9`、`F10` | 断渠实验、旧水冰装配对照、连续流体与第三人称石池 |

在模式 4 按 `I` 轮换三列、侧视单件和斜俯视单件。单件下按 `[` / `]` 比较液态、薄壳和固态。按 `V` 看白模与参考光。这里是固定输入的单件检视。

## 断渠 · 横版 2.5D 明渠实验

```sh
"$GODOT" --path game res://art_lab/atomic_studio/sluice/RiverStudy.tscn
```

独立运行的检视台按 `F8` 可往返。编辑器可能截获此键。按 `P` 从初始水量重放 27 秒操作，`R` 重置，`H` 切换提示。回放只提交按键等价输入。手动改变供水、支撑、阻力、风或右岸位置会接管操作。

| 输入 | 在画面里观察 |
|---|---|
| 空格切换托水，`V` 撤力 | 原瀑与新水路如何交接，轮子何时开始和停止转动 |
| 按住左键局部撤力，按住右键阻水 | 光标附近的断口、上游水位、侧溢与新落点 |
| `B` 放叶，`T` 在指针位置投空心球 | 叶子示踪，球受浮力、拖曳和刚体接触影响 |
| `G` 开关闸，`X` 移开或移回右岸 | 断供余水、错位、是否接住来水 |
| `W` 切风，`C` 切近景 | 云、旗、薄雾、碎水和池面，弯道与渠口的衔接 |

详见[制作与实机记录](../docs/art_assets/v2/river_study.md)。本场没有冰和跨空刚性路面。

## 旧圆管工况 · 只作回查

```sh
"$GODOT" --path game res://art_lab/atomic_studio/sluice/MillStudy.tscn
```

旧场景保留原键位。按 `P` 回放，`R` 重置，`Tab` 查看鼠标所在截面，`H` 切换提示。按空格引水或制动。按住 `F` 抽热，按住鼠标左键局部施冷。`D` 断开入口继续排水，`G` 操作上游闸门，`V` 撤去约束，`B` 投球，`X` 移动右岸。详见[设计与实机记录](../docs/art_assets/v2/mill_study.md)。

[前一版封闭水箱样场](art_lab/atomic_studio/sluice/SluiceStudy.tscn)保留独立启动入口，见[钟楼水口记录](../docs/art_assets/v2/belfry_study.md)。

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
