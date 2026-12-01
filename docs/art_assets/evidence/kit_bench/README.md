# KitBench · 哥特废墟建筑模块

在 Godot 中打开 KitBench。A 键显示沿门洞布置的石台，B 键显示绕侧门转弯的平台。两种布局使用同一组米制资产、同一相机、同一灯架和一尊真实火盆。本轮复核基于已审的重雕版。[KitBench.tscn](../../../../game/art_lab/kit_bench/KitBench.tscn)

[套件目录板](kit_catalog_board.jpg) · [地面近景](kit_floor_closeup.png) · [主机位 1080p 实拍](kit_bench_overview.png) · [布局与门洞投影对照](kit_composability_ab.jpg) · [签字风格帧同机位并排](kit_style_alignment.jpg)

## 安装尺寸与拼接

| 模块 | 宽 × 深 × 高（m） | LOD0 三角面 | 独立 UV2 岛 |
|---|---:|---:|---:|
| [floor_flagstone_cluster_a](../../../../game/art_kit/architecture/meshes/floor_flagstone_cluster_a.glb) | 4.00 × 4.00 × 0.25 | 936 | 88 |
| [floor_flagstone_cluster_b](../../../../game/art_kit/architecture/meshes/floor_flagstone_cluster_b.glb) | 4.00 × 4.00 × 0.25 | 936 | 90 |
| [floor_flagstone_broken_edge](../../../../game/art_kit/architecture/meshes/floor_flagstone_broken_edge.glb) | 4.00 × 4.00 × 0.25 | 1,298 | 143 |
| [floor_step_threshold](../../../../game/art_kit/architecture/meshes/floor_step_threshold.glb) | 3.98 × 0.98 × 0.43 | 304 | 25 |
| [pillar_ruined_tall](../../../../game/art_kit/architecture/meshes/pillar_ruined_tall.glb) | 1.59 × 1.59 × 4.84 | 1,408 | 129 |
| [pillar_ruined_broken](../../../../game/art_kit/architecture/meshes/pillar_ruined_broken.glb) | 1.59 × 1.59 × 2.08 | 808 | 124 |
| [arch_doorway_ruined](../../../../game/art_kit/architecture/meshes/arch_doorway_ruined.glb) | 4.21 × 1.24 × 4.49 | 5,276 | 415 |
| [wall_masonry_intact](../../../../game/art_kit/architecture/meshes/wall_masonry_intact.glb) | 4.02 × 0.89 × 3.24 | 3,082 | 437 |
| [wall_masonry_breached](../../../../game/art_kit/architecture/meshes/wall_masonry_breached.glb) | 4.02 × 0.89 × 3.31 | 2,656 | 463 |
| [roof_breach_beam](../../../../game/art_kit/architecture/meshes/roof_breach_beam.glb) | 4.11 × 2.60 × 1.25 | 334 | 28 |
| [balustrade_rubble_kit](../../../../game/art_kit/architecture/meshes/balustrade_rubble_kit.glb) | 3.59 × 1.26 × 1.35 | 1,142 | 109 |
| [stone_plinth_altar](../../../../game/art_kit/architecture/meshes/stone_plinth_altar.glb) | 1.83 × 1.47 × 1.03 | 532 | 42 |

地面以 4 × 4 m 单元拼接。大、中、小矩形石板采用长短错缝；每块石板的 UV 对准母图上的一块原画，暗缝落到有几何深度的接缝与砂浆上。完整板面实测最大垂直偏离 **2.78 mm**，最大顶面倾角 **0.084°**。直缝两侧的顶边间距为 15.56–18.45 mm。完整地面局部砂浆顶面为 −16 mm。破边模块的一块大板局部塌落，露出下层铺垫与碎块。碰撞面统一位于 Y=0。四向边界 144 对、每边 1,001 条射线的最大接边高差为 0.00e+00 m。跨缝的 65 条物理射线全部命中，F16 书写与原生投射贴花的开关产生 204,206 个变化像素。

矮墙 GLB 内的五块碎石各有命名网格和独立落地点，可分别摆放。两种墙体在 0.51 m 承重芯的正背两面分别砌筑向外突出的石块。目录板底排展示同一掠射光下旋转 180° 的正、背面。对破口墙 5,905 条穿墙射线的回读中，正背第 95 百分位面深均为 0.441 m。门洞有连续拱背、内外拱券与拱心石，破顶板身厚 0.42 m。主要结构的 0.06–0.10 m 实体倒角与步行板的毫米级浅倒角分别建模。

