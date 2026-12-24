# 人物造型工作台 · 独立整体验收

[技术路线](../../../../../v2/old_sea_workbench.md#body-integration) · [原全身试件](../body/README.md) · [工作台](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/README.md) · [双底原档](../../c2/anatomy/README.md) · [人物制作另册](../../c2/studio-finish/README.md)

## 1 · 动手前的清点

操作者要在同一工作台开一个带上游雕刻层的身体，换接一段异拓扑的颈口，只改肩肘一处，撤掉修改后仍能核对原始雕刻。给另一具会动的试件做带弧边和缝合的衣片，改松量和固定点，重新落布，检查跨步时哪一面穿过下层或杆。换尺寸和动作后要能从纸样重来。

**输入与停点。** 先从原侧栏及 `studio.command` 重开 [hm08](../../../../../../../.local/old_sea_workbench/studies/bench-motion/edit.blend) 和 [比例档](../../../../../../../.local/old_sea_workbench/studies/bench-body/history.html)。另取 Blender Studio Human Base Meshes 1.4.1 中自带雕刻的写实整身，头颈试插只用库内无身份网格。头、发、关节、检视色都属于试件。工具不加载女法师。新试件进 `.local/old_sea_workbench/studies/production/`，人物档案与工作台复查分开。本册到工具 4 停。

**反例。** 给错底网点号、开放颈环、错帧、破损高层或改过单位的工程，拒绝错误操作并验证可继续编辑。给错配缝边、交叉的纸样、过期的内层，确认能指明原因且不抹掉原件。要从另一个进程重开版本，用相同机位核对，不以指令成功代替看图。

| 能力 | 已有依据 | 本轮提取与保留 |
|---|---|---|
| 底网 | `studio/body_shape.py`、`body.py` 能改 hm08 比例、权重、同点序层和手雕。旧 `--sample figure` 为风格化参照 | 原始完整网格与修改器须直接成为可编辑来源。保留原试件、头部入口和旧存档 |
| 细节 | [上一轮恢复手册](../../../../../../../tools/asset_pipeline/old_sea_world/c2/anatomy/README.md)区分控制网、普通细分与真实雕刻。S 源件有三级，M 由后建层起步 | 提取同级求差、位移写回、静止编辑、选区与锁定。禁止把普通细分当成原雕刻，或在骨架变形后重写静止网格 |
| 接颈 | 同源 46 对 46 与异源 46 对 54。接合会改变面和高层点序 | 提取环顺序、对应、桥面、网格属性与高层迁移。具体颈根高度、脸型和保护点归人物 |
| 变形 | `body_motion.py`、`body_inspect.py` 已有试姿、持杆与逐帧读数，历史整身还有额外骨、附件和动作 | 读取原生已绑定工程，区域编辑权重与动作，按已经求值的实际面复看。骨名、手势、呼吸曲线归输入 |
| 服装 | `pattern.py` 处理有序行列、同排缝合、固定点、单姿势落布及后续蒙皮 | 保留旧纸样，接外部曲线、跨片缝合和落布后修形。固定纸样、包覆、求形与观察相位分别记录 |
| 追溯 | 旧 `study.json` 的整身索引不是可回放的 hm08 参数。已有 `revisions.py`、`history.py` 管理源件、父版、照片、复查和评议 | 从真实工程另存，在同一版本树里看同机位。拓扑变化保留原件和映射。工具不替用户签收 |

### 旧入口复现

Blender 4.5.3 LTS，工厂设置，关闭自动脚本。`make --source …/bench-motion/edit.blend` 另存后，重启进程，挂原面板并调用实际 `old_sea.edit` 操作。第 6 帧 `probe` 的肩距从 0 改到 0.48。旧纸样交给另一具肩距 0.3、姿势不同的试件时，`pattern.checked` 拒绝，未新建目标目录。`make --base body --sample figure` 保留 `OS.Body` 作为可改对象，`Studio.figure` 是独立显示网。

另从[固定原包](https://download.blender.org/demo/asset-bundles/human-base-meshes/)打开 `GEO-body_female_realistic`。0–3 级为 10,582、42,342、169,362、677,442 点。控制网 10,590 面，42,340 个角，有三角面。只撤陈列平移即可在世界原点看原比例。只含 Multires，质量 4，原始 UV、Face Sets 和左右眼均可读。模型没有现成的身体蒙皮。按 Blender [Reshape 的对应要求](https://docs.blender.org/UATEST/manual/en/4.5/modeling/modifiers/generate/multiresolution.html)，跨网接合后应建立新点的对应，随后才在**新网自己的同序副本**上写回。

## 2 · 人体工具交接

**[打开实拍与成对原图](index.html)**　[启动器](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/studio.command) → 全身造型 → 5–9。[操作说明](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/README.md#layers) · [来源与许可](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/library/README.md#production)。本册使用两种公共头身，所有衣装都是检验工具的独立试片。原始工作区在[本机 production](../../../../../../../.local/old_sea_workbench/studies/production/)，下文的工程短名相对该处。此目录不属于人物工程。

| 可见目标 | 操作、原件与判读 |
|---|---|
| 雕刻层可辨认 | [双膝、肩背、胸肩](index.html#levels/0)取 `native` 的 `cage / plain / full`，共同相机与参考光。低网轮廓有直段，普通细分把双膝下缘抹圆，原雕刻保留膝帽下缘、髌腱、外侧肌腹和肩胛起伏。女、男两套底网从原包和库内分别求值，逐级原始坐标吻合。两者没有现成的身体蒙皮 |
| 异网接合能继续雕 | [接前接后与白泥三版](index.html#join/0)。[异网输入](inputs/join.json)用 58 对 44，hm08 公共头、双眼接到 Studio 身段。原工作副本在 `inputs/donor`。11,376 个低网点、728,162 个最高层点。保留源面、桥面对应和原 UV 岛，桥面是新岛。身侧 449,769 个高层点找到原面对应，其中 431,042 个在完整位移区。过渡带约 32 mm，原雕刻在接合附近淡出。不能保证接缝处的原位移与旧网逐点相同 |
| 保护与撤回 | 在接完的工程上[保护上段并抬肩](inputs/touch.json)，[对照笔触开关](index.html#levels/3)。实际 18,003 点，最高约 8.61 mm。`blend → brush → unbrush` 在不同进程重开，关闭恢复原最高层。另用 [44 对 44](inputs/same.json)接原带骨 hm08，试最高层和撤回。原有末端网格有自交，接合区另查。侧后最容易显出桥面凸起，第一次与后续处理见[退回记录](../../../../../v2/rejected_assets_tech_specs.md#os-tool-neck) |
| 有骨架的工程 | [外部输入](../../../../../../../.local/old_sea_workbench/studies/production/inputs/mixed.blend)由独立试件抽出，保留实际 Multires、双四元数蒙皮和动作。[骨轴增量](inputs/joint.json)后归零，核对静止矩阵。[角度层](inputs/response.json)在上臂局部 X 的 26°–42° 渐入。第 1、6、16、26、31 帧可见位移峰值约为 0、3.46、16.63、3.46、0 mm。控制网、M1、M2 都能跟随。[同帧肩部与背面](index.html#joint/0)，[逐帧观察](../../../../../../../.local/old_sea_workbench/studies/production/driven/desk.html)。右肩外沿故意放大，不能当角色比例 |

**范围。** `--source` 另开原生工程，`--parent` 沿用同一版本链。`--display plain` 在对应层级以普通细分求值，保留原 Multires。最高层用同序临时面写回，接合后转用新点序。固定区域存在控制网属性上，面间插值跟随级别。逐笔、逐次动作和骨组增量随源件另存。驱动使用原生局部角度，无需外部脚本随帧运行。改后从低网看一次，再到高层和动作里复查，不能从胸肩单张图推出膝后或背面的品质。

<a id="join-replay"></a>
### 从空目录重做两个接颈试件

同一个 hm08 公共头分别接到 Studio 和 hm08 身上。[原配对](index.html#join/0)使用[本机的输入副本](../../../../../../../.local/old_sea_workbench/studies/production/inputs/)，其中包括 `donor/edit.blend`。本文的 [join.json](inputs/join.json) 和 [same.json](inputs/same.json) 是可移植的编辑记录。它们从各自文件所在位置寻找上段原件。换机后在仓库根目录用 zsh 运行下列命令，一同恢复输入和两个工作副本。无需人物档案。

```zsh
bench=tools/asset_pipeline/old_sea_world/workbench/studio.command
forms=docs/art_assets/evidence/old_sea/world/workbench/production/inputs
dir=".local/old_sea_workbench/studies/neck-$(date +%Y%m%d-%H%M%S)-$$"
mkdir -p "$dir"
cp "$forms/join.json" "$forms/same.json" "$dir/"
"$bench" make --base body --pose probe --frame 6 --set step=32 --set hem=490 \
    --show guide rod cape sleeve skirt --out "$dir/donor"
"$bench" make --base studio --variant female --display top \
    --operations "$dir/join.json" --out "$dir/studio"
"$bench" make --base body --pose probe --frame 6 --show guide rod cape sleeve skirt \
    --editable --levels 1 --operations "$dir/same.json" --out "$dir/hm08"
```

在原工作台用 `"$bench" open --source "$dir/studio/edit.blend"` 或 `"$bench" open --source "$dir/hm08/edit.blend"` 查看。复作时核对过两边的 `study.json`。控制网与高层坐标分别与 `native/versions/blend`、`same/versions/moved` 一致。副本各有自己的输入来源与编辑记录，不继承本机版本树。

## 3 · 服装工具交接

1. [外部纸样](inputs/gc-patch.json)直接由库中 `Panel.assembly()` 序列化，从 `--paper` 放入另一个身形的 `Walk_Loop` 第 8 帧。[落布前的位置](index.html#paper/2)保留原片坐标，没有自动猜贴身位置。另用[三组曲边纸样](cloth/paper.svg)，载入三次贝塞尔、二次贝塞尔、圆弧和直边，按物理弧长采样两侧配对。使用原生 Blender 约束三角化、UV 和跨片缝边，原边序与展开尺寸一同保存。
2. [全程复查](../../../../../../../.local/old_sea_workbench/studies/production/sewing/desk.html)可拖动帧和关掉前覆看下层。第 6 帧落布，身体与直杆作碰撞，前覆还以下摆作支撑。下摆与袖在焊合前最大缝隙约 1.35、1.06 mm，最后按明确的点对共边。落布后蒙皮回到该帧最大误差小于 0.001 mm。第 1–31 帧未检出三组新片相交、与杆相交或与身体相交。原身体腋下仍有自交。袖与杆留空，腰部留量明显偏大，试片不当服装版型。隐藏与撤下的差异见[旧件叠穿](../../../../../v2/rejected_assets_tech_specs.md#os-tool-wardrobe)。
3. 另一具 Studio 身上改包覆尺寸和前后片松量。[褶向与配对](cloth/six.svg) · [同一底布、两机位两光](index.html#fold/0)。`layers/fall → curve` 在 M1 计算，切 M3 检查。9 mm 网距，解算 33 步。收褶按纸面切向转到布面，同时沿法向起伏。侧光斜褶转弯最容易判断。原网距的[锯齿与加密后缩卷](../../../../../v2/rejected_assets_tech_specs.md#os-tool-crease)已留档。按 6、2、3、5、1、4 次序将六层归零，得到落布时的网格摘要。回到求形级别，释放并用同一设置重算，复核未焊布面坐标与原值相同。
4. [MakeClothes 袜口](index.html#joint/2)读取 488 点和 OBJ。辅助点号范围 15,328–18,001，越过 13,380 点皮肤。分别给固定版 MPFB 和工作台相同的完整 hm08 坐标，原位、19 项比例正负交错两组的最大位置差均小于 0.00008 mm。后续自由雕刻改变辅助点时采用近面插值，超出此处的原件比对范围。袜口留隙 3 mm 后不再检出与脚相交，鞋底低于原地面，见[露底反例](../../../../../v2/rejected_assets_tech_specs.md#os-tool-socks)。

**适用范围。** GarmentCode 单闭合外环、相对曲线、整边配对、无孔裁片。复杂省道、内部切口需先分片。固定点和初始包覆需有人决定。`studio.wrap` 以造型坐标毫米描述截面和中心线。纸样文件里的 `units_in_meter` 管上游长度。已有网格未做普遍自动制版。单姿势 [Blender Cloth 纸样与缝合](https://docs.blender.org/manual/en/latest/physics/cloth/settings/shape.html) 后保留静止副本与蒙皮，未做逐帧布料模拟、厚边、纹理、运行时碰撞或引擎集成。针脚加密时应复查顶点质量和自碰撞半径。交面只记录采样帧的三角形相交，不证明所有间隙或两帧之间的安全。

## 4 · 实际入口复查

在工厂设置、关闭自动脚本下，从「全身造型」按 `9` 和直接点击分别新建。检查「分层、变形、接合、制衣、对照」的实际绘制。在工作副本经面板操作保护、手雕、开关层、改针、改边、解缝、配缝、落布、导出和另存。另开进程读父版、追加新版、重建版本页。浏览器验证 7 组 36 个分页、两套纸样以及[试穿三维页](../../../../../../../.local/old_sea_workbench/studies/production/sewing/desk.html)的转动、换帧、并排、接触和 Blender 原片。页面中的低精度预览仅帮助定位，接触用求值坐标。

- 故意传错网格摘要、锁区点号、开放颈环、米制比例、缺失高层、接合对应、越界帧，操作拒绝。错帧对比见[原片反例及恢复](../../../../../v2/rejected_assets_tech_specs.md#os-tool-phase)。没有显式同步时拒绝错帧。`--frame 16` 用同一帧拍两侧。
- 重缝同一条边、错边号、交叉片、反接边、过小弧半径、非法单位、片组重名、错帧解缝、改动受依赖下层或安装纸样后改身体，均在写回前拦下。已经落布时应先另存，移走覆片、撤去相应绑定后再改身体。换新输入必须重新计算。
- 旧 MPFB 与 GNM 头部重新建档、复查，旧 C1 耳部配方及原 hm08 动作重新导出 GLB。另试三片旧纸样落布、单独释放、换步态。此次未改变游戏侧导入物或运行时。工具证据只说明可编辑和可复作，不代签人物。
