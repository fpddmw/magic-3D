# 方案 A（暮夜交界 / 冷月残霞）开阔 3D 风格化世界场景施工计划与验收台账

> 独立场景工作单。原 `/goal` 记录只对该场景有效，不变更正式视角或[项目主线](execution_roadmap.md) · 基线提交：`411b1e7`（`feat/world-assembly-0.1`） · 视觉基准：[visual_style_spec_v0.md](../../v0.4/visual_style_spec_v0.md)

## 一、核心目标与方案 A 定调

- **空间格局**：「断崖引水台 · 沉没河谷 · 倾颓大钟塔」——支持 **360° 第三人称自由视角**漫游与环视。
  - **近景（`0–40 m`）**：悬崖边三层高差废城高台（上层礼拜堂前廊 `y=+1.6 m` → 宽石阶 → 中层引水广场与水池/拱廊 `y=0.0 m` → 悬崖挑台与挡土墙向下 `-6.5 m`），配完整地面/阶梯碰撞、4 处克制暖琥珀火盆/提灯、风化古柏与崖草、界碑碎石。
  - **中景（`45–180 m`）**：东侧悬崖斜跨山谷的 5 跨高架石桥 + 崩断端头（`viaduct_broken_end.glb`）、谷底半没于雾海中的沉没下城建筑群 A/B（带稀疏暖窗）、巨型柱状玄武岩断崖与岩岬托举四围。
  - **远景（`180–650 m+`）**：核心地标「倾颓大教堂与残破尖塔」（`collapsed_cathedral_spire.glb`，塔周盘旋雨燕群）、360° 双层环形远山剪影（在 `-Z/+X` 河谷主方向留缺口让地平残霞透出）、`y=-36 m` 谷底流动云海，以及基于完整 `EYEDIR` 球面角的 **360° 无拉伸厚涂暮夜天穹（`sky_open_world.gdshader`）**。
- **方案 A 色彩与分层准则**：
  - 暗部维持深靛青/冷灰蓝（`#091219`–`#1c2422`），严禁死黑；
  - 主光为冷银蓝月光（仅在近景 `45 m` 内投射清晰阴影）；
  - 地平线缺口仅保留克制的暗金/琥珀余晖与极轻暖背光；
  - 贴图严格复用既有 VRAM 压缩石材图（0 新增未压缩贴图）；静态大世界 M6 1080p 目标帧时 `≤ 6.0 ms`（严禁超过 `14.7 ms`，显存峰值 `< 600 MiB`）。

---

## 二、新增资产与场景交付清单

### A. 近景 3D 模型（`game/art_kit/architecture/overlook/near/`，脚本 `tools/asset_pipeline/build_overlook_near.py`）
| 资产名 | 尺寸 / 结构规格 | 阶段 | 面数 / 状态 |
|---|---|---|---|
| `terrace_steps.glb` | 宽 `6.0 m` × 深 `4.2 m` × 抬升 `1.6 m`，8 级风化石阶与端墩 | B1 | `4,048 tris` · 已导入 PASS |
| `cliff_retaining_wall.glb` | 宽 `6.0 m` × 深 `2.4 m` × 高 `6.5 m` 悬崖挡土石壁与扶壁脚 | B1 | `4,196 tris` · 已导入 PASS |
| `cliff_overhang_slab.glb` | 宽 `4.5 m` × 深 `4.5 m` 悬崖挑台石板与双道托梁 | B1 | `2,688 tris` · 已导入 PASS |
| `overhead_aqueduct_arch.glb` | 跨 `8.0 m` × 高 `7.2 m` 残破哥特高架水渠跨段（B3 补严柱芯防漏缝） | B1/B3 | `7,672 tris` · PASS |
| `gargoyle_spout.glb` | 长 `1.8 m` 风格化石雕出水渠嘴/兽首槽（B3 收严颈部与锻铁箍） | B1/B3 | `1,060 tris` · PASS |
| `tall_brazier.glb` | 高 `2.6 m` 柱式铸铁火盆（`EMBER` 炭堆 + `FIRE` 火舌芯） | B1 | `2,136 tris` · PASS |
| `waymarker_stele.glb` | 高 `2.4 m` 倾斜风化废城界碑与嵌铜浮雕 | B1 | `944 tris` · PASS |
| `rubble_cluster.glb` | `~3.2 m × 2.8 m` 粗倒角坍塌方石与断柱堆 | B1 | `940 tris` · PASS |
| `gnarled_cypress.glb` | 高 `~6.5 m` 迎风扭曲雕塑感枯柏（B3 重做密叠冠层） | B1/B3 | `2,924 tris` · PASS |
| `cliff_tuft.glb` | `~1.2 m` 风格化崖边枯草灌木块簇 | B1 | `1,348 tris` · 已导入 PASS |

