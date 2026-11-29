# Look-Dev 门禁 2 · WA-B2 水、热与承载

六个配置在无窗口、Metal 录像及关闭 VSync 的 Metal 窗口中，每轮均通过 **128/128** 项断言。S3 和 J09 实例化生产版天文学家，保留原角色胶囊、行走控制和承重回执。S4 与 J04 中湿木仍先消耗汽化潜热，再点燃。六场的平均帧率均低于 60 FPS。大殿视觉评审待用户确认。[四项意向图板](b2_j04_j08_j09_j10_matrix.jpg) · [机读审计](wa_b2_audit.json)

## S3 与 J08 · 同一池水，两种过河方式

两次独立运行使用同一座倒角蓄水石槽、岸沿、角色起点与 `astronomer.glb`。模型骨骼读取实际位移及离地状态，步态和施法手势跟随生产版 `CharacterBody3D / player.gd`。踏水例选用**仅施法者可用**的有限支撑面。角色横穿液态波纹，抵达对岸，再折返池心。7 kg 角色的承重读数为 68.6 N，占 160 N 容量的 42.9%。第 226 步切断授予，第 227 步角色失去地面接触，第 237 步脚底已没入水面超过 15 cm，最终落在池底。撤法前后脚底高度从 1.929 m 降至 0.550 m，液态 lot 保留 16,506 kg。[水面与冰桥图板](s3_water_walk_vs_ice_bridge.jpg) · [连续实录](s3_water_vs_ice.mp4)

冻桥例用 12 次付费相变，在同一个 `cistern` 单元内把同一批 `spring` 水冻成 F11。水初始位于相变温度。第 95 步撤去外加支撑后，角色开始过桥。在桥内区有 **89 个物理步**同时满足原生地面接触和脚下射线命中冰体。角色抵达对岸后才装上测载面。7,800 kg 的试载石以 5.1 m/s 的初始横向速度入射，接触时施加 76,440 N，超过冰截面 60,000 N 的门槛，第 273 步沿 Batch 1 的 H01 五块、九条接缝模板拆开。五块均有独立 Jolt 刚体、预切凸包和原始 lot 份额。拆分后五块的质心位移为 0.134–0.411 m。缺热汇和缺水池均拒收，诊断分别为 `missing_heat_sink` 和 `missing_water_cell`，热汇余额与冰量保持初值。[守恒与拒收记录](wa_b2_audit.json)

## S4 与 J04 · 热传递、接水和引燃

水平 F08 的火舌沿世界 +Y 上卷，照亮附近石台与接触点蒸汽。木纹湿度与点燃状态读取宿主回执，点燃后逐渐显出炭裂余烬。火幕与三目标两场各实测最多 3 盏魔法暖灯。承重火幕的机械支撑和热作用分别结算。火幕先拦住一块 62 kg 的石块，实测 `load_ratio` 峰值 0.6905。F08 的 `load_bulge` 形变每步读取承重比例。有限水源沿三个出口分别打在火幕、湿木和地面，三个接触点实际获得 8 g、12 g、4 g 湿膜。幕面和木材的 `steam_evaporate` 在接水回执的世界坐标生成。第 218 步切断支撑时石块正在休眠，随后唤醒，竖直速度降到 −4.316 m/s，中心从 2.716 m 落至 0.455 m。火幕继续供热，地面保留 4 g 湿膜。[火幕接水图板](s4_fire_veil_water_wood.jpg) · [承重、蒸腾与落石实录](s4_fire_veil_steam.mp4)

J04 使用同一个定点 F01 火核、同一个热账、同场三个 40 kg 宿主。每个目标的受热区均收到 **45 次 × 900 J** 的等额脉冲。左侧石块只留热迹。干木在第 109 步读到点燃回执。湿木先蒸发 12 g 水并吸收 27,120 J 潜热，第 247 步读到首笔显热，第 289 步点燃并留下焦痕。湿木比干木晚 **3.00 s**。受热区采用 30 J/K 的局部等效热容，木材引燃阈值为 520 K。石块、干木、湿木共用 `thermal_exchange`，各自的可燃性与剩余膜质量决定结局。[三目标同场实录](j04_three_targets.mp4)

