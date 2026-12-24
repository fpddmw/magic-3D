# 女法师 · 05 全身立体粗样

[看样页](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/form/index.html)　·　[显隐与旋转](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/form/layers.html)　·　[逐版记录](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/form/history.md)　·　[生产规程](../../../../../../docs/art_assets/v2/old_sea_character_production.md#dress-form)

## 打开 L12

双击 [Edit.command](Edit.command)。默认用[原有工作台](../../../workbench/studio.command)打开本机 L12 的副本，固定 05 第 781 帧。也可在此目录下运行 `./Edit.command L09` 看整身初合。原工作台版本保留为只读来源。另存时使用新名字，不要保存回母版。

- 如需直接检查，打开[本机 L12 原件](../../../../../../.local/old_sea_characters/dress/form/versions/L12/edit.blend)，禁用自动执行。文件已带 R14b、头发、原骨、原动作、正式法杖和全部衣件。衣件仅为 781 定姿设计，预览范围只有这一帧。播放原动作不会带动新衣件。
- 在 Blender 的大纲视图依次展开 A 内衫与靴、B 内裙、C 外襟、D 束腰、E 前披、F 背披、G 开袖、H 肩扣。按名称和 `study_layer` 选件。查看修改器下方的控制网时先关掉临时薄边和细分。薄边只帮助观察朝向。袖内、衣下和发束下的身体保留。工作台只登记 `attached`，未注册裁片、落布或蒙皮。
- 看差别时用[逐版按钮](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/form/index.html#steps/L12/225/full/parent)。网页三维的衣件用一级预览，二级渲染和截面在[送评记录](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/form/README.md)。检视色不进入正式角色。

## 源件

[assemble.py](assemble.py)将人物自己的定姿控制网交给现有 `FormRig`、`native.mesh`、`revisions`。组装前读取[归档 R14b](../../studio-finish/FemaleMage-C23-Hair.blend)和[正式杖](../p08/master/Staff.glb)，按文件内容复核，再从 R14b 的练习杆取得地面点和竖轴。只在副本内把练习杆解除场景链接，控制器仍引用原杆及动画。新杖沿原轴放置，不移动手掌。导入后只替换副本的检视材质。

| 原件 | SHA-256 |
|---|---|
| R14b 的 `edit.blend` 与 `FemaleMage-C23-Hair.blend` | `38d291a84b5b618c6cede1dc62460b88b12ebd71e7261a712f049d4e418b7e7b` |
| `Staff.glb` | `9363aa6fc293aa047b093b0b144f3c7082313951e2bd808a1d1d910c29faf1c4` |

- [nets](nets/) 中 L01–L12 顺序保存。每版的 `parent` 是审阅用父版，`study` 是对应试改。单件的 `from` 指向最早保留同一网格的版号。未改件只引用其原记录。L00 留在退修档，禁止作为人物起点。
- `rows` 是 05 下的实际控制点，单位毫米，X 正向人物左、Y 正向前、Z 向上。工作台换成 Blender 米与 -Y 朝前。底衫给出显式 `quads` 索引，其他面按行相接。`wrap` 控制是否闭合，`reverse` 决定面序，`cap` 管端盖，`rim` 是可撤的临时厚度。造型网络不包含受力值、缝份或隐形固定点。
- [试改源件包](studies.tar.xz)内有 `studies.json`、45 组独立的 `studies/<编号>/study.json` 以及当时留下的局部交叠记录。每组自带完整控制点，索引记录来源与文件摘要。档案中的 `study.json` 是造型网，工作台 `versions/Lxx/study.json` 则是工作台版本配方，两者用途不同。

## 在另一处重开

本机原件在 `.local/old_sea_characters/dress/form/`。复制工程时一并带走本机 Blender 母版、正式杖、上述源件和原工作台。仓库默认忽略 `.blend`、`.local` 和证据目录内的 MP4。若只有母版和控制网，入口会临时生成一份独立本地工程。没有 R14b 原件时只能看离线图页和三维检视页。

在仓库根目录使用 Blender 4.5.3，以下指令仅在新位置另存。若安装在其他位置，以实际的 `BLENDER` 可执行文件路径为准。

```zsh
d="$PWD/tools/asset_pipeline/old_sea_world/c2/wardrobe/form"
app="${BLENDER:-$PWD/.local/blender/Blender.app/Contents/MacOS/Blender}"
out="$(mktemp -d "${TMPDIR:-/tmp}/old-sea-05.XXXXXX")"
"$app" -b --factory-startup --disable-autoexec --python-exit-code 49 \
    -P "$d/assemble.py" -- --standalone "$out/L12.blend" "$d/nets/L12.json"
```

若需打开小写编号的独立试改，可把原包解到新目录，将最后两个参数换成对应文件。以下示例重开 g04 的退修现场。

```zsh
tar -xJf "$d/studies.tar.xz" -C "$out"
"$app" -b --factory-startup --disable-autoexec --python-exit-code 49 \
    -P "$d/assemble.py" -- --standalone "$out/g04.blend" "$out/studies/g04/study.json"
```

不带 `--standalone` 时，首个位置参数是新的工作台项目目录，随后依次传入 L01 到 L12 的控制网。这样可重建源工程序列。原拍摄、观察、退修和待评状态随原版本档案保留，不能用新工程冒充原始审阅历史。

## 本机存档

| 相对项目目录 | 内容 |
|---|---|
| `versions/L01…L12/` | 各自的 edit.blend、配方、七向复开图、来源与观察。原生入口为 [history.html](../../../../../../.local/old_sea_characters/dress/form/history.html) |
| `attempts/versions/L00/` | 首次复开练习杆可见性反例 |
| `working/plates/` | 原始八向 PNG、P08 复拍与撤件 |
| `working/studies/` | 四向试改、单份形体控制网，另保留有记录的初拍、局部转面与交叠位置 |
| `working/sections/` | 二级表面、带临时薄边的截线、旧 S4 对照截线 |
| `working/turn/L12/` | 32 向检视，`frames/white` 和 `frames/wash` 为转台的两套无字原帧 |
| `working/L09-notes.jpg`、`L10-notes.txt`、`L11-notes.jpg` | 改前批注与下一版约束 |

L12 已在关闭自动脚本后分别从原工程、独立重建件复开。生产停在穿法和体量送评。纸样、落布、主褶、试绑、运行时衣发与换装仍属后续工作。
