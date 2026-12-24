# 旧海之下 · 女法师 01b 人物源件

[双路评图](../../../../../docs/art_assets/evidence/old_sea/world/c2/anatomy/review.html) · [三维转看](../../../../../docs/art_assets/evidence/old_sea/world/c2/anatomy/orbit.html) · [交接与限制](../../../../../docs/art_assets/evidence/old_sea/world/c2/anatomy/README.md) · [生产记录](../../../../../docs/art_assets/evidence/old_sea/world/c2/anatomy/process.md) · [版本与校验值](../../../../../docs/art_assets/evidence/old_sea/world/c2/anatomy/records/index.json)

## 直接检查

用 Blender 4.5.3 LTS 分别打开 [MPFB](MPFB-01b.blend) 或 [Blender Studio](Studio-01b.blend)。各自是一份完整的 B12 人物工程。在本机可直接旋转、改视角和检查分层，无需运行生成脚本或安装源插件。另存试改副本，保留此次送评文件。

两份文件分别复制到仓库外，以 Blender 默认配置并禁用自动脚本重开。核过控制网和一至三级、05 呼吸闭环与其他五个试姿。两份均无链接库，Multires 位移随工程保存。查外部路径时能看到 35 条指向 `FemaleHeadR06.blend` 的追加来源记录，逐项对应 Blender 的 `library_weak_reference`。22 件发束和 8 件脸部附件的网格都在本文件内。

