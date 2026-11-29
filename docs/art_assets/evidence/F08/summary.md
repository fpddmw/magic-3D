# F08 开放帷幕 · 原子与组合验收

Godot 4.5.1、Metal Forward+、Apple M6（Apple9）、Jolt 3D 实机观测。承重幕有 109 个接触物理帧，这 109 帧都在受击面上显示了 X13。遮光幕使用相同的投石参数，全程 0 次幕面接触、0 帧裂纹。两道技术门禁通过，人工审美评议待签收。[组合审计](f08_composition_audit.json)

## Gate 1 · 先验单件与复用

| 看台 | 实机观测 |
|---|---|
| [X13 单件与五个 F08 阶段](../F08_atoms/f08_atom_keyframes.jpg) | 前五行只播放膜面自身。F08-01 从左侧缝线展开，F08-02 从根线上涌，两者分别采样公共 Curve。末行为单个 X13 在中性试片上的接触前、受压、回弹和脱离。脱离帧与初始帧在 8 级灰度差阈值下相差 0 像素。 |
| [同帧双宿主对照](../F08_atoms/f08_x13_reuse.jpg) | 同一个 X13 PackedScene 同时挂在 F08 弧幕和 H02 石板上。石板使用既有 Blender 石楔网格、石灰岩材质和从该网格生成的静态碰撞体。两枚限位探针各自得到 0.70 负载。膜面局部压陷，石板保持刚性，两处在探针脱离后都清除覆盖。画面隐去探针以露出受击面。 |
| [灰模](f08_gray_review.png) · [表现包](f08_viewer_modes.png) · [裂纹阈值](load_crack_thresholds.png) | 弧幕和平展幕各有 8,584 个顶点、两套 UV 与五个形态键。灰模和三种表现包使用同一尺度。阈值图记录离线加工后的 X13 单通道 Mask。 |
| [打断对照](f08_interrupt_check.png) · [逐例记录](bench.trace.json) | 五个阶段分别从 25%、55%、85% 转入裂解或收帷，共 30 组。切入瞬间的最大跳变为 0。F08-04 行使用真实 Jolt 快照，测量交接后卸载 X13。 |

跨宿主装配由场景资源声明。两处引用同一份 X13，通过 `surface_path` 选择宿主网格；负载覆盖材质各自实例化。看台将接触点、法向和负载交给同一入口。膜面从共享表面位移参数读取形变，X13 持有裂纹采样、局部弹性响应和卸载逻辑。[双宿主场景](../../../../game/art_lab/f08/reuse_pair.tscn) · [Gate 1 机读记录](../F08_atoms/gate1.json)

## Gate 2 · 大殿配方

| 配方与影片 | 形成与实际挂载 | 世界回执与退出 |
|---|---|---|
| [v1_load 承重光幕](v1_load.mp4) | `edge_tear` 沿缝撕开，前摇加展开共 1.32 s。第 114 个物理 tick（1.90 s）读到首次正负载，于 ArcVeil 受击面挂载 X13。 | 7 kg 验货石、10 kg 标定容量。三次进入接触，离面即卸载。载荷与裂纹峰值均为 0.70，石块质心 z 最小为 +0.299 m。[逐帧记录](v1_load.trace.json) |
| [v2_occlude 遮光幕](v2_occlude.mp4) | 同一载体、同一形成曲线与投射条件。P03 的组合清单没有伴随原子，幕面碰撞层为 0。 | 241 个采样点的接触、挂载、裂纹和回弹全为 0，石块穿至 z = −7.729 m。中性台另向同一配方装配入口注入实测的旧回执 0.70，仍是 0 挂载、0 裂纹。[逐帧记录](v2_occlude.trace.json) |
| [v3_ground 贴地涌起](v3_ground.mp4) | 大殿地面射线命中 (0, 0, 0) m。第 8 个物理 tick（0.133 s）在该点挂载共享 X07，0.233 s 开始采样 `ground_surge`。锚点下移 12 mm，使网格下摆与地面相接。 | 1.283 s 主动撤除时仍保留 0.02257 的升幕形态权重。收帷从该状态继续，最终闭合。全程 0 帧裂纹。[逐帧记录](v3_ground.trace.json) |

