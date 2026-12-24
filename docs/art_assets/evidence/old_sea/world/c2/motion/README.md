# 旧海之下 · 女法师步态与持杖

**当前 M10，停在 C2.3 评审。** [跑姿前后](gaits/stride/movie/stride.mp4) · [原速连看](gaits/stride/movie/sequence.mp4) · [背后跟拍](gaits/stride/movie/follow.mp4) · [三速环绕](gaits/stride/movie/orbit10.mp4) · [Godot 操作与制作记录](gaits/stride/README.md) · [M04 和 M09 持杖前后](gaits/movie/arm.mp4) · [离线审片](index.html)。双击 [View.command](../../../../../../../tools/asset_pipeline/old_sea_world/c2/motion/View.command) 进入新版。按住 W 前进，加 Shift 慢跑，加 Ctrl 快跑。松开 W 停下。A / D 转弯，Q / E 折返。Alt + W 左脚先迈。

## 以下保留 M04 原版记录与旧键位

2026-12-22。**人体动作 A 批，待用户评审。** 造型保留 [Studio R08](../studio-finish/README.md) 的 33b 头部、01b 形体、7.8 头身和 05 左腿承重。灰蓝色为贴体检视分区，右手拿 1.457 米检查杆。服装、正式法杖和实景不在这批。

[原步行版回放](index.html#rear)　·　[亲手试走](../../../../../../../tools/asset_pipeline/old_sea_world/c2/motion/View.command)　·　[打开编辑副本](../../../../../../../tools/asset_pipeline/old_sea_world/c2/motion/Edit.command)　·　[制作过程](process.md)　·　[可移植动作层和重建说明](../../../../../../../tools/asset_pipeline/old_sea_world/c2/motion/README.md)

![Godot 同一试走中的背面、侧面](interface/rear.jpg)

## 先看整个人

[15.9 秒背面与侧面](movie/rear.mp4)　·　[从静息绕一圈](movie/orbit.mp4)　·　[带界面 60 帧回放](movie/take.mp4)

看她从原站姿起步，三步后让右脚接住身体，再走四步换左脚收步。向左回转 180°。杖尖还在下降时再起步，左脚先迈，走两步后落回 05。这几次过渡都走检视器的同一套输入和时钟。按 V 可重复，给方向能接管。连续片按每秒 60 个等时刻驱动，双机位每隔一帧取一帧，与实机界面同相位。影片的播放速度不代表机器的渲染速度。

| 想细看的地方 | 入口 | 建议看法 |
|---|---|---|
| 哪只脚接重 | [半速近脚](movie/stepL.mp4) | 左画面左脚先迈，右画面右脚先迈。短按撤回后重新走，注意抬脚前的换重差 |
| 持杖与转身 | [左右对照](movie/turnL.mp4) | 一边先向左，一边先向右。各自回正，再各做两次回身。两边都用右手 |
| 12 条原片 | [正面与右后](movie/library.mp4) | 片间有切换。逐段看用审片页，选中一段后点「循环本段」 |
| 交接前后的造型 | [源件、GLB 和 Godot](movie/transfer.mp4) | 按同一片号、相位、场地根、视场和拍摄方向对齐。原生三级、GLB 二级共灯。Godot 用固定雕塑光 |
| 同机位静帧 | [站行转](plates/transfer-full.jpg) · [步态](plates/transfer-step.jpg) · [关节](plates/transfer-joints.jpg) · [头发和脚](plates/transfer-head.jpg) | 检查体积、轮廓和接触。跨渲染器仅比较几何与运动，灯、背景、材质响应有别 |

## 亲手走

在[源件目录](../../../../../../../tools/asset_pipeline/old_sea_world/c2/motion/README.md)运行 `./View.command --m04`，原版编辑用 `./Edit.command M04`。入口使用 Godot 4.5，默认是独立检视平面，保留项目启动场景。首次进入连看一遍，结束后原地待机。命令行加 `--manual` 直接手动，`--clips` 直接看片。

| 控制 | 用法 |
|---|---|
| W、Shift + W | 沿人物当前朝向前进。默认右脚先走，按住 Shift 起步时左脚先走。早松时撤回，迈出去后让下一只支撑脚接住 |
| A、D、Q、E | 左右 90°、左右 180°。行进中先接重再换向，按住前进可接着走。镜头旋转不驱动人 |
| F、S、V | 提落杖、要求停稳、开始或退出连看。提杖待行保持末姿，行走和转向携杖 |
| 回车、空格、T | 试走与分片切换、播放暂停、原速／半速／四分之一速。分片按 ↑ ↓ 选片，← → 逐帧，I 切换原地与带行程。点时间轴或从试走退一帧会切回分片 |
| 鼠标、1–7 | 左拖绕人、右拖平移、滚轮缩放，双击复位。7 米背面、正面、侧面、右后、近脚、小腿剖切俯足、远景 |
| R、O、L、G、Tab、Esc | 环绕、正交、换光、地尺、净画面、退出。顶部「分层」可关试杆或发组。隐藏杆不会松手，空手姿态见[独立对照](plates/M01-free.jpg) |

## 演进与复核

- [工作台六项独立记录](../../workbench/motion/README.md)在先。人物用同一工具另存 [M00 至 M04 的本机版本](../../../../../../../.local/old_sea_characters/c23-motion/history.html)。[原图与分姿](process.md)先定支撑和动作次序，再逐层处理手脚、肩胯、腕和全杆。可以[从保留源件重建](../../../../../../../tools/asset_pipeline/old_sea_world/c2/motion/README.md)。
- [原图、动作和许可](records/references.json) · [修订入口](records/M04-source.json) · [试走操作台](interface/desk.png) · [节奏](interface/time.png) · [接触](interface/contact.png) · [骨架](interface/bones.png) · [素材署名](../../../../../../../game/art_lab/old_sea/motion/mage/CREDITS.txt)。
- [片源和机位](records/movies.json) · [实面与足位](records/M04-contact.json) · [骨与皮肤](records/transfer.json) · [打断](records/input.json) · [连续试走](records/continuous.json) · [帧时](records/performance.json)。[退回的肘部](plates/volume.jpg)与[一次测量顺序的纠正](process.md#measurement)保留在记录中。

## 本次评审反馈

[当前持杖臂的三个角度](plates/arm-review.jpg) · [动作退修记录](../../../../../v2/rejected_assets_tech_specs.md#os-motion-carry)。用户指出右臂和关节角度不自然。侧面能看到前臂向上、手背下折，换脚时肘腕仍像托着杆。M04 作为可走对照留存。M04 没有跑步。新一轮的[连续走跑与肩肘腕修订](gaits/README.md)另存为 M09。[步幅和握高另测](process.md#同机位补验结果)。

## 其他观察点

背面能区分哪条腿承重，左手能从大腿轮廓中读出来。右转时持杖侧要给小腿留空间，两侧的腕路不同。侧面看她停下以后，上身还会收一下。**需要你判断**这种收势是否过于规整，左脚先迈的换重时间是否够自然，以及持杆时肩和手是否仍显得拘谨。

头部与发束跟随骨架，眼神与表情没有新增动作。提杖后长按停留是固定末姿。转身有离散角度，支撑期内等脚落稳才能转，没有连续摇杆转向。检查杆未模拟动力学。仅测平地，未接碰撞、台阶、布料、发丝、施法、旧海地图或 UE。检视网格保有高密度雕刻和修形，还要为游戏预算单独处理。

[人物总体进度](../../../../../v2/execution_roadmap.md#character-plan) · [技术路线](../../../../../v2/old_sea.md#movement) · [动作规程](../../../../../v2/old_sea_character_production.md#motion)
