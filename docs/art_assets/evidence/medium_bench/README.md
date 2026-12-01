# MediumBench 共享介质验真记录

本次交付的自动门禁**仍有未通过项**。审美签字待用户评议。独立验真台在同一场景中并置两种水渠朝向、两座火盆、一处受热水面和三块材料试样。

| 在 Apple M6 上实测 | 结果 |
| --- | --- |
| 引擎与后端 | Godot 4.5.1-stable (official)，Forward+ / Metal，1920 × 1080，渲染比例 1.0 |
| 整帧耗时 | 中位 **14.234 ms**，P95 **15.678 ms**，中位帧率 **70.3 FPS** |
| 引擎报告的显存峰值 | 常态全景 348.41 MiB，覆盖近景和控制组 356.33 MiB |
| 采样 | 关垂直同步，无帧率封顶，预热 150 帧，取连续 420 个实际提交帧间隔 |
| 画质 | 4096 方向光阴影图，SOFT_HIGH，四分割。体积雾体素设置 64 / 64，每渠独立盒投影 ReflectionProbe，AgX、HDR Glow、两盏实时 OmniLight |
| 回归 | batch2_thermal 39/39，batch2_support 70/70 |
| 静态检查 | 遍历四个介质目录与验真台，22 份 shader/include，0 个命中 |

整帧数据取自前后两次 `frame_post_draw` 的单调时钟差。前置标定中 Metal 的 GPU 时间计数器只返回零，正式采样关闭该可选计时器。显存字段来自 Godot RenderingServer 的 VIDEO_MEM_USED。

## 实机图

- [1080p 全景](medium_bench_overview.png) 使用 52.5°、垂直 FOV 30°、距离 18 m 的透视相机。
- [两角度连续燃烧](fire_52deg_sequence.jpg) 两行实机锁定到同四个燃烧相位。底行是基底火舌对应的原始流体数据格。
- [水渠旋转对照](water_rotation_90deg.jpg) 两个水渠实例分别平移并绕 Y 轴旋转 0°、90°。细部对照只切换湿岸投影与附着湿膜。
- [冰、石、蒸汽近景](ice_rock_steam_closeup.jpg) 两种石材共用一块削面网格。蒸汽三栏分别保留双光、仅月光、仅暖光。图版对原始 Metal 截图只作裁切、缩放与排版。

## 介质与控制实验

水面沿用原共享水着色器的深度重建、Beer–Lambert 吸收和折射，材质的 next_pass 仍指向原 bank_wetness。两个实例也复用了 wet_film。底部台阶与金属刻线提供可辨认的折射参照。每个水渠有自己的反射探针。实时点光产生移动高光，UPDATE_ONCE 探针记录周围环境。两个共面水面共享一台由水面位置和法向派生的镜像相机，实际捕捉当前火盆与焰片，并按 Fresnel 权重叠入光学表面。下表为指定区域内 RGB 8 位码值的平均绝对差。对应的重复拍摄噪声、照明开关及像素占比保存在 JSON 中。

| 独立控制 | 0° 水渠 | 90° 水渠 |
| --- | ---: | ---: |
| 关闭实时火盆实物的镜面捕获 | 0.741 | 0.257 |
| 关闭折射位移 | 1.410 | 1.527 |
| 关闭水深吸收 | 11.509 | 10.601 |
| 关闭水线湿岸和湿膜 | 11.152 | 1.588 |
| 仅去掉湿膜投影 | 6.353 | 10.059 |
| 移除局部探针 | 5.960 | 7.710 |
| 去掉火光入射 | 5.964 | 6.451 |
| 去掉月光入射 | 36.537 | 24.588 |

火盆包括有起伏的炭层和裂隙、随视角与风向调整的三层局部燃烧采样、上升火星和受光烟丝，光源复用 thermal_light。六源测试测得 4 个房间级光源和 2 个近距离补光。铜导热件末端浸入水面并达到热阈值时才产生蒸汽。移动热源或把强度设为零均实际验证了停发。每个冷雾体积完全落在所属水面的局部边界内。

冰材质使用原有冰光学路径，加上分层裂隙、气泡、顶点边缘霜。厚涂板岩从两张贴图读取色面与打包法线粗糙度。原玄武岩预设和着色器继续作为对照。全景可见近水暖反光，缩小到全景大小时湿带细节较轻，特写与控制组可单独核查。

## 流体来源与循环