三个变奏由同一大殿入口读取 JSON 组合清单。审计将声明与实际场景路径、父节点、曲线资源和每一物理帧的挂载记录核对。`load_cracks` 读取当前绑定在宿主上的覆盖材质权重。物理采样为 60 Hz，影片为 H.264、1920 × 1080、30 fps，依次为 4.00、4.00、2.80 s。[大殿关键帧](f08_hall_keyframes.jpg) · [媒体核验](verification.json)

## 资产归属

- F08 保留 Blender 载体、五个基础阶段、经纬与侵蚀贴图、P19/P04/P03 材质。UV0 采样织纹与侵蚀，UV1 描述沿幕与根冠高度。B03 双臂开帷位于公共动作目录。[F08 资产](../../../../game/art_kit/families/F08_open_veil/) · [B03 动作](../../../../game/art_kit/choreography/B03_dual_open.tres)
- X13 独立持有离线裂纹 Mask，沿回执切平面采样宿主原网格。X07 使用 `10f8f5c` 的压尘环和粒子资源。共享曲线与 D01/D04/S14 来自同一固定版本，新增的两条形成曲线也位于公共目录。[X13](../../../../game/art_kit/effects/X13_load_cracks/) · [X07](../../../../game/art_kit/effects/X07_pressure_dust_ring/) · [曲线](../../../../game/art_kit/curves/) · [环境](../../../../game/art_kit/environment/)
- 既有 ImageGen 概念、经纬、侵蚀和裂纹原稿保留在制作侧。离线加工脚本将两张膜面贴图与 X13 Mask 分别写入所属目录。[原稿](../../../../game/assets/vfx_source/F08_open_veil/) · [制作管线](../../../../tools/asset_pipeline/) · [三份配方](../../../../game/art_lab/f08/recipes/)

## 复验

从仓库根目录运行，`F08_TMP` 使用工作树外的临时路径。示例需要 Godot 4.5.1、Python 与 Pillow、FFmpeg、ffprobe，以及图板所用的中文字体。其他 Forward+ 设备可选其支持的渲染驱动。

```sh
F08_TMP=$(mktemp -d)
F08_EVIDENCE=docs/art_assets/evidence/F08
godot --headless --path game --import
for bench in atomic_bench bench; do
  godot --path game --rendering-driver metal --resolution 1440x810 \
    "res://art_lab/f08/$bench.tscn" -- --shots="$F08_TMP/shots"
done
python3 tools/asset_pipeline/build_f08_evidence.py "$F08_TMP/shots" --gate 1

for v in v1_load v2_occlude v3_ground; do
  godot --path game --rendering-driver metal --fixed-fps 30 \
    --write-movie "$F08_TMP/$v.avi" res://art_lab/f08/hall.tscn -- \
    --recipe="res://art_lab/f08/recipes/$v.json" --observations="$PWD/$F08_EVIDENCE/$v.trace.json"
  frames=$(python3 -c 'import json,sys; print(round(json.load(open(sys.argv[1]))["seconds"]*30))' "game/art_lab/f08/recipes/$v.json")
  ffmpeg -y -loglevel error -i "$F08_TMP/$v.avi" -an -frames:v "$frames" \
    -c:v libx264 -crf 18 -pix_fmt yuv420p -movflags +faststart "$F08_EVIDENCE/$v.mp4"
done
python3 tools/asset_pipeline/build_f08_evidence.py "$F08_TMP/shots" --gate 2
```

本轮覆盖限位看台、三份固定步长实机录像和 Jolt 标定回执。运行日志只有 Metal 的采样器 LOD bias 提示。正式玩法容量、玩家辨读、人工审美及目标硬件实时帧率仍待各自验证。
