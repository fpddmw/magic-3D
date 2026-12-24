# 女法师全身试衣 · G03–10

[本机评审](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/g10/review.html) · [制作与复测](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/g10/README.md) · [工作台](../../../workbench/README.md)

双击 [View.command](View.command) 在 Godot 动作台播放。要直接操作、选片、重开可编辑工程或看定姿高模，在本目录分别执行以下命令。

```sh
./View.command --manual
./View.command --clips
./View.command --edit
./View.command --high
```

- W 前进，Shift 慢跑，Ctrl 快跑。A、D 转弯，Q、E 折返，F 提落杖。V 连看，空格暂停，拖动旋转，滚轮缩放，Tab 隐藏面板。B 切衣摆随动，N 切接触，H 切发梢。选片模式用上下切换，左右逐帧，回车切到试走。
- 默认源目录为仓库下 `.local/old_sea_characters/dress/g10/`。高模直接打开 `f5/full.blend`，改前另存。工作台以 `m4/edit.blend` 建新项目，781 帧可分片改褶层。贴衫、腰带、靴和金线在附件中。金线沿这次裁边生成，重裁后需重建。开袖的三个待命层在发布时使用。
- 试走读 `m5/motion/` 全目录。m4 保存发布前工程和未转移肘部修形的对照。m5 只追加贴袖修形，仍用 m4 编辑。动画与网格在 body.glb，发束在 locks.glb，驱动参数在 motion.json。三者与动作台的衣片支撑一起构成这次实机结果。单独导入 GLB 缺少运行时随动及碰撞。沿用 R14b、Hair-M10 和 G02 的来源说明及许可边界。

## 从保留的落布结果重建

使用 Blender 4.5，复用原[人物工作台](../../../workbench/README.md)依赖、[R14b](../../studio-finish/FemaleMage-C23-Hair.blend) 与本机 `.local/old_sea_characters/c23-motion/exports/Hair-M10/layers.motion.json`。默认读同级 g02 的 p3A、p3B、d5A、d5B。若缺失，脚本从 [G02 纸样与原解](../g02/) 在新目录内重建。可用 G02_HOME 指向其他包含这四版的目录。

```sh
out="$HOME/OldSea-G10-$(date +%Y%m%d-%H%M%S)"
./Build.command "$out"
G10_HOME="$out" ./View.command
```

[Build.command](Build.command) 只写新目录。默认用 [solve](solve/) 中保留的五份曲线、裁片、缝合、开口与未经修形的物理解恢复 S0、S1。加第二参数 `--recut` 从头落布，布解可能浮动。纸样环境参考工作台的 paper-setup。

1. [draft.py](draft.py) 起裁和分层解布，保留纸样 SVG、S0 OBJ、原解和解算条件。[atelier.py](atelier.py) 引入原方案的 B 前斜披、A 右袖和必要承托件。
2. [pleats.py](pleats.py) 逐片保留 S1–4。雕刻在定姿下用多分辨率表面位移，转移到同一裁片。前披和右袖读 G02 的成形层，原高模仍在 G02。
3. [finish.py](finish.py) 生成贴衫、束腰、护腕、靴和织边。last 保留加织边前，full 保留装配后。
4. [motion.py](motion.py) 还原工作台褶层和绑骨，发布游戏面、纸样 UV、折边、接触轮廓与 44 段原动作。[lining.py](lining.py) 把内衣所依附的身体修形一次性投到贴袖，用原权重曲线和相同时间轴。Godot 侧只在[旧海动作台](../../../../../../game/art_lab/old_sea/motion/wardrobe.gd)读带外廓的支撑数据。旧包不要求这份字段。
