# 人物造型数据 · 固定来源与复作

[回到工作台](../README.md) · [来源编译](../sources.py) · [原生底网编译](../native_sources.py) · [位移清单](sources.json) · [底网清单](native.json) · [CC0 1.0 文本](CC0-1.0.txt) · [GNM 随附许可](GNM-LICENSE.txt)

日常使用所需数据已随工具提供。[全身库、来源和复作](#body)使用 `body.npz` 和 `body.json`。`head.npz` 存 MPFB 的头部和目标，`gnm.npz` 存 GNM 的静态子集。`native.json` 含来源、坐标转换、眼球定位和指纹。两者可以在没有旧 C1、没有插件、没有外部下载目录的环境里分别启动。这里不存人物档案。

## 头部引入了什么

| 项目与固定版本 | 使用范围 | 项目中的处理 |
|---|---|---|
| [MakeHuman / MPFB 2](https://github.com/makehumancommunity/mpfb2/tree/232321450cb8f1090efb30dd70465c6749dc94d6/src/mpfb/data) | [许可说明 B、C 节](https://github.com/makehumancommunity/mpfb2/blob/232321450cb8f1090efb30dd70465c6749dc94d6/LICENSE.md#c-the-license-for-the-bundled-assets) 将 GPLv3 程序与 CC0 1.0 随包资产分开。[底网注释](https://github.com/makehumancommunity/mpfb2/blob/232321450cb8f1090efb30dd70465c6749dc94d6/src/mpfb/data/3dobjs/base.obj#L1-L16) 记录 Data Collection AB、Joel Palmius、Jonas Hauquier | 仅保留源头部皮肤、原点号、四边形和目标位移的压缩数组。不分发插件或整套外部人体 |
| [Humans 的控制表](https://github.com/danielgruginski/Humans/blob/62b2485b6a968e4a21708d18a79c7c43fd59e80f/src/hum_faces.py) | [CC0 1.0](https://github.com/danielgruginski/Humans/blob/62b2485b6a968e4a21708d18a79c7c43fd59e80f/LICENSE) | 解析 `SLIDERS` 字面量，解析左右配对，保留本库能完整解析的 46 组。另从未覆盖名称整理 65 组。沿用正负端分别定义的思路，组合权重与附件跟随按本项目网格重写。没装 Unity 或 Humans 插件 |
| [Mesh Expression Retargeter](https://github.com/Vidyut/mesh-expression-retargeter/blob/c53e0a14dbc5deef680c0c38378fdf23250cfe1c/__init__.py#L1465-L1488) | [GPLv3](https://github.com/Vidyut/mesh-expression-retargeter/blob/c53e0a14dbc5deef680c0c38378fdf23250cfe1c/LICENSE) | 仅兼容 v1 对应文件，手工编排 [71 对源与目标顶点](../profiles/c1-map.json)。独立实现对应、分区和位移插值。开发期单独调用上游文件读取逻辑，使用网格计数与对应集合的替身核对 71 对标点。没有引入插件代码，也没宣称验证过插件完整工作流 |
| [Google GNM Head 4.0 固定模型](https://huggingface.co/google/gnm-v4/tree/e79c193317f634d9d608118cd15035fe7ed69a03/v4_0) · [数据结构与参考实现](https://github.com/google/GNM/tree/90ba15b0d4ab97c32414a363463f66e8e9215b18/gnm/shape) | Copyright 2026 Google LLC，沿用[上游 Apache-2.0 及第三方声明](https://github.com/google/GNM/blob/90ba15b0d4ab97c32414a363463f66e8e9215b18/LICENSE)。[许可原文](GNM-LICENSE.txt)同时保留舌部数据的 MIT 声明 | 直接从 `v4_0/gnm_head.npz` 提取静态几何、部件、眼球位置和两个身份方向。保留原点序与所有四边形，转换单位和轴向。工作台自行提供灯光、区域、附件和变形。不分发整套权重、绑定、表情或上游代码 |

[来源表](sources.json) 中 `files` 覆盖实际用于编译的 275 个输入文件 SHA-256，包括两个许可文件。`arrays` 对每个输出数组单独取散列。运行时不执行第三方脚本，读取 `head.npz` 禁止 pickle，核对各数组与清单。对应格式参考文件仅参与开发期核对，未打进数据包。

```text
4144ba6dcd4f921aa04b9078862550db9d0e223feb91f1b1f7729367a3443036  mesh-expression-retargeter/__init__.py
3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986  mesh-expression-retargeter/LICENSE
```

## 两张可独立编辑的底网

两者在造型空间都以毫米计。X 正向是看正面时画面右侧，角色自己的左侧。Y 向前，Z 向上。静态 GLB 导出为米。控制网、浏览器细分预览和最终评估面应分别看待。[眉线与睫缘](../studio/native.py)是随动定位条，可以隐藏。

### MPFB

从 `hm08` 的 `body` 组取头部，叠加 `caucasian-female-young` 作为源坐标基准。只留四角都高于原始 525 mm 的皮肤面，保留 4,364 个顶点、4,340 个四边形及各点在 19,158 点源网格中的编号。坐标 XYZ 换为 XZY，从分米转毫米，再减去 `(0,50,678)`。分界是开放的颈根，保留原唇缝。旧 C1 的零位仍取自原件。

沿用 [Humans 的眼球定位思路](https://github.com/danielgruginski/Humans/blob/62b2485b6a968e4a21708d18a79c7c43fd59e80f/src/hum_head.py#L197-L251)，在相同宏形下读取每侧 72 个眼位辅助点。取均值为中心，以平均半径的 0.96 倍放置球体，加正视虹膜环。球体和虹膜用于观察睑缘，未移植成品眼球或视线绑定。

| 原始目标目录 | eyes | eyebrows | cheek | chin | nose | mouth | ears | head | forehead |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 有效目标 | 68 | 6 | 16 | 15 | 42 | 44 | 44 | 27 | 8 |

270 个原始位移全部可按 `raw:名称` 访问，或从 111 个整理后的控制名访问。95 组各有正、负端，16 组仅单端。原始目标只说明几何方向，未经约束的全幅输入可能破坏局部形体。

[原生 MPFB](../profiles/mpfb.json) 用 `Direct` 核对点序和零位后按原点号读取，不经过跨网格投影。

### GNM

静止模板在姿态和表情为零时取样，共 17,821 点、17,662 个四边形。其中皮肤 12,466 点、12,410 面。两眼保留内外层、虹膜与瞳孔分组，牙龈、上下齿及舌保留为独立部件。XYZ 换为 XZY，米转毫米，平移使中性双眼关节中点位于 `(0,66,0)`。两条身份方向 `head_000`、`head_001` 使用同一坐标变换，只转换方向与单位，不单独居中。`gnm.npz` 不含 UV、动画和其他身份方向。单独运行时仍需随包的 MPFB 目标数据。

[异构对应](../profiles/gnm-map.json)采用上表同一 v1 格式的 61 对标点。[Rails](../studio/transfer.py) 核对左右眼、上下睑与上下唇的边顺序、方向及标点。沿各自曲线按弧长对应，在目标网格局部衰减。只开放 `EyeOpen`、`LipUpper`、`LipLower`，其余通用控制直接工作在 [GNM 网格](../profiles/gnm.json) 上。错误对应、原始 MPFB 位移和不同底网的手雕层都会被拒绝。

新建原生工程在 `.blend` 的场景属性 `os_asset_notice` 中携带来源和许可。静态 GLB 的 `asset.copyright`、离线三维页的来源栏也保留声明。分发派生数据时保留相应许可、来源、修改说明和第三方声明。原图的权属与分发范围单独核对。

### 历史 C1

[迁移实现](../studio/transfer.py) 用带仿射项的三维径向基插值把源点配到目标附近，随后在拟合后的三角面上计算最近点和重心权重。原始形变沿已经统一的毫米轴向插值，过远的对应衰减。上下睑、上下唇和鼻翼各自限制源面候选，减少最近点穿到另一层。最后沿目标拓扑平滑。没有把源点号当作目标点号。

[控制配置](../profiles/c1.json) 组合来源、轴向、毫米峰值、局部位移、保护和眼球弧面。上睑、眼下、颧颊、下颌、鼻翼、唇缘分别从 `EyeOpen`、`eye-bag-incr`、`CheekFull`、`JawWide`、`NoseFlare` 和 `LipUpper / LipLower` 开始。调整方向以面板两端说明为准。[内置修正](../studio/model.py) 只缓和两项在共同区域的过量叠加。对确有需要的区域，允许手雕独立纠正层。眉毛采用分束根随动，睫毛取睑缘线段对应，头发只跟随头皮附近并随高度和距离衰减。更多限制见[工作台验证](../../../../../docs/art_assets/evidence/old_sea/world/workbench/README.md)。

## 从上游干净输入重建头库

使用 Python 3.11 与 NumPy。在工作台目录运行。可从 [MPFB 固定归档](https://codeload.github.com/makehumancommunity/mpfb2/tar.gz/232321450cb8f1090efb30dd70465c6749dc94d6) 和 [Humans 固定归档](https://codeload.github.com/danielgruginski/Humans/tar.gz/62b2485b6a968e4a21708d18a79c7c43fd59e80f) 取得文件。第一个路径须含 `LICENSE.md`、`src/mpfb/data/3dobjs/base.obj` 和 `src/mpfb/data/targets/`。第二个须含 `LICENSE` 与 `src/hum_faces.py`。无需安装或执行上游插件。

```sh
python3 native_sources.py --mpfb /path/to/mpfb2 --gnm /path/to/gnm_head.npz --out /path/to/new-output
python3 sources.py /path/to/mpfb2 /path/to/Humans /path/to/new-output
cmp library/native.json /path/to/new-output/native.json
cmp library/sources.json /path/to/new-output/sources.json
```

第三项输入是上表固定版本的 `v4_0/gnm_head.npz`，原件 53,838,789 字节，SHA-256 为 `89bfb586614cf9baf7afbbe552877d6e96ea9d1877117fb8d01ebca0b0a2fc44`。先运行 `native_sources.py`，它要求输出目录不存在。`sources.py` 使用已创建的目录。两套编译器都先核对输入，运行时加载压缩数据禁用 pickle，并对照清单复核数组。独立重建已逐项对照清单及解压后的 12 个 GNM 数组、6 个 MPFB 数组。

<a id="body"></a>
## 全身库

下表只说明原 `body.npz`。随后新增的[写实整身、纸样库与试衣件](#production)各有来源记录，和这里的只读参照分开。

[编译入口](../body_sources.py) · [文件、数组和骨架清单](body.json) · [压缩数据](body.npz) · [实测与授权边界](../../../../../docs/art_assets/evidence/old_sea/world/workbench/body/README.md) · [CC0 1.0](CC0-1.0.txt)

| 固定来源 | 实际进入全身库的内容 | 保持独立的部分 |
|---|---|---|
| [MPFB 2 数据](https://github.com/makehumancommunity/mpfb2/tree/232321450cb8f1090efb30dd70465c6749dc94d6/src/mpfb/data)及[随包资产许可 C 节](https://github.com/makehumancommunity/mpfb2/blob/232321450cb8f1090efb30dd70465c6749dc94d6/LICENSE.md#c-the-license-for-the-bundled-assets) | `hm08` 的 19,158 个源点含定位辅助点，`body` 的 13,380 个点、13,378 个四边形、逐面角 UV，手足与体量等 44 个目标文件合成 19 个双向通道。随包 `rig.mixamo.json` 与 `weights.mixamo.json` 提供 52 个变形骨段、原始骨轴与权重。贴身辅助网仅保留点面关系 | 使用 Data Collection AB、Joel Palmius、Jonas Hauquier 的 CC0 资产。插件代码不进库。此处用原胚，不叠加上节头部宏形。`head.npz` 只提供原点号与裁切面对照，没有读取任何人物版本 |
| [Blender Studio Human Base Meshes 1.4.1](https://download.blender.org/demo/asset-bundles/human-base-meshes/) | 从 `human_base_meshes_bundle.blend` 按资产元数据核对 CC0。读取风格化男性整身的 12,502 点控制网、写实手 831 点和写实足 1,497 点，只取基础点面与原比例 | 在身体、手、足差异很大的输入上复查量尺与位置。未选择女性身体，不导入多级细分、绑定或脚本，不向异拓扑写点。只读参照不随 GLB 导出 |
| [Quaternius UAL1 Standard](https://quaternius.com/packs/universalanimationlibrary.html) 的[固定 glTF 镜像及许可](https://github.com/J-Ponzo/gltf-universal-animation-library/tree/e24c23cf2a1323488a3faa226ea7ea21f644b73e) | 从 `AnimationLibrary_Godot_Standard.gltf` 及同名 `.bin` 提取 46 段动作的局部旋转、根与髋平移、静止变换、父子关系、原时间和插值。2,530 条轨道。许可文件和两个数据文件与固定镜像逐字节核过 | 不取库中的人物或材质。用试件骨长和关节轴在工作台重定向，不更动游戏动作管线，不视作正式角色动作 |

**重建。** 在工作台目录使用 Blender 4.5.3。取上表固定 MPFB 源目录、[1.4.1 包](https://mirror.blender.org/demo/asset-bundles/human-base-meshes/human-base-meshes-bundle-v1.4.1.zip)解出的 `.blend` 和 UAL1 根目录。设 `BLENDER` 为可执行文件，`MPFB`、`STUDIO_FILE`、`UAL1` 指向这三项。库中原有的 `head.npz`、`sources.json` 需与本次来源一致。

```sh
out="$(mktemp -d)"
"$BLENDER" -b --factory-startup --disable-autoexec --python-exit-code 1 \
  --python body_sources.py -- "$MPFB" "$STUDIO_FILE" "$UAL1" "$out"
cmp library/body.json "$out/body.json"
cmp library/body.npz "$out/body.npz"
```

清单锁住 51 个 MPFB 与 UAL 输入文件、Studio 包与源工程的散列、前版头库的来源清单和 59 个数组的原始字节。发现不同会在落盘前中止。输出文件只新建。已在同版本 Blender 从原始输入重新生成并逐字节比较。其他压缩实现可能产生不同归档，使用前另验逐数组摘要。

**单位和转换。** 造型表的 `X` 正方向为试件自身左侧，`Y` 朝前，`Z` 向上。底网从分米转为毫米，Blender 工程使用米，前方为 `−Y`。静止期只平移一次到足底，动作中留出真实离地量。原权重留在压缩包，建模时逐点归一。9 个点各有 5 项影响，导出保留额外权重。头部裁切的 4,364 个原点中有 46 个位于颈口。允许的回写只传局部位移，并在接合圈衰减至零。跨基准绝对坐标、换点序和 GNM 输入都不能直写。

<a id="production"></a>
## 分层整身与制衣的固定输入

**写实整身。** [Blender Studio Human Base Meshes 1.4.1](https://download.blender.org/demo/asset-bundles/human-base-meshes/) 的 `human_base_meshes_bundle.blend`，SHA-256 `3c121505651140ceb4d69fd1d8923f7788ffadd81672f5be14845a5f2c75c137`。从资产元数据核对 CC0，导出 Body Female / Male – Realistic 两个集合及双眼和原生 Multires，打包为 [realistic.zip](realistic.zip)，含 CC0 许可。打开前核对内部工程摘要。两套都为 10,582 → 42,342 → 169,362 → 677,442 点。[清单](realistic.json)保留四级坐标散列。重新生成时比较每级坐标，Blender 文件头和内部数据块排序可变。造型时只撤陈列平移，给操作副本附加检视色，未把插件、人物档案或临时绑定装入库。

**纸样。** [GarmentCode d449629](https://github.com/maria-korosteleva/GarmentCode/tree/d449629979028123a5c4dc9e732a2ec19b7fce31) 的 [MIT 声明](https://github.com/maria-korosteleva/GarmentCode/blob/d449629979028123a5c4dc9e732a2ec19b7fce31/LICENSE)保留在 [garmentcode.zip](garmentcode.zip) 根目录。[清单](garmentcode.json)记录源文件、上游整包和子集摘要。仅取 `pygarment/{pattern,garmentcode}` 下的 Python 源、初始化文件和 `data_config.py`。`wrappers.py` 里 CairoSVG 和 matplotlib 的导入移至相关绘图分支，本工作台不调用这些分支。未引入外部数据集、预制角色衣装或求解器。`paper.py` 直接调用上游的单位规范化、边、弧及面片自交检查，使用 [svgpathtools](https://github.com/mathandy/svgpathtools) 曲线长度与反求长度。布面由现有 Blender Cloth 落布。

**贴身件。** 从 [MPFB 2 同一固定版的 testdata](https://github.com/makehumancommunity/mpfb2/tree/232321450cb8f1090efb30dd70465c6749dc94d6/test/testdata) 取 [better_socks_low.mhclo](makeclothes/better_socks_low.mhclo)、[OBJ](makeclothes/better_socks_low.obj)、[随附说明](makeclothes/better_socks_low.mhmat)。三个文件各自注明 CC0。依[上游格式](https://github.com/makehumancommunity/mpfb2/blob/232321450cb8f1090efb30dd70465c6749dc94d6/docs/fileformats/mhclo.md)独立实现 hm08 辅助点、偏移和缩放，保留 OBJ UV，检视用工作台材质。不执行插件代码和衣装脚本，不按 `delete_verts` 删身体。官方插件只在隔离进程中比对坐标。

```text
cac6adea6ae664c03c761b1f58971df6bcac1b6bdec2f55cd871ba3ee0ba95e0  better_socks_low.mhclo
cac8faa04f0cd45454aa883d2c5921c385079a34ff8e4ba82da35f0fd70fc2fc  better_socks_low.mhmat
6826617511117c42f751dc7507f7f4c2ef6717821fb67ce3a4161ccd68525017  better_socks_low.obj
```

### 换机与复作

在 `workbench/` 执行。优先用现有 `uv` 建 Python 3.11 独立环境，依赖在[固定清单](paper-requirements.txt)。也可手工用 Python 3.11 在 `.local/old_sea_workbench/paper` 建 venv 并按同一清单安装。换环境需安装依赖，已存纸样、落布工程和试读页可直接打开。

```zsh
./studio.command paper-setup
../../../../.local/old_sea_workbench/paper/bin/python -I paper.py
```

只有重建来源库才需要原始包。`BUNDLE` 是上面注明的源工程，`UPSTREAM` 是 [GarmentCode 固定提交 zip](https://codeload.github.com/maria-korosteleva/GarmentCode/zip/d449629979028123a5c4dc9e732a2ec19b7fce31)。输出用空目录。此次用 Blender 4.5.3 LTS 重读了上游两具身体每一级，并从固定压缩包再次导出纸样库，核对摘要。

```zsh
"$BLENDER" -b --factory-startup --disable-autoexec --python-exit-code 1 --python body_sources.py -- --sculpt "$BUNDLE" "$OUT"
python3 paper.py --pack "$UPSTREAM" --out "$OUT"
```

<a id="motion"></a>
## 动作输入和再利用范围 · 2026-12-22

[操作](../README.md#motion) · [读取与校准](../studio/motion_sources.py) · [逐件清单](../../../../../docs/art_assets/evidence/old_sea/world/workbench/motion/results/takes.json)

| 来源 | 本工作台实际使用 | 保留与改编 |
|---|---|---|
| [Open Motion Project by ACCAD / The Ohio State University](https://accad.osu.edu/research/motion-lab/mocap-system-and-data) · [CC BY 3.0 Unported](https://creativecommons.org/licenses/by/3.0/) | 从该页 Female 1 下载[原包](https://accad.osu.edu/sites/accad.osu.edu/files/Female1_bvh.zip)，原样保存为 [ACCAD-Female1.zip](ACCAD-Female1.zip)，81 份 BVH。SHA-256 为 `84543297a24fe9900449675837b5b7758c5208d0f56b699d10a3eb362a46530a` | 原包不改。导入副本按厘米转米、转轴、按接收者腿长和静止骨向校准，分离髋和场地根。可选择源帧范围、变速、手修和重定支撑。导出列具体帧与改动，派生内容继续附署名与许可链接 |
| [Quaternius UAL Standard](https://quaternius.com/packs/universalanimationlibrary.html) · CC0 | 沿用上文[全身库](#body)的 46 条和固定来源。读已有 `body.npz` 与 `body_motion.Motion` | 按目标骨长解算，展开为可编辑的 Blender 骨变换。保留固定修订和校验码。原地片不会凭空出现行程 |
| [Blender](https://www.blender.org/about/license/) 4.5.3 LTS | 在 Blender 内调用随附的 BVH 解析器、动作曲线、数学库、BVH 树与 glTF 导出器。保留原有工作台[纸样库和蒙皮](#production) | 未把应用或扩展源码复制进项目。解析器接口随 Blender 版本可能改变。GLB 增补同架动作、相对修形权重和交接表 |
| [Godot 4.5 GLTFDocument](https://docs.godotengine.org/en/4.5/classes/class_gltfdocument.html) · [许可](https://godotengine.org/license/) | 独立检视器用引擎原生解码、骨架、形态键、AnimationPlayer 和 SubViewport | 不生成另一个游戏入口，不借用别的项目的主角、动画蓝图或游戏代码。这里不分发引擎 |
| [Footskate Cleanup for Motion Capture Editing](https://research.cs.wisc.edu/graphics/Gallery/kovar.vol/Cleanup/) | 参考支撑区间和修正应向相邻帧衰减的思路 | 区间选点、两段骨解算、实面二次调平和步距调整在工作台内实现，未复制论文代码 |

外部 BVH 的作者和许可必须显式填写。外部 Action 的许可跟随其原工程，发布时仍需核对。工程里的名字、工作台层、骨架、衣物与来源动作各依其来源，不能把来源栏中某一件的许可延伸到整包。

<a id="meshopt"></a>
## 游戏衣层的减面

[meshoptimizer v0.23](https://github.com/zeux/meshoptimizer/tree/v0.23) 的 allocator.cpp、simplifier.cpp、meshoptimizer.h 和原始 LICENSE.md 收在 [meshoptimizer-0.23.zip](meshoptimizer-0.23.zip) 内。MIT，保留原署名及许可。精简源包 SHA-256 为 `0912221ca7eb58659e54999a330c934eaff2347e98af1ad1e962738a63e928f1`。首次减面从锁定源包取三份源码，用本机 C++ 编译，只缓存到本机工作目录。仅在 [wardrobe](../studio/wardrobe.py) 发布副本上调用，原制衣工具和普通动作交接无此依赖。
