# 游戏运行与资产检视

Godot 4.5 Forward+，Metal / Vulkan 与 Jolt 3D。主场景由 [project.godot](project.godot) 指向 [ShorelineWorld.tscn](art_lab/shoreline_world/ShorelineWorld.tscn)。以下从仓库根目录启动。其他环境把 `GODOT` 换为本机可执行文件。

[选工坊与输入](#固液相界检视台) · [自由操纵](#free-hand) · [光面和分枝](#optical-form) · [单原子](#检视独立原子) · [试场与场景](#shoreline) · [从画面查实现](../docs/art_assets/v2/generative_presentation.md#reuse-map)

```sh
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot
# 首次检出或需要重建导入缓存时执行
"$GODOT" --headless --path game --import
```

<a id="shoreline"></a>
## 海岸与遗迹开放世界（默认主场景 · ShorelineWorld）

[两级模块化规范与验收](../docs/art_assets/v2/shoreline_modular_kit_spec.md) · [Batch 7 沙滩与草甸对比总板](../docs/art_assets/evidence/shoreline/batch7_open_world_beach_meadow_audit.jpg) · [L2 拼装验证板](../docs/art_assets/evidence/shoreline/modular_l2_prefabs_and_kitbash_proof.jpg)

```sh
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 \
    res://art_lab/shoreline_world/ShorelineWorld.tscn
```

- **移动与视角**：`WASD` + `Space` 移动与跳跃；`V` 在 **360° 第三人称自由环视**与 **52.5° 俯视 2.5D 战术视角**间切换；鼠标滚轮缩放距离。
- **检视控制**：`0–6` 切换预设视点；`C` 一键切换 `PURE_CLAY` 全局白模；`H` 显隐 HUD。

## 开阔 3D 废城俯瞰场景（方案 A · 第三人称自由视角）

[施工与验收台账](../docs/art_assets/v2/overlook_world_plan.md) · [白模对照](../docs/art_assets/evidence/overlook_world/clay_vs_lit.jpg) · [360° 四宫格](../docs/art_assets/evidence/overlook_world/vista_360_board.jpg)

```sh
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 \
    res://art_lab/overlook_world/OverlookWorld.tscn
```

- **移动与环视**：`WASD` 沿镜头水平方向行走、`Shift` 奔跑；左/右鼠标拖拽（或方向键、`Q`/`E`）360° 自由环视，鼠标滚轮缩放距离（`2.4–12.0 m`）。
- **视角与检视**：`0` 切回第三人称自由跟随、`1–5` 切换主视野 / 上廊俯瞰 / 悬崖深谷 / 180° 反向 / 近景水池特写；`C` 一键切换 `PURE_CLAY` 全局白模；`H` 开关左上角帧时 HUD。

## 固液相界检视台

[PhaseFrontStudio](art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn) 的 `--desk N` 按[检视组配置](art_lab/atomic_studio/hydric/phase_desks.json)选择初态和输入。下列编号只用于这个工坊。[FreeHand](#free-hand) 和 [FormStudio](#optical-form) 各有独立入口。

[蓄势与骤放](#coil-snap) · [冰石回旋与释放](#ice-orbit) · [运动与接管](#motion) · [空气](#air) · [燃烧](#combustion) · [现象取得](#phenomenon) · [活火](#live-flame) · [火流折返和收回](#flame-waves) · [积水、雪与霜](#water-heat) · [固液与结构的图录](../docs/art_assets/v2/README.md#matter) · [早期检视场景的去向](#已合并或退役的旧研究入口)

<a id="coil-snap"></a>
### 蓄势、骤放与打断 · 507–509

[本地看片](../docs/art_assets/evidence/coil_snap/review.html) · [四格和输入记录](../docs/art_assets/evidence/coil_snap/README.md) · [能力卡](../docs/art_assets/v2/generative_presentation.md#coil-card)

```sh
GODOT="$PWD/.local/godot/Godot.app/Contents/MacOS/Godot"
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 507 --pause --mute --clean
```

- 507 收紧后投放，508 只收已有火，509 也收后来进入的火。空格播放，`.` 单步，`R` 重来，`C` 切白模，`F9` 切组织画法。手动按 `Enter` 接管并松手，`Delete` 接管并打断。507 在约第 56 步、508 在约第 209 步试同刻两种操作。提前接管会停止后续预录输入。
- 旧图可在相同命令中改为 `--desk 503 --observe-coil bend` 或 `--desk 449 --observe-coil draw,return`。这只按局部用途观察原有作用，不授权新后继。503 默认较远，证据片另统一到 507 镜头。
- 光面改开 [FormStudio](art_lab/atomic_studio/optical/FormStudio.tscn)，用 `Tab` 选边锋，`C` 切白模、明度与实色。按住空格收紧，松开展开，按住时用 `Delete` 打断。

<a id="ice-orbit"></a>
### 冰石回旋与释放

[本地原速评议](../docs/art_assets/evidence/ice_orbit/review.html) · [同机位和输入记录](../docs/art_assets/evidence/ice_orbit/README.md) · [运动支配与接管](#motion)

沿用已构建的原生库和已导入的资源。从仓库根目录运行。

```sh
GODOT="$PWD/.local/godot/Godot.app/Contents/MacOS/Godot"
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 502 --pause --mute --clean
```

- **看三条去向。** `501 / 502 / 503` 依次维持、只撤限界、全部松手。`504 / 505 / 506` 将参照向另一侧倾斜。六组均用固定远景，影片上排近景沿用 210 的镜头。空格播放，`C` 切白模，`H` 显示操作面板，`R` 重来，`[` 和 `]` 切相邻组。
- **亲手改动。** 选 501 或 504，暂停时按 `.` 走一步，`Shift + .` 走十步。第 150 步末按 `B` 停止后续录入，保持不动、把“限界”拖到零或按 `Enter`，再继续。第 96 步就接管会同时截停后续转向。接管也会取消第 240 步的自动暂停。切组重跑可作目测，逐步精确对照请分别从干净的物理空间起跑。
- **对照余火。** 直接换用[原火流组](#flame-waves) 441、447、445、448、449、446。片中截取第 199–426 步。

<a id="water-heat"></a>
### 积水受热、雾和雪霜

在根目录运行。更新过原生源码的工作区需先重建，尤其是空气扫掠和汽化读数。下列命令沿用已经导入的游戏资源。

```sh
sh game/world_law/capabilities/quadrature/build.sh
.local/godot/Godot.app/Contents/MacOS/Godot --path game --rendering-method forward_plus \
    --resolution 1920x1080 res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 477 --mute --clean
```

- **完整循环**　477 原机位，478 只移开一处石棱，497 近看地面，498 侧看上升与最后的落水。465–468 看积雪与再冻，469–472 看凝水成雪，473–476 看干痕、薄冰、水膜和附着霜。[本轮实机](../docs/art_assets/evidence/water_heat/README.md) · [S1–S3 原片](../docs/art_assets/evidence/snow_frost/README.md)
- **对照**　479–482 换底材，483–486 换存量。487–490 不加热、弱热、强热和移动热端。491 看薄水露底，492 看石棱旁回流。493–496 改侧风和主动取热。499 与 500 只差一面隔板。
- **同一步检视**　`[` 和 `]` 切组，`R` 重放，空格暂停，句点单步。按 `C` 看白模，`L` 轮换照明。从参考光按四次 `Tab` 看相内光程，带支撑检视的组从参考光按 `Shift+Tab` 看相对熔点的热分布。按 `F7` 开关悬雾，`Shift+N` 开关空中液滴，`N` 开关雪和地面覆盖，`F8` 开关沸泡、短波纹及其他伴随细节。键位只适用于相界台。

<a id="free-hand"></a>
### F-E · 第三人称自由操纵

双击 [FreeHand.command](../tools/FreeHand.command) 或在仓库根运行 `./tools/FreeHand.command`。也可直接运行 [FreeHand.tscn](art_lab/atomic_studio/hydric/FreeHand.tscn)。启动器支持 `--desk 2` 直接去炭盆，另有 `--clean`、`--mute`。默认没有演示输入。[原速实操与边界](../docs/art_assets/evidence/free_hand_play/README.md)

- 回车捕获鼠标，Esc 撤手并释放。WASD 移动，Shift 跑，鼠标、按住中键拖动或方向键瞄准。按住 Alt 环视，Alt 加滚轮调镜距。普通滚轮调作用点深度，减号和等号调整开度。
- 左键或 I 供火，右键或 O 牵引进入范围的火流，E 引导上方反向，Q 只取按下时的火。按住各自施力，可单独松开。F 推风，G 旋风，空格托引物质，B 回旋。以上是共用操作。浅水和涌流另有独立的送水、承托与旋卷。
- 金色标记为供给，X 切换随朝向、随身、瞄准，Z 固定或解开。青色标记为作用点，Tab 固定或解开。V 按可见存量取深度，Shift V 只取表面，T 附着可用普通刚体。超出地面铜线、被挡或耗尽后松手重试。
- F1 长廊、F2 炭盆、F3 浅水、F4 凝冰、F5 散岩、F6 横风、F7 涌流。Mac 可能需要同时按 Fn。换场与 R 会重建当前世界，P 暂停。斜杠看帮助，H 隐藏界面，J 气流示踪，M 观察采样，1 运动、2 放热、3 焰面、4 实色，C 白模。

**亲手控制一股水**　运行 `./tools/FreeHand.command --desk 7`。单按 U 看自然射出和下坠。加 L 抵重，Y 沿瞄向送出，N 绕瞄向旋卷，四个键可分别松开。可先按住 U、L、Y、N，短暂松开 Y 再按回，看前股抛出、后股追上。松 U 停供，最后松开其余键。朝左侧的柱子转向可以撞击。按住 Alt 再按方向键只环视，松 Alt 回到瞄准。F3 浅水可用空格提取存水，松开空格后接 Y、L、N，不随手增加水量。F7 的出口在身边，可用 Z 留在原处。过量来水、瞄空与松手后的落水都留在当前现场。[原分布与白模](../docs/art_assets/evidence/water_motion/README.md) · [主体和离面四路](../docs/art_assets/evidence/water_body/README.md)

F7 固定使用扁椭圆口，适合看翻面和断供。[圆口与施力轴对照](../docs/art_assets/evidence/water_body/README.md#outlet)为离线重放的工坊实验。要看已有材料怎样聚起、涌成柱或卷成浪，用下方相界工坊的 `PhaseFrontStudio.tscn` 启动命令，把组号换成 `--desk 81`、`--desk 82` 或 `--desk 86`。相界工坊中 F8 可隐藏或恢复离面细节，真实飞水仍保留。

**看水、冰与火光**　运行 `./tools/FreeHand.command --desk 3`。按住空格托起浅水，方向键略向上抬。按住 Alt 环视，滚轮靠近，隔着水看廊柱和地上的铜线。短按 I 送出火，再看火离开后水面的光。松开 Alt 和空格，F4 换冰，重复刚才的动作。要逐步看薄壳与液芯，按下方相界工坊的命令运行 `PhaseFrontStudio.tscn`，将组号改成 `--desk 89`。另可试 96 的再次冻结与 116 的浪尖。[同机位改前、改后和原速记录](../docs/art_assets/evidence/phase_light/README.md)

<a id="flame-waves"></a>
### 火流 W1–W5 · 固定火源与收回余火

[同机位原速与分组](../docs/art_assets/evidence/flame_waves/README.md) · [技术路线](../docs/art_assets/v2/combustion.md#flame-waves) · [输入](data/magic_v0_5/flow/assemblies.json)。首次运行或更改过原生源码，先按[构建说明](#flame-handoff)更新原生库、导入资产。在根目录运行。

```sh
.local/godot/Godot.app/Contents/MacOS/Godot --path game --rendering-method forward_plus \
    --resolution 1920x1080 res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 441 --mute --clean
```

- **固定出口**　441 分步施力，442 从头一起开，443 只供火，444 加局部牵引。445–449 比较停供后的去向，450–463 改区域、方向、开度、障碍和空气采样。用 `[`、`]` 切组，`R` 重放，空格暂停，`.` 单步。
- **改开度和位置**　441 按 `H` 显示面板，按住 `Shift` 拖动滑块只改该项开度，保留自动松手。按 `B` 接管后，剩余开关由自己控制。想单独收拢时，在第 4 秒附近把 `return` 拉到零。可暂停调整。`P` 轮换到副锚，右拖平移，`Shift+右拖` 旋转。时窗从起手算，错过后重开不会续期。
- **自己放置出口**　改用 `--desk 464`。在画面中按住 `Ctrl` 或 `⌘` 加左键，从落点起手。保持按下超过 4 秒看停供后的余势。移动鼠标会带走出口，滚轮调深度，`-` 和 `=` 调总强度，松手撤销本次动作。这组没有自动关闭 `return` 的操作，后段可以同时受牵引和直线引导。
- **看同一步**　`Shift+F5` 为活火与速度，`Shift+F6` 为当步放热，`Shift+F7` 为去色焰面。再次按下对应键返回实色。`C` 切换全场白模。

<a id="flame-recovery"></a>
### F-D 回补 · 同材传火与自由操纵

[原速、四路同屏与限制](../docs/art_assets/evidence/flame_recovery/README.md) · [构筑](data/magic_v0_5/flow/assemblies.json) · [场景](art_lab/atomic_studio/hydric/phase_desks.json) · [木料](art_lab/atomic_studio/hydric/specimens.json) · [参照输入](art_lab/atomic_studio/hydric/input_tracks.json)

在根目录运行。首次打开或改过原生源，先按[下方步骤](#flame-handoff)构建、导入。已更新原生库的工作区直接启动。

```sh
.local/godot/Godot.app/Contents/MacOS/Godot --path game --rendering-method forward_plus \
    --resolution 1920x1080 res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 400 --mute --clean
```

- **看风和接火**　400 左侧先点火，3 秒后送风。401、402 只换空气格距。403–408 比无风、隔板、湿木、反向、加距与减少供火。409–411 从已有火出发，含无施法的环境来风。
- **自己取火**　把 `--desk 400` 换成 `--desk 427`。对准炉口上方，按住 `Ctrl` 或 `⌘` 加左键拖动，滚轮调深度，松手撤力。空处按下再扫入火中也不会补取。412–426 比较一次取用、持续接取、再取、交错与失手。422 的第二次只选一回。
- **自己转向**　440 等待输入，起手后保持一秒以上才能看到额外供给。428–439 可按 `H` 显示面板，按住 `Shift` 拖滑块只改开度，`B` 接管，`P` 换到副锚，右拖移动，`Shift+右拖` 旋转。对照 `G` 撤运动、`Shift+V` 撤创生、`Enter` 收手。输入不会重开时窗。
- **看运动**　`[`、`]` 切组，`R` 重放，空格暂停，`.` 单步。依次用 `Shift+F5` 看活火与速度、`Shift+F6` 看实际放热、`Shift+F7` 看火焰白模，`C` 看全场白模。再次按键还原。橙色表示一次选取的记录，不能单凭颜色判断当前是否受力。

<a id="flame-handoff"></a>
### F-D · 取火、传火与大范围引导

[原速录像与同机位对照](../docs/art_assets/evidence/flame_handoff/README.md) · [技术交接](../docs/art_assets/v2/combustion.md#flame-handoff) · [构筑](data/magic_v0_5/flow/assemblies.json) · [检视初态](art_lab/atomic_studio/hydric/phase_desks.json) · [手势](art_lab/atomic_studio/hydric/input_tracks.json)

在仓库根目录运行。先退出使用旧原生库的实例。首次导入用 Godot 4.5.1，构建过本轮原生库的工作区可以直接启动。

```sh
export GODOT="$PWD/.local/godot/Godot.app/Contents/MacOS/Godot"
sh game/world_law/capabilities/quadrature/build.sh
"$GODOT" --path game --headless --import
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 \
    res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 372 --mute --clean
```

- **看一整轮**　372 用固定全景，录像另用移动观察机位。命令中的 `--clean` 先隐藏面板，按 `H` 可随时开关。左拖环视，中拖平移，滚轮拉近。空格暂停，`.` 单步，`R` 重放，`[`、`]` 切组。按 `Shift+F5` 看活火和速度，`Shift+F6` 看当步放热，`Shift+F7` 看焰面白模，`C` 看整场白模。再按相同键还原。
- **自己取火**　直接启动 `--desk 373` 或 `--desk 374`。在炉口上方按住 `Ctrl` 或 `⌘` 加左键，往上带起，再迅速拖到下一处木片表面，停留片刻再松手。拖动中滚轮调深度。等木片自己燃起再抓第二次。373 只取起手时圈到的火，374 按住期间持续接取。抓空、离得太高或半途耗尽都可能失败。选点依当前纵深，不吸附燃料。
- **试着改变结果**　372 按 `H` 调出面板，按住 `Shift` 拖动右侧滑块，可以保留自动手势、只改一路开度。先在第二次取火前把 `lift` 关到零，观察最右侧。按 `R` 重放，试着只关 `feed` 或 `sweep`。直接拖滑块会接管手势。按 `B` 接管输入，右拖移动施力参照，`Shift+右拖` 旋转，`P` 切到副锚可改变引导区。接管不会延长已准入时窗。按 `Enter` 提前收手，`G` 开关运动干预，`Shift+V` 开关创生供给。
- **换条件复查**　375–378 查来源，379–385 与 399 查传火，386–394 查取用、转向与阻挡，395 查双锚分合，396–398 查薄板两侧。各组只定义初态和输入。[所有入口与限制](../docs/art_assets/evidence/flame_handoff/README.md#desks)。

<a id="flame-realtime"></a>
### F-C · 让火势在空中折回

[同机位原速、改输入与实测范围](../docs/art_assets/evidence/flame_realtime/README.md) · [右侧操作面板](../docs/art_assets/evidence/flame_realtime/controls.jpg) · [技术交接](../docs/art_assets/v2/combustion.md#flame-realtime)

从仓库根目录运行。更新过原生库的工作区可直接启动场景。从较早版本切换时先退出旧实例再构建，即使颗粒包版本相同，旧库也可能没有逐份释放读数。初次打开新工作区先让 Godot 完成资源导入。

```sh
export GODOT="$PWD/.local/godot/Godot.app/Contents/MacOS/Godot"
sh game/world_law/capabilities/quadrature/build.sh
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 \
    res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 365 --mute
```

1. **看全段**　`--clean` 隐藏面板，与录像同构图。`H` 随时切换。362 炉火，363 喷涌，364 横浪，365 回引。`[`、`]` 前后切换，左拖自由转镜。`R` 重放，空格暂停，`.` 单步，`T` 换速。
2. **看同一刻**　在 365 的约 3.5 秒暂停。`Shift+F5` 看还有多少火、往哪里走，`Shift+F6` 只看这一步在哪里释放，`Shift+F7` 看关掉布景、烟、伴光与辉光的焰面白模。再按当前组合键还原。`C` 单独切整场白模。
3. **改输入**　等低处的火扫到右侧，按 `B` 接管后续手势。默认“施力”参照带着供给口，右拖移动，`Shift+右拖` 旋转，`Ctrl+滚轮` 调纵深。按 `P` 轮到“副锚”或直接点它，同样操作能改变两片引导区。时窗和剩余额度仍有效，接管太晚可能已经没火可接。
4. **分开调**　右侧 `spark` 和 `out` 分别调小范围和短折线供给，`train` 和 `back` 分别调低处和高处的牵引。按住 `Shift` 拖滑杆可以保留录制的手势。`Shift+V` 开关两路供给，`G` 开关运动干预，`Enter` 松手。重放会保留 `G` 的设置，供给会重新打开。切去别组再切回可恢复该组初态。
5. **对照**　366 去掉上方引导，367 提前断供，368 同时去掉这两项。369 平移引导区，370 在 363 的喷口前放板，371 在 365 中只留第一处供给。输入见[检视组](art_lab/atomic_studio/hydric/phase_desks.json)，组合与时窗见[构筑源](data/magic_v0_5/flow/assemblies.json)。

<a id="live-flame"></a>
### 活火 · 自然生灭、内部火流与直接操纵

[原始运动、白模与参考光](../docs/art_assets/evidence/flame_motion/README.md) · [火流交接](../docs/art_assets/v2/combustion.md#flame-motion) · [复拼与授权](../docs/v0.5/flow_contract.md#live-flame) · [初交留档](../docs/art_assets/evidence/live_flame/README.md)

当前颗粒包版本为 `0x49493415`。旧库需先退出实例再重建。在已构建的本机工作区运行最后一行即可。场景独立于默认世界。

```sh
export GODOT="$PWD/.local/godot/Godot.app/Contents/MacOS/Godot"
sh game/world_law/capabilities/quadrature/build.sh
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 338
```

- 从 338 看火流卷回，先按 `Shift+F5` 看运动分布。亮端是位置，尾线显示速度，暖色标记一次取用留下的资格。再按一次退出。按 `C` 切白模，`H` 隐藏面板。暂停后仍可切换。按 `]` 到 339 固定参照，340 撤掉边界，`[` 返回。
- 341–343 共用 338 的编排和手势，分别放整板、窄板和中途撤板。344 和 345 看线状供给停止后松手与制动的差别。336／337 与 346／347 用两种手势比较一次取用和持续接取，换手势未改条款。
- 319 不施法，持续十秒。322 一次牵离，323 持续接取，331 只改空气。324 加逆风，325 在途中加板。326 和 327 先伸手再生火，专门查空抓。
- 320、321、333、334 和 335 复用同一份供给图。后两组只有右侧供给开度不同。[接触传火更新后](../docs/art_assets/evidence/flame_handoff/README.md#contact)，两边都能续燃，可比较起燃时间。328 同时接住两种来源，329 两处牵引，330 换成边界加转动。
- `R` 重放，空格暂停，`.` 单步，`T` 换播放速度，`C` 切白模。`B` 接管后按 `P` 选副锚，右拖改位置，`Enter` 松手。按 `G` 开关运动干预，`Shift+V` 开关创生供给。`Shift+F1`、`Shift+F2`、`Shift+F3` 分别查看明焰、伴光和炭屑的贡献。仅切换表现不会改变取用结果。

<a id="phenomenon"></a>
### 现象 · 识别、取得和独立支撑

[同机位白模、实色和撤项](../docs/art_assets/evidence/phenomenon/README.md) · [技术路线](../docs/art_assets/v2/phenomenon.md) · [换输出和上限](../docs/v0.5/flow_contract.md#phenomenon)

从仓库根目录执行。首次使用或从旧版切换时按下列命令重建原生库。已经构建的工作区只需运行最后一行。

```sh
export GODOT="$PWD/.local/godot/Godot.app/Contents/MacOS/Godot"
sh game/world_law/capabilities/quadrature/build.sh
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 305
```

- 先看 305 右侧原本没着火的三片薄木，按 `]` 到 306 提前断供。`[`、`]` 前后换组，`R` 重放，空格暂停，`.` 单步。切到 308 和 309，看同一股余流的做功与停用。
- `C` 切白模。`F5` 切示踪。取用时的空圈标出上一次实际选中的格点，金点标出当前有余额的支撑位置。右侧读数依次是剩余量和累计实得量。启动也可追加 `--pause`、`--clay` 或 `--clean`。
- 在 304 离开焰根后按 `B` 接管回放，按 `P` 切到“副锚”，右拖改位置，`Enter` 松手。移动过远会失去支撑。试试 307 的横风，或在 308 单独关闭 `K` 的加热，看没有水汽时如何分辨风。关掉 `G` 的运动干预会影响原风和支撑输出。要保留回放手势、仅撤掉一路，按住 `Shift` 将对应滑条拖到零，已释放的份额不会因重新开大而复活。
- 换世界初态看 310–318。试验器皿为空，摆放来自 [检视组](art_lab/atomic_studio/hydric/phase_desks.json)，木料、热石来自[样本](art_lab/atomic_studio/hydric/specimens.json)。不会根据器皿、目标种类或机位派发火焰。

<a id="combustion"></a>
### 主线Ⅳ · 燃烧与火焰

[白模与参考光](../docs/art_assets/evidence/combustion/README.md) · [重组给热、供料、气流](../docs/v0.5/flow_contract.md#combustion) · [接入另一处世界](../docs/art_assets/v2/combustion.md#handoff)

[Ⅰ–Ⅳ 收束后的对照与帧时](../docs/art_assets/evidence/shared_world/README.md) · [装配与独立步进](../docs/art_assets/v2/shared_world.md#handoff)

从旧版本切换时先退出旧实例，按前两行重建。第三行启动工坊。首帧画完后保留约 0.55 秒的“准备中”画面，期间不运行模拟、施法或计费。空格可直接开始，`--pause` 保持暂停，切组先呈现初态，不重复额外等待。逻辑回归走 `--headless`，画面与绘制成本需要正常图形设备。

```sh
export GODOT="$PWD/.local/godot/Godot.app/Contents/MacOS/Godot"
sh game/world_law/capabilities/quadrature/build.sh
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 294
```

- 先看 `294` 撤手留火。按 `[`、`]` 到 `292` 看同一组端口在半空供料，`293` 看参照拉开。想分清普通燃烧与空间供能，看 `273` 热石、`281` 通风关闭时给热、`282` 只给燃料和 `283` 补一个短热源。试试在 `284` 按 `G` 再按 `R`，对照有无横风。在 `301` 按 `K` 再按 `R`，同一块板和载荷会失去外部给热。
- `空格` 暂停，`.` 单步，`H` 面板，`C` 白模，`R` 重放并保留气动力与换热开关。重新选择组号还原。按 `G` 开关外加力、`K` 开关外部换热、`Shift + V` 开关可燃气来料。供水另用 `V`。关闭输入不会清理已进入现场的物质或余热。
- 纯空气干预可在空处 `Ctrl / ⌘ + 左拖` 重新开始，滚轮调深度，`− / =` 改强度，松手撤去。按 `B` 接管后用 `P` 换参照，右拖移位，`Shift + 右拖` 转动。按 `Enter` 撤手。
- `Shift + F1 / F2 / F3 / F4` 分别开关可见明焰、投光、余烬和材料热色。单按 `F6 / F7 / F8` 分别查看热折射、水雾、烟炱的作用。可见开关不参与求解。

<a id="air"></a>
### 主线Ⅲ · 空气与分散介质

[同机位白模与实材、原速录像和读数](../docs/art_assets/evidence/air/README.md) · [自己复拼](../docs/v0.5/flow_contract.md#air) · [可用尺度与边界](../docs/art_assets/v2/air.md)

从仓库根目录重建原生库并重启实例。首次打开工程时先让 Godot 完成资源导入。

```sh
export GODOT="$PWD/.local/godot/Godot.app/Contents/MacOS/Godot"
sh game/world_law/capabilities/quadrature/build.sh
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 264
```

- `234` 观察开口，可在风到达时按 `U` 撤支承，再按 `R` 重放。`241` 和 `262` 对照轻重片，`243` 和 `245` 对照挡风。`264` 看供热、侧风和缺口。`249` 与 `271` 只把冷端沿深度移开 96 cm。
- `空格` 开始或暂停，`.` 单步，`C` 切白模，`H` 收面板，`[` 与 `]` 切相邻组。`B` 接管，`P` 轮换施力、出口、冷端、热端和副锚，右拖移动，`Shift + 右拖` 改方向。用右侧端口改力度。`G` 开关机械干预，`K` 开关换热，`Enter` 松手。
- 纯运动组可用 `Ctrl / ⌘ + 左拖` 临时换抓点，滚轮调深度，`− / =` 改总强度，松手结束。只针对空气时可以点空白处，从施力参照的深度开始。先在 `234` 等风起来再拖，若接管时右侧端口仍为零，需将其调高。试试拖到两块石头的侧面，隔着石头与直接对准缺口的流路会不同。
- `F4` 风声与接触声，`F5` 中性示踪，`F6` 压差折光，`F7` 湿雾，`F8` 细粉。开关只改读出。`--air` 为兼容的旧组提供局部空气，`--flow-study` 载入自己编译的组合。

<a id="motion"></a>
### 主线Ⅱ · 运动支配

**[主线Ⅱ-D–E · 断后、换相和无形力量](../docs/art_assets/evidence/motion_continuity/README.md)**　[断后换抓点](../docs/art_assets/evidence/motion_continuity/break.webp) · [融水去向](../docs/art_assets/evidence/motion_continuity/release.webp) · [接触分层](../docs/art_assets/evidence/motion_continuity/wear.jpg) · [手动指物](../docs/art_assets/evidence/motion_continuity/hands.jpg)

**[主线Ⅱ-A–C · 念动与运动支配](../docs/art_assets/evidence/motion/README.md)**　[原速对照](../docs/art_assets/evidence/motion/motion.mp4) · [同机位白模与参考光](../docs/art_assets/evidence/motion/paired.jpg) · [自己复拼](../docs/v0.5/flow_contract.md#motion)

从仓库根目录运行。主线Ⅱ更新了原生干预记录，旧库需重建，已运行的实例需重启。

```sh
export GODOT="$PWD/.local/godot/Godot.app/Contents/MacOS/Godot"
sh game/world_law/capabilities/quadrature/build.sh
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 229
```

- `空格` 开始或暂停，`.` 前进一步，`C` 看白模，`H` 收起面板，`[` 和 `]` 切相邻组，`R` 重试。184 与 185 对照施力点，193–195 对照制动，204–206 对照托力分摊，208 与 209 只差一项边界。
- 在 210 按 `B` 接管，右拖移动参照，`Shift + 右拖` 旋转。把右侧“限界”拖到零，或按 `Enter` 松手。`G` 暂停施力，`Delete` 中断。211 只拖“托重”，看左侧外载支撑。
- **229 等待手动输入。** 按住 `⌘` 或 `Ctrl`，在石料上按住左键拖动。滚轮调前后，`-` 和 `=` 减弱与恢复，松开左键再抓另一件。它把射线命中处交给当前图重新取样。纯机械图才有这个输入，具体选中范围和动作由装入的图决定。[外部图的写法](../docs/v0.5/flow_contract.md#follow)。
- 把组号改为 212–214 看断后的去向，215–220、231 看加热、冻结与补料，221–222 看冲撞。223–225 看拖行，226、227 和 232、233 看群体与视距，228 安静持有，230 超重拒绝。带 `--pause` 可从第一帧开始看。
- `F1`、`F2`、`F3`、`F4` 分别切换擦痕、细屑、扬尘和接触音，`Z` / `Shift + Z` 逐项独看或返回。既有冰屑、冰粉由 `Q` 与逗号控制。`M` 总静音。切换只影响表现，已发生的碰撞不补播。
- 工坊记录的是初态和输入。外部 `--flow-study` 从手动模式开始，不跟随组内预录的参照运动或松手时刻。运行入口沿用上方相界工坊。
- `M` 切换静音。暂停时已响起的撞击声会自然收尾。离线抓图或限帧退出时可以加 `--mute` 静音启动。

**[E · 普通石材、冰和金属](../docs/art_assets/evidence/material_handoff/README.md)**　[换热与隔热](../docs/art_assets/evidence/material_handoff/pour.webp) · [断面](../docs/art_assets/evidence/material_handoff/split.jpg) · [卸载与重熔](../docs/art_assets/evidence/material_handoff/metal.webp) · [斜俯视](../docs/art_assets/evidence/material_handoff/distance.jpg) · [交接、版本和边界](../docs/art_assets/v2/matter_foundation.md#handoff)。

构建原生库后用下面的命令。第 176 组按空格浇铸，换 177 只关闭石材传热。想看不同石块如何改变熔流，换 182 和 183。槽壁、端石和台阶均可独立受力。第 165 组在落锤前用 `Alt / Option + 左键` 改变落点，石材也可点。第 169 组在第 178 步附近暂停，看锤离开后留下的弯曲，再继续到局部重熔。组内热端和供给只设置干预。

```sh
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 176 --pause --clay
```

普通中庭可用 `res://art_lab/courtyard_slice/CourtyardSlice.tscn -- --material-stock` 单独试接八件落石，沿用原网格位置并按实际体积建账。只替换这批自由石料的归属，不改变默认关卡的质量设定和旧池。此选项只检验实体接入与重开。

**[结构、断裂与再生 · B–D](../docs/art_assets/evidence/structure_evolution/README.md#repair)**　[重力与撤力](../docs/art_assets/evidence/structure_evolution/repair/gravity.jpg) · [同一块冰受损、补水与复载](../docs/art_assets/evidence/structure_evolution/repair/return.webp) · [白模与连通体](../docs/art_assets/evidence/structure_evolution/repair/sections.jpg) · [实际接合与重放边界](../docs/art_assets/v2/structure_and_custody.md#repair)。

**[实体与接触 · A](../docs/art_assets/evidence/contact_support/README.md)**　[同机位前后](../docs/art_assets/evidence/contact_support/revision.jpg) · [改变支点或外载](../docs/art_assets/evidence/contact_support/support.jpg) · [技术边界](../docs/art_assets/v2/structure_and_custody.md#contact)。[旧片](../docs/art_assets/evidence/structure_world/README.md)的机械破坏结论已经退回。A 的录制只观察完整体受载、失稳与融穿。B–D 改用局部材料传力、损伤及剩余连接。

首次运行先按本节下方的命令重新构建原生库。用 `--desk 158` 看同一块冰从受击到复载，再看 159 不取热。用 `--desk 156` 看自由排水，对照 133 和 157。

```sh
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 158 --pause --clay
```

按空格播放，`C` 切换白模和参考光，`I` 按连通体着色，`H` 隐藏操作面板。`.` 单步，`Shift+.` 十步。切换到相邻输入用 `[` 和 `]`。要改变落点，移动施力参照后按 `E` 新增配重。支座操作按登记顺序，`U` 切末个，`Shift+U` 切首个。

- **118–121、141**　118 等角色走上去再用 WASD，119 提前停料。120 和 121 同一落差只改落点。141 的角色落在正融开的接缝上，托举和制动也对融水生效。
- **122–130**　122、123 改球重，124、125 改高度。126、127 看支座间距和局部融薄。128 在配重静止后按 `U`，再与 129 自动撤支、130 局部加热比较。
- **131–133**　观察原接触、局部加热和再次取热。132、133 的托举和制动都覆盖融水。133 在第 622 步后按 `K` 可阻止余下的主动取热，按 `I` 对照实际连通体。
- **134–140**　134、135 用 `O` 开关刚体委派。136–138 换成晶簇、偏侧供料与贴面续长。139、140 只改小球高度，检查实际净空。
- **142–146**　142 与 129 对换撤掉的支点。143、144 比较双侧和单侧配重。145、146 让角色先落稳，再分别撤一座、撤两座。面板显示外载接点、持续支撑力估计和本步撞击冲量估计。
- **147–150、155**　两端分开生成，用于检视相向供料。147 无来水，148、149 缩短或延长补水，150 加重外载。155 在 149 上降低取热。第 379 步共同撤力。用 `I` 看是否相连，接着看能否接住自重和配重。临界薄层在不同重放里可能断开。
- **151–154**　151 横向入射。152–154 都在第 287 步从左侧投同一颗球，对比第一次不撞、从右斜入或换一侧入射。`Q`、`,` 和 `M` 可分别撤去碎屑、霜粉与声音。
- **156、157**　与 133 对照。156 只托固相，157 从第 578 步撤去两相的托举与制动。第 631 步看低处和缝里还剩什么。按两次 `Tab` 从参考光切到液相，保留支点与外物。受托的碎冰此时看不见。面板左下列出本步抵重、随动制动各自对液相和固相实际施加的冲量大小，单位 N·s。
- **158–163**　158 先用来球击断，再用热源融宽断口。第 175 步撤力，205 供水，227 取热，297 断水，329 停冷，392 加配重，442 再加热。第 204、244、390、438、482 步切换白模与连通体。159 无取热，160 无补水，161 减少来水，162 推迟取热，163 偏移出口。支座保留，结果随接触变化。

118–183 默认接入实体接触。也可对没有启用接触的输入使用 `--desk 110 --world`，再看 111。检视编号仅选择输入。

`Tab` 正向、`Shift+Tab` 反向依次检查参考光、固相、液相、分相、相内路径、连通体、液速、截面受力、弹性位移和相对熔点。连通体及最后三项需要接入世界。受力的青、金、红对应局部强度比 0.4、0.85、≥1，红色处仍可能有其他承力路径。位移同色对应 0.8、1.7、≥2 mm。温度的蓝、灰、橙分别指低于熔点、换相区间和高于熔点。可按 `X` 对照剖面。

**[第 3 批固体造型与生长 · 102–117](../docs/art_assets/evidence/solid_morphology/README.md)**　[实机](../docs/art_assets/evidence/solid_morphology/solid_morphology.mp4) · [撤项](../docs/art_assets/evidence/solid_morphology/change_one_input.mp4) · [自己复拼](../docs/v0.5/flow_contract.md#solid-growth)

使用下方构建命令后，将最后的参数换为 `--desk 106 --pause --clay`。空格起停，`.` 走一步，`Shift+.` 走十步，`C` 在白模与材质之间切换。`H` 隐藏面板。用 `--clean` 直接看证据中的取景。按 `[` 和 `]` 换组，按 `PgUp`、`PgDn` 翻页。重新点选组号恢复这组初始设置。

- 102–105 看截面如何影响体积。105 先停供，再换向，再供料，最后撤托。试着在第一次停供时用 `G` 关受力。
- 106、107 看地面增生。106 开始前按 `J` 关定向，保留来料。另开一轮用 `--flow-lps 22` 减少供量。108、109 比较限定厚度和放开厚度。110、111 看第二处支点提前断供留下的缝。
- 112–114 看水沿面再冻。112 前进 26 步后按 `K`，保留最初的冰，撤去之后的主动换热。113 看倾斜面与挂水。114 按三次 `Tab` 切到分相，`X` 剖开，Shift 加滚轮移动切面。青绿表示液体，灰蓝表示冰。
- 115 先看第 95 步的原位冻结，再看补料、换向、停供。第 236、265、288 步可对照局部融化和再冻。116、117 比较创生和库存。117 加 `--flow-empty` 可看缺水。库存与创生两路有各自通过准入的供给上限。

**[第 2 批固液相变 · 第 89–101 组](../docs/art_assets/evidence/phase_continuity/README.md)**　[完整实机](../docs/art_assets/evidence/phase_continuity/phase_continuity.mp4) · [剖面](../docs/art_assets/evidence/phase_continuity/through_ice.mp4) · [只改一项](../docs/art_assets/evidence/phase_continuity/change_one_input.mp4) · [相态筛选](../docs/v0.5/flow_contract.md#flow-phase-filter)

按下方命令重建原生库，启动参数用 `--desk 89 --pause`。按三次 `Tab` 切到分相，`X` 剖开，空格走停。按 `.` 单步。按 `[` 和 `]` 换组，`PgUp`、`PgDn` 翻组页。普通左拖滑条会接管输入。在按图自动演进的组，**按住 Shift 开始左拖滑条**只改这一条的操作上限，保留其余录入动作和入口开关。开度为零不跳过前置过程的计时。重新点组号恢复初始输入。

- 89 先播放一遍。重新选组并暂停，将 `heat` 用 Shift 左拖至零，再看第 210 步。另一轮只关 `again`，看第 242 步。三次分别看到开口排水后再冻、留芯、排水后仍流动。
- 90–94 依次复看涌柱、弯流、旋环、水幕和浪。93 与 100 改变移动边界的时机，92 与 101 改变第一次取热的强度。95、98、99 对照接触、脉冲与错开。
- 96 在第 198 步暂停，Shift 左拖 `heat` 到零，比较撤去第二次供热后的再聚。此对照较慢。97 在下落前只关 `heat`，看完整冰体如何落地。需要改动锚点时用 `B` 接管。

**[第 1 批液体运动 · 第 81–88 组](../docs/art_assets/evidence/liquid_motion/README.md)**　[连续改形](../docs/art_assets/evidence/liquid_motion/one_batch.mp4) · [改一项输入](../docs/art_assets/evidence/liquid_motion/change_one_input.mp4) · [自己复拼](../docs/v0.5/flow_contract.md#flow-motion)

按下方命令重建原生库后，将末尾改成 `--desk 87` 直接看同一批水连续接力。也可以从 IceAtomStudio 按 `Shift+F10` 进入相界工坊，用 `PgUp`、`PgDn` 翻页点组号。

- 81–86 依次看聚水、涌柱、复弯、环流、展幕与卷浪。试 `--desk 81 --flow-litres 8`、`--desk 84 --flow-lps 27` 改库存和供量。借水组加 `--flow-empty` 会报告缺水。启动时可加 `--pause --clay` 看白模。
- 85 在开口出现时按 `B` 接管，按 `P` 切到副锚。右拖移动，`Shift` 加右拖转向，`Ctrl` 加滚轮改深度。观察旧开口能否被后续来水补上。`V` 接管并开关入口，`G` 切换施力，`Enter` 松手，`Delete` 中断。接管会停止后续工坊输入。
- 88 在浪面局部取热。按 `K` 后按 `R` 用原操作重放，比较没有冷源的同一张图。参考光下按 `Shift+Tab` 看液相速度及屏幕投影方向，`C` 切白模，`X` 剖面，`Y` 切正式俯角。

**[Ⅵ-A 回补 H1–H5](../docs/v0.5/thermal_interfaces.md)**　[接触对照](../docs/art_assets/evidence/thermal_interfaces/contact.jpg) · [白模、剖面和观察](../docs/art_assets/evidence/thermal_interfaces/README.md) · [离线复拼](../tools/magic_dsl_v0_5/README.md#heat-at-an-interface)

在仓库根目录执行。更新原生源码后先重建与 Godot 版本匹配的库。首次导入见本页开头。已经运行的实例需要重启才能重新加载原生库。

```sh
export GODOT="$PWD/.local/godot/Godot.app/Contents/MacOS/Godot"
game/world_law/capabilities/quadrature/build.sh
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 68
```

- 比较第 47、68 组的落点脉冲与持续接触，再看第 69、70、79、80 组的角色转向、干地、弹起和换人。按 `I` 可在已连接刚体世界的组查看连通体。用 `K` 关闭施法换热，`Delete` 撤销已启动的构筑。原有的冰不会随之删除。
- 第 61–64 组在同一处从水面、底面、体积和已有相界取热。第 65–67 组继续推水、增厚或融孔。`C` 切白模，`Tab` 三次分相，`X` 剖开。参考光下按 `Shift+Tab` 到液相速度。深蓝接近静止，青色约 0.07 m/s，金色约 0.30 m/s 及以上。
- 第 71–73 组只放入库存和普通物体。看左侧物温与接触状态。第 74 组先结冰再放热物，第 75 组换成金属。第 76–78 组建议附加 `--pause`，按八次 `.`，再切分相和剖面观察完全浸入水中的作用区。
- `R` 重放，`[` 和 `]` 换组，空格暂停，`Shift+.` 前进十步，`H` 收起面板。`--flow-empty` 会让依赖现场存水的输入停在缺水提示。`--flow-study` 接受另一张准入图，原组只提供初始世界和可用绑定。

[Ⅵ-A 技术路线与复拼](../docs/v0.5/material_processes.md) · [实机短片、白模与观察记录](../docs/art_assets/evidence/material_processes/README.md) · [界面](../docs/art_assets/evidence/material_processes/studio.jpg)

`--desk 40` 从悬水开始。水聚起后按 `B` 接管，在水团仍受承托时按 `Enter`。第 41 组换为原地取热，适合重复同一输入。另一轮按 `Delete` 撤销，已进入世界的水继续下落。`--desk 45 --flow-empty` 可以撤走外界降雨。`--flow-empty` 去掉现场初始库存和降雨，仍保留构筑明确取得的创生权。`--flow-study` 接受外部完整图，入口条件仍由所在组提供。

[Ⅴ 六批交付](../docs/art_assets/v2/material_response.md) · [白模、参考光和影片](../docs/art_assets/evidence/material_response/README.md) · [操作面板](../docs/art_assets/evidence/material_response/studio31.jpg) · [雪量与局部风](../docs/art_assets/evidence/material_response/studio34.jpg) · [熔融金属](../docs/art_assets/evidence/material_response/studio36.jpg)

**从第 31 组开始。** 在仓库根目录运行下方命令，或在 IceAtomStudio 按 `Shift+F10`。先按 `C` 看白模，再按 `C` 和 `R` 看相同输入的参考光。按 `J` 后按 `R`，同一入口会长成宽脊。页底点组号恢复物理开关。`]` 依次进入停供续长、转向续生、雪与回流。第 34 组按 `\` 再按 `R` 只去掉局部风。第 36 组在原有固体上接力浇注，换到 37、38 可比较相同圆口的两种材料。

```sh
.local/godot/Godot.app/Contents/MacOS/Godot --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 31
```


[Ⅳ 固体进入共享世界](../docs/art_assets/evidence/structure/README.md) · [同机位落点与供热](../docs/art_assets/evidence/structure/intervention.jpg) · [操作面板](../docs/art_assets/evidence/structure/studio.jpg) · [四批清单](../docs/art_assets/v2/structure_and_custody.md)

**改变负载落点。** 选第 23 组，运行下方命令，空格继续，在台内时间 3.3–3.8 秒暂停。按住 `Option / Alt` 左击右支座上方的冰面，金色释放标记会跟着移动。空格继续。按 `R` 恢复跨中落点，再比较两次。点击改变下一颗竖直落下的配重的水平位置，保留质量、高度和其余录入。按 `B` 接管后不再有预定落锤，用 `E` 手动放置。

```sh
.local/godot/Godot.app/Contents/MacOS/Godot --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 23 --pause
```

**再试第 28 组。** 保持自动输入，按 `I` 检查供料、加热前后的连通体。关 `K` 后按 `R`，撤去主动加热。第 22–30 组默认接入世界，1–21 组保留原模式，在命令末尾加 `--world` 可接入实体接触。

[固液主干检视记录](../docs/art_assets/evidence/foundation/README.md) · [同机位操作对照](../docs/art_assets/evidence/foundation/controls.jpg) · [四组近景](../docs/art_assets/evidence/foundation/assembly.jpg) · [面板](../docs/art_assets/evidence/foundation/studio.jpg) · [方向开关](../docs/art_assets/evidence/foundation/gate.jpg) · [路径取热](../docs/art_assets/evidence/foundation/path.jpg) · [供料与接续的装配方式](../docs/v0.5/flow_contract.md#已有表面与定向供料)

[Ⅲ 早期实机](../docs/art_assets/evidence/accretion/README.md) · [同机位白模和参考光](../docs/art_assets/evidence/accretion/ridge.jpg) · [自行选面续长](../docs/art_assets/evidence/accretion/reaim.jpg) · [Ⅲ 技术交接](../docs/art_assets/v2/accretion_front.md) · [装配附着与取水](../docs/v0.5/flow_contract.md#已有表面与定向供料)

[存水起浪与换热对照](../docs/art_assets/evidence/impulse/README.md) · [首轮悬水和开孔](../docs/art_assets/evidence/phase_front/README.md) · [输入记录](art_lab/atomic_studio/hydric/phase_desks.json) · [复拼一张新图](../docs/v0.5/flow_contract.md#连续出口与固液相界) · [技术交接](../docs/art_assets/v2/phase_front.md)

从 [IceAtomStudio](art_lab/atomic_studio/IceAtomStudio.tscn) 按 `Shift+F10`，或直接打开 [PhaseFrontStudio](art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn) 按 F6。原来的 F10 连续流体检视仍可用。独立启动用下方命令，默认第 31 组看恒流凝生。`--desk 15` 看普通增厚。`--desk 16` 看同一入口的局部定向，`--desk 18` 看路径引流和冻结，`--desk 11` 看融开与再接，`--desk 2` 看闭壳排水。当前精细域内部版本见[驻留与兼容](../docs/art_assets/v2/matter_foundation.md#handoff)。请按本节构建命令更新原生库，再从声明和初态重放。旧版中间状态不可直接读取。

```sh
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- --desk 16
```

本机使用 Godot 4.5.1 Forward+、Metal 与 Apple Silicon。已有本机原生库。首次检出缺库或改动数值核时，使用下方命令从源码构建。需要 C++17 编译器。构建脚本也列出 Linux x86_64 目标，本批没有在该平台实测。若首次导入还没有生成 `moving_interfaces.glsl` 的计算着色器缓存，请用支持 Forward+ 的编辑器打开一次工程。

```sh
GODOT="$PWD/.local/godot/Godot.app/Contents/MacOS/Godot" game/world_law/capabilities/quadrature/build.sh
```

| 操作 | 效果 |
|---|---|
| `1` 至 `6` | 重开涌浪、悬水、水柱、分流、浅滩、偏流，同时恢复施力、换热和定向开关。初始为原速。第 1 组自带现场存水，录入结束后继续运动。第 2–6 组在记录末尾暂停 |
| `7`、`8`、`9`、`0` | 浪脊取水、冰崩、悬水附晶、柱侧附晶 |
| `[`、`]` 或底部按钮 | 循环 183 组。`PageUp` 和 `PageDown` 只切换底部检视组列表。第 11–14 组为冻接回融、冰沿增厚、水幕覆冰和浪脊创生。第 15–21 组依次为展宽、局部定向、升流、循流、横生、融孔和深涌。第 1、7、14、21 组到录入末尾后仍会运动 |
| 第 22–30 组 | 过桥、重压回融、撤去支点、融孔穿落、晶簇受载、晶刃受载、二次供料、冰壳落地、踏上浅冰 |
| 第 31–39 组 | 恒流、停供续长、转向、雪与回流、熔流冷铸、接续浇注、同圆口凝冰与凝铸、凝铸落体 |
| 第 40–45 组 | 松手随物换热、原地换热、持续截雨、只截当前、随动汇聚、停供后结冰 |
| 第 46–52 组 | 角色、配重、绕行，沿介质连续或间歇取热，回看路径、连接两端 |
| 第 53–60 组 | 冰与金属回融、切向与向内凝生、施加载荷与撤去载荷、只选一次与沿途纳入 |
| 第 61–101 组 | 界面换热与连续接触、液体运动和固液相变连续性 |
| 第 102–146 组 | 102–117 检视凝生与附着。118–146 观察通行、载荷、运动交接、换支点和失去支撑 |
| 第 147–155 组 | 独立供料的两端与来水、再加载。另一组比较来球遇到的残余开口 |
| 第 156–163 组 | 融水随重力落下、同体断后补水、局部重新凝固与复载 |
| 第 164–170 组 | 现成石梁、落锤与撤撑、层岩偏载、冷热金属和自重 |
| 第 171–175 组 | 冰承石、接触传热、实际凝生后的两种落载 |
| 第 176–183 组 | 石槽浇注、关闭换热、开口、斜岩、减量、二次撞击和台阶分流 |
| `Enter`、`Delete` | 接管后松开当前活动节点，或撤销整图。松手可启动已声明的后继，撤销不启动后继 |
| `Z` | 水系逐件看碎冰屑、霜粉，天气场另有空中雪粒和地面积雪，再按回到综合。`C` 可看各自的白模。与换热、供料和载荷独立 |
| `Q`、`,`、`M`、`N` | 在相界台分别切换碎屑、霜粉、声音与雪的展示。隐藏雪仍有质量。检查声响请回到正常参考光并播放。按键只用于资产检视 |
| `\` | 在有天气的组切换局部风。与 `K` 分开，可以保留基础降雪和大气运动只看其中一个变化 |
| `E`、`Shift+E`、`WASD` | 在施力参照上方增加 76 公斤配重或放置 1.80 米、74 公斤的检视角色，手动行走。手动走位只覆盖角色的录入移动 |
| `U`、`Shift+U`、`O`、`I` | 有支座时切换末个或首个支座，开关按块委派 Jolt，切换连通体着色。暂停时力学变化在下一物理步生效 |
| `Shift+左键`、`Ctrl/Command+Shift+左键` | 前者把出口放在点中的固体表面并接管，后者放置当前用 P 选中的参照，例如热端。朝向取命中面的法向。点选本身不供料 |
| `F` | 翻页看可接手同批物质的构筑，点右侧按钮接力。已形成的物质继续留在现场 |
| `空格`、`.`、`Shift+.`、`T` | 暂停或继续、推进一步或十步、切换速度。一步固定为 1/60 秒 |
| `R`、`B` | 保留 G、K、J 和局部风的状态重放、接管后续输入。暂停也能接管。右侧只列可接手同一批物质的构筑 |
| `G`、`K`、`J` | 分别开关机械作用、冷热交换和定向凝结，继续回放其余输入。J 只影响图中已装配的方向作用。重力、接触和介质间传热继续计算 |
| `V` | 有取水或创生入口时接管并开关供给。第 1、21 组直接操作现场存水 |
| `P`、右拖、`Ctrl+滚轮`、`Shift+右拖` | 选择作用参照，平移、调整纵深或转向。热端圆圈表示作用半径，冷端框显示冷区与取景焦平面的交线 |
| 左拖、中拖、滚轮、`Home`、`Y` | 环绕、平移、推拉、复位、切至 52.5° 俯角。俯角检视仍保留当前放大倍率 |
| `C`、`Tab`、`X`、`Shift+滚轮`、`L`、`H` | 白模、循环检查各相与光程、切剖面、移动剖面、换光、隐藏或显示面板。F10 返回上一层 |

**只改一项的重放**　第 16 组先按默认录入看一遍，再按 `J` 和 `R`。偏好关闭后，供料仍会把宽面推高。第 18 组先观察撤力后的落地与排水，再按 `K` 和 `R`。没有换热时弯曲的水流会散落。点组号可恢复初始开关。暂停后按 `B`，手调供量和定向，或用 `P` 选择热端再贴到刚长出的冰面，单步检查。

**从自己选的位置续长**　按 `8`，等到 4.70 秒暂停，按住 Shift 点主刃的宽面。右侧用 `F` 找到「附着 · 展宽」并点选，打开抵消自重和减速，供给上限拉到约八成，给热或取热保持关闭。按 `Shift+.` 数次看新料延伸，按 `V` 关阀。左拖换面，按 `C` 对照白模。想保留冰球的弧面，可在第 9 组结壳后换「沿面 · 创生」，让定向保持关闭。移动或旋转入口只改变后续来料。选择「凝生」则允许在没有旧冰的地方用授权来源投料。

**观察来源和支撑**　按 `7` 看初始 68 L 存水，再看第 14 组等量的授权创生。留意左侧的取入、创生和取热。第 7 组按 `K` 后 `R`，失去取热时没有可用的旧冰，也无法把取水变成新固体。第 8 组按 `G` 后 `R`，观察失去托举对高刃的影响。第 11 组可在首次冻接后用 `B` 接管，移动热端或单独开启给热。

**第 1 组的对照**　按 `1` 看默认输入，按 `K` 再按 `R` 只关换热重放。再按 `1` 恢复，按 `G` 再按 `R` 看仅有存水和冷区的结果。左上显示每步施力回执的冲量大小之和、累计取热与累计创生。右侧的百分比和功率表示输入开度和上限。按 `Tab` 三次看分相，浅蓝为冰，青绿为水。取景之外的操作可用 `Home` 恢复。加 `--flow-empty` 冷启动应显示无存水。

**第 2 组的对照**　加上 `--desk 2 --pause`，按 19 次 `Shift+.` 到第 190 步。直接继续会在下一步打开热端。在同一处按 `B` 再继续，热端保持关闭。两组都已先撤掉对液芯的托举。按 `Tab` 三次，再按 `X` 比较水位。孔偏向一侧，可左拖转动剖面。

附加参数 `--clean`、`--clay`、`--pause` 控制初始检视。`--flow-litres` 和 `--flow-lps` 调整检视域容量与供给上限，不会放宽已准入构筑。换容量会同时改变局部采样间距和检视用的导向尺度。`--flow-empty` 清空现水池。`--flow-study` 读入单独导出的 JSON，停用自动输入。按键仅在本检视台生效。

## 冰的实时表现

[Godot 与 Blender 同机位](../docs/art_assets/evidence/solid_optics/README.md) · [五批路线与清单](../docs/art_assets/v2/solid_optics.md) · [《冰崩》源文件](../docs/art_research/studies/ice_sculpture/Calving.blend)

打开 [OpticalStudy](art_lab/atomic_studio/hydric/solids/OpticalStudy.tscn) 按 F6，或在仓库根目录启动。独立运行采用 1920 × 1200 视口。默认隐藏读数。

```sh
"$GODOT" --path game --rendering-method forward_plus --resolution 1600x1000 \
    res://art_lab/atomic_studio/hydric/solids/OpticalStudy.tscn
```

- 按 `H` 看尺寸、光学参数与按键。`1–7` 依次回到主图、水平、侧翼、俯视、背面、近景与斜上方。左拖环视，滚轮调整距离。
- `C` 切换白模。`Tab` 在冰脊、大曲面、五分之一线性尺度的曲面间循环。两件曲面复用已有的 [drop.glb](art_kit/A_carriers/hydric/drop.glb) 并自动取景。`D` 看光程，红色代表视线折入后的累计冰厚，绿色代表射向棚灯的累计冰厚。
- `L` 将棚光转 60°。`W / A / S` 每次增加 0.05 湿润、夹气、细裂强度，按住可连续调节。`Shift` 反向转灯或减量。`R` 保留试件，复位材质、灯和镜头。
- 这三件都是静态校准件。正式法术不引用这些外壳或灯光。旧 F10、物理与 DSL 保持原状。

<a id="冰晶生长与冻接"></a>
<a id="冰的接缝与形成历史"></a>
<a id="冰的生长与跨材料冻融"></a>
## 已合并或退役的旧研究入口

> 原 `CrystalStudy`、`NucleusStudy`、`InterfaceStudy`、`SolidStudy`、`MeltStudy`、`PhaseStudy`、`ThermalContact` 等 F10 阶段包装场景已于 2026-12-17 统一合并，原场景已退役。当时的 1–183 组可在 [PhaseFrontStudio.tscn](art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn) 通过 `--desk N` 直接载入与对照。原静态证据与操作记录保留在 [cleanup_record.md](../docs/art_assets/v2/cleanup_record.md) 与 Git 历史中。

### ArtLab

[天体降临首版](../docs/art_research/reference_breakdowns/01_celestial_descent.md)中的 `F8` 属于 `b06de8c` 的雨殿实验。当前工作区保留[十二帧](../docs/art_research/evidence/01/motion.png)和[退回原因](../docs/art_research/技术美术实验室与升级计划.md#从首版带走什么)。当时的启动方式可在仓库根目录用 `git show b06de8c:game/README.md` 查阅。

## 借雨与造雨 · F10 降雨检视

[接手与撤力](../docs/art_assets/evidence/flow_precipitation/handoff.jpg) · [两组对照](../docs/art_assets/evidence/flow_precipitation/compare.jpg) · [逐步复现](../docs/art_assets/evidence/flow_precipitation/README.md) · [液体总交接](../docs/art_assets/v2/liquid_handoff.md)

在编辑器打开 [PrecipitationStudy](art_lab/atomic_studio/hydric/PrecipitationStudy.tscn) 按 F6，或从根目录启动。

~~~sh
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 \
    res://art_lab/atomic_studio/hydric/PrecipitationStudy.tscn
~~~

开场已有雨在落，默认会开始截取。先按 **Z** 看近景，约三秒后按 **E** 关闭截取。看在途的水继续汇合，然后按 **F** 松手。按退格重开。要让雨先落一会儿，重开时马上按 E，等看清雨滴后再按一次。每次构筑有 30 秒维持上限。

| 操作 | 观察 |
|---|---|
| M | 借用自然雨。WASD 在参考光下横移收集范围。左拖另移受力目标，Shift 左拖在水平面内移动 |
| [ 与 ] | 自然雨强每次减、增 24 mm/h，范围 0–600。降到零后旧雨仍有飞行时间 |
| O 与 Shift O | 付费面源。O 只供给，Shift O 接上抵重、内限和导向。要从空场比较两种输入，选好后各按一次退格 |
| E、K、F | 分别切入口、切持续作用、释放或重施。停止截取后天气仍在。关力时已有水继续受重力 |
| 8，再按 1、2、4 | 在当前批次上换到牵分图，分别切换牵开、压向平面、背向分离。此时没有取水条款 |
| 逗号、I、C | 只调雨滴显示密度，轮看单件，切白模。Z 近看，滚轮缩放，右拖环视 |
| /、退格、L | 装卸半幅石盖并重开、原设置重开、切容量重开。P 暂停，H 隐藏界面，T 切到参数台 |
| 5、9、Y、0 | 池水、活动涌泉、定点涌泉、启动时读入的图。换物质批次会重建实验，相同批次尽量沿用在场的水 |

从 F10 其它检视台切到同一批也可按 M 或 O。**已有池水、自然降雨、显式创生分别记账**。启动命令末尾可加 `-- --rain-mm-h 0` 看晴天借雨，或加 `-- --flow-cover` 看遮挡。`--flow-empty` 只清空初始池水。面源直接向下出水，收入多少还取决于下游作用。按键只属于检视台。主场景没有新增战斗按键。

## 空间涌泉 · F10 干池实验

```sh
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 res://art_lab/atomic_studio/hydric/OutletStudy.tscn
```

也可在编辑器里打开 [OutletStudy.tscn](art_lab/atomic_studio/hydric/OutletStudy.tscn) 按 F6。这个场景继承原检视台，预装 [jet.json](data/magic_v0_5/flow/admitted/jet.json)，左池空，工作容量 64 L。没有角色或道具。开场留意第一股水如何卷回，再试以下操作。[实机记录](../docs/art_assets/evidence/flow_supply/README.md) · [同机位对照](../docs/art_assets/evidence/flow_supply/compare.jpg)

| 想看什么 | 操作 |
|---|---|
| 只有初动量时会怎样 | 退格重开，随即按 K 关掉持续受力。水依然涌出，重力和碰撞仍在。再按 K 恢复 |
| 出口和牵引点分开移动 | 在场景里用 WASD 平移活动出口，Alt 加左拖可升降，Alt 加滚轮转动方向。单独左拖移动目标。按住 Shift 把拖动平面改为水平 |
| 同一批水转交别的作用 | 第二股涌出时按 E 关口，待水尾脱离再按 8。按 1、2 或 4 切换牵开、压向平面或分离。F 释放整张图，观察落水和湿膜 |
| 固定点与活动点 | Y 切到低速定点涌水，9 切到活动点，0 返回载入图。它们保留同批次的现水和账户余额。要从空场看，切换后按退格。退格会保留当前图，若刚用 8 接手，须先用 9 或 Y 选回有入口的图。若只想换位置绑定，见[同条款复拼](../docs/v0.5/flow_contract.md) |
| 空池借水 | 5、6、7 需要池水，此场景会提示池中无水。按 9 回来。要从有水的池子开始，启动下文的石池场景。跨来源批次会重开实验 |
| 分层复核 | P 暂停，N 开关全部出口光效，Shift 加 N 单独开关光屑。I 逐件查看，C 白模，Z 近看。T 在检视台与参考光场景之间切换，H 隐藏操作条。光源单件仅在有受光面的场景中可看 |

`--flow-empty` 把普通实验的左池设为空。涌泉入口默认容量 64 L，借池入口默认 960 L，雨区默认 8 L。新入口可以覆盖 `--flow-litres`、`--flow-lps` 和 `--flow-study`。创生按一秒可填满工作域的流量和已准入的峰值取小，瞬时开度另受阀门调制。容量、单次施法允许创生的总量和当前水量分别计算。

## 连续流体 · F10 检视与第三人称石池

```sh
# 第三人称，从角色肩后看水
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 res://art_lab/atomic_studio/hydric/CisternStudy.tscn

# 同一研究图，取 8 L，按每秒 2 L 供给。按 Z 近看，U 对照气泡。
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 res://art_lab/atomic_studio/hydric/CisternStudy.tscn -- --flow-litres 8 --flow-lps 2

# 单件检视，显示力场和水量
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 res://art_lab/atomic_studio/hydric/ContinuityStudio.tscn
```

石池、空间涌泉和雨区都是 F10 的不同开场。也可在 IceAtomStudio 按 F10 进入，Mac 可用 fn 加 F10。需要支持计算着色器的 Forward+ 设备。主场景和默认相机未变。

**石池看水**。先看左池有没有供水。按 Z 近看中间如何翻卷，等尾流离开池面后再等几秒。按 P 停住，用 U 轮换同一瞬间的正常材质、关掉离散气泡、只显示气泡。最后按 P 恢复。看水从拉伸到断开时先切 C，再切回参考光。见[同帧气泡对照](../docs/art_assets/evidence/flow_resolution/air.jpg)和[本轮清单](../docs/art_assets/v2/flow_resolution.md)。

`--flow-litres` 接受 1 至 960 的数值。石池未给出时取 960 L。`--flow-lps` 接受大于 0 且不超过 500 的数值，仍受准入图约束。省略时默认图按容量等比例开阀，初始用时约 2.9 秒。两个参数都可以和 `--flow-study` 一起给出。极低流量下，法术期限可能先于蓄满到来。

**石池操作**。开场自动从左池取水，满档约 2.9 秒到达活动域容量。约 1.5 秒按 E 关供，观察尾端离开池面。按 X，右拖到接近俯视，读[水面与剖面](../docs/art_assets/evidence/flow_constraints/circulation.jpg)。按 3 再按 E，只有新进的水改变偏向。退格可重开实验。

**[石池的分离与汇合](../docs/art_assets/evidence/flow_resolution/README.md)**　等取水结束，依次按 1、4、5，每次停约一秒。看中段变细、分成两团，再让它们相遇。按 F 撤力，看水落地。再按 F 重新施法，缓慢拖到原池上方，Shift 加左拖校正前后，按 F 松手。实际有多少回去取决于速度、落点、池沿和留下的水膜。鼠标和时机会改变结果。

**试拼另一张图**。[从条款生成 JSON 并启动](../docs/v0.5/flow_contract.md)。也可将已导出的图赋给 `ContinuityStudio` 的 `study`。自选图不要求特定的规则名。同一来源批次的示例与自选图共用水源、活动域与法力。按 0 回到已装入的自选图。

| 操作 | 作用 |
|---|---|
| 5、6、7、8 | 内限、外避、掠面、牵分。切换构筑重新准入，同一来源批次内保留现水与速度。8 只用现水 |
| G、B、J | 开关重力补偿、单侧边界和导向。6 的 J 改为向下驱动。开关只在对应条款存在时可用，任意命名的自选条款用滑杆 |
| E、3 | 供水开关、反向后续进水的偏心。沿口轴涌出时偏心为零。已蓄满时须先还水或重开实验。8 无入口 |
| 1、2、4 | 切到 8，并切换轴向牵引、向平面收束、反向分离。三者可叠加。8 初始只开重力补偿 |
| F、R | F 结束持续作用，再按会重新施法。R 在借水时切回 5，在创生时恢复当前或上一份供给图，复位约束与镜头，保留现水和开关供水状态 |
| 左拖、Shift 加左拖 | 沿经过施力中心的平面移动。Shift 加左拖改沿水平面移动 |
| 右拖、滚轮 | 环看、远近 |
| T、I | T 切换检视台与肩后。I 轮流看整体、流体、水源、飞沫、湿膜。借水时肩后多一档角色手势，创生时可查辉线、折光、光屑和照明 |
| WASD、空格 | 肩后移动，空闲时空格闪避。检视台 A、D 调力轴倾角，空格等同 F |
| X、C、V | 过施力中心的速度剖面、白模与材质、体积与扫掠及水深贡献。无流体时从单件模式切回。在检视台单看 D03 时 C 显示膜厚 |
| P、H | P 暂停世界步和角色，仍可转动相机。H 隐藏界面 |
| Z、滚轮 | Z 切换近看，按实验的物理尺度取景。滚轮可继续调节。肩后和检视台都支持 |
| U | 正常 → 关闭离散气泡 → 只看离散气泡。切换只改变显示，气泡仍在输运。按 P 可以同帧核对 |
| L、退格 | L 在 960、8、64 L 之间换量。退格沿用当前容量。两者都开新实验，重发初始库存与法力，保留镜头和显示模式。显式传入的每秒升数仍生效 |
| F10 | 回到 IceAtomStudio |

[并排看边界的影响](../docs/art_assets/evidence/flow_constraints/boundary.jpg) · [操作示例](../docs/art_assets/evidence/flow_constraints/gesture.jpg) · [单件复核清单](../docs/art_assets/v2/flow_constraints.md) · [上版证据](../docs/art_assets/v2/continuous_water.md)

<a id="optical-form"></a>
## 光面和分枝的单件检视

[同机位四格、未调输入和原图](../docs/art_assets/evidence/optical_form/README.md) · [首批交接](../docs/art_assets/v2/generative_presentation.md#batch-1)

从仓库根目录启动。默认显示第一列的光面白模。复看第二组时把输入文件传给同一场景。

```sh
SCENE=res://art_lab/atomic_studio/optical/FormStudio.tscn
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 "$SCENE"

"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 "$SCENE" -- \
    --form-input "$PWD/docs/art_assets/evidence/optical_form/unseen.json"
```

| 操作 | 按键 |
|---|---|
| 选光面、分枝、岩样或清空 | `1`、`2`、`3`、`0`。清空会撤去薄面读数 |
| 切圆腹、偏锋，切白模、去色、实色 | `Tab` 换截面。`C` 循环画法，启动后按两次到实色。岩样看参考光去色和实色 |
| 近景、侧视、正式俯角检视 | `V` 循环。`B` 隐藏或恢复背景 |
| 只看主形、改为均宽、调整光强 | `A` 关开副笔，`U` 关开均宽，`-` 与 `=` 减增光强 |
| 光面 | 左右改法向，上下改半径，`R` 反弯，`[` 与 `]` 减增整面透过率 |
| 分枝 | 左右改夹角，上下改下支长度，`,` 与 `.` 改上支长度，`Q` 与 `E` 旋转。长度减到零撤支 |
| 岩样 | `M` 切原材质与晶带试用，`T` 翻转。试用只在本检视台的材质副本上打开 |

只有重绘了灰度原稿才需重新打包。运行纹理和导入设置已经随资产放好。

```sh
"$GODOT" --headless --path game --script "$PWD/tools/asset_pipeline/build_optical_sections.gd"
"$GODOT" --headless --path game --import
```

## 检视独立原子

```sh
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 res://art_lab/atomic_studio/IceAtomStudio.tscn
```

| 按键 | 作用 |
|---|---|
| `1`、`2`、`3`、`4` | 冰母件、地表覆层、渠道水冰、在途水流 |
| `5`、`6`、`7` | 石作、载体与断裂、局部事件 |
| `[`、`]` | 切换当前模式的子状态 |
| `V`、`C` | 切换白模与参考光，切换近景 |
| `F10`、`Shift+F10` | 连续流体与第三人称石池（`ContinuityStudio`）、固液相界主工坊（`PhaseFrontStudio`） |

在模式 4 按 `I` 轮换三列、侧视单件和斜俯视单件。单件下按 `[` / `]` 比较液态、薄壳和固态。按 `V` 看白模与参考光。这里是固定输入的单件检视。

> **已退役旧工坊**：横版 2.5D 明渠/水车线（`sluice/` 下的 `RiverStudy`、`MillStudy`、`SluiceStudy` 及其独占脚本与水体片元）及 F9 旧球体工坊（`HydricStudio`、`cohesive_volume.gd`）已于 2026-12-17 退役清理，历史证据（[sluice](../docs/art_assets/evidence/sluice/)、[river_study.md](../docs/art_assets/v2/river_study.md)、[mill_study.md](../docs/art_assets/v2/mill_study.md)、[belfry_study.md](../docs/art_assets/v2/belfry_study.md)）与 Git 提交记录均保留供回查；被 3D 场景复用的 `belfry/` 与 `valley/` 建筑构件原位保留。

## 运行现有中庭

```sh
"$GODOT" --path game --rendering-method forward_plus --resolution 1920x1080 res://art_lab/courtyard_slice/CourtyardSlice.tscn
```

| 按键 | 作用 |
|---|---|
| `W A S D`、空格 | 移动、翻滚 |
| `1–4` | 弧刃、牵石、冻结水面、引力 |
| `5–8` | 熔岩炉、失重域、超重域、风撬 |
| `9`、`0`、`-`、`=` | 择冰悬停、碎冰齐射、借水冰障、温脉融蒸 |
| 鼠标右键 | 在指针位置施放当前预设。持续引导可松开结束 |
| `Esc`、`R`、`H` | 中断、重置中庭、显隐提示 |
| `P`、`E` | 切换测试挡板、朝指针方向推动配重 |

[中庭脚本](art_lab/courtyard_slice/courtyard_slice_stage.gd) 定义按键，[会话入口](art_lab/admitted_spell_session.gd) 解析预设与 DAG 别名。`3` 的 `j08` 对应 `freeze_water_surface`。战中调弦、研究期诗句和正式横版操作仍属设计计划。

旧场景调参台、专项 Bench 和常驻回归脚本已撤下。查验现行命令见[工程交接](../docs/v0.5/engineering_foundation.md)，查找资产见[目录](art_kit/README.md)和[清单](../docs/art_assets/v2/asset_inventory.csv)。
