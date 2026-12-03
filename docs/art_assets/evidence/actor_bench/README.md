# ActorBench · 礼拜堂角色验真

窗口模式下的两组动作 P95／P99 见[慢帧复测](metal_frame_pacing.md)。20–30 ms 的逐帧分账、GPU 阶段与实测时间线见[Metal 慢帧归因](metal_slow_frame_timeline.md)。下表保留首次披风验真的历史数值。

## 持续施法、失衡与披风

所有新对照板从 1920×1080 Forward+ Metal 的实际帧裁切。近景使用固定镜头与检查照明，关闭验真台的预兆光球。性能测试回到礼拜堂标准主机位，并开启原来的施法照明。

| 对照板 | 观看要点 |
|---|---|
| [三档施法与引导](mage_follow_actions.jpg) | 自上而下为引导循环、释放、被打断、T1、T2、T3。观察骨盆压低、受创脚回撤，以及 T3 持杖手经过肩线继续抬高。各行的帧号使用同一 60 Hz 时基。 |
| [释放逐帧](channel_release_consecutive.jpg) | 第 11 至 17 帧连续取样。第 12 帧提交，之后手臂继续伸展、杖尖沿前方弧线越过身体。 |
| [骑士重失衡与短硬直](knight_poise_comparison.jpg) | 上排单膝落地并保持负重后起身，下排受创退步后立即回守。同一视角可直接比较膝甲与地面高度。 |
| [无风与侧风](cloth_wind_comparison.jpg) · [相反风向连续帧](cloth_wind_consecutive.jpg) | 前一张上排静风、下排起风。后一张按相邻左右两格比较第 30、31、32、33 帧。观察肩披亮边与开衩两侧的落点。 |

在 18 个动作和风场组合中，Godot 以 240 Hz 逐步求解次级骨。回读发生在 `Skeleton3D.skeleton_updated`，包含最终蒙皮影响系数。双腿的四个随骨胶囊各自与 1,437 个受次级骨影响的三角面检查相交。另对 3,401 个下半身三角面执行 BVH 检查，按焊接顶点排除相邻面。全部 5,957 个采样均通过，最小衣料到胶囊净空 11.42 mm。逐片段净空报告的搜索范围截止于 25 mm，更大的间隙统一记作至少 25 mm。稳态相反风向下，肩披与后摆的最大顶点差分别为 17.78 mm、16.85 mm。[衣料与腿部净空](garment_clearance.json) · [下半身逐片段自交记录](garment_surface.json)

武器与身体的检查覆盖 14 条原生片段、5,154 个姿态与节拍取样。最近一次杖杆或剑轴到身体胶囊的净空为 14.26 mm。骑士重失衡时右膝关节最低离地 11.74 cm，膝甲外壳随之压低。[动作及每个释放点](motion_qa_audit.json) · [性能与渲染设置](actor_bench_perf.json) · [回归结果](follow_verification.json)

Apple M6，原生 1080p，每组预热 120 帧、采样 360 帧。角色行为 72/72，无头验真台 16/16，Metal 验真台 43/43，角色贴图 12/12 合规。表中为本次实测的整帧时间。两组中位数通过工程门限，高分位帧仍超出切片的 14.7 ms 目标。审美验收待用户签字。

| 实测负载 | 中位数 ms | P95 ms | P99 ms | 峰值显存 MiB |
|---|---:|---:|---:|---:|
| 原基准，T2 与重斩 | 5.859 | 18.129 | 19.823 | 289.17 |
| 侧风、持续引导与跪地恢复 | 5.724 | 18.367 | 20.275 | 289.17 |

### 复现披风采样

在已完成角色导入的工程上，从仓库根运行。两个离线检查读取同一组原生骨骼矩阵。原始矩阵只写入指定的临时目录。

