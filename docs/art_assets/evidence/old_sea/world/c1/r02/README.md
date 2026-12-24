# 旧海之下 · 女法师头部重制 r02

[阶段与停止条件](../../../../../v2/execution_roadmap.md#playable-world) · [技术路线](../../../../../v2/old_sea.md#head-study) · [C0 定稿](../../c0/README.md#approved) · [旧稿和原检视台](../README.md)

**2026-12-19　01–03 已交，停在白模评图，待用户判断。** 只做了一位成年女法师的静态头部。没有进入 04，没有继续全身、表情、正式材质或场景制作。

**[看 15 秒双栏转台](turntable.mp4)**　[新旧白模](compare.jpg)　[Godot 新旧对照](runtime.jpg)　[单幅近照](portrait.jpg)　[两种局部试改](options.jpg)　[亲手旋转](#viewer)　[可编辑源](#source)

![女法师原画、旧稿和本次白模，近景、衣装正面、行走方向和后脑](reference.jpg)

先看下排。与旧稿相比，眼下的凹沟浅了，颧面向口周过渡更平缓，唇角原先向上提的折痕也收了。与原画相比，下脸仍偏收，目光较固定，后脑的编发更齐。发束只延伸到颈肩，可随时撤掉。请把脸型和眉眼发束分开判断。

上排取自[近景](../../c0/approved/faces.png)、[衣装正背](../../c0/approved/dress.png)和[草海行走](../../c0/approved/meadow.png)。衣装与行走图中的人脸很小，只看朝向、轮廓与发量。每列两件三维模型都用相同的灯光、镜头和角度，方向近似原图。行走列仅取头部朝向，没制作动作。

[01 参照](#basis)　[02 底网小试](#trial)　[03 逐项看形体](#clay)　[实机记录](#measure)

<a id="basis"></a>
## 01　定稿、机位与安装基准

以[双人近景](../../c0/approved/faces.png)左侧人物为面孔依据。眉头散开，上睑有厚度，颧面受光宽而平顺。鼻翼有圆转的外壁，唇弓偏柔和，下巴有宽度。[衣装正背面](../../c0/approved/dress.png)补足分缝、后脑发辫和颈肩。保留安静的成年神态，不作表情设计。原画并无相机数据，仰角仅近似。平视、斜侧、严格侧面、俯视和后脑需要独立成立。

| 参照 | 固定条件 |
|---|---|
| [r01 素模](../pure.jpg) · [带发](../full.jpg) | 耳部冠状面与眼线交点为原点。造型用毫米，导出用米，Godot 中 +Y 向上、+Z 朝观众。旧眼球中心距 60.7 mm，眼球中心略低于基准 0.35 mm |
| 正面与转台 | 垂直视场 14.9175°。相机对准中线，平视用 0°、±40°、±90°、180°。模型转动时相机和世界光固定。每一组内锁定机距和取景高度 |
| [定稿近似机位](../angle.jpg) | 复用原场景 6 号机位。模型绕 Y 转 7.63°，仰视 18.07°，滚转 5.54°，目标高度 −21 mm，目标面视高 278 mm。只据此看大关系，不反投影雕刻 |
| 头颈接口 | 沿用 C2 的眼线离地 1615 mm、Head 原点高度 1532 mm、Neck 高度 1436 mm。C2 还使用唇部顶点组、颈根与发束分区，重接时要重查。这里没有接到全身 |

原文件只读。以下 SHA-256 供核查这一轮的出发点。

```text
0500613a02e06d279eb2a6a29ea30ab48084aa36066fd1a6cf5f219144fabf8e  c0/approved/faces.png
8b54f5eac1aad80f416e367da1c2d6cccd717baad117f5d0397e069ad94a4e90  c1/FemaleHead.blend
ee79fd4166fbb1c1124e744d8ee69808ca453a1b02adefeca9718105b0a4011b  c1/FemaleHead.glb
56825aecc9c69fbc4d73d81a6d971dfdb26358ce67ce19af234d4f03d047aa50  c2/FemaleMage.glb
```

<a id="trial"></a>
## 02　两种底网的取舍

![同灯光与局部相机的两组试件](trials.jpg)

**选 A，只雕这一张脸。** 上排 A 来自旧 C1 的可编辑副本，保留颅面、眼球与颈肩接口。下排 B 以 MPFB 的基础网格和成年女性形变为起点，按眼线、鼻翼和唇峰做局部配准。每列使用同一组灯、镜头和取景。初始配准先排除眼球明显穿出，随后各做一次局部形变和一次修整。这里的 81° 近侧面围绕口鼻构图，正侧面另在整头对照中看。

- **眼睑**　B 初次只调整面孔深度没有同步眼球，球面露在皮肤之外。重新配准后穿出消失，拉至目标眼宽时内眼角仍有暗缝。A 包球较完整，上睑折线偏规整，眼下偏厚。
- **鼻翼**　A 有可分开控制的鼻孔内壁和外缘，翼下出现多余小折面。B 试件压窄后鼻底过平，斜侧的鼻翼体积和孔口读不清。
- **唇线**　B 唇垫转折较连贯，压合内环后闭合线改善。A 的两侧转折过强，嘴角像被提起。保留 A 的环线，在 03 重雕唇峰、闭口线与收口。
- **为什么保留 A**　A 需要重塑三处局部，B 还要另调眼球内眦、鼻梁投影与头颈安装面。这个结论只针对这次配准和这张脸。两副底网的解剖初态与分辨率不同，试件没有用来给通用模型排品质名次。

### 数据怎样用

[MPFB 2 固定版本](https://github.com/makehumancommunity/mpfb2/tree/232321450cb8f1090efb30dd70465c6749dc94d6/src/mpfb/data)的 [授权说明 C 节](https://github.com/makehumancommunity/mpfb2/blob/232321450cb8f1090efb30dd70465c6749dc94d6/LICENSE.md)与网格注释标出随包网格、形变数据为 CC0 1.0。只离线读取数据，未安装或分发插件代码。B 从 `3dobjs/base.obj` 的 body 组取得颈肩以上试件。原生形变取双侧上睑、鼻孔宽与鼻翼、上唇及下唇体积，分别限制下睑和唇缝的位移。A 在对齐眼角、鼻翼与唇峰后，从 B 的对应区域按距离加权取七个邻点的形变，分开上睑、鼻翼和上下唇，沿原拓扑过渡。未直接复制索引。采样后在 A 上单独修整。参数试件只在临时目录工作。

**一次导出检查。** 在 B 的临时副本中，只有基准和一个合并的局部试改。Blender 4.5.3 关闭应用修改器、启用形态键和形态法线，导出 GLB。Godot 4.5.1 无窗口导入，通过 ImporterMesh 读取 4,792 个顶点，局部最大位移 1.785 mm 与 Blender 一致。MeshInstance3D 按名称找到该键并依次写入读回 0、0.5、1、0。这次只检查传输与读写，不代表实时画面或人物预设已完成。03 的白模没有可调形态键。

<details>
<summary>离线试件输入 SHA-256，按 MPFB 的文件名列出</summary>

```text
8e761e6624b8f54536409135d1636da63b32486a90d4897f84e121d144f6fb4c  base.obj
e9d6212373ac5f1e2c596fa145e363385f4d169c3c6c88ede3bab93b681af041  caucasian-female-young.target.gz
b7b1589f224ed9f12bbb8ece904144023fde8ffe85355304299d24f5f6d292e5  l-eye-eyefold-down.target.gz
516b10048290ce14704b8ff372f1e2f2367545ccdd2057c7b4f97f166fd2ff55  l-eye-height2-decr.target.gz
6eefdf010318ac86aa59aeefffdf1f7e566f280a04e9843003b0543b4dc99179  mouth-lowerlip-volume-incr.target.gz
e11c109910b3941d5b6c809f6a1c28c12bf08f67f5c126d109002c1aacd43ef6  mouth-upperlip-volume-incr.target.gz
6cd73545abc05e00aef9a21cc49772c030a521a333042bf8d56f98460ce0e476  nose-flaring-decr.target.gz
7c08d53d08ad0d397853d8ecdef5df200c697dc9afee8bf09a73f94a8287664f  nose-nostrils-width-decr.target.gz
a9225e4841241ef7a2d1f4db3b65d9caf09e23287f169f2d657a4bf9a95ff690  r-eye-eyefold-down.target.gz
b53bacabd4b07a5fbe90e28dcb09b4a8f8f727682bdd27dfb124db5211d3cf89  r-eye-height2-decr.target.gz
30046c85a461249824548d5319d74c16392842a1ee00ca9a4485ea3eeb06e2e8  universal-female-young-averagemuscle-averageweight.target.gz
```

</details>

<a id="clay"></a>
## 03　同一张脸，从素模看到带发

**先看转面。** [360° 转台](turntable.mp4)左边只保留脸、眼球和内眼角，右边加入灰阶眉睫、虹膜和发束。顶端是两栏共用的角度。0° 正面，90° 面向画面右侧，180° 后脑，270° 面向左侧。可停在 30° 至 60°，看远侧眼睑、鼻翼、唇角和下巴如何先后退出轮廓。

| 观察位置 | 同机位对照 | 观察结果 |
|---|---|---|
| 正面、40°、90° | [Blender 新旧白模](compare.jpg) · [无眉睫的眼鼻口近看](forms.jpg) | 重立上睑包住眼球的弧度，减轻下睑与颧面之间的台阶。鼻翼内外两层分开转折，闭口线保留唇峰，去掉嘴角外侧多余的凹痕 |
| 正面、右斜侧、左侧俯视 | [素模、加眉眼、再加发束](structure.jpg) | 素眼能看清上睑厚度。加上灰阶虹膜后，眼睛仍有些对称、定向。眉睫和鬓发是独立几何，未画入脸上 |
| 左右斜侧、正面、两侧正侧、背面 | [Godot 素模六向](pure.jpg) · [同角度带发六向](full.jpg) | 比较颅顶、耳位与颈部轮廓。两侧鬓发走向略有差异，后脑两条辫子在耳后汇合。卷发的大块关系较清楚，细碎发束与发尾动态还未制作 |
| 实时参考光与柔光 | [Godot 新旧对照](runtime.jpg) · [同机位换光](godot.jpg) · [定稿、Blender 和 Godot 仰视](angle.jpg) | 新旧 GLB 依次装到同一个新版检视台。换光后眼下与唇角的变化仍在。Godot 仰视时鼻孔内缘和上睑比离线面光源下更硬。细睫在斜角有轻微锯齿 |

![同一相机和灯位下两代白模的正面、斜侧、正侧面](compare.jpg)

### 单独改颧颊，或单独改下颌

两次试改都从第二列重新复制，保留眼鼻、口角和颏尖。第一列是 r01，便于看原来的年龄感。这里两件试改都沿用 A 底网。

![旧稿、新基准、只增加颧颊体积、只收窄下颌侧面](options.jpg)

**我倾向第二列的新基准。** 第三列增加颧颊体积后，斜侧受光面更宽，正面略鼓。第四列只收下颌，正面下半张脸进一步变尖。两项都留在 Blender 作比较，未叠加，也未做成滑杆。

<a id="viewer"></a>
### 在 Godot 里自己看

在 Godot 4.5.1 打开 [FemaleHeadStudyR02.tscn](../../../../../../../game/art_lab/old_sea/c1/r02/FemaleHeadStudyR02.tscn)，按 F6 单独运行。[查看操作画面](studio.jpg)。也可在仓库根目录直接启动。

```sh
.local/godot/Godot.app/Contents/MacOS/Godot --path game res://art_lab/old_sea/c1/r02/FemaleHeadStudyR02.tscn
```

| 操作 | 用途 |
|---|---|
| 左拖、右拖、滚轮或双指缩放 | 旋转与俯仰、平移、检查局部 |
| 1、2、3、4、5、6 | 正面、右转 40°、左转 40°、右转 90°、后脑、近似定稿仰角 |
| 空格、C、L | 开关转台、在素模与完整白模之间切换、切换柔光和参考光 |
| B、E | 分别开关发束、眉睫与虹膜 |
| H、R、Esc | 隐藏或显示提示、恢复初始视图、退出 |

转动时可以切换遮挡和光照。检视台复用[原操作脚本](../../../../../../../game/art_lab/old_sea/c1/female_head_study.gd)，新版灯光与模型只在独立场景生效。W1 和默认入口未换人。

<a id="source"></a>
### 可编辑源和复作

- [Blender 源](../../../../../../../tools/asset_pipeline/old_sea_world/c1/r02/FemaleHeadR02.blend)中，`Face` 包括头脸、耳和颈肩，保留 19,954 个控制点和一级可调细分。集合 02 为眼球和内眼角，03 为眉睫及虹膜，04 为发束，05 为检视灯和相机。要比较试改，先隐藏 `Face`，再从集合 06 单独显示 `Study.Cheek` 或 `Study.Jaw`。渲染时同步切换相机图标。
- [模型入口](../../../../../../../tools/asset_pipeline/old_sea_world/c1/r02/model.py)复用上级目录的 C1 生成器、发束和灯光。[relief.npz](../../../../../../../tools/asset_pipeline/old_sea_world/c1/r02/relief.npz)保存原网格面角索引摘要、两层以微米计的控制点位移和上下睑边缘索引。先校验拓扑，再依次加入整体造型和局部精修。[眼部](../../../../../../../tools/asset_pipeline/old_sea_world/c1/r02/eyes.py)沿新睑缘生成睫毛，在细分面定位眉毛。[鬓发](../../../../../../../tools/asset_pipeline/old_sea_world/c1/r02/temples.py)补足额角、耳前与面颊外侧的线条。复作不依赖 MPFB 插件或临时试件。
- [导出的 GLB](../../../../../../../game/art_lab/old_sea/c1/r02/FemaleHeadR02.glb)只含新基准与附件，共 26 件网格、1,036,492 个三角形。无灯光、相机、贴图、骨骼、形态键或动画。这是近看用的高密度白模，未按整身游戏角色预算做降面。

以下命令用 Blender 4.5.3 重建本版。**执行会覆盖 r02 的 .blend 与 .glb，若在 Blender 里继续雕刻，请先另存。** 本地 .blend 和转台 MP4 遵循仓库忽略规则。

```sh
.local/blender/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/asset_pipeline/old_sea_world/c1/r02/model.py
```

在临时目录用源数据独立重建后，26 件网格的位置、法线和有向三角面一致。眼球的三角面写出顺序会变化，整份 GLB 的字节摘要可能随之变化。复核原 C0、r01 源和导出、C2 整身导出的摘要均与 01 相同。

<a id="measure"></a>
### 实机记录与适用范围

**几何。** 从保存的 Blender 文件读取新基准与两个静态副本，每件细分后 79,810 点、79,808 面。检查各自头颈表面，未发现非流形边、反向邻接边或无共点面之间的自交。试改最大位移分别约 2.51 mm、3.14 mm，共同锁定的 12,400 个控制点位移为零。眉毛根部、眼球、发束与皮肤的嵌合按转面目检。未验证绑定后的形变。

**转台。** Godot 4.5.1 Forward+ Metal 下，固定灯光与平视相机，取景高度 394 mm、中心低于眼线 46 mm。每栏分别从 1920 × 1080 视口等距取中央 960 × 1080。每次转 0.4° 后读取一帧，每栏 900 帧。首尾从 359.6° 接回 0°。与六个方向单独拍摄的静帧核对后，同角度左右拼接，加分隔线、名称与角度。成片为 1080p、60 fps、15 秒，没有插帧。录制耗时与实时交互帧时分开记录。

**帧时。** Apple M6，后台 720 × 405 窗口，内部视口 1920 × 1080，4× MSAA。关闭垂直同步与帧率限制，参考光、操作提示开启。先预热 60 帧，再每帧转 1.5°，取连续 240 个绘制完成事件的间隔，采样期间不读回图像。素模中位 6.35 ms、P95 7.22 ms、最高 9.62 ms。带发与眉眼时中位 10.94 ms、P95 12.26 ms、最高 12.75 ms。两组引擎显存读数峰值均约 362 MiB，含整座检视台和常驻资源。Metal 提示不支持采样器 LOD 偏移。以上只描述本次独立场景，不代表角色在 W1 的增量、正式切片性能或玩家实测。
