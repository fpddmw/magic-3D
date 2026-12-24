# 女法师 · Studio 人体收束记录

**C2.3，第 5 项。** [看图册](index.html) · [交接说明](README.md) · [人物规程](../../../../../v2/old_sea_character_production.md#body-finish) · [双路原档](../anatomy/README.md) · [既有退修](../../../../../v2/rejected_assets_tech_specs.md#os-c2-01b-repairs) · [已独立复查的工具](../../workbench/production/index.html)。从 S 路 B12 另存，本册的 R 序只用于这次人体修订。人物原件、工具试件和本轮新版本分开。停在 C2.3。

## 开工前

从身后要能看出她将身体放在左脚上。侧面看见肘部留着余量，转到正面时空闲的手自然垂下。拿开试杆看自然站立，换重、屈膝和抓放要连续，不能只在 05 正面成立。保留[33b 本人的脸和头发](../../c1/r06/README.md)，不新增表情。

| 依据与实际读图 | 本轮执行口径 |
|---|---|
| [01b](../design/anatomy/plates/01b-diagonal.png)四斜面。肩头有短圆面，向上臂渐收。前腋的暗面向侧胸化开，胸腹之间是一段折缓的长坡。腰后凹，髂嵴转向臀外侧。肘后明确，垂指略蜷 | 主形体。原画只比近似方向，不能从一张投影决定厚度。用 [01a](../design/anatomy/plates/01a-fours.png)交叉看正侧背，03 至 05 局部图看后腋、肘和腘窝，06 的截面只定位，不把软组织套成标准曲线 |
| [05](../design/05-idle.png)、[08](../design/anatomy/05-reviewed.jpg)和[修订足位](../design/stance.svg)。右腕在躯干前，持杆侧肘留空，左指垂在髋侧。地面贯穿两脚和杆尾 | 保持左侧支撑、右脚稍前和杆径 21.369 mm。衣下关节来自推断。保留足底、杆位、握位差、原承重相位。素颅顶至颏 213.69 mm，低 A 裸足约 1666.78 mm。不计头发和靴 |
| [C0](../../c0/README.md#approved)的正背装束、脸、岸边、草海及共用杖。左肩圆扣、右前发束和右手持杖三个方向可辨 | 核身份和留白，暂不制作服饰、正式杖、材质。退回的[旧适配](../fit/overview.jpg)、[旧试件](../../workbench/body/front-a.jpg)及[上一轮局部退修](../anatomy/plates/repair.jpg)只提示塌肩、外臂直、指列齐和膝前暗圈的风险 |

后续决定独立存版。先看身体和关节原始截面、绑定与变形，再定修形层。无杖 581 与有杖 781 分开，另看跨幅 257 / 1057、转掌、握放、抬臂 1215 和换重相邻帧。首看臂肩、胸腋与腰侧，之后看垂臂和松指、膝后。出图保留弱角与退回件，不能用头发或换角遮住，最后核 05 身份、脚和整段动作。

<a id="r00"></a>
## R00 · 先核对转入后的原件

**动手前。** 已从 [Studio-01b.blend](../../../../../../../tools/asset_pipeline/old_sea_world/c2/anatomy/Studio-01b.blend) 只读打开 S B12，与[本机父件](../../../../../../../.local/old_sea_characters/c2-anatomy/S/versions/B12/edit.blend)逐字节相同。原件 `f92f66ada4ad5f0300d589681f7d0827953fcdbaa4df2c2c8f48246d7b5abc64`。身体 11,214 点，Multires → 保留体积的骨架，62 骨、434 曲线各 1,174 键。第一版只重分附件用途、保护头形和登记工程，不改形、不改姿势。核对低网和原三级、781 头部与握姿、581 撤发肩背，弱角为 257 屈膝与 1215 抬臂。复查原有相机和头面附件是否仍然齐全。

**保存与复看。** [R00](../../../../../../../.local/old_sea_characters/c23-studio/versions/R00/edit.blend)新增 1 个按原点号固定的遮罩和 4 组附件用途。[B12](records/original.json) 与 [R00](records/R00.json) 在同一 Blender 4.5.3 中复读的低网、三级、权重、骨架、动作、附件及 11 个姿态实面签名相等。影片和照片一律从实际模型重新计算。[原件照片机位](records/photos/original.json)与 [R00](records/photos/R00.json)垂直视野、目标、光组和显示一致，Cycles 的微小采样差异不能当修形。后续同名照片用相同条件，机位名与 [B12 图册](../anatomy/records/cameras.json)共用，新增机位另记。

- [正面近看](views/R00/781-glance-slate-h.jpg)眼睑、发缝和耳侧长弧保持，右前发梢仍盖住部分肩窝。[05](views/R00/781-watcher-ref-h.jpg)杆在右手，左肩低，空闲指有弯但末两指近平行。右肘在此投影中被杆掩去一部分。
- [581 斜前](views/R00/581-upperR-slate.jpg)胸前缘下方的影带成整弧，前腋有短凸点。[侧](views/R00/581-upperS-slate.jpg)上臂前缘从三角肌往下直，上胸向前转入下缘太匀。[斜后](views/R00/581-upperB-slate.jpg)肩胛下角可读，后腰到肋弓的纵向略直，两侧垂臂张力接近。
- [257 屈膝](views/R00/257-flexion-gesso.jpg)腘窝上方有小凹点与折线挤在一起。[1215](views/R00/1215-liftedge-ref.jpg)抬起时肩前面偏圆，腋下内侧短暗线，肘外缘仍连续。**保留**为只读比较起点。

<a id="r01"></a>
## R01 · 肩外缘接上臂

**动手前。** 由 R00 派生。按 [01b](../design/anatomy/plates/01b-diagonal.png)、[03a](../design/anatomy/plates/03a-shoulders.png) 和 [03b](../design/anatomy/plates/03b-scapula.png) 看肩峰下方最宽的一段和三角肌止点。R00 低 A 的单侧外缘从 1330 高处的 197.8 mm 到 1230 高处约 206.4 mm，向下越来越宽。扣掉上臂骨本身的倾斜后，外侧仍像一根直管。检查上臂近端随 UpperRoll 和肩部运动的权重，胸前和肩胛分界没有错骨。只给肩帽外侧更完整的弧，留一个收向肱骨再放到臂腹的转折。限低网骨架外的软组织，保持颈根、锁骨内端、腋下空隙、肘、头发、关节、权重与动作。先看 581 正背及两斜，再看 781 右前发梢、1215 抬臂腋后和背侧。弱处是正后角和外旋时肩上沿。

**保存与复看。** [R01](../../../../../../../.local/old_sea_characters/c23-studio/versions/R01/edit.blend) 以[单独低网位移](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/edits/R01.json)托起肩外段，侧束在后方多延伸一点，止点前收。576 个控制点，最大合位移 9.43 mm。下方臂轴没有平移。各层均为分区落点和连续衰减编的逐点增量，可在工作台单独调权。没有手绘笔触录像。

- [正](views/R01/581-equal-gesso.jpg)和[背](views/R01/581-rearg-gesso.jpg)白泥现在能从外轮廓辨认肩头和上臂的分界，[右前](views/R01/581-archR-gesso.jpg)和[左后](views/R01/581-archBL-gesso.jpg)手离腿的负形未动。撤发比 05 更容易看出变化。
- [右前](views/R01/581-knife-slate.jpg)肩下不再整条直落，[左前](views/R01/581-lats-slate.jpg)腋前短凸点还在。[后面](views/R01/581-shlines-slate.jpg)新弧没有挤窄后腋，[后斜掠光](views/R01/581-nape-rake.jpg)肩峰与斜方肌间的小台阶变清楚。留这个骨点，不继续抬高。[偏侧](views/R01/581-shside-slate.jpg)肘上段的直线仍长，[偏前掠光](views/R01/581-axilla-rake.jpg)前肩和上臂之间有连续的中间调。
- [781](views/R01/781-lowArm-slate-h.jpg)留发可见肩外半边，[05 全身](views/R01/781-watcher-ref-h.jpg)杖前仍有握指。[1215 斜后](views/R01/1215-armrear-slate.jpg)上沿靠颈一端的短凹仍在，外侧拱起更完整；[侧前](views/R01/1215-liftedge-ref.jpg)腋后有短折，外上臂连到肘的坡偏直。**保留**外弧，下一层看臂腹。

<a id="r01b"></a>
## R01b · 上臂肌腹在肘前后错开

**动手前。** 父版 R01。看 [04a](../design/anatomy/plates/04a-arm.png) 和 [04b](../design/anatomy/plates/04b-rotate.png)。[垂臂](views/R01/581-lazyside-slate.jpg)肘前稍直，[屈肘](views/R01/781-crook-ref.jpg)肘内已经有一道短折，后臂弧过平。低 A 上臂 1160 mm 高处宽约 78，前臂 1040 mm 高处约 79。沿着肌腹加少量厚度，形成后侧长、前侧偏上的两条不同曲线，转入肘尖前留出短直面。限制在肩下至肘上，保持前臂、肘窝、肩头、权重、全身其他部位。弱角是屈肘侧面和背斜。先定形，再看屈曲是否有必要追加关节响应。

**保存与复看。** [R01b 低网](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/edits/R01b.json)在肱三头肌外、内侧与肱二头肌前方分开落点，461 点，峰值 4.33 mm。[工程](../../../../../../../.local/old_sea_characters/c23-studio/versions/R01b/edit.blend)。

- [侧视](views/R01b/581-lazyside-slate.jpg)前臂上方先收再放，[正斜](views/R01b/581-lazyarm-slate.jpg)肘上出现宽缓的面，贴近 04a 的垂手。[后斜](views/R01b/581-lazyback-slate.jpg)外轮廓向内收的距离比前缘长。[肘前](views/R01b/581-elbowF-slate.jpg)与[肘后](views/R01b/581-elbowIn-slate.jpg)的骨点没有被这次厚度盖住。正和背看是细改，侧面更清楚。
- [持杆右前](views/R01b/781-graspUp-rake.jpg)三角肌到上臂之间中间调能接上，[后斜](views/R01b/781-graspBack-rake.jpg)内侧曲线留出一段肘窝，[屈肘正侧](views/R01b/781-crook-ref.jpg)肌腹有量了，肘窝的小三角暗线仍硬。此时继续鼓肌腹会让折痕更挤。保留静态体积，关节阶段检查挤压和腕部旋转，不放大臂腹。
- [257](views/R01b/257-armrear-ref.jpg)右侧后摆时臂后方向肘收束，[1215](views/R01b/1215-liftedge-ref.jpg)上臂与前臂相接的内侧仍有暗影。全身[正](views/R01b/581-equal-gesso.jpg)、[斜](views/R01b/581-archR-gesso.jpg)、[05](views/R01b/781-watcher-ref-h.jpg)轮廓成立。**保留**这层，手位另办。

<a id="r02"></a>
## R02 · 让侧胸随胸廓过渡

**动手前。** 父版 R01b。[01b](../design/anatomy/plates/01b-diagonal.png)左右后斜都能见到侧胸向肋弓消隐。[当前斜前](views/R01b/581-diff-ref.jpg)、[纯侧近看](views/R01b/581-knots-ref.jpg)、[仰看掠光](views/R01b/581-rcu-rake.jpg)合看，下缘近整圈，过渡集中在一条线上。低 A 的三级网格切开看，在离正中约 74 mm 处，1330、1270、1240、1195、1175 高度的前缘深度约 99、157、164、142、135 mm，1240 附近均匀鼓起，1195 下方很快转直。这一版只改低网的侧前包络，让最前一小段缩回、外侧向肋骨贴，保留内侧体积，化开下缘。胸骨、锁骨、前腋折点、后背、臂、头发、动作都保护。弱角选掠光低角、右侧和 124° 斜后，另看 781 持杖、1215 抬臂。

**保存与复看。** [R02](../../../../../../../.local/old_sea_characters/c23-studio/versions/R02/edit.blend)的[低网增量](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/edits/R02.json)覆盖 389 点，最大合位移 12.70 mm，最前沿回收量分布在一段曲面。保留原三级位移和前腋折点。

- [斜前](views/R02/581-diff-ref.jpg)下缘阴影从整圈缩到内侧，[纯侧](views/R02/581-upperS-slate.jpg)轮廓贴近胸廓，[略偏正](views/R02/581-knots-ref.jpg)可见上缘斜面延长、下面过渡缩短。[正面微偏](views/R02/581-antech-ref.jpg)肋弓宽度仍在。[掠光](views/R02/581-breastplate-rake.jpg)和[低机位](views/R02/581-rcu-rake.jpg)外侧向下不再夹一条黑线，前腋的短凸角显得更突兀。
- [左后斜](views/R02/581-checkBL-slate.jpg)现在有短影经过臂前，远侧臂被挡住。[右前](views/R02/581-sheetR-slate.jpg)、[正白泥](views/R02/581-equal-gesso.jpg)和[斜白泥](views/R02/581-archR-gesso.jpg)体量仍可读。R01b 和 R02 只在上胸外缘和侧下缘有差别。[左前有杖](views/R02/781-follow-slate-h.jpg)发梢未掩住左腋。[近侧](views/R02/781-crook-ref.jpg)肘窝待检查。[抬手](views/R02/1215-liftedge-ref.jpg)暗线仍短，没把肩面拖平。**保留**包络。

<a id="r02b"></a>
## R02b · 前腋与肩前的接合面

**动手前。** 父版 R02。[03a](../design/anatomy/plates/03a-shoulders.png)和 [01b](../design/anatomy/plates/01b-diagonal.png) 的腋前界线有宽有窄。由 [右前](views/R02/581-knife-slate.jpg)、[左前](views/R02/581-lats-slate.jpg)及[掠光侧前](views/R02/581-axilla-rake.jpg)找凸角。三级层切片在离中线 125 mm 的前皮面，1300、1290、1280、1270 高度分别约 78、75、63、37 mm 深，最靠臂处突然向里。只在现有真实三级上把这处转折分散，连回胸大肌外侧与肩前束，留出斜向短面，控制左右起伏差。保护肩头剪影、锁骨内端、后腋、肘以下和 33b。弱处选 581 正面掠光、781 右发束与 1215 抬手。

**保存与复看。** [R02b](../../../../../../../.local/old_sea_characters/c23-studio/versions/R02b/edit.blend)在[真实三级](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/edits/R02b.json)写入 13,270 个点的小范围斜切和隆起，峰值 3.65 mm。可独立调权。重开核到 0 层与 R02 完全一样，三级回写最大误差 0.00029 mm，1449 mm 以上点与原版最大差 0.00024 mm。来自 Multires 浮点回写，头部没有雕刻输入。

- [右前](views/R02b/581-knife-slate.jpg)前腋短角转成了窄过渡，[左前](views/R02b/581-lats-slate.jpg)折点沿着前肩斜向上走，[略仰](views/R02b/581-rcu-rake.jpg)的上缘仍有弯折。侧面、正侧背白泥剪影差异很小。[侧掠光](views/R02b/581-axilla-rake.jpg)能看见肩前窄亮面，保留这段结构。
- [781](views/R02b/781-follow-slate-h.jpg)发梢和肩头分开，[1215](views/R02b/1215-liftedge-ref.jpg)抬臂的后腋仍有一条暗影，前腋没形成锐角。[50 个姿态](records/contact/R02b.json)先查实际三级非共点面、颈下发束和可见的试杆，所查范围未见相交。**保留**这层。

<a id="r03"></a>
## R03 · 后腰过渡到髂嵴

**动手前。** 父版 R02b。对照 [01b](../design/anatomy/plates/01b-diagonal.png) 和 [01a](../design/anatomy/plates/01a-fours.png)。背面有竖脊肌走向，转到 [124°](views/R02b/581-checkBR-slate.jpg) 的腰背从后肋到髋几乎一条直坡，反侧也有。[腰背](views/R02b/581-wing-ref.jpg)腰线左右在一处拐得较急。低 A 的后缘在 1190、1090、1050、990 mm 高处依次约 −44、−25、−24、−44 mm。让肋弓后端向腰的转面更长，腰侧向前柔和带进髂嵴，最细一处不再收窄。只动躯干低网，不动肩胛、胸部、骨盆支点、站幅、手臂、骨轴、发束与动作。弱角看斜后两侧、628 / 711 两侧换重和 257 前探。

**保存与复看。** [R03](../../../../../../../.local/old_sea_characters/c23-studio/versions/R03/edit.blend) 的[低网层](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/edits/R03.json)覆盖 472 点，峰值 8.60 mm。躯干与臂按蒙皮组分开。后腰中段往前让，在腰侧上部还回一点量，髂嵴上端的变化渐次消失。

- [581 右前](views/R03/581-checkR-slate.jpg)和[左前](views/R03/581-checkL-slate.jpg)最细处略舒展，[右后](views/R03/581-checkBR-slate.jpg)和[左后](views/R03/581-checkBL-slate.jpg)后腰向臀的转折比 R02b 明确。全身看是小改。[侧视](views/R03/581-upperS-slate.jpg)上臂遮住后腰，需要转斜后。[正白泥](views/R03/581-equal-gesso.jpg)与[斜白泥](views/R03/581-archR-gesso.jpg)肋骨与髋的宽窄保留，[背白泥](views/R03/581-rearg-gesso.jpg)竖脊肌下端仍辨得出。
- [腹前斜](views/R03/581-belly-ref.jpg)、[左前](views/R03/581-upperL-slate.jpg)和[近正](views/R03/581-upperall-ref.jpg)能读到两块长的腹面，脐上阴影拖得偏长。[后斜](views/R03/581-wing-ref.jpg)的沟有落点。腰侧到髂上留了缓转。
- [628](views/R03/628-ghost-ref.jpg)腰一侧缩短，[711](views/R03/711-ghost-ref.jpg)短边换侧，两张前斜 [628](views/R03/628-star-ref.jpg) / [711](views/R03/711-star-ref.jpg)臂与胯的负形随支撑交替。[781 斜前](views/R03/781-follow-slate-h.jpg)右腰位于握杆后，[全身](views/R03/781-watcher-ref-h.jpg)左脚承担原姿重心。[257](views/R03/257-rightward-ref.jpg)大步前探时没有折成锐角，[1215](views/R03/1215-armrear-slate.jpg)抬臂腰侧仍是长面。**保留**。这一轮没有调腰背骨。

<a id="r03b"></a>
## R03b · 缩短腹中线的暗窝

**动手前。** 父版 R03。01b 的中线以短点和一段浅面收束。[正面](views/R03/581-center-slate.jpg)中线上下的影子快连在一起，[近侧掠光](views/R03/581-belt-rake.jpg)尤其像一道直槽。三级上 1050 高处中心与旁边 18 mm 的前后差约 10 mm，1066 高处仍约 5 mm。只动脐周的三级层，抬浅上段谷底，保留向下收的小窝与不完全对称的上沿。腹部剪影、下腹、肋弓、背和四肢不动。弱角看正面、侧前弱光和两次换重。

**保存与复看。** [R03b](../../../../../../../.local/old_sea_characters/c23-studio/versions/R03b/edit.blend)的[三级增量](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/edits/R03b.json)634 点，最大合位移 5.71 mm。低网未改。[正面](views/R03b/581-center-slate.jpg)上方阴影变浅，短点保留。[右前](views/R03b/581-belt-slate.jpg)能分开上唇和谷底，[掠光](views/R03b/581-belt-rake.jpg)仍有细凹但短一些。[左前](views/R03b/581-drift-slate.jpg)轴线基本不抢光。换重 [628](views/R03b/628-center-ref.jpg) 和 [711](views/R03b/711-center-ref.jpg) 短点随体块转，不再拉成长线。全身 [581 侧](views/R03b/581-upperS-slate.jpg)、[前斜](views/R03b/581-upperR-slate.jpg)和 [05](views/R03b/781-watcher-ref-h.jpg)差别很小。[留发](views/R03b/781-follow-slate-h.jpg)右前发梢还在胸前。**保留**。腹肌和背部不再补细线。

<a id="r04"></a>
## R04 · 膝后先查权重

**动手前。** 父版 R03b。参考 [05b](../design/anatomy/plates/05b-knee.png)、[01b](../design/anatomy/plates/01b-diagonal.png) 与 [S 旧过程](../anatomy/process.md)。581 和 781 分别看了后侧肌腱和膝前。[后斜](views/R03b/581-popliteal-slate.jpg)有纵向转折，侧影能看到小腿肚较低的一段，正面髌骨偏柔但没暗圈。大步[侧后](views/R03b/257-bendcross-slate.jpg)膝窝上有一处凹痕，两端都出短台阶。[仰角退片](../../../../../v2/rejected_assets_tech_specs.md#os-c23-floor)按原相机复拍[侧仰](views/R03b/257-crossopen-ref.jpg)、[前仰](views/R03b/257-tendonopen-ref.jpg)，两张只关闭地面相机射线。支撑腿挡住内侧的原角保留，[换面复看](views/R03b/257-insideforward-ref.jpg)内侧没有同样重的凹痕。

实测右膝关节轴在低 A 的 (−81.2, 28.2, 491.5) 附近，正后控制点只由大腿和小腿带动，中心权重各约一半。255 帧右膝局部 X 约 −73.64°。257 帧膝后外侧一小片三级三角面压缩到低 A 面积约 38%。先只改两侧后方过渡带，让压缩分到更多行，固定前髌、踝、骨轴、原形与所有姿势。最弱处选 255–257 侧后，另查 237–273 收放、1057 短步、581 和 781。左膝动作角度小，深屈另查镜像试姿，不按右膝结果外推。

**保存与复看。** [R04](../../../../../../../.local/old_sea_characters/c23-studio/versions/R04/edit.blend) 用[权重层](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/edits/R04.json)改 159 个点，后方中心权重过渡半宽从约 85 逐渐放宽到 111 mm，向两侧衰减。每点仍只在原骨之间分配，单骨份额最大变化约 0.087。257 同一小片实面最窄三角的面积比约 0.51，提示挤压分散，形态仍以图片为准。

- [后斜](views/R04/257-bendback-slate.jpg)中心由挤成一道深线变成一个面，[接近侧面](views/R04/257-bendcross-slate.jpg)上面还有一个暗点，小腿肚上缘出现更靠下的一次折转。近侧 [255](views/R04/255-bendcross-ref.jpg) 与 [1057](views/R04/1057-bendcross-ref.jpg) 同向，短步暗点浅一点。[内斜后](views/R04/257-bendinward-slate.jpg)仍被支撑腿遮掉一半，补拍的[内斜前](views/R04/257-insideforward-ref.jpg)和[侧仰](views/R04/257-crossopen-ref.jpg)显示髌骨、胫骨前缘连续。[外斜仰](views/R04/257-tendonopen-ref.jpg)膝内边的折线较短。
- [237](views/R04/237-bendback-ref.jpg)弯到一半上侧先有一道浅线，[248](views/R04/248-bendback-ref.jpg)转深，[257](views/R04/257-bendback-ref.jpg)沿两侧展开，[264](views/R04/264-bendback-ref.jpg)与[273](views/R04/273-bendback-ref.jpg)逐渐变浅。[大步](views/R04/257-kneewalk-slate.jpg)与[小步](views/R04/1057-kneewalk-slate.jpg)脚跟高度仍有差别。全身[大步](views/R04/257-rightward-ref.jpg)和[小步](views/R04/1057-rightward-ref.jpg)脚下地面没改。[581 后侧](views/R04/581-popliteal-slate.jpg)几乎相同，[正面](views/R04/581-kneeface-slate.jpg)、[侧面](views/R04/581-fromout-slate.jpg)及[781](views/R04/781-weightleg-slate-h.jpg)胫骨和髌骨亮面未移。**保留**权重，不再加宽。

<a id="r04b"></a>
## R04b · 随屈膝分配大腿和小腿后侧的余量

**动手前。** 父版 R04。按 05b 的屈曲角和 R04 实际侧后，膝后两侧仍需留出肌腱投影。R04 充分屈曲时外后侧凹点回到中立面约在 530–550 mm 高度，小腿肚上段在 390–420 mm 高度的切线变化很快。两处只在深屈明显。改变膝后软组织弯曲时的转面，让小腿肚的高点向内移一点，向膝下留余量。使用几何节点读取真实局部 X 角，按 22° 至 73° 渐入，保持骨向、蒙皮、髌骨、地面、静态比例和动作。重点看 257 侧后两角、前后的过渡、1057 小步与 581 零响应，另测左膝。

**保存与复看。** [R04b](../../../../../../../.local/old_sea_characters/c23-studio/versions/R04b/edit.blend) 左右各 [111 点的压缩层](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/edits/R04b.json)。按关节角在骨架前修形，各层峰值约 3.53 mm。重开核对 581、781、981 与 1215 的三级面和 R04 完全相同。237 帧约 0.84 mm，255 / 257 约 3.53 mm，1057 帧约 2.96 mm。按姿态变化，未写入动作帧号。

- [近侧后](views/R04b/257-bendcross-slate.jpg)小腿肚上缘变成长转折，[斜后](views/R04b/257-bendback-slate.jpg)后膝上方的小起伏变浅，[更靠后](views/R04b/257-fossa-slate.jpg)仍能看到皱起的暗部。保留肌腱旁的短痕，不能把软组织挤压磨得全无。[内侧](views/R04b/257-bendinward-slate.jpg)仍有遮挡，交叉看[内侧前方](views/R04b/257-insideforward-ref.jpg)和[侧下方](views/R04b/257-crossopen-ref.jpg)，膝前弧不受影响。[白泥](views/R04b/257-flexion-gesso.jpg)上方纹理还会辨出。
- [237](views/R04b/237-bendback-ref.jpg)与 R04 几乎相同，[248](views/R04b/248-bendback-ref.jpg)小腿弧渐宽，[255](views/R04b/255-bendback-ref.jpg)到[257](views/R04b/257-bendback-ref.jpg)没有翻边，[264](views/R04b/264-bendback-ref.jpg)和[273](views/R04b/273-bendback-ref.jpg)展开后上方的暗线逐渐变淡。[小步](views/R04b/1057-bendcross-ref.jpg)下端也比较顺。[正](views/R04b/581-kneeface-slate.jpg)、[斜](views/R04b/581-fromout-slate.jpg)、[后](views/R04b/581-popliteal-slate.jpg)站立没有支撑侧偏移，[05](views/R04b/781-watcher-ref-h.jpg)左膝和右脚位置保留。
- **另一侧**只在拍照副本，把 257 的骨局部变化通过源骨、目标骨静止空间和左右反射矩阵转给另一侧。[原左膝](views/R03b/257-leftKnee-slate.jpg)、[调权](views/R04/257-leftKnee-slate.jpg)、[加修形](views/R04b/257-leftKnee-slate.jpg)由挤紧走向舒展。左膝约 −73.29°，小腿肚上缘也变缓，[该样本三级](records/intervention/R04b-knee.json)无身体非共点交面。**保留**两层。对侧肘部另测时发现[左拇指反例](../../../../../v2/rejected_assets_tech_specs.md#os-c23-reverse-grip)，归入后面的手部检查。

<a id="r05"></a>
## R05 · 肘窝和前臂扭转

**动手前。** 父版 R04b。按 [04a](../design/anatomy/plates/04a-arm.png) 和 [04b](../design/anatomy/plates/04b-rotate.png) 看曲肘时内侧几条短折与两侧肌腹走向。R04b 在 [781](views/R04b/781-elbcrease-slate.jpg)、[981](views/R04b/981-elbcrease-slate.jpg) 和[松开](views/R04b/505-cubelbow-ref.jpg)的屈曲内面留有一段很黑的斜缝。局部观察对应上臂、前臂的过渡带，三级三角面最压缩处面积约为原来的三分之一。肘轴低 A 在 (±190.18, 17.74, 1079.13) 附近。按斜向曲面调整上臂与前臂的交接范围，留下肘尖、臂的扭转骨权重和腕手路径。先改这一项，若仍有问题再看角度响应。弱处是高握 981、转掌 375、松手 505 和 1215 抬臂。先前 [1164](views/R04b/1164-liftedge-ref.jpg)肘在画面下沿外，只作手开始抬起前的肩线依据。

**保存与复看。** [R05](../../../../../../../.local/old_sea_characters/c23-studio/versions/R05/edit.blend)，[权重](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/edits/R05.json) 240 点，两侧按内外和沿骨的距离渐变。最大权重差 0.097。781 帧肘内最受压处的面积比约 0.49，505 帧约 0.43。但有明显造型代价。

- [侧](views/R05/781-cubelbow-slate.jpg)和[后斜](views/R05/781-elbcrease-slate.jpg)肘内缝隙变宽，前缘出现一个突兀的角。[仰](views/R05/781-elblower-slate.jpg)暗线短了。高握 [981](views/R05/981-cubelbow-slate.jpg) 上缘尖点无法忽略。松手[461](views/R05/461-cubelbow-ref.jpg)先出现，[505](views/R05/505-cubelbow-ref.jpg)最突兀，[563](views/R05/563-cubelbow-ref.jpg)仍有。
- 转掌 [331](views/R05/331-armcurl-ref.jpg) 和 [451](views/R05/451-armcurl-ref.jpg)肘前留白放大，[375](views/R05/375-armcurl-ref.jpg)、[416](views/R05/416-armcurl-ref.jpg)掌背翻面时上臂收得太急。垂臂[前斜](views/R05/581-lazyarm-slate.jpg)与[侧](views/R05/581-lazyside-slate.jpg)差异很小。抬手[1164](views/R05/1164-liftedge-ref.jpg)肩面不变，[1184](views/R05/1184-liftedge-ref.jpg)、[1215](views/R05/1215-liftedge-ref.jpg)肘内有转面，前缘也偏硬。[05](views/R05/781-watcher-ref-h.jpg)正面很难看出，换[侧](views/R05/781-crook-ref.jpg)就能复现。**[退修留档](../../../../../v2/rejected_assets_tech_specs.md#os-c23-elbow)**。不沿用。

<a id="r05b"></a>
## R05b · 重新分配内肘的过渡

**动手前。** 回到 R04b。仍按 04a、04b，保留原来的扭转分配和上臂体积，在内侧近中央减缓权重斜率，拉长两端的衰减，把塑形量留给关节角。单独看 781 / 981 / 505 的上缘，保留手、腕、肘外侧、肩、33b 与动作。

**保存与复看。** [R05b](../../../../../../../.local/old_sea_characters/c23-studio/versions/R05b/edit.blend) 按[斜向轴距改两组权重](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/edits/R05b.json)，两侧共 290 点，最大权重差 0.0504，变化从窄处放缓到两头。保留扭转组。

- [781 侧](views/R05b/781-cubelbow-slate.jpg)和[后斜](views/R05b/781-elbcrease-slate.jpg)的缝比 R04b 短，[仰](views/R05b/781-elblower-slate.jpg)能看到内折还在两块肌腹之间。[981](views/R05b/981-cubelbow-slate.jpg)上端的尖角比 R05 小。松开时 [461](views/R05b/461-cubelbow-ref.jpg)和[563](views/R05b/563-cubelbow-ref.jpg)暗部缩短，[505](views/R05b/505-cubelbow-ref.jpg)上面还收得略急。
- [331](views/R05b/331-armcurl-ref.jpg)、[375](views/R05b/375-armcurl-ref.jpg)、[416](views/R05b/416-armcurl-ref.jpg)和[451](views/R05b/451-armcurl-ref.jpg)之间的转掌仍绕前臂，上臂没有被拉走。抬臂[起](views/R05b/1164-liftedge-ref.jpg)、[中](views/R05b/1184-liftedge-ref.jpg)、[高](views/R05b/1215-liftedge-ref.jpg)看肩、肘及手掌，臂的前缘连续。垂手[侧](views/R05b/581-lazyside-slate.jpg)和[斜前](views/R05b/581-lazyarm-slate.jpg)仍能认出肘尖。[后斜](views/R05b/781-graspBack-rake.jpg)内臂稍直，[反手](views/R05b/781-leftElbow-slate.jpg)的肘窝不再是黑缝，但镜像拇指问题仍然存在。**保留**这层。

<a id="r05c"></a>
## R05c · 大角度时肘窝外侧的转面

**动手前。** 父版 R05b。04a 中屈曲时靠肘的臂腹为缓转面，肘尖略硬。R05b 的 505 和 981 可见臂前面靠外转入肘窝上缘过急。保留两组权重、下段指向和肘尖，按前臂局部 X 角 30° 至 80° 在上缘向外分一点体积，沿肘内斜向收紧，垂臂不加。弱角同 R05b，检查最大曲度和扭转时是否又压紧。

**保存与复看。** [R05c](../../../../../../../.local/old_sea_characters/c23-studio/versions/R05c/edit.blend)的[双侧角度层](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/edits/R05c.json)各 136 点，峰值 2.69 mm。581 与 R05b 实面一致。781 用到约 2.68 mm，1215 约 1.25 mm。

- [普通握](views/R05c/781-cubelbow-slate.jpg)内肘上缘转圆，[低角](views/R05c/781-elblower-slate.jpg)肘尖和腕向没变。[高握](views/R05c/981-cubelbow-slate.jpg)最上面的尖端退掉，[斜后](views/R05c/981-elbcrease-slate.jpg)仍能看到一段真实暗缝。[松开](views/R05c/505-cubelbow-ref.jpg)时肘内压得更紧，保留这条斜线，不再向内添肉。781 [外侧](views/R05c/781-crook-ref.jpg)和[全身](views/R05c/781-watcher-ref-h.jpg)没有 R05 那个过宽的口。
- [331](views/R05c/331-armcurl-ref.jpg)、[375](views/R05c/375-armcurl-ref.jpg)、[416](views/R05c/416-armcurl-ref.jpg)、[451](views/R05c/451-armcurl-ref.jpg)掌弓翻转，肘上缘保留短斜坡。[抬臂](views/R05c/1215-liftedge-ref.jpg)肘内的凹面浅，指向仍向上。[反侧副本](views/R05c/781-leftElbow-slate.jpg)肘窝有薄线，肘尖保留。抽查 50 个原动作时点未见颈下非共点交面。**保留**。反手试姿拇指处另查。

<a id="r06"></a>
## R06 · 拇指根交接掌面

**动手前。** 父版 R05c。参考 [04c 握](../design/anatomy/plates/04c-grip.png)、[04d 掌弓](../design/anatomy/plates/04d-palm.png)，逐张看实际手的[内面](views/R05c/781-innerweb-ref.jpg)、[高握](views/R05c/981-topweb-ref.jpg)、[张开](views/R05c/505-openweb-ref.jpg)和[对侧试姿](records/intervention/R05c-thumb.json)。两边拇指近节靠掌有一道过尖的折棱。反手临时 781 与 981 各有 4 对交面。原高握右手没有交面，虎口根部也存在高度集中的压缩。两侧 M0 的对应点 3019 和 6467 相邻一圈由掌面组占约 0.67 迅速掉至约 0.01。邻域与杆的径向余量约 6 mm 以上。只在此处沿拓扑调整蒙皮，保留远端指腹、杆轴、五指角度和手臂。弱角为握紧的内面、松开时拇指的根部和临时反侧同样抓放。

**保存与复看。** [R06](../../../../../../../.local/old_sea_characters/c23-studio/versions/R06/edit.blend) 用[工作台沿面选区和权重平滑](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/edits/R06.json)，两侧在 3019、3387、6467、6835 四个点划定沿网面 19 mm 的范围，强度 0.61，两次，共 50 点。无角度变化。原低网与三级造型不变，变的是弯曲时如何跟随。

- [781 掌内](views/R06/781-innerweb-ref.jpg)虎口近端的勒痕变浅，[从手侧看](views/R06/781-acrossweb-ref.jpg)仍能看到一条细折。[981](views/R06/981-topweb-ref.jpg)握高时关系相同。[505](views/R06/505-openweb-ref.jpg)拇指根向指腹渐起，没有靠改变指节角度消除暗线。空手[腕线](views/R06/781-wristline-slate.jpg)和[背面](views/R06/781-graspLeft-slate.jpg)仍与腿分离。[右手](views/R06/581-fpalm-slate.jpg)、[左手](views/R06/581-digitair-slate.jpg)垂下的指列近乎平行，下一次看姿势。[握杆背光](views/R06/781-banister-rake.jpg)、[内侧](views/R06/781-take-rake.jpg)和[外侧](views/R06/781-handline-slate.jpg)看见原有指腹位置。
- [461](views/R06/461-fingers-slate.jpg) → [505](views/R06/505-fingers-slate.jpg) → [568](views/R06/568-fingers-slate.jpg)手掌整体出入没有改动。实际[原动作 116 帧](records/contact/R06.json)含 461–568 全段，所查颈下网格、发束与杆未见交面。圆柱最近顶点余隙约 0.077 mm。这不是受力接触。
- [反侧握紧](views/R06/781-webAL-ref.jpg)虎口根部勒痕变短，[张开](views/R06/505-webAL-ref.jpg)后还有一小段横向折痕，[高握](views/R06/981-webCL-ref.jpg)没有把拇指拉离掌面。[20 个反侧试姿](records/intervention/R06-thumb.json)从同一套骨变化得来，未见此前的交面。[对侧肘](views/R06/781-leftElbow-slate.jpg)上臂形体未动。**保留**。镜像副本仅查姿态，不含试杆，不代表左手持杖或双手系统完成。

<a id="r07"></a>
## R07 · 承重时肘尖和空腕的方向

**动手前。** 父版 R06。[01b](../design/anatomy/plates/01b-diagonal.png)的垂臂从肩峰到肘后有一小段斜度，前臂向前再转入手。05 左手落在侧前。R06 [侧](views/R06/581-lateralL-slate.jpg)肘与腕的前后差小，[正](views/R06/581-equal-slate.jpg)两手近平行。实面 581 腕臂距大腿约 17 mm，623 与 781 支撑侧最近约 9 mm。保持手指角度、骨长、锁骨、身体、承重、握杆侧和 05 全部接触不动。只在换重双侧、持杆及抬右手的空左臂调肩下、肘和腕的局部旋转。肘略向后，手略向前，腕向下，不用平移拉长。让腕稍迟于重心，呼吸闭环。最弱看 626 支撑左、710 支撑右时拇指与大腿、781 前臂后缘和 835 腕线。

**保存与复看。** [R07](../../../../../../../.local/old_sea_characters/c23-studio/versions/R07/edit.blend)，[四个可独立关掉的动作层](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/edits/R07.json)。逐关节在原骨长上求方向，写骨局部旋转向量。781 左肘后移约 8.6 mm，腕从 (253.6, −5.9, 840.3) 到 (251.0, 17.5, 851.0) mm。换重时按髋前几帧的位置差留一点滞后。卸力、承重和呼吸的变化幅度不同。

- [正](views/R07/581-equal-slate.jpg)两腕离身略近，[右侧](views/R07/581-lateral-slate.jpg)、[左侧](views/R07/581-lateralL-slate.jpg)肘后出现缓角，手指仍向下。[右前](views/R07/581-archR-slate.jpg)虎口转向身侧，[左前](views/R07/581-archL-slate.jpg)前臂末段有内斜。两张[右后](views/R07/581-archBR-slate.jpg)、[左后](views/R07/581-archBL-slate.jpg)和[正背](views/R07/581-rearg-slate.jpg)看见肘后小平面，手不贴腿。[双手](views/R07/581-fpalm-slate.jpg)的[中节](views/R07/581-digitair-slate.jpg)依然排得直。
- 626 [前](views/R07/626-weight-ref.jpg)[背](views/R07/626-reargaze-ref.jpg)左前臂在髋外侧靠得近，约在 623 最近 6.1 mm。710 [前](views/R07/710-weight-ref.jpg)[背](views/R07/710-reargaze-ref.jpg)右掌在大腿斜前，左臂收回。781 [空侧](views/R07/781-otherwatch-ref-h.jpg)腕向前、[背](views/R07/781-rearg-ref-h.jpg)指列从后缘露出一点。[迎面](views/R07/781-watcher-ref-h.jpg)、[835](views/R07/835-watcher-ref-h.jpg)、[913](views/R07/913-watcher-ref-h.jpg)、[961](views/R07/961-watcher-ref-h.jpg)右侧试杆未移，左手轻摆复位。[高握](views/R07/981-watcher-ref-h.jpg)左臂方向相同。[举臂](views/R07/1215-answer-slate-h.jpg)左手更藏在身侧，用相对侧看余隙。
- [下斜](views/R07/781-lowArm-slate-h.jpg)两侧肘形不再并直，[外腕](views/R07/781-wristline-slate.jpg)露出拇指，[后侧](views/R07/781-graspLeft-slate.jpg)掌指仍平铺。[90 次采样、88 个不同帧](records/contact/R07.json)未见交面，781 和 961 实面相合。**保留**，暂不据此估外衣净空。

<a id="r07b"></a>
## R07b · 拇指收拢，余指错落

**动手前。** 父版 R07。[01b](../design/anatomy/plates/01b-diagonal.png)两侧手指自然聚拢，[04d](../design/anatomy/plates/04d-palm.png)掌指近端高低不同。看过 [581 手背](views/R07/581-droopR-ref.jpg)、781 的[手背](views/R07/781-droop-ref.jpg)、[后斜](views/R07/781-droopBk-ref.jpg)和[指缘](views/R07/781-droopEdge-ref.jpg)。拇指张得较开，中、食指几乎平直，小指本来已弯。只作空手指骨旋转，拇指稍往食指方向落，食指留长，中、环指近端渐收，尾指少量跟随。保留腕、杆接触、张合试验、肘和形体。最弱看 623 右拇指靠腿与 710 左掌内侧，及 835、913 拇指会不会开得像抓物。

**保存与复看。** [R07b](../../../../../../../.local/old_sea_characters/c23-studio/versions/R07b/edit.blend) 由[四个姿势层](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/edits/R07b.json)同时动近节、并指与屈曲。**退修**。[88 个时点](records/contact/R07b.json#L3445)有指蹼或拇指根交面。按[原因与修法](../../../../../v2/rejected_assets_tech_specs.md#os-c23-droop)只保留证据，回到 R07。

- 581 [手背](views/R07b/581-droopR-ref.jpg)环指、尾指上提，[右斜](views/R07b/581-fpalm-slate.jpg)和[左斜](views/R07b/581-digitair-slate.jpg)并指过早，末节靠在中指投影上。781 [手侧](views/R07b/781-droop-ref.jpg)、[后斜](views/R07b/781-droopBk-ref.jpg)指列有弧，[正边](views/R07b/781-droopEdge-ref.jpg)能看到小指独立翘起。[掌外](views/R07b/781-wristline-slate.jpg)拇指落下，[背面](views/R07b/781-graspLeft-slate.jpg)腕线连贯。835 和 913 拇指形态相近，但从 623 右手到 710 左手，手背视角都看不到蹼内折叠。
- 正面与左右斜仍有收束，前斜左手中节重叠，626、710 手臂与腿分离。05 正侧背中对松指变化较敏感的是[左侧](views/R07b/781-otherwatch-ref-h.jpg)，1215 举臂对侧仍有遮挡。全身看着没有明显问题也退回。

<a id="r07c"></a>
## R07c · 留出蹼间展开量

**动手前。** 父版 R07。依据 04d 看中节和指尖先后变化，先在内存里测掌指根、近端指间和拇指各自容许的角度。减少主动并指和掌弓附近转动，把弧线分给中节与末节，食指仍长。保留腕及上一版保护项。回看同一组手、全身和 05 待机，最弱是指蹼、拇指掌面以及 623 靠腿的手。

**保存与复看。** [R07c](../../../../../../../.local/old_sea_characters/c23-studio/versions/R07c/edit.blend)。[试转记录](records/intervention/R07-limit.json)每行依次缩放四指近节、其余两节、拇指近节和拇指其余两节，581 与 623 同时取 0.45 / 1.18 / 0.35 / 0.55 已有指蹼交面。按各指重新写[四个动作层](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/edits/R07c.json)，食、中、环、尾指近节变化分别约 0.4、0.6、0.9、0.6 度，中节约 7.9、12.2、13.3、8.5 度，随动作略变。781 指端实面最大走约 12.7 mm。[与 R07b 同一组 90 次采样、88 个不同帧](records/contact/R07c.json)未见交面。**保留**。

- 581 [右侧](views/R07c/581-droopR-ref.jpg)由食指到小指依次变化，[右斜](views/R07c/581-fpalm-slate.jpg)看见中指略低于食指，[左斜](views/R07c/581-digitair-slate.jpg)指根留宽。781 [斜侧](views/R07c/781-droop-ref.jpg)两根长指末端投影相接，[右缘](views/R07c/781-droopEdge-ref.jpg)和[后视](views/R07c/781-droopBk-ref.jpg)可看出中节开始卷，拇指和指列仍分开。[近腕](views/R07c/781-wristline-slate.jpg)指尖对齐感缓和，[背斜](views/R07c/781-graspLeft-slate.jpg)拇指仍稍外张。835 和 913 有轻微开合，623 右手到腿约 8.1 mm，710 左手约 15.1 mm。
- 581 [正面](views/R07c/581-equal-slate.jpg)指端更靠内，[右前](views/R07c/581-archR-slate.jpg)与[左后](views/R07c/581-archBL-slate.jpg)能看到垂指端不再外顶。626 与 710 两边随换重保持距离。781 [正斜](views/R07c/781-watcher-ref-h.jpg)改动细小，[左侧](views/R07c/781-otherwatch-ref-h.jpg)看出左中指比先前收，[背](views/R07c/781-rearg-ref-h.jpg)腕线未动。[抬手](views/R07c/1215-answer-slate-h.jpg)空手仍有躯干遮挡。

<a id="r08"></a>
## R08 · 放开再握，四指先后

**动手前。** 父版 R07c。[04c](../design/anatomy/plates/04c-grip.png)和 [B12 松握](../anatomy/motion/release.mp4)看拇指何时让出杆身，461、505、568 及中间角看指根。四指离杆、收回时已有很小的先后，手完全张开时外侧三指像排直的梳齿。只在 461 至 568 内调整右指的局部旋转。保留最初和最终握紧姿势、掌弓、腕、臂、虎口主通道与杆径，复查中指和环指在近杆时是否先撞杆，及转面才能看到的小指末节和指缝。不会用挪杆、缩杆、变腕长或换镜头补接触。

**保存与复看。** [R08](../../../../../../../.local/old_sea_characters/c23-studio/versions/R08/edit.blend) 的[一条旋转层](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/edits/R08.json)。[改变的是原曲线上的时间和完全张开后的余弯](records/intervention/R08-finger-time.json)，用原四元数插值，换回各指局部增量。松开时小指最迟约 3 帧，收回时食指迟近 2 帧。在远离杆的区间里食指保留较少余弯，往外逐指增加。没有平移。与父版相比 461 和 568 的实面相合，478、505、548 指端最大差约 11.4、13.8、11.2 mm。**保留，进入全段复读**。

- [461](views/R08/461-fingers-slate.jpg) 五指位置相同，469 虎口让杆，[475](views/R08/475-fingers-slate.jpg) 小指还弯，480 食指先伸，488 腕退后四指离开。495 最长两指的轮廓仍与杆重叠，俯视看实际间隙。[505](views/R08/505-fingers-slate.jpg)、[515](views/R08/515-fingers-slate.jpg) 中指向内弯，外两指不再平排，529 向杆靠近，540 四指再次张开，[547](views/R08/547-fingers-slate.jpg) 食指最后回包，555 拇指回到对侧，568 复位。
- 从前斜看 [475](views/R08/475-openright-ref.jpg)、[488](views/R08/488-openright-ref.jpg) 腕先近杆再退，[505](views/R08/505-openright-ref.jpg) 余弯明显，[547](views/R08/547-openright-ref.jpg) 下两指先回来。俯看 [475](views/R08/475-openRoof-ref.jpg)、[505](views/R08/505-openRoof-ref.jpg)、[547](views/R08/547-openRoof-ref.jpg) 食指端的间距不同。俯看会遮掉下三指，用[侧前](views/R08/505-handline-slate.jpg)补看。505 [掌面](views/R08/505-openweb-ref.jpg)出现回弯小指，肘窝短暗线未变。781 [近掌](views/R08/781-innerweb-ref.jpg)、[侧掌](views/R08/781-acrossweb-ref.jpg)、981 [高握](views/R08/981-topweb-ref.jpg)保留 R06 的折痕变化。[05](views/R08/781-watcher-ref-h.jpg)与 R07c 相同。杆固定、手自由离开，是查动作的试件，尚无杖物理。

<a id="handoff"></a>
## 交接副本 · 仍为 R08

**保存前。** 交接件只设打开方式。工作台链保留第 781 帧、原动作和原始两级视口设置，评图与另存源件用第三级。打开 Blender 时先见 05 全身，脚和杆尾要在画内，时间轴先看 781–960。母版可逐层改动。核对原多分辨率、骨架和角色附件，不能为了展示重绑、换脸、合并或烘平曲面。另做两个独立复读，一个直接打开交接件，一个从未修改的 S B12 重放保留层。

**实际打开。** [原工作台 · S B12](desk/workbench-before.png)和[工作台 · R08](desk/workbench-after.png)用同一 781 帧和斜视角。[独立源件](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/FemaleMage-C23.blend)重开时的 [Blender 视口](desk/blender.png)另看。交接件把视口与渲染的多分辨率级别切到 3，并安排了正斜全身、时间轴和播放范围。原链仍然在 [R08 工作台版](../../../../../../../.local/old_sea_characters/c23-studio/versions/R08/edit.blend)。交接件直接打开不引用外部库，只有 Blender 的导入历史和虚拟渲染结果。独立源件用原生修改器、骨架、动作和属性。工作台提供编辑操作。

**重放。** 在新目录按[命令](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/README.md)从 S B12 依次重放保留的 15 份记录。另起子版把肩外缘层关掉，M0 局部最大改变 9.43 mm，M3 约 8.91 mm，再打开该层。两种重放结果、直接重开的交接件，分别与 [R08](records/R08.json) 核对四级静止曲面、权重、骨架、动作、头面附件和 11 个姿势的各网格摘要，均一致。具体范围见 [reopen.json](records/reopen.json)。这个试验专查能否回到同一个结果，不给审美下结论。

- **身份与尺寸。** R00 到 R08，保留 4,177 个固定控制点，静止坐标差为零。用 R00 静止面高于 1449 mm 的 266,618 个三级点交叉核对，最大差约 0.00024 mm。按 13 个姿势复读，最大差约 0.00041 mm，在浮点保存精度内。22 件发束和 8 件眼眉附件的网格、局部关系与原件同源。11 个姿势逐对象检查，改变的只有整身网格。骨长与骨架不变，动画差异只在两臂和掌指。低 A 素顶约 1666.78 mm，581 约 1665.01 mm，781 约 1660.59 mm。头发不进头身比。
- **分层。** [同一姿态三组对照](index.html#guide/levels)分别以控制网、同一控制网普通三级细分、原生三级雕刻求值。普通三级与原生三级为相同点序，静止面位移的第 95 百分位约 4.44 mm，最大约 10.14 mm。这是全部保留雕刻的量，不等于此次新增。相对 S B12 的三级静止面第 95 百分位约 2.33 mm，最大约 12.16 mm。看[肩胛与膝](plates/levels.jpg)，普通细分把控制点之间的折角磨圆，肩胛内缘、脊柱两侧、膝侧起伏和后缘小面都要看雕刻。腰腹的小凹与侧腹的转面在[第三组](index.html#guide/levels/3)最明显。[八组成对条件](records/layers.json)。
- **真实先后。** [改动记录](index.html#edits)以父版为左图，仅收入能在同一相机和出图条件下比较的画面。前文留每一步当时的取舍。R08 完成后才补齐 R00 的 16 张握杆局部和[横向比较](index.html#series/R08/25)缺少的 323 张。每版保留 781 持杆与 581 撤发各八向，再加同一组 11 个机位。补拍来自保存的工程，版本不重新求形。完整[补拍清单](records/series.json)和[工作台记录](records/decisions.json)区分原观察、补拍与之后的归档。R05、R07b 在工作台登记为退修，R08 登记为待用户评图。

<a id="final-views"></a>
## 从 S B12 到 R08 · 同机位复看

[完整人物图册](index.html)　·　[两边相机记录](records/photos/R00.json)和 [R08 相机记录](records/photos/R08.json)　·　[对照图](plates/overview.jpg)

| 实际画面 | 自审 |
|---|---|
| [自然站立八向](index.html#pair/rest)、[01b 四斜面](index.html#guide/shape) | 正面和右前看肩头到上臂，外轮廓往里收的时间稍晚，腋前不再孤立地顶出一块。右侧和左侧看胸外侧接肋弓与垂手的位置。右后看脊柱两边的体量，背面看两边肩胛外缘。左后看后腰接髋外侧，左前看肩胸明暗与指端。与原画仍有差距，腰背更直，手略离腿。原图用近似方向，右两栏才能直接量变化 |
| [待机八向](index.html#pair/all)、[正斜、侧、背斜](plates/stand.jpg) | 正面头顶、两脚和杆尾保持。右前与右侧能看屈肘，右后上臂挡一段杆。背面发束盖住颈根，左腿的承重线可读。左后、左侧和左前的腕弧更清楚。前斜和低机位看左手，食指与中指有些方向重叠。高机位能看肩胛和发束间隙 |
| [33b 原照](index.html#guide/face)、[待机时头颈](index.html#pair/head/4)、[白泥](index.html#pair/clay) | 正面看眼间距和下颌，侧面看鼻口与颈根，后面看发束落点。白泥眼偏淡，撤发时脸部更显平，未重塑头型。白泥、留边白泥、灰蓝原色分别检视了自然与持杆前斜。袖口和脚踝界线来自检查色 |
| [肩与上臂](index.html#pair/arm)、[腰部](index.html#pair/trunk) | 侧上臂后缘转面更连贯。前腋掠光仍有一小段锐线。抬手时后腋没有突然吃掉上臂。正、斜前与斜后看腹线缩短和腰凹。换重到另一边后没有把脐上暗影拖成一条深沟 |
| [膝和足](index.html#pair/knee)、[膝窝叠线](orbit.html#257/knee/delta) | 581 正膝、膝后、足尖、足跟与 781 杆尾基本不变。257 外侧深屈时，过尖的内夹角缩短，转内侧仍能见短折。1057 的后缘压缩比大步弱。两种步幅下小腿到膝窝都有余量。左侧反向屈曲与右侧同趋势 |
| [垂手、肘、指列](plates/details.jpg)、[握高改变](index.html#pair/high)、[另一侧](plates/mirror.jpg) | 581 右手和左手不再把四指伸成直排。持杆时空手稍向前，中节卷起，从边缘看尤其明显。781 的内肘斜后仍有一道深色短折。981 高握从侧面再看上缘。拇指根保留一条浅折。475、505、547 俯看掌心与杆，斜看外三指离杆先后。左边的反握试姿保留在记录中，未加进正式时间轴 |

<a id="movie"></a>
## 转台和动作 · 看完原速再拆开

全部影片由两版实际三级网格逐帧求值，30 fps，左 S B12，右 R08。两段转台只转相机，固定世界灯光。动作段固定相机。先整段原速播放，再以半速播放、抽帧并排看，在重点位置用四分之一速与相邻帧核对。[影片条件与帧数](records/motion.json)。原速和半速播放通过浏览器检查，逐帧判断来自原片帧与同机位定格。没有走跑的目标速度，没有用根位移假装在游戏里沿街走动。

| 动作 | 关注时刻与结果 |
|---|---|
| [自然转台](index.html#motion/turn)、[普通待机转台](index.html#motion/orbit) | 各 144 个角度，每格 2.5°。撤发看肩、腰、膝，正侧切换时上臂的粗细有连续过渡。转到持杆侧，手与侧腰重叠。另一侧看空手和肩背，发束仍会盖住后颈 |
| [左右移重](index.html#motion/shift/623) | 髋部先向左，约 639 最偏左，704 最偏右。手腕略迟。两脚三组足底点相对本段起点的平面移动最大约 0.10 mm。此处查蒙皮漂移，不把位移当作受力数据 |
| [待机](index.html#motion/breathe/835) | 781–960 共 6 秒。杆手接近固定，空腕有约 5.4 mm 的竖向起伏，头根约 2.1 mm。整身看变化很轻。用第 961 帧对第 781 帧，身体三级求值面重合。循环片省略重复的 961 |
| [抬手看掌](index.html#motion/lift/1215) | 1155 前后手开始抬，1184 前臂已弯，1209 右腕最高，1215 观察掌心，1260 回落。后腋保留窄暗线。空手有一段被躯干遮住。发束没有独立动态模拟 |
| [大步](index.html#motion/step/257)、[小步](index.html#motion/short/1057)、[膝后](index.html#motion/bend/257) | 237、255–260、285 查半屈、最大屈曲和收回。右踵高度峰值约 184 与 120 mm，左脚留在原位。大步时膝盖在 255 帧最屈，脚跟在 260 帧最高。两组是抬脚收回的动作测试 |
| [转掌](index.html#motion/twist/381)、[屈肘](index.html#motion/elbow/381) | 362 掌背朝上，381 转面，412 掌心向上。手腕与前臂一起转。肘前没有像 R05 那样挤出孤尖，持杆时的问题角度仍见上表 |
| [松握侧面](index.html#motion/release/505)、[前斜](index.html#motion/chase/505) | 475 手刚让杆，505 外三指还微弯，547 下两指先回来。逐帧看腕退、指节松、腕回、指腹收。最大的径向空隙出现在 503 左右。侧面投影短暂重合，结合俯看和实际面判断 |

**接触取样。** [完整 1,174 个源帧](records/contact/full.json)按原 11 个帧段求值，包括保留的早期诊断帧。身体取至少一个静止顶点在 1442 mm 以下的三角面，不查共享点的面。发束取姿势中至少一点低于 1446 mm 的三角面。另查可见的杆。范围内未检出非邻接身体自交、这些发面与身体交叉或杆与身体交叉。[工作台 BVH 独立复核](records/contact/bvh.json)在双手、右膝、右肘分区做 24 次复查。反侧单独看 [膝](records/intervention/R08-knee.json)、[肘](records/intervention/R08-elbow.json)和[拇指根 120 帧](records/intervention/R08-thumb.json)。这些临时反向姿势不显示试杆。

291 个有杆帧的杆尾在 (−251.94, 189.76, 0) mm，按 10.6845 mm 半径估算的顶点最小径向间隙约 0.077 mm，放开后最大约 18.99 mm。杆是固定测量物。顶点间隙、三角面检查与手指握力、真实接触压力是不同问题。没有检查所有帧间插值、头发之间、眼睑内部或穿衣后的碰撞。额外试姿需要重新查。

**停点。** 交接 R08，等待用户看形体和体态。未做正式衣装、法杖、表情、皮肤、角色动作控制或 Godot 接入。工具的服装试片单独留在[工具册](../../workbench/production/index.html)。
