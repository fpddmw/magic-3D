# 《旧海之下》女法师 · 人物 6 源件

[白模评审](../../../../../docs/art_assets/evidence/old_sea/world/c1/r06/README.md) · [逐版图册](../../../../../docs/art_assets/evidence/old_sea/world/c1/r06/portrait.html#list) · [工作台](../../workbench/README.md) · [数据来源](../../workbench/library/README.md)

## 看送评稿

在 macOS 的访达里双击 [View.command](View.command)，或在 Godot 4.5 打开 [FemaleHeadStudyR06.tscn](../../../../../game/art_lab/old_sea/c1/r06/FemaleHeadStudyR06.tscn)，按 F6。左拖旋转、右拖平移、滚轮缩放，空格启停转台，H 隐藏导览，R 复位。观察器只用于 C1。它沿用现有头部检视场景的灯光及相机基类，无需变更项目入口。

启动脚本先看环境变量 `GODOT_BIN`，再找项目内的 `.local/godot`、应用程序目录或命令行的 `godot`。仅在导入缓存缺失或陈旧时，用临时空项目、同样的资源路径及导入参数准备本目录对应的两份模型缓存。场景打开时显示窗口。不会启动 Blender 或导入其他美术目录。

[FemaleHeadR06.blend](FemaleHeadR06.blend) 可直接用 Blender 4.5.3 LTS 打开。它是 33b-drawn 的工作副本，调过打开时的视图。切换到相机视图可看右前全貌，F12 可查看 Cycles 灯光下的参考效果。工作台的浏览级与渲染级细分不同。实色视图只方便选网格，评图用渲染和 Godot。编辑时先另存副本。

- `Face` 保留人物 5 的 MPFB 控制网、参数和 59 层修改。`Eye.L/R` 保留原始眼球。现显示 `Globe.L/R`，用可见前表面的顶点灰阶呈现虹膜和瞳孔。眼睛高光由光照产生。
- `Arch`、`Upper`、`Lower` 按左右侧分开。`Hair_*` 分成 22 个网格，含大束、编束、长卷、发缘和细股。发束彼此嵌入。它们没有物理或表情驱动。
- 单位为米。构件控制点以头部局部毫米记录，X 正向是她的左边，Y 正向是面朝方向，Z 向上。GLB 使用 glTF 轴向和米制。游戏里的 [主白模](../../../../../game/art_lab/old_sea/c1/r06/FemaleHeadR06.glb) 是静态的二级细分结果，保留独立可见部件。另有 [人物 5 的两枚素眼](../../../../../game/art_lab/old_sea/c1/r06/OriginalEyes.glb) 供同角度切换。
- 底网来源为工作台随附的 MakeHuman / MPFB 2 hm08 头部子集，Data Collection AB、Joel Palmius、Jonas Hauquier。[底网许可文本](../../workbench/library/CC0-1.0.txt)也随 GLB 写入。此批未使用 GNM 几何。

## 从任一版重开

要查当时的工程、原图和记录，在制作机上从仓库根目录执行下列命令。下例打开工作台的 33b 记录。只读版本需要先另存才能编辑。

```sh
tools/asset_pipeline/old_sea_world/workbench/studio.command open .local/old_sea_characters/r06-mpfb/versions/33b-drawn
```

换机器后无需复制 `.local/old_sea_characters`。保留本目录和仓库中的工作台，从根目录执行下例。输出位置需可写，已有文件不会覆盖。`B` 可换成自己的 Blender 4.5.3 可执行文件。

```sh
B="$PWD/.local/blender/Blender.app/Contents/MacOS/Blender"
P="$PWD/tools/asset_pipeline/old_sea_world/c1/r06"
OUT="$(mktemp -d)"
"$B" -b --factory-startup --disable-autoexec --python-exit-code 1 -P "$P/assemble.py" -- 08-breath "$OUT/eyes.blend"
"$B" -b --factory-startup --disable-autoexec --python-exit-code 1 -P "$P/assemble.py" -- 33b-drawn "$OUT/head.glb"
"$B" -b --factory-startup --disable-autoexec --python-exit-code 1 -P "$P/assemble.py" -- original-eyes "$OUT/eyes.glb"
printf '%s\n' "$OUT"
```

[steps.json](steps.json) 列出全部版本名及其父版，包括独立退修分支。把 `08-breath` 换成所需版本名即可重建当时的形体。`source` 直接读取交付的 blend 导出当前形体。`original-eyes` 仅导出素眼。三维复作不重写工作台时间线、看图记录、灯光历史或历史文件指纹。

[assemble.py](assemble.py) 使用工作台的读写与导出，先还原人物 5 保留的头面和素眼，再沿指定版本的真实父链叠加附件。[shape.py](shape.py) 保存此人的灰阶眼球、眉睫曲线和截面，[hair.py](hair.py) 保存按三维路径及截面造型的发束。两者是这件作品的可编辑建模数据与操作，和通用工作台分开。独立的原生网格也可直接在 Blender 编辑。外部手雕不会自动写回这份步骤表。
