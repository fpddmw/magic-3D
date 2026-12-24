# 旧海之下 · 头部造型工作台实拍

[启动 Blender](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/studio.command) · [操作与复作](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/README.md) · [规格与分工](../../../../../v2/old_sea_workbench.md) · [来源与许可](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/library/README.md) · [工具 1 历史记录](../versions/README.md)

**2026-12-20，停在工具复查。** 本页只演示静态头部编辑、对照和恢复。原生模板、校准图、局部笔触和历史试件用于检查工具。人物没有选底或开工，审美签收留给用户。

## 先用一分钟亲自试

| 在本机打开 | GNM Head 4.0 | MPFB 2 | 看哪里 |
|---|---|---|---|
| 版本记录 | [八版](../../../../../../../.local/old_sea_workbench/studies/bench-gnm/history.html#02-draw/other) | [六版](../../../../../../../.local/old_sea_workbench/studies/bench-mpfb/history.html#02-draw/other) | 从 `02-draw` 换到侧面，再回到左斜。单看侧面会漏掉对侧的突起。点「滑动对照」拖分界 |
| 同机位测量 | [双版标点](../../../../../../../.local/old_sea_workbench/studies/bench-gnm/inspections/01-link/studio/desk.html#measure) | [轮廓和截面](../../../../../../../.local/old_sea_workbench/studies/bench-mpfb/inspections/01-link/studio/desk.html#sections) | 切正面、侧面、仰视后量值不变。拖剖面，看唇缘和眼眶 |
| 关掉一笔 | [颧弓](../../../../../../../.local/old_sea_workbench/studies/bench-gnm/inspections/05-on/studio/desk.html#brush) | [颧弓](../../../../../../../.local/old_sea_workbench/studies/bench-mpfb/inspections/05-on/studio/desk.html#brush) | 拖唯一的图层权重到 0，再拉回 1。只关这笔，眼距与唇部仍沿用修改后的输入 |
| 实际换光 | [三种灯位](../../../../../../../.local/old_sea_workbench/studies/bench-gnm/inspections/01-link/studio/desk.html#lights) | [三种灯位](../../../../../../../.local/old_sea_workbench/studies/bench-mpfb/inspections/01-link/studio/desk.html#lights) | 在「Blender · Cycles 原图」下切换同一机位的图，观察鼻翼投影和眼下暗面 |
| 固定灯位转台 | [逐帧看 GNM](../../../../../../../.local/old_sea_workbench/studies/bench-gnm/inspections/02-draw/studio/desk.html#lights) | [逐帧看 MPFB](../../../../../../../.local/old_sea_workbench/studies/bench-mpfb/inspections/02-draw/studio/desk.html#lights) | 拖到 320° 再走几帧。两边同一相机、灯光、角度，只有右侧加了联动及笔触 |

[双底网连续转台 · MP4](../../../../../../../.local/old_sea_workbench/inspections/turntable.mp4) 使用另一次较密的取样。上排 GNM，下排 MPFB。每行左为原位，右为联动加单笔。每 2° 一个角度，共 180 帧，24 帧/秒，7.5 秒。网页逐帧版每 10° 一张。两种均为实际 Cycles 渲染。实时网格旋转和换灯只供快速观察。

表中工程、完整原图与视频留在本机 `.local`。离线网页要用带 WebGL 2 和 DecompressionStream 的浏览器打开。干净检出可直接从头新建，照[两套原生命令](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/README.md#native-cli)重做操作和转台。下文图片随工具文档保留。

<a id="workspace"></a>
## Blender 中的工作区

![启动器有两个原生入口，续作栏指向明确打开过的一个草稿](home.jpg)

首页实拍来自打开过 `01-link` 的临时副本。全新环境的续作栏为空。工具试件和人物工程各有自己的续作记录。把旧 C1、人物资料、旧配方和历史适配器从临时工具副本中拿掉，两张原生底网仍可分别新建、保存、复开、导出静态 GLB 和离线页。用临时目录在两类工程间来回切换，重开后的工作副本和父版都归属各自工程。实际人物目录没有创建。

| [造型](edit.jpg) | [对照](compare.jpg) | [版本](versions.jpg) |
|---|---|---|
| ![造型，正面与侧窗](edit.jpg) | ![对照，标点和水平剖面](compare.jpg) | ![另存版本与缺项](versions.jpg) |
| 原生形体、分区保护、独立笔触 | 目标留在主窗，旁窗固定另一角度 | 下版计划随另存写入新稿，父版不变 |

在当前稿查看[原图和旁视口](reference.jpg)，用[雕刻副本](draw.jpg)落笔，再收回独立层。工具会保留原位，版本快照和 Blender 当前可写副本分开。重开需要从启动器进入。直接双击 `.blend` 不会自动加载插件。

![提交前的版本树，当前 02 直接比较 01，06 和 07 从 00 分出](history.jpg)

两次复作都从 `00-native` 开始。`01-link` 调整眼与口周，`02-draw` 加一层，`03-mix` 从方案重开换输入，`04-off` 只关单笔，`05-on` 再开启。GNM 另从 00 派生两个独立的单轴版本。已逐版看过正面、侧面和左斜侧，记录留在各自版本。这里保留草稿，未送人物评审。

两套工程共 14 个版本。每版分别用新的 Blender 进程从 `edit.blend` 和该版目录内的 `study.json` 打开。两条路径都核对了网格与附件、标点、原图、灯光和相机，并在同一位置读回相同的控制点。只拷走一份方案不能带走父版或原图，跨机器继续时请保留整个工程目录。

<a id="sources"></a>
## 两个独立起点

![正面、斜侧和正侧，首两行是原生入口，末行是只读旧样本](sources.jpg)

MPFB 保留宏形下的源头部、开放颈根及唇间缝隙，眼球按同一宏形的辅助点放置。GNM 保留原生眼、齿龈、舌和皮肤。透明角膜的光学和完整口腔运动都未制作。两套眉线与睫线用于看附着，可隐藏。旧 C1 只用于复查，原始文件和前次版本未改写。

![同一 GNM 中性模板分出两条身份方向，其他输入保持为零](axes.jpg)

两行变体分别只开 `head_000` 的 +1 和 `head_001` 的 −1。第一条收窄外轮廓，第二条使面颊更饱满，唇颏前后关系也不同。它们只证明静态身份方向能各自保存、重开。没有接入 GNM 全量参数、表情、骨架或 UV。

<a id="measure"></a>
## 同机位看标点、剖面和灯光

![双版标点，头部坐标实测和输入权重分开列示](measure.jpg)

[原图标点与裁框](card.jpg) · [整图对齐与残差](overlay.jpg) · [睑缘结构线](lines.jpg) · [侧面轮廓与中线剖面](sections.jpg) · [可拖动的转台](player.jpg) · [四向转面](turn.jpg)

- 校准图取自未改的 GNM 正交渲染。在离线页标颅顶、内眦、鼻尖和颏尖，共五点，裁框后下载，随图读回 Blender。原件、标点和来源说明随版本保存。换角度时隐藏正面叠图，调参不重新贴合。故意把点集单轴拉长 20%，统一缩放、旋转和平移后仍有约 5.84 像素均方根误差。不会强行把误差抹掉。
- 用边长 30、40、50 mm 的直角三角形校准正交投影和 90° 夹角。切透视，30 mm 的边相对中心面远近各移 55 mm，在中心尺度上约为 28.66 和 31.47 mm。12 个机位切换后，三维读数不随屏幕变化。
- 黄点取控制网，深度遮挡后隐藏。浏览器结构线结合深度、法线和有序的上下睑、唇缘。截面画实际三角面与平面的交段，口腔内环不跨空隙连接。Blender 视口切控制网，网页切一级细分网，`measure.json` 的 `sections` 来自 Blender 评估面。精细处随细分层级有差异。
- 数值可检查尺寸和相对变化，选点本身仍需人工复核。重拾的是最近控制点。唇间尺寸只取中线两个指定点，不表示整条唇缝的最小距离。没有可靠依据的目标列留空。

![旧 B 和 C 的眼角倾角。两版原有其他区别，只用于检查量角方式](tilt.jpg)

两稿原来给局部旋转的输入分别为 −7.18°、+2.63°。在头部 XZ 平面，从每侧内眦往外眦量得 B 左 12.09°、右 12.01°，C 左 1.13°、右 1.10°。旋转中心、衰减与底网原有斜度都参与最终结果。不能用一次输入代替实测，也不能把两张脸的全部差异归给这个参数。

![同一斜侧固定机位，参考光、侧掠光与顶光，左右只改变形体](lights.jpg)

换光时鼻翼投影和下睑明暗明显变化。对照同一角度的外轮廓和口周剖面，可分出形体前移和阴影变深。编辑灯跟随观察，固定灯下的原图和转台保留拍摄条件。

<a id="reuse"></a>
## 换输入与撤一层

![眼距与眼球深度联动，原唇缝保留](links.jpg)

`01-link` 两侧眼距合计增加 3.024 mm，眼球及睑缘一起后移 0.672 mm，口周前移 1.476 mm。耳、鼻、颈锁定。眉线、睫缘和虹膜都随所属区域移动。MPFB 上下唇原有空隙仍然可见，侧面还可见颈根的截断。GNM 原型的下弯口缝也保留。此操作没有解算闭口接触。

![两套底网各自用 Draw 落笔。每行左侧换过控制，中间仅关图层，右侧恢复](brush.jpg)

用 Blender 原生 Draw 笔刷在两个雕刻副本各落一笔，经侧栏收回。保留可复作的 [GNM 层](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/recipes/fixtures/gnm-stroke.json) 和 [MPFB 层](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/recipes/fixtures/mpfb-stroke.json)。两张底网的落笔各自独立，分别涉及 308 和 140 个控制点。更换眼距、口周、颧颊、下颌及来源控制后，近侧颧弓的突起仍在，反侧没有复制。转到另一侧可能看不到这个缺陷，左斜能看清局部过渡偏硬。这个反例适合检验图层可逆性。

| [权重 1](delta.jpg) | [权重 0](off.jpg) | [权重 0.05，缩小色阶](micro.jpg) |
|---|---|---|
| ![整笔影响区](delta.jpg) | ![撤去局部层](off.jpg) | ![0.25 毫米色阶](micro.jpg) |

A 固定在 `04-off`，B 取 `05-on`。颜色只表示 B 面部相对 A 同点位移的长度。权重归零，浏览器量化带来的最大残差约 0.0016 mm。导出零权重方案，再交给 Blender 重算，和 `04-off` 的面部及附件一致。`03-mix` 与 `05-on` 的完整网格也一致。改动后需查实际形面时以 Blender 为准。

<a id="failures"></a>
## 故意放错材料

| [父版图放到子版](blocked.jpg) | [恢复子版原图](restored.jpg) |
|---|---|
| ![错图位置和两次拦截记录](blocked.jpg) | ![正确图恢复同机位](restored.jpg) |

在临时副本先移开 `01-link` 的侧面，再拿 `00-native` 的侧面顶替。送评两次被拦，历史页先记缺图，再指明错版来源。补回子版原图后恢复同机位对照，状态仍为草稿。篡改原图会触发原件指纹不符。检视页与本版不匹配时历史页不再提供该链接。人工补图只作待核附件。

其他反例包括互换两副底网的笔触、接反上下睑或上下唇、错配标点、空笔触和越界裁框。均被拒绝。对异构传递分别给上、下睑和上、下唇单独输入，复查对侧边线。只有已适配的三种 MPFB 来源能用于 GNM，其他目标没有通用保证。

**可用边界**　这是一套 Blender 4.5.3 LTS 静态头部工具。不能自动判定造型优劣、解剖正确性、眼球和口腔的全程无穿插，也不会把任意外部拓扑变成可编辑底网。变更点序需要重新适配。没有开展游戏内捏脸、表情、全身、运动、材质或 Godot 实景验收。
