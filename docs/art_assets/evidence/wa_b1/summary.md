# WA-B1-Gate 共享冰体与分段前沿

Godot 4.5.1、Jolt 60 Hz、Metal Forward+。三种冰体在真实接触后共拆出 **21 个刚体**，21 个均保留原始材料份额、接触地面，随后被 J01 再次提起。F03 压力弧与 F04 环潮在遮挡区留下缺口，开放侧各交付一次冲量。光学弧穿过柱体，柱后视线与实际渲染背景都发生变化。[机读审计](wa_b1_audit.json)

## S1 · 同质异形

三个镜头共用同一套冰外表面、断面、接触反馈与脆裂公式。GLB 的每个预切块各有一个预烘焙凸包，质心、质量占比与相邻接缝来自模板清单。三个场景都以整数毫克发行一次原始 lot，破裂时按累计边界拆份。Jolt 结算后，碎块继承母体的世界姿态、质心平移速度与转动速度。[形态图板](s1_ice_poly_shapes.jpg) · [坠落、撞柱与挡石连续录像](s1_ice_shared.mp4)

| 形态与输入 | 首次拆份接触 | 法向入速 m/s | 载荷分数 | 原始量 → 碎块合计 mg | 着地后提起 | 最小升高 |
|---|---|---:|---:|---:|---:|---:|
| H01，自 4.2 m 释放 | 地面，第 70 步 | 8.441 | 9.105 | 169,821,981 → 169,821,981 | 5/5 | 3.105 m |
| F03，原冰刃以 15 m/s 发射 | 石柱，第 99 步 | 14.776 | 18.711 | 9,995,393 → 9,995,393 | 7/7 | 3.108 m |
| F08，55 kg 石块以 17 m/s 撞墙 | 飞石，第 26 步 | 15.632 | 14.530 | 205,885,527 → 205,885,527 | 9/9 | 3.107 m |

飞石入射的世界 Z 速度为 −17.000 m/s。到第 77 步为 −0.435 m/s，这段观测里石块中心最远到达 Z = +0.253 m。冰墙先承受碰撞，再沿九块模板拆开。提拉前逐片记录地面接触，提拉后逐片核对同一个世界 ID、凸包、冰材质和升高量。此处每块使用一槽 J01 控制，共用提拉余额。三组实耗依次为 3.786、0.225、4.627 mana。既有八石阵列另行回归，8 块升起、3 块派发、5 块释放。[逐片质量、升高、滚动和回执](wa_b1_audit.json)

## S2 · 同形异质

F03 三例共用弧刃场景。配方选择刚体、分段前沿或有限光学薄层。冰配方沿用 v0.3 对水的借材约束，封存报价只分配已付冲量。实机验收把原有冰刃放在发射位；主殿提供可瞄准借用的冰坯。准备与交付时分别核对材料和完整模板。[三种介质图板](s2_f03_three_essences.jpg)

| 实录 | 观测 |
|---|---|
| F03 冰，低速斜擦 | 石柱接触点法向入速 1.625 m/s、切向 2.816 m/s，载荷 1.699。Jolt 回执记录弹偏，柱面附霜并播放刮擦音。冰刃保持完整，随后落地才碎裂。 |
| F03 冰，高速直撞 | 碰柱时载荷 18.711，碎为七个各自滚动的刚体，着地后七块都能再次受力。 |
| F03 冰，半空撤法 | 第 97 步切断控制，撤法前后线速度均为 (0, −0.525, −3.870) m/s，角速度均为 (0.444, 0.691, 0.789) rad/s。0.2 s 后高度从 2.807 m 降到 2.492 m，竖直速度降到 −2.457 m/s。第 137 步撞地拆成七块。 |

冰录像依次播放斜擦、直撞与撤法，保留实际接触时序。撤法例在首发后给定非零初始自旋，以便验证角速度连续性。镜头在拆份后随碎冰移动。[F03 冰实录](s2_f03_ice.mp4)