## 母图、空间烘焙与着色

两套 2048² 石材图均来自已筛选的 v1 原画。加工保留石面的大笔触、崩边、矿物色差与青苔，在边缘作周期过渡，并对 sRGB 的明度、饱和度使用软压缩。Trim 第三带将母图里的柱槽和四块实际券石分别展开到左右半带，普通柱面与门券只采各自取样区。Albedo、Normal、ORM 的两对相对边逐字节一致。

每套图的 Blender 4.5.3 高模有 1,183,744 个四边面。母图浮雕结合踏面凹陷、层理、切削印与细裂。Cycles 从有边界延拓的高模向平面接收器烘焙切线法线，并用 0.18 m 半径的 AO 光线评估可见度；可见度经过轻微滤波、光密度曲线及 0.12 的间接光底值后写入 ORM.R 和 albedo.A。粗糙度按干燥面、磨亮棱和潮湿苔缝区分，写入 ORM.G 与 normal.A。两次逐像素采样，法线深度 1.05，干石／苔缝镜面系数 0.18／0.36。顶点 R、G、B 分别控制棱线磨损、湿痕与石块明度。[材质资源](../../../../game/art_kit/architecture/)

| 贴图 | 法线 σ(R) / σ(G)¹ | AO 最小–最大 | AO σ | 粗糙度均值 / σ |
|---|---:|---:|---:|---:|
| flagstone | 0.099 / 0.112 | 0.169–1.000 | 0.169 | 0.827 / 0.080 |
| trim | 0.134 / 0.152 | 0.173–1.000 | 0.203 | 0.840 / 0.094 |

¹ 法线使用 PNG 的 0–1 编码空间统计，解码为有符号切向分量后标准差为表中两倍。母图、雕刻高度场、原始 Cycles 浮点输出、发布 PNG 与 GLB 的摘要均可在审计中追溯。

所有模块自带有向、无重叠的 TEXCOORD_1。UV2 按相连的投影面打包，局部折叠处分岛，每岛在原始图表密度下留 2 texel 边距。Godot 导入时保留 UV2、顶点色与原尺寸，并生成原生距离 LOD。建筑 PNG 全部显存压缩并生成 mipmap，两个布局的 EXR 光照数组也使用显存压缩与 mipmap。

布局 A／B 分别对 33／29 个原生接收网格烘焙，生成 69／64 个探针。运行时按材质、图集切片及屋顶所在高度分组合并固定建筑，逐顶点应用烘焙器的 UV2 矩形。门洞保持独立，A／B 各绑定 10／10 个实绘网格。运行时各剔除 1,674／1,674 个完全包裹在砂浆或基座里的三角面，保留铺装外壳和破口的露出面。原 GLB、碰撞体、灯光贴图及探针仍可单独回读。两个独立的原生编辑器烘焙使用 Medium、三次反弹、最高 2048 图集和动态直射的方向光。门洞、砌墙和檐板实际参与遮光。冷月方向与能量 4.15 在烘焙和运行时一致。两次编辑器烘焙在报告完成并保存后，退出时各记录一次离树节点绝对路径诊断。随后从磁盘重新加载两个布局，验证全部接收网格、空间探针与实机光照。

