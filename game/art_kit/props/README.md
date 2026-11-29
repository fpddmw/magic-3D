# 大殿石作装配

坐标采用 Godot Y 向上，单位为米。每套资产的 `.tscn` 包含可见模型与独立的 `MasonryBody` 静态碰撞体。已有刚体、可动承托或世界记录的场景可直接挂同名 `.glb`，沿用宿主碰撞。定位节点在 GLB 内，与同名石作根节点共用局部坐标系。

| 资产 | 尺寸与接口 |
| --- | --- |
| `cistern` 蓄水石槽 | 沿 Z 长 4.16，槽底 `Bed` 高 0.155，`Waterline` 高 0.56，压顶高 0.70。碰撞分成底板与四壁。 |
| `cistern_wall` 槽边石壁 | 每段长 1.24，沿局部 −Z 延伸。`WallIn` 和 `WallOut` 用于连续拼装。 |
| `plinth` 雕纹柱基 | 基脚 2.10 × 2.10，`Foot` 为地坪原点，`Seat` 高 0.795。殿内柱列复用同一份网格。 |
| `j09_bridge_panel` 石桥扇段 | 内外半径约 4.0 / 6.4，每段转角 22.5°。承面高 0.435，四个凸碰撞形沿弧排布。 |
| `j09_bridge_pier` 桥墩 | `Foot` 对齐地面，`Bearing` 支座高 1.55。桥面底部的同名接口落在这一点。 |

延长桥面时，将后一段 `DeckIn` 的位置和朝向对齐前一段的 `DeckOut`。两端接口的 −Z 都指向桥面的前进方向。每段可独立装配到一个承托节点。

石材共用 2048 × 2048 的实拍色图、OpenGL 法线与 AO／粗糙度／金属度贴图。UV0 按 2.7 米图幅平铺，UV1 单独展开。顶点灰度记录 22 厘米范围内相邻石块和雕槽的遮蔽。摄影为 Dario Barresi，处理为 Rico Cilliers，授权为 CC0。[Poly Haven · Rock Face 03](https://polyhaven.com/a/rock_face_03)

Godot 4.5.1 的 Metal Forward+ 验图上排为中殿与道具，下排在同一镜位以光滑球面观察反射探针的开关效果。[实机对照图](preview/hall_reflections.jpg)

运行构建脚本时加 `--verify-only` 可检查已导出的 GLB。[Blender 4.5 构建脚本](../../../tools/asset_pipeline/build_ld_props.py)