**F03 压力。** 4 m 弧宽分为 12 段，按 0 起编号。左翼 0–4 号段在柱面依次阻塞，触点生成 5 个世界坐标湍流。5–11 号段继续推进，7 号段对后靶交付一次 3.500 N·s，遮挡侧靶体水平位移为 0。已付预算 162.515310 N·s，局部耗散 67.714712，交付 3.500000，余额 91.300597。配置射程 7.6 m，本例的 1.8 s 过程时限先到，前沿实际行程 7.2 m。每个物理步从代理读回的状态与载体 ShaderMaterial 的分段值一致。[F03 压力实录](s2_f03_pressure.mp4)

**F03 光学。** 薄层中心线穿过不透明石柱，走完 7.6 m 后按行程退出。整个过程只有光学回执，机械接触、因柱终止、冲量和火花均为零。柱后两点之间的视线透射率从 1 降到 0.25，过程退出后薄层注销。对照镜头只把画面折射偏移设为零，第 10 物理步的两张无损帧一致，第 142 步有 2,598 个像素的最大通道差超过 8 个 RGB8 色阶。采样位于柱后有限薄层，石柱本身保持遮光。此模型使用有限圆形截面的视线查询及屏幕空间折射。[F03 光学实录](s2_f03_optical.mp4)

**F04 压力。** 12 个角段中，跨越环形接缝的 11、0、1 号段在柱面停止，其他 9 段继续外扩。10 号段在第 133 步把柱后侧方的真实碎石推出；遮挡侧水平位移 0.008 m，开放侧 6.815 m。实付 203.600 N·s，柱面耗散 50.900，碎石收到 8.775，余额 143.925。前沿材质与随行尘粒共用角段状态。[环潮图板](s2_f04_pressure_gap.jpg) · [F04 实录](s2_f04_pressure.mp4)

## 前摇与世界空间余迹

同镜对照统一了 4 m 弧宽、110° 展角、姿态和背景，读取各配方的前摇峰值。图板上排 A 为压力的卷曲压缩，B 为光学的幽暗透镜，C 为冰的晶齿凝霜。下排记录冰体拆份后的晶屑，以及压力过程退出后仍钉在原世界坐标的湍流。短程压力弧在第 118 步退出，到第 124 步仍能定位五个发射器。渲染观察、坐标与生存期已核对，独立人工盲读结果待回填。[无 HUD 同镜图板](s2_telegraph_readability.jpg)

## Jolt 阈值与适用范围

冰的刚度档为 1，石柱、地面、飞石为 2。冰体分割阈值采用 **3.4 m/s 等效载荷**。两材料档位系数的几何平均乘以速度项，速度项为法向接近速度的 80%，加上单位质量估算冲量的 20%，后者上限为法向速度的两倍。三种模板使用同一个判据。Jolt 给出的法向冲量估计在自然块落地时为 919.539 N·s，冰刃直撞时为 214.033 N·s，冰墙与飞石的所选接触点为 0；该点仍有 15.632 m/s 的法向接近速度。已结算碰撞只读取事实，拆份和演出均不向碰撞对重施冲量。

这些数据校验了本次质量、角度和速度下的游戏阈值。模板使用预切结构，超阈值会拆开全部预设接缝。材料包中的微裂候选阈值、岩石脆裂阈值及精确材料强度仍待独立标定。S1 的冰墙预置于试场；实时成墙、冻结所需热汇和产品级角色承载属于后续批次。

## 性能与回归

Apple M6，Metal 3.2 Forward+，1920 × 1080，Jolt 60 Hz。下表来自三个独立窗口运行，关闭 VSync、解除帧率限制，未使用 Movie Maker。统计从第 30 个物理步之后开始，保留长帧。显存列为 Godot RenderingServer 在统一内存设备上报告的峰值，单位为 MiB。

| 场景 | 渲染采样帧 | 平均 FPS | 中位帧时 | P95 | 最长帧 | 渲染资源峰值 |
|---|---:|---:|---:|---:|---:|---:|
| F08 冰墙与碎片 | 364 | 48.99 | 15.769 ms | 22.428 ms | 1,517.790 ms | 254.02 |
| F03 压力 | 282 | 49.29 | 14.230 ms | 18.701 ms | 1,531.897 ms | 247.48 |
| F04 环潮 | 283 | 57.10 | 11.604 ms | 14.096 ms | 1,511.399 ms | 247.36 |

