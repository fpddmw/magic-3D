# WA-B2-Gate · 水、热与承载

六个 Godot 4.5.1 / Jolt 镜头各通过无窗口、Metal 录像、Metal 实时窗口三次验收，每轮共 120 项断言。踏水角色在撤法后的下一物理步离地。相同水池冻结后，角色走到对岸，冰体只在后续过载时碎裂。两组镜头的平均帧率低于 60 FPS，最慢的是承重火幕。下述数据来自引擎实录与账本，控制输入由验收场重放。人工审美评议、玩家实测与中端独显数据待补。[四项意向图板](b2_j04_j08_j09_j10_matrix.jpg) · [机读审计](wa_b2_audit.json)

## S3 与 J08 · 同一池水，两种过河方式

两次独立运行使用同一座水池、岸沿、角色起点和生产版 `CharacterBody3D / player.gd`。踏水例选用**仅施法者可用**的有限支撑面。角色横穿液态波纹，抵达对岸，再折返池心。7 kg 角色的承重读数为 68.6 N，占 160 N 容量的 42.9%。第 226 步切断授予，第 227 步角色失去地面接触，第 237 步脚底已没入水面超过 15 cm，最终落在池底。撤法前后脚底高度从 1.929 m 降至 0.550 m，液态 lot 保留 16,506 kg。[水面与冰桥图板](s3_water_walk_vs_ice_bridge.jpg) · [连续实录](s3_water_vs_ice.mp4)

冻桥例用 12 次付费相变，在同一个 `cistern` 单元内把同一批 `spring` 水冻成 F11。水初始位于相变温度。第 95 步撤去外加支撑后，角色开始过桥。在桥内区有 **89 个物理步**同时满足原生地面接触和脚下射线命中冰体。角色抵达对岸后才装上测载面。7,800 kg 的试载石以 5.1 m/s 的初始横向速度入射，接触时施加 76,440 N，超过冰截面 60,000 N 的门槛，第 273 步沿 Batch 1 的 H01 五块、九条接缝模板拆开。五块均有独立 Jolt 刚体、预切凸包和原始 lot 份额。拆分后五块的质心位移为 0.134–0.411 m。缺热汇和缺水池均拒收，诊断分别为 `missing_heat_sink` 和 `missing_water_cell`，热汇余额与冰量保持初值。[守恒与拒收记录](wa_b2_audit.json)

## S4 与 J04 · 热传递、接水和引燃

承重火幕的机械支撑和热作用分别结算。火幕先拦住一块 62 kg 的石块，实测 `load_ratio` 峰值 0.6905。F08 的 `load_bulge` 形变每步读取承重比例。有限水源沿三个出口分别打在火幕、湿木和地面，三个接触点实际获得 8 g、12 g、4 g 湿膜。幕面和木材的 `steam_evaporate` 在接水回执的世界坐标生成。第 218 步切断支撑时石块正在休眠，随后唤醒，竖直速度降到 −4.316 m/s，中心从 2.716 m 落至 0.455 m。火幕继续供热，地面保留 4 g 湿膜。[火幕接水图板](s4_fire_veil_water_wood.jpg) · [承重、蒸腾与落石实录](s4_fire_veil_steam.mp4)

J04 使用同一个定点 F01 火核、同一个热账、同场三个 40 kg 宿主。每个目标的受热区均收到 **45 次 × 900 J** 的等额脉冲。左侧石块只留热迹。干木在第 109 步读到点燃回执。湿木先蒸发 12 g 水并吸收 27,120 J 潜热，第 247 步读到首笔显热，第 289 步点燃并留下焦痕。湿木比干木晚 **3.00 s**。受热区采用 30 J/K 的局部等效热容，木材引燃阈值为 520 K。石块、干木、湿木共用 `thermal_exchange`，各自的可燃性与剩余膜质量决定结局。[三目标同场实录](j04_three_targets.mp4)

## S5、J09 与 J10 · 切断、接应和局部坍塌

