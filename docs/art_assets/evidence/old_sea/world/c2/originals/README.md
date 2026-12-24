# 女法师 · 原始人体资产的形体核查

[退回原因](../../../../../v2/rejected_assets_tech_specs.md#os-c2-body) · [上次适配](../fit/README.md) · [既有来源调查](../../workbench/body-research/README.md) · [角色设计图](../design/anatomy/README.md)

[看 Studio 的同级对照](../design/anatomy/review.html#studio/knee) · [看 MPFB 插件实读](../design/anatomy/review.html#mpfb/api-neutral-front) · [角色图纸与原件分界](../../../../../v2/old_sea_character_production.md#body-prep)

**2026-12-21 · 只核来源，未选底。** 上次 Studio 的 00 和原包拥有完全相同的控制网，但失去了原生多分辨率雕刻。上一轮 MPFB 的 00 能用一个成年女性形态文件复原。这个输入只用了原工具能力的一小部分。上述两点都不能解释或修好旧 04g 的双膝半蹲和肩胛不动。原件保留各自的姿势、身高、头和手。没有装配 33b、配准到角色、试绑、雕刻角色或改动工作台。

<a id="studio"></a>
## A　Blender Studio 的原层保留了什么

![同一机位的普通细分、原生雕刻与法向差](overview.jpg)

**先看后肩与膝盖。** 膝前从一段圆弧变成前方的窄面和下方回转的阴影，后肩从一块圆面分出肩胛、三角肌和后腋的深浅。外轮廓的变化远没有明暗交界显眼。查看[肩背](../design/anatomy/review.html#studio/blade)、[膝侧](../design/anatomy/review.html#studio/kneeside)、[膝窝](../design/anatomy/review.html#studio/hollow)、[外肘](../design/anatomy/review.html#studio/elbow)、[掌背](../design/anatomy/review.html#studio/wrist)及[脚趾](../design/anatomy/review.html#studio/foot)。问题还在。原始腋下有夹线，伸展的肘无法说明弯曲时的挤压，膝窝的两缘依旧较浅，原件的体型和脸也不代表女法师。

### 原包和旧 00

- 从 [Blender 官方资源页](https://www.blender.org/download/demo-files/)给出的 [Human Base Meshes 下载目录](https://download.blender.org/demo/asset-bundles/human-base-meshes/)核对版本。读取本机留存的 `human-base-meshes-bundle-v1.4.1.zip` → `human_base_meshes_bundle.blend` → `Body Female - Realistic` → `GEO-body_female_realistic`。读身体本体，移去资产库中摆放用的平移，保留局部坐标。没有换用风格化人形或单列的手足。
- [原包、控制网与旧件指纹](studio.json)中可查到一个内置 `MULTIRES` 修改器，视口、雕刻、渲染和最高层级都是 3，质量 4，`is_external=false`。这里的“层”指多分辨率级别。未发现可独立开关的三份美术笔触记录，不能据级别推断作者在哪一层雕了哪一笔。参见 [Blender 4.5 多分辨率说明](https://docs.blender.org/manual/en/4.5/modeling/modifiers/generate/multiresolution.html)。
- 原包控制网 10,582 顶点、10,590 面。与旧的 `.local/old_sea_characters/c22-fit/studio/versions/00/edit.blend` 本地点坐标逐点相同，面起点和顶点索引顺序一致。旧件栈中只有 `SUBSURF`，视口 1、渲染 2、质量 3。[旧 00 设置与原生二级](../design/anatomy/review.html#studio/level00-knee)在原控制网上复现旧参数。[旧 00 肩前](../design/anatomy/review.html#studio/level00-shoulder)与[旧 00 手腕](../design/anatomy/review.html#studio/level00-wrist)同理。旧稿的来源遗漏从这个环节已经发生。
- 重新打开原件后，在同一个控制网上比较原生 Multires 和单独的普通 Catmull–Clark。两边质量均为 4，按 3 → 0 → 1 → 2 → 3 读取依赖图求值结果。检查每级点数、面数、面起点及顶点序列，末次三级与初次一致，原始网格仍一致。下表的 C 是普通细分，M 是原生多分辨率，数字表示级别。

| 同级比较 | 每侧点数 / 面数 | 膝前法向差中位数 | 膝前法向差 P95 | 膝前法线夹角 P95 |
|---|---:|---:|---:|---:|
| 0　原控制网 | 10,582 / 10,590 | 0 | 0 | 0° |
| [C1 和 M1](../design/anatomy/review.html#studio/level1-knee) | 42,342 / 42,340 | 1.40 mm | 2.61 mm | 8.07° |
| [C2 和 M2](../design/anatomy/review.html#studio/level2-knee) | 169,362 / 169,360 | 1.43 mm | 2.61 mm | 10.53° |
| [C3 和 M3](../design/anatomy/review.html#studio/knee) | 677,442 / 677,440 | 1.41 mm | 2.61 mm | 11.26° |

**数值怎么读。** 取同序点 M 与 C 的坐标差，投到 C 的单位法线上后取绝对值。P95 是样本的第 95 百分位。每个点权重相同，不按面面积加权，也不计算最近表面距离。膝前取 C 的局部坐标 `|x| < 210 mm, 370 ≤ z < 480 mm, y < −25 mm`，两侧合计三级 1,789 个有效点。它框住一片区域，不能把该区域等同单块髌骨。全身法向差中位数约 0.39 mm，最大 8.14 mm 在腋下附近。用这个最大值描述整条腿会严重失真。

<a id="layers"></a>
### 原有的层级能恢复多少

![膝与手背的同机位位移分布](retained.jpg)

除了上面的同级实验，再为每个级别各开临时的独立对象和网格副本。保留 0、1 或 2 级后只在副本上去掉更高级别，使用 Multires 内的 Catmull–Clark 补回第 3 级，再与未改动的 M3 对应点比较。保留 3 级为对照。读数沿 M3 的法线，区域也按 M3 划分，故首行不必与上表完全相同。[全部残差](detail.json) · [同视角分布图](../design/anatomy/review.html#studio/maps-knee) · [色阶与符号](offsets.json)

| 保留后重建到 3 | 膝前中位数 | 膝前 P95 | 肩区 P95 | 肘区 P95 | 手区 P95 |
|---|---:|---:|---:|---:|---:|
| 保留 0 | 1.393 mm | 2.597 mm | 2.723 mm | 1.354 mm | 1.211 mm |
| 保留 1 | 0.221 mm | 0.632 mm | 0.469 mm | 0.154 mm | 0.216 mm |
| 保留 2 | 0.059 mm | 0.163 mm | 0.124 mm | 0.040 mm | 0.066 mm |
| 保留 3 | 0 | 0 | 0 | 0 | 0 |

**一级已经保住了不少主要起伏。** 从一级或二级重新增加面数，仍会损失膝侧、腋内、手背和脚趾的小转折。残差也含插值误差，不能拆算每层贡献百分比。三色图都绘在原始 M3 上，颜色来自几何坐标差，橙向外、蓝向内，±3 mm 外截色。第一列相对 C3，沿 C3 的法线，后两列相对保留一级或二级的重建形态，沿 M3 的法线。脚趾附近少量极值另见[脚部](../design/anatomy/review.html#studio/maps-foot)。原包的完整修改器、网格和对应关系需要一起留存。点号一致只能验证控制网，不能证明原层还在。

<a id="mpfb"></a>
## B　MPFB 的女性输入与局部调节

![相同机位下改变小腿、上臂与前臂的不同效果](targets.jpg)

### 先核旧稿取了什么

从[固定提交](https://github.com/makehumancommunity/mpfb2/tree/232321450cb8f1090efb30dd70465c6749dc94d6)读 `src/mpfb/data/3dobjs/base.obj`、`targets` 和插件代码。hm08 共 19,158 点，单取 `body` 组 13,380 点、13,378 个四边形，其余为辅助几何。该数据目录有 1,258 个压缩目标文件，没有内置的 .blend 人体工程。实际运行插件后，裸对象上的修改器为隐藏辅助几何的 Mask，形体来自形态键。这份输入中没有发现与 Studio 同类的内置 Multires 雕刻。此结论只针对该版随包数据，不覆盖社区角色或另外制作的高级雕刻。参见[底网和辅助几何](https://static.makehumancommunity.org/mpfb/docs/assets/basemesh_and_helpers.html)与[目标文件](https://static.makehumancommunity.org/mpfb/docs/assets/concept_targets.html)。

- [hm08 和女性输入](../design/anatomy/review.html#mpfb/base-front)按原始点序用 `(x,−z,y) × 100 mm` 转轴。所有对照统一加高 818.99 mm，以单一成年女性输入的脚底为基准。不要自动把每个变化后的足底重置到地面。
- `F` 为 hm08 加 `macrodetails/caucasian-female-young` 的原始位移，权重 1.0。沿用旧 00 的来源，名称按上游文件写。它改变全部 13,380 个体表点。与旧 `.local/old_sea_characters/c22-fit/mpfb/versions/00/edit.blend` 的面序一致，最大点位差不足 0.00013 mm。平均肌肉和平均体重的附加目标文件在这一版为零行，单独叠加无变化。[原文件和逐项数据](mpfb.json)
- `F0` 只看控制网，`F2` 是普通二级细分，214,050 点，214,048 面。普通三级可达 856,194 点，这个数字不表示增加了作者雕刻。[正面](../design/anatomy/review.html#mpfb/front)、[肩前](../design/anatomy/review.html#mpfb/shoulder)、[外肘](../design/anatomy/review.html#mpfb/elbow)、[整腿](../design/anatomy/review.html#mpfb/leg)和[膝部](../design/anatomy/review.html#mpfb/knee)看得到平滑的作用与上限。原网的局部前突、过直的上臂后缘以及膝下缺少停顿，在细分后仍在。

### 把每项变化分开看

在 F 上一次只加一组原文件，左右配对时同步，权重 1.0。先看同机位效果，再减掉位移，最后直接复位 F，防止误差进入下一项。直接减回的最大残差不足 0.00012 mm，重放 F 坐标完全复原。点数统计只算体表。这批端点只用于诊断，不是给女法师的参数单。

| 对照 | 移动的体表点 | 本次可见结果 |
|---|---:|---|
| [整体肌肉增加](../design/anatomy/review.html#mpfb/mus-front) / [减少](../design/anatomy/review.html#mpfb/less-back) | 3,778 / 2,757 | 腰和肩有变化。增减两组数据不互为相反数，增加全身肌肉也不保证每个位置都更宽 |
| [身体比例](../design/anatomy/review.html#mpfb/prop-side) | 13,366 | 手、腿、关节相对位置一起变。上游的 ideal 只是文件名 |
| [肩部](../design/anatomy/review.html#mpfb/shoulder-blade) / [上臂](../design/anatomy/review.html#mpfb/upper-elbow) / [前臂](../design/anatomy/review.html#mpfb/elbow-inner) | 326 / 418 / 310 | 后腋和肘上下的肌腹能分开调，单开到最大会出现突起。用这些形态不能验证提臂时肩胛的滑动 |
| [前臂横向](../design/anatomy/review.html#mpfb/width-elbow) | 3,588 | 手和手腕也发生位移。原文件 `lowerarm-scale-horiz-incr` 不适合直接当作固定腕点的加粗操作 |
| [大腿](../design/anatomy/review.html#mpfb/thigh-leg) / [小腿肌肉](../design/anatomy/review.html#mpfb/shin-leg) | 524 / 335 | 膝上和小腿后方的体量可变化。小腿上段的坡度随之改变 |
| [膝围减少](../design/anatomy/review.html#mpfb/knee-knee) / [小腿围增加](../design/anatomy/review.html#mpfb/calf-leg) | 528 / 400 | 膝围会牵连小腿，围度变化本身没有给出髌骨的窄面 |

<a id="plugin"></a>
### 用原版插件交叉检查

在临时用户目录用 Blender 4.5.3 LTS 离线注册固定源码包，manifest 写作 2.0.18。调用原版 [HumanService.create_human](https://github.com/makehumancommunity/mpfb2/blob/232321450cb8f1090efb30dd70465c6749dc94d6/src/mpfb/services/humanservice.py#L1558-L1623) 和 [TargetService](https://github.com/makehumancommunity/mpfb2/blob/232321450cb8f1090efb30dd70465c6749dc94d6/src/mpfb/services/targetservice.py#L989-L1098)，没有操作 GUI、运行角色工作台或保存插件设置。按 0.1 的源比例，关闭自动落地，保留身体遮罩，读取实际求值后的 13,380 个体表点。原始点、实际权重、激活的形态键、回零与最大差值见 [mpfb-api.json](mpfb-api.json)。

1. **相同来源的女性参数。** 从服务默认值开始，设 `gender=0`，沿用原稿单一来源，年龄、肌肉、体重等保留 0.5。原包[宏形配置](https://github.com/makehumancommunity/mpfb2/blob/232321450cb8f1090efb30dd70465c6749dc94d6/src/mpfb/data/targets/macrodetails/macro.json)的性别插值范围为 −0.01 至 1.01。两项分量为 0.9902 和 0.0098，后者低于默认筛选值 0.01。实际女性权重 0.9902。与旧 00 的点位差中位数约 0.51 mm，最大 0.894 mm。[正面](../design/anatomy/review.html#mpfb/api-neutral-front)和[膝前](../design/anatomy/review.html#mpfb/api-neutral-knee)十分接近。不能把原来的体态问题归咎于这个差别。
2. **服务默认混合。** 只把服务默认的性别切到女性，保留其余混合权重。[默认混合与单一来源](../design/anatomy/review.html#mpfb/api-blend-front)最大点位差 18.22 mm，全身发生变化。此处比较的是配置，没给角色更换身份。
3. **肌肉与比例。** 以上述单一来源的女性参数为起点，分别只把 `muscle` 或 `proportions` 从 0.5 改为 1.0，主要目标的权重均约 0.97079。与直接满量加该文件的试验最大差约 1.06 和 1.40 mm。[整体肌肉](../design/anatomy/review.html#mpfb/api-max-elbow)会影响大段轮廓，[比例](../design/anatomy/review.html#mpfb/api-ideal-leg)还改变膝和脚的位置。不能用它们解决全部骨性转折。
4. **七组局部键。** 对单一来源的插件对象逐个调用原生 `load_target`，每组权重为 1.0，再归零与移除。两臂、腿和围度各项的实际影响点数与文件实验相符。前臂横向目标开启后，+X 侧远端手部取样带位移中位向量为约 (28.5, −48.0, −33.1) mm。归零后每组点位均与原始对象一致。四组宏形与七组局部键按实际权重重算，文件叠加与插件读数之差均小于 0.001 mm。这里只验证了服务与形态键，对交互面板联动或绑定后的关节尚无结论。

<a id="cut"></a>
## 从原件实切和换光复核

- **实切。** [Studio 截面](studio-section.svg) · [MPFB 截面](mpfb-section.svg) · [三角面交点、轮廓和量尺](cuts.json)。在各自原件的 +X 侧，按同一 Z 水平面与求值网格的三角面求交，取包围框中心靠近目标的闭环。宽深由完整交线取极值，图上用沿周长等距的 128 点。前向为 Blender 的 −Y。图纸 06 是以人物为准的设计坐标，分开使用。
- **Studio。** Z 约 448 mm 的膝截面在 C3 为 98.01 × 107.12 mm，在 M3 为 100.71 × 109.36 mm。保留一级再还原三级已是 100.63 × 109.80 mm，宽深相近仍有明暗差。
- **MPFB。** 取二级细分后 Z 约 315 mm 的小腿，F2 为 105.14 × 109.36 mm。单开小腿肌肉是 124.14 × 146.03 mm，单增小腿围是 132.83 × 139.84 mm。这里量的是固定高度的宽与深。变化时关节可能移动，数值不代表骨轴正交截面。另存的 `mpfb.json` 含未细分控制网的边线读数，不能和这里混用。
- **实拍。** [机位和灯](angles.json)固定每一个来源的正交取景、原始尺度、相机方位、视野、光位和曝光。共 181 张原件图，含 15 张带符号差值图。Cycles / Metal，AgX，统一无纹理哑光材质。蓝灰练功服仅借旧 00 的面分区做统一着色，不移动点、不加厚、不套衣网。白灰全身与象牙白关节分别固定材质，对每个来源的正面、前斜、肩背、外肘和膝前换四次光。见[原生三级](../design/anatomy/review.html#07/studio-blade)和[女性输入](../design/anatomy/review.html#07/mpfb-blade)。仅比较同一来源同一机位的版本，不能用两个原始 A 姿的差异判定优劣。

**限度。** 本轮说明了哪些信息在源包里、哪些在旧转换中丢失、哪些可由独立参数改变。尚未核准角色的肩宽、关节变形、头颈过渡、指杖接触、皮肤着色、待机重心和运动。两路底模均未选用。旧建议仍撤回，后续工作回到[人物生产规程](../../../../../v2/old_sea_character_production.md#body-prep)。

---

## 动手前

**2026-12-21 · 只核原件。** 需要从三维原件分清原来有什么、哪一步丢了、靠哪种手段能取回。按各自原始站姿和尺寸拍同机位白泥，标出可见差别和无明显差别处。先看两侧全身，再看肩腋、肘腕、腿膝与足。用同一套斜光和掠光查局部，最危险的是只看平滑表面、按顶点数判优劣或把不同原始姿势误当形体差异。
- **MPFB**　核 hm08 基础网、成年女性输入、体型和局部目标是否真的存在、如何组合。原始目标单独施加与撤回，区分基础造型、区域参数和光滑细分。对照旧 00 的取法。
- **Blender Studio**　从原包重开写实女性。对比原控制网、同级普通细分、原生 Multires 各级。局部看肩峰、腋下、膝前、小腿和掌足，查原层本身有多少形变，避免把提高采样密度当作作者的雕刻。回对上一轮 00 使用的网格。
- **边界**　临时内存里的只读研究副本，不装 33b、不重配准或造型，不评价尚未验证的变形和最终美术。角色和工具都不动，止于两份来源的证据。

## 已见的区别与第二次复查

- 原件的普通细分与原雕刻同机位并排，最明显的三处为髌骨下缘、后腋与掌背。仅看正面全身会低估这些变化。普通细分从 1 升 3，剪影变圆，膝前仍然不清楚。
- 旧 00 两份控制网都留在原位置。按相同点序和两种平滑方式重新核对。Studio 额外做一次保留低级别、在临时副本里重新细分到 3 的实验，判断各级经普通重建能带回多少。最大的残差在脚趾附近，不能拿全身极值描述膝盖。
- MPFB 的小腿肌肉目标改变的不止一条轮廓。另有文件名带 `lowerarm-scale-horiz` 的输入让手随前臂发生明显移动。继续分开检查两种输入、固定高度剖面与点位。文件名不直接当作造型结论。
- **复查前**　从 Studio 的实际 M3 和普通 C3 上截膝、腿与肘的水平轮廓，比较低级别重建。MPFB 从原始形态和区域目标上取同高切面。每路线只比较自身，暂不配成同一姿势。切片能量宽深，不能评价腿弯起来是否漂亮。

**读切片之后。** Studio 在 z 448 mm 的 +X 膝截面，普通三级宽约 98.01 mm、深约 107.12 mm，原生三级宽约 100.71 mm、深约 109.36 mm。保留一级再重建到三级，这一截面的宽深已经接近原形，不能说丰富度全来自最后一级。还要看局部小平面。下一项用同机位的带符号差值图，查膝、肩胛、肘与掌背具体是哪里向外或内收，以及保留一级和二级的损失。

**复查插件取值前。** 单项位移文件能说明顶点怎样动，但不足以说明 MPFB 自己如何组合。用固定版在临时离线的 Blender 进程加载服务，核对生成的基础形态、宏形权重与局部形态键。先看复原旧 00 的一种明确输入能否一致，再看原插件的默认混合、肌肉与比例变化是否同一回事。只用原包自己的参数，不套 7.8、不装角色、不改工作台或日常 Blender 设置。