两个布局各有一个局部雾体及一个 4.5 m 动态暖光。暖光使用媒体组件的无阴影设置。开放试台使用 157×96×64 体素雾、原有椭球密度和同一项真实月光散射。局部雾体按相机视轴包围椭球，收紧无贡献体素的派发范围。主机位局部雾包围盒的投影矩形覆盖率为 A 45.2% → 40.4%、B 53.0% → 46.8%。主视角采用共享透视相机 52.5° / 30° / 18 m，偏航 11°，焦点 (−0.2, 0.65, −0.35)。[Godot 4.5.1 局部雾派发实现](https://github.com/godotengine/godot/blob/4.5.1-stable/servers/rendering/renderer_rd/environment/fog.cpp#L624-L677)

对照板下排隔离门洞与本套件石板，在同一视角对照真实投影的开关，避免其他檐板的影子覆盖受检边缘。另在平整标定面上取 516 条斜向、非接触区的边缘法截线，20–80% 过渡宽度最小 9.94 px，中位 13.27 px，小于 1.25 px 的硬跳变 0 条。该数值描述本机位抽样。关闭发光网格后保留火盆实灯，在 Glow 之前读取 1920×1080、FP16 的场景颜色，最高线性亮度 0.860，达到 1.35 阈值的石材画面像素为 0。

## 五图目视复核

目录板底排可逐面对照石块在侧光下的厚度，破口顶缘的半块砖在两面都有可见侧边。地面近景中，月光扫过凿痕和完整长边，暗缝细且连续，苔色集中在缺角。主机位下火盆暖光局限于石台及邻近铺装。布局对照下排可沿门洞影缘观察同一块受光石面。同机位配对回读锁定暖光与火焰贴图相位，保留动态烟粒。A／B 静态画面每通道的平均绝对差为 0.00002／0.00040，全开为 0.06073／0.04974（8 位 sRGB）。目视差异集中在动态火焰和烟粒。

## M6 实测

| 布局与内容 | 中位 ms | P95 ms | P99 ms | 峰值 MiB | 门槛 ms | 结果 |
|---|---:|---:|---:|---:|---:|---|
| A · 建筑与 GI | 8.485 | 9.141 | 9.308 | 236.20 | 6.0 | 超出 |
| A · 建筑、雾与火盆 | 8.398 | 9.281 | 10.728 | 281.39 | 10.0 | 达到 |
| B · 建筑与 GI | 8.467 | 9.213 | 12.008 | 236.75 | 6.0 | 超出 |
| B · 建筑、雾与火盆 | 8.243 | 10.786 | 13.026 | 281.94 | 10.0 | 达到 |

截图和测时使用相同实例与几何。以仓库原版 PerfBenchmark.measure 各做 120 帧预热、360 个连续整帧间隔采样。静态档移除火盆、关闭高度雾和体积雾。全开档恢复全部增量。共享审计要求体积雾必须开启，因此静态档逐项保存原始返回值，仅将 fog_enabled 替换为“两种雾关闭且火盆已移除”的断言，仍检查真实烘焙绑定。全开档直接使用共享审计。两档均保留 2048 / SOFT_MEDIUM、四级联、32 m、AgX、Glow、房间探针和原生 1080p。实机预算仍有超出项，以上表为准。本次计时从开始到结束以约 0.5 秒间隔检查进程，期间未观察到其他 Godot 或 Blender 图形任务。早期有并发渲染的测量单独保存在性能 JSON 中。这一轮有采样窗口未获得前台焦点。受呈现节拍限制的测量仍保留在性能 JSON。

[几何、色域、门洞和实机检查](kit_audit.json) · [完整毫秒、显存和质量项](kit_perf.json)

## 复现

在仓库根目录执行。完整构建读取已签字的本地输入 `.local/arch_build/masters/flagstone_master_v1.jpg` 和 `trim_master_v1.jpg`。备用 v2 未混入发布版。构建只向产线 B 目录发布，临时数据与只读依赖副本位于 `.local/arch_build/`。编辑器只导入这个独立工程。项目使用原库相同的 3D、显示、反射和抗锯齿设置。Godot 4.5 的 LightmapGI 由原生编辑器命令烘焙。[Godot 4.5 LightmapGI](https://docs.godotengine.org/en/4.5/classes/class_lightmapgi.html)

```sh
OPENBLAS_NUM_THREADS=1 .local/char3d/venv/bin/python -B tools/asset_pipeline/build_architecture_kit.py build
OPENBLAS_NUM_THREADS=1 .local/char3d/venv/bin/python -B tools/asset_pipeline/build_architecture_kit.py verify
python3 tools/asset_pipeline/audit_slice_imports.py --scope game/art_kit/architecture
```

构建脚本也提供 `mesh`（使用 Blender 后台的 `--python`）、`textures`、`import`、`bake A`、`bake B`、`geometry-audit`、`capture`、`perf`、`boards` 与 `report`。在 macOS 桌面解锁时运行隔离测时。

```sh
python3 -B .local/arch_build/stone-review/exclusive.py perf
```

直接启动 Godot 的等效测时命令如下。

```sh
.local/godot/Godot.app/Contents/MacOS/Godot --path .local/arch_build/project \
  --rendering-method forward_plus --rendering-driver metal --disable-vsync --max-fps 0 \
  --resolution 1920x1080 --position 0,0 --audio-driver Dummy --script res://art_lab/kit_bench/verify_kit_bench.gd \
  -- perf "$PWD/.local/arch_build/captures"
```

[建模与取证入口](../../../../tools/asset_pipeline/build_architecture_kit.py) · [场景装配](../../../../game/art_lab/kit_bench/kit_bench.gd) · [Godot 验真](../../../../game/art_lab/kit_bench/verify_kit_bench.gd)
