# 旧海之下 · 女法师人体重做

**C2.2–C2.3 · 01b / 33b / 05 · B12 双路待评**　[在浏览器同步旋转两套人体](orbit.html)　[打开评图册](review.html)　[回看形体演进](review.html#series/both/A00/qr)　[05 持杖转台](motion/idle.mp4)

![同一 33b 头模和 05 待机，左两张为 MPFB，右两张为 Blender Studio](plates/overview.jpg)

[01b 对照近前、侧后](plates/guide.jpg) · [01b 与两路原发](plates/model.jpg) · [撤发看肩背](plates/reference.jpg) · [05 与正侧背](plates/plan05.jpg) · [头部近照](plates/face.jpg) · [浅色白模](plates/chalk.jpg) · [全部图版](review.html#sources)

## 先看哪些地方

1. **转到侧背。** 用浏览器打开 `orbit.html`。拖动旋转、滚轮缩放、按住 Shift 拖动平移。H 收起头发，B 查看临时骨架。先看[左脚承重的 05](orbit.html#781)，换到[撤发自然站立](orbit.html#581/shoulder/back)，再看[屈膝](orbit.html#257/knee/bones)、[举臂](orbit.html#1215/arm/bones)和[抬高握位](orbit.html#981/palm/bones)。需要 WebGL 2。移动时暂用一级，停下可看三级。六个定格直接取自两份 B12 的变形后曲面，浏览器简化了瞳孔、分色和发束显示。面部细节、明暗以及连续运动另看原图、转台与工程。
2. **和 01b、05 分开核对。** 从[原画与两份白模并排](review.html#pair/sheet/checkR/01b)看自然站立。用方向键换原画方向，每个方向可切两个实拍角度。点图同步放大。[撤发看后肩](review.html#pair/unhair/sheetBR/01b)时可以切到 [124° 白泥](review.html#pair/chalk/checkBR/01b)看后腋。原图只比大致方向。两套模型之间使用相同相机和灯光。另看[05 八向](review.html#pair/idle/equal)和[关节投影](review.html#series/both/781/front/prev/show)。青色为本人左侧，棕色为右侧，空心圆表示 08 的关节意图。
3. **固定一边看演进。** [MPFB](review.html#series/M/B12/qr/B01) 和 [Studio](review.html#series/S/B12/br/B01) 可以将左图固定在 B01，拖动右图下方的时间轴。选「两路」让两边同步换阶段。支持并排、拖看叠图、空格交替和同步放大。这里是关键阶段的统一八向。所有原版、分支和退修另见[逐版回看](review.html#trail/M/B12/qr/B01)。每版可查父版、改动依据、主图、弱角、本机原件和全部工作照。
4. **单看雕刻。** 从 [Studio 原件膝前](review.html#layers/S/A00/aknee)对比同一控制网的普通细分 C3 与原生雕刻 M3，再查[配准与接颈之间](review.html#layers/S/A03b/dorsal/M3/M3/A02c)。切到 [MPFB 的初次接头](review.html#layers/M/A03b/kneecap)以及[后续三级](review.html#layers/M/B12/kneecap)。同一个部位可切 M0、M1、M2、M3，复查[参考光与掠射光](plates/joints.jpg)以及[真实截面](review.html#cut/stand/L4)。
5. **看动作。** [无杖形体转台](motion/structure.mp4)和[持杖转台](motion/idle.mp4)给出完整转面。[左右换重](review.html#motion/shift/674) · [05 呼吸](review.html#motion/breathe/835) · [起步](review.html#motion/step/257) · [小步](review.html#motion/short/1057) · [举臂](review.html#motion/lift/1215) · [翻掌](review.html#motion/turn/386) · [松手再握](review.html#motion/release/505)。30 帧每秒。空格播放与暂停，方向键逐帧，拖动脚趾或腕部的曲线定位。无杖转台拍于 B11d，第 581 帧的三级人体在 B12 复核相同。其余片段来自 B12。

## 制作结果与保留项

|  | M · [MPFB 工程](../../../../../../../tools/asset_pipeline/old_sea_world/c2/anatomy/MPFB-01b.blend) | S · [Blender Studio 工程](../../../../../../../tools/asset_pipeline/old_sea_world/c2/anatomy/Studio-01b.blend) |
|---|---|---|
| 起点 | 工作台 hm08，按 MPFB 2.0.18 原生成年女性宏形和分区目标取形。[看原生改动](review.html#trail/M/A00b/arib/A00) | Human Base Meshes 1.4.1 写实女性。原 10,582 控制点、原生三级 677,442 点。[看同级对照](review.html#layers/S/A00/ashoulder) |
| 接头与表面 | 同源 46 点边环相接。身体重新建立 Multires，先取控制网，再按分区向多分辨率写形 | 46 点接 54 点。以普通同级曲面逐点找回原作者的空间位移，颈根衰减。接环和颈根单做。详见[接颈前后](plates/graft.jpg) |
| B12 保留 | 13,380 控制点，三级 856,194 点。[分层对照](review.html#layers/M/B12/elbowcap) | 11,214 控制点，三级 717,698 点。[分层对照](review.html#layers/S/B12/shank) |
| 自审 | 腰髋轮廓较缓，肘尖偏锐，[膝前](views/M/B12/rake-f581-patella.jpg)和[足背](layers/M/B12/M3/longfoot.jpg)偏软 | 肩胛和掌背转折更清楚，[胸廓侧前方](views/S/B12/f581-upperS.jpg)偏圆，[大步屈膝](orbit.html#257/knee/bones)时腘窝的短折偏重 |

两路都从头部母版 33b 的素顶至颏底 213.69 mm 定尺。7.8 头身对应低 A 裸足约 1666.78 mm。自然站立和 05 的素顶离地高度约为 1665 和 1661 mm。发顶另算。头面没有重塑，仅在派生件衔接下颈，贴肩发束有单独的避让形态。眼球、眉睫和 22 件原发附件可回看。[M 头部对照](records/M/B12-identity.json) · [S 头部对照](records/S/B12-identity.json)

05 保留左腿承重，右手轻握直径 21.369 mm 的试杆。左膝约 4.5°，右膝约 17°。对照时从 08 的人体坐标扣除预留的 6 格鞋底高度，试杆仍落在地面。右腕为适应掌弓和指节，腕心高于图纸约 13.7 mm、16.5 mm。握点提高 45 mm 是另一个[静态对照](plates/grasp.jpg)。两路垂手比 01b 稍向外，腰背偏直，张开四指的节奏仍偏齐。

- 全不透明的蓝灰练功服在表面分色，未套遮形外壳。关节、肌腹和软组织的造型保留在网格上。工作台用于改形、测量、试绑、摄影和档案。接颈、多级改形和临时动作在独立人物工程制作。按分区遮罩、几何约束和逐点编辑写回 Blender，保留可还原数据，无逐笔画刷录像。
- 每路用 62 骨临时骨架，60 骨参与蒙皮。对 [1,174 个有姿态的帧](records/motion/tracks.json)逐帧回读三级，核对躯干与四肢的非共点面、颈下发束与 291 个带杆采样帧，规定范围未发现穿入。范围见[复查记录](process.md)。不涵盖相邻共点面、发束彼此、面部内部或帧间插值极值。杆固定，掌指留有微小空隙。足底量测不表示受力。脚步是原地前探和落回，发梢没有物理惯性。
- [技术说明与恢复方式](../../../../../../../tools/asset_pipeline/old_sea_world/c2/anatomy/README.md) · [照片、父版、源件与检查记录](records/index.json) · [拍摄设置](records/cameras.json) · [关节点](records/stance.json) · [退修件](../../../../../v2/rejected_assets_tech_specs.md#os-c2-01b-repairs)。85 份 M、88 份 S 的历版 Blender 工程保留在制作机。提供两路编辑包、独立数据和最终工程。`.local`、`*.blend`、证据目录的 MP4 沿用忽略规则。仓库内用浏览器直接开评图页即可，不需要本地服务器。
- 本轮停在 C2.3，未选底、未经人工签收。未做正式服装、杖、材质、游戏绑定或引擎接入，没有修改头部源件、工作台与旧试件。

[规程](../../../../../v2/old_sea_character_production.md#body-fit) · [退回范围](../../../../../v2/rejected_assets_tech_specs.md#os-c2-body) · [形体与站姿](../design/anatomy/01b-05.jpg) · [原件实测](../originals/README.md) · [逐版记录](process.md)

## 制作前

**2026-12-21　用户指定「以 01b 为形体依据，保留现有头模、7.8 头身和 05 待机，重新做 C2.2-2.3」。** 从背后能读出左侧承重，侧面右膝留松量，右手松握试杆、左手没有握拳。拿走杆也能站，停步后可以换重、迈步。近看有肩胛的滑动、肘膝的骨点和由硬到软的过渡。造型依据是 [01b](../design/anatomy/plates/01b-diagonal.png) 的体积。用 [01a](../design/anatomy/plates/01a-fours.png) 交叉核宽深，用 [05](../design/05-idle.png) 读气质、[08](../design/anatomy/05-reviewed.jpg) 读支撑。蓝灰的放样和 [01c](../design/anatomy/shape.jpg) 不定义肌肉。

两路均为独立候选，逐路从自身 C2.2 保留版进 C2.3，审美和选底留给用户。保护 [33b](../../c1/r06/README.md) 各附件和素面。头部只作刚体移动和转动，仅派生件颈下可变。按素顶至颏底 213.69 mm × 7.8 计裸足站直高度约 1666.78 mm，另记姿态和发顶。试杆只表示轴线与手接触。使用整身无褶练功服色域与白泥，衡量形体不靠外衣。旧 03c、04g 只看失误，不继承网格、骨架或权重。

| 工序 | 独立保留和对照 | 重点弱角 |
|---|---|---|
| 原件至配准 | 工作台 hm08、成年女性宏形、身体与局部形态分列。Studio 写实女性控制网、原生多分辨率与同级普通细分分列 | 背斜肩胛、肘、膝前和掌背，细分后能否再找到原转面 |
| 适配 | 米制、脚底、低 A、关节、试接 33b、同一组移重和屈臂 | 撤发查后颈，侧腋和腿根受挤，查看抬臂中间姿势 |
| B00–B10 | 分区定体块，骨点肌腹与软组织，细转面。按每步保留网格、原层与可撤修改。B02 起预查屈伸 | 看原侧和反侧、近区掠光、静态与变形分开看 |
| B11–B12 | 自然、左右换重、握放、05、转头、呼吸、抬臂、单侧迈步与回落 | 脚底侧后、头颈仰角、虎口、膝窝与背斜。对照原速、连续转面和逐帧 |

本轮止于 C2.3 人体白模和临时动作。工作台只调用，未派工改工具、制作正式服装、法杖、游戏绑定或进入 W2。
