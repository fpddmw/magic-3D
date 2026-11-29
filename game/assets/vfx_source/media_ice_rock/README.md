# B1-L2 冰石介质与断裂母版

[离线材质对照图](offline_material_review.jpg) 用 Blender 4.5.3 Cycles 在同一组灯光下分开展示 21 块实物网格，分别替换冰、岩两组表面和断口。图中使用材质贴图和 Blender 的光学近似。Godot 屏幕折射、运动中的霜迹、混音及 Jolt 触发阈值由 B1-Gate 在大殿中验收。

## 介质源与绑定

- 冰的 1024² 母版采用可平铺晶面、局部透镜状内裂、封入气泡与冻结层理。`ice_crystal_layers.png` 的 RGB 依次保存裂隙与滑移面、气泡与散射、晶面分区。`ice_cleavage_height.png` 为 16 位断口高度母版。运行时 `ice_optics.png` 的 RGB 依次控制粗糙度、散射与深层裂纹。断面着色器根据视角偏移埋藏层采样，透射光取自当前场景背景。
- 岩石外表沿用 H01 的 `masonry_oak_atlas.png` 左下灰花岗岩象限，保留中央原色和颗粒，校准平铺边与法线。新断面的母版 `rock_fresh_split_layers.png` 分存晶片、矿物包裹体和断面色阶。`rock_roughness.png` 的 RGB 依次为外表粗糙度、断面粗糙度、断面遮蔽。
- 每个介质的 `profile.json` 供 Batch 0 的 `MediumProfile` 加载。`behavior.json` 给出介质参考条件、硬度、候选破裂阈值、光学与热参数，并以 `materials`、`particles`、`audio` 索引资源。接触阈值以 `brittle_response.load_score` 的速度等效量表示，需由 Gate 校准。
- `frost_attach` 直接挂主体。将 `frost_trail` 实例加入持续存在的世界节点后，调用 `bind_to(subject)`。主体离树或显式调用 `release()` 后，尾迹在最后发射的位置走完粒子寿命。两种 burst 都在世界根下以接触点实例化，局部 +Y 对准断口法向；最晚结束的雾尘层负责回收整个实例。
- 六个 WAV 均为 48 kHz、16 位、单声道。生成脚本分别合成撞击起音与衰减模态、滑动时的粘滑摩擦、破裂后的错时颗粒落响。介质包将音源交给接触或断裂事件选播。

## 断裂模板

| 模板 | 静止参考 | 碎片 | 接缝 |
| --- | --- | ---: | ---: |
| F03_arc_chunks | F03 的 `wide_crescent`，保留原始双层薄面，封闭敞开的后缘 | 7 | 6 |
| F08_panel_chunks | F08 的 `FlatVeil`，两侧表面及冠缘均取自源 GLB，缝合原三幅布的内部边 | 9 | 15 |
| H01_block_chunks | 以中心为原点、边长 1 米的标准块体，沿宿主三轴尺寸缩放 | 5 | 9 |

每套目录含 `manifest.json`、同名 GLB 和每块一份 `ConvexPolygonShape3D`。坐标使用 Godot Y 向上、米制。每个网格节点位于其体积质心。`center_of_mass` 是载体局部偏移，碰撞点已相对于此质心居中。挂到原载体时对网格和碰撞施加同一质心位移；挂到位于质心的碎片刚体时使用单位局部变换。源模型的缩放应同步作用于质心偏移、网格和碰撞点。

材质槽 0 为 `exterior`，槽 1 为 `fracture`，各自对应介质 `materials` 中的同名资源。`edges` 中的 `a` 和 `b` 引用真实共面接缝两侧的碎片 ID，`area_m2` 和 `center` 给出接缝面积与载体局部中心。`mass_ratio` 按封闭显示网格的体积求得。单凸碰撞在同一切割半空间内取最多 56 个支撑顶点，为弯曲轮廓提供有限近似。

## 离线复核

在仓库根目录执行。此次使用 bpy 4.5.3、manifold3d 3.5.5、NumPy 1.26.4、SciPy 1.15.3、Pillow 13.0.0 和 jsonschema 4.26.0。

```sh
uv run --no-project --python 3.11 --with bpy==4.5.3 --with manifold3d==3.5.5 --with scipy==1.15.3 python -B tools/asset_pipeline/build_b1_chunks.py --verify-only
uv run --no-project --python 3.11 --with jsonschema==4.26.0 --with numpy==1.26.4 --with pillow==13.0.0 python -B tools/asset_pipeline/verify_b1_media.py
```

几何检查回读最终 GLB 与凸包资源，焊接材质和 UV 接缝后逐块检验边配对、连通性、正体积、质心、退化面、凸包范围与共面接缝，并比较重拼体与原载体的体积对称差。数据检查覆盖 JSON Schema、材质与粒子引用、贴图平铺边和法线长度，以及 WAV 的声道、采样率、动态范围与频谱。复烘几何时移除 `--verify-only`；纹理和声音由 `tools/asset_pipeline/process_b1_ice_rock.py` 同源生成。
