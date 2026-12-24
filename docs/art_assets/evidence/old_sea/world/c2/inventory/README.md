# 旧 C2 资产清点 · 女法师与共用杖

2026-12-21　·　[同机位看 17 组](review.html)　/　[逐帧看迈步](review.html#walk)　/　[开源选型](../../workbench/body-research/README.md)　/　[全身规程](../../../../../v2/old_sea_character_production.md#body)

**建议原位保留。** 最有复用价值的实物是独立法杖，其次是肩扣、耳坠、靴底和收边做法。旧人物能重现三段动作及持杖穿布问题。全身应从连通人体重新选底。旧头、固定握拳和披挂只作比较。所有图都来自旧工程，没装上人物 6。没有删除、覆盖、移动、减面或重生成旧资产。

| 旧工程原分色，迈步第 1 帧 | 同一帧、同一相机、统一白泥 |
|---|---|
| [![右前方，杖穿过后披和外裙](views/walk-ref.jpg)](views/walk-ref.jpg) | [![白泥下复查杆与衣料](views/walk-form.jpg)](views/walk-form.jpg) |

## 工程和依赖

- [Blender 原件](../../../../../../../tools/asset_pipeline/old_sea_world/c2/FemaleMage.blend)与[同目录 11 个构造脚本](../../../../../../../tools/asset_pipeline/old_sea_world/c2/)。Blender 4.5.3 关闭自动执行，重开保存文件。内部没有链接库，含 120 个网格对象、一个骨架对象、五盏灯、一台相机。没有找到能还原当时每次审图决定的版本树。本文记录本次复看。
- [生成入口](../../../../../../../tools/asset_pipeline/old_sea_world/c2/assemble.py#L108)会保存原路径并写两份 GLB，所以本轮**没有运行**。旧[头部接入](../../../../../../../tools/asset_pipeline/old_sea_world/c2/portrait.py#L146)调用旧 [C1 构造](../../../../../../../tools/asset_pipeline/old_sea_world/c1/build.py#L24)，依赖 build、sculpt、gaze、head、planes 和 waves。它会延长旧颈口、挪开旧发尾，不读取当前 MPFB。直接运行旧入口会把旧造型带回来。
- [场景目录](../../../../../../../game/art_lab/old_sea/c2/)下有两份 GLB、两份导入配置、场景、检视脚本和地面着色器及两份 UID。两个目录合计 21 个文件。[清单](inventory.json)记录逐文件 SHA-256、6 个 C1 依赖、源网格控制点、骨架、分组和导出件。`active` 只记录对象自身未关闭渲染，集合级可见性另算。`bones` 对网格表示顶点组数，不能当作驱动它的实际骨数。
- [人物 GLB](../../../../../../../game/art_lab/old_sea/c2/FemaleMage.glb) 99 个网格、652,334 个三角面、28 份材质、1 个蒙皮。独立[杖 GLB](../../../../../../../game/art_lab/old_sea/c2/OldSeaStaff.glb) 16 个网格、64,896 个三角面、8 份材质。两者均无纹理。GLB 的面数按索引统计。人物工程在[保存后](../../../../../../../tools/asset_pipeline/old_sea_world/c2/assemble.py#L135)又对部分头发、脸、眉睑撤了细分才导出。原件复看与游戏网格精度有区别。
- 旧 [FemaleMageStudy.tscn](../../../../../../../game/art_lab/old_sea/c2/FemaleMageStudy.tscn)在 Godot 4.5.1 无头核对过加载和动作。[W1 漫游角色](../../../../../../../game/art_lab/old_sea/walker.gd#L33)仍取共享 `free_hand/mage.glb`。旧 C2 只作历史对照。新一轮从明确选定的源件派生。

## 逐项决定

| 分组与源件 | 现物 | 后续怎样使用 |
|---|---|---|
| 01–04 [旧脸、眼与发](../../../../../../../tools/asset_pipeline/old_sea_world/c2/portrait.py#L11) | 35 件。旧头控制网 19,954 点，借两条头发辅助骨观察发尾 | 只作穿领、遮脸和发尾碰肩的历史样本。新候选保留 [30-margin](../../c1/r05/README.md) 和 [33b-drawn](../../c1/r06/README.md) 原件，其他版本也不动。不能把旧权重按索引复制到新头 |
| 05 耳坠、10 [肩扣](../../../../../../../tools/asset_pipeline/old_sea_world/c2/mantle.py#L129) | 4 件耳坠、5 件圆扣部件 | 可拆件候选。核对耳垂、肩扣厚度与别针受力，转头和抬肩时复查。先留旧比例作参考 |
| 06 [双手](../../../../../../../tools/asset_pipeline/old_sea_world/c2/hands.py#L98) | 4 件，右手固定握、左手固定松，手掌各一组权重。可看[右手](views/hand-ref.jpg) | 保留掌心到杆的距离作试握参照。需有掌弓与拇指对掌的可动手。张手、合拢、提杖、松开都应做得到 |
| 07 [试衣撑形](../../../../../../../tools/asset_pipeline/old_sea_world/c2/figure.py#L24) | 仅躯干与左右上臂、前臂共 5 件。集合隐藏，未进 GLB。腿部另有两件袜筒 | 只供估量旧衣服的内侧空间。没有完整的肩腋、骨盆到腿根或指根拓扑。不能承担整个人的体态 |
| 08 [靴、袜筒和绑带](../../../../../../../tools/asset_pipeline/old_sea_world/c2/figure.py#L43) | 22 件。鞋底、跟、沿条分开。看[两脚交替](views/leftlow-ref.jpg) | 鞋楦和绑带可试用。按新足掌支点重验跖趾弯曲、脚跟抬离和脚尖回转 |
| 09–11 [裙](../../../../../../../tools/asset_pipeline/old_sea_world/c2/skirts.py#L97)、[腰与披布](../../../../../../../tools/asset_pipeline/old_sea_world/c2/mantle.py#L152)、[袖](../../../../../../../tools/asset_pipeline/old_sea_world/c2/sleeves.py#L116) | 8 + 16 + 10 件，含上述 5 件肩扣。多层经函数直接成形。没有可解开的裁片和缝线关系 | 保留斜向构图、左右袖差异和双金线。后披与外裙的空间、袖口自由边重新按布片处理。先查不带金线的动作，不在旧穿插上精修 |
| 12 [共用杖](../../../../../../../tools/asset_pipeline/old_sea_world/c2/staff.py#L14) | 16 件。GLB 局部 Y 轴从 0 到 1,544.95 mm。木杆在握处的设计直径约 22 mm。见[杖首](views/stone-ref.jpg) | 第一件试装物。保留直木杆、金叶托、蓝石与金属杖尾。以[独立原图](../../c0/approved/staff.png)定形，以新手臂的自然握高、落地与迈步复核长度。男女沿用同一件，暂不批准正式网格 |
| 13 [姿势骨架](../../../../../../../tools/asset_pipeline/old_sea_world/c2/binding.py#L16)及[动作](../../../../../../../tools/asset_pipeline/old_sea_world/c2/movement.py#L233) | 72 骨，其中裙 16 × 3。髋部为首骨，骨尾按竖向短段放置。三段都有逐骨位置轨 | 保留动作意图、旧问题帧和右手参照。上胸、脚趾和手指缺失，不直接重定向到新角色。先核静止轴、姿态、骨长和根位移 |
| 15 [灯和相机](../../../../../../../tools/asset_pipeline/old_sea_world/c2/assemble.py#L40)、[检视器](../../../../../../../game/art_lab/old_sea/c2/female_mage_study.gd#L78) | 取景、步进、慢放、材质切换、有限标尺地面 | 复用查看动作的操作习惯。旧固定节点路径、1.186 m 握点补偿与轨道位移只适合旧工程。新装备用实际导入后的挂点复查 |

<a id="motion"></a>
## 一次迈步暴露的问题

[看完整循环](review.html#walk)　·　[原始帧序与 Godot 读数](motion.json)　·　[原因和保留规则](../../../../../v2/rejected_assets_tech_specs.md#os-c2-fit)

| 源动作 | 时长 | Blender 求值观察 | Godot 无头读数 |
|---|---:|---|---|
| Still 静立 | 4.8 秒 | 144 个不同相位。木杆与所查五组布料未检出相交。右手特写有一块深色腰束穿出斜披 | 轨道位移为零。杖尾标记高度约 −0.50 到 +0.37 mm |
| Stride 迈步 | 1.133 秒 | 34 个相位中 21 帧检出杖布相交。杖尾金属最低点离地约 31–101 mm，靴底与跟的全局最低点约 −5.1 到 +2.3 mm | [检视器](../../../../../../../game/art_lab/old_sea/c2/female_mage_study.gd#L106)让 Traveller 走了 1.036 m。杖尾标记高度约 34–105 mm |
| Lift 提杖 | 4.2 秒 | 126 个相位。杆与五组布料未检出相交。金属最低点抬至约 261 mm | 轨道位移为零。杖尾标记高度最高约 264 mm |

**第 1–7、32–34 帧**杆与 `Drape.Fall` 后披相交。**第 1–4 帧**还碰到 `Linen.Open` 外裙。**第 5–18 帧**与 `Robe.Bell.R` 右袖相交。第 19–31 帧是同一动作中的反例。第 1、12、18、26 帧另从右后方观察。腰带和斜披、灰蓝内裙与白外裙也有相交，腰侧和大腿处能见到小片深色破出。缝制接合处的网格重叠不能一概判坏。

**位移不匹配。** 旧轨道每周期 1.036 m ÷ 1.133 秒，约 0.914 m/s。[W1 的设定](../../../../../../../game/art_lab/old_sea/walker.gd#L4)是行走 3.8、跑动 6.4 m/s，另有[速度倍率](../../../../../../../game/art_lab/old_sea/walker.gd#L123)。这是两份独立输入，不能据此断言共享角色已经滑步。以后应在相同时间窗并排看髋部位移、脚跟着地和前掌离地，按走跑步态分别校准。不要把旧慢走动作直接放快四倍。

**如何复查。** 在 Blender 4.5.3 打开保存文件，不运行生成器。Figure 的动画切到相应 Action，每秒 30 帧，首帧从 1 计，重复的末帧另核后不计。读视口修改器求值后的世界空间三角面，对 `Ash` 与两件右袖、后披、外裙、内裙分别做 BVH 相交查询，容差零。记录的是相交三角面对和帧号，无法推出进入深度。旧分色与统一白泥取相同帧、相机与灯，在 Cycles 重看。逐帧画面和关节运动使用同一源动作。游戏的采样与导入精度可能不同。

**标记与实体。** Godot 的记录从旧场景实际播放器每次前进 1/60 秒得到，含回到起点的末样。在骨架坐标用 `StaffGrip` 作用于杖的局部偏移 `(0, −1.186, 0)` 测轴心。Blender 另取 `Ferrule` 最低顶点。两种读数测的是不同位置。步进没有运行输入控制、地形承载或物理碰撞，不能据此评价玩家实走、帧时或新网格。
