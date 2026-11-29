# F01 凝聚核 · 独立原子与大殿实录

Godot 4.5.1 Forward+ / Metal，Apple M6，Jolt 物理步长 1/60 秒。看台影片为 1080p60，大殿影片为 1080p30，均保留实机混音。验收采用第五节的先后顺序，Gate 2 在开录前校验 Gate 1 的原子源码、资源及证据哈希。人工审美评议与玩家实测待进行。[薄契约第五节](../../thin_contract.md) · [Gate 1 记录](../F01_atoms/gate1.json) · [Gate 2 组合审计](f01_composition_audit.json)

## Gate 1 · 独立看台

看台录像开头保留 0.35 秒环境底音。图板时间以原子启动为零点。诞生原子先将环境总线调低 24 dB，向心尘粒在 0.55–0.75 秒收紧到针孔，静默保持至 0.80 秒。随后透明波前偏移石柱的屏幕采样，至 1.05 秒离场。实录屏息段比前导底音低 25.7 dB，低频脉冲的测量窗主峰为 60 Hz。0.90 秒同机位单独关闭波前偏移，标题区以下有 217,782 个像素的 RGB8 最大通道差超过 8。[诞生影片](../F01_atoms/atom_x01_x02_birth.mp4) · [四拍图板](../F01_atoms/atom_x01_x02_birth_frames.jpg)

| 单件 | 实机观察 | 证据 |
| --- | --- | --- |
| X 持续抽尘 | 地面细尘、灰屑与石粒沿收窄的螺线进入悬空锚点，柔雾留在壳面附近。可选实物源读取各自石块表面的位置。 | [影片](../F01_atoms/atom_x_infall_stream.mp4) · [图板](../F01_atoms/atom_x_infall_stream.jpg) |
| X07 重压尘环 | 接触点向地面扩出低尘，碎屑沿独立弹道抛起。配方可调半径、密度与热尘。 | [影片](../F01_atoms/atom_x07_dust_ring.mp4) · [图板](../F01_atoms/atom_x07_dust_ring.jpg) |
| F01 六阶段 | 同一 GLB 的 Core、PressureShell、SoftCorona、Lens 均有双 UV 与六个同名形变。看台依次播放骤开、悬心、锁压、拉长、内缩与爆散。 | [影片](../F01_atoms/atom_f01_stages.mp4) · [六段与打断](../F01_atoms/atom_f01_stages.jpg) · [灰模分层](../F01_atoms/f01_gray_review.png) |
| 同件跨族挂载 | 左侧 F01 与右侧 H07 在场景文件中直接实例化同一个 X01/X02。H07 只提供近地锚位。两处同拍聚尘、屏息、折柱，波退后只有左侧留下核心。 | [影片](../F01_atoms/atom_reuse_check.mp4) · [同帧对照](../F01_atoms/atom_reuse_check.jpg) · [挂载场景](../../../../game/art_lab/f01/reuse_pair.tscn) · [运行记录](../F01_atoms/reuse_trace.json) |

三种外观各从六阶段的 25%、55%、85% 切入闭合与爆散，共 108 组。切入前与切入零时刻逐项比较形变、网格变换、侵蚀、可见性、相位和灯光，也比较完整渲染帧。实例状态与 RGB8 最大通道差均为 0。[逐组读数](../F01_atoms/f01_interrupt_trace.json) · [打断图板](../F01_atoms/f01_interrupt_check.png) · [外观对照](../F01_atoms/f01_viewer_modes.png)

## Gate 2 · 大殿

| 配方 | 世界回执与画面节拍 | 实录 |
| --- | --- | --- |
| V1 坍缩沉星 | 0.00 秒八石开始贴地预震。0.80 秒折光波、沉音和贴地尘踢同时出现，核心在 0.20 秒内过冲至 1.1198 倍并回到 1。1.05 秒强引力与持续抽尘同步接管。1.20 秒八石较骤开结束时均已升高至少 0.35 m。4.50 秒核心开始内缩，4.63 秒切换下压。八石在 4.93–5.02 秒接触石板，入射向下速度为 7.11–9.26 m/s。各接触点实例化 X07，碎石声与 D04 镜震随质量、速度调节。 | [影片](f01_hall_v1.mp4) · [Jolt 记录](f01_trace_v1.json) · [配方](../../../../game/art_lab/f01/recipes/v1.json) |
| V2 玄岩蓄压 | 热尘聚壳后进入 P12 岩壳蓄压。3.40 秒首批八体收到外抛冲量，压力前沿触发 X07，F01-06 同拍开壳。3.60 秒各石质心速度为 13.52–13.65 m/s。 | [影片](f01_hall_v2.mp4) · [Jolt 记录](f01_trace_v2.json) · [配方](../../../../game/art_lab/f01/recipes/v2.json) |
| V3 静冕 | gentle_open 接 P03+P04 静冕，5.60 秒进入 F01-05。全程刚体冲量回执为 0。3.80 秒的同帧对照中，负光使指定地砖区的平均 RGB8 亮度从 69.5 降至 55.6，折光位移集中在冕边与柱棱。 | [影片](f01_hall_v3.mp4) · [Jolt 记录](f01_trace_v3.json) · [光学对照](f01_hall_optics.png) · [配方](../../../../game/art_lab/f01/recipes/v3.json) |

组合审计核对 JSON 引用与实际实例路径、开核曲线、物理回执和录像。静止时长从骤开结束测至配方结束。逐帧将录像缩至 384 × 216，与上一次达到变化阈值的帧比较，至少 24 个像素的通道差超过 4 即计入变化。V1 另验每个物理步的受力者数量、预震位移、离地高度与真实接触法线。[三片关键帧](f01_hall_keyframes.jpg) · [组合审计](f01_composition_audit.json) · [载体与音视频规格](f01_validation.json) · [光学读数](f01_optics_trace.json)

## 复验入口

在仓库根目录运行。录制工具使用 Python、NumPy、Pillow、Godot 4.5.1、FFmpeg 和 ffprobe。可用同名大写环境变量设置可执行文件路径。新检出先执行资源导入。

```sh
godot --headless --path game --editor --import
python3 -B tools/asset_pipeline/process_f01_review.py --gate atoms
python3 -B tools/asset_pipeline/process_f01_review.py --gate hall
```

交互看台用 1–5 选原子或跨族对照，R 重播，F1–F6 单播某一阶段，G 切灰模，P 在独立诞生看台切换预设。大殿入口接受 v1、v2、v3 三份配方。

```sh
godot --path game res://art_lab/f01/atomic_bench.tscn
godot --path game res://art_lab/f01/hall.tscn -- --recipe=v1
```

复建载体可运行 Blender 构建脚本，贴图来自仓内保留的原始图层与离线通道加工。[Blender 脚本](../../../../tools/asset_pipeline/build_f01_core.py) · [通道加工](../../../../tools/asset_pipeline/process_f01_textures.py) · [原始图层](../../../../game/assets/vfx_source/F01_core/)
