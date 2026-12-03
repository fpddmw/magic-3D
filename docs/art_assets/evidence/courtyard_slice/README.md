# Ruined Chapel Courtyard · Stage 2B

The latest Apple M6 verification includes two native 1080p runs for each camera, Instruments Metal passes and thread states, and the slowest frames from complete casts. [Frame timings and before/after images](frame_attribution_m6/README.md)

## Play the 60–90 second encounter

From the repository root, launch the scene directly. Movement follows the camera. Move with **WASD**, roll with **Space**, and point at the flagstones to aim. **1–4** select and cast F03, B1, J08 and T3. **RMB** repeats the selection at the cursor. **Esc** cancels the ritual. **R** resets the room. **H** toggles the encounter HUD.

```sh
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot
"$GODOT" --path game --rendering-method forward_plus --rendering-driver metal \
  --resolution 1920x1080 res://art_lab/courtyard_slice/CourtyardSlice.tscn
```

1. From the south entry, let the knight approach and roll at the end of the windup.
2. Keep the fractured pillar on the right edge of F03 and aim at the knight beyond it. When the knight approaches the west rubble, aim B1 where you want the nearby stones to land. B1 selects rubble within 4.5 m of that aim point.
3. Aim J08 into the water channel and walk over the ice. Return along the west bank. A cast on dry flagstones leaves local rime.
4. Aim T3 at the west rubble from the nave. The local 38° lens shows the core 3.6 m above the aimed spot and the umbra beneath it. Press Esc to recover the normal camera, then continue to the north altar threshold near Z = −8.2 m. The scars, frozen channel and displaced stone remain in the room.

For an interactive 90-second video, start native screen recording just before launching the scene. The main-display recording goes to the Stage 2B scratch directory.

```sh
mkdir -p .local/courtyard_build/stage2b
/usr/sbin/screencapture -v -V 90 -D 1 "$PWD/.local/courtyard_build/stage2b/playtest.mov" &
"$GODOT" --path game --rendering-method forward_plus --rendering-driver metal \
  --resolution 1920x1080 res://art_lab/courtyard_slice/CourtyardSlice.tscn
```

## Live tuning

The workbench mounts the same scene, cast coordinator and actors with pursuit and the encounter HUD off. Tweak the eight sliders, cast from the ritual buttons and use **重置** to restore the encounter state. **载入预设** recalls the Gate #1 still settings.

```sh
"$GODOT" --path game --rendering-method forward_plus --rendering-driver metal \
  --resolution 1920x1080 res://art_lab/asset_viewer/CourtyardWorkbench.tscn
```

## Walkthrough and regression checks

The scripted route used camera-relative movement inputs, both cleave outcomes and a viewport-local right-click. A waypoint directs the knight's normal approach controller to the signed blade lane for the F03 shot. The camera pans at the basin and altar edges during play. The route around the settled rubble uses current Jolt colliders and walks each turn through the normal movement controls. The authored F03/B1/J08/T3 sequence shares the pool, all eight bodies and the same ledger. A repeated front and an explicit reset are tested after the exit. Persistent marks are the committed surface traces. The active sigil and omen circle recede at ritual end.

The current headless and Metal routes ran **63.18 s** and measured the mage at **121.3 px**. The exit retained **11,297,439,976 mg** of ice, **seven displaced rocks** and **17 committed ground marks**. The walkthrough passed **55/55** headless and **65/65** on Metal. The Stage 2A draft capture rerun passed **23/23** using a scratch copy with its output path relocated. The frozen standalone runner activates the legacy Gate preview, where an omitted aim allows the original 35° north-arch framing. Ordinary `start_spell(id, aim)` uses the spatial runtime.

- `actors` · 51/51 · 0 errors · 0 warnings
- `batch1` · 35/35 · 0 errors · 0 warnings
- `batch2_thermal` · 39/39 · 0 errors · 0 warnings
- `batch2_support` · 70/70 · 0 errors · 1 warning
- `spell_bench` · 40/40 · 0 errors · 1 warning

