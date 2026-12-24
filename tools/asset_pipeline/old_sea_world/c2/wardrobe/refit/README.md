# 旧海之下 · 衣发重新试穿

[女法师试穿影像](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/refit/index.html) · [试穿记录](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/refit/README.md) · [共用工作台与独立试件](../../../workbench/dynamics/README.md) · [Godot 试衣间](../../../../../../game/art_lab/old_sea/refit/Refit.tscn)

## 在本机试穿

访达双击 [View.command](View.command)。初始为手动 05 待机。先按 `3` 看后发，按 `J` 让一阵风穿过角色。停稳后按 `8` 看全身，`Y` 切持续风，再按一次反向，第三次撤去。按 `V` 连看一段走跑。可在运动中改变风向。

| 操作 | 作用 |
|---|---|
| `W`、`Shift + W`、`Ctrl + W`、`S` | 走、慢跑、快跑、收步 |
| `A D`、`Q E`、`F`、`V` | 转弯、回身、提落杖、手动与连看 |
| `J`、`Shift + J`、`Y`、`K` | 正反两向局部风、均匀风、开关空气。关空气仍有重力、接触与惯性。静风中奔跑仍有空气阻力 |
| `1–8` | 正面肩袖、正面全身、后发、肩扣、开袖、发束、低角度、背面全身。菜单还有持杖侧等机位 |
| 左拖、右拖、滚轮、`Z`、`O`、`Tab` | 转看、平移、缩放、切跟随、投影、收起界面 |
| 空格、`→`、`T`、`Enter`、`↑ ↓` | 暂停、步进、调速、切到片段或试走、分片时换动作。手动从原始 30 Hz 动作采样，两次受力更新合成一次逐帧前进 |
| `L`、`M`、`X` | 换光、素面、撤金线和浮雕。左上菜单还能撤整扣、关法线及逐件显隐 |
| `B`、`H` | 显示原始绑定或当前动态面、发束。后台仍继续求解 |
| `N`、`Shift + N` | 撤销或恢复层间接触、在当前姿势重新放置。主动让布互穿后重新开接触可能无法完全解开 |

`./View.command --review` 从连看开始，`./View.command --clips` 看片段。手动与连看使用同一条动作输入路径。拖回时标、重选分片、重新放置会打断原有历史。换光、换机位、隐藏和改变风向保持当前状态。持续风沿世界 X 轴，局部风发出后独立穿过发出时的位置。没有给角色常驻假风。

## 工程与换装

- [fitted.json](fitted.json) 描述本次试穿，引用 [cuts](cuts/) 里的十二份纸样及其成形面。保留 [first.json](first.json) 的初次装配作比对。`fitting_basis` 用于把原造型还原至试穿坐标，播放期间不查这个表。
- [Edit.command](Edit.command) 在 Blender 4.5 打开受力面、造型面和引导线。在「旧海 → F4–F5 · 受力面与试穿」改材料、挂点和摩擦后另存。默认打开本次试穿，也可传入其他已发布的包目录。造型变化回 [F1–F3](../../../workbench/README.md#wardrobe) 另存。
- 单纯隐藏仍保留接触。真正脱下时，给清单副本加 `withdraw`，列入需要撤下的纸样键，重新运行 `dynamics fit`。挂件、支撑和接缝也应随装配复核。换款时回到新款的纸样及成形面，核对支点、松量、碰撞体和显示映射。试衣间使用专为旧肩部制作的图集，其他款式可在通用工作台打开。
- 本次成品是独立的运行包，内有角色与衣片的 `body.glb`、独立发束 `locks.glb`、动作和绑定清单 `motion.json` 以及 `dynamics.f32`。原件保留。换装按试穿包发布，没有做游戏内随时换装界面。单独导出 GLB 不会自动带走动力学库和 Godot 材质。

## 另存重建

下列命令从本目录执行。工作台用到的工具版本、原生库与开源件见[构建说明](../../../workbench/dynamics/README.md)。本机已有原料时，`Build.command` 可直接运行。目标必须是尚不存在的新路径，完成后打印两个入口。

```zsh
export REFIT_HOME="$HOME/OldSea-Fitting-$(date +%Y%m%d-%H%M%S)"
./Build.command "$REFIT_HOME"
./View.command --review
./Edit.command
```

- 默认使用 `.local/old_sea_characters/dress/fibula` 中的 `actors/Fit05/{body.glb,motion.json,locks.glb}` 和 `palettes/Tint06/{Ground.bc7,Woven.bc7,Mask.bc7,atlas.json}`。可设 `FIBULA_HOME`。这些大文件未放入本目录。缺失时按[上游装配说明](../fibula/README.md#另存复做)恢复本地母版。
- `REFIT_HOME` 切换成套目录。`REFIT_PACKAGE` 单独切换动作包。`REFIT_PALETTE` 指向相配的图集目录。已另存的试穿可以在命令行用 `REFIT_PACKAGE="/绝对路径/fit" ./View.command` 打开。通过通用入口 `../../../workbench/studio.command motion /绝对路径/fit` 也能只看造型和运动。
- 单独重建库可运行 `../../../workbench/studio.command dynamics build`。换机器、Godot 版本、架构或更新原生源码后需重新构建。`GODOT_BIN`、`PANEL_PYTHON` 和 `BLENDER` 可指定工具路径。默认场景保持原样。
