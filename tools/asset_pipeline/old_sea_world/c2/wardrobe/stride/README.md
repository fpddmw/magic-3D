# 旧海之下 · 女法师的第二次试穿

[看样册](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/stride/index.html) · [制作和验收记录](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/stride/README.md) · [P12](../../../../../../docs/art_assets/v2/old_sea_character_production.md#dress-form)

L12 → 新裁片 → 原始落布 → 原解试穿 → 调整轮廓和主褶 → 重穿。这里保留这身衣服的裁法、动作承托和工作台入口。编辑沿用[现有工作台](../../../workbench/)，人物只读。阶段止于 S3 运动白模。

## 直接打开

在 macOS 双击 [View.command](View.command) 进入 Godot 4.5.1 的[独立试衣场](../../../../../../game/art_lab/old_sea/stride/Stride.tscn)。首次显示 S3，启动后可暂停、逐帧、拆件、绕看。双击 [Edit.command](Edit.command) 会从 S3 另存一件工作副本进 Blender 4.5。下列命令从本目录运行。

```zsh
./View.command
./View.command --manual
./View.command --unshaped
./View.command --compare
./Edit.command S1
```

- 默认随原动作连续走跑。`--manual` 直接接受按键，`--clips` 打开原动作分片。`--unshaped` 选 S1 原解，`--compare` 同步对照 S1、S3 的动作分片。整段对照用[同帧实录](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/stride/motion/refit.mp4)。
- 空格暂停，右方向键顺放一帧，鼠标左拖旋转、右拖平移、滚轮推进。`1–7` 切方向与局部，`Z` 切换跟随朝向，`O` 切换正交，`T` 换速，`Tab` 收起面板。`M` 切白泥与分区，`L` 换掠射光。下拉菜单按组或逐件显隐，保留支撑。左、右均按人物自身。
- `K` 切衣片惯性，`N` 切接触承托，`B` 切布摆，`J` 只切 A1 里衫修形，`H` 切发梢运动。撤项可能出现大面积穿插。反复横比时从段首顺放，倒拖、切动作或重置动力会失去之前的速度。
- `V` 切连看和手动，`W` 行走，`Shift` 慢跑，`Ctrl` 快跑，`S` 停，`A/D` 转弯，`Q/E` 回身，`F` 提落杖。按键由原动作台按支撑脚衔接。此处仅检查试衣，不是关卡控制器。

## 恢复副本

本机样衣根目录为 `.local/old_sea_characters/dress/stride/`。大件分开存放，`edits/{S0a,S1,17-tacks,20-sweep}/edit.blend` 是 781 定姿，`motion/live-{S1,S3}/` 为动态试穿副本，`runs/` 与 `motion-cuts/` 是检视实物。若直接打开 `body.glb`，只能取到动作、显示网格、修形和承托骨，试衣响应还要载入 `motion.json` 和 Godot 脚本。

[Build.command](Build.command) 读取保留的裁片与原解，重建四份工作台文件、临时显示面及两套动作包。只写新目录。示例从本目录运行。

```zsh
export STRIDE_HOME="$HOME/OldSea-Fitting-$(date +%Y%m%d-%H%M%S)"
./Build.command "$STRIDE_HOME"
./View.command
./Edit.command S3
```

使用仓库已有的 `.local/blender`、`.local/char3d/venv`、`.local/godot`。也可指定 `BLENDER`、`PANEL_PYTHON`（Python 3.11、NumPy、SciPy）和 `GODOT_BIN`。重新制版与落布还依赖工作台的纸样和 Blender 科学计算环境。人物输入为 [L12 控制网](../form/nets/L12.json)、[原发型人体](../../studio-finish/FemaleMage-C23-Hair.blend)、[原动作的导出入口](../../studio-finish/hair/assemble.py)和[已制杖](../p08/master/Staff.glb)。优先复用 `.local/old_sea_characters/c23-motion/exports/Hair-M10`。重建不会执行可能有细微差异的布料模拟。

| 原档 | 保留的内容 |
|---|---|
| [patterns.tar.xz](patterns.tar.xz) | 11-sewn 的 S0，两部分 S1（07-quiet、12-hand），17-tacks 的 S2 和 20-sweep 的 S3。每片有数组和配套 JSON |
| [cuttings.tar.xz](cuttings.tar.xz) | 其余纸样、引导网、不同布性、失败与旁路试验。与上包按同级目录展开可恢复制版链 |
| [fittings.tar.xz](fittings.tar.xz) | 各次保存的造型与动作源文件、场次参数和实际时间序列。未收录本机的巨量影片帧，选帧和判断在看样册 |

### 回到制版时

[layout.py](layout.py) 从 L12 开放的控制面展开近似省量，重裁整幅内裙。由 [stay.py](stay.py) 的量体线回填束腰、袖山和开袖纸样。[lay.py](lay.py) 走工作台 cutting、fitting 及 drape，预摆时才有平衡线。用 [balance.py](balance.py) 对材料长度、人体和先穿片的距离逐次求平衡。[fall.py](fall.py) 经工作台将真实裁片送 Blender Cloth，内裙先合缝、再焊接释放。上层依次读取下层的已落布面。支撑是单向的，单穿与叠穿保留不同原解。`S0.obj` 仅作展片交换，可由纸样再导出。毫米坐标为 X 向空手、Y 向前、Z 向上。试穿换作米和 Y 向上、Z 向前。

以下是保留分支的生产顺序。`$sample`、`$py`、`$app` 分别为全新目录、上述 Python 和工作台用 Blender 的绝对路径。Blender 端需要工作台已配置的依赖。未指定变量时先在当前终端设好。

```zsh
function old_sea_cut_piece() {
    local entry=$1
    shift
    "$app" -b --factory-startup --disable-autoexec --python-exit-code 1 -P "$PWD/$entry.py" -- "$@"
}
mkdir -p "$sample"
old_sea_cut_piece last "$sample/last"
draft=(--flutes --waist 738 --hem 2110 --depth 950)
"$py" layout.py "$sample/06-redraft" "${draft[@]}"
old_sea_cut_piece lay "$sample/06-redraft" "$sample/06-cut"
old_sea_cut_piece fall "$sample/last" "$sample/06-cut" "$sample/07-quiet" B1 --mode single --steps 56
"$py" layout.py "$sample/09-stay" "${draft[@]}" --seam "$sample/07-quiet"
old_sea_cut_piece lay "$sample/09-stay" "$sample/11-sewn" --deep
old_sea_cut_piece fall "$sample/last" "$sample/11-sewn" "$sample/12-hand" C1 C2 C3 C4 C5 C6 D1 D2 D3 E1 F2 F1 G1 G2 --prior "$sample/07-quiet" --steps 48
old_sea_cut_piece workroom S1 "$sample/edits/S1" "$sample/07-quiet" "$sample/12-hand"
```

先对 S1 试动作。`proxy.py` 和 `bind.py` 见 Build 中的原命令。按装配顺序可用 `--through B1`、`C1`、`C2`、`C6`、`F1`、`G2` 截止，整套最后装 H1 并加 `--locks`。沿用 F2 的两层造型记录，`shape.py S2` 收形，`shape.py S3` 读取 [pleat_lines.py](pleat_lines.py) 的布纹路径和高低，结果各自另存。重新加工示意如下。

```zsh
old_sea_cut_piece shape S2 "$sample/last" "$sample/17-tacks" "$sample/07-quiet" "$sample/12-hand"
old_sea_cut_piece shape S3 "$sample/last" "$sample/20-sweep" "$sample/17-tacks"
old_sea_cut_piece workroom S3 "$sample/edits/20-sweep" "$sample/20-sweep"
```

### 动作层

[proxy.py](proxy.py) 从工作台副本取纸样、顶点、钉点和截面。[bind.py](bind.py) 用原 panel_skin.Bundle 合成试穿包。A1 在量体姿态取原身体权及 18 个修形，靴子沿脚骨，D 组留在腰头，肩扣随肩。其余 12 片各自取样。层间承托、接缝和短搭压叠的对应在穿衣时建立，前襟沿布纹滑移。

[rehearsal.gd](../../../../../../game/art_lab/old_sea/stride/rehearsal.gd) 在原 wardrobe 的更新点读取过渡后姿态。内裙先接受膝胫和后跟约束。外襟在下层移动切面上滑动，斜披还可在翻起的布面上方获得承托。袖山随肩，前臂内袢和肘后长角分开，长角沿两段悬垂长度积分。手和杆压窄搭片，离开后释放。受力来自身体位置、速度、姿态与边界，试穿逻辑不查动作名、机位或影片帧号。没有接入风和世界账本。

[contact.gd](../../../../../../game/art_lab/old_sea/stride/contact.gd) 只做这身样衣的局部接触片。它不会从零求全身多层布料的双向碰撞。动作用 30 Hz 的原动作时钟，胶囊、接触片和形变支撑密度只供本次试穿。高密度临时骨和裁片不作为正式游戏面发布。

`CALF` 保存 R14b 沿持杖侧小腿量出的九个截面。`measure_stack()` 根据杖轴与各截面的相对位置算出共同压面和回松量。换人、换靴或换杖时，先复量接触处，再逐层复看[收步与卸压](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/stride/motion/gap.jpg)。