## S5、J09 与 J10 · 切断、接应和局部坍塌

施法者通过世界账本找到敌方光幕的关系，调用 `sever_relation()`。原来的 70 kg 石块从 4.596 m 处下落。在中心降至 3.654 m、竖直速度达 −4.159 m/s 时，另一束 `guided_motion` 经 `constraint_proxy` 接手。整个过程最低点为 2.602 m，接稳时速度为 0.046 m/s，转移结束时距目标锚点 6.8 mm。审计记录了 242 次有上限的引导冲量，单步峰值 25.384 N·s。原石始终使用同一个世界 ID 和 lot。[切断、接应与倾泻图板](s5_sever_catch_and_pour.jpg) · [实录，下半段为石桥试载](s5_sever_catch_pour.mp4)

同一镜头中，另一条外术关系撑起 F08 水幕。切断后，上池的 750 kg 水沿有限出口流向地面，源、目的池与接触湿膜逐份过账。接水期间共 94 个物理步收到正水量转移回执，出口的折射水带与泡沫随这些回执显现，另记录到 13 组出口和接触点飞溅。矩阵图右下格截取同次实录的出口与下池。月影处水带对比度低，轮廓可从石纹折射、泡沫与下方湿边辨认。收水后，地面保留 7 g 湿膜，下池保有 749.993 kg，其中 150 kg 又实际冻结，余下 599.993 kg 仍为液态。用 0.05 S/m 的给定介质电导率探测池子相对两面，几何等效电导从 4.793 mS 降至 3.834 mS。此项覆盖积水的局部导电读数，跨物体放电网络归 Batch 3。[逐步水量与电导探测](wa_b2_audit.json)

J09 将 Gate 1 倒角扇形桥面的石排沿弧展开，分别装在三个原桥面宿主上，保留石面 UV、切线、碰撞和四条具名拼缝。桥端使用配套石墩。角色实际踏过三跨，每跨都测到 68.6 N。角色抵达对岸后，80 kg 的试载石在中跨施加 784 N，超过该跨 350 N 的承载上限。第 202 步只有中跨解开它的两条接缝并作为刚体坠落，两侧桥面留在原高，各自保留与岸端相连的接缝。三块原石各保留 210 kg。[四项意向对照](b2_j04_j08_j09_j10_matrix.jpg)

## 逐账核平

六次独立录像中共核对 18 个材料 lot 实例。每个 lot 按整数毫克分别比较发行量与所有期末持有者，差额全为 0 mg。审计列出每个持有者，包括湿膜所在的表面、蒸汽区和五块碎冰。同一池内的冰、液份额均包含在该池库存之内。[逐 lot 原始份额](wa_b2_audit.json)

| 热账 | 净扣账 J | 对材料的显热 J | 对材料的潜热 J | 差额 µJ |
|---|---:|---:|---:|---:|
| J08 冰桥热汇 | 5,513,004,000 | 0 | −5,513,004,000 | 0 |
| S4 火幕热源 | 162,000 | +116,800 | +45,200 | 0 |
| J04 火核热源 | 121,500 | +94,380 | +27,120 | 0 |
| J10 下池热汇 | 50,100,000 | 0 | −50,100,000 | 0 |

热汇扣除可吸收额度，表中负号表示热量离开材料。火幕和火核另用期末显热、原 lot 的蒸汽质量及湿膜尚存潜热独立回算，两种核账方法一致。天然冰石依世界记录留存，外术账本只管理授予、容量与供给。

## Apple M6 实时观测

