# 旧海之下 · 女法师左肩与开袖

[第三次看样](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/fibula/index.html)　·　[实物与取舍](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/fibula/README.md)　·　[演进](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/fibula/history.md)　·　[工作分解表](../../../../../../docs/art_assets/v2/old_sea_character_wbs.csv)

本目录是 S3 上的局部制作源。复用[工作台](../../../workbench/README.md)的角色工程、衣片、逐片减面、骨网与动作包。只把本次的造型和受光装到[独立检视场景](../../../../../../game/art_lab/old_sea/fibula/Shoulder.tscn)。不需要修改默认入口或把大文件放入 Godot 资源目录。

## 打开

本机在访达双击 [View.command](View.command)。下列命令从本目录运行。

```zsh
./View.command
./View.command --manual
./View.command --msaa4
./View.command --compare --msaa4
./Edit.command C07
./Edit.command D07
```

- 默认从 A01 连续走跑，单人 2× MSAA 加 FXAA。`--msaa4` 使用近景送评的 4× 采样。`--manual` 从手动开始。`--clips` 按片段播放。`--compare` 放在首个参数，左侧为 S3，右侧为局部成品，按原片段同步。在连看模式比完整动作请用[实机同步双画面](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/fibula/film/pair.mp4)。
- 左拖转看，右拖平移，滚轮推进。`1–8` 选正面肩袖、正面全身、后发、肩扣、开袖、发束、低看袖角、背面全身。另四个角度在机位菜单。`Z` 切跟随，`O` 切投影，`Tab` 收起界面。
- `V` 在连看和手动间切换。`W` 前进，`Shift` 慢跑，`Ctrl` 快跑。`A / D` 转弯，`Q / E` 回身，`S` 收步，`F` 提落杖。空格暂停，右箭头逐帧，`T` 换速。`Enter` 切动作分片与试走，分片时上下箭头换片，`C` 在有对照包时切换并排。
- `L` 按暖天光、正光、侧光、逆光切换。`X` 撤金线和浮雕并留扣座，`M` 看白模。撤整扣、关法线、发束与逐衣片在菜单。只改显示时继续保留衣片承托。`B` 和 `H` 切衣摆与发梢随动，会重置相应状态。比较动态请从同一初态顺放。
- [Edit.command](Edit.command) 调 `studio.command open`，将 `bench/<版号>/edit.blend` 在工作目录的 `work/` 下另存。请在副本修改并保存。默认 C07。D07 是独立游戏面，不能在 D07 上改完再让 C07 继承。关自动脚本、重开 781，确认 `03 · 05` 下面的局部对象。

## 另存复做