### B. 中 / 远景 3D 模型（`game/art_kit/architecture/overlook/{mid,far}/`，脚本 `tools/asset_pipeline/build_overlook_mid_far.py`）
| 资产名 | 层级 | 尺寸 / 结构规格 | 阶段 | 面数 / 状态 |
|---|---|---|---|---|
| `viaduct_broken_end.glb` | 中景 | 与 `viaduct.glb` 同尺度衔接之半崩塌断桥端头 | B1 | `3,292 tris` · 已导入 PASS |
| `sunken_ward_a.glb` | 中景 | `~26 m × 18 m` 沉没下城尖顶群 + 飞扶壁 + 暖窗 | B1 | `2,228 tris` · 已导入 PASS |
| `sunken_ward_b.glb` | 中景 | `~24 m × 22 m` 沉没小钟楼 + 拱廊 + 暖窗 | B1 | `2,468 tris` · 已导入 PASS |
| `basalt_cliff_wall.glb` | 中景 | `~36 m × 16 m × 34 m` 柱状玄武岩巨崖壁（B3 宽化台阶消尖刺） | B1/B3 | `2,188 tris` · PASS |
| `canyon_buttress.glb` | 中景 | `~24 m × 24 m × 28 m` 斜伸山谷厚重岩岬 | B1 | `1,568 tris` · 已导入 PASS |
| `collapsed_cathedral_spire.glb` | 远景 | `~48 m × 36 m × 76 m` 倾颓大教堂与残破尖塔主地标 | B1 | `9,164 tris` · 已导入 PASS |
| `horizon_mountain_ring.glb` | 远景 | `R=340/470 m` 360° 双层远山剪影环（主视线带缺口） | B1 | `5,440 tris` · 已导入 PASS |
| `valley_cloud_sea.glb` | 远景 | `R≈420 m` 起伏谷底云海单面网格 | B1 | `2,256 tris` · 已导入 PASS |

### C. 着色器、材质与可自由漫游 3D 场景
- 着色器与材质（`game/art_kit/architecture/overlook/shaders/`）：`sky_open_world.gdshader`、`distance_layered.gdshader`、`foliage_wind.gdshader`、`cloud_sea.gdshader`，以及 `overlook_near.tres`、`overlook_mid.tres`、`overlook_far.tres`、`foliage_wind.tres`、`cloud_sea.tres`、`overlook_clay.tres`。
- 场景与控制器（`game/art_lab/overlook_world/`）：`third_person_free_cam.gd`、`overlook_world.gd`、`OverlookWorld.tscn`。

---

## 三、分批执行进度与独立工程审阅台账

- [x] **Batch 0**：持久化施工计划、定义 `blender_modeler` / `godot_scene_builder` / `engineering_reviewer` 子代理。
- [x] **Batch 1**：并发建模 18 件近/中/远 `.glb` + 独立工程审阅 B1（面数、拓扑、Godot 导入）。
- [x] **Batch 2**：并发编写 360° 方案 A 着色器 + 装配 `OverlookWorld.tscn` 与第三人称自由视角 + 独立工程审阅 B2。
- [x] **Batch 3**：Metal Forward+ 1080p 真机抓帧（先白模后成图，5 视角完整审视）+ 三轮肉眼精修 + 实测帧时与显存 + 独立审阅 B3 **PASS**。
- [x] **Batch 4**：输出精简 JPG 证据图板（`docs/art_assets/evidence/overlook_world/`）、更新 `game/README.md`、全仓门禁终审 B4 与显式 Git 提交推送。

### 独立工程审阅记录
- **审阅 B1（资产建模与导入）**：**PASS**（`Reviewer-B1` 核验 18/18 `.glb` 存在且非空，面数近景 `940–7,656` / 中景 `1,568–3,292` / 远景 `2,256–9,164` tris，全部含 `POSITION/NORMAL/TEXCOORD_0/COLOR_0`，无 NaN/零法线；Godot 4.5.1 headless 导入 0 警告 0 报错；`audit_slice_imports.py` `66/66` 合规 `violations=0`；无现存资产被覆盖）
- **审阅 B2（场景装配与着色器）**：**PASS**（`Reviewer-B2` 核验 4 个着色器均为真 360° 球面无接缝投影与 Metal 合规 `smoothstep`；0 新增贴图；`MidVista/FarVista/CloudSea` `SHADOW_VIOLATIONS=0`；`C` 键白模缓存/还原 `146/146` 网格零错配；`BasinGuide` + 弹簧臂防穿墙与台阶/断桥对齐全过；`BROKEN_RES_COUNT=0`（948 条引用））
- **审阅 B3（Metal 实机白模/成图与性能）**：**PASS**（首轮指出 2 项视觉阻塞 defect 后经 Pass 3 返修全部关闭并复审通过：水渠柱漏缝封严、石柱方块移除、石兽箍缝修复、`TwilightRim` 与火盆收敛使冷靛青影层恢复、中景高架桥雾层融合、水池显出冷月反光；Apple M6 1920×1080 Metal Forward+ 全 6 视角 `0` 错误，壁钟 `p50 = 7.92–8.00 ms`、`p95 = 9.18–9.35 ms`、`max = 9.28–9.49 ms`、CPU `p95 = 0.09–0.14 ms`、VRAM 峰值 `310.5 MiB`、`draws = 16–179`）
- **审阅 B4（全仓门禁与仓库卫生）**：**PASS**（`Reviewer-B4` 核验 `audit_slice_imports.py` `66/66 violations=0`、`validate_atomic_blueprint_v2.py` 7/7 `*_OK`、`test_magic_v03.py` `16/16 OK`、`magic_dsl_v0_5` `41/41 OK`、`OverlookWorld.tscn` headless `0` 警告报错、`BROKEN_RES_COUNT=0`（968 条引用）、常驻测试脚本 `0`、`/tmp/` 干净、0 新增 `.mp4`、`aim_transfer` 三文件原样未动）

### 四、证据图板（无视频，仅轻量化 JPG）
- [clay_vs_lit.jpg](../evidence/overlook_world/clay_vs_lit.jpg)（`197.7 KB`）：同机位 `PURE_CLAY` 白模 vs 方案 A 主视野并排对照
- [vista_360_board.jpg](../evidence/overlook_world/vista_360_board.jpg)（`367.9 KB`）：主视野 / 上廊俯瞰 / 悬崖深谷 / 180° 反向视角 2×2 四宫格
- [detail_and_layers.jpg](../evidence/overlook_world/detail_and_layers.jpg)（`215.3 KB`）：第三人称自由视角 vs 近景水池/火盆/石作特写并排
