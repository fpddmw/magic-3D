# 旧海 G01–02 的试衣副本

[评审页](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/g02/review.html) · [制作记录](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/g02/README.md) · [工作台](../../../workbench/README.md)

双击 [View.command](View.command) 即可在现有 Godot 动作台比较。走跑连续段单独打开 A 或 B。终端在本目录运行以下对应命令。

```sh
./View.command
./View.command A
./View.command B
./View.command B --manual
./View.command --edit A
./View.command --high B
```

- 双窗左 A 右 B，沿用工作台的父版与现版槽位。两者是并行裁量。上下键选片，空格暂停，左右键逐帧，鼠标拖动和滚轮调机位，R 环视、L 换光、T 改速。双窗的头发动态只在主窗推进。连续对照影片使用两个独立实例按同一时钟采样。
- 单版默认连看，选择「亲手试走」可自行提速和转向。W 前进，Shift 慢跑，Ctrl 快跑。B 切袖角随动，N 切接触。共享动作台的长发快捷键 J 会优先处理风，撤修形对照见评审页。
- `--edit` 由现有工作台读入 m4 的副本，另指定工作项目。服装页按片选择褶层。后袖山留量与松解两层默认停在 0，只在发布副本合成。前发的「G02 · 披片净空」是可撤的发束形态键。原骨和头身未重制。`--high` 直接打开 d5 的定姿高模，编辑前请另存。工作台视图和成片灯光各自独立。
- 本机默认目录为仓库下 `.local/old_sea_characters/dress/g02/`。源体用 [R14b](../../studio-finish/FemaleMage-C23-Hair.blend)。动作来自 `.local/old_sea_characters/c23-motion/exports/Hair-M10/layers.motion.json`。未打包 D10 衣装。动作、底模使用限制随原件。

## 重开和另裁

本机已有可直接查看的副本。换机后准备项目的 Blender 4.5、Godot 4.5、R14b 与完整 Hair-M10 库。若已有本地交接包，解压后将 G02_HOME 指向包含 m4A、m4B 的目录。也可在本目录选择一个未使用的输出目录，恢复原解或重新落布。

```sh
./Build.command "$HOME/G02-replay"
G02_HOME="$HOME/G02-replay" ./View.command
./Build.command "$HOME/G02-cut" --recut
```

[Build.command](Build.command) 按原工作台的制版、Cloth、雕刻、FormRig、动作交换顺序串接。默认读 [solve](solve) 中第三裁原解，检查母版、规格与排布轨迹。更换版型后用 `--recut`。两个开关都拒绝覆盖现有目录。先用 [garment.py](garment.py) 在 781 出 S0、S1，再用 [sculpt.py](sculpt.py) 和 [supports.py](supports.py) 出 S2–4，最后 [fit_motion.py](fit_motion.py) 在新副本挂层和发布。保存后另开禁自动执行的进程发布 44 段动作。求解和浮点导出存在差异，精确追溯以保留的原解与工程为准。
