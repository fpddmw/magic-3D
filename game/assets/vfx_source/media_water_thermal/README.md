# B2-L3 水、热与冻结形态

两个介质的 `profile.json` 供 Batch 0 加载。`behavior.json` 的 `materials`、`particles`、`decals` 和 `audio` 提供可直接加载的资源路径。六段 WAV 为 48 kHz、16 位单声道，由事件持有者在现场选播。

## 材质与母版

本目录的 PNG 为 1024² 离线母版。`water_height16.png` 保存相交涌浪的 16 位高度，`wave_normal` 保存对应的切线空间法线。`current` 的 RG 编码流向，B 表示浪脊。`shore` 的 RGB 分别保存积水覆盖、弯月边缘和镜面碎光。`wet_albedo` 与 `wet_orm` 供湿膜贴花共用，ORM 绿通道控制粗糙度。水面材质将透射取样限制在表面后方。

`convection` 的 RG 编码热浪折射方向，B 编码上升火舌。`ember_crust` 分存可发光的裂缝、暗壳灰度与火床层次。`scorch` 保留不规则焦边，`rime` 分存霜缝、散射与晶面分区。湿膜与焦痕均提供投射到场景表面的 Decal，以及用于已有贴地网格的材质。白雾、焰芯、水沫和双圈涟漪各有独立的透明卡片。

## 装配接口

| 载体或事件 | 输入与挂法 |
| --- | --- |
| F08 水幕、火幕 | 从介质索引加载 `materials.veil`，调用 `set_medium_visual(material, speed)`。同一材质可反复更新流速，正值使水向下流、火向上升。传入 `null` 恢复当前织物外观包。 |
| F08 独立承托 | `set_support_state(support_active, load_ratio)` 驱动已有 `load_bulge` 键、世界向下垂度及受压边缘。撤去承托时可传 `false` 和上一帧负荷，读数即时归零。 |
| F08 退水 | 以本次释放已流出的份额调用 `set_pour_fraction(0..1)`。首次撤水在实际出口放置世界倾泻场景，复位或重新蓄水时传回相应份额。 |
| F01 热核 | `set_core_surface(materials.core)` 接受已加载的热核材质，沿用原来的聚凝、开裂和回收姿态。折光用的 `materials.heat_haze` 可单独挂到热区表面。 |
| F11 冰柱与桥块 | `Column` 的地面原点位于中心。已冻结柱体的顶面在本地 Y=1.8 m，面积 1.6 × 1.4 m。桥块可沿宿主轴缩放。外部调用 `set_phase_fraction(0..1)` 采样已提交冻结份额；完整冰体可以静止留场。 |
| F11 冻结幕面 | `form = "FrozenPanel"` 使用 FlatVeil 缝合后的静止轮廓。两种形态在完全冻结时均可读取 `chunk_reference()`，其中的局部变换同时作用于完整模板的网格、质心偏移和凸包。碰撞面与相变、承托、碎裂回执由世界持有者提供。 |

### 三种粒子绑定

- **主体附着** `foam_attach` 放在水幕流边，`ember_ignite` 放在已引燃宿主的燃点，两者均使用局部坐标。
- **随动发射、世界留迹** 将 `melt_drip` 加到持续存在的世界节点后调用 `bind_to(subject)`。宿主离树或调用 `release()` 后停止发射，最后一批水滴走完寿命。复用 B1 现有的尾迹绑定脚本。
- **世界事件** `water_pour_splash`、`steam_evaporate` 与 `ripple` 在持久世界节点下单次实例化。倾泻出口局部 −Z 朝出流方向；蒸汽局部 +Y 朝受热面法线；涟漪平面放在实际水面上方约 1 cm。事件尾层结束后回收。倾泻、蒸发、引燃、落滴交给各自的真实回执选播。

## 离线复验

以下命令在仓库根目录运行。校验器使用文件内声明的 Python 依赖。macOS 采用无窗口 OpenGL 编译器，安装了 `glslangValidator` 的环境优先使用该程序。`gdparse` 来自 gdtoolkit 4.5。已有依赖缓存时可直接离线复跑。

```sh
uv run --offline --no-project --python 3.12 --with gdtoolkit==4.5.0 -- uv run --offline --no-project --script tools/asset_pipeline/verify_b2_media.py
```

需要重新烘焙时运行下列脚本。

```sh
uv run --no-project --python 3.11 --with numpy==1.26.4 --with scipy==1.15.3 --with pillow==13.0.0 python -B tools/asset_pipeline/process_b2_water_thermal.py
uv run --no-project --python 3.11 --with bpy==4.5.3 --with manifold3d==3.5.5 --with scipy==1.15.3 python -B tools/asset_pipeline/build_b2_assets.py
```

校验器回读 GLB 的三角面、双 UV、形态键与块体参考系，比较完全冻结网格与共享预切块重拼的体积对称差。资源检查解析 JSON Schema、场景与材质引用、GDScript、纹理通道和音频采样，并将 Shader 函数体按顶点与片元阶段离线编译。Godot 导入、实际着色、粒子退场、角色踏面与回执联动由 WA-B2-Gate 在大殿中验证。
