# 女法师 P08 · 在 Godot 试走，在 Blender 改版

[原速与逐帧回看](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/p08/review.html) · [版本、同机位和问题](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/p08/README.md) · [工具发布方法](../../../workbench/README.md#panel-skin)

本机双击 [View.command](View.command)。默认连续演示 16.7 秒。可直接按 W 接管，或在这个目录运行以下命令。启动独立人物检视台，不改游戏入口。

```sh
./View.command --manual
./View.command --paving --manual
./View.command --clips
./View.command --fit --manual
./View.command --edit
./View.command --gold
```

依次打开手动、坡阶、原动作分片、练习杖试衣、781 定姿可编辑副本和金工源件。定姿和低握 A01 属于不同阶段。P08 的褶形调整、组装和设色在发布时叠加。打开 781 不会直接显示最后的游戏效果。

| 要看什么 | 操作 |
|---|---|
| 起脚、急停、折返 | W 走，松开收步，Option + W 先迈左脚。Shift 慢跑，Ctrl 快跑。A / D 转弯，Q / E 回身，S 停步收杖，F 提落杖。V 切换连看 |
| 肩、腕和重心 | 驱动模式用 P 比较松手与握杖，U 开关转身和跑姿调整。P 是收起道具的观察模式，没有物理丢杖 |
| 布、发、设色 | B 开关衣片随动，N 切接触，Y 切侧风，H 切发束随动，J 切发束风。M 撤设色，L 轮换参考光、白泥、剪影、侧光和暖光 |
| 看细部 | 左拖绕看，滚轮推拉，右拖平移，R 转台，Tab 隐藏工具栏。空格暂停，回车在驱动与分片之间切换。分片模式上下选片、左右逐帧。倒拖会重置惯性，连续动态请从动作前段看起 |

坡阶样段沿正 Z。直行先上 2.50 m 长、升高 0.29 m 的坡，再经五级各高 60 mm、进深 645 mm 的台阶到平台。可转身下行。网格和足部约束读同一剖面，仅供坡阶检视。

## 修改和复现

默认读取仓库下 `.local/old_sea_characters/dress/p08/delivery/`，本机约 795 MiB。整目录保留。单独运行需要 `player/` 和本仓库的 Godot 动作台。换机器时要移交本机原件或运行包，仓库中的照片和脚本不能还原缺失的上游输入。

1. 用 [Build.command](Build.command) 从未改写的 G10 M4 另存。需 `.local/old_sea_characters/dress/g10/` 下的 `m4/edit.blend`、`m4/papers/` 与 `f5/full.blend`，[R14b](../../studio-finish/FemaleMage-C23-Hair.blend) 及 `.local/old_sea_characters/c23-motion/exports/Hair-M10/`，保留动作层和原库依赖。用 Blender 4.5.3 LTS、Godot 4.5.1、原 char3d Python 环境的 NumPy、SciPy 和 OpenCV。路径可用 BLENDER、GODOT_BIN、PANEL_PYTHON、G10_HOME 覆盖。
2. 不改母版就直接发布。若要改制，`--edit` 把定姿在工作台另存为新工程，保存后将 P08_EDIT 指向新文件。改纸样或拓扑时须同步更新上游纸样及 F5 对应，单独替换编辑网只适用于对应仍成立的改动。金工也可从 [独立母版](master/Goldsmith.blend) 另存，保留 Staff、Fibula、Pendant 三个独立 GLB，设 P08_GOLD 指向它们所在目录。未指定时由 [goldsmith.py](goldsmith.py) 建模。
3. 给一个尚不存在的新目录。下例从同一母版发布并重开。发布时 Blender 禁自动脚本，Godot 压缩时无窗口。用新目录回看 05、转身和低侧后踢，保留旧目录直到决定采用哪一版。

```sh
new="$HOME/OldSea-P08-$(date +%Y%m%d-%H%M%S)"
P08_GOLD="$PWD/master" ./Build.command "$new"
P08_HOME="$new" ./View.command --manual
```

| 目录 | 来源及可改范围 |
|---|---|
| source → export → lining | M4 定姿与纸样、原动作和发束、贴身层。动作轨迹保留。原体不在着装时缩形 |
| layers → fit | [三片清单](layers.json) 由同一个 [panel-skin](../../../workbench/studio/panel_skin.py) 发布。随后在 [定姿坐标](sculpt.py) 改褶峰、折口和织线，更新法线。此处是程序修形 |
| gold → clay → rig | [独立杖](master/Staff.glb)、[肩扣](master/Fibula.glb)、[耳饰](master/Pendant.glb) 和可见坡阶。挂接后保留变形骨、逆绑定、动作、修形和道具表。近身姿态在 Godot 随输入解算 |
| surfaces → player | [提取](relief.py) 七片原高模，再按各自纸样 [烘焙与分色](paint.py)。[压缩](pack.gd) 后连同 body.glb、locks.glb、motion.json、skeleton.json、tailoring.json、Paving.glb、paint 目录及 CREDITS.txt 一起保留 |

动作来源及复用范围见 [原动作库](../../../workbench/library/README.md)。只交本地研究候选。独立 GLB 不含实时动作接续、逐片接触、发束随动和 Godot 材质。游戏分发、其他引擎和场景性能须另核。