依赖[上次运动白模](../stride/README.md#恢复副本)的 `edits/20-sweep/edit.blend`、`20-sweep/*.npz` 及 `motion/live-S3/` 整个动作包。另需仓库现有工作台、Blender 4.5.3、带 NumPy 和 SciPy 的 Python 3.11、C++17 编译器及 Godot 4.5.1。默认从仓库 `.local/blender`、`.local/char3d/venv`、`.local/godot` 取用。可分别设 `BLENDER`、`PANEL_PYTHON`、`GODOT_BIN`。脚本按本机 macOS 与 zsh 环境使用。复做不下载新资产。

```zsh
export STRIDE_HOME="$PWD/../../../../../../.local/old_sea_characters/dress/stride"
export FIBULA_HOME="$HOME/OldSea-Shoulder-$(date +%Y%m%d-%H%M%S)"
./Build.command "$FIBULA_HOME"
./View.command --msaa4
./Edit.command C07
```

[Build.command](Build.command) 只写新目录。不传参数时另起带时间的目录，结束会输出对应的查看命令。`FIBULA_HOME` 选看样与编辑的目录，约定的本机交件为 `.local/old_sea_characters/dress/fibula/`。另存路径要作为第一个参数明确传给 Build。

**只重雕前披等布面**　可用 `./Build.command "$next" "$edited"`，`next` 指向新目录，`edited` 指向已保存的 C07 工作台副本。保留 781、五片主体的点序、三角形与纸样对应。从实际工程取出形变后的点，再用原选点和开边重建游戏面与烘焙。回折贴合改过的外边。切线仅在位置、面序、法线、UV 逐字节不变时沿用，否则重取。副本中的折边、扣和发束是观察与雕刻对象，自动复做只读五张布面。大改接缝或发束贴合应回到相应造型源重做，重新检视。不得将此入口用于换拓扑、挪挂点或导入另一套底模。

**改造型来源**　按纸样、受力、折返、发束分开。先用工作台比较撤项前后的白泥，再跑取面。`transfer/` 保存 D07 每片在高模的原始点号、游戏三角形、平面点、MikkTSpace 基与指纹。若换过纸样或折叠关系，应在新的制作版本运行 `reduction.py` 的无 `--reuse` 分支，重新确认所有边。不要覆盖已交付的对应。

| 一步 | 直接入口与作用 |
|---|---|
| 取母版 | [take.py](take.py) 与 [comb.py](comb.py) 读取 05 的实际 S3、原发圈和随动骨。核上次工程、角色、原始解、S2 与 S3。衣片采用人物左为 +X、上为 +Y、前为 +Z，毫米。原 Blender 与 glTF 的骨空间各自保留 |
| 高模 | [loft.py](loft.py) 调 [tension.py](tension.py)、[weft.py](weft.py)、[selvage.py](selvage.py) 和 [clasp.py](clasp.py)。[tresses.py](tresses.py) 和 [tendril.py](tendril.py) 处理发束。通过 [dress.py](dress.py) 在原工程副本增加 03 集合。纸样控制片保留在原位置 |
| 取面 | [reduction.py](reduction.py) 用工作台 F3 的 `wardrobe.reduce_patch` 取样，按原纸样在片内约束三角化，保存原点对应及受保护的开边。[imprint.py](imprint.py) 传递几何、回折、发圈与分片 UV。[tangent.py](tangent.py) 取游戏面切线 |
| 烘焙 | [bake.py](bake.py) 按岛加载 [relief.cpp](relief.cpp)、[paint.cpp](paint.cpp) 和 [strokes.py](strokes.py)。高低面在同一纸样坐标求值，另一片靠近也不会被取到。[mill.gd](mill.gd) 离线写 PNG 与含 mip 的 BC7，图集一共六个独立区域 |
| 试穿 | [mount.py](mount.py) 在 `panel_skin.Bundle` 副本上装五张布、卷口和左肩扣，更新同一副发架的显示束。保留原动作、人体修形及临时布骨。对照后从 [shoulder.gd](../../../../../../game/art_lab/old_sea/fibula/shoulder.gd) 进入既有动作台 |
| 实机 | [atelier.gd](../../../../../../game/art_lab/old_sea/fibula/atelier.gd) 在试衣间统一换光和逐件显隐。[linen.gdshader](../../../../../../game/art_lab/old_sea/fibula/linen.gdshader) 分布面、卷口、铜座、日轮。[tress.gdshader](../../../../../../game/art_lab/old_sea/fibula/tress.gdshader) 沿束转光。实际衣发运动沿用 S3，与镜头、颜色和显隐无关 |

## 取件边界

单看局部需要 `actors/Fit05/` 整个动作包与 `palettes/Tint06/` 的 `atlas.json`、`Ground.bc7`、`Woven.bc7`、`Mask.bc7`。并排还需 S3 动作包。另存重做时须成套取用新副本。原交件的 `chart=D06` 记录首次烘焙来源，D07 仅换了一组发卷。另存重烘按新版本写 `D07`。不混用跨副本的贴图和清单。

`body.glb` 内的布还需试衣台推进支点。发架另在 `locks.glb`，受光、材质、逐件撤项在 Godot。只导入其中一份不能复现整件。高模与游戏面的 781 样衣也不承担实时播放。保留[动作与原件署名](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/fibula/CREDITS.txt)。这里只交局部试穿，没有做正式整装、换装与场景集成。
