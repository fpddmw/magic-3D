# 女法师人体 · C2.3 · Studio

<a id="r14"></a>
## R14 · 人体与半束长发，待评

[Godot 打开新旧对照](hair/View.command)　·　[Blender 长发原件](FemaleMage-C23-Hair.blend)　·　[同机位与影片](../../../../../docs/art_assets/evidence/old_sea/world/c2/studio-finish/hair/README.md)

- 双击 `hair/View.command`。默认左 R09，右 R14。可加 `--manual` 直接试走、`--review` 连看、`--clips` 单独看片、`--edit` 进工作台。H 开关随动，J 开关预览侧风，Home 全身。原入口不变。
- `./Edit.command R14` 从本机 R14b 打开工作副本。781 是 05 起点，581 是自然垂臂。保留 R09-05 到第 22 层，依次新增 [23 胸腋](edits/R11.json)、[24 肩颈与腰背](edits/R12.json)、[25 垂臂和 26 持杖](edits/R13.json)。前两份在原控制网以毫米给出逐点位移，最后一份按骨给出角度和帧区间。原三级雕刻随控制网求值。人体仍用 62 关节的 M10 骨架，走跑保持原轨迹。
- 旧发束及导向截面保存在未挂入场景的 `33b · R09 source locks` 收藏中。当前发束是 `Flow_*`，单独的 `OldSea_Locks` 骨架在工作台默认隐藏。要手调骨架，在大纲中显示它。保留两个跟随挂点与骨名，后发五链各四段，前卷两链各三段。若要从原始截面改变发型，改[角色专用造型数据和加工方法](hair/locks.py)后从 R09 重新装配。若直接编辑长发网格，保存工作副本后从该副本发布。两条路径都使用工作台。
- [装配脚本](hair/assemble.py)在 Blender 内执行，只向新目录写入。使用 [M10](../motion/gaits/assemble-M10.json) 的动作层、握点与右手试杆。R13 的待机增量在静息完整保留，在起步、回身和落杖邻近静息处渐变。换了原有待机角度时须同步 R13 供 M10 重建。输出中 `body.glb` 是二级人体、眼部、试杆、体积修正和动作，`locks.glb` 是发束及蒙皮。动作和来源说明随包。运行时由 [Godot](../../../../../game/art_lab/old_sea/motion/locks.gd) 读取身体最终姿势更新发束。GLB 单独导入其他引擎时需要重新连接头胸和二次运动。
- 由仓库根目录执行以下命令可另存。将输入换成 `FemaleMage-C23-Hair.blend` 或编辑副本则跳过形体与长发重建，仅发布运行包。交付时两条路径都已重开，两套导出的 GLB 及 motion.json 一致。

```zsh
src=tools/asset_pipeline/old_sea_world/c2/studio-finish
out=$(mktemp -d)/R14
.local/blender/Blender.app/Contents/MacOS/Blender -b --factory-startup --disable-autoexec \
    --python-exit-code 1 "$src/FemaleMage-C23-R09.blend" --python "$src/hair/assemble.py" -- "$out"
"$src/../motion/View.command" --bundle "$out/Hair-M10" --clips
```

默认使用 `.local/old_sea_characters/c23-motion/exports/Hair-M10`，缺包时新入口可从长发原件或 R09 生成。本机 .blend、影片和 .local 不随普通 Git 同步。迁移携带[清单](../../../../../docs/art_assets/evidence/old_sea/world/c2/studio-finish/hair/records/local.sha256)所列文件，源资产来源延续下文与 [M10](../motion/README.md)。

<a id="r09"></a>
## R09 · 上版体型

[Godot 同步查看](Compare.command) · [独立原件](FemaleMage-C23-R09.blend) · [同机位与影片](../../../../../docs/art_assets/evidence/old_sea/world/c2/studio-finish/r09/README.md)

