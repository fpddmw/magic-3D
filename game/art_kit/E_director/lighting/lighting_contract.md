# 产线 E 共享光影契约

适用 Godot 4.5.1 Forward+ 的介质台 A、建筑模块台 B、角色台 C、法术台 D 和礼拜堂切片。色彩依据 [已签字的 Gate #1 规范](../../../docs/v0.4/visual_style_spec_v0.md#七gate-1-已签字视觉圣经锁定-hex-色板与可组合翻译机制2026-12-01)。实测入口见 [LightingBench 证据](../../../docs/art_assets/evidence/lighting_bench/README.md)。

## 场景装配

- 每个渲染场景实例化一套 `StyleLightRig.tscn` 与 `StyleCameraRig.tscn`。灯架自带使用 `courtyard_style_env.tres` 的 `WorldEnvironment`。场景变体可调整灯架变换、`Moonlight` 朝向和反射探针的尺寸与位置。镜头默认透视竖直 FOV `30°`、俯角 `52.5°`、距离 `18 m`。日常调节范围为 `50–55°`、`16–20 m`，调用 `set_omen_active(true)` 可平滑抬镜至 `35°`，传入 `false` 复位。镜头架的局部原点和 `focus_offset` 决定构图中心。
- 运行时以 `measure_actor_screen_height_px(feet_world, 1.80, 1080.0)` 验证主构图的角色投影落在 `110–140 px`。该方法测量脚底到头顶的屏幕 Y 差，头部、武器和披风的轮廓则在实拍中一并核对。
- 经用户确认，常态方向阴影锁定为 `2048 / SOFT_MEDIUM`，保留 `4096 / SOFT_HIGH` 高配档。两档均使用四级级联、级联混合、`32 m` 最大影距和软 PCF，默认 `shadow_blur = 2.05`。通过 `configure_render_quality(size, quality)` 切档，低于 `2048 / SOFT_MEDIUM` 的请求会被拒绝。方向阴影、体积雾网格和 Glow 双三次上采样为进程级渲染器设置，统一交给灯架。Godot 4.5.1 的相关接口提供写入，审计记录最后由灯架实际提交的值。1080p 下体积雾为 `157×96×64`，横纵均不少于 `96`，由视口比例计算。
- AgX 曝光 `1.0`，漫反射底色使用 `#111e24–#162834` 的深青/靛蓝间接光。冷银青月光 `#c8dce8` 穿过实体开口，在真实体积雾中散射。`RoomReflectionProbe` 按房间布置，默认单次更新并使用盒投影。反射图集使用项目现有的 4 个槽位；分配每个镜头内可见的探针时计入这个上限。
- 环境和非主角几何只勾选渲染 Layer 1，位掩码 `1`。主角可见部件勾选 Layer 1 与 Layer 2，位掩码 `3`。用 `register_actor(actor)` 注册跟随目标，传入 `null` 解除。跟随光仅照 Layer 2，位掩码 `2`，无阴影，半径 `3.8 m`。这里的 Layer 是渲染层。
- 调用 `begin_takeover(world_pos, color, energy, radius, moon_dim_factor = 0.28, duration = 0.0)`，银青预设色为 `#7bd3db`。最后 40% 时长平滑淡回，`duration = 0` 时维持至 `end_takeover()`。连续触发会替换当前光位、颜色和时长，并回到首次接管前的月光强度。带入房间的火光、法术光走真实局部逐像素受光，发光核心用 HDR 自发光材质。灯架的月光保持动态直射，LightmapGI 承担烘焙间接层。

## 建模与贴图

| 项目 | 下游交付约束 |
|---|---|
| 遮光实体 | 墙、门框、房梁和破顶边板使用封闭截面并提供连续背面。按米出图，主要遮光板件厚度至少 `0.20 m`，倒角半径为 `r` 时保留大于 `2r` 的截面厚度。拼缝应合拢，开口应由真实几何决定。 |
| 倒角与尺度 | 建筑主要受光边保留 `0.06–0.10 m` 的粗倒角。转换应用实尺度，门框与台阶法线连续，边缘由实际几何捕捉斜入射月光和局部光。 |
| 烘焙与导入 | 静态建筑提供二号 UV 通道（Godot `UV2`，glTF `TEXCOORD_1`）。在 `0–1` 内为每个烘焙面留独立岛与适当的 texel 间距，禁止重叠和镜像叠放。记录 LightmapGI 烘焙密度，验证薄边和连接处的结果。除白名单 LUT 外，新贴图统一 `compress/mode=2` 且 `mipmaps/generate=true`。 |
| 逐像素 PBR | 不透明表面使用逐像素法线、粗糙度和阴影。禁止 `render_mode vertex_lighting` 及等效的 `BaseMaterial3D.SHADING_MODE_PER_VERTEX`。材质覆盖、附加 pass 与 shader include 均受审计。 |
| 反照率与发光 | 环境非发光反照率按 sRGB HSV 检查，`V ≤ 0.60`、`S ≤ 0.25`。风格图中更亮的倒角色由材质与实景受光合成。石材关闭自发光，受光后的亮点也要避开 Glow 门槛。Glow 使用线性 HDR 阈值 `1.35`、零低亮度 bloom 和双三次上采样。火芯与法术核心目标为入 Glow 的场景线性亮度 `> 1.5`，以实际渲染亮度校验有色发光体。标定球的自发光能量为 `3.0`。 |
| 可移植坐标 | 材质位置依赖 UV、对象坐标、实体变换或由调用方提供的参数。禁止写死任何场景的绝对世界坐标，禁止以 `SCREEN_UV` 在表面 shader 中制造屏幕暗角。 |

## 下游验收入口

- **A 介质**　用房间探针验收水与湿石高光，用暖火或银青临时光验收水、冰、蒸汽与邻接岩面的逐像素响应。记录材质的反照率范围、粗糙度和 HDR 自发光范围。
- **B 建筑**　复用同一机位核对门框、破顶、缝隙、粗倒角和 UV2 烘焙。用真实挡光、真实体积雾验证光束。
- **C 角色**　身体、装备和披风共同检查渲染 Layer 1 + 2 与 `110–140 px` 投影。注册主角后检查环境块面不会接收跟随光。
- **D 法术**　在活动节拍触发临时世界空间灯，按时恢复月光。分别检查发光核心的 Halo 和地面、立面的实际照明，核对角色与环境的亮度层级。

台架预热和取证时从灯架调用 `audit_render_quality(root)`，`root` 传入覆盖所有参测几何的场景根。用下列接口采集整帧间隔与渲染器峰值显存。

```gdscript
const PerfBenchmark = preload("res://art_kit/E_director/lighting/perf_benchmark.gd")

var result := await PerfBenchmark.measure(get_viewport(), light_rig, bench_root)
```

运行使用 `--rendering-method forward_plus --rendering-driver metal --disable-vsync --max-fps 0 --resolution 1920x1080`。渲染比例 `1.0`，完成 `120` 帧预热和 `360` 个连续帧间隔采样。选择可复现的高负载模式，动态灯、雾、Glow 全开。质量前置检查或复查失败时进程以失败状态退出。中庭各产线的最终审美由用户签字。

引擎接口参考 [RenderingServer](https://docs.godotengine.org/en/4.5/classes/class_renderingserver.html)、[Environment](https://docs.godotengine.org/en/4.5/classes/class_environment.html) 和 [ReflectionProbe](https://docs.godotengine.org/en/4.5/classes/class_reflectionprobe.html)。
