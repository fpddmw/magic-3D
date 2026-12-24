# 第二次试穿的来路

[看样册](index.html)　·　[版本单](README.md)　·　[第一次看样的 L01–12](../form/history.md)　·　[退回原因和复做位置](../../../../../../v2/rejected_assets_tech_specs.md#dress-stride-return)　·　[重开](../../../../../../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/stride/README.md)

**从哪里接手**　这次只取 L12 的穿法、体量、支点和冻结的人物。允许改裁片、松量、主褶和衣片的临时受力方式。头身、原动作、法杖和机位不随困难帧调整。用户对 L12 的意见为「可以。这版好多了。就以 L12 为依据，开始 2.1–2.5。」本页的保留、撤回、旁路都是制作方意见。用户决定「我觉得很好了。开始 3.1–3.3。」S3 及其运动作为[局部制作](../fibula/README.md)的父版。

**如何找回**　下文的目录名相对于[本机样衣目录](../../../../../../../../.local/old_sea_characters/dress/stride/)。已保存的布面是每次落布的实物，压缩包不依赖原始缓存。用 [patterns](../../../../../../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/stride/patterns.tar.xz) 和 [cuttings](../../../../../../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/stride/cuttings.tar.xz) 取回纸样、摆放、落布和修改。历史着装与动作的源文件、原场次参数及时间序列在 [fittings](../../../../../../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/stride/fittings.tar.xz)。同级展开到新目录即可。封装中的故障日志将仓库根缩短成相对路径，原件留在 `issues/02-B1.log`。完整影片帧、大型 Blender 文件和中途的动作包留在本机。只保留切片的场次从头照常跑动作，文件夹中不补造未录的帧。

<a id="paper"></a>
## 从 L12 到 S1

所有定姿为 781，原方向和高度见[版本单](README.md#lock)。建模单位毫米。分片色用于看边，独解并列不表示合穿。每行点版本名可打开并排实物。

| 版本、前置 | 当时做法和画面 | 决定 |
|---|---|---|
| [00-design、01-cut](paper/first.jpg) ← [L12](../form/README.md) | 第一次展开衣片和布纹。内裙双边长 957，底围 2350。整衣沿原穿法安放，保留开放边 | 仅作起点 |
| [02-solo](paper/first.jpg) ← 01-cut | 脱开临时固定，独片各落 40 步。右肘挤成小褶，左袖角反卷。内裙侧缝被撑开 25.4，工作台中止。图中下身为定位，未存成内裙原解 | 退回摆片。留失败日志和已完成的五片 |
| [03-single](paper/release.jpg) ← 01-cut | 按纸样边长和身体距离重排再落 48 步。侧缝合上，外侧仍有一圈撑开的边 | 不收为 S1 |
| [04-light](paper/release.jpg) ← 01-cut | 轻料独解 64 步，外翻反而更明显 | 留换料反例 |
| [05-release](paper/release.jpg) ← 01-cut | 内裙先收针、合缝，再去掉缝线弹簧，55 步。持杖侧下摆仍拉起 | 回到版宽和归拢 |
| [06-redraft、06-cut](paper/cut.jpg) ← L12、05 的问题 | 腰围纸长 738，两道侧缝各 950，底围收至 2110。额外长度分到经向长褶 | 此版先试 B1 |
| [07-quiet](paper/release.jpg) ← 06-cut | 两道侧缝合后不再依赖弹簧，脱开定位 56 步。正面向下收长，侧面不过分张开。未靠增加身体外推量撑开 | **S1 的内裙** |
| [08-stack](paper/fit.jpg) ← 06-cut、07-quiet | 其余各片按内外顺序落 48 步。腰封翻起，斜搭压皱，屈肘袖角偏圆 | 回到腰口量体和共用袖版 |
| [09-stay、09-cut](paper/fit.jpg) ← 07-quiet、06-redraft | 在已落下的内裙量腰头，按相同开袖版重排两臂。分开前臂内袢和肘后角 | 重穿 |
| [10-wrap](paper/fit.jpg) ← 09-cut、07-quiet | 左短披被小指挂住，腰带下边收不齐。斜前比正面明显 | 改穿入方向 |
| [11-sewn](paper/cut.jpg) ← 09-stay、10 的问题 | 在真实手指内侧依次摆两层，按带宽放好腰口。保留未解的配边和方向，见[表](paper/schedule.csv) | **S0**。B1 的版沿用 06-cut |
| [12-hand](paper/fit.jpg) ← 11-sewn、07-quiet | 14 个部件接着 B1 叠穿。移去穿入引导后各解 48 步。小指下垂角放回，腰带保持交叉。肘弯、后腰和搭片仍有挤点 | **其余 S1**。先试动作，后收形 |
| [13-unlined、14-voile、15-heavy](paper/material.jpg) ← 11-sewn | 用样布独解、轻薄独解和偏硬独解，与同姿叠穿对照。看右袖、背披和反襟的垂长和弧度。肩、腰、髋、垂手的[横剖面](paper/sections.jpg)分开读 | 对照支线，不混入 12 的原解 |

**工程入口**　[S0 摆片](../../../../../../../../.local/old_sea_characters/dress/stride/edits/S0a/edit.blend)　·　[S1 原解](../../../../../../../../.local/old_sea_characters/dress/stride/edits/S1/edit.blend)　·　[原解怎么看](paper/notes.jpg)　·　[早期承托](#trial1)

<a id="sculpt"></a>
## 原解试穿后回到静态轮廓

下表的 16 起于第一次全套试穿 `early` 之后，主褶的 18、19、20 都重新取 17 的轮廓。上一稿用于对照，峰谷没有逐版叠加。工作台里按同一版型留每片的 `shape_layers`。原解的 `parent`、`version` 和 `physics` 仍指原来那一次落布。

| 实体版本 | 参照与决定 | 并排和另一向 |
|---|---|---|
| 16-soft ← 07、12 | 先收肘弯、手缘和后腰的折点。左前臂内袢仍在原位，邻边提起太多，出现缺口。退回 | [双侧袖口](form/hold.jpg) |
| 17-tacks ← 07、12 | 用到袢点的布长分配改动，复查压在下层边缘的袖口与襟边。保留低频轮廓 **S2** | [同向看 S1 和 S2](index.html#form/S1/S2/90) · [工程](../../../../../../../../.local/old_sea_characters/dress/stride/edits/17-tacks/edit.blend) |
| 18-fold ← 17 | 袖子横向连续几道高峰，像填了料。长披在肩缝里提前隆起。弃用该组峰线 | [持杖侧和右后](form/return.jpg) |
| 19-drop ← 17 | 袢边较顺，主褶在自由边之前全消失，前披仍有平行的管状峰。右上襟和反襟反叠 | [和 18、20 并排](form/return.jpg) |
| 20-sweep ← 17 | 主线从肩扣、肘弯和腰侧向下散，择一部分延续到自由边。保留为 **S3**，整套重穿。低角的后跟与袖背另审 | [定姿](form/angles.jpg) · [俯仰](form/check.jpg) · [工程](../../../../../../../../.local/old_sea_characters/dress/stride/edits/20-sweep/edit.blend) |

[正背五版](form/face.jpg)　·　[左右侧五版](form/profile.jpg)　·　[撤发袖](form/part.jpg)　·　[肩背右后](index.html#form/S1/S3/225)　·　[整圈](form/orbit.mp4)

<a id="motion"></a>
## 在原动作上试衣

下表按试穿问题排列。**参照** 指改动前的着装或相同输入的上一稿，装回外层时也要看相邻的单穿支线。点版本号进入三幅横比，左为参照，中为本版，右为本版另一向。P03 只有正面，首行三格按时间排列。试穿册标出各自帧号、方位与俯仰。主表的「实物」列直达图像。分辨率改变按同一竖向尺度并排，保留画幅边。改了输入、灯位、取景或分片色的组合在册内另记。`halfstep` 与原动作按同一时刻取样。

原件以场次名查找。每次 `runs/<场次>/source.json` 有实取参数、动作、骨架帧、位置和时间。`params.model` 指向当时的 `motion/<试件>/`，`stages/<场次>/` 留当时修改过的绑定或受力源件。沿用的依赖没有每次再抄，P03 组用未改的旧通用响应，早期单片分色沿用当时的棚光。首次原解的逐件复穿用 `stages/stair`，沿用 `stages/early` 的照明。读到 `P03`、`M01` 或 `A1` 等场次名、试件名时，以该目录为准，不抵扣同名的工作包或衣片。

<a id="stairs"></a>
### 早期 S1 的连续穿入记录

[同帧分片](motion/first.jpg)　·　[第一次全套白泥](motion/early.mp4)。下列双视角在最初的 S1 承托上重放。两列分别为持杖侧和斜后，均保留整段。先看 B1、再加两襟，其后才看肩袖。

[内裙](../../../../../../../../.local/old_sea_characters/dress/stride/motion-cuts/S1-B.mp4)　·　[左内襟](../../../../../../../../.local/old_sea_characters/dress/stride/motion-cuts/S1-C1.mp4)　·　[加反襟](../../../../../../../../.local/old_sea_characters/dress/stride/motion-cuts/S1-C2.mp4)　·　[短搭](../../../../../../../../.local/old_sea_characters/dress/stride/motion-cuts/stairCStart.mp4)　·　[腰披](../../../../../../../../.local/old_sea_characters/dress/stride/motion-cuts/S1-F.mp4)　·　[双袖](../../../../../../../../.local/old_sea_characters/dress/stride/motion-cuts/S1-G.mp4)　·　[发扣](../../../../../../../../.local/old_sea_characters/dress/stride/motion-cuts/stairHStart.mp4)　·　[撤惯性](../../../../../../../../.local/old_sea_characters/dress/stride/motion-cuts/stairplainStart.mp4)　·　[撤接触](../../../../../../../../.local/old_sea_characters/dress/stride/motion-cuts/S1-void.mp4)

部分早期 Metal 图在跨场重新装载时出现黑影，短搭、发扣、撤惯性只补了同姿预热的起始帧。旧片与补片都留在原目录。S3 逐片复查各次独立载入。故障和隔离见[台账](../../../../../../v2/rejected_assets_tech_specs.md#dress-stride-return)。

<a id="trial1"></a>
### 第一次试穿 · 从内裙到发扣

| 本次与参照 | 试件、重点 | 实物 | 画面和取舍 |
|---|---|---|---|
| [P03](index.html#history/P03) · 起点 | M01 · 沿用试架初穿 | [222 / 0°](trail/P03.webp) | 最早的内裙试件。两个副视口只有背景，保留正面静息、腾空和后踢三帧。侧后方向由 P03b 重新打开。 |
| [P03b](index.html#history/P03b) ← P03 | M01 · 换到较高分辨率复查 | [222 / 0°](trail/P03b.webp) | 原模型和承托不动，重新打开视口，正面对照同一帧。补录的侧面能看见后脚穿出，继续回到经向量布。 |
| [swing1](index.html#history/swing1) ← P03b | M01 · 经线跟腿 | [222 / 0°](trail/swing1.webp) | 初版按衣摆高度反查腿，弯腿时会找错位置，侧后有回折。 |
| [swing2](index.html#history/swing2) ← swing1 | M01 · 从腰向下量 | [144 / 260°](trail/swing2.webp) | 沿腿量布修掉一段回卷，慢跑时膝前鼓出过长的弧。另存 contact2 的数值旁查。 |
| [swing3](index.html#history/swing3) ← swing2 | M01 · 剪短向前的牵引 | [144 / 160°](trail/swing3.webp) | 前摆收回，后跟换重时仍挤在开口里。要分开跟和胫骨。 |
| [swing4](index.html#history/swing4) ← swing3 | M01 · 分开近侧和远侧 | [225 / 260°](trail/swing4.webp) | 后靴开始能退出。转弯时杆侧整条压低，足背前的纵褶易断。 |
| [swing5](index.html#history/swing5) ← swing4 | M01 · 让手和杖参加承托 | [222 / 260°](trail/swing5.webp) | 叠加手掌与杆约束后，最窄处集中到杆和小腿之间。下一项另看步行换重。 |
| [hitch5](index.html#history/hitch5) ← swing5 | M01 · 补看袖侧膝前 | [082 / 90°](trail/hitch5.webp) | 换机位寻因。小腿和杖前后夹住一支褶，走路比直立时容易暴露。 |
| [swing6](index.html#history/swing6) ← swing5 | M01 · 让压痕向两侧传 | [096 / 260°](trail/swing6.webp) | 缩小了外露的范围，纵褶谷依然容易漏过稀疏支撑。回换绑定。 |
| [swing7](index.html#history/swing7) ← swing6 | N01 · 内裙重新取样 | [082 / 90°](trail/swing7.webp) | 沿褶面加密后杖侧连贯，另一侧膝上还有短时接触。 |
| [swing8](index.html#history/swing8) ← swing7 | N01 · 只穿内裙走完一遍 | [222 / 90°](trail/swing8.webp) | 先让掌心下的布向内收，脚跟在高处退出。保留用来判断是否由盖襟引入新问题。 |
| [loose1](index.html#history/loose1) ← swing8 | N02 · 加左内襟 | [096 / 95°](trail/loose1.webp) | 两片都只靠腿，襟和里裙会交换前后。需要在原先的布上取承托点。 |
| [carry1](index.html#history/carry1) ← loose1 | N02 · 让里层传力 | [082 / 95°](trail/carry1.webp) | 近膝外襟能被托起。第二层盖回时还要重新看滑动和上层余量。 |
| [double1](index.html#history/double1) ← carry1 | N03 · 盖右反襟 | [220 / 95°](trail/double1.webp) | 两边都能跟上内裙，但杖旁压痕不连续。 |
| [double2](index.html#history/double2) ← double1 | N03 · 反襟让杆 | [101 / 260°](trail/double2.webp) | 杆在外了，里外片的压痕宽度却不匹配。叠片后有反色。 |
| [outer1](index.html#history/outer1) ← double2 | N04 · 补全短搭片 | [102 / 260°](trail/outer1.webp) | 白模拓宽遮挡，用同次分色复查真实先后。 |
| [outer1id](index.html#history/outer1id) ← outer1 | N04 · 同版认片 | [434 / 260°](trail/outer1id.webp) | 侧面在杆旁漏出反襟的底色。不能只靠显示颜色判断压叠。 |
| [outer2](index.html#history/outer2) ← outer1id | Q4 · 分层承托 | [222 / 260°](trail/outer2.webp) | 前膝仍把两条前边一起推向前，和步幅图里的让路不同。 |
| [slide1](index.html#history/slide1) ← outer2 | T4 · 让前唇向两侧滑 | [219 / 260°](trail/slide1.webp) | 膝口打开。小腿上方褶线突然拐弯，前下缘没有拖尾。 |
| [slide2](index.html#history/slide2) ← slide1 | U4 · 按原纸样回接布纹 | [225 / 260°](trail/slide2.webp) | 经向一致后，近脚一段能弯，但前下缘的牵引还偏强。 |
| [slide3](index.html#history/slide3) ← slide2 | U4 · 放掉前摆牵力 | [434 / 260°](trail/slide3.webp) | 快跑正侧更连续。收步时灰蓝褶谷被挤在杖和小腿间。 |
| [slide4](index.html#history/slide4) ← slide3 | U4 · 缩窄杆侧压区 | [434 / 260°](trail/slide4.webp) | 内裙松开了，上层仍按窄槽走，收步出现缺口。 |
| [slide5](index.html#history/slide5) ← slide4 | U4 · 按内外次序卸压 | [432 / 260°](trail/slide5.webp) | 小腿空间回来了，右上襟仍在短搭片下露边。 |
| [slide6](index.html#history/slide6) ← slide5 | U4 · 调整反襟受力面 | [102 / 260°](trail/slide6.webp) | 侧面收口较连贯。下一项保留整段复核后跟。 |
| [stride1](index.html#history/stride1) ← slide6 | U4 · 腰下原速 | [436 / 260°](trail/stride1.webp) | 整段看开口、后踢和停步。该组没有上身斜披和袖，不能说明整件的状态。 |
| [mantle1](index.html#history/mantle1) ← stride1 | A5 · 回装腰带和两披 | [225 / 156°](trail/mantle1.webp) | 左肩和右腰之间出现连续斜线。肘弯打开后，披片上缘空间还需试袖。 |
| [sleeve1](index.html#history/sleeve1) ← mantle1 | A6 · 挂回双袖 | [222 / 260°](trail/sleeve1.webp) | 提杖一侧从袢转到袖尖，空手一侧摆得过直。保留作收形起点。 |
| [hair1](index.html#history/hair1) ← sleeve1 | A7 · 恢复发与肩扣 | [225 / 225°](trail/hair1.webp) | 发束压住肩缝，斜披尾露在发下。继续查斜后遮挡。 |
| [early](index.html#history/early) ← hair1 | A7 · 第一次全套试穿 | [144 / 260°](trail/early.webp) | 原解能运动，但背披有小窝，袖沿和短搭片过碎。回 2.3，先收轮廓。 |

<a id="trial2"></a>
### 按 20 的主褶重穿 · 困难动作

| 本次与参照 | 试件、重点 | 实物 | 画面和取舍 |
|---|---|---|---|
| [rewear1](index.html#history/rewear1) ← early | B7 · 按 S3 重穿 | [237 / 0°](trail/rewear1.webp) | 收形后体积变了。原先试穿对应在空手袖内和踝后都不再合适。 |
| [rewear2](index.html#history/rewear2) ← rewear1 | B7 · 把肘弯还给袖口 | [144 / 95°](trail/rewear2.webp) | 肩到里袢之间需要绕过屈肘。后脚高点仍把腰后一次抬起，回到里裙单试。 |
| [instep1](index.html#history/instep1) ← rewear2 | B8 · 先放出后靴 | [224 / 260°](trail/instep1.webp) | 后靴开始从下缘退出，高位时纵褶被压成近似直线。 |
| [instep2](index.html#history/instep2) ← instep1 | B8 · 放长后边 | [222 / 112°](trail/instep2.webp) | 前摆卸力后，小腿前外侧有一处擦布。回查受力方向。 |
| [instep3](index.html#history/instep3) ← instep2 | B8 · 重分胫前余量 | [222 / 112°](trail/instep3.webp) | 保留内裙单穿。回装外襟后才看得出相邻层是否仍能滑开。 |
| [rewear3](index.html#history/rewear3) ← rewear2 | B7 · 带回新的下摆 | [225 / 260°](trail/rewear3.webp) | 膝上托住了，斜披下角和反襟却一同向后堆起。改下层取样。 |
| [rewear4](index.html#history/rewear4) ← rewear3 | B9 · 在纸样上记滑移 | [225 / 155°](trail/rewear4.webp) | 前开口能让膝，回折边附近仍会交换先后。左袖开始按两条经线分配弯量。 |
| [rewear5](index.html#history/rewear5) ← rewear4 | B9 · 补局部接触片 | [102 / 260°](trail/rewear5.webp) | 杖侧袖山偏硬，左侧开口还不够顺。重取袖口与反襟的承托点。 |
| [rewear6](index.html#history/rewear6) ← rewear5 | B10 · 调整取样间距 | [296 / 260°](trail/rewear6.webp) | 后肩与里袢位置回来，转弯时杆沿压痕仍窜色。 |
| [rewear7](index.html#history/rewear7) ← rewear6 | B10 · 里外分宽窄 | [102 / 260°](trail/rewear7.webp) | 杆上方的压区收住，回到白泥看膝和后踢。 |
| [clay7](index.html#history/clay7) ← rewear7 | B10 · 同解白泥 | [225 / 260°](trail/clay7.webp) | 右肩下面还能看到抬得过早的后摆。换脚前胫侧留量不足，拆到内裙。 |
| [instep4](index.html#history/instep4) ← instep3 | B8 · 从后跟往上分担 | [237 / 112°](trail/instep4.webp) | 腰后减轻。踝上方刚卸力时有短时擦碰，重穿看相邻帧。 |
| [rewear8](index.html#history/rewear8) ← rewear7 | B10 · 把袖尖从腕上放开 | [222 / 95°](trail/rewear8.webp) | 腰下改善，但单点拖动把左袖中段折成角。 |
| [rewear9](index.html#history/rewear9) ← rewear8 | B10 · 整角绕肘摆 | [222 / 95°](trail/rewear9.webp) | 能看见余摆，外缘却像一根硬直的杆。分开近肘段和尖端。 |
| [rewear10](index.html#history/rewear10) ← rewear9 | B10 · 沿布长积两段角度 | [222 / 95°](trail/rewear10.webp) | 肘的加减速传过来，尖端还能后到。改用原速查膝前转折。 |
| [cycle10](index.html#history/cycle10) ← rewear10 | B10 · 侧后两路整段 | [237 / 270°](trail/cycle10.webp) | 快跑第 236 到 237 帧的前摆变化过猛。重回膝、胫和里裙的接触。 |
| [instep5](index.html#history/instep5) ← instep4 | B8 · 提前承接膝盖 | [219 / 112°](trail/instep5.webp) | 膝的跳动收敛，脚上方仍到近处才推布。 |
| [instep6](index.html#history/instep6) ← instep5 | B8 · 让胫前向下传力 | [217 / 112°](trail/instep6.webp) | 下缘仍会在越过正前方时突然换边。取消正负分支。 |
| [instep7](index.html#history/instep7) ← instep6 | B8 · 保持受力的方向 | [217 / 112°](trail/instep7.webp) | 下边开始连续，膝和膝下仍可能拉成两段。 |
| [instep8](index.html#history/instep8) ← instep7 | B8 · 贯通膝下经向 | [228 / 112°](trail/instep8.webp) | 连续性改善，快速换腿时仍有跟随滞后。 |
| [instep9](index.html#history/instep9) ← instep8 | B8 · 用实际速度预测受力 | [217 / 112°](trail/instep9.webp) | 保存运动试件。接触在原动作的每次更新中累积，回到整套。 |
| [rewear11](index.html#history/rewear11) ← rewear10 | B10 · 带回内裙与杆压 | [222 / 0°](trail/rewear11.webp) | 膝前跳动减小。腰头斜搭仍有色边，试着归齐绑点。 |
| [rewear12](index.html#history/rewear12) ← rewear11 | S3 · 试腰头刚性 | [225 / 95°](trail/rewear12.webp) | 还原腰带时的逆变换取错方向。背后尖棱加重，弃用。 |
| [rewear13](index.html#history/rewear13) ← rewear11 | S3 · 按 781 还原关节 | [222 / 0°](trail/rewear13.webp) | 腰头回到原位置。短搭离开腰后，几条自由边的承托顺序仍不一致。 |
| [rewear14](index.html#history/rewear14) ← rewear13 | S3 · 给短搭传递承托 | [231 / 260°](trail/rewear14.webp) | 从反襟向腰斜搭传递。加速时局部还有一块反色。 |
| [press14](index.html#history/press14) ← rewear14 | S3 · 换白泥跑过完整起停 | [225 / 260°](trail/press14.webp) | 杆线能脱离，蹬地附近前斜搭和后跟上方仍显硬。 |
| [rewear15](index.html#history/rewear15) ← rewear14 | S3 · 试共用屈髋转角 | [222 / 0°](trail/rewear15.webp) | 约束了上端，也在对侧翻出内裙。放弃同转角。 |
| [rewear16](index.html#history/rewear16) ← rewear14 | B11 · 按底下八个影响点回接 | [296 / 260°](trail/rewear16.webp) | 短搭片的承托跟上了，但压到杆时把接触改回去了。 |
| [rewear17](index.html#history/rewear17) ← rewear16 | B11 · 交换压叠与杆压顺序 | [434 / 260°](trail/rewear17.webp) | 杖沿恢复，局部又有反襟露出。继续改压力的作用范围。 |
| [rewear18](index.html#history/rewear18) ← rewear17 | B11 · 按已压紧程度传位移 | [225 / 260°](trail/rewear18.webp) | 杆旁次序恢复，再看高速后腰，腰下仍有一段过早抬起。 |
| [halfstep](index.html#history/halfstep) ← rewear18 | live-S3 · 同动作改为每秒 60 步 | [450 / 260°](trail/halfstep.webp) | 缩短时间步，后腰突起仍可见。转回查经向张力。 |
| [rewear19](index.html#history/rewear19) ← rewear18 | live-S3 · 卸掉腰后上半段牵力 | [225 / 155°](trail/rewear19.webp) | 侧面顺下来了。外襟翻到近水平时，披角会落进外襟。 |
| [turn19](index.html#history/turn19) ← rewear19 | live-S3 · 换起脚和转向 | [282 / 248°](trail/turn19.webp) | 手动输入变了，杆线和后摆仍能分开。另查高踢时的两层先后。 |
| [rewear20](index.html#history/rewear20) ← rewear19 | live-S3 · 保留托起处的弧高 | [227 / 260°](trail/rewear20.webp) | 错层时段缩短，仍只沿站姿朝后退。应按翻起后的布面找支点。 |
| [rewear21](index.html#history/rewear21) ← rewear20 | live-S3 · 取下片实际朝上的表面 | [225 / 260°](trail/rewear21.webp) | 在抬起的后跟处沿重力落下。原先压进外襟的边回到上层。 |

<a id="trial3"></a>
### 按整段原速再收一次

| 本次与参照 | 试件、重点 | 实物 | 画面和取舍 |
|---|---|---|---|
| [sway](index.html#history/sway) ← rewear21 | live-S3 · 复查整段背披 | [222 / 260°](trail/sway.webp) | 白泥下能辨出上段仍早早离开臀部。后跟最高时腰后又多出一截体积，回到内裙。 |
| [seat1](index.html#history/seat1) ← sway | live-S3 · 卸掉臀部牵引 | [222 / 260°](trail/seat1.webp) | 把后踢的载荷留在后跟附近。腰下先顺着人体下落，再向靴子打开。背披尖和同侧襟边仍挤在一起。 |
| [wear](index.html#history/wear) ← seat1 | live-S3 · 换到看样棚光 | [225 / 260°](trail/wear.webp) | 高点仍保留层次。提杖时原人体在衔接处多出一点修形余量，回到里衫同步。 |
| [loft](index.html#history/loft) ← wear | live-S3 · 同步里衫修形 | [039 / 0°](trail/loft.webp) | 复用原人体实际播放中的 18 道修形。里衫牵拉差别很小，另留去掉外层的对照。 |
| [reversing](index.html#history/reversing) ← loft | live-S3 · 提杖后临时折返 | [221 / 21°](trail/reversing.webp) | 改为固定朝向跟随。收步时杖杆擦过反襟。原速下很难看清，取原杖表面复核。 |
| [hems](index.html#history/hems) ← loft | live-S3 · 让开杆身 | [435 / 260°](trail/hems.webp) | 反襟单独收压，杆和反襟分开了。下面的内裙没有一起受压，叠层的间隙局部更窄。 |
| [retreat](index.html#history/retreat) ← reversing | live-S3 · 反向复查 | [221 / 21°](trail/retreat.webp) | 杆线连续。只调整反襟不能解决小腿和杖之间的压叠，保留作对照。 |
| [ease](index.html#history/ease) ← hems | live-S3 · 按受压弧面分配余量 | [432 / 260°](trail/ease.webp) | 内裙和两襟只在杆压的弯曲区一起让，离开之后各自卸力。收步时小腿、腰头和内侧搭边仍会贴进里层。继续拆开检查。 |
| [settle](index.html#history/settle) ← retreat | live-S3 · 同一反向输入重试 | [221 / 21°](trail/settle.webp) | 原杖最贴近反襟的地方留出了缝隙。临时停步后又起跑，没有重置袖尖和后摆。 |
| [turn](index.html#history/turn) ← braking | live-S3 · 同一急停重起输入 | [125 / 258°](trail/turn.webp) | 改从另一脚起步，冲刺中放开再起跑，检查双襟和背披能否在下一步接上。 |
| [seamsOuter](index.html#history/seamsOuter) ← ease | live-S3 · 靠近看杖旁 | [433 / 260°](trail/seamsOuter.webp) | 重拍胫侧，整套分色下杆线清楚，金棕上襟的边被青灰片压过。另留内外两层。 |
| [seamsInner](index.html#history/seamsInner) ← seamsOuter | live-S3 · 只显两襟和内裙 | [433 / 260°](trail/seamsInner.webp) | 撤去短搭与长披的遮挡，右反襟仍盖住了大部分折谷。承托继续生效。 |
| [seamsBlue](index.html#history/seamsBlue) ← seamsInner | live-S3 · 分离内裙检查 | [434 / 260°](trail/seamsBlue.webp) | 杆右侧看到小腿露出。核对同一时刻的实测肢体和杆轴，叠层的常态预留比剩下的空间更大。 |
| [calfSingle](index.html#history/calfSingle) ← seamsBlue | live-S3 · 按截面分净宽 | [433 / 260°](trail/calfSingle.webp) | 用 R14b 的小腿截面估计夹缝，最紧的一帧内裙让开了。下一帧受压面仍竖直。 |
| [calfThree](index.html#history/calfThree) ← seamsInner | live-S3 · 窄处复查两襟 | [433 / 260°](trail/calfThree.webp) | 撤遮挡后看见一片内裙越过反襟。局部支撑点和之间的显示面没有一起转向。 |
| [calfWhole](index.html#history/calfWhole) ← seamsOuter | live-S3 · 外层出现蓝点 | [433 / 260°](trail/calfWhole.webp) | 整装分色下能看见小点。保留此支线，继续找受压面的朝向。 |
| [tangentSingle](index.html#history/tangentSingle) ← calfSingle | live-S3 · 随小腿滚动 | [434 / 260°](trail/tangentSingle.webp) | 压缩轴随腿和杖的实际公切面变化，小腿退回内裙里面。复查外层。 |
| [tangentThree](index.html#history/tangentThree) ← calfThree | live-S3 · 转面后的边缘 | [433 / 260°](trail/tangentThree.webp) | 两襟在受压中心的先后顺序恢复。内裙的一个褶谷仍在杆旁露出。 |
| [tangentWhole](index.html#history/tangentWhole) ← calfWhole | live-S3 · 找松开时的缺口 | [435 / 260°](trail/tangentWhole.webp) | 几层各自恢复，下一步在反襟下缘出现一处蓝色小角。折叠释放要沿同一个方向。 |
| [quiltSingle](index.html#history/quiltSingle) ← tangentSingle | live-S3 · 让压痕随杆回松 | [434 / 260°](trail/quiltSingle.webp) | 压在一起的折边在小腿离开时逐渐恢复，单看内裙可见一道很深的阴影，未见小腿露出。 |
| [quiltThree](index.html#history/quiltThree) ← tangentThree | live-S3 · 再看反襟背面 | [433 / 260°](trail/quiltThree.webp) | 在相同站位和动作下留下双襟与内裙，反襟上原先的深蓝点不再可见。 |
| [quiltWhole](index.html#history/quiltWhole) ← tangentWhole | live-S3 · 恢复外披 | [435 / 260°](trail/quiltWhole.webp) | 贴杖时浅蓝襟边能保持完整。下缘几层依然很近，局部面仍会接触。 |
| [arc](index.html#history/arc) ← ease | live-S3 · 完整收步重穿 | [433 / 260°](trail/arc.webp) | 回到原机位。身体减速，杖侧从夹紧到恢复，背披和袖角稍后才落下。本次送评的运动白模。 |
| [crossback](index.html#history/crossback) ← settle | live-S3 · 换向时再试 | [221 / 21°](trail/crossback.webp) | 沿用反向输入和固定朝向的相机，最先触杆的弧边能让开杖。小腿退出时短搭仍然很贴。 |
| [pace](index.html#history/pace) ← turn | live-S3 · 换脚急停 | [125 / 258°](trail/pace.webp) | 同一串连贯输入重试急停和再起。空手一侧的袖角在跑步极点仍有偏直的长面，保留供看样。 |

<a id="film"></a>
## 本次看样对应的场次

下列场次都能在归档中查具体输入和实际动作。`arc` 对应本次送评版本。`motion-cuts/loft-pack` 和 `motion-cuts/ease-pack` 分别保留前两套影片。[压痕对照](motion/staff.jpg)和[分层相邻帧](motion/gap.jpg)记录最后一处退修。录入动作为每秒 30 次，没有在影片中插帧、变速或手工修边。取景大小按正交竖向范围，角度按人物自身，固定方位另注。

| 成片或图组 | 实际场次与对应关系 |
|---|---|
| [侧后](motion/walk.mp4)、[正左](motion/across.mp4) | `arc` 的 1、2 和 0、3，从 000 到 501。镜头 0 为正面、1 为持杖侧、2 为斜后、3 为空手侧、4 为斜前 |
| [旧衣侧](motion/oldside.mp4)、[旧衣后](motion/oldback.mp4) | `heritage` 的 0、1 对 `arc` 的 1、2。G10 走原共环，用原练习杖。[同光板](motion/before.jpg)另用 `oldfit` 留帧 |
| [原解对照](motion/refit.mp4)、[分色](motion/layers.mp4)、[撤惯性](motion/inertia.mp4) | `s3s1loft`、`arc` 同取 1。分区用 `s3colours` 的 0、1。撤惯性对 `s3inert` 的 0 |
| [固定地面](motion/fixed.mp4) | `s3launch` 030–142、`s3sprint` 209–237、`s3arrive` 368–501 原序相连。三次都从静息起算，保留入镜前的速度 |
| [急停重起](motion/changes.mp4)、[反向折返](motion/outside.mp4) | `pace` 000–455、`crossback` 000–473。从相同原动作输入新的指令。后者为不随朝向旋转的分区画面 |
| [环看](index.html#ring/225/225)、[撤片](index.html#remove/F1/225/1) | `s3angles0–3` 各八向，十四个时刻。`s3less` 后接片名，四向八相位。C1 初录在收步前中断，保留原件，展示用从头完整重录的 `s3lessC1again`。撤惯性取 `s3inert`，撤接触和布摆取 `unloaded` 和 `pinned`，两项都不会执行新版杆压。`s3shirt` 与 `s3line` 单独查里衫修形 |

**复看顺序**　先在原速看 [434 前后的停步](index.html#film/walk/422)。再从[后侧低角](index.html#ring/225/225_-20/222)比较腾空和最高点。[分层撤回](index.html#remove/K/225/1)可以辨别角的运动来自惯性还是接触。[复开场景](../../../../../../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/stride/View.command)后也能自行给出其他输入。
