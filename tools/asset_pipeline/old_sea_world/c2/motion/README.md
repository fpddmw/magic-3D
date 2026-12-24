# 女法师 · C2.3 人体动作源件

[看成片](../../../../../docs/art_assets/evidence/old_sea/world/c2/motion/index.html) · [亲手试走](View.command) · [在工作台编辑](Edit.command) · [制作过程](../../../../../docs/art_assets/evidence/old_sea/world/c2/motion/process.md) · [通用操作](../../workbench/README.md#motion)

**当前 M10，保留 M09 跑姿与 M04 持杖对照。** 双击 View.command 进入 Godot，自动连看待机、走路、慢跑、快跑、转向、减速和收步，无需 Blender 或本机版本柜。双击 Edit.command 用 Blender 重开 M10 工作副本，默认显示一级和 B02 快跑第 12 帧。两者都调用现有工作台。项目默认场景和原版不变。macOS 上优先查项目本机工具链，也可设置 `GODOT_BIN` 和 `BLENDER` 指向可执行文件。本批实际用 Godot 4.5.1 和 Blender 4.5.3。

[M10 正后方跑姿对照](../../../../../docs/art_assets/evidence/old_sea/world/c2/motion/index.html#stride) · [M10 操作与修订记录](../../../../../docs/art_assets/evidence/old_sea/world/c2/motion/gaits/stride/README.md) · [M09 操作和交接](../../../../../docs/art_assets/evidence/old_sea/world/c2/motion/gaits/README.md) · [M04 对照](../../../../../docs/art_assets/evidence/old_sea/world/c2/motion/index.html#arm) · [有行程的动作与转弯](../../../../../game/art_lab/old_sea/motion/gait_walk.gd)

本机运行 `./View.command --compare-m09` 直接从背后并排看 B02，左 M09，右 M10。按 ↑ 切 B01。用 `./View.command --m09` 单看原版，`./Edit.command M09` 重开父版。

在本目录运行 `./View.command --manual` 自己走，`--clips` 看片，`--compare-m04` 对照前 12 条同名片。`./View.command --m04` 单独启动原来的步行版，`./Edit.command M04` 重开原编辑副本。M04 没有 B 组，仅在 A 组对照动作。Godot 的默认项目场景不变。

需要单看体型变化时，双击[同一 M10 的 R08 / R09 对照](../studio-finish/Compare.command)。原 M10 试走包与旧动作对照保持原样。

<a id="build-gaits"></a>
## 走跑与持杖 · M05 至 M10

[新挂点](gaits/grip.json)沿用 R08 第 781 帧，同一根杆向下换握约 79 mm，持点固定。每一版的 JSON 都含完整动作与可编辑层，装配时只选一版。各版在 Blender 中由 [Edit.command](Edit.command) 的参数选择。

| 另存版本 | 可以回看的改动 |
|---|---|
| [M05](gaits/M05.motion.json) | 站走跑的肩肘腕与持杆分姿，保留过度屈膝和夹臂 |
| [M06](gaits/M06.motion.json) | 连续走、慢跑、快跑，修后腿折叠与空手松握 |
| [M07](gaits/M07.motion.json) | 两侧起停、双向换速、行进中弯道与折返，保留左指擦髋的版本 |
| [M08](gaits/M08.motion.json) | 左转时内侧肘部让位，保留弯道首尾和支撑 |
| [M09](gaits/M09.motion.json) | 快跑的落脚和蹬出，连带修订换速与急停。保留原片和向外收膝的对照 |
| [M10](gaits/M10.motion.json) | 重新设计两侧收膝、脚跟回程和屈膝时的轴向转动。弯道保留让位前的动作层。当前 [Godot 包](../../../../../game/art_lab/old_sea/motion/gaits/)从此版重建 |

本目录下可直接按下面的命令复作。用 [assemble-M10.json](gaits/assemble-M10.json) 中的握点、片库和初始姿势。要求保留全套修形，交接件随附 [角色和动作署名](../../../../../game/art_lab/old_sea/motion/gaits/CREDITS.txt)。制作优先用原生编辑件。单独把 GLB 导回 Blender 时，在身体的形态键中把 `Volume_*` 滑杆最小值设为 −1，避免切换片段后负值被截掉。原有 `Bend_*` 不动。

```zsh
bench=../../workbench/studio.command
out=$(mktemp -d "${TMPDIR:-/tmp}/old-sea-gaits.XXXXXXXX")
"$bench" make --source ../studio-finish/FemaleMage-C23.blend --editable --frame 781 \
  --operations gaits/assemble-M10.json --name "女法师 · M10" --display 2 \
  --motion-package "$out/m10" --motion-volume 14
./View.command --bundle "$out/m10"
```

### M09 本机对照

原版沿用 [assemble.json](gaits/assemble.json)。本机已在版本柜的 exports/M09 原样保留旧 Godot 包。迁机后若该目录缺失，可从本目录按下列命令重建。当前试走不依赖它。

```zsh
archive=../../../../../.local/old_sea_characters/c23-motion/exports
mkdir -p "$archive"
../../workbench/studio.command make --source ../studio-finish/FemaleMage-C23.blend \
  --editable --frame 781 --operations gaits/assemble.json --name "女法师 · M09" \
  --display 2 --motion-package "$archive/M09" --motion-volume 14
./View.command --compare-m09
```

## 原版 M04 归档

- [R08 母版](../studio-finish/FemaleMage-C23.blend)只读。[entry.json](entry.json)是从第 781 帧分离 05 和挂接试杆的操作。[grip.json](grip.json)只做挂接。挂杆按真实杆轴与挂点保留实位，原显隐通道留在源副本。
- [Mage.motion.json](Mage.motion.json)是 M04 的 12 条动作和可再编辑的修订层，保留静止骨架标识、原速、基片、旋转与平移修订、支撑、事件和挂点。[assemble.json](assemble.json)从同一帧恢复。不能把同架库直接套用到不同骨架。
- 本机 [c23-motion](../../../../../.local/old_sea_characters/c23-motion/history.html) 保留每次独立的原生工程。没有本机版本时，编辑入口从 R08 和对应动作层重建到单独工程。新工程能继续编辑，完整版本柜的父子关系、时间和旧备注仍依赖原档。
- Godot [运行目录](../../../../../game/art_lab/old_sea/motion/mage/)只需 [body.glb](../../../../../game/art_lab/old_sea/motion/mage/body.glb)、[motion.json](../../../../../game/art_lab/old_sea/motion/mage/motion.json) 和[署名](../../../../../game/art_lab/old_sea/motion/mage/CREDITS.txt)。`.gdignore` 避免编辑器二次导入，检视场直接读对应的本地文件，校验 SHA-256。当前未做 PCK 发布或 UE 适配。导出目录内的 `layers.motion.json` 和随附的 Mage.motion.json 对应，不另存同一份到游戏。
- [本机证据](../../../../../docs/art_assets/evidence/old_sea/world/c2/motion/movie/)是 mp4。仓库原有忽略规则排除录屏、Blender 文件和 `.local`。移机时除代码与 JSON，还要另带源 blend 和影片。只看 Godot 不需要这两类文件。交接人需带上署名和开源资料。未做 Git 写入。

## 看父版和改一处

在本目录运行 `./Edit.command M03` 可打开旧版。M00、M01、M01b、M01c、M02 至 M10 和 free 均可选。进入「造型 → 动作」选片。先看节奏、关键事件和接触，再到「手脚」改动作。要看前后差异，先把对应层权重降为 0，复原时回到 1。要保存修改，在「版本」另存子版。切换动作时先将原生曲线收成一层，或明确放弃。M04 在交接页填 16 个保持体积通道，M09 和 M10 填 14 个，切换到二级后交到新目录。

| 副本 | 用途 |
|---|---|
| [M00](studies/M00.motion.json) | 从 05 静息开始，根与髋分开 |
| [M01](studies/M01.motion.json) · [空手装配](free.json) | 持杆分姿与[放松手](studies/free.motion.json)。空手只作剪影比较 |
| [M01b](studies/M01b.motion.json) · [M01c](studies/M01c.motion.json) | 打开右肘，左手回摆让开大腿 |
| [M02](studies/M02.motion.json) | 从阶梯姿势进入连续步态，核脚底和换重 |
| [M03](studies/M03.motion.json) | 叠加躯干、左臂和肩带时差，保留原 A03 第 10 帧的短时自交 |
| [M04](Mage.motion.json) | 右腕、肘和整杆。试走控制与交接修订在母片外 |

## 在新目录重建 M04

在本目录运行。只做生成操作，不写回原版。

```zsh
bench=../../workbench/studio.command
base=../studio-finish/FemaleMage-C23.blend
out=$(mktemp -d "${TMPDIR:-/tmp}/old-sea-motion.XXXXXXXX")
"$bench" make --source "$base" --editable --frame 781 --operations assemble.json \
  --name "女法师 · 动作 A" --display 2 --motion-package "$out/a" --motion-volume 16
"$bench" motion "$out/a"
```

需要复查肘内侧时，在同一终端继续。两个结果各记录二级第 9、10、11 帧。第一个可见自交，第二个保留原脚印并修订肩腕。检查细分级、片名和装配件应一致。

```zsh
"$bench" make --source "$base" --editable --frame 781 --operations grip.json \
  --operations studies/M03.motion.json --operations elbow.json --display 2 \
  --motion-fit "$out/before.json" --motion-self skin --sample-frames 9:11
"$bench" make --source "$base" --editable --frame 781 --operations assemble.json \
  --operations elbow.json --display 2 --motion-fit "$out/after.json" \
  --motion-self skin --sample-frames 9:11
```

[M04 试走控制](../../../../../game/art_lab/old_sea/motion/whitebody_walk.gd)按 A 组事件名和编号选支撑、起步与转向。[过渡](../../../../../game/art_lab/old_sea/motion/pose_transition.gd)保存当前根、髋、上身局部位移、足部与形态差值，先对齐新片再衰减。外部位移只由 Actor 的场地变换承接。切换角色或重做动作范围后，需要重新导出体积修形并复核事件，不能把这 16 条近似用于任意姿势。导出与游戏资产的差别、已知限制见[复核记录](../../../../../docs/art_assets/evidence/old_sea/world/c2/motion/process.md#measurement)。

## 来源

[工作台开源资料](../../workbench/library/README.md#motion) · [原始参考帧段](../../../../../docs/art_assets/evidence/old_sea/world/c2/motion/records/references.json)。人物保留原 R08 的 Blender Studio、MPFB 2 和本工程造型。ACCAD Female 1 用于时序、支撑和转向。UAL 用于通用层适配试验。移动片段另作肩髋、末步、手指与持杖设计。发布派生包时保留工作台生成的动作署名，并附本批人体与头部说明。