官方 Blender 4.5.3 LTS ARM64 安装在 `.local/blender/Blender.app`。为便于复核，保留了约 615 MiB 的原始 VDB 于 `.local/blender/combustion-cache/`。安装镜像 SHA-256 为 `73ea841053b55404bb3a71a9a22366f1f8821787fe5c899f8b55a7fff929d01b`。应用内 bpy 的七帧独立测试成功执行 `bpy.ops.fluid.bake_data()`。生产解算生成 115 帧 OpenVDB，最长轴 88 格，使用四个不同燃料通量的火烟流入源、热浮力、燃烧涡度及扰动力场。

每个 2048² 图集含 8 × 8 个 256² 帧格。直接沿视线积分 VDB 的 flame、temperature 和 density。火焰 R 是反应区光学密度，G 是按质量加权、用着火与最高模拟温度归一化的温度，B 是外焰烟气。蒸汽 B 是烟密度厚度，RG 是投影密度梯度产生的斜率。读取 24 Hz 解算的稳定燃烧区间 24–49.2。每隔 1/60 秒按两侧 VDB 的三维速度反向追踪并重建温度、火焰与密度，再投影成一格。共 64 格，尾部 16 帧与头部预卷按羽流中心对齐并平滑混合。边界 R / 密度 B 为零。火焰有 64 个独立帧格。回绕平均绝对光学差为 0.02156，周期内最大相邻差为 0.02875。

[解算参数、VDB 抽样与图集哈希](fluid_bake.json) · [性能、区域测量、回归与导入审计](medium_perf_and_audit.json)

## 门禁与复现

全 media 导入审计的原始输出如下。

```text
[scope:game/art_kit/media] total=42 vram_compressed=41 mipmaps=41 violations=1
  VIOLATION game/art_kit/media/pressure/refraction_ripples.png: compress/mode=0, mipmaps/generate=false
```

旧资源加载检查成功实例化并加载 138 项，失败 0 项。B1 离线介质校验通过。原 B2 离线资源图与离线 GLSL 子检查分别通过 33 项和 13 项。完整 `verify_b2_media.py` 仍因旧贴图母版规则拒绝新图集。它逐一遍历 thermal/textures 的 PNG，要求每张存在同名 1024 母图且成品最大为 1024，本单要求的两张流体图集为 2048。原验证器的退出状态和错误已保存在 JSON。

从仓库根目录复现。一个全新 checkout 应先让 Godot 导入项目资源。

```sh
.local/blender/Blender.app/Contents/MacOS/Blender -b -t 5 --python-exit-code 1 -P tools/asset_pipeline/bake_thermal_mantaflow.py -- --test
.local/blender/Blender.app/Contents/MacOS/Blender -b -t 5 --python-exit-code 1 -P tools/asset_pipeline/bake_thermal_mantaflow.py
python3 tools/asset_pipeline/build_stylized_media.py
.local/godot/Godot.app/Contents/MacOS/Godot --headless --path game --script res://art_lab/medium_bench/verify_medium_bench.gd -- --scan-only
.local/godot/Godot.app/Contents/MacOS/Godot --path game --rendering-driver metal --resolution 1920x1080 --disable-vsync --max-fps 0 --script res://art_lab/medium_bench/verify_medium_bench.gd -- --raw=/tmp/medium-metal
python3 tools/asset_pipeline/build_stylized_media.py --evidence /tmp/medium-metal
```

## 文件清单

下列路径相对于仓库根目录。材质设置迁移包括四个授权介质目录的旧纹理导入侧车。

<details><summary>展开交付路径</summary>

