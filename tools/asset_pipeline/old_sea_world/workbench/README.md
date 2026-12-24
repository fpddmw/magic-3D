# 旧海之下 · Blender 造型工作台

[工作台规格](../../../../docs/art_assets/v2/old_sea_workbench.md) · [界面实拍、复查与边界](../../../../docs/art_assets/evidence/old_sea/world/workbench/studio/README.md) · [来源、许可和重建](library/README.md) · [人物生产另册](../../../../docs/art_assets/v2/old_sea_character_production.md)

**本机直接试**　[GNM 双版测量](../../../../.local/old_sea_workbench/studies/bench-gnm/inspections/01-link/studio/desk.html#measure) · [MPFB 单笔开关](../../../../.local/old_sea_workbench/studies/bench-mpfb/inspections/05-on/studio/desk.html#brush) · [逐帧转台](../../../../.local/old_sea_workbench/studies/bench-gnm/inspections/02-draw/studio/desk.html#lights) · [版本关系](../../../../.local/old_sea_workbench/studies/bench-gnm/history.html#02-draw/other)。`.local` 留本机，干净检出可直接[新建和复作](#native-cli)。

**[分层整身与制衣](#layers)、[原全身工具](#body)和静态头部共用一个入口。** [侧栏与同机位实拍](../../../../docs/art_assets/evidence/old_sea/world/workbench/production/index.html) · [原全身试件](../../../../docs/art_assets/evidence/old_sea/world/workbench/body/index.html) · [头身来源辨认](../../../../docs/art_assets/evidence/old_sea/world/workbench/body/README.md#identity)。新建使用库内公共头身，工作台不自动装配人物母版。

**静态头部。** Blender 侧栏和命令行共用底网、形变、附件、标点、相机与版本。MPFB 和 GNM 都可直接编辑。两者各有 16 个共用控制、2 个来源控制、分区工具与任意局部笔触。需要新的局部形态时，直接拾点或雕刻。C1 只用于[复查旧档](#version-cli)。未为任何人物选底、设定五官或作出审美判断。

**[动画工作台](#motion)** 使用同一个整身工作区、原生动作编辑器和版本柜。[独立试件](Motion.command) · [六项实拍与复作](../../../../docs/art_assets/evidence/old_sea/world/workbench/motion/README.md) · [来源](library/README.md#motion)。

**[整装工艺 F6–F10](#finish)**　多分辨率、烘焙、织边、材料和独立试件检视。

## 从这里开始

在 macOS 双击 [studio.command](studio.command)。使用仓库本地 Blender 4.5，找不到时查找 `/Applications/Blender.app`，也可以设置 `BLENDER` 指向 4.5 可执行文件。只在本次 Blender 进程注册工具，不写启动文件和用户首选项。只有外部纸样的读取和重裁需要[单独的本机环境](library/README.md#production)。本机已备好，换机后先在工作台目录运行 `./studio.command paper-setup`。日常造型、已存工程和复查页可离线使用。

首页默认在 **工具试件**。选「头部造型」可按 `1` 选 MPFB、`2` 选 GNM。选「全身造型」可按 `3` 开通用人体、`4` 开裁片与动作。这四个数字也能在首页直接按。`O` 打开指定工程，回车继续本分类上次明确打开或保存的版本。工具复查和旧样本只打开已有本机页面或视频。**人物工程** 需要主动切换后另取工程名，新稿从原生底网开始。只想看效果时不必新建。

<a id="layers"></a>
### 分层整身与制衣

首页点 **全身造型**。`5` 和 `6` 取 Blender Studio 写实女、男底网，保留原生三级雕刻及双眼。`7` 从 hm08 的皮肤和临时绑定新建两级空白雕刻。`8` 选择已经做好姿态和蒙皮的外部 `.blend`，勾选分层另开。`9` 从「工具试件」直接试穿，起点是通用头身、直杆与三组试片。载入后按 `N` 展开「旧海」。要改 19 个比例通道先从 `3` 或 `4` 开始，存出独立副本再转分层。分层之后以那一刻的网格为基准。

1. **分层**　点控制网、M1–M3 或同级普通细分看真实求值面。中间级供检查，低网和最高层可以编辑。在分区、椭球、点选中设范围，可记录为固定选区并保护。先存起点，再雕刻副本，保留点序，收回后单独按层归零。手雕在静止面进行。切换到动作后复核。
2. **变形**　校骨轴、调权重、给已有的姿态骨加一段增量。关节修形在「分层」选低网，通过实际骨的局部角度驱动。工作台只管临时姿态的编辑和复查。正式绑定和导出单独安排。
3. **接合**　从未改动的身体起点做。选择上段原工程、对象名、上下环高度和预留距离。眼球等附件跟随上段另列，原有眼球要明确撤下。检查环、桥面、过渡区、侧后和原雕刻。换接口从原版再开，点号保护在接完之后做。
4. **制衣**　点「展开平面」看边号。要改下摆先撤下依赖它的前覆。先另存，再退回包覆修改布片、别针、松量和缝线，原帧落布后添加定向褶或手雕。手雕作用于该帧，收回时逆算至静止网格。纸样和支撑层变化都需重算。隐藏已装配衣层仍会查交面，撤下才移出装配。
5. **对照与版本**　中键旋转，拖时间轴，按帧段检查。单帧、`1:31` 或 `1,6:16:2,31` 均可。附带的复查页可离线查看交面、参考帧和 Blender 原图。大网格先看少量关键帧。版本页按工程另存。请从启动器选择版本，所有实际网格、雕刻和动作均需 `edit.blend`。不要只复制 `study.json`。

#### 复作示例

在工作台目录运行。`root` 指向一个新工程目录。`--project` 建起点，`--parent` 追加子版，独立试调只用 `--out`。`--operations` 可重复，JSON 内的相对路径从该文件所在目录解析。

```zsh
root="../../../../.local/old_sea_workbench/studies/try-$(date +%Y%m%d-%H%M%S)"
ops="../../../../docs/art_assets/evidence/old_sea/world/workbench/production/inputs"
./studio.command make --base studio --variant female --display top --project "$root/shape" --id original --views knee spine shoulder
./studio.command make --parent "$root/shape/versions/original" --id smooth --display plain --views knee spine shoulder
./studio.command make --parent "$root/shape/versions/original" --id shoulder --operations "$ops/touch.json" --views shoulder
./studio.command make --parent "$root/shape/versions/shoulder" --id off --set edit_0=0 --views shoulder
./studio.command make --base body --editable --pose probe --frame 6 --show guide rod --operations recipes/fixtures/unmount.json --project "$root/test" --id start
./studio.command make --parent "$root/test/versions/start" --id fit --operations recipes/fixtures/sew.json
./studio.command inspect "$root/test/versions/fit" --sample-frames 1:31 --views palm hem --lights reference --out "$root/look"
./studio.command open "$root/test/versions/fit"
```

第二组试穿从 `--base studio --display 1` 存一个起点。子版用 [settle.json](recipes/fixtures/settle.json) 在 M1 求形，`--display top` 在本次操作之后切到 M3。再开子版用 [folds.json](recipes/fixtures/folds.json) 收褶。上游外部工程用 `make --editable --source 文件.blend --skin 身体对象名` 另存。只有一个带 Multires 的身体可省略对象名。旧 hm08 通过 `make --base body --editable --levels 2` 加入新级。已登记旧工程从工作副本转入，保留原参数树。

| 共用操作 | 输入与界限 |
|---|---|
| 形体与保护 | 造型坐标为毫米，X 向角色左、Y 向前、Z 向上。`mask` 取中心和半径、组名，或给控制网 `indices` 和 `topology`。`fixed` 将选区固定在网格，`hard` 默认保护所有受影响的点。`lock`、`unlock` 影响以后的笔触。`move / rotate / scale / plane / relax / inflate / delta` 复用原笔刷。`level` 取 0 或 `top`。`weight` 用从 0 开始的图层编号。见[保护及高层笔触](../../../../docs/art_assets/evidence/old_sea/world/workbench/production/inputs/touch.json) |
| 接口 | [异网](../../../../docs/art_assets/evidence/old_sea/world/workbench/production/inputs/join.json)和[同网](../../../../docs/art_assets/evidence/old_sea/world/workbench/production/inputs/same.json)分别读取文件旁的 `donor/edit.blend`。见[从空目录重做两次接合](../../../../docs/art_assets/evidence/old_sea/world/workbench/production/README.md#join-replay)。也可传带拓扑的显式 `ring`。无开放边、单一颈环、接合层级对应才适用。换头不自动给新脸绑定表情 |
| 姿态 | `joint` 用骨架空间头尾增量和滚转度数。`weights` 取 `from/to` 和 `amount`，或区域平滑、同点序显式替换。`pose` 的 `frames` 含首尾帧，姿态增量为骨局部 Blender XYZ 旋转向量度数、平移毫米，给 `envelope` 或每帧六个数的 `samples`。只支持已有逐帧键、单动作、无约束四元数骨。原动作无键的间隙不能跨越。[关节修形例](../../../../docs/art_assets/evidence/old_sea/world/workbench/production/inputs/response.json)在 Multires 与骨架间加原生节点，驱动取局部 XYZ 欧拉角，避开跨 ±180° 的区间 |
| 裁片与布面 | [下摆纸样](recipes/fixtures/hem.json)、[前覆](recipes/fixtures/flap.json)、[袖](recipes/fixtures/sleeve.json)及[编辑顺序](recipes/fixtures/dress.json)。`cut` 可直接读 GarmentCode JSON。`pin / unpin / adjust / unpick / stitch / recut` 改裁片。`sew / refit` 取碰撞层 `support` 与解算设置。`fold` 取平面 `panel` + `path` 或三维线，`curved` 保持切向，平面笔触可用 `smooth`。`tailor` 手修，`cloth_weight` 调层。`release` 退回包覆，`remove:true` 才移出片组。`visible` 只切显示。原三片演示件另用 `detach / restore_piece` |
| 依体贴合 | [MakeClothes 试样](recipes/fixtures/fit-mhclo.json)使用未换拓扑的 hm08。`mhclo` 读三点映射和配套 OBJ，`allowance` 用 `mm` 试加间隙，`remove_proxy` 取下。原脚面始终保留。细密附件需另做手修和运动检查 |

**外部工程边界**　单场景、单视图层、米制比例 1，身体对象世界矩阵为单位阵，身体网格无形态键，修改器顺序为内置 Multires → Armature，可单独有其中之一或都没有。相机和灯光在工作副本收进原件集合。若外部工程有复杂约束、驱动或未打包位移，先在独立副本收定。可通过 `parts` 把附件按原名分到头发、眼、参考、杆等组。接入只追加副本。分层工程不走旧试件的 GLB 快速导出。

### 编辑头部

1. 在主视图按 `N` 展开 **旧海**。右下角旁窗默认钉住侧面。上方切换预设角度、素模和眉眼，旧 C1 可切换带发。中键可自由转动。进入 **版本**，选择还要看的机位，**改动前先存为起点**。已有版本请直接[恢复所选](#versions)。在「下版计划」预填目标、依据和保护项，目标留在主视口，另存时三项写入新版本。
2. 点 **记住 A**，调整上睑、颧颊和下颌。用 **A ⇄ B** 交换两个完整方案。**回零** 将控制值和图层权重设为零，保留图层和保护区。常用区下方还有眉弓、颏部、额头、鼻尖和口周等控制。
3. 展开 **局部造型与保护**。先选区域，锁图标让整个命名区维持基准形状，包含已经加上的修改。然后可限定左或右。**拾点** 后在头颈单击，用表面路径和毫米半径控制范围，金色表示可动。换范围后重新开关 **选区** 查看。非局部操作先取消 **局部**。
4. 添加移动、鼓起、平滑、压平、缩放或旋转层。也可在 **形变库** 搜索可用来源，选择方向和峰值加入当前选区。MPFB 可用 `EarOut` 等，GNM 的跨网格来源只开放 `EyeOpen`、`LipUpper` 和 `LipLower`。每层能独立反向、调强弱、归零、导出或移除。锁区后看不到修改时，先查看面板上方的锁定提示。
5. **创建手雕副本** 在当前组合上开启 Blender 雕刻。保留点序，关闭动态拓扑和重网格。选区、侧别和锁在收回时生效。点 **收为图层** 收入新增位移。若需一笔自由手雕，先选全头、双侧、关闭局部与不需要的镜像。只在有明确形体冲突时勾选 **仅在当前组合启用**。
6. 每次独立修改后点 **另存新版本**。Blender 自带保存快捷键只保存当前工作文件，手雕中途可保存退出，收为图层后才能存版本。直接双击 `.blend` 只能用原生功能，完整侧栏由启动器加载。
7. 展开 **方案与导出** 可打开保存位置。图层旁的导出图标单独保存 `layer.json`。到同基准方案点 **载入** 即可叠加，也可载入完整方案。MPFB 能按当前选区与峰值接收 MakeHuman `.target` 或 `.target.gz`。GNM 不接受外部 MPFB 位移或 `raw:` 目标。

### 文件归属

| 用途 | 相对仓库根目录 | 保存习惯 |
|---|---|---|
| 工具与试件 | `tools/asset_pipeline/old_sea_world/workbench/` 与 `.local/old_sea_workbench/studies/<工程>/` | 前者只存通用工具、来源数据和复作输入。后者存本机工程。工具启动不需要 C0 或 C1 目录 |
| 人物 | `.local/old_sea_characters/<工程名>/` | 单独的工作副本、原图、版本和离线页。设定与签收按人物规程另记。归类按目录，不从人名、参数或文件日期猜测 |
| 每个工程 | `working/`、`versions/`、`inspections/`、`history.html` | 新建时工程根有首份副本，重开在 `working/` 另存。已有版本的三维对照放在 `inspections/<版本>/<批次>/`。未登记的试调导出到当前副本的 `exports/` |

两个分类的 `last.json` 分开保存，批量出图不改变续作。手动指定工程以实际路径为准。普通 `open` 和 `make` 的 `--out` 只接受新目录。旧档只有显式选择 C1 才走[兼容入口](studio/legacy.py)。若本机没有 `FemaleHeadR02.blend`，兼容入口只在临时目录调用已有构形函数，不发布任何资产。

<a id="versions"></a>
## 版本与送评

**直接回看旧稿**　在 `history.html` 选一版。左侧是实际父子关系，中央默认比较父版与本版。方向键换角度，滑动对照可直接拖画面，切换可在原位来回看。下拉框可临时换对照对象。右侧修改和观察始终相对原父版。页面内嵌了生成时确认过的图片，浏览器不会实时读取后续修改，重新打开对照后刷新页面。

**在 Blender 继续**　点网页右上角 **在 Blender 中重开**。从首页「打开指定工程」选该文件，或在同基准的 **旧海 → 版本** 粘贴路径，点 **打开**。同一工程中直接从下拉列表选版本，点 **恢复所选**。刷新按钮会读入批量入口新建的版本。切换前保存当前造型、名称和说明。另一个底网需从首页单独打开。

| 操作 | 发生什么 |
|---|---|
| 在起点或旧版上开始 | 从恢复到的形体继续。给新稿取名，提前选择下次另存的附加机位。头部必看正面和侧面，全身还必看背面。起点统一对照光和可见层 |
| 另存新版本 | 在原工程的 `versions/<版本>/` 追加包含 `edit.blend`、`study.json`、`revision.json` 的草稿。可以暂时没图。再恢复同一父版另存，就是独立分支 |
| 补齐必看图 / 补当前角度 | 用 Cycles 补缺失或损坏的工作台图。当前角度取上方选中的预设机位。两版需要同一角度，父版也要有图。出图后恢复编辑灯光和机位 |
| 打开对照 / 存记录 | 看已存版本的图。将目标、依据、保护项、逐角度观察、最弱画面、决定理由写入这一版。存记录不保存新形体 |
| 退修 / 保留 / 送评 | 退修须写理由。保留和送评检查原件、父子关系、图像来源、对应拍摄条件和说明。失败留草稿及原因。内部保留可原样送评。待用户评图不代表用户签收 |

**回退有两种用法。** 想从更早的版本重新做，恢复它再另存。想保留「哪一步被撤回」的证据，恢复改动后的版本，单独撤回该项，再另存并和最初的起点对照。两种方法都保留原分支。

**文件边界**　起点和草稿可补图，旧的有效图不覆盖。保留、送评、退修后原稿锁定，修改另存。预计后续需要特殊角度时，先给父版补好。父版已锁定又缺图时，可从该版原样另存一份对照草稿，补足机位后再从它派生。缺图、错版或错机位时在空位标原因。手工补图只作待核附件。换机请带上完整工程及匹配的工作台、配置和底网。独立复制一份 `study.json` 只带造型操作，无法证明历史。

<a id="native-cli"></a>
## 原生底网与同机位复作

在本目录执行。无参数启动打开首页。命令行新建默认使用 `mpfb`，可选 `gnm`。已登记版本和完整方案自带底网标识。在 `recipes/` 下没有标识的旧配方仍按 C1 读取。新的通用操作建议显式指定底网。

```sh
base=gnm
project="../../../../.local/old_sea_workbench/studies/try-$base-$(date +%Y%m%d-%H%M%S)"
versions="$project/versions"
./studio.command list --base "$base"
./studio.command make --base "$base" --project "$project" --id 00-native \
  --name '原始底网' --style eyes --projection ortho --light reference \
  --require other --views front other side eyes lips three
./studio.command make --parent "$versions/00-native" --id 01-link --name '眼距与口周' \
  --set eye_span=.63 --set eye_depth=-.42 --set perioral=.82 \
  --lock ear --lock nose --lock neck --require other --views front other side eyes lips three \
  --aim '检查眼球与睑缘的相对位置' --reference '原始底网' --protect '耳、鼻与颈'
./studio.command inspect "$versions/01-link" --view front --projection ortho \
  --section X=0 --section Z=0 --section Y=75 --views three --lights reference rake top
./studio.command make --parent "$versions/01-link" --id 02-draw --name '单侧笔触' \
  --layer "recipes/fixtures/$base-stroke.json" --require other --views front other side
./studio.command inspect "$versions/02-draw" --against "$versions/00-native" \
  --view front --turntable 36 --lights reference --size 448 --samples 6
./studio.command history "$project" --focus 02-draw --view other
```

将首行改成 `base=mpfb` 复作另一张底网。两个 `stroke.json` 分别来自 Blender 手雕副本，不能互换。要自己改，从 `./studio.command open "$versions/01-link"` 进入造型页。另存后对新版本使用 `--set edit_000=0` 可关掉第一层。`--parent` 指向 `study.json` 时从参数重建再核对网格。上述命令复作操作，不会生成文字观察和签收。

### 读懂对照

从 **旧海 → 对照** 进入。切换机位时可分别钉住主窗和旁窗，手动中键旋转不受限制。旁窗可选独立角度和正交投影。`F12` 使用场景相机和实际灯光。切换渲染灯时，实体编辑视口保留检视光。静帧和转台使用具名相机，手动转动编辑视口不会偷偷改写机位。

| 想检查什么 | 怎么做 | 实际读取的数据 |
|---|---|---|
| 高度、角度、重拾标点 | 勾选结构标点，选名称后点重拾，再在表面单击。命令行可用 `--mark root=点号` | 13 个控制点随当前组合形变，坐标为头部毫米。内眦指向外眦，在 XZ 平面相对本侧水平线向上为正。鼻尖夹角取 YZ 平面。唇缘间距只量两个标点 |
| 父版、轮廓和截面 | 点击「打开同步对照与剖面」。可并排同步转动、叠轮廓、拖剖面位置、切结构线 | A 优先取主动记住的版本，未指定时取父版，再回退到零位。B 为导出时的当前造型。视口青线切控制网，网页切一级细分预览面，`measure.json` 另存 Blender 评估面的真实交线。三者允许有细分差异 |
| 原图偏差 | 网页点「原图标注」，选 PNG 或 JPEG，选点名后单击。Shift 拖框，注明估计角度、误差范围和可信度。参照卡与原图放在一起，用 Blender「载入原图或参照卡」读回 | `crop` 为左上角起算的 `[x,y,宽,高]`。对应点使用原图像素，至少两点才拟合，宜取分散的三点以上复核。仅允许统一缩放、旋转和平移。网页锚定导出时的 B，换角度隐藏叠图，拖动滑杆不重贴原图 |
| 光与转面 | 「附当前机位三种灯光」或「固定参考光转台」。离线页点 **光照图版**，选择原图，逐帧或连续播放 | Cycles 静帧与转台不跟随网页滑杆。`--angles 0 35 90` 可替代 `--turntable 36`。转台固定相机与灯，旋转整头及附件。网页顶栏转台只旋转实时预览 |

`inspect` 默认以已存父版为 A。用 `--against` 指定其他同基准版本或方案。`--view` 设初始角度，`--views` 设实际出图角度，`--projection persp` 可看透视。`--card` 接原图或参照卡，`--section` 可多次指定。三维对照为单份 `desk.html`，同目录 `measure.json` 记标点、实测、输入、目标、截面、机位与图像指纹。已存版本的本机历史页只给出与该版 B 一致且页面完整的对照链接。另指定 `--out` 时写入新目录。

参照卡的 `estimate`、`uncertainty` 都按偏航、俯仰、滚转角度记录。`confidence` 为 `unknown / low / medium / high`。`targets` 的键见 [MEASURES](studio/measure.py)，每个目标都要有数值 `value` 和依据 `basis`。无依据留空。网页显示当前画幅的屏幕像素残差，`measure.json` 以 `gate_px` 规定的方形画幅报告。两点足以吸收平移、缩放和旋转，残差小不证明形体正确。

<a id="version-cli"></a>
### 在命令行复作两个分支

在本目录执行。以下命令在新的工程内复用旧耳轮操作。旧样本的三个耳部权重先归零，后在另一支重新开启。命令不会回填人工观察或替人送评。与[实际检视记录](../../../../docs/art_assets/evidence/old_sea/world/workbench/versions/README.md)的日期和版本指纹会不同。

```sh
project="../../../../.local/old_sea_workbench/studies/replay-$(date +%Y%m%d-%H%M%S)"
versions="$project/versions"
./studio.command make --base c1 recipes/ear.json --project "$project" --id 00-base \
  --name '旧样本基准' --style eyes --size 800 --samples 24 \
  --set edit_000=0 --set edit_001=0 --set edit_002=0 --views front three side ear
./studio.command make --parent "$versions/00-base" --id 01-cheek \
  --name '单调颧颊' --set cheek=1 --require three --views front three
./studio.command make --parent "$versions/00-base/edit.blend" --id 02-ear \
  --name '左耳局部' --set edit_000=1 --set edit_001=1 --set edit_002=1 \
  --require ear --views front three side ear
./studio.command render "$versions/01-cheek" --views side
./studio.command make --parent "$versions/01-cheek/study.json" --id 03-return \
  --name '撤回颧颊' --set cheek=0 --require three --views front three side ear
./studio.command history "$project" --focus 02-ear --view ear
```

- `--project` 只建一次起点。`--parent` 可指向版本目录、工程或参数。相同 ID 会被拒绝。保存前可写 `--aim`、`--reference`、`--protect`。`--require` 预选附加必看角度，`--views` 决定这次实际出哪些图。
- `./studio.command open "$versions/02-ear/edit.blend"` 从工程副本重开。`./studio.command open "$versions/02-ear/study.json"` 在匹配基准上重建。两个入口都会检查原件与祖先，核对实际网格和恢复机位。若基准不同，请明确给出适配的 `--profile` 或在还原参数时另指匹配的 `--source`。
- `./studio.command review "$versions/01-cheek"` 默认只存草稿。可分次加 `--aim`、`--reference`、`--protect`、`--weak side`、`--reason` 和 `--manual 路径.png`。每个必看角度分别用 `--seen 'front=观察文字'`、`--seen 'side=观察文字'` 等填写。看完图再选 `--decision keep`、`rework` 或 `submit`。送评缺项时返回非零，并保留记录。
- `history` 重建工程内的只读 `history.html`。加 `--out 新文件.html` 导出可单独阅读的快照。链接可用 `#02-ear/ear` 指定版本和角度。原有 `--desk` 仍导出可试调的 WebGL 单稿，面板单独导出的文件在当前工作副本的 `exports/`。

## Agent 的日常用法

以下命令在本目录执行。路径按调用时的工作目录解析。通用入口是 [workbench.py](workbench.py)。非 macOS 可用 Blender 4.5 的 `--factory-startup --disable-autoexec --python-exit-code 1 -P workbench.py --` 后接同样参数，离线运行时另加 `-b`。其他平台未实测。

```sh
./studio.command list cheek
./studio.command points --at 82 -10 10 --count 3
./studio.command open --base gnm --view three
./studio.command make --base mpfb --set eye_span=.33 --set jaw=-.46 --lock nose --views front three side
./studio.command make --base c1 recipes/contour.json recipes/mix.json recipes/ear.json --style eyes --views front three left --glb
```

`list` 查常用控制、分区、整理后的命名源和原始文件基名。`points` 在当前造型上查毫米坐标最近的控制点，同时返回基准位置、法线和分区权重。`make` 总会保存可继续编辑的 Blender 副本和完整 JSON，多个输入按参数顺序进入 `01/`、`02/` 等目录。`--views` 生成独立的 Cycles 静帧，`--size` 和 `--samples` 调整输出。可以接 `--soft` 或 `--no-soft`，角度包括 `front three other side left back up down portrait eyes lips ear`。

可从一份已经保存的方案继续，改变数值或只用一个局部层。下面的路径指向自己的工作目录。

```sh
./studio.command open --source /path/to/edit.blend
./studio.command make /path/to/study.json --layer /path/to/layer.json --name '颧面第二稿'
./studio.command make --base c1 recipes/ear.json --set edit_001=.45 --style eyes --views ear left
./studio.command make --base mpfb --target /path/to/l-ear-lobe-incr.target.gz --peak 1.1 --mask ear
```

**换输入时的区别**　简短操作只声明意图，可在已适配的底稿间共用。完整存档和单独导出的层包含格式、配置、网格、基准坐标及规则指纹。载入时核对身份。r01 和 r02 能共用 [轮廓操作](recipes/contour.json)，不能互换完整存档。`--source` 加完整方案时，方案取代源文件中的造型值。`--layer` 在原有层后追加一层，沿用接收方案的全局保护区。`edit_000` 从零编号。

## 只改数据的做法

下面用旧 C1 左耳举例。该点号只适用于 C1。保存为独立 JSON 后可用 `open --base c1` 或 `--layer`。换底网时先在相应工程拾点，或用 `points --base mpfb` 等重新查点。

```json
{
  "name": "耳轮上沿",
  "tool": "move",
  "mask": {"surface": [16396, 11586], "radius": 33, "soft": 0.93, "intersect": ["ear"]},
  "vector": [2, -3, 5],
  "weight": 0.55
}
```

- X 指向正面画面右侧，也就是角色左侧，Y 向前，Z 向上。单位为毫米。两侧操作默认沿中线镜像方向，`symmetric: false` 可改为同一方向。`side` 接受 `both / left / right`。
- `mask` 接收 [配置里的区域](profiles/c1.json)、Blender 顶点组或区域列表并集。`center` 加 `radius` 选椭球，`box` 改长方体，非零 X 默认取镜像两侧。单个非镜像中心在掩码内部写 `"side":"single"`。`surface` 加 `radius` 从指定点沿网格边扩张。`expand` 扩展已有区，`soft` 定边界羽化宽度比例，`intersect` 求交，`exclude` 做减法。`protect` 只限制本层，`locks` 限制整个方案。
- `move` 用 `vector`，`inflate` 用 `mm`，`relax` 用 `steps / strength`。`rotate` 用 `pivot / axis / degrees`，`scale` 用 `pivot / factor`，`plane` 用 `pivot / axis / strength`。层相对于原始网格求差，权重范围为 −2 至 2。不会按前一层已变形的位置重新计算选区。需要在具体组合的结果上直接塑形时使用手雕副本。
- `target` 用 `source` 指定整理后的名称或 `raw:原始文件基名`。`direction` 为 1 或 −1。只有存在独立负端的命名源才能取 −1。原始单端可用负权重反向，但不声称这是解剖上的相反动作。`peak` 控制选区内最大位移，`blur` 控制沿边平滑次数。`delta` 是手雕或外部目标导出的稀疏顶点位移。
- `when` 可给出 1 至 4 个控制的方向，例如 `{"cheek":1,"jaw":-1}`。只有方向吻合时，取对应权重绝对值之积乘以本层权重。面板手雕按当前乘积反算，使收回时仍保留这一笔的幅度。乘积小于 0.08 时拒绝放大，可保存普通层。旧 C1 配置额外为部分组合缓和重叠。任意极端输入仍需人工检查。

更多例子见 [轮廓和保护](recipes/contour.json)、[多项混合](recipes/mix.json)、[单侧耳轮](recipes/ear.json)。已适配区域内的常规调整、组合、单侧选点和加层都不要求改程序。

## 头部导出与交接

- `--glb` 将当前可见的评估网格烘成静态 GLB，使用米制，去掉控制、相机和灯。后续改形从 `edit.blend` 或 `study.json` 开始。GLB 没有角色骨架、动画或可调玩家界面。
- `--desk` 把当前基准、形态键、组合项、附件和当前层编成单文件 `desk.html`。浏览器本地打开，不需服务器，要求 WebGL 2 与 DecompressionStream。位移图只在 B 标出面部表面相对 A 的距离，色阶上限可从 0.25 至 8 mm 选择。重新记住 A 会更换比较基准。`按住看原形` 始终看零位。
- 读回到同一页面时，要求基准和图层相符。未锁定的页面也接受同基准无层无锁的完整存档。增加了新的层、保护区或配置时，在 Blender 重新发布页面。浏览器使用简化白模灯光和量化后的几何，审查细节请看 Blender。

复作首版 C1 离线演示时，三个左耳图层从零开始。屏幕上的 **局部图层** 同时启用三层并按位移中心选角度。输出目录已存在时省略 `--out` 即可另存，勿删除旧版本。

```sh
./studio.command make recipes/ear.json --name 'C1 r02' \
  --set edit_000=0 --set edit_001=0 --set edit_002=0 \
  --desk --out ../../../../.local/old_sea_workbench/r02
```

## 如何扩展

| 改动 | 工作入口 |
|---|---|
| 细调已有项目 | 改 `controls` 或图层 `weight`。载入 [组合](recipes/mix.json) 后可直接手雕 |
| 超出常用控制 | 组合选点、分区、笔刷、外部目标，或在 Blender 上编辑真实网格并收成一层 |
| 某种修改长期复用 | 先导出单层。若要做成常驻双向控制，在新配置的 `channels` 中指定两个方向、范围、来源和 `section`。用 `--profile` 载入新配置。配置变更会使旧存档的规则指纹失配，保留旧配置 |
| 同点序的另一初态 | 已保存的工作台工程用 `--source`。两张原生底网的零位都固定。要换人物请从底网派生独立工程，保留修改层。C1 的同拓扑兼容仅供历史复查 |
| 完全不同的头部拓扑 | 准备四边形控制网格、灯、相机和分组，用 `--source` 和 `--profile` 明确指定。按 [13 个标点](studio/measure.py) 提供 `landmarks`、对应关系与附件。验证单位、点序、标点和各方向后再复用。新拓扑不会自动出现在首页 |

[配置文件](profiles/c1.json) 指定面部对象、连接关系签名、映射、局部分区、眼球、上下睑边线、附件策略和控制。不同底网要换 [标点](profiles/c1-map.json)，核对正面、侧面、上下视角的区域关系及每一对分区，必要时重设眼球、睑缘、眉睫根与发束的对应。控制网格的签名是按面顺序展开四角顶点号后取小端 32 位有符号整型字节的 SHA-256。外部未接管的形态键会被拒绝。附件需与头部在同一对象空间。

几何修改由 [surface.py](studio/surface.py) 与 [model.py](studio/model.py) 求解，开源目标到头部的对应在 [transfer.py](studio/transfer.py)，附件投影在 [bind.py](studio/bind.py)。[rig.py](studio/rig.py) 生成普通相对形态键和简单驱动。对现有形变方法和附件类型只需换配置。新拓扑不是无条件兼容，改变连通性、引入新类型的附件或需要真实接触求解时仍要做工程适配。

工作台不写游戏目录。表情、头发动力学、角色正式绑定与人物造型签收另行处理。

<a id="body"></a>
## 全身工作台

[实拍与检查结果](../../../../docs/art_assets/evidence/old_sea/world/workbench/body/index.html) · [来源、许可、重建](library/README.md#body) · [本机对照](../../../../.local/old_sea_workbench/studies/bench-body/history.html#01-proportion/front) · [本机逐帧试件](../../../../.local/old_sea_workbench/studies/bench-motion/desk.html)

### 第一次操作

1. 双击 [studio.command](studio.command)，留在「工具试件」。按 `4` 看持杆、裁片与跨步，按 `3` 新建无外搭的比例试件。中键旋转，滚轮缩放。找不到侧栏就按 `N`，点「旧海」。主窗左上角写有头身来源。`3`、`4` 都用通用 hm08。切换「人物工程」只改变新建工程的存放位置。
2. 到「对照」点「记住 A」。回到「造型 → 比例」改肩距，按「应用更改」。滑杆先暂存，点「撤回输入」只撤未应用数值。应用后可用 Blender 撤销和重做。在「对照」点「交换」来回查看，点「出 A/B」生成两侧可同步旋转的离线检视页。按「版本 → 保存起点」可建立有源文件的版本树。后续另存或从指定版本派生，沿用[版本规程](#versions)。
3. 「保护当前头形」默认开启，保留现存图层，头部可随身高整体平移。手雕页支持局部保护、表面拾点、毫米笔触、标点、分层与 Blender 手雕。改的是静止副本。保持点序与对象变换，结束后「收成一层」。头颈副本要先明确解锁。试件无人物头档导入步骤。参照菜单可只读观察另一拓扑的整身、手与足。
4. 换到「持物」试腕角、五指、杆长、直径和握高。「按当前帧校准点地」只量一次。试件 `grasp` 适合静态握杆，`probe` 用 31 帧抬臂、跨步，再回原位。换为 UAL 动作时用它自己的手姿和手腕，握杆控制只作用于两种试姿。可单调 UAL 跨幅、指节幅度和整段高度。
5. 「裁片」页显示需要的片，选开口袖、活动下摆逐片落布，再落肩披。动作定格在选定帧，Blender Cloth 按平面静长、固定点和缝边求形。拟合副本按缝边点号合并，保留各自的面角 UV。肩披读取已经落好的内层，即使后来关掉内层也不改变碰撞依据。撤肩披可保留袖与下摆。要改已使用的内层，先撤依赖它的肩披。换身形、切动作或改裁片后，释放旧纸样和落布，再应用重算。旧档和原始裁片仍可重开。`paper.svg` 看尺寸，改 `paper.json` 可读回平面、初始包覆、针点和缝边。仅支持有序行列、同排左右边配对及已登记的骨段。
6. 「对照 → 扫描全段」保留所有片的接触。用「上一处」「下一处」切问题帧，也可点「足底最低帧」看最低点。切机位后要重查遮挡。点「出检视页」看已求值的逐帧网格与原帧剖面。白模和分色、可见层、结构线、转台均可切。浏览器可直接点交面记录定位。曲线灰点只涉及原隐藏层，红点涉及原显示层。数据来自 B 版，标点和遮挡按导出相机记录。预览光与 Blender 原渲染分开。录入相位不同时 A 留在原帧，只供浏览。
7. 「版本 → 导出 GLB」在工程 `exports/` 下新建一组文件。`body.glb` 含身体、眼球、当前可见衣层、临时骨架与动作。`rod.glb` 以杆尾为原点。`assembly.json` 记录 54 骨的静止矩阵、父子、逐帧关节与皮肤点、杆两端和装配方式。导出使用米，Y 向上。只在 `StaffSocket` 下按 `attachment.translation` 挂一次，根位移已在 `Root` 上。地面、参照、灯具、相机和控制器不进入包。导出不写游戏。

### 无界面复作

在本目录运行。新建的 `work` 只用于试件，不写人物工程。首页三项示例链接读取制作机的 `bench-body` 和 `bench-motion`。换机没有这些缓存时可用下面的命令另建一套，保存与导出均不会覆盖已有目录。

```sh
work="../../../../.local/old_sea_workbench/studies/try-body-$(date +%Y%m%d-%H%M%S)"
./studio.command list --base body
./studio.command points --base body --at -220 45 1250
./studio.command make --base body --pose grasp --name 原比例 \
  --project "$work/size" --id a --require neck palm sole \
  --views front side back neck palm sole --size 640 --samples 6
./studio.command make --parent "$work/size/versions/a" --name 调肩距与腿长 \
  --id b --set shoulder=.76 --set thigh=.56 --set shin=.38 --ground-grip \
  --require neck palm sole --views front side back neck palm sole
./studio.command inspect "$work/size/versions/b/study.json" --view front \
  --section X=0 --section Y=20 --section Z=930
./studio.command make --base body --pose probe --frame 6 --set step=32 --set hem=490 \
  --show guide rod sleeve skirt cape --out "$work/motion" \
  --desk --views other rear palm sole --size 640 --samples 6 --glb
./studio.command make "$work/motion/study.json" --drape sleeve skirt cape --out "$work/fitted"
./studio.command inspect "$work/fitted/study.json" --against "$work/motion/study.json" \
  --view rear --views rear palm --lights reference rake --out "$work/cloth"
./studio.command make "$work/fitted/study.json" --release cape --out "$work/no-cape-fit"
./studio.command make --base body --pose Walk_Loop --frame 8 --show guide \
  --set stride=.9 --set flex=.25 --out "$work/walk" --desk --glb
```

**可复用输入。** 用 `--base body` 或最小方案 `{"profile":"old_sea_body","pose":"grasp","controls":{"diameter":24}}`。`--sample hand|foot|figure|none` 提供只读参照。`--show none` 关闭可选层，`--show guide rod` 只加地面与杆。`--mark 腕点=3682` 记录原点号。`--layer` 可读同来源的位移层或通用笔触。`--set edit_0=0` 可撤第一层的影响。`--lock` 保护后续笔触，`--unlock` 解锁。`--paper` 读回匹配的纸样，`--steps` 设落布迭代帧数。`--release` 撤指定片，`--recut` 释放当前纸样及其全部落布副本。`--turntable 24` 可随 `inspect` 得到 24 面原图。`open` 读取 `edit.blend` 请用 `--source`，版本目录和方案可直接传路径。

**编辑与检视。** [人体控制](studio/body_shape.py)、[场景和手雕](studio/body.py)、[动作](studio/body_motion.py)、[裁片](studio/pattern.py)、[量测](studio/body_inspect.py)、[装配包](studio/body_export.py)接在同一套面板、命令行与版本系统。全身离线页只浏览结果。通用试件可见的碰撞不代表游戏世界响应。试杆没有力反馈。服装拟合是单帧造型工具，换帧后的运动来自临时蒙皮。

<a id="motion"></a>
## 动画 · 复用整身骨架、衣层和版本柜

**在 Blender 做动作。** 双击 [studio.command](studio.command)，全身造型 → 工具试件 → 0 动作与支撑。也可运行 `./studio.command motion edit`。有已保存的三层衣片试件时打开其工作副本，没有本地档案时在 hm08 上按同一来源和步骤恢复无衣层练习件。自有工程用「接原工程」或「版本」。工作区为「造型 → 动作」，原生 Dope Sheet 和 Graph Editor 共用当前 Action。进入工作台请使用启动器，直接打开 blend 仍可播放当前原生片，但没有旧海侧栏。

**在 Godot 看动作。** 双击 [Motion.command](Motion.command) 看随附双版。也可运行 `./studio.command motion 当前包目录 [对照包目录]`。当前版在右，参照在左。两个目录下各需配套 `motion.json` 和 `body.glb`。未连网也能运行。直接启动检视场景不会更改游戏的默认场景。

| 动作页 | 一次实际操作 |
|---|---|
| 来源 | 选 ACCAD、UAL、本工程 Action、外部 BVH 或同架动作库。原片起止从 1 数，0 代表留空。原生 Action 取它本身的场景帧号。登记新名，或复制现片，先看原始输入 |
| 手脚 | 「对齐 IK 控制柄」继承当前姿势。选箭头按 G 移、R 转，拖球柄调肘或膝。保持当前帧，设置影响区间，再收回到 FK。求解在收回时执行。也可填局部旋转向量或世界位移。肘、前臂、指节、挂点可独立选。对原生曲线的改动先收成一层，或明确放弃。手柄未收时禁存 |
| 节奏 | 先选帧设事件。应用速率、原地或分姿时仍从母片算。行程倍率直接应用只预览根路径，有意暴露滑步。「按倍率重排步距和支撑」才会为已标出的脚重排平地支点。循环片先应用「循环」，让首尾为同一相位，明确标完跨片尾的两段支撑。重排会接上它们，每侧都要有离地期。实面渐入在平地可跨首尾，坡面、台阶分段重查。调一层权重到 0 可回退，版本柜能保存分支 |
| 接触 | 标左跟、前掌、趾或杖尾。无记录时可按低速近地生成候选，须人工修正。每脚每帧只解一个支点，错开该脚上不同标点的有效区间。先「修支点」，再在已踩稳的区间按需「实面贴地」。跟掌调平会消除滚动，只用于踩平试验。斜度用度，地高、台阶、步前距和换握高用毫米 |
| 试穿 | 可见皮肤、杆、已缝合的衣层和附件逐帧查交面。输入 `skin / rod` 限定配对，帧如 `1:31` 或 `1,6:16:2`。支持跳首帧、最多和末帧并看相邻帧。交面是三角面相交，不能代替厚度、缝隙、包覆或连续碰撞检测 |
| 交接 | 在「版本」里存工程和父版，在「交接」填新目录，导出可见蒙皮、杆、根、事件、支撑、同架修订库和署名。导出始终保留前进行程。试穿刚检查过时附当前报告。检查器里的轨迹线和相对髋读数只作观察。换片或改修订后重新测量 |

「测前进轨迹」默认青色原始输入对米色修订，也可填另一片名和共用事件。测量保留场地行程，原地模式下骨架显示原地，对照行程时请切回前进。容许在同一角色版本树里比较父版，不同人物的原始工程保持隔离。

**命令行** 沿用同一操作格式。下面在工作台目录执行。版本目录与交接目录需取新名。可改用带三层衣片的本地试件，参见[独立交付记录](../../../../docs/art_assets/evidence/old_sea/world/workbench/motion/README.md)。

```zsh
d=../../../../docs/art_assets/evidence/old_sea/world/workbench/motion/inputs
p=$(mktemp -d "${TMPDIR:-/tmp}/oldsea-demo.XXXXXXXX")
./studio.command list --base studio 'motion B02'
./studio.command make --base body --editable --pose probe --frame 6 --show guide rod --operations "$d/source.json" --project "$p/trial" --id start
./studio.command make --parent "$p/trial/versions/start" --operations "$d/pin.json" --operations "$d/sole.json" --id planted
./studio.command make "$p/trial/versions/planted" --motion-fit "$p/contacts.json"
./studio.command make "$p/trial/versions/start" --motion-package "$p/source"
./studio.command make "$p/trial/versions/planted" --motion-package "$p/result"
./studio.command motion "$p/result" "$p/source"
./studio.command open "$p/trial/versions/planted"
```

Godot 中左拖旋转，右拖平移，滚轮缩放，空格暂停或重播，左右逐帧，上下换片，1–7 选固定镜头，R 环绕，O 正交，C 对照，L 改光，G 地尺，I 原地，T 在原速、半速和四分之一速之间切换，Tab 隐藏界面，Esc 退出。按事件会停在两版的同名帧，非重叠部分停首尾。轨道下方的三条色线依次标左足、右足与杖。循环片可以循环，非循环片停在结尾。

**数据合同。** [动作库](studio/motion.py)用米，Blender +X 指向角色左侧、−Y 向前、+Z 向上。逐骨以本地四元数 WXYZ 和三轴局部平移表示。可编辑层以相对旋转向量和位移存回原控制器。动作由既有指纹约束，支持 Root → Hips、连续两段四肢、脚掌、头和可选的 StaffSocket。外部 BVH 仅接受 Y 向上、+Z 向前、髋根、等间隔旋转骨。JSON 可用 mapping 指定源到目标的名称映射。含控制约束、驱动、缩放或欧拉骨轨道的来源先在副本烘焙。动作面板不会给无骨网格自动绑权重。

[骨骼交接](studio/motion_exchange.py)保留原地检视以外的真实行程。glTF 改为 Y 向上，点坐标为 (X, Z, −Y)。动作名映射到 Take 编号，按清单还原名称、来源与帧。原生角度修形另带相对形态键及权重。GLB 是线性蒙皮预览，单点不超过 8 组权重。原生 Preserve Volume、Multires 树、程序材质、IK 控制柄、布料求解器都留在 Blender。layers.motion.json 可通过 motion_library 回灌同一静止骨架、帧率和挂杆的干净副本，不含底网和完整历史。正式集成另验，不将检视用片段当游戏物理时钟。

### 动作的重开、接触和保持体积

- 版本柜中的动作工程打开后，默认进入「造型 → 动作 → 节奏」。没有动作的工程仍从原工序开始。另存工作副本，在副本试一项变化，先保留分姿，再平滑。骨、场地根和接触同一份数据，拷贝不会改原片。
- `motion_grip` 在当前帧按已有试杆轴向对齐 StaffSocket，以毫米调握高。只有显隐的旧通道暂存在控制器上，含变换动画的道具须先整理。提取试杆依赖直杆的几何长轴，不能直接套用带配重、偏心杖头的终稿。`motion_split` 将根上的局部换重交还给髋。另存后重看手、髋与场地位置。
- 命令行 `list --base studio motion` 列原片，`list --base studio motion_` 列操作。`--operations` 可直接接同架层库，也可用 `motion_library` 指定 `source`、`clips` 和进入的 `frame`。动作库恢复片段与层。哪些物件应当显示由装配工程决定。
- 「试穿」的「含人体自交」和「含衣层自交」分别检查主体与衣件内部。更改细分级、可见衣件或动作后重查。命令行在 `--motion-fit 结果.json` 后加 `--motion-self skin`，也可重复该选项加 `fabric.袖` 等确已装入的衣层。用 `--sample-frames 1,4,9:11` 限定帧，省略取整片。逐面检查会耗时，三级近景先取少数危险帧。角色的[同帧退修示例](../c2/motion/README.md)用的也是这一入口。
- 导出启用「保持体积通道」或 `--motion-package 新目录 --motion-volume 8`。[保持体积](studio/motion_volume.py)仅处理主体。上限为 0 时保留普通线性导出。设为 1 到 24 时，针对实际动作和原有修形，求 Blender 刚性双四元数蒙皮与线性混合的差，逆回绑定空间，沿时间方向提取少量带正负权重的形态。可用秩低时少写通道。引擎仍按常规骨骼和形态键播放。
- 仅适用于有绑定且开启 Preserve Volume 的主体、刚性骨变换、每点最多 8 个有效权重。单次拟合至多 2,048 个源帧。混合矩阵接近奇异时回查权重与骨位。工作记忆消耗随多骨点数和片段数上升。输出增大，换动作、握高、身材、修形、权重或细分级后重导。交接清单记录的拟合残差处于绑定空间。实际误差要看源件和回读件的变形后顶点。
- 对使用工作台点属性色带的主体，在导出副本写入顶点色。有空闲第二套纹理坐标时保留分区标量供 Godot 检视光使用。导出副本中蒙皮节点与骨架容器并列，避免多计父级变换。Godot 的采样和试穿检查不取代游戏碰撞、服装模拟与最终着色。

[独立肩臂弯折和开销边界](../../../../docs/art_assets/evidence/old_sea/world/workbench/motion/README.md#volume) · [数据与署名](library/README.md#motion)

<a id="wardrobe"></a>
<a id="dynamics"></a>
## F4–F5 的衣料和发束动力学

从[受力面与试穿](dynamics/README.md)进入。沿用 F1–F3 纸样、雕刻、游戏面和动作台，在同一个 Blender 侧栏编辑挂点、材料和叠穿。可从[六件独立工程与一份材料对照](../../../../docs/art_assets/evidence/old_sea/world/workbench/tailoring/dynamics/README.md)开始，无需人物文件。新发布包用 `studio.command dynamics fit` 另存，`dynamics open` 编辑，`motion` 在 Godot 试穿或并排比较。老试架可继续回看，旧版速度形变、逐片跟随与发尾控制不进入新的求解。人物清单及局部材质入口见[独立试衣间](../c2/wardrobe/refit/README.md)。

## 服装工作流 F1–F5

<a id="drape"></a>
### 独立制衣与雕刻副本

[三件试样的操作和证据](../../../../docs/art_assets/evidence/old_sea/world/workbench/tailoring/drape/README.md) · [斜披](recipes/wardrobe/drape/bias.json) · [双层裙](recipes/wardrobe/drape/split.json) · [开袖](recipes/wardrobe/drape/sleeve.json)

依赖与上面的全身制衣一致，试架不需要人物底模和动作库。在本目录运行。用全新输出目录，所有中间件保留。首次使用可先执行 `./studio.command paper-setup`。

```sh
dst="$(mktemp -d "${TMPDIR:-/tmp}/cloth.XXXXXXXX")"
./studio.command drape recipes/wardrobe/drape/split.json --out "$dst/skirt"
./studio.command drape-open "$dst/skirt"
./studio.command motion "$dst/skirt" "$dst/skirt"
```

- 在 Blender 的 **N → 旧海 → 制衣 · 独立试身** 切换 S1–S4、显隐支架、展开褶线、选择布片雕刻。面板载入副本。S1–S3 只供对照，S4 保留 Multires。改形时保持控制网、片名、物体变换与原有 UV。另存及重建结果写入 `.local/old_sea_workbench/drape/edits/<时间>/`，内含 edit.blend，选择重建时另有 result 和 publish.log。重建后点击回放可与原工程并排。
- 从同一解重做轮廓或工艺，执行 `./studio.command drape "$dst/skirt/source.json" --fit "$dst/skirt" --out "$dst/next"`。追加 `--edit 路径/edit.blend` 时 S4 直接采用雕刻件，覆盖 S2–S3 参数得到的高模，故新褶向应先不加此项。更换纸样、支撑、材料或落布参数需去掉两项并重算。整套换料用 `--cloth voile`、`--cloth linen` 或 `--cloth felt`。单片 `physics` 优先于预设。
- **制版**。复用 GarmentCode 的片与配缝。工作台空间为毫米，左右、前、上依次为 X、Y、Z。二维 UV 来自松量后的展片。平片用 `studio.pleats` 的 rows 和 angles 设预折，press 控制起始折量，takeup 控制收针跨度。锥面用 `studio.sector`。布片按 pieces 顺序解算，on 只指支架和已解片。薄片 S0.obj 用米，包含片名和 UV，配缝与别针看对应 fit-N.json。未验证外部软件往返。
- **造型和交接**。制衣页新增相对材料和原长预整。布料数值按网距试调，非实物克重。S1 保留原解，S2 轮廓顺形，S3 folds 沿纸样收褶，S4 detail 写真实雕刻层。高模与同级普通细分的差按原控制点采样，保留量 normal_band_mm 默认 1 mm，超出部分传入游戏面，固定点受保护，细节另行试烘。S5 的 finish 可单独关滚边、回折或厚度。贴合剧烈变化应回到原裁片重算。
- **运动**。试架的 tracks 声明支架转轴和关键帧，布面的 owner 指向固定端，dynamic 指定自由段和障碍物。Drape 为原解投影，Release 为姿态补形。单层动态不与旧分段驱动叠加。同目录给 motion 两次，左侧锁定原解投影。两个不同目录按同相位比较，第一项在右。Godot 的运动依赖清单、GLB 和动作台，普通 glTF 查看器无法复现接触。
- **原试身件**。在旧式 `--wardrobe` 的单件配置里可加 `"correctives":[{"layer":0,"bone":"LeftUpLeg","axis":"X","start":0,"end":22}]`。layer 指制衣页对应的零权重褶层，从 0 起。局部轴有向角使用度数，start 到 end 渐入。蒙皮重建从 glTF 导入源保留修形，J 可关。该能力可单用，完整面代理目前只随独立试架交付。

### 全身试身件

[独立试件与看片](../../../../docs/art_assets/evidence/old_sea/world/workbench/tailoring/README.md) · [新裁法](recipes/wardrobe/fit.json) · [发布参数](recipes/wardrobe/game.json) · [依赖](library/README.md#meshopt)

全身造型 → 制衣 → 导入带 `draft` 的纸样，或在 `cut/recut` 操作传同名数组。在工作台原有别针、支撑层、落布、定向褶与手修之前处理。保留输入配方，编辑器内留下展开后的点、配边与别针。编号从零起，每步读前一步的结果。例见 fit.json。

- `split` 按 panel / edge / at 的弧长比例拆直边、二次或三次贝塞尔边，分割后保留曲率。圆弧需先转成贝塞尔才能放省、拆边或开衩。切口从边界引入，内部孔洞仍需拆片。
- `dart` 用同样定位加 intake_mm 和 depth_mm，按环向向片内收省并配对两侧。`vent` 指已有 seam、length_mm 和布尔 from_start，按第一条缝边的方向留空。操作保留其余缝线指向。重算前需先解除旧落布关系。
- 动作 → 交接 → 衣层方案，选择 JSON。也可在 `make --motion-package` 后接 `--wardrobe`。留空时原样交接。只修改临时发布副本。对已落布的 `fabric.片名`，ratio 为各片外表面目标比例，crease_deg 以上转折、固定点和边界受保护。thickness_mm、piping_mm、facing_mm 控制壳厚、滚边半径和内折带宽，零值关闭。褶皱、布面修形与权重仍在源件的制衣页修改。主体 UV 来自纸样。边饰局部 UV 供检查，正式贴图前单独展开。tailoring.json 保存导出前网格各点对应的原裁片焊后顶点，glTF 顶点会按材质与 UV 再拆。
- motion 用 GLB 静止局部坐标，毫米，Y 向上、Z 向前。anchor 取实际骨名，start、end 画出从固定端到自由端的轴。sections、frequency、drag、gravity 控制段数、回正、风阻与自重。over 指定支撑片，side 是外向轴，clearance_mm 为沿此轴的参考距离。obstacles 指定两个骨位、半径和受影响片名。环形下摆可选 envelope_mm = [横半径, 0, 前后半径]，以骨盆和两腿包络替代分腿牵拉。其余衣片按原始权重叠加各段偏移。
- 复作见下，在工作台目录执行。沿用原纸样和动作依赖。需要 Blender 4.5、已装好的 paper 环境、macOS / Linux C++ 编译器和原动作来源。用新目录保存每轮结果。

```zsh
dst=$(mktemp -d)
src=../../../../docs/art_assets/evidence/old_sea/world/workbench/motion/inputs/source.json
./studio.command make --base body --editable --pose probe --frame 6 --show guide rod \
  --operations recipes/fixtures/unmount.json --operations recipes/wardrobe/fit.json \
  --operations "$src" --project "$dst/shop" --id layers
./studio.command make --source "$dst/shop/versions/layers/edit.blend" --editable \
  --motion-package "$dst/out" --wardrobe recipes/wardrobe/game.json
./studio.command motion "$dst/out"
```

<a id="panel-skin"></a>
### 独立衣片发布

`./studio.command panel-skin 源动作包 裁片清单.json 新目录` 用原 GLB 和源动作库另存。依赖原 char3d 环境的 NumPy、SciPy，可用 PANEL_PYTHON 指向等价环境。清单按内到外给出 key、anchor、top、bottom、response、可选 trim、under 和 overlap。under 指向先发布的下层。overlap 指向另一片已发布的搭襟，只在邻近的搭接区取点，避免跨开口拉扯。单位米，拟合空间 Y 朝上。cut 是需要隔开的角度切口，单位弧度。上游开口不得落到同一个邻接区域。segments 每条给两根骨名、半径及是否是外部障碍。只支持可按高度分开固定端与自由边的薄片。厚边和织线要列在所属片的 trim。原骨和动作不写回。用动作台追加 `--require-panels` 以拒绝旧包。独立 GLB 保留基础骨架和蒙皮，实时相对运动还需配套清单和动作台。

<a id="finish"></a>
## F6–F10 · 整装工艺

[三件实物与同机位检视](../../../../docs/art_assets/evidence/old_sea/world/workbench/tailoring/finishing/index.html) · [操作与边界](../../../../docs/art_assets/evidence/old_sea/world/workbench/tailoring/finishing/README.md) · [上游与许可](../../../../docs/art_assets/evidence/old_sea/world/workbench/tailoring/finishing/sources.md) · [材料库](finishing/library.json) · [曲面和工艺输入](finishing/forms/) · [Blender 侧栏](studio/finish_panel.py) · [Godot 检视](../../../../game/art_lab/old_sea/motion/finishing/Finish.tscn)

在工作台目录运行，沿用 Blender 4.5、项目 Godot 4.5 和原 `PANEL_PYTHON` 的 NumPy、SciPy、OpenCV。首次复作需 `uv`、C/C++ 编译器和 MaterialX 1.39.6 官方轮子。已打包样件离线转看不需要编译。`BLENDER`、`GODOT`、`PANEL_PYTHON` 均使用可执行文件路径。

```sh
./studio.command finish setup
out=../../../../.local/old_sea_workbench/finishing/my-study
./studio.command finish build finishing/forms/fold.json "$out"
./studio.command finish view "$out"
./studio.command finish open "$out"
./studio.command finish build "$out/recipe.json" "$out-2" --edit "$out/source.blend" --materialx "$out/exchange.mtlx"
```

- 在 `旧海 → F6–F10` 选部件。低级改控制网，高级在雕刻模式留手改。回物体模式改笔道深宽和启用、改底色和材性，再点「更新雕刻与色样」。边的宽度、留量、节距与高度在「另存源件并发布」时重新计算。`.local/old_sea_workbench/finishing/edits/时间/` 同时保留编辑前台、输入、构建日志和输出。原来的路径不作为保存目标。衍生的织线或贴边应在输入或挂接处改，直接推其成品点在下次排线时会重算。
- `finish open /绝对路径/副本.blend` 可以打开单场景外来物件。选平滑网格点「加入当前网格」，选料，已有 UV 或勾选自动展开。允许独立 Multires。按对象分域，任意材质槽、透叠 UV、负缩放、需重定向的蒙皮或动作不作自动转换。外来物料须有授权。若开口错接或凸凹错向，保留源件后重新展片。
- `recipe.json` 以毫米为单位，`id` 是稳定键。`parts` 按引用顺序排。可由 `grid`、`profile/rows`、`spin` 或当前 .blend 的 `object` 供给。`strokes` 由 UV 路径、压力、带符号高度和半宽控制。`trace.on` 只取指定域，`window` 为贴边，`path` 为边线。路径的二元坐标是同一面的原始 0–1 域。`step/trim/inset/radii/period/wave/lift` 以毫米给出。重排时留存每点原面三角索引和重心，毫米节距取整组。无贴边的部件也能单独重建。外来自动 UV 域不能跨岛画一条连续笔道。
- `mm` 表示材料的铺设宽高，`density` 可独立改变图集份额，`grain_plane` 指定静止坐标轴和平面毫米宽度。`material` 引用材料键，`alternates` 加入用于试换的其它料。`role` 只表达主体、收口、雕刻或嵌件关系。可撤项的结构放在不同对象。`--edit` 从保留的网格继续，形状修改在 Blender 中做。要从新剖面重起需省略该选项。`--materialx` 只接受同名标准表面常数，引用图与包含文件不在交换范围。
- `forms/*.npz` 记录源点、UV、法线、近远三角索引。`source_map.npz` 从发布顶点回到这些点，`*.anchor.npz` 从派生件中心线或贴边回到母面。`reserve` 保留凹凸、边距、材料域与覆盖通道。`near/far` 保存切空间法线，`grain_*` 保存方向斜率、色调和磨损。GLB 有实际 Mikk 切线，第二纹理坐标编码手性和物料定位。`edition.json` 分开登记运行与源件摘要。新机重建可因细分浮点和图集排布出现文件差异，禁止混装版次。