每场有两枚反射探针、14 盏建筑壁盆和能量 1.30 的月光。Apple M6（Apple9），Metal 3.2 Forward+，Jolt 60 Hz。六场各自在关闭 VSync、解除限帧的窗口中运行，逐场核实 1920 × 1080 渲染面。第 30 个物理步后记录渲染帧的墙钟间隔，包含长帧。RenderingServer 渲染资源峰值与 Godot 静态分配器读数在 JSON 中分列。四段归档影片另以固定 30 FPS 录制。旧版列取 Gate 1 基线封存的六个同名 WA-B2 镜头。[旧版审计](https://github.com/fpddmw/magic-3D/blob/cc9b3ba/docs/art_assets/evidence/wa_b2/wa_b2_audit.json)

| 镜头 | 旧版 → 本次 FPS | 采样帧 | 中位 ms | P95 ms | 最长 ms | >33.33 / >100 ms 帧数 | 渲染峰值 MiB（增量） |
|---|---:|---:|---:|---:|---:|---:|---:|
| 踏水 | 66.62 → **13.08** | 86 | 69.341 | 133.440 | 1,373.762 | 55 / 11 | 825.39（+524.83） |
| 冰桥 | 62.04 → **13.88** | 95 | 62.698 | 133.500 | 1,313.196 | 57 / 13 | 829.44（+520.89） |
| 承重火幕 | 43.07 → **10.65** | 89 | 94.712 | 172.085 | 1,376.458 | 59 / 38 | 957.47（+621.45） |
| 三目标火核 | 51.57 → **9.58** | 76 | 99.168 | 160.614 | 1,018.608 | 66 / 34 | 956.67（+621.45） |
| 接石与倾泻 | 60.89 → **15.83** | 103 | 53.471 | 142.794 | 737.833 | 66 / 14 | 830.67（+525.16） |
| 拼缝石桥 | 76.70 → **13.15** | 79 | 57.627 | 140.034 | 1,341.860 | 44 / 9 | 811.55（+515.36） |

三目标火核平均 9.58 FPS，承重火幕的 P95 达 172.085 ms，渲染资源峰值为 957.47 MiB。整组与旧版相比出现明显回退，短时镜头不足以核定持续战斗的 2.5 GB 显存预算。各项美术改动对帧时的独立贡献尚未测量。WA-B1 另附相对于 `70e52e0` 的逐镜对照。[WA-B1 性能表](../wa_b1/summary.md#apple-m6-实时观测)

## 资源与回归

编辑器重建了 WA-B2 指定五个目录的 37 个导入缓存，82 个原生资源加载成功。WA-B1 的资源扫描覆盖 136 项。离线检查通过 30 个 Godot 文本资源、11 个 Shader 与 3 个 GDScript。水与热介质的重制贴图逐文件比对 Gate 1 的 SHA-256 与分辨率，冰、岩、水另从原始主源复核派生。F11 柱形与板形的闭合模板相对体积差为 9×10⁻⁸ 和 1×10⁻⁶。四段成片均已逐帧解码并校验音轨。八张成片图板与九段影片的哈希分别收录于两份审计。相对 `cc9b3ba`，`game/world_law/` 路径差异为零。[WA-B2 审计与媒体清单](wa_b2_audit.json) · [WA-B1 审计与媒体清单](../wa_b1/wa_b1_audit.json)

| 门禁 | 通过数 |
|---|---:|
| batch0 / batch1 | 65/65 · 35/35 |
| batch2_support / batch2_thermal | 70/70 · 39/39 |
| hall_v03 / 封存 python_v03 | 30/30 · 32/32 |
| wa_b1 | 13 个配置，84/84 |
| wa_b2 | 6 个配置，每轮 128/128 |

## 复验

自仓库根目录运行。导出 `GODOT`（4.5.1）与 `FFMPEG`（含 libx264 和 AAC）可执行路径，`GDPARSE` 指向 gdtoolkit 的 gdparse。以下使用新建的本地输出目录，顺序完成实时采样和录制。中间单镜录像、光学无损对照与排版预览可在成片校验后清理，原始日志和逐镜 JSON 可留在本机复核。

```sh
export WA_B1_WORK="$PWD/.local/ld-gate2/b1" WA_B2_WORK="$PWD/.local/ld-gate2/b2"
mkdir -p "$WA_B1_WORK/published" "$WA_B2_WORK"
"$GODOT" --headless --editor --path game --import > "$WA_B1_WORK/final-import.log" 2>&1
python3 -B tools/asset_pipeline/wa_b2_gate.py --mode import
uv run --no-project --python 3.12 --with pillow --with numpy python -B tools/asset_pipeline/process_ld_ice_rock_water.py --check
uv run --no-project --python 3.11 --with jsonschema --with numpy --with pillow python -B tools/asset_pipeline/verify_b1_media.py > "$WA_B1_WORK/media.log"
uv run --no-project --python 3.11 --with bpy==4.5.3 --with manifold3d --with scipy python -B tools/asset_pipeline/build_b1_chunks.py --verify-only > "$WA_B1_WORK/geometry.log"
uv run --no-project --script tools/asset_pipeline/verify_b2_media.py > "$WA_B2_WORK/media.log"
for t in batch0 batch1 batch2_support batch2_thermal; do
  "$GODOT" --headless --path game --fixed-fps 60 --quit-after 1400 --script "res://world_law/tests/$t.gd" > "$WA_B2_WORK/$t.log" 2>&1 || exit 1
done
cp "$WA_B2_WORK/batch0.log" "$WA_B2_WORK/batch1.log" "$WA_B1_WORK/"
uv run --no-project --python 3.12 --with jsonschema==4.26.0 python -m tools.magic_dsl_v0_3.engine_check "$GODOT" --output "$WA_B1_WORK/hall.json"
cp "$WA_B1_WORK/hall.json" "$WA_B2_WORK/"
git rev-parse 1a303ae4f1411018cf9be864f5b1a4870889b74c > "$WA_B1_WORK/archive.rev"
git archive 1a303ae4f1411018cf9be864f5b1a4870889b74c -- tests tools/magic_dsl_v0_3 game/data/magic_v0_3 docs/v0.3.1/column_field_observations.json | tar -xf - -C "$WA_B1_WORK/published"
(cd "$WA_B1_WORK/published" && uv run --no-project --python 3.12 --with jsonschema==4.26.0 python -m unittest discover -s tests -v > ../python.log 2>&1)
cp "$WA_B1_WORK/python.log" "$WA_B2_WORK/"
"$GODOT" --headless --path game --fixed-fps 60 --quit-after 7800 res://art_lab/experiments/CrownHall.tscn -- --record --fixture=stone --members=8 > "$WA_B1_WORK/host8.log" 2>&1
python3 -B tools/asset_pipeline/wa_b1_gate.py > "$WA_B2_WORK/wa_b1.log"
python3 -B tools/asset_pipeline/wa_b2_gate.py --mode headless
for t in panel pressure ring; do
  "$GODOT" --path game --rendering-driver metal --resolution 1920x1080 --disable-vsync --max-fps 0 res://art_lab/wa_b1/bench.tscn -- "--take=$t" --timing > "$WA_B1_WORK/$t.timing.log" 2>&1 || exit 1
done
python3 -B tools/asset_pipeline/wa_b2_gate.py --mode timing
python3 -B tools/asset_pipeline/wa_b1_gate.py --capture --ffmpeg "$FFMPEG"
python3 -B tools/asset_pipeline/wa_b2_gate.py --mode movie --ffmpeg "$FFMPEG"
uv run --no-project --python 3.12 --with numpy --with pillow python -B tools/asset_pipeline/wa_b1_evidence.py
uv run --no-project --python 3.12 --with pillow python -B tools/asset_pipeline/wa_b2_evidence.py
```