```text
docs/art_assets/evidence/medium_bench/README.md
docs/art_assets/evidence/medium_bench/fire_52deg_sequence.jpg
docs/art_assets/evidence/medium_bench/fluid_bake.json
docs/art_assets/evidence/medium_bench/ice_rock_steam_closeup.jpg
docs/art_assets/evidence/medium_bench/medium_bench_overview.png
docs/art_assets/evidence/medium_bench/medium_perf_and_audit.json
docs/art_assets/evidence/medium_bench/water_rotation_90deg.jpg
game/art_kit/media/ice/ice_optics.gdshaderinc
game/art_kit/media/ice/ice_surface.gdshader
game/art_kit/media/ice/ice_surface_stylized.tres
game/art_kit/media/ice/textures/cleavage_normal.png.import
game/art_kit/media/ice/textures/ice_body.png.import
game/art_kit/media/ice/textures/ice_body_stylized.png
game/art_kit/media/ice/textures/ice_body_stylized.png.import
game/art_kit/media/ice/textures/ice_normal.png.import
game/art_kit/media/ice/textures/ice_normal_stylized.png
game/art_kit/media/ice/textures/ice_normal_stylized.png.import
game/art_kit/media/ice/textures/ice_optics.png.import
game/art_kit/media/ice/textures/ice_optics_stylized.png
game/art_kit/media/ice/textures/ice_optics_stylized.png.import
game/art_kit/media/ice/textures/powder.png.import
game/art_kit/media/rock/rock_stone_stylized.gdshader
game/art_kit/media/rock/rock_stone_stylized.gdshader.uid
game/art_kit/media/rock/rock_stylized.tres
game/art_kit/media/rock/textures/fresh_split.png.import
game/art_kit/media/rock/textures/fresh_split_normal.png.import
game/art_kit/media/rock/textures/fresh_split_orm.png.import
game/art_kit/media/rock/textures/granite_body.png.import
game/art_kit/media/rock/textures/granite_normal.png.import
game/art_kit/media/rock/textures/powder.png.import
game/art_kit/media/rock/textures/rock_roughness.png.import
game/art_kit/media/rock/textures/slate_brush_stylized.png
game/art_kit/media/rock/textures/slate_brush_stylized.png.import
game/art_kit/media/rock/textures/slate_relief_stylized.png
game/art_kit/media/rock/textures/slate_relief_stylized.png.import
game/art_kit/media/thermal/ThermalBrazier.tscn
game/art_kit/media/thermal/brazier_coals.gdshader
game/art_kit/media/thermal/brazier_coals.gdshader.uid
game/art_kit/media/thermal/brazier_flame.gdshader
game/art_kit/media/thermal/brazier_flame.gdshader.uid
game/art_kit/media/thermal/brazier_smoke.tres
game/art_kit/media/thermal/fluid_atlas.gdshaderinc
game/art_kit/media/thermal/fluid_atlas.gdshaderinc.uid
game/art_kit/media/thermal/lookdev/basalt_relief.png.import
game/art_kit/media/thermal/lookdev/char_color.png.import
game/art_kit/media/thermal/lookdev/char_relief.png.import
game/art_kit/media/thermal/lookdev/contact_char.png.import
game/art_kit/media/thermal/lookdev/contact_embers.png.import
game/art_kit/media/thermal/lookdev/fire_4x4.png.import
game/art_kit/media/thermal/lookdev/oak_color.png.import
game/art_kit/media/thermal/lookdev/oak_relief.png.import
game/art_kit/media/thermal/lookdev/steam_4x4.png.import
game/art_kit/media/thermal/steam_particle.gdshader
game/art_kit/media/thermal/textures/brazier_fire_8x8.png
game/art_kit/media/thermal/textures/brazier_fire_8x8.png.import
game/art_kit/media/thermal/textures/convection.png.import
game/art_kit/media/thermal/textures/ember_crust.png.import
game/art_kit/media/thermal/textures/flame.png.import
game/art_kit/media/thermal/textures/rime.png.import
game/art_kit/media/thermal/textures/scorch.png.import
game/art_kit/media/thermal/textures/steam.png.import
game/art_kit/media/thermal/textures/steam_plume_8x8.png
game/art_kit/media/thermal/textures/steam_plume_8x8.png.import
game/art_kit/media/thermal/thermal_brazier.gd
game/art_kit/media/thermal/thermal_brazier.gd.uid
game/art_kit/media/thermal/thermal_light.gd
game/art_kit/media/water/textures/current.png.import
game/art_kit/media/water/textures/foam.png.import
game/art_kit/media/water/textures/ripple.png.import
game/art_kit/media/water/textures/shore.png.import
game/art_kit/media/water/textures/wave_normal.png.import
game/art_kit/media/water/textures/wet_albedo.png.import
game/art_kit/media/water/textures/wet_orm.png.import
game/art_kit/media/water/water_emitter_reflection.gd
game/art_kit/media/water/water_emitter_reflection.gd.uid
game/art_kit/media/water/water_surface.gdshader
game/art_kit/media/water/water_surface_stylized.tres
game/art_lab/medium_bench/MediumBench.tscn
game/art_lab/medium_bench/medium_bench.gd
game/art_lab/medium_bench/medium_bench.gd.uid
game/art_lab/medium_bench/verify_medium_bench.gd
game/art_lab/medium_bench/verify_medium_bench.gd.uid
tools/asset_pipeline/bake_thermal_mantaflow.py
tools/asset_pipeline/build_stylized_media.py
```

</details>
