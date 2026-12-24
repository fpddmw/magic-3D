# 女法师 · 全身试色

[看插画和试穿对照](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/colour/index.html) · [制作与问题记录](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/colour/README.md) · [Godot 独立场景](../../../../../../game/art_lab/old_sea/colour/Colour.tscn) · [原 Refit21](../refit/README.md) · [共用工艺](../../../workbench/README.md#finish)

## 打开

本机双击 [View.command](View.command)，或在本目录运行 `./View.command`。默认 A01 普通待机，色稿 05。加 `--review` 直接连看，加 `--clips` 按片段查看。窗口退出用 `Esc`。Godot 4.5.1，原动力学扩展和本地试穿包。没有改游戏入口。

| 要看什么 | 操作 |
|---|---|
| 不动时对照 | 空格暂停。`X` 看 Refit21 原版，`M` 看整身白模，`9` 看材料分区，`0` 看无灯色卡。再按该键返回当前试色。`[` 与 `]` 换稿。也可用左上菜单 |
| 立体看穿法 | `2` 正面，`8` 背面，`4` 肩扣，`5` 袖口。左拖转，右拖移，滚轮推近，`R` 环绕，`L` 换五组灯。`9` 与 `0` 固定无灯。逐件显隐和分层菜单只改变显示 |
| 走跑和换风 | `W` 走，`Shift + W` 慢跑，`Ctrl + W` 快跑，`A D` 转，`Q E` 回身，`F` 提落杖，`S` 停，`V` 连看。`J` 与 `Shift + J` 为正反向局部气流，`Y` 循环持续风、反风和静风。`Tab` 收起界面 |
| 对照限制 | `Z` 开关随转，`O` 正交或透视。`B` 和 `H` 切换原绑定与动态显示。`N` 改层间接触，`K` 改空气，`Shift + N` 重放落布，均会影响比较。核对颜色时请保持相同输入 |

## 文件与版次

- [book.json](book.json) 列出色稿、活动稿和显示模式。色稿编号和待机编号彼此独立。[zones.json](zones.json) 的 `source` 固定原试穿包四件文件的摘要。`slots` 按运行时对象和材料槽顺序列出色名。发组使用 `hair/对象名`。`groups` 是看材料归属的识别色。`tones` 记录 01 的底色和所属组。色码为不带井号的六位 sRGB。
- [00](00.json) → [01](01.json) → [02](02.json) → [03](03.json) → [04](04.json) → [05](05.json)。每版独立覆盖 `zones.json`，不依次叠加。试别的颜色时把选中的 JSON 另存，改 `label` 和 `colours`，把新键和文件名列入书目，再改 `active`，重新打开。原稿保留。键须与 `views` 分开。
- [分色器](../../../../../../game/art_lab/old_sea/motion/finishing/colours.gd)只接收表面清单和配色表。[本轮适配](../../../../../../game/art_lab/old_sea/colour/selection.gd)接入原来的衣层与局部材质。`ramps` 是现有顶点色 R 通道到各色名的有序映射，每列 2–12 个色标。原眼区沿用这个通道。05 再用发组已有的深浅值。无灯色卡只列主色。没有生成纹理、改 UV、改动衣片或新增骨骼。
- [试色台](../../../../../../game/art_lab/old_sea/colour/colour.gd)继承原试衣间的动作、风、显隐、时间和机位。控制条显隐只裁切显示区域，保持同一尺寸的渲染目标。沿用 [F10 的五组光](../../../../../../game/art_lab/old_sea/motion/finishing/lamps.gd)。原版比较恢复原局部工艺，仍按本次同光拍摄。没有把历史版原光与本次的光混作一对。
- 入口默认读取 `.local/old_sea_characters/dress/refit/actors/Refit21` 和同级 `palettes/Tint06`，本轮只新增小型色稿和显示逻辑。需要本地原包，静态看样页不需要它。可通过 `GODOT_BIN`、`REFIT_HOME`、`REFIT_PACKAGE`、`REFIT_PALETTE` 指向已核对的副本。缺件按[重建说明](../refit/README.md#另存重建)另存，运行 `REFIT_HOME="/新副本所在目录" ./View.command`。若重新生成后的摘要不同，须核清来源、表面顺序与原动作后另做一份适配，不能替换 05 的依据。