- 双击 Compare.command，以相同 M10 看片。单独试走用 `./Compare.command --manual`。两版并排时左 R08，右 R09。原试走入口不变。
- 在本目录运行 `./Edit.command R09`，从工作台 [R09-05](../../../../../.local/old_sea_characters/c23-studio/history.html#R09-05/side) 打开副本。保留 R08 原项和编辑层 0–21。第 22 层是[胸前增量](edits/R09.json)。另有[过肩发梢](edits/R09-hair.json)的原生相对形态键「R09 · 右前卷承接」。撤回到原形时，连同五件前卷上的同名键一起归零，或直接开 R08。
- 制作时在 R08 上由工作台加载人体增量。发梢单独按 JSON 的 parts 逐件在 Basis 上新建相对键。只动 index 各点，局部偏移量为 delta 乘各自的 f，毫米转米时反转 Y，形态键值设 1。随模型交接完整 .blend，单独执行 R09.json 会遗漏发梢。
- 迁移需另带上面的原件和影片。运行包位于 `.local/old_sea_characters/c23-motion/exports/R09-M10`。缺包时 Compare.command 从交接件和 [M10 装配记录](../motion/gaits/assemble-M10.json) 调用原工作台重建。动作输入和来源声明沿用 [M10](../motion/README.md)。

## Studio R08 · 父版与旧入口

[在原工作台编辑](Edit.command)　·　[独立 Blender 原件](FemaleMage-C23.blend)　·　[看同机位](../../../../../docs/art_assets/evidence/old_sea/world/c2/studio-finish/index.html)　·　[转动看人体](../../../../../docs/art_assets/evidence/old_sea/world/c2/studio-finish/orbit.html)　·　[逐版取舍](../../../../../docs/art_assets/evidence/old_sea/world/c2/studio-finish/process.md)

这是 [Studio B12](../anatomy/Studio-01b.blend) 的独立派生。身体来源为 [Blender Studio Human Base Meshes 1.4.1](../../workbench/library/README.md#production) 的写实女性，已沿用 B12 的接颈、头部 33b、发束、眉眼、雕刻层、试姿骨架与 05。原件及 [MPFB 的同期人体](../anatomy/MPFB-01b.blend) 不动。灰蓝色画在人体本身，手中是验握用直杆。当前只做人体。

## 使用

- **看形体**　在 macOS 双击 [Edit.command](Edit.command)。它只把版本位置传给[同一工作台](../../workbench/README.md#layers)。有本机版本时从 [R08](../../../../../.local/old_sea_characters/c23-studio/versions/R08/) 打开独立工作副本。没有本机历史时从交接件在 `.local/old_sea_characters/c23-r08-…` 新建副本，不伪造祖先。若原有版本链损坏，启动器会报出错误，避免默默切换来源。每次从快捷方式进入都以 R08 为起点。继续上次修改用工作台首页的「人物工程」。
- **看侧栏**　视口按 N，选右边的「旧海」。中键旋转，滚轮缩放，Shift 加中键平移。分层页看控制网、普通细分、M1 至 M3。进入姿势后在时间轴输入帧号。先存自己的子版再试调。父版取舍已记在[工作台历史](../../../../../.local/old_sea_characters/c23-studio/history.html#R08/front)。
- **只用 Blender**　以 4.5.3 LTS 直接打开 [FemaleMage-C23.blend](FemaleMage-C23.blend)。左上方是 3D 视图。初始画面为第 781 帧，空格播放一圈 6 秒。鼠标移到时间轴，按 Alt P（Mac 上的 Option P）取消预览范围，就能看其他片段。要在原生环境改动，请另存。工作台的区域保护和编辑层开关需通过工作台操作。
- **常用姿势**　581 自然站立，623、710 向两边换重，781 普通待机，835 呼吸，981 握高增加 45 mm，257 和 1057 比较屈膝，381 看转掌，475、505、547 看握杆变化，1215 看抬手。片段间的间隔没有编排动作。完整帧段见[动作记录](../../../../../docs/art_assets/evidence/old_sea/world/c2/studio-finish/records/contact/full.json)。

## 哪些数据属于这位人物

[编辑数据](edits/)只适用于上面的已接颈底网、点序、组和骨名。单位为毫米，X 向人物左，Y 向前，Z 向上。控制网 11,214 点，真实三级 717,698 点。低 A 素顶至地约 1666.78 mm，头高 213.69 mm。固定区是 4,177 个原控制点。不得把她的点号当作另一具身体的参数。

| 父子关系 | 编辑层编号，从 0 开始 | 内容 |
|---|---|---|
| B12 → [R00](edits/R00.json) | 起点 | 头面保护与附件识别 |
| [R01](edits/R01.json) → [R01b](edits/R01b.json) | 0、1 | 肩外缘，上臂前后体积 |
| [R02](edits/R02.json) → [R02b](edits/R02b.json) | 2、3 | 侧胸转肋弓，前腋三级雕刻 |
| [R03](edits/R03.json) → [R03b](edits/R03b.json) | 4、5 | 腰背与髂嵴，腹中线三级雕刻 |
| [R04](edits/R04.json) → [R04b](edits/R04b.json) | 6–8 | 双膝权重，各侧随弯曲压缩 |
| R04b → [R05b](edits/R05b.json) → [R05c](edits/R05c.json) | 9–11 | 肘窝权重与双侧局部角度修形 |
| [R06](edits/R06.json) | 12 | 两侧拇指根蒙皮 |
| [R07](edits/R07.json) → [R07c](edits/R07c.json) | 13–20 | 垂臂与垂指，各分换重、呼吸、高握、抬手四段 |
| [R08](edits/R08.json) | 21 | 右手松开再握的时差与余弯 |

[退修的 R05](edits/R05.json) 从 R04b 派生。[退修的 R07b](edits/R07b.json) 从 R07 派生。两者都不进入 R08。想重看退修版，在相应父版停住，单独追加那一份编辑数据。原因和当时的图见[制作记录](../../../../../docs/art_assets/evidence/old_sea/world/c2/studio-finish/process.md)。

## 从 B12 重放

在仓库根目录使用 zsh 运行。下面只还原保留的几何和动作，作为新工程的单个起点。重放后的版本名、文件时间、窗口和祖先关系与原制作链分开。只看模型无需执行。

```zsh
bench=tools/asset_pipeline/old_sea_world/workbench/studio.command
src=tools/asset_pipeline/old_sea_world/c2
out=".local/old_sea_characters/c23-replay-$(date +%Y%m%d-%H%M%S)-$$"
ops=()
for rev in R00 R01 R01b R02 R02b R03 R03b R04 R04b R05b R05c R06 R07 R07c R08
do
  ops+=(--operations "$src/studio-finish/edits/$rev.json")
done
"$bench" make --source "$src/anatomy/Studio-01b.blend" --skin "S · 01b / 33b" \
    --editable --frame 781 --display top "${ops[@]}" \
    --project "$out" --id R08 --name "女法师 · C2.3 · R08" \
    --aim "按保留顺序从 S B12 恢复 R08" --reference "01b · 05 · S B12" \
    --protect "33b · 源动作 · 头身比 · 左脚支撑" --views front side back --size 728 --samples 8
```

在同一个终端可试第一层肩形的开关。分别打开结果的 `edit.blend`，或用 `"$bench" open "$out/versions/returned"`。

```zsh
"$bench" make --parent "$out/versions/R08" --id shoulder-off --set edit_000=0 --views front side back
"$bench" make --parent "$out/versions/shoulder-off" --id returned --set edit_000=1 --views front side back
```

已在独立进程中对照交接件、保留链重放与第一层关后再开。控制网、各级求值、骨架、权重、附件、动作和 11 个姿势的网格摘要一致。[复读记录](../../../../../docs/art_assets/evidence/old_sea/world/c2/studio-finish/records/reopen.json) 列出比较范围。[版本记录](../../../../../docs/art_assets/evidence/old_sea/world/c2/studio-finish/records/decisions.json) 保存各版来源、输入文件摘要、观察与取舍。直接打开交接文件无链接库，不需下载外部插件。Blender 中仍可见导入历史的弱引用，文件不靠这些路径求值。

角色档案不维护第二套建模代码。不在此运行旧的 C2 生成脚本。后续若有授权，从这个版本另存。`.blend`、影片、`.local` 沿用仓库忽略规则。换机或交 Gate 时见[源件和版本清单](../../../../../docs/art_assets/evidence/old_sea/world/c2/studio-finish/README.md#换机与归档)。
