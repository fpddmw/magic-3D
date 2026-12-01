# ActorBench · 握持与负重动作复核

同一只右手在相同腕部机位、灯光和持械待机 0.25 秒时的前后对照，可直接看清两次雕塑的差别。法师的拇指跨在食指外侧，手指收紧后仍能看见杖身从虎口伸出。骑士握紧时，四段指甲片绕过柄身，剑格与护腕之间留有间隔。正面、侧面近景另有检查补光，主机位和计时均使用共享灯架。[同机位修订对比](grip_revision_ab.jpg) · [四格握持特写](hand_grip_closeups.jpg)

## 动作与画面

| 角色 | 实机可见的变化 | 证据 |
|---|---|---|
| 法师 | 待机把杖留在右前方。行走时肩胯反旋，步幅收在袍内。施法从沉胯、垫步到送杖，第 55 帧杖尖向角色前上方。0.65 秒翻滚时沿身侧收杖再起身。长袍会遮住部分小腿，靴尖和袍边可用来读步。 | [四条动作各八帧](mage_motion_strips.jpg) |
| 石甲骑士 | 待机双脚承重，剑斜垂于右侧。重斩在 0.62 秒保持屈肘，第 54 帧提剑至右肩后上方，第 68 帧跨步送剑，第 80 帧进入制动。受创时右脚后撤承重。 | [四条动作各八帧](knight_motion_strips.jpg) |
| 共享机位 | 52.5°、FOV 30°、18 m 下的角色相对尺度、施法主光接管与重斩局部顿帧。 | [主机位 1080p](actor_bench_overview.png) · [模式对照](actor_bench_modes.jpg) |

两套 Blender Action 以肩带动上臂、屈肘和前臂旋转，再叠加腕部收放。骨盆、胸廓与支撑脚独立编排。施法保留 60 Hz 的 1 / 32 / 48 / 55 / 72 帧，重斩保留 1 / 54 / 68 / 80 / 130 帧。两位角色的动作库均可追溯到经摘要核对的 CC0 1.0 素材。[动作授权与各片段来源](../../../../game/assets/animations/LICENSES.md) · [姿态变形对照](../character_rig/character_pose_deform_check.jpg) · [角色多角度](../character_rig/character_textured_turntable.jpg)

## 原生资源验证

Godot 以 240 Hz 采样八条已导入动画，同时补采精确节拍，共 3,008 个样本。所有样本的武器握点与挂点距离为 0 mm。武器轴线与身体胶囊相交 0 次，最小净空为 14.26 mm。整件武器的凸包另行检查对地距离，翻滚时含装饰杖头的最低点为 6.10 mm。八条片段的右腕平移轨道均为 0。法袍另取 85 个时刻测试 3,401 个下半身三角面，非相邻面相交 0 对。[动作逐项记录](motion_qa_audit.json) · [蒙皮、握口与贴图审计](../character_rig/rig_audit.json)

| 检查 | 结果 |
|---|---:|
| ActorBench，Metal / 无头 | 39/39 · 16/16 |
| courtyard_actors 无头回归（含调参台联动） | 52/52 |
| 角色资产回读，Metal / 无头 | 均为 0 错误 |
| 角色贴图 VRAM 压缩与 mipmap | 12/12，0 违规 |

Apple M6、Godot 4.5.1 Forward+ Metal、1920×1080，使用共享 AgX、体积雾、Glow、2048 阴影与 SOFT_MEDIUM。施法与重斩运行中预热 120 帧，记录 360 帧。将验真台原有 20 块铺石按相同材质合并为 3 个渲染表面，保留几何、碰撞与灯光。合并前同负载中位帧时为 10.593 ms。[性能与渲染设置回读](actor_bench_perf.json)

| 中位帧时 | P95 | P99 | 峰值显存 | 主机位法师高度 |
|---:|---:|---:|---:|---:|
| **8.616 ms** | 14.061 ms | 15.543 ms | 290.31 MiB | 123.05 px |

## 复现

从仓库根运行。先刷新主工程导入，再运行两项无头检查和 Metal 验真。ActorBench 截图和原始测量写入本目录。握拳重修和角色侧车生成步骤见[角色绑定复现](../character_rig/README.md#复现)。

```sh
godot=.local/godot/Godot.app/Contents/MacOS/Godot
"$godot" --headless --path game --import
"$godot" --headless --path game --fixed-fps 60 --script res://runtime/courtyard_actors/test_courtyard_actors.gd
"$godot" --headless --path game --fixed-fps 60 --script res://art_lab/actor_bench/verify_actor_bench.gd
"$godot" --path game --rendering-method forward_plus --rendering-driver metal \
  --audio-driver Dummy --disable-vsync --max-fps 0 --resolution 1920x1080 --position 0,0 \
  --script res://art_lab/actor_bench/verify_actor_bench.gd
python3 tools/asset_pipeline/audit_slice_imports.py --scope game/assets/models/characters
```

七张指定图已逐张视觉复核。审美签字待用户审阅。