施法者通过世界账本找到敌方光幕的关系，调用 `sever_relation()`。原来的 70 kg 石块从 4.596 m 处下落。在中心降至 3.654 m、竖直速度达 −4.159 m/s 时，另一束 `guided_motion` 经 `constraint_proxy` 接手。整个过程最低点为 2.602 m，接稳时速度为 0.046 m/s，转移结束时距目标锚点 6.8 mm。审计记录了 242 次有上限的引导冲量，单步峰值 25.384 N·s。原石始终使用同一个世界 ID 和 lot。[切断、接应与倾泻图板](s5_sever_catch_and_pour.jpg) · [实录，下半段为石桥试载](s5_sever_catch_pour.mp4)

同一镜头中，另一条外术关系撑起 F08 水幕。切断后，上池的 750 kg 水沿有限出口流向地面，源、目的池与接触湿膜逐份过账。接水期间记录到 13 组出口和接触点飞溅。收水后，地面保留 7 g 湿膜，下池保有 749.993 kg，其中 150 kg 又实际冻结，余下 599.993 kg 仍为液态。用 0.05 S/m 的给定介质电导率探测池子相对两面，几何等效电导从 4.793 mS 降至 3.834 mS。此项覆盖积水的局部导电读数，跨物体放电网络归 Batch 3。[逐步水量与电导探测](wa_b2_audit.json)

J09 的三跨石桥有四条具名拼缝。角色实际踏过三跨，每跨都测到 68.6 N。角色抵达对岸后，80 kg 的试载石在中跨施加 784 N，超过该跨 350 N 的承载上限。第 202 步只有中跨解开它的两条接缝并作为刚体坠落，两侧桥面留在原高，各自保留与岸端相连的接缝。三块原石各保留 210 kg。[四项意向对照](b2_j04_j08_j09_j10_matrix.jpg)

## 逐账核平

六次独立录像中共核对 18 个材料 lot 实例。每个 lot 按整数毫克分别比较发行量与所有期末持有者，差额全为 0 mg。审计列出每个持有者，包括湿膜所在的表面、蒸汽区和五块碎冰。同一池内的冰、液份额均包含在该池库存之内。[逐 lot 原始份额](wa_b2_audit.json)

| 热账 | 净扣账 J | 对材料的显热 J | 对材料的潜热 J | 差额 µJ |
|---|---:|---:|---:|---:|
| J08 冰桥热汇 | 5,513,004,000 | 0 | −5,513,004,000 | 0 |
| S4 火幕热源 | 162,000 | +116,800 | +45,200 | 0 |
| J04 火核热源 | 121,500 | +94,380 | +27,120 | 0 |
| J10 下池热汇 | 50,100,000 | 0 | −50,100,000 | 0 |

热汇扣除可吸收额度，表中负号表示热量离开材料。火幕和火核另用期末显热、原 lot 的蒸汽质量及湿膜尚存潜热独立回算，两种核账方法一致。天然冰石依世界记录留存，外术账本只管理授予、容量与供给。

## M6 实时观测

Apple M6、Metal 3.2 Forward+、Jolt 60 Hz。每场独立打开窗口，关闭 VSync 并解除 FPS 限制。实际渲染纹理逐场校验为 1920 × 1080。从第 30 个物理步起采墙钟帧间隔，保留长帧。渲染资源列取自 RenderingServer 在统一内存机器上的报告值，引擎静态内存列取自 Godot 分配器，两列分别统计。系统窗口像素范围另记在 JSON 中。四段归档影片另用固定 30 fps Movie Maker 录制。

