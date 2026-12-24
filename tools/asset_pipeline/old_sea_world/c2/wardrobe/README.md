# 女法师 · C2.5

[穿衣评审](../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/review.html) · [设计与取舍](../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/README.md) · [工作台](../../workbench/README.md)

双击 [View.command](View.command) 在 Godot 里连走一遍。需 Blender 4.5、Godot 4.5 和本库已有的工作台环境。当前机器已有完整交接包，入口沿用动作台，不改游戏默认启动场景。首次恢复缺少的本机包时后台调用 Blender。终端从本目录运行下列命令。

```zsh
./View.command
./View.command --manual
./View.command --clips
./View.command --compare
./View.command --edit
./View.command --edit D07b
```

依次为连走、手动、分片、穿衣前后、工作台打开 D10 新副本、工作台打开指定本机几何版本的新副本。历史工程仅保留于制作机。打开界面后用「分层」开关各件。「试走」中按住 W，Shift 慢跑，Ctrl 快跑，A 或 D 转向，Q 或 E 回身，F 提落杖，V 连看。空格暂停，拖动环视，滚轮缩放。回车切换分片，上下换动作，左右逐帧。B 控制惯性，N 控制避让，Y 给衣片侧风，H 与 J 单独控制发梢和发风。数字 1–4 切背、正、侧和右后。

## 编辑与重裁

[FemaleMage-D10.blend](FemaleMage-D10.blend) 是可交接母件，保存 781 试衣姿势、14 件分层对象、纸样与求解数据、固定线、恢复权重、修形层及衣外发尾形键。先另存。用工作台「制衣」改经向折线或进入手雕，修改支撑片前先处理其依赖。通用的重新铺片会丢掉本版专门设计的经纬分布和自定权重。若要重裁，请改 [atelier.py](atelier.py) 对应款式的轮廓定义，按穿着顺序重新落布。它基于现有 cutting、fitting、tailoring。衣片是造型参考网格，平面没有真实配码与缝份。

```zsh
root="$(cd ../../../../.. && pwd)"
app="$root/.local/blender/Blender.app/Contents/MacOS/Blender"
out="$root/.local/old_sea_characters/dress/recut-$(date +%Y%m%d-%H%M%S)"
bank="$root/.local/old_sea_characters/c23-motion/exports/Hair-M10"
"$app" -b --factory-startup --disable-autoexec --python-exit-code 1 \
  ../studio-finish/FemaleMage-C23-Hair.blend --python atelier.py -- "$out"
"$app" -b --factory-startup --disable-autoexec --python-exit-code 1 \
  "$out/edit.blend" --python publish.py -- "$out/motion" "$bank" --full
../motion/View.command --bundle "$out/motion"
```

重裁从 R14b 开始。只想重新发布现有母件时，第二条 Blender 命令的输入可换为当前目录的 FemaleMage-D10.blend，并选一个未使用的输出目录。保留原件作为落布和造型的权威记录，重裁会重新求解。发布命令在一次性副本中对齐 M10 握点，载入原动作，按原有 14 通道体积恢复和绑定修形发布。生成通用片库、映射、衣片低网、发束与动作清单。单独把 body.glb 拖入其他引擎时，发束包、衣片惯性和碰撞驱动不会自动继承。

- 原件来自 [Studio 身体、既有头模及 R14b 发束](../studio-finish/README.md)，动作与署名沿用 [M10](../motion/README.md) 和包内 CREDITS.txt。未引入外部成衣。
- 本机版本在 `.local/old_sea_characters/dress/versions/<版本>/`。D09b–f 是同一几何的驱动修订，存 wardrobe.gd。D10 的 papers 目录可按 paper.json 将每片规格与对应 NPZ 对上。D00 为独立原件副本。D01d 仅保留当版工程，另附后续 D02 源码供追溯。
- `.local/old_sea_characters/dress/exports/D10/` 中的 body.glb、locks.glb 与 motion.json 必须成套读取。D02–08 只存试穿片段。早期包在当前工作台中会使用现行驱动，原观察以当时留图为准。
