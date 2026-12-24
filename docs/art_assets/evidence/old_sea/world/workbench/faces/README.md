# 旧海之下 · 同一张底网的四张面孔

> **评议结果 · 造型已退回。** 本页保存当次试作和编辑能力的证据。[逐件原因与留存范围](../../../../../v2/rejected_assets_tech_specs.md#os-c1-faces) · [人物生产规程](../../../../../v2/old_sea_character_production.md)。下文姓名和气质均为当时的设想。

[本机并排试捏](../../../../../../../.local/old_sea_workbench/faces/desk.html) · [16 秒操作演示](review.mp4) · [四份分层方案](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/recipes/faces/) · [工作台用法](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/README.md) · [停点](../../../../../v2/execution_roadmap.md#playable-world)

四人从同一份 [C1 r02](../../c1/r02/README.md) 头颈开始。保留眼球位置、视线、发型、发色、虹膜和试色材质。每组并排图共用机位、焦距、灯光与画幅。肖像由 Blender 4.5.3 Cycles 直接渲染。

![同一发型和试色材质，左斜 18° 看四张脸](portraits.jpg)

![正面比较四人的眉眼、口鼻和脸长](front.jpg)

| 方案 | 这次刻意拉开的结构 | 在本机继续编辑 |
|---|---|---|
| [A　伊蕾](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/recipes/faces/a.json) | 长圆轮廓，外颊缓收。柔和眉弧、轻抬的眼尾和小唇峰 | [白模](../../../../../../../.local/old_sea_workbench/faces/01/edit.blend) · [共用试色](../../../../../../../.local/old_sea_workbench/faces/01/tint.blend) |
| [B　维兰](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/recipes/faces/b.json) | 颧弓外展，较长的下庭。眉峰与外眼角上挑，鼻背略凸，唇线偏薄 | [白模](../../../../../../../.local/old_sea_workbench/faces/02/edit.blend) · [共用试色](../../../../../../../.local/old_sea_workbench/faces/02/tint.blend) |
| [C　安玟](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/recipes/faces/c.json) | 面颊饱满，短圆下颏。眉尾下行，眼裂更圆，鼻尖上旋，唇角上提 | [白模](../../../../../../../.local/old_sea_workbench/faces/03/edit.blend) · [共用试色](../../../../../../../.local/old_sea_workbench/faces/03/tint.blend) |
| [D　赫珀](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/recipes/faces/d.json) | 下颌较方，颏部较宽。眉弓低而平，眼裂偏横长，鼻翼与口裂更宽，唇量较足 | [白模](../../../../../../../.local/old_sea_workbench/faces/04/edit.blend) · [共用试色](../../../../../../../.local/old_sea_workbench/faces/04/tint.blend) |

## 工作台能改到哪里

在[四人交互页](../../../../../../../.local/old_sea_workbench/faces/desk.html)里先看 B 与 C。上排选择左侧，下排选择编辑对象。两个视窗同步旋转，滚轮调距离。切到 **眉眼** 隐藏发型，切到 **素模** 隐藏眉睫和虹膜。按住 **看原形** 的按钮可临时在编辑侧看到 r02。

**仅常用控制** 仍保留每个人的 20 项控制值。切到 **完整造型**，局部修改才生效。下图两排之间没有换底模。当前的常用控制能细调厚薄、开合与局部宽窄，单靠这组滑杆仍有明显的同脸感。

![上排仅常用控制，下排让同一份方案的局部图层生效](freedom.jpg)

**局部层** 直接使用工作台的移动、缩放、旋转、区域保护、左右选择和形态键。四份方案各保留 67 至 69 层，其中两层来自工作台雕刻副本。先用 Blender 原生顶点平滑，再经选区收回面颊、颏部、鼻翼和口角等处的修整。每笔可以调权重或撤去。没有为单个人物新增构形程序，也没有修改工作台求解器或原件。

### 眉眼能否独立换用

左右两端为原稿。以 B 的脸为底，换入 C 的眉眼，长脸看上去更柔和。把 B 的上挑眼尾放到 C 的圆脸上，原先的明快里多了一点机敏。气质是观察判断。

![两端是 B 与 C 的原稿，中间是只交换眉眼的两份结果](exchange.jpg)

交换 `lid`、`under_eye`、`brow`、`brow_depth` 与相应的眉弓、睑裂、眦角、眼窝和眼下过渡层，保留接收者其余控制和两层修面。在两份结果中，鼻翼、唇、下颌及颏部指定顶点组或选区内的控制点位置均未改变。眼眶附近的衔接面仍有联动。可重开 [B 用 C 的眉眼](../../../../../../../.local/old_sea_workbench/faces/exchange/01/study.json) 和 [C 用 B 的眉眼](../../../../../../../.local/old_sea_workbench/faces/exchange/02/study.json)。

### 两张脸之间能否连续取形

在交互页拖动两排按钮下方的比例滑杆。0% 取左侧，100% 取编辑对象。**保存当前** 会导出编辑侧的 JSON，拖到[启动器](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/studio.command)就能留在当前比例继续捏。下图中央是从页面保存 B、C 各半后，由工作台重新加载生成的[中间方案](../../../../../../../.local/old_sea_workbench/faces/midpoint/study.json)和 [Blender 副本](../../../../../../../.local/old_sea_workbench/faces/midpoint/edit.blend)。

![左 B，中间各半，右 C。三个角度使用同一份混合参数](mix.jpg)

该页是从现有工作台导出的本机检视副本，附四人切换和比例滑杆。每人局部层合并成一组位移，常用控制保持独立。比例作用于参数与权重，控制间的组合修正仍由工作台计算。页面保留合并后的层，若要逐笔调形或交换眉眼，使用表中的完整原稿。浏览器采用简化白模光照。演示视频按每秒 24 帧对交互页取样，不代表实际帧率。

## 多角度复看

![统一白模参考光，正面、斜侧、正侧，无发无眉睫](clay.jpg)

![同机位恢复眉眼，检查各角度眼窝、鼻尖、口裂与下颌的关系](views.jpg)

- 在新进程中从四份 JSON 重建，逐个重开四份白模、四份试色副本及 B、C 各半白模，核对控制值和各自 26 个网格的评估顶点。眉毛、睫毛、发束随原工作台绑定保留。试色副本共用一组临时肤色、唇色、虹膜、头发材质与灯光，未做逐人修图。
- 四张原稿、两份眉眼互换，以及四人两两搭配后各取 25%、50%、75% 的样本，未在头颈细分表面发现不相邻面的自交。检查不覆盖独立附件之间的所有碰撞，也不保证任意叠加极值。r02 的眼睑内壁和眼球原有局部交叠见[原检视记录](../README.md#核对与边界)。
- 这批仍能看出相同的眼球间距、鼻底结构、唇线习惯和固定视线。尤其正侧面，后脑和耳形很接近。造型差异和审美质量需分开判断。没有制作表情、正式角色材质、游戏内捏脸或 Godot 角色替换。

## 复作入口

在 `tools/asset_pipeline/old_sea_world/workbench/` 下运行。第一条打开 A 的可写副本，第二条批量重建四份白模和三向参考图。

```sh
./studio.command open recipes/faces/a.json --view front
./studio.command make recipes/faces/a.json recipes/faces/b.json recipes/faces/c.json recipes/faces/d.json --style eyes --views front three side --size 872 --samples 32
```

`.local/old_sea_workbench/faces/` 保存本机编辑文件、原尺寸 PNG 和四人对照页。试色副本按 `F12` 可看参考光，重新造型优先用原稿。仓库保留四份完整 JSON 和并排静帧。干净检出后可给第二条命令加 `--desk` 输出逐人的工作台页面。四人同页检视、试色工程、互换与混合工作副本、演示视频仅在本机交付。