| 镜头 | 采样帧 | 平均 FPS | 中位帧时 ms | P95 ms | 最长帧 ms | 渲染资源峰值 MiB | 引擎静态内存峰值 MiB |
|---|---:|---:|---:|---:|---:|---:|---:|
| 踏水 | 354 | 66.62 | 15.252 | 35.069 | 44.678 | 300.56 | 99.75 |
| 冰桥 | 351 | 62.04 | 16.310 | 24.933 | 48.380 | 308.55 | 100.54 |
| 承重火幕 | 315 | 43.07 | 18.820 | 49.776 | 559.564 | 336.02 | 102.33 |
| 三目标火核 | 353 | 51.57 | 18.626 | 32.234 | 65.815 | 335.22 | 102.41 |
| 接石与倾泻 | 357 | 60.89 | 16.472 | 23.289 | 48.342 | 305.52 | 101.16 |
| 石桥 | 370 | 76.70 | 12.864 | 22.527 | 47.596 | 296.19 | 97.34 |

六场均有超过 16.67 ms 的帧。火幕和三目标火核的平均帧率低于 60，最长帧的原因尚待定位。336.02 MiB 是本组短场景的最高渲染资源读数。完整战斗场景的 2.5 GB 预算、持续帧率和中端独显达标情况仍待实测。[每场采样与媒体校验](wa_b2_audit.json)

## 资源与回归

指定五个目录的 27 个导入缓存产物清空后由 Godot 编辑器重建，61 个原生资源通过加载，PackedScene 逐个实例化。离线校验另查验 24 个文本资源、6 个 Shader、3 个 GDScript、媒体主源和音频。F11 柱体与五块模板的注册体积相对差为 9×10⁻⁸，平板与九块模板为 1×10⁻⁶。运行时碎裂镜头采用柱体配置。Metal 报告采样器 LOD bias 提示，无窗口独立渲染线程报告实验性提示。四段成片均逐帧解码，音频峰值、帧数和 SHA-256 见审计。[导入清单与全套回归明细](wa_b2_audit.json)

| 门禁 | 通过数 |
|---|---:|
| Batch 0 / Batch 1 | 65/65 · 35/35 |
| Batch 2 支撑 / 热与水 | 70/70 · 39/39 |
| 主殿 hall_v03 / 封存 python_v03 | 30/30 · 32/32 |
| WA-B1 | 13 个配置，84/84 |
| WA-B2 | 6 个镜头，每种运行方式 120/120 |

## 复验

从仓库根目录运行。GODOT 指向 4.5.1 可执行文件，FFMPEG 指向含 libx264 的 FFmpeg。离线资产验证需要 gdtoolkit 4.5 的 gdparse，路径可通过 GDPARSE 指定。图板脚本在 macOS 使用系统中文字体，其他平台可设置 WA_B2_FONT 与 WA_B2_TITLE_FONT。

```sh
python3 tools/asset_pipeline/wa_b2_gate.py --mode import
uv run --no-project --script tools/asset_pipeline/verify_b2_media.py > .local/wa-b2/media.log
for t in batch0 batch1 batch2_support batch2_thermal; do
  "$GODOT" --headless --path game --fixed-fps 60 --quit-after 1400 \
    --script "res://world_law/tests/$t.gd" > ".local/wa-b2/$t.log" 2>&1 || exit 1
done
uv run --no-project --python 3.12 --with jsonschema==4.26.0 python -m tools.magic_dsl_v0_3.engine_check \
  "$GODOT" --output .local/wa-b2/hall.json
mkdir -p .local/wa-b2/published
git archive 1a303ae4f1411018cf9be864f5b1a4870889b74c -- tests tools/magic_dsl_v0_3 \
  game/data/magic_v0_3 docs/v0.3.1/column_field_observations.json | tar -xf - -C .local/wa-b2/published
(cd .local/wa-b2/published && uv run --no-project --python 3.12 --with jsonschema==4.26.0 \
  python -m unittest discover -s tests -v > ../python.log 2>&1)
python3 tools/asset_pipeline/wa_b1_gate.py --godot "$GODOT" > .local/wa-b2/wa_b1.log
python3 tools/asset_pipeline/wa_b2_gate.py
python3 tools/asset_pipeline/wa_b2_gate.py --mode movie
python3 tools/asset_pipeline/wa_b2_gate.py --mode timing
uv run --no-project --python 3.12 --with pillow python tools/asset_pipeline/wa_b2_evidence.py
```
