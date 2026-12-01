# 产线 E 光影验真台

[LightingBench.tscn](../../../../game/art_lab/lighting_bench/LightingBench.tscn) 使用中性实体开口、粗倒角门框、六枚球和 1.80 m 白模人形。独立运行场景时，按 `1` 查看月光，`2` 开启动态暖火，`3` 开启银青法术接管并保留暖火，`T` 切换 T3 抬镜。下游装配与材质验收见 [lighting_contract.md](../../../../game/art_kit/lighting/lighting_contract.md)。

## 从仓库根目录复现

```sh
.local/godot/Godot.app/Contents/MacOS/Godot --path game \
  --rendering-method forward_plus --rendering-driver metal --audio-driver Dummy \
  --disable-vsync --max-fps 0 --resolution 1920x1080 --position 0,0 \
  --script res://art_lab/lighting_bench/verify_lighting_bench.gd
```

此命令在本目录生成三张实拍和 JSON。每档使用 120 帧预热和 360 个连续的渲染结束间隔。计时期间保持实时暖火、法术接管、角色跟随光、月光、四级级联、`157×96×64` 体积雾、AgX 和 Glow。显存值为渲染器报告的采样窗口峰值。图像取自 `4096 / SOFT_HIGH` 档，镜头统一为俯角 `52.5°`、方位 `11°`、`18 m`、FOV `30°`。

```sh
.local/godot/Godot.app/Contents/MacOS/Godot --headless --path game --fixed-fps 60 \
  --script res://art_lab/lighting_bench/verify_lighting_bench.gd
.local/godot/Godot.app/Contents/MacOS/Godot --headless --path game --fixed-fps 60 \
  --script res://runtime/courtyard_actors/test_courtyard_actors.gd
```

首条无头命令执行接口及拒绝降级的断言，第二条回归角色的 39 项基线。两条均不执行渲染取证。

## Apple M6 · 1080p · Metal Forward+

| 方向阴影档 | 中位 ms | P95 ms | P99 ms | 峰值显存 MiB | 14.5 ms / 350 MiB |
|---|---:|---:|---:|---:|---|
| 4096 / SOFT_HIGH（默认） | 15.872 | 17.447 | 23.376 | 223.50 | 中位达到 16.6 ms 底线 |
| 2048 / SOFT_MEDIUM | 8.005 | 10.260 | 12.687 | 199.13 | 达标 |

- 两档的质量审计均全绿，`vertex_lighting` 违规为 0。白模的脚底至头顶投影为 `119.8 px`。
- 在月光模式逐档采样同一暗部矩形的 1,760 个像素。两档的逐通道最小及中位 RGB 均为 `(13, 27, 38)`，纯黑像素为 0。
- 取证独立于计时。真实月光散射使光束采样区的中位 RGB 从 `(1, 2, 4)` 到 `(54, 77, 93)`。暖火开启后，台阶接收区的红通道中位数从 `44` 到 `98`。法术接管后，接收块的绿、蓝通道中位数分别从 `99 / 108` 到 `151 / 161`。
- Metal 验真为 28/28，无头接口自检为 13/13，既有角色回归为 39/39，三项运行均以 0 退出。Metal 运行报告 sampler LOD bias 支持提示，角色回归报告 Jolt job pool 警告。

## 取证文件

| 文件 | 画面或数据 |
|---|---|
| [bench_overview.png](bench_overview.png) | 原生 1920×1080，月光静置下的开口、门框、白模和六种标定样本 |
| [shadow_closeup_doorway.png](shadow_closeup_doorway.png) | `(235, 95, 1145, 525)` 原像素裁切，观察门口阴影过渡与破顶散射 |
| [mode_comparison_3panel.jpg](mode_comparison_3panel.jpg) | 从左至右为月光静置、动态暖火、银青法术接管。机位相同 |
| [lighting_perf.json](lighting_perf.json) | 两档完整帧时、显存、暗部与受光采样、像素高度和质量审计 |

美术验收由用户签字。