本次三场的平均帧率均低于 60 FPS，约 1.5 s 长帧的原因尚未定位。中端独显、持续自由战斗和完整 2.5 GB 战斗显存门禁尚待测量。归档录像使用固定 30 fps，机读审计单列 Movie Maker 的 CPU 渲染时间和实录帧数。[性能原始计数与媒体校验](wa_b1_audit.json)

| 回归 | 实测结果 |
|---|---|
| Batch 0 / Batch 1 | 65/65、35/35 |
| v0.3 主殿 / Python | 30/30、32/32 |
| WA-B1 集成 | 13 个配置，84 项断言。无窗口运行和对应 Metal 实录分别验收 |
| 离线资源 | 引擎加载 69 个 GLB、原生场景、纹理、音频、材质与着色器。冰、岩介质绑定通过。H01/F03/F08 分别验证 5/7/9 个闭合体与 9/6/15 条接缝 |
| 视频 | 五段 H.264/AAC 成片逐帧解码。各片帧数、音频峰值及 SHA-256 已记录 |

Metal 报告采样器 LOD bias 提示。默认无窗口渲染线程在部分碎冰镜头退出时报告一个 DummyShader RID 泄漏。WA-B1 无窗口资产门禁显式使用独立渲染线程，重跑 13 组通过。Godot 将此线程模式标记为实验性。Metal 录像、实际帧时及主殿回归使用原渲染线程设置。早期光学对照发现负光吸收重复压暗折射，已将飞行透射与前摇暗核分开。碎冰跟拍限制在中殿内，避免柱饰遮挡回收动作。

## 复验

从仓库根目录运行，GODOT 指向 Godot 4.5.1，FFMPEG 指向含 libx264 的 FFmpeg。图板脚本使用 Pillow、NumPy 与中文字体。macOS 以外可配置 WA_B1_FONT 与 WA_B1_TITLE_FONT。

```sh
mkdir -p .local/wa-b1/published
"$GODOT" --headless --editor --path game --import > .local/wa-b1/final-import.log 2>&1
for t in batch0 batch1; do
  "$GODOT" --headless --path game --fixed-fps 60 --quit-after 1000 \
    --script "res://world_law/tests/$t.gd" > ".local/wa-b1/$t.log" 2>&1 || exit 1
done
uv run --no-project --python 3.12 --with jsonschema==4.26.0 python -m tools.magic_dsl_v0_3.engine_check \
  "$GODOT" --output .local/wa-b1/hall.json
git rev-parse 1a303ae4f1411018cf9be864f5b1a4870889b74c > .local/wa-b1/archive.rev
git archive 1a303ae4f1411018cf9be864f5b1a4870889b74c -- tests tools/magic_dsl_v0_3 \
  game/data/magic_v0_3 docs/v0.3.1/column_field_observations.json | tar -xf - -C .local/wa-b1/published
(cd .local/wa-b1/published && uv run --no-project --python 3.12 --with jsonschema==4.26.0 \
  python -m unittest discover -s tests -v > ../python.log 2>&1)
python3 tools/asset_pipeline/wa_b1_gate.py --godot "$GODOT"
python3 tools/asset_pipeline/wa_b1_gate.py --godot "$GODOT" --capture --ffmpeg "$FFMPEG"
```

封存图板与审计时，先写入资源校验、八石对照与独立帧时，再运行打包脚本。

```sh
uv run --no-project --python 3.11 --with jsonschema --with numpy --with pillow \
  python tools/asset_pipeline/verify_b1_media.py > .local/wa-b1/media.log
uv run --no-project --python 3.11 --with bpy==4.5.3 --with manifold3d --with scipy \
  python tools/asset_pipeline/build_b1_chunks.py --verify-only > .local/wa-b1/geometry.log
"$GODOT" --headless --path game --fixed-fps 60 --quit-after 7800 \
  res://art_lab/experiments/CrownHall.tscn -- --record --fixture=stone --members=8 > .local/wa-b1/host8.log 2>&1
for t in panel pressure ring; do
  "$GODOT" --path game --rendering-driver metal --resolution 1920x1080 --disable-vsync --max-fps 0 \
    res://art_lab/wa_b1/bench.tscn -- "--take=$t" --timing > ".local/wa-b1/$t.timing.log" 2>&1 || exit 1
done
export FFMPEG
uv run --no-project --python 3.12 --with numpy --with pillow python tools/asset_pipeline/wa_b1_evidence.py
```
