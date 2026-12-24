# 动作工作台 · 独立试件交付

2026-12-22。在制衣用 hm08、其长腿变体与带角度修形的既有第三件上完成。**这里没有女法师。** 黄色袖子和下摆故意保留试穿错误。人物造型与动作另见[人物档案](../../c2/motion/README.md)。[六项约定](../../../../../v2/old_sea_workbench.md#animation) · [开源资料和改编范围](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/library/README.md#motion) · [操作说明](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/README.md#motion)

**直接打开** [两版 Godot 检视](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/Motion.command) 或 [Blender 原入口](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/studio.command) → 全身造型 → 工具试件 → 0 动作与支撑。检视器的左侧为输入，右侧为修订。选「03 收步」和「落稳」，按 5 看近脚。默认包带的是三条通用测试片，前两条不改动，第三条只修末步支撑。上身、头倾和无意挥杆仍保留原动作的失败。走路时要看脚可在「分层」里关杆。

![输入左和实际落地右，Godot 同帧同机位](views/sole.png)

[整身](views/paired.png) · [俯看](views/above.png) · [两身高右后](views/ratio.png) · [两身高正面](views/ratio2.png) · [同一事件、不同速率](views/clock.png) · [错误腕转与恢复的正面](views/catchfirst.png) · [侧面](views/catchlast.png)

## 编辑器里看什么

![Blender 动作页和原片骨架](interface/03.png)

[支撑时间](interface/05.png) · [手和肘的对齐柄](interface/07.png) · [按衣层检查](interface/09.png)。界面为 Blender 4.5.3 工作副本实拍，不是概念图。实拍中隐藏试杆后仍显示的橙色轨迹已随该层一同隐藏。

| 项目 | 输入、实见与边界 |
|---|---|
| 1 来源 | [81 份 BVH 与 46 条 UAL](results/takes.json)。用独立逐级矩阵复算 BVH 的髋、双手和双脚，19,599 帧逐帧核对输入，最大点差约 0.0012 mm，见[各档点差](results/source-fk-mm.json)。该项证明源数据读法，不证明每条重定向姿态都自然。UAL 逐条试取样，实际完整回读慢跑。外部 BVH 用原档抽出的 B02 回读，署名和摘要一并检查。原生抬臂由 1–31 帧导入 |
| 2 绑定 | [1.666 m](results/sleeve-incoming.json) 与[1.825 m](results/tall-incoming.json) 两份静止面用同一收步。91 帧 × 四肢逐端做 FK → 末端对齐 → FK，重合误差小于 0.001 mm。臂腿骨长与静止长度对照，髋相对根的位置不计作肢段。超过手臂可达范围时保留未达距离，不拉长骨。现有骨名和两段链是前提，没有自动蒙皮 |
| 3 时间 | [原片](inputs/source.json)中 B02_WalkToStandT2 取原 58–148 帧。落稳标在母片 82，变速 1.25 倍后在 66。只改水平行程至 0.8 且关掉最末一层，[试件右支点滑约 56 mm](results/sleeve-retime2.json)。从同一母片用[重排步距](inputs/restride.json)再复查落脚，变速后[两脚最坏约 0.083 mm](results/sleeve-shorter.json)，[高个约 0.108 mm](results/tall-shorter.json)。单改根是反例，事件从母片映射。原地预览清水平位移，交接保留行程 |
| 4 接触 | 右前掌 48–91，左跟 66–91。[支点对齐](results/sleeve-pin.json)后右前掌实面仍穿地至 6.94 mm。按当前蒙皮表面重新调平后[实面](results/sleeve-planted.json)回到地面，脚趾仍有自然高度。另测 [3.5° 坡](results/tall-grade2.json) 与 [55 mm 阶面](results/sleeve-step2.json)。这里是已知表面上的落稳区间，没有验证连续上下楼。髋投影是读姿势的辅助。杖尾超出允许修正时逐渐退让，掌心标点由腕到指根插值得到，真实穿插仍查网格 |
| 5 试穿 | 原有三组 GarmentCode 衣片由姿势下落布后随骨架变形。主动给右腕一层偏转，逐帧查杆与皮肤、袖、下摆和前覆。[第 8–24 帧发生交叉](results/sleeve-overlap.json)，第 10 帧最多，能查具体三角形、区域和相邻帧。[关掉此层](results/sleeve-release.json)后同组全 31 帧无交面。[提高握点 50 mm](results/sleeve-higher.json)后杆尾穿地约 50 mm，光查衣片不能放行。只查所选配对，选自交时豁免共享点的相邻三角形。未声明缝合区自动豁免。没有运行时动态落布或完整自碰撞模拟 |
| 6 版本与运行 | 本机 22 个独立版本重开校验，动作库另在干净副本回灌，改单条原生曲线再收成一层。7 包共 919 帧用 Godot 4.5.1 逐帧读 54 骨并同 Blender 实际姿势对齐，位置差最坏约 0.010 mm，见[普通](results/transfer-sleeve-planted.json)、[高个](results/transfer-tall-planted.json)、[缩步](results/transfer-sleeve-shorter.json)。[肩角与形态键](results/shoulder.json)31 帧渐入退出。实拍为 Apple M6、Metal、Forward+、1920 × 1080。骨轨迹、修形权重不等于两端的全部皮肤顶点。引擎按 glTF 线性蒙皮，原生双四元数弯折外形另验 |

## 复作和退回

- [袖与杆工程](../../../../../../../.local/old_sea_workbench/motion/sleeve/history.html)、[高个工程](../../../../../../../.local/old_sea_workbench/motion/tall/history.html)、[肩关节工程](../../../../../../../.local/old_sea_workbench/motion/bend/history.html)在本机，项目沿用旧版本柜。交付的[输入包](examples/incoming/motion.json)与[修订包](examples/planted/motion.json)另带同架动作层和署名，检视不依赖本机历史。骨骼导入、手柄、修订、时间编辑和检视都在原工作台使用，不启动第二套造人系统。
- 袖子起点是原制衣工程 cloth/versions/fit 的独立副本。高个从 hm08 的 probe 起，thigh 0.91、shin 0.80、arm 0.61、forearm 0.65。两者先取 [source](inputs/source.json)，再 [pin](inputs/pin.json) 和 [sole](inputs/sole.json)，最后独立试 [clock](inputs/clock.json) 或 [restride](inputs/restride.json)。坡面与台面各从 incoming 取 [grade](inputs/grade.json) 或 [step](inputs/step.json)。异网肩部从原 foreign/versions/powered 读 [bend](inputs/bend.json)。
- 杆的错误样本从 incoming 取 [rod](inputs/rod.json) → [recover](inputs/recover.json) → [shift](inputs/shift.json)。真实处理需在换握后重定腕和落杖，不能让杆穿地。手和杆在同一帧只有手驱动。照搬无杖原片时出现的甩杆不进入人物。
- 初试时把制衣图的 +Y 当成 Blender 前方，造成坡面反算、前掌和跟部标反。修正坐标后重新取实面，旧 sole、grade、step、retime 保留追溯。复查用 planted、grade2、step2、retime2 和 shorter。另将很小的静止轴剪切在动作与逆绑定两侧同时消除。坏摘要、未署名、坏层、重复片名、超长握点等见[失败与恢复](results/faults.json)。以上是工程和人工观察，不代替人物审美签收。

<a id="volume"></a>
## 交接补验 · 先用独立的肩臂试件

![同一弯臂在 Godot 的同机位对照](views/bend.jpg)

[骨位与角度修形](results/shoulder.json) · [逐点对照](results/volume.json) · [本机试件包](../../../../../../../.local/old_sea_workbench/motion/delivery/bend/preserve/motion.json)。从已保存的 bend/driven 试件一级重新导出 31 帧。有 53,514 个原生点。只用线性蒙皮时，按 Godot 实际读回的骨、权重与形态键在 CPU 复算，最坏点差约 8.882 mm。给 8 条通道的上限，实际保留 4 条。回读误差约 0.086 mm，GLB 自身约 0.020 mm。看弯折内侧和肩部向外撑出的体积，骨位保持原样。主体和随动衣片分开验收，这个计算不替代布料变形。

交接时保持体积开关默认关闭。适用条件、重导与工作范围见[工具说明](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/README.md#motion)。补充提供「含人体自交」开关，与「含衣层自交」分开。更换细分级或可见试穿件后不沿用前一次实面报告。试件里的杆与衣片可以故意相交，作为留存的反例。

**层级复核**　装配副本中骨架容器保持单位变换。导出时把蒙皮节点和骨架容器并列放到场景根，蒙皮只受相应骨和逆绑定控制。重新导出 incoming、planted 和肩部试件，Khronos glTF Validator 2.0.0-dev.3.10 均无格式错误或警告。未用纹理坐标提示仍保留。两份随附试件的二进制数据块与调整前相同。肩部试件的法线差分去掉了导出器产生的微小舍入值，位置、权重和时序保持。原先 7 包的逐帧数据仍指向当时的本机交接版本。

工作台只维护一套入口和操作。工作台界面、试件和人物所用数据各自留档。人物实际接入另看[人体 A 批](../../c2/motion/README.md)。

### 循环重排补验

[重排依据与切点](results/stride-cuts.json) · [问题登记](../../../../../v2/rejected_assets_tech_specs.md#os-motion-loop)。两种身高均从各自的 planted 重新做相同的 restride。两次收步的基片、修订层摘要、事件与脚点和各自的 shorter 存档相同。另用直行及两种方向变化试算跨界支撑，逐段查接触区间内偏移和相邻周期衔接。全程无离地的支点不能直接重排为循环迈步。实面贴合的循环渐入只覆盖平地。
