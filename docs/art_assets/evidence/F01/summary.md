# F01 核心天体 · 大厅实机返修

同一大厅、角色骨架和八块 H01 碎石，分别播放引力奇点、蓄压岩核与静冕。以下读数来自 Godot 4.5.1 Forward+ / Metal、Apple M6、Jolt 60 Hz。三段影片均为 1920 × 1080、30 fps、H.264，保留实机混音的 AAC 音轨。[三片关键帧](f01_hall_keyframes.jpg) · [容器与载体验证](f01_validation.json)

## 三段录像

| 变奏 | 大厅中可核对的事件 | 证据 |
| --- | --- | --- |
| V1 坍缩沉星 | 0.40 s 黑核开始成形，2.40 s 稳住。暗流沿两侧向内卷，银带斜穿黑核。接下来的 2.80 s 内八石的采样质心位移均为 0。5.20 s 开始牵引，7.95 s 核与银带收紧，8.75–9.85 s 闭合。八石在 10.40–10.50 s 首次触地，终帧全部静止。 | [新版影片](f01_hall_v1.mp4) · [三版同阶段对照](f01_v1_phase_comparison.jpg) · [逐体记录](f01_trace_v1.json) · [配方](../../../../game/art_lab/f01/recipes/v1.json) |
| V2 玄岩蓄压 | 1.50 s 开始微抽热尘，2.35 s 岩壳紧缩、缝内增亮。3.40 s 壳片分离，同拍释放地面冲击尘环、炽热火星和外推冲量。3.60 s 八石的质心速度为 13.52–13.65 m/s。各石峰值角速度为 18.04–47.12 rad/s，终点距出生点 2.41–15.92 m。 | [影片](f01_hall_v2.mp4) · [逐体记录](f01_trace_v2.json) · [配方](../../../../game/art_lab/f01/recipes/v2.json) |
| V3 静冕 | 暗心前方保留净空，银灰至暖白的多层冕光集中在轮廓，缓慢掠过后方柱棱。5.60 s 开始闭合。全段刚体冲量回执为 0。 | [影片](f01_hall_v3.mp4) · [逐体记录](f01_trace_v3.json) · [配方](../../../../game/art_lab/f01/recipes/v3.json) |

## 载体与视觉核查

- 通用 F01 Blender 载体由 `Core`、`Mist`、`Lens`、`PressureShell` 四个网格组成。基础姿态下，视界球半径 0.953 m，三层雾壳半径分别为 1.008、1.065、1.130 m。每层连续覆盖球面，透明度与流纹决定雾带边界。逐顶点验收覆盖基础半径和六组形变，岩壳爆发单独允许壳片脱离。正、侧、背三视图和大厅近景均显示平滑轮廓。[灰模与分层](f01_gray_review.png) · [三种材质实机对照](f01_viewer_modes.png) · [Blender 构建脚本](../../../../tools/asset_pipeline/build_f01_core.py)
- V2 的 34 块玄岩壳片贴合半径 0.976–1.000 m 的球面。相邻壳片沿同一条扭曲接缝内收倒角，缝底露出内核，爆发时各片沿自己的法向分离。V3 用随时间迁移的雾层密度和柔边冕光围出视界。[资产卡](../../../../game/art_kit/families/F01_core/spec.json) · [GLB](../../../../game/art_kit/families/F01_core/F01_core.glb)
- V1 使用上一版视界与原有形变，加上围绕黑核弯入的深灰流面、一条左下至右上的银带。银带穿过核前方，较暗的弧段在核后受遮挡。成形和稳态阶段可从石面观察到受力前的停顿，落地后尘屑由接触点产生。对照图从左到右为上一版、中间退回稿、本次返修，每格按各自事件取帧并标注录像时间。[V1 场景](../../../../game/art_kit/families/F01_core/accretion/eclipse.tscn) · [吸积流面构建](../../../../tools/asset_pipeline/build_f01_accretion.py) · [六阶段对照](f01_v1_phase_comparison.jpg)
- V3 的光学对照固定在 3.80 s。负光使火盆邻近石面平均亮度从 109.0 降到 104.6，地砖从 69.5 降到 55.6，单位为编码后 RGB8 亮度。折射采样检查原点与偏移点的深度，开关差分落在冕边及相邻柱棱。H07 的差分落在石板。[同帧光学开关](f01_hall_optics.png) · [像素读数](f01_optics_trace.json)

## 力学、声音与打断

每个物理步按五面配方选取受力者，以当前质心、线速度和场心计算请求，共享有限冲量、反作用和做功余额。V1 在 5.20 s 前让石块自然静置，之后用单段有限引力施加径向约束、切向驱动和竖向恢复力，闭合时撤场。V2 的近地压力前沿提供向外、向上的分量，偏心受力产生角冲量。八个刚体从起势沿用到终帧。[WorldLaw 结算](../../../../game/world_law/f01_field.gd) · [大厅入口](../../../../game/art_lab/f01/hall.gd)

落地回执取自 Jolt 接触流形，按石板支持法线、接触点高度与首次触地筛选。扬尘和四溅石屑在接触点生成。低音高叠层的空间撞击声与短促镜头震动随入射速度、质量调节。逐体位置和线速度按 0.10 s 采样，接触时间按物理步记录。[V1 接触记录](f01_trace_v1.json)

原有通用载体中性台对三种表现分别从六个阶段的 25%、55%、85% 切入闭合或爆散，共 108 组。切入零时刻比较整帧 RGB8 与 84 个实例状态读数，最大差均为 0。图板选取三组比例列，记录保留所有组合。本次 V1 吸积变体的核查取自上方大殿录像与阶段对照。独立人工审美评议及玩家实测待进行。[打断图板](f01_interrupt_check.png) · [完整记录](f01_interrupt_trace.json)

## 复验

在分支根目录运行。首条命令使用原有 ImageGen 素材重新加工流纹、侵蚀与裂隙通道，并输出三个侵蚀阈值图。两条 Blender 命令分别导出通用载体与 V1 专用的暗流、银带，V1 视界载体随仓库保留。最后一条在一次性项目副本中导入、运行、录制并校验影片和图板。所需环境为 Blender 4.5、Godot 4.5.1、FFmpeg / ffprobe、Python 3、Pillow、NumPy 和中文字体。[原图与生成记录](../../../../game/assets/vfx_source/F01_core/) · [阈值 0.25](core_erosion_0.25.png) · [0.55](core_erosion_0.55.png) · [0.80](core_erosion_0.80.png)

```sh
python3 -B tools/asset_pipeline/process_f01_textures.py
blender --background --factory-startup --python tools/asset_pipeline/build_f01_core.py
blender --background --factory-startup --python tools/asset_pipeline/build_f01_accretion.py
python3 -B tools/asset_pipeline/process_f01_review.py \
  --godot /path/to/Godot --driver metal \
  --ffmpeg /path/to/ffmpeg --ffprobe /path/to/ffprobe
```

在已导入的项目副本中，中性台按 1–6 切段、P 切包、G 切灰模、左右键转视角。大厅以 `--recipe=v1`、`v2` 或 `v3` 选择变奏。

```sh
godot --path /path/to/imported-game res://art_lab/f01/bench.tscn
godot --path /path/to/imported-game res://art_lab/f01/hall.tscn -- --recipe=v1
```