[Walkthrough and validation JSON](courtyard_slice_audit.json)

## Spatial spells and DSL

| Probe | Result |
|---|---|
| T3 at southwest, west rubble and east bank | Core and field coincide at all three aims. Caster, umbra and core project between 21.8% and 65.4% of viewport height. |
| T3 west rubble versus southwest | West rubble rose 3.70 m on Metal. Southwest delivered zero rubble receipts. |
| J08 dry versus wet | Dry cast froze 0 mg. Wet cast froze 11,297,439,976 mg and recorded 41 contacts across the ice. |
| B1 far versus near | Far cast selected zero bodies. Near cast selected seven ledger-bound rocks, lifted them up to 1.67 m and released them to Jolt. |
| Frozen v0.3 JSON | Five fixtures cast live. The gold F08 ward admitted a mechanical grant, heat transferred 5,400 J, the pressure front paid 100% of its charge reserve, water front fed F04 from committed ice growth, and gravity delivered upward impulses. Combined support and thermal steps each committed on one cast. |

`cast_dsl(recipe_path, aim)` accepts a `res://data/magic_v0_3/recipes/` path and a world-space point from a gameplay caller. `DslSpellAdapter.compile_presentation(document)` also supports composition before `cast_presentation(spec, aim)`. The bridge compiled all ten frozen catalog recipes in the descriptor checks and exercised the five operations above in the courtyard. Capabilities that require a scene binding use available ledger records. The electric fixture reports a missing live conductor in this courtyard. The adapter preserves graph metadata for the consumer and schedules the supported capabilities from the caster's animation beats.

Spatial probes passed **43/43** headless and **56/56** on Metal. The atom and DSL descriptor suite passed **37/37**.

## Stage 2B Apple M6 1080p Metal timing baseline

The timing table and Gate comparison boards document Stage 2B. This spatial update supplies a fresh walkthrough and 2×3 proof board.

Every tier began and ended sampling with the console locked. The window had no focus on the sampled frames. The focused desktop budget remains unverified. An earlier locked B1 sample with the same peak draw and primitive counts measured 14.490 ms median. The table shows the final run. Each row uses 120 warmup and 360 sampled frames with VSync disabled and the frame rate uncapped. The two static tiers retain the baked indirect lighting and mute visible atmospheric layers. Each ritual row sustains its actual committed peak state while rendering the full room. Draw calls, primitives and video memory are the maximum observed during the sample window. Per-frame focus counts and console lock readings at both sample boundaries are in the JSON.

| Tier | Median ms | P95 ms | P99 ms | Peak MiB | Peak draws | Peak primitives | Presentation |
|---|---:|---:|---:|---:|---:|---:|---|
| static_only | 8.433 | 11.275 | 12.943 | 351.42 | 77 | 139,053 | locked |
| static_plus_actors | 8.569 | 15.021 | 29.499 | 351.42 | 91 | 221,953 | locked |
| still_full | 12.409 | 14.013 | 15.431 | 396.61 | 170 | 237,707 | locked |
| f03 | 13.320 | 15.858 | 19.065 | 397.02 | 202 | 249,341 | locked |
| b1 | 80.477 | 273.554 | 395.346 | 396.58 | 189 | 242,923 | locked |
| j08 | 16.444 | 190.656 | 268.233 | 403.08 | 158 | 243,344 | locked |
| t3 | 15.816 | 218.587 | 306.831 | 413.47 | 209 | 345,387 | locked |

[Native performance JSON](courtyard_slice_perf.json)

## Evidence and reproduction