```sh
godot=.local/godot/Godot.app/Contents/MacOS/Godot
py=.local/char3d/venv/bin/python
blender=.local/blender/Blender.app/Contents/MacOS/Blender
trace_dir="$(mktemp -d)"
"$godot" --headless --path game --fixed-fps 240 --script res://art_lab/actor_bench/verify_garment.gd -- "$trace_dir"
"$py" tools/asset_pipeline/rig_and_bake_characters.py check-follow --work "$trace_dir"
"$blender" --background --factory-startup --python-exit-code 1 --python tools/asset_pipeline/rig_and_bake_characters.py -- check-follow-surface --work "$trace_dir"
"$godot" --path game --rendering-method forward_plus --rendering-driver metal --audio-driver Dummy --disable-vsync --max-fps 0 --resolution 1920x1080 --position 0,0 --script res://art_lab/actor_bench/verify_actor_bench.gd -- --follow
```

## 首轮握持与负重记录

同一只右手在相同腕部机位、灯光和持械待机 0.25 秒时的前后对照，可直接看清两次雕塑的差别。法师的拇指跨在食指外侧，手指收紧后仍能看见杖身从虎口伸出。骑士握紧时，四段指甲片绕过柄身，剑格与护腕之间留有间隔。正面、侧面近景另有检查补光，主机位和计时均使用共享灯架。[同机位修订对比](grip_revision_ab.jpg) · [四格握持特写](hand_grip_closeups.jpg)

## 动作与画面

| 角色 | 实机可见的变化 | 证据 |
|---|---|---|
| 法师 | 待机把杖留在右前方。行走时肩胯反旋，步幅收在袍内。施法从沉胯、垫步到送杖，第 55 帧杖尖向角色前上方。0.65 秒翻滚时沿身侧收杖再起身。长袍会遮住部分小腿，靴尖和袍边可用来读步。 | [四条动作各八帧](mage_motion_strips.jpg) |
| 石甲骑士 | 待机双脚承重，剑斜垂于右侧。重斩在 0.62 秒保持屈肘，第 54 帧提剑至右肩后上方，第 68 帧跨步送剑，第 80 帧进入制动。受创时右脚后撤承重。 | [四条动作各八帧](knight_motion_strips.jpg) |
| 共享机位 | 52.5°、FOV 30°、18 m 下的角色相对尺度、施法主光接管与重斩局部顿帧。 | [主机位 1080p](actor_bench_overview.png) · [模式对照](actor_bench_modes.jpg) |

两套 Blender Action 以肩带动上臂、屈肘和前臂旋转，再叠加腕部收放。骨盆、胸廓与支撑脚独立编排。施法保留 60 Hz 的 1 / 32 / 48 / 55 / 72 帧，重斩保留 1 / 54 / 68 / 80 / 130 帧。两位角色的动作库均可追溯到经摘要核对的 CC0 1.0 素材。[动作授权与各片段来源](../../../../game/assets/animations/LICENSES.md) · [姿态变形对照](../character_rig/character_pose_deform_check.jpg) · [角色多角度](../character_rig/character_textured_turntable.jpg)

## 原生资源验证

Godot 以 240 Hz 采样八条已导入动画，同时补采精确节拍，共 3,008 个样本。所有样本的武器握点与挂点距离为 0 mm。武器轴线与身体胶囊相交 0 次，最小净空为 14.26 mm。整件武器的凸包另行检查对地距离，翻滚时含装饰杖头的最低点为 6.10 mm。八条片段的右腕平移轨道均为 0。法袍另取 85 个时刻测试 3,401 个下半身三角面，非相邻面相交 0 对。[首轮动作逐项记录](../character_rig/motion_qa_audit.json) · [蒙皮、握口与贴图审计](../character_rig/rig_audit.json)

| 检查 | 结果 |
|---|---:|
| ActorBench，Metal / 无头 | 39/39 · 16/16 |
| courtyard_actors 无头回归（含调参台联动） | 52/52 |
| 角色资产回读，Metal / 无头 | 均为 0 错误 |
| 角色贴图 VRAM 压缩与 mipmap | 12/12，0 违规 |

Apple M6、Godot 4.5.1 Forward+ Metal、1920×1080，使用共享 AgX、体积雾、Glow、2048 阴影与 SOFT_MEDIUM。施法与重斩运行中预热 120 帧，记录 360 帧。将验真台原有 20 块铺石按相同材质合并为 3 个渲染表面，保留几何、碰撞与灯光。合并前同负载中位帧时为 10.593 ms。[首轮性能与渲染设置回读](../character_rig/actor_bench_perf.json)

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