- 默认显示第 781 帧，实体模式，正交，顶点色。拖中键旋转，按住 Shift 拖中键平移，滚轮缩放。空格播放 781–960，30 fps。场景采用按实际时间跳帧播放，机器来不及显示时，[逐帧页](../../../../../docs/art_assets/evidence/old_sea/world/c2/anatomy/review.html#motion/breathe)有离线成片。时间轴里按 Alt＋P 清除预览范围，定位下面各段。跨段留空处是停帧和切换。
- 关闭大纲里的 `33b · Hair` 查肩颈。`33b · Head features` 包含原眼球、眉睫。临时杆在时间轴上按片段显隐。整身对象叫 `M · 01b / 33b` 或 `S · 01b / 33b`，身体和头部是一张连通控制网。切骨架的 Rest Position 得到低 A。显示临时骨架并开启叠加可查关节。
- 保留 `Multires → Armature` 顺序。常态视口二级，雕刻与渲染三级。改视口级别可以看原始控制网及层次。禁用 Multires 得到控制网。要比较同级普通细分，用[已拍的同光对照](../../../../../docs/art_assets/evidence/old_sea/world/c2/anatomy/review.html#layers/S/B12/kneecap)或在副本上以质量 4 的普通 Catmull–Clark 替换该修改器，位置仍在骨架之前。
- 色块使用表面属性 `OS cut` 与 `OS · 01b`，蓝灰区域全不透明。没有另套会遮挡形体的网格或用法线贴图模拟结构。白泥照换了检视色、灯和背景，对应帧的三维形状相同。

| 工程帧 | 用途 |
|---|---|
| 1–182，193 | 早期左右移重、屈臂复查，193 独立试握 |
| 201–319，1001–1119 | 单侧前探和复位。右踝前移 178、119 mm，后一段视线反向 |
| 331–451，461–568 | 前臂旋转，松开与握回固定杆 |
| 581–761 | 自然站立到两侧换重、回正 |
| 781–960，961 | 05 两次呼吸。961 与 781 同姿，只用于闭环检查 |
| 981，1141–1301 | 握位上移 45 mm 的独立姿势，另段为抬臂和放下 |

## 工作台与上游

[全身工作台](../../workbench/README.md#全身工作台)保持原样。两路用它的同一套坐标、表面和局部改形工具、建骨与蒙皮入口、截面量测和拍摄记录。人物专属的配准、局部形态、接颈映射、变形骨、动作和多级编辑留在人物目录。区分下列来源和复作方式。

| 线路 | 原件与编辑依据 | 保留的部分和例外 |
|---|---|---|
| M | [工作台来源](../../workbench/library/README.md#body)的 hm08 与 MPFB 2.0.18 固定源码 `2323214`。[实际输入](mpfb-input.json) · [插件原生形态键](../../../../../.local/old_sea_characters/c2-anatomy/mpfb-original/A00b.blend) · [工作台历史](../../../../../.local/old_sea_characters/c2-anatomy/hm08/history.html) | 依次取基础、成年女性宏形、肌肉和体型、分区目标。用 `studio.command` 生成、出图并记录 hm08 的 F0、A00a、A00b。保留插件完整源件。M 的三级来自后建的 Multires。 |
| S | [原包与对照](../../../../../docs/art_assets/evidence/old_sea/world/c2/originals/README.md)的 Human Base Meshes 1.4.1 写实女性 `GEO-body_female_realistic`。[原层副本](../../../../../.local/old_sea_characters/c2-anatomy/S/versions/A00/edit.blend) · [原生分级](../../../../../docs/art_assets/evidence/old_sea/world/c2/anatomy/review.html#layers/S/A00/aknee) | 打开带原始多分辨率的身体，撤掉陈列平移，保留 10,582 点控制网及 677,442 点三级。配准时手部位移随手掌缩放。A03b 按同级普通细分对应的身体区域迁移高层细节，肩颈口单独处理。 |
| 33b | [原头部工程](../../c1/r06/FemaleHeadR06.blend) · [头部确认记录](../../../../../docs/art_assets/evidence/old_sea/world/c1/r06/README.md) | 沿用 33b 形态键求值后的静态头形，4,177 个保护点只整体移动。其余 187 点属于下颈衔接区。30 件附件的原始顶点保留，过肩发梢有单独的试改与避让。未继承一套可用的脸部表情动画。 |

两条全身工程调用 [Surface](../../workbench/studio/surface.py)、[offset_layer 与 sculpt_delta](../../workbench/studio/model.py)、[armature 与 bind](../../workbench/studio/body_motion.py)、[截面与位置量测](../../workbench/studio/body_inspect.py)、[views](../../workbench/studio/views.py) 及 [history](../../workbench/studio/history.py)。先对局部体块、薄弱方向和遮罩作判断，几何改形使用分区权重、截面和坐标约束，保存控制网编辑与 Blender `multires_reshape` 写入的三级逐点差。保存的是可撤、可回算的修改结果和输入，没有逐笔鼠标笔触。临时骨架共 62 骨，60 骨参与变形，覆盖前臂、上臂扭转、肩胛和掌弓，使用保留体积的双四元数变形。

## 逐版本恢复

制作机的 [M](../../../../../.local/old_sea_characters/c2-anatomy/M/history.html) 和 [S](../../../../../.local/old_sea_characters/c2-anatomy/S/history.html) 各自有 `versions/<版号>/`。`edit.blend` 是这一版的真源件。`revision.json` 保留实际父版、形状和拓扑签名、操作与评议。`study.json` 是人物档案索引，含来源、工作台层和各输入位置。原生 `studio.command make` 只适用于上面的 hm08 项目。整身两路有自定义拓扑、原始上游层和装配，不能把整身索引交给通用命令直接重建。`camera-record.json` 和 `views/` 保存工作台三向的相机、照片签名与原 PNG。`inspections/` 的量测按版本区分。`levels/` 留 B10f、B12 实面。

[MPFB 编辑包](MPFB-edits.zip) · [Studio 编辑包](Studio-edits.zip)。读取 `INDEX.json` 后，以 `revisions[版号]` 为准。内容相同的条目只存一次，按索引引用，不能按文件名猜上一版。`parent` 是派生关系，`source` 是原始工程的 SHA-256，`operation` 指向当时的记录，`layers` 指向这一版的文件，`owners` 追到上一次保存关节、权重、装配或动作的版本。`hashes` 按实际包内条目名提供 SHA-256。分支、对照和退修稿也在包内，完整 Blender 界面与中间场景留在制作机。保留原始输入包在 [originals](../../../../../.local/old_sea_characters/c2-anatomy/originals/)。

1. 坐标为毫米，X 向人物左，Y 向前，Z 向上。Blender 米制为 `(x,-y,z)/1000`。`cage.npz` 的 `p`、`f` 分别是该版完整控制点和三、四边面。四列中末两项相同时取前三项。按原顺序建面，禁止焊接或重排。逐层重建时先走 `parent` 链。B00 是原件快照，B01 实际接自 A04d。
2. 接颈的输入均为 A02c。M 用同源 46 对 46 点，S 用 46 对 54 环，桥接处有八个三角面，保留身体 UV 与分组。桥接 UV 待后续处理。A03a 留存共同的试接控制网，A03b 从 A02c 重新接并调整后颈。重建高层时，可用同拓扑的 A03a 接环坐标作颈根调整前的中间值。S 先恢复 A03b 的 `graft.npz` 中的 UV、Face Sets，在质量 4 的三级 Multires 上，用 `native >= 0` 选择有对应点的区域，加上 `upstream["A02c-M3"]` 内 `delta_mm[native] × amt`。这是原三级与同级普通细分的空间差。原身体在颈根附近按 1361–1412 mm 衰减，切换到 A03b 的控制点后再核实面。不能直接复制旧 Multires 点号。
3. 后续低网层按工作台位移接口加入。A04d 的 `bearing.json` 后面还有 `contacts.json`。其余按各版同名 JSON。三级增量按该版同名 NPZ 的 `idx`、`mm` 加到当时三级实面。用当前依赖图的同拓扑网格作临时源，向 Multires 写形，再读下一级的实面。控制网、三级和动作分开恢复，在无姿态与同帧下核对。
4. 动作 `pose.complete` 含骨序、帧号和绝对变形矩阵。`pose.base` 指定继承的姿势记录，`pose.patch` 以 `changes` 替换对应帧矩阵，再按 `frames` 选出和排列实际帧。没有新增姿势文件的版本查 `owners` 以及 `operation`。每个补丁都已还原并与本机动作数组核过。另有静态权重、指位、握点和局部遮罩。上游原生功能及后续人工判断仍需相应输入。

## 末版独立数据

[MPFB-01b.npz](MPFB-01b.npz) 或 [Studio-01b.npz](Studio-01b.npz) 与 [33b-parts.npz](33b-parts.npz) 一起读。NumPy 关闭 pickle，先加载公共项再合入各自档案，`meta` 是 JSON 文本，附实际片段列表与组件。

- `cage_mm`、`patches`、`M1_mm` 到 `M3_mm` 是身体静态面。低网恢复 UV 和 S 的 `face_sets`，建立三级后，按上节方法将 `M3_mm` 写回，再核实一级与二级。`OS_cut`、`slot` 为检视分区。`head_indices` 和 `origin_mm` 标明头的对应。
- `boneOrder`、`bone_parents`、`deform`、`rests_m` 与 `rest_basis_m` 规定骨序、父级、是否变形、头尾和静止矩阵。`weights` 的列按 `names`。`matrices` 每行按 `frames` 给出毫米空间的静止到姿态矩阵 D。令 `U = diag(.001,-.001,.001,1)`，将 D 变换到 Blender 空间，`G = U D U⁻¹`。骨局部动画为 `B⁻¹ G父⁻¹ G B`，B 为该骨 `rest_basis_m`，根骨的父变换取单位阵。四元数相邻帧同半球，片段空隙保持末帧。
- `partNN_` 组存附件。`p`、`local_to_world`、形态键坐标是 Blender 米制。`face_count` 和 `loops` 还原面角，`sN_i` 与 `sN_p` 只写相对原形变化的点号和绝对坐标。稀疏的 `weight` 按 `_row / _col / _value / _size` 展开。试杆是最后一项。`meta.components` 记录组件顺序、原形态键混合量和显示信息。
- 从空场景重建身体和临时骨架，按 12 个实际帧各抽 24,000 个点核过。另按编辑包重放 A03b 至 B12 的形体链，未用中间 Blender 文件作替换。过程数据见 [M 复作](../../../../../docs/art_assets/evidence/old_sea/world/c2/anatomy/records/M/B12-retrace.json)、[S 复作](../../../../../docs/art_assets/evidence/old_sea/world/c2/anatomy/records/S/B12-retrace.json)、[M 蒙皮](../../../../../docs/art_assets/evidence/old_sea/world/c2/anatomy/records/M/B12-recovery.json)、[S 蒙皮](../../../../../docs/art_assets/evidence/old_sea/world/c2/anatomy/records/S/B12-recovery.json)。数值包未重建 Blender 工作区、原灯、完整节点图及全部应用设置，保留 `.blend` 为直接继续编辑的首选。

本轮不含可交付的服装、正式法杖、游戏级减面、材质、运动控制或 Godot 资产。`.local`、`*.blend` 和证据目录里的 `*.mp4` 沿用仓库忽略规则。离开制作机时应与 Gate 核对交接范围，不能仅凭一份版本索引推断这些文件已同步。