- [Gate #1 still](courtyard_gate_01_still.jpg)
- [Gate #1 F03 release](courtyard_gate_02_f03.jpg)
- [Gate #1 T3 omen](courtyard_gate_03_t3.jpg)
- [Spatial spell atoms Metal proof](courtyard_spatial_atoms_proof.jpg)
- [Eight frames from one continuous walkthrough](courtyard_walkthrough_strip.jpg)
- [Live CourtyardWorkbench](courtyard_workbench_live.jpg)

```sh
STAGE="$PWD/.local/courtyard_build/atom_fix"
VERIFY=res://art_lab/courtyard_slice/verify_courtyard_slice.gd
mkdir -p "$STAGE"
"$GODOT" --headless --path game --fixed-fps 60 --script "$VERIFY" -- headless "$STAGE/walk-headless"
"$GODOT" --headless --path game --fixed-fps 60 --script "$VERIFY" -- atoms-proof "$STAGE/atoms-headless"
"$GODOT" --headless --path game --fixed-fps 60 --script res://art_lab/spell_bench/verify_spell_atoms.gd \
  -- "$STAGE/spell_atoms.json"
for mode in atoms-proof metal-walkthrough; do
  output=metal-atoms
  if [ "$mode" = metal-walkthrough ]; then output=metal-walk; fi
  "$GODOT" --path game --rendering-method forward_plus --rendering-driver metal --disable-vsync \
    --max-fps 0 --resolution 1920x1080 --position 0,0 --audio-driver Dummy --script "$VERIFY" -- "$mode" "$STAGE/$output"
done
"$GODOT" --headless --path game --fixed-fps 60 --script res://runtime/courtyard_actors/test_courtyard_actors.gd \
  > "$STAGE/actors.log" 2>&1
for suite in batch1 batch2_thermal batch2_support; do
  "$GODOT" --headless --path game --fixed-fps 60 --script "res://world_law/tests/$suite.gd" > "$STAGE/$suite.log" 2>&1
done
"$GODOT" --headless --path game --fixed-fps 60 --script res://art_lab/spell_bench/verify_spell_bench.gd \
  -- "$STAGE/spell_bench" > "$STAGE/spell_bench.log" 2>&1
python3 -B game/art_lab/courtyard_slice/assemble_courtyard_evidence.py --publish-spatial --scratch "$STAGE"
```

## 2026-12-02 · 全仓纹理导入与原生 1080p Metal 复测

本轮性能门禁未通过。 三个机位各自的门限为中位 ≤ 14.7 ms、P95 ≤ 16.6 ms 和峰值显存 ≤ 480 MiB。Apple M6、Godot 4.5.1 Forward+ Metal，1920×1080 原生呈现。每镜预热 120 帧，统计随后 360 个帧间隔。验收器另保留 13.5 ms 的历史目标。

| 镜头 | 原中位 / P95 (ms) | 新中位 / P95 (ms) | 原 → 新提交图元峰值 | 新显存峰值 (MiB) | 有焦点帧数（原 → 新） |
| --- | ---: | ---: | ---: | ---: | ---: |
| STILL | 19.59 / 30.13 | 15.40 / 17.54 | 237,707 → 206,706 | 394.70 | 40 → 360 / 360 |
| F03 | 21.06 / 28.73 | 16.37 / 18.46 | 247,041 → 216,040 | 427.19 | 104 → 360 / 360 |
| T3 | 14.74 / 23.32 | 16.22 / 21.91 | 345,157 → 317,548 | 438.70 | 4 → 360 / 360 |

每张 3840×1080 对照图左侧为原门禁留存的原生 PNG，右侧为本次原生捕获。两侧原图 SHA-256、相机读数与逐通道差值存于实测 JSON。石板明暗、水渠高光、F03 截断处与骑士受光、T3 地阵及拱内日蚀均可同机位对照。火焰、薄雾和水纹在采样时仍在运动。

- [静景同机位对照](perf_before_after_still.jpg)
- [F03 截断弧刃同机位对照](perf_before_after_f03.jpg)
- [T3 拱内日蚀同机位对照](perf_before_after_t3.jpg)
- [本轮实测、纹理验证与分项门禁](stage2a_metrics.json)
- [优化前后拆层结果](layer_timings.json)

### 剩余成本

| 镜头 | 全开复测中位 (ms) | 离屏提交中位 (ms) | 离屏含 GPU 读回均值 (ms) | 隐去砌体中位 (ms) | 裸场景中位 (ms) |
| --- | ---: | ---: | ---: | ---: | ---: |
| STILL | 15.13 | 15.18 | 14.58 | 8.65 | 10.09 |
| F03 | 16.76 | 15.94 | 16.16 | 10.67 | 10.62 |
| T3 | 18.12 | 17.07 | 17.29 | 10.18 | 11.49 |

拆层各行独立从全开场景关闭指定项。裸场景保留受光砌体，关闭水、月光阴影、体积雾、Glow 与法术几何。拆层采用 64 帧预热、120 帧采样。首轮全开与恢复全开的差距反映当次波动。呈现与离屏都要支付砌体和照明成本。两轮的窗口焦点有变化，前后差值包含调度条件的变化。

月光阴影按空间分组，简化深度网格的静态顶点容差为 6 mm，角色物件为 7 mm。烘焙表面保留原 UV2 与图集绑定。仅当完整三角形位于同一实体檐板阴影内部、且处于原生阴影有效距离内时，跳过该面的固定月光直射。局部动态光仍能照亮这些表面。水渠镜像按水面投影与涟漪最大偏移裁剪。矩形池面使用解析 UV 基向量。水面只读取背景第 0 层，线性采样省去了该材质的背景 mip 链生成请求。房间反射探针使用 UPDATE_ONCE，水渠中的动态发光物另有镜像渲染。

实测保留 2048 / SOFT_MEDIUM 月光阴影、157×96×64 体积雾、AgX、三次反弹烘焙和 109 个探针点。石面线性 RGB 峰值 0.614，门洞硬锯齿截面 0，静景纯黑像素 0。Godot GPU 时间戳返回零时，JSON 的相应分位数为 null。Apple 时间线另记同一进程、同一测量窗口内可采集的在 GPU 均值。

### 导入与功能回归

全仓导入审计由 36 项违规降至 0，纳入审计的 100 张纹理均已启用显存压缩及 mipmap，白名单为空。原有法线与色彩空间配置保持一致。Godot 回读抽查覆盖 7 张纹理，包括法线、折射涟漪、能量流、侵蚀蒙版与符印通道。月面法线红、绿通道与原图的相关系数为 0.9435 / 0.9963。中庭无头检查 55/55，Metal 武库检查 27/27。

~~~sh
G=.local/godot/Godot.app/Contents/MacOS/Godot
S=.local/courtyard_build/arsenal_v0_4
"$G" --headless --path game --import
python3 tools/asset_pipeline/audit_slice_imports.py --scope game
"$G" --headless --path game --script res://art_lab/courtyard_slice/verify_courtyard_slice.gd
metal() {
  "$G" --path game --rendering-method forward_plus --rendering-driver metal --disable-vsync --max-fps 0 --resolution 1920x1080 --audio-driver Dummy "$@"
}
metal --script res://art_lab/courtyard_slice/verify_courtyard_v0_4_arsenal.gd -- "$S"
metal --script res://art_lab/courtyard_slice/capture_courtyard_stage2a.gd -- "$S/stage2a"
metal --script res://art_lab/courtyard_slice/capture_courtyard_stage2a.gd -- "$S/stage2a" --profile-layers
~~~

## 实际施法卡顿与原生呈现复测（2026-12-02）

Apple M6，Godot 4.5.1 Forward+ Metal。当前门禁仍未通过。固定镜头、实际按键施法和离屏动画回放分别采样。三种采样的帧时不能互相替代。

| 1080p 原生呈现 | 中位 ms | P95 ms |
| --- | ---: | ---: |
| 中庭静景 | 12.26 | 32.76 |
| F03 命中定格 | 14.51 | 27.53 |
| T3 预兆定格 | 15.43 | 19.11 |
| 可玩 F03，首次按键起 360 帧 | 13.21 | 18.19 |
| 可玩引力仪式，有物质供给，首次按键起 360 帧 | 13.20 | 18.54 |

定格测量每镜预热 120 帧并采集 360 帧，三镜均有 360 帧获得焦点，峰值显存 448.41 MiB。离屏拆层仅用于定位。F03 隐藏建筑后中位从 13.31 降至 7.06 ms，恢复后为 13.72 ms。T3 同组为 14.98、6.94、13.87 ms。加大建筑批次、改用石材半精度运算、改光照图过滤以及移动四级阴影分界均未稳定同时改善三个机位。发布场景保留原配置。[正式门禁](stage2a_metrics.json) · [拆层对照](layer_timings.json)

同一离屏 Metal 回放中，F03 首次释放整帧从 119.19 降至 10.57 ms，T3 首次预兆从 185.71 降至 11.33 ms。加载房间时提交一次 96×96 独立世界的真实绘制，准备核心、地阵、尾迹网格与粒子，运行时保留水渠反射视口，仅更换参与反射的发光物。带插桩回放的首次进房同步用时约 2.1–2.4 秒，包含建筑和角色装配；这组数字不能分离预热自身的净成本。[回放与对照实验](courtyard_hitch_rework.json)

可玩仪式的首个压缩读数、撬地和预兆演出是三个不同事件。同一撬地回执原先同时在撕裂原子和三维凹坑原子中生成扬尘及碎裂声。两者现在共用一次反馈，保留逐事件生成的坑壁和逐接收面独立的裁切参数。程序复用镜头透镜的 Metal 管线、坑洞材质程序和相同种子的喷尘实例缓冲。可玩仪式插桩对照中，撬地回调从 170.0 降到 17.6 ms，对应整帧从 253.5 降到 58.3 ms。最终无插桩回放中，引力仪式最长帧仍为 64.27 ms，发生在首次压缩读数附近。[实际游玩逐帧记录](live_cast_frames.json)

原生 Metal 拆分回放另记录了一帧 44.95 ms 的 F03，其中 41.41 ms 落在提交绘制前后两个渲染信号之间。引力初次读数的 72.39 ms 帧则有 68.81 ms 落在前一次绘制完成至本次过程帧开始之间。该帧与 42 次 shader 编译、5 次渲染管线创建重叠，驱动事件的时间并集约 6.0 ms。同口径两次停发透镜读数后，开场窗口内仍各有 118.03 和 65.01 ms 的长帧。Apple 的窗口统计在正式静景、F03、T3 中分别记录到 47.38、43.97、33.59 ms 的 On-GPU 最大值。原生驱动未返回可用的逐绘制 pass GPU 时间，这些数据仍不足以把剩余时间精确分配给每个渲染 pass。[时间区间与驱动计数](courtyard_hitch_rework.json)

无头中庭 55/55，Metal 军械库 27/27，全仓纹理 100/100，违规 0。三张原生同机位图均已核对，角色尺度 121.33 px，石材峰值线性 RGB 为 0.614。图中左侧为原始压缩优化前的实机图，右侧为本轮最终版本。水雾与火光的动画允许帧间变化。[静景](perf_before_after_still.jpg) · [F03](perf_before_after_f03.jpg) · [T3](perf_before_after_t3.jpg)

在 macOS 上可从仓库根目录后台复跑实际输入采样。下面的命令使用独立的原生 1920×1080 Metal 渲染层，不创建桌面窗口。记录包含动画节拍、相态、绘制回调间隔和首次输入耗时。此模式的窗口焦点记为 null，不能用来衡量桌面呈现延迟。

```sh
.local/godot/Godot.app/Contents/MacOS/Godot --path game --embedded --debug --windowed --rendering-method forward_plus --rendering-driver metal --disable-vsync --max-fps 0 --resolution 1920x1080 --audio-driver Dummy --script res://art_lab/courtyard_slice/profile_courtyard_casts.gd
```


### 后台原生 Metal 复测（12 月 2 日）

macOS 嵌入式 Metal 渲染层实测为 1920×1080。每个镜头预热 120 帧，记录 360 个连续绘制完成间隔；机位、照明、水面反射和渲染分辨率沿用原门禁。静景、F03、T3 的中位数为 8.91、8.63、9.69 ms，P95 为 52.10、34.79、25.10 ms，显存峰值 448.41 MiB。三个 P95 均超标。同机还有其他进程活动，这次复测包含其调度影响。GPU 时间戳有效样本为 0。原生 Apple 编码器时间线仍待采集。[逐帧诊断](m6_background_frame_diagnosis.json)

同一次真实施法复测，引力仪式的首条压缩读数在第 27 帧，耗时 12.10 ms。第 29 帧为 34.28 ms。最慢的三帧在施法后约 2 秒，依墙钟耗时排序为第 101 帧 299.63 ms、第 100 帧 135.93 ms、第 102 帧 129.17 ms。F03 最慢的是第 123 帧 195.53 ms。帧号从输入帧 0 起算。这些耗时不能回填到早先那一帧 64.27 ms 的历史记录中。背景压力较高的插桩回放中，同一次 24 块碎片入场的同步表面数组读取由 24 次降到 6 次。无头中庭 55/55，Metal 军械库 27/27，100 张贴图无导入违规。

以下图像的左半为此前实机，右半为本轮后台 Metal 同机位实机，单侧均为 1920×1080。对照检查了静景石板与水面反光、F03 刃锋与骑士受光、T3 日蚀与地阵构图。[静景](m6_background_still_ab.jpg) · [F03](m6_background_f03_ab.jpg) · [T3](m6_background_t3_ab.jpg)

### Apple Instruments 实测与原生 1080p 复核（12 月 2 日）

**性能门禁未通过。** 在用户暂停其他重负载任务后，以无桌面窗口的 Apple M6 Metal 渲染层依次重跑三个机位。每镜预热 120 帧，计时 360 帧。三镜的中位数均在 14.7 ms 内，三个 P95 均超过 16.6 ms。计时不含抓图或落盘。操作系统的一分钟负载均值在这段采样期间为 104–126，设备有 12 个逻辑核。这个均值反映全机调度压力，无法据此把某一帧的耗时归罪于指定程序。[原生门禁数据](stage2a_metrics.json)

| 固定镜头 | 中位 ms | P95 ms | 超过 16.6 ms 的帧 |
|---|---:|---:|---:|
| 静景 | 9.98 | 57.60 | 112 / 360 |
| F03 | 10.97 | 48.45 | 123 / 360 |
| T3 | 13.87 | 83.79 | 149 / 360 |

峰值显存 449.03 MiB。程序保留原生分辨率、三次反弹光照、雾、实时投影、水面反射与法术接管。每张对照图左侧为本轮修复前，右侧为修复后，单侧均为原生 1920×1080。逐张核对了石板受光和阴影边缘、F03 截断及水面冷光、T3 日冕和地阵的取景。水雾和火焰的动画相位在两次采样间有变化。[静景对照](m6_instruments_still_ab.jpg) · [F03 对照](m6_instruments_f03_ab.jpg) · [T3 对照](m6_instruments_t3_ab.jpg)

#### 慢帧发生在哪里

- Apple Metal System Trace 中，同机位静景、F03、T3 的 P95 墙钟帧分别为 27.82、58.11、50.97 ms。这三个墙钟区间内 Godot GPU 活跃时间并集分别为 9.36、17.46、7.04 ms。F03 当时片元与计算通道分别活跃 11.48 与 5.89 ms。不同管线阶段可以重叠，区间还可能覆盖此前提交的工作。驱动未公开对应着色器的逐 pass 计数。
- 另一次 Thread Activity 录制中，静景 P95 12.29 ms 内主线程阻塞 8.62 ms，F03 P95 13.22 ms 内阻塞 9.33 ms，阻塞栈指向 Metal 帧资源回收的 fence。T3 P95 14.68 ms 中，主线程被抢占 8.75 ms，最长的 34.96 ms 帧中被抢占 27.76 ms。两次录制独立，数值不可相加。
- 原来实战第 101 帧、施法时间 2.133 s 的 299.63 ms 只有墙钟记录。修复前的 Instruments 回放在**同一施法时间**捕获 372.03 ms，其中绘制前 362.66 ms、过程帧至开始绘制 0.39 ms、绘制区间 8.98 ms。8 个物理回调合计 335.12 ms（包含等待和抢占），同区间 Godot GPU 活跃并集 9.79 ms。相邻的函数采样里，在 8 个物理步中，材质候选筛选调用 17,365 次，账本数据树校验调用 26,817 次，碎砾快照生成 8 次。这些样本锁定了碰撞与物理追帧期间重复做的工作。
- 真实 F03 也有独立的命中开销。函数采样中，施法 1.183 s 的 158.90 ms 帧内有 40 次原生接触查询，累计 85.00 ms，其中含线程等待。该样本与修复后的真实施法排名分开归档。[帧对齐、线程状态与 GPU 时间](m6_instruments_frame_diagnosis.json)

#### 修复与真实施法回归

引力场的可见石块筛选改用物理系统已有的活动刚体索引。346 个物理步中选中的刚体、顺序和位置均与旧路径一致。标准碎砾包采用一次拷贝生成隔离的只读快照，保留嵌套格式的校验和异常值拒绝。180 条记录的微基准从 7.96 ms 降至 3.23 ms。加载时预热四种受击表面的切口材质。水面镜像仅在参数改变时重新上传，镜头、火焰与法术变化仍会同步。无头中庭 55/55、Metal 军械库 27/27，全仓贴图 100/100、违规 0。2 / 3 帧队列对照未显示增加队列深度有稳定收益，工程沿用原设置。

正式实战复测中，F03 输入用时 0.65 ms，最慢三帧为 #13（0.200 s，133.24 ms）、#123（1.800 s，99.51 ms）、#56（0.817 s，58.55 ms）。引力仪式输入用时 1.24 ms，最慢三帧为 #47（2.183 s，434.18 ms）、#194（6.933 s，291.01 ms）、#189（6.333 s，275.49 ms）。第 47 帧已经进入闭合视界。此次采样在 2.133 s 附近跨过多个物理步，最近的绘制完成点是 2.183 s。实战峰值仍可复现。[完整实战帧表](live_cast_frames.json)

修复后的独立函数采样在引力仪式 2.117 s 再次捕获连跑 8 个物理步。4 次凸碰撞体调试网格生成累计 135.41 ms，8 次碎砾推进累计 46.01 ms，8 次生成全量碎砾快照累计 29.06 ms。这些时间受函数插桩和当时负载影响，只用于定位。另在 256 块程序化裂片上对照物理凸包与显示网格包围盒，只有 225 块的最大轴尺寸逐位相同，最大差异 0.110 mm，因此保留原物理口径。要消除首次跟踪生成调试网格的成本，应在划分凸包时保存同一物理算法得到的边界，供后续跟踪读取。全量碎砾快照则需要在生产端区分逐步发生的剥落事件和用于绘制的最新位置，保持事件、质量和每步物理推进完整。这两处生产端位于冻结的 WorldLaw。[修复后函数采样与等价性检验](m6_instruments_frame_diagnosis.json)

### 凸包边界与碎砾绘制快照的逐步对照

本轮获准修改的两处物理路径已完成修复。1,680 个独立场景物理步与 315 个真实中庭物理步逐步等价。两轮后台原生 1080p 复测的三镜中位均达标，P95 尚未通过。新增报告分别列出固定机位、2.133 秒附近及完整施法至收尾的最慢帧。[本轮同机对照与三镜验收](comminution_m6/README.md)
