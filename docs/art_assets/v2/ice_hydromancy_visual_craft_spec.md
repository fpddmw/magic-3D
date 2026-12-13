# 水 · 冰 · 霜 · 雪与 $\text{H}_2\text{O}$ 全物态相变工程规范（`v2.7 · Stage R1 单消费者收敛、固相着色大一统与宿主表面解绑规范`）

> **上游权威**：[atomic_presentation_blueprint.md](atomic_presentation_blueprint.md) · [gs1_gs4_modulation_and_spectacle_contract.md](gs1_gs4_modulation_and_spectacle_contract.md) · [visual_style_spec_v0.md](../../v0.4/visual_style_spec_v0.md) · [registry_v2.csv](registry_v2.csv) · [lexicon_v1.json](../../../game/data/magic_v0_5/language/lexicon_v1.json)  
> **方法论与文档约束**：严格遵循 [AGENTS.md](../../../AGENTS.md) 与 [v2 总入口](README.md) 确立的 **「宏观因果状态映射（禁实时 PDE / 禁穷举特判）· 语义 AI 隔离 · 四必须三严禁 · 单批单焦点双审闭环」**。本文档**只定义模块路径、贴图/顶点通道、`WorldLaw → SpellReadoutBus → Presentation` 单向数据流、反事实边界与实机验收红线**；所有材质/粒子旋钮的具体取值一律在礼拜堂中庭实机看图调优后定版，绝不纸面瞎编死参数，亦绝不在表现层另起炉灶私造脱离账本的假物理状态与假秒表动画。

---

## 现行技术入口 · 2026-12-12

物质演化和美术工艺继续沿用下文的约束。A–E 归位后，旧目录、整包控制器、测试脚本和派工记录只用于追溯。遇到旧路径时从下表进入。当前任务见[水冰研究稿](side_view_water_ice_study.md)。

| 世界发生的事 | 现在从何处核对 |
|---|---|
| 水离开原有水体，沿途结壳 | [输运与结算](../../../game/world_law/capabilities/advected_gather_stream.gd) → [读数处理](../../../game/art_kit/stage/spell_readout_presenter.gd) → [载体池](../../../game/art_kit/A_carriers/form_carrier_pool.gd) → [体积水流](../../../game/art_kit/A_carriers/water_volumetric_stream_v2.gd) |
| 水渠与地面改变 | [水渠原子](../../../game/art_kit/A_carriers/ice/canal_phase_field_atom.gd) 与 [地表原子](../../../game/art_kit/A_carriers/ice/terrain_phase_overlay_atom.gd) 分开消费。旧场地总控已撤下 |
| 水体凝成实体，随后融蚀与断裂 | [母件库](../../../game/art_kit/C_dynamics/ice_kit_mesh_library_v2.gd)、[固体着色器](../../../game/art_kit/B_media/ice/ice_stylized_solid_v2.gdshader) 与 [断裂呈现](../../../game/art_kit/C_dynamics/medium_fracture_presenter.gd) |
| 溅射、薄雾、碎屑和残缘 | [事件池](../../../game/art_kit/D_events/lifecycle_effect_pool.gd) 分发 D02、D03、D06、D08，单独审查，不要求恢复 `IceSpectacleFxV2` 或 `IceWorldPresentationBridgeV2` |

**现行验收**　[工坊](../../../game/README.md) 单件先审白模。世界接入后再核对同一事件只有一个消费者、运行期资源预热、源断开、退场和回执守恒。第五章关于旧节点精确个数和旧脚本名的断言已退役，保留其防止重复出图的目的。

## 第一章 · 历史资产盘点、Batch 2B 首轮退回病根淘汰清单与业界成熟管线参照

### 1.1 盘点结论：保留复用 vs 明确淘汰（Batch 2B 首轮退回病根）
| 类别 | 工程路径 / 模块 | 处置决定 | 依据与设计界定 |
| :--- | :--- | :--- | :--- |
| **保留复用（Batch 1）** | `tools/asset_pipeline/ice_v2/build_ice_kit_v2_3.py`<br>`game/art_kit/A_carriers/ice/kit/{kit_spire_primary,kit_buttress_chunk,kit_crest_blade,kit_arc_segment,kit_bolus_core}.glb`<br>`game/art_kit/B_media/ice/textures/{kit_ice_normal_v2_3,kit_ice_masks_v2_3,ice_interior_cracks_v2_3}.png` | **保留复用** | 离线 Blender 高模雕刻与 Cycles 烘焙母件库，以及无头边车缓存 `kit_melt_deltas_v2_3.json`；`ice_interior_cracks_v2_3.png` 仅用于真正受力或封闭胀裂后的内部/表面裂纹，禁止挪作他用 |
| **保留并扩展（Batch 1–2）** | `game/art_kit/B_media/ice/ice_stylized_solid_v2.gdshader`<br>`game/art_kit/atoms_v2/ice/ice_natural_cleaver_v2.gd`<br>`game/art_kit/atoms_v2/ice/ice_kit_mesh_library_v2.gd`<br>`game/art_kit/atoms_v2/ice/shaders/ice_canal_field_v2.gdshader` | **按定律 2–4 升级** | 移除无视光照的死白 `ALBEDO` 粗框描边，接入迎风三维霜壳层外胀、`porosity_air` 高孔隙焊接钝化及应力比 `load_stress_ratio` 唯一开裂门控 |
| **明确淘汰 ①（浓雾爆弹与假旋风）** | `thermal_operations.gd` / `ice_world_presentation_bridge_v2.gd` 固定低透射雾区覆盖、`capture_batch2b_multiphase_triggers.gd` 用 `update_vapor_cloud` 冒充旋风 | **彻底废除** | 禁止只要 `evaporated_mg > 0` 就写死固定高遮蔽雾球；禁止拿白蒸汽团充当空气旋风（旋风严格走 `B06 + E13` 非发光折光流丝与卷尘/雪沫） |
| **明确淘汰 ②（`unshaded` 死白雾与双叠发射器）** | `ice_spectacle_mist_v2.gdshader` 气雾分支的 `render_mode unshaded` 纯白叠片、`ice_courtyard_phase_field_v2.gd` 独立叠放地面蒸汽发射器 | **彻底废除** | 气雾必须接入场景主月光前向米氏散射与环境天光阴影（保留活跃气雾时关灯黑场检查必须 `0.000`），且单源避免双发射器重复叠糊 |
| **明确淘汰 ③（万物套裂纹贴图做贴纸）** | `ice_terrain_phase_v2.gdshader` 无承载滑冰皮画裂纹、雪面借裂纹图算假法线、无高程遮蔽平涂死白雪块、`ice_stylized_solid_v2.gdshader` 借裂纹贴图混白斑充当雾凇 | **彻底废除** | 新增专用微晶/雪坡图集 `ice_snow_rime_grain_v2_5.png`；地表积雪/干霜/湿雪泥统一按石砖真实高程场做物理填缝掩埋 + Contact AO；雾凇做迎风三维壳层顶点外胀 + 霜针法线破边 |
| **明确淘汰 ④（离散格剃雪与 1 帧 `hit→delete` 雪饼）** | `snow_field.gd` `melt()` 线性行序剃格、`ice_courtyard_phase_field_v2.gd` `maxf` 饱和平顶、`rigid_proxy.gd` `_settle_snow` 触地第 1 帧全量转出并 `hide() + queue_free()` | **彻底废除** | `SnowField.melt()` 改为按热心径向权重比例连续扣减；`RigidProxy` 高孔隙触地改走多物理步连续屈服压溃沉降（`_snow_yielding`），严禁 1 帧删球瞬移，严禁在表现层偷加固定秒表假动画 |
| **明确淘汰 ⑤（`batch2_03` 假水流冻结，Batch 2C 正本清源）** | `capture_batch2_freeze_and_melt.gd` 扁平 `WaterRibbonCarrier` 叠大号 `kit_arc_segment` | **彻底废除** | Batch 2B 已过审并由用户签字放行；Batch 2C 按第四章以真三维 RMF 体积管流 + 等截面分段刚体 + 局部热熔断完整重构 |

### 1.2 成熟业界实时图形管线参照
1. **气雾与热汽散射**：单一 **Beer-Lambert 质量浓度连续消光** $T = \exp(-\kappa \rho_v L)$ + **方向光 Henyey-Greenstein 前向米氏散射（亮顶暗腹、非自发光体积感）**。
2. **地表与宿主覆层**：**宿主真实高程场掩埋方程（Height-Field Burial $H = h_{\text{host}} + h_{\text{eff}}$）** + 厚度梯度 **Contact AO** + 空气-冰与水-冰折射率切换光学（解释湿雪泥塌暗与露石脊）。
3. **多孔雪团物理屈服**：**`WorldLaw` 多步非弹性压溃行程守恒移交** + **`A08 + B01` 焊接顶点高孔隙圆化钝化**（严格遵守 `L2` 存在论分型：`A08 + B01` 承接固态/多孔雪核，`A09` 严格留给 `FlowState` 连续流体）。

---

## 第二章 · 四条物理与表现单源同构的连续映射律（`WorldLaw → SpellReadoutBus → Presentation`）

### 2.1 $\text{H}_2\text{O}$ 三相因果矩阵（零词库硬编码、零语义 AI 表现参数、零剧本特判）
核对 [lexicon_v1.json](../../../game/data/magic_v0_5/language/lexicon_v1.json)：52 词水系词元仅为 `water / ice / mist / frost / vapor`。世界一切水、冰、霜、雾凇、降雪、冰浆、湿雪泥与蒸汽状态，一律由换热瞬间的 **前驱物相态与存量 × 现场气动分散度 × 换热方向与速率 × 局部应力比** 自动决定：
1. **干表面微量空气水汽 + 降温** → **干表面微霜**（顺石砖凹缝与棱槽爬霜；受热直接**升华清零**，严禁产出液水）；
2. **气雾场（`vapor / mist`）+ 降温** → 等毫克扣减气雾水汽（$T$ 按 Beer-Lambert 连续回升至 `1.0`），空中结晶作**雪片降落铺入 `SnowField`**，雾内冷物体迎风面按沉积份额向外鼓出**三维哑光雾凇壳**；
3. **气动雾化飞沫水体（风切/旋涡高分散度）+ 降温** → **高孔隙多孔雪团/风雪流**（`porosity_air >= YIELD_POROSITY`），触地走多步连续压溃铺入 `SnowField`；
4. **表面薄液膜 + 降温** → **镜面平坦滑冰皮**（受液膜毫克封顶，无应力时**零碎裂纹**）；
5. **静水池 / 运动流股 + 降温** → 锁波成冰盖或流态竞争凝固（Batch 2C 细化真三维管状流股）；
6. **多孔积雪 / 雾凇 / 致密冰 + 升温** → 径向连续融蚀（高凸石脊自湿雪泥中重新浮露、致密冰焊接圆化矮塌、烤穿截面断落），融水归入地面/水渠；
7. **液态水 / 湿膜 + 高温炙烤** → 跨越汽化潜热生成守恒 `vapor` 水汽，按**实时空间质量浓度**驱动从“袅袅半透薄热汽丝”到“受光浓雾阵”的连续变化，放凉后凝露回润地表。

---

### 2.2 四条单源同构连续律的工程落地方案

#### 定律 1 · 气雾单一 Beer-Lambert 连续消光与受光散射律（`D09 / A12+B09` vs `B06+E13`）
1. **`WorldLaw` 权威计算（[thermal_operations.gd](../../../game/world_law/runner_ops/thermal_operations.gd)、[hall_world.gd](../../../game/world_law/hall_world.gd)）**：
   - `hall_world.gd` 内所有 `optical` 气雾层不再由调用方写死任意起始 `transmission` 常数；透射率严格由当前层内关联 `vapor_world_ids` 的实时存活水汽总毫克数 $m_{\text{vapor}}$ 与空间扩散包络半径 $R$（等价光程 $L$ 与体积 $V$）按同一连续指数公式计算并实时更新：
     $$T = \exp\!\left(-\kappa_{\text{vapor}} \cdot \frac{m_{\text{vapor}}}{V} \cdot L\right)$$
   - **边界不变量**：$m_{\text{vapor}} = 0 \implies T \equiv 1.0$；薄湿膜微蒸发时 $m_{\text{vapor}}$ 极微、$\rho_v$ 极低，$T$ 紧贴 `1.0`（绝不建立重度遮蔽）；持续沸腾积累大量水汽时，$T$ 随 $m_{\text{vapor}}$ 连续下滑并激活视线遮蔽；降温凝华降雪或自然凝露消耗 $m_{\text{vapor}}$ 时，$T$ 沿同一公式平滑回升至 `1.0`；
   - `thermal_operations.gd` 与 `hall_world.gd` 在 `surface_deposit (medium="steam")` 及 `perceptual_channel (channel="steam_sight")` 中如实发布该 `transmission`、`vapor_mass_mg` 与 `radius_m`；`IceWorldPresentationBridgeV2` 严禁覆盖硬编码低透射率。
2. **受光体积雾着色与隔离（[ice_spectacle_mist_v2.gdshader](../../../game/art_kit/D_events/D03_lit_vapor_mist/ice_spectacle_mist_v2.gdshader)、`ice_spectacle_fx_v2.gd`（历史）、`ice_courtyard_phase_field_v2.gd`（历史））**：
   - **删除 `IceCourtyardPhaseFieldV2` 独立叠加的地面白色蒸汽粒发射器**，消除双层过曝白片叠糊；
   - **废除 `ice_spectacle_mist_v2.gdshader` 气雾分支的 `unshaded` 自发光白雾**：拆除 `unshaded` 开关（改由场景真实光照驱动 `DIFFUSE_LIGHT` / 光照采样或仅保留 `fx_mode == 1` 短瞬折射闪烁与受控逻辑，且气雾分支在 `light()` 阶段严格接入主光源方向、前向 Henyey-Greenstein 米氏散射与环境天光阴影），实现**迎月光顶缘柔亮、背光腹底与贴地暗石面沉入冷青灰阴影**的厚涂立体云团；暴露旋钮：`mie_forward_g`、`lit_scatter_tint`、`shadow_ambient_tint`、`extinction_gain`、`density_knee_bias`；
   - `IceSpectacleFxV2` 按实时 $(1 - T)$ 单调映射颗粒透明度、体积浓度与消散，使得低浓度微量热蒸发只升起**贴面袅袅稀疏、不挡石砖的受光薄汽丝**；
   - **硬门禁**：在保留 `spectacle_fx.visible == true` 且场景存在活跃气雾的条件下关灯检查，`BATCH2B_LIGHTS_OFF_MAX_LUMA` 必须严格为 `0.000`；
   - **干空气旋风严格走 `atom.B06 + E13`**：在 `IceSpectacleFxV2` 中预热纯折射流丝风环（屏幕 UV 切向扰动 + 零自发光风丝，搭配少量近地卷尘/雪屑，无白水汽球）用于表现旋风场。

#### 定律 2 · 统一固相层高程掩埋与孔隙液水光学律（`atom.B01` 单一正交状态空间）
1. **新建专用离线微晶与风积颗粒贴图管线**：
   - 脚本：`tools/asset_pipeline/ice_v2/build_ice_snow_rime_textures_v2_5.py` → 产出 `game/art_kit/B_media/ice/textures/ice_snow_rime_grain_v2_5.png`（必须写入 `.import` 并通过 `enforce_ice_v2_imports.py` 与 `audit_slice_imports.py` 强制 VRAM 压缩 + Mipmap）；
   - 通道分配：`R` = 非周期柔和风积雪坡低频起伏高度，`G/B` = 簇状霜针与细晶颗粒切线微法线（用于三维雾凇破边与雪面微观受光颗感），`A` = 团聚孔隙高低遮罩。**严禁再借 `ice_interior_cracks_v2_3.png` 充当雾凇白斑、薄冰裂痕或雪法线**。
2. **地表高程掩埋、局部干霜与径向融蚀（[phase_change.gd](../../../game/world_law/capabilities/phase_change.gd)、[snow_field.gd](../../../game/world_law/capabilities/snow_field.gd)、`ice_courtyard_phase_field_v2.gd`（历史）、[ice_terrain_phase_v2.gdshader](../../../game/art_kit/B_media/ice/ice_terrain_phase_v2.gdshader)）**：
   - **`WorldLaw` 空间局部干霜追踪（`phase_change.gd`）**：表面干霜由单一全局标量升级为轻量空间子区覆盖表（`dry_frost_zones`），无论降温与加热以何种路径扫过长片干石，每个受热区都能精确发出对应空间域的 `sublimation` 回执，保证热扫后全区干霜 `100%` 归零且留下 `0 mg` 液水；
   - **`SnowField.melt()` 径向连续融蚀（`snow_field.gd`）**：废除按 `cells` 数组行序从头剃到尾导致半融切出直边悬崖的做法；改为计算热源范围内各活跃单元距热心 `center` 的权重，按归一化比例同步削减各格质量（余数逐毫克保真分配），保证全过程中雪堆外缘收缩、高度柔和沉降，**零直线阶梯切割**；
   - **平滑核积分上传（`ice_courtyard_phase_field_v2.gd`）**：`sync_snow_deposit` 改用连续径向核加权混合积累高度与孔隙含水度，彻底消除离散 `maxf` 方格纹与固定饱和阈值导致的平顶雪饼；
   - **高程掩埋 Shader（`ice_terrain_phase_v2.gdshader`）**：
     - 由 `flagstone_normal.png`（`tool.a`）与 `flagstone_albedo.png`（`paint.a`）恢复真实青石砖凹凸高程 $h_{\text{stone}}(\mathbf{x})$；
     - 同一高程掩埋比较 $H_{\text{eff}} - h_{\text{stone}}$ 统一管住四态：① 干微霜仅在低洼砖缝率先析出；② 薄雪率先填平低洼砂浆沟缝（高凸砖面自然裸露）；③ 厚雪没过砖面后按低频滤波后的砖面枕状起伏 + `ice_snow_rime_grain_v2_5.png` 柔和坡面法线抬升（带厚度梯度 Contact AO 与主月光坡面冷亮/冷蓝灰明暗立体感）；④ 受热融化成湿雪泥时，$h_{\text{eff}}$ 随坍塌降低且孔隙液水 $w_{\text{liq}}$ 升高、孔隙散射衰减，**高凸石砖脊按同一高程方程自然重新透出湿雪泥**，同时渗出融水顺低洼砖缝向外浸润。
3. **立体冰与迎风三维雾凇体积（[ice_stylized_solid_v2.gdshader](../../../game/art_kit/B_media/ice/ice_stylized_solid_v2.gdshader)、`ice_world_presentation_bridge_v2.gd`（历史））**：
   - **去除死白 `ALBEDO` 油漆描框线**：收束并替换为由烘焙窄倒角法线 `kit_normal_tex` 与主方向光/薄刃透射驱动的受光锋棱高光，恢复体积感；
   - **真三维迎风雾凇壳层（基于 `B01` 统一固相参数，删除表面裂纹白斑）**：根据雾内固体/冰柱从 `WorldLaw` 接收到的雾凇沉积面密度（等价有效层厚与孔隙率）及迎风向角因子：
     - 在 `vertex()` 中对迎风面与凸棱区域沿法向推开三维微壳层，并用 `ice_snow_rime_grain_v2_5.png` 簇状霜针起伏打破原本光滑笔直的轮廓剪影；
     - 在 `fragment()` 中同步随局部高孔隙度切入粗哑霜针法线与漫反射散射，同时仅在覆凇厚区渐进压低透明折射与镜面 `CLEARCOAT`，让**迎风侧鼓出毛糙哑光霜壳、背风侧保持清透深海青光滑裸冰**，彻底消灭“蓝色柱子上贴白色裂纹贴纸”感。

#### 定律 3 · 应力比 $s = \sigma_{\text{stress}} / \sigma_{\text{yield}}$ 唯一驱动开裂律（`C20` vs `C24+D11` vs `C10+D08`）
- **`ice_terrain_phase_v2.gdshader`（`C20` 地表滑冰皮）**：**彻底移除自由水洼结冰表面的所有碎裂线**（删除采样 `cracks_tex` 画 `fine_crack / dendrite` 白线的分支，仅在 `stress_ratio > threshold` 时才浮现）；自由结冰滑冰皮靠**填平石坑后的平坦镜面反射高光、底层暗石冷青折射偏移与冰缘晶畴光泽**传达冻结态；
- **`ice_stylized_solid_v2.gdshader`（完好立体冰 `C20/C01` vs 受载 `C24+D11`）**：大幅收束未受载态（`load_stress_ratio == 0`）下的高反差锐白内裂贴图线，完好致密冰以深邃体透射 + 内景晶面折光为主，**仅随 `load_stress_ratio` 进入临界区时连续点亮高反差应力白裂纹（`D11`）**，超限断裂时再由 `C10 + D08` 切开 `Surface 1` 真 3D 阶梯断面。

#### 定律 4 · 多孔团块多步物理屈服压溃律（`WorldLaw` 逐帧权威 × `atom.A08 + B01 + C08` 严守 `L2` 分型）
1. **严格守住 `L2` 载体分型与高孔隙形态钝化**：
   - 空中固态玄冰核与高孔隙暴雪团统一使用 **`atom.A08 + atom.B01`**（严禁使用流体专用的 `atom.A09`）。
   - 在 `ice_stylized_solid_v2.gdshader` 的 `vertex()` 中，当 `porosity_air` 升高至雪态时，自动混合母件焊接圆化通道 `CUSTOM0 / CUSTOM1` 与 `ice_snow_rime_grain_v2_5.png` 团聚起伏，把 `kit_bolus_core` 的锐利多面体硬棱连续钝化、微胀成蓬松不规则的高孔隙雪团核（零锐角矿石感）。
2. **`WorldLaw` 多物理步连续屈服压溃（[rigid_proxy.gd](../../../game/world_law/proxies/rigid_proxy.gd)、[snow_field.gd](../../../game/world_law/capabilities/snow_field.gd)）**：
   - 当 `_snow_porosity() >= Snow.YIELD_POROSITY` 的 `RigidProxy` 触地且处于自由交还态（`not _establishment.get("active", false)`）时，**彻底废除第 1 帧全量转出并立刻 `hide() + queue_free()` 的瞬移做法**，进入基于真实碰撞速度 $v_n$ 的多步屈服压溃状态机 `_snow_yielding`：
     - **触地首步**：按真实接触冲量发布 `contact_settlement (response="snow_impact")`，激发 `IceWorldPresentationBridgeV2` 调度 `atom.D06` 贴地环形飞雪浪（与少许甩出雪屑）及轻微 `atom.E09` 微震；
     - **多步连续压溃移交（经历多个物理帧，每帧步进压溃行程 $\Delta y$）**：
       - 每步按当前法向沉降推进度 $p_{\text{slump}} \in (0, 1]$，按精确整数毫克从 `RigidProxy` 残余 `content.lot` 中切出当步屈服份额 $\Delta m$，调用 `SnowField.deposit_step(...)` 守恒移入以撞击点为中心、**半径随 $p_{\text{slump}}$ 从内向外连续扩展**的 `SnowField` 单元格；
       - 同步压缩 `RigidProxy` 物理与可读数包络（高度随 $(1 - p_{\text{slump}})$ 压矮、水平外扩随 $(1 + k \cdot p_{\text{slump}})$ 摊宽，质心贴地沉降，每步实时发布 `phase_fraction (mode="snow_slump", slump_progress=p_slump, scale_deformation=...)` 与 `surface_deposit (medium="snow", mode="yield_slump", ...)`）；
     - **真实质量归零终结**：当 `RigidProxy` 全部 `lot` 质量已 `100%` 守恒移入 `SnowField`（此时雪团核正好压平沉入脚下渐进隆起的新雪堆之中），再正式撤销控制票并释放实例；
   - **单源同构效果**：`Bridge` 只读消费逐帧回执（不许在表现层私自写固定秒表延后删球），物理上的碰撞箱压扁、`SnowField` 增厚与画面上的雪团压溃外扩 + 地面雪堆波前隆起每一帧 `1:1` 严格同步，全局 `WorldLedger` 在**任何中间帧与终帧误差恒为 `0 mg`**！

---

## 第三章 · Batch 2B 升级门禁、连续帧拆解审计与一票否决红线

### 3.1 自动化回归门禁（`test_batch2b_multiphase_triggers.gd` 扩充）
保留既有 `36` 项检查外，新增并跑通以下第一性原理不变量：
1. **气雾连续 Beer-Lambert 边界**：微量蒸发（`<= 50_000 mg`）时 `transmission > 0.90`（不炸浓雾），大宗蒸发时单调降低，降雪耗水汽时单调回升至 `1.0`；
2. **`C08` 多帧连续物理压溃**：高孔隙 `RigidProxy` 触地后必须经历 **`>= 4` 个连续物理步** 逐步将质量转移到 `SnowField`（期间可观测到中间帧 `0 < remaining_mg < initial_mg` 且 `SnowField` 同步递增，每个中间物理步 `_ledger_error_mg == 0`）；
3. **空间分块干霜全路径升华**：沿长路径分步施加干霜并全程热扫后，各空间区干霜全部归零且 `wet_mass_mg == 0`；
4. **活跃气雾关灯全黑检查**：在 `spectacle_fx.visible == true` 且气雾云正在发射的状态下关闭全部灯光与环境光，渲染像素最大亮度 `BATCH2B_LIGHTS_OFF_MAX_LUMA <= 0.0001`。
5. **全量既有门禁同步绿灯**：`test_batch2_freeze_melt_conservation.gd`、`test_modulation_and_snow_phase.gd`、`test_unified_medium_fracture.gd`、`test_inflight_stream_flash_freeze.gd`、`v0_5_dag_runner.gd`（完整打印 pass 统计）、`audit_slice_imports.py --scope game`、`validate_atomic_blueprint_v2.py`、`git diff --exit-code docs/v0.3 tools/magic_dsl_v0_3`。

### 3.2 礼拜堂中庭实机证据包与逐帧拆解（`docs/art_assets/evidence/gs1_ice_v2/batch2b_multiphase_triggers/`）
全部经真实 `WorldLaw → SpellReadoutBus → Bridge` 驱动，产出 `batch2b_01..04.{gif,png}` **外加一张 `batch2b_02_c08_slump_strip.png`（`C08` 触地连续 6 个物理帧横向拆解审计条）**：
1. `batch2b_01_vapor_mist_to_snowfall_and_rime.{gif,png}`：沸水升起受月光明暗（亮顶暗腹）体积蒸汽云 → 极寒入雾化雪消雾，青石板**先填砖缝后堆枕状雪层（带 Contact AO 与坡面明暗）**，冰笋迎风侧鼓出**打破直线剪影的三维霜针壳层**、背风侧保留清透深青裸冰；
2. `batch2b_02_vortex_spray_blizzard_vs_calm_ice.{gif,png}` + `batch2b_02_c08_slump_strip.png`：开阔青石板同框对比（右侧仅用 `B06` 非发光折光流丝与微雪沫表现旋风，**零假蒸汽团**）——左侧致密冰核（无死白油漆描框）硬碰碎裂飞溅冰针；右侧蓬松雪团核触地连续压溃外扩，4 格关键帧与 6 帧拆解条清晰呈现“空中下落 → 触地压扁+雪浪迸开 → 摊平外扩+地面雪堆渐进隆起 → 沉入枕状雪堆”；
3. `batch2b_03_courtyard_2d_field_sweep_dry_frost_vs_glaze.{gif,png}`：寒潮弧扫干青石（砖缝爬干霜）与自然连续蜿蜒水迹（冻成**零碎裂纹**的清透平坦镜面滑冰带）→ 热浪全区扫过后干霜 **100% 升华无残留**、滑冰带化回暗湿水迹并仅升起**轻薄受光半透不糊屏的热汽丝**；
4. `batch2b_04_snowfield_to_slush_boil_and_condense_cycle.{gif,png}`：枕状雪堆受热径向平滑坍塌成半透湿雪泥（**高凸石砖脊自然重新浮露，零格纹、零直边阶梯硬条**）→ 沿砖缝漫湿 → 高温沸腾受光气雾 → 放凉凝露回润砖缝。

### 3.3 一票否决淘汰红线（任一出现即打回重做）
- ✗ 活跃气雾依然使用 `unshaded` 发光白片，关灯检查靠隐藏 `spectacle_fx` 绕过，或拿白蒸汽球冒充旋风；
- ✗ 薄水膜微量蒸发就炸出浓雾遮蔽层；
- ✗ 自由无应力结冰滑冰皮或完好冰面仍画碎裂纹；
- ✗ 雪层/雾凇/冰棱仍呈平涂 2D 贴纸感（雪面盖死砖面高低不留枕状起伏与 Contact AO、雾凇不改剪影只在表面涂白贴图、冰棱涂死白油漆边框）；
- ✗ 雪团触地仍出现 1 帧删球瞬移出白圆饼，或出现与 `WorldLaw` 账本脱钩的表现层假延迟动画；
- ✗ `batch2b_03` 热扫后干霜仍有残留，或 `batch2b_04` 出现网格格纹或直边阶梯硬条。

> **分批交付与重构进度**：**Batch 2B（`v2.5`）** 已通过全部自动化门禁与实机评审；原 **Batch 2C（`v2.6`）** 因出现**双轨呈现叠画（`FormCarrierPool` 旧丝带与 `IceWorldPresentationBridgeV2` 并行消费 `flow_transfer`）、固相冰四套分裂着色器（`ice_stylized_solid_v2` / `ice_solid_v2` / `ice_volumetric_v2` / `ice_core_morph_v2`）、`WorldLaw` 物理层残留驻留延时开关（`plug_detach_delay_s`）及验收摆拍编排**已被正式退回重构，拆分为三阶段严格推进：**Stage R1（呈现层单消费者收敛 + 固相着色大一统 + 宿主相场解绑 + 伪物理底座退场）→ Stage R2（`WorldLaw` 真实重力抛体流股与支撑拓扑冻结重构）→ Stage R3（两级零编排全栈真机反摆拍验收）**。

---

## 第四章（历史退回记录）· 原 Batch 2C 初版设计（已冻结废止，由第五章 Stage R1 与后续 Stage R2 规范取代）

### 4.1 现状诊断、资产复用边界与业界管线参照

1. **现有代码根因盘点（逐模块对齐）**：
   - `game/art_kit/media/water/water_ribbon_carrier.gd`（`WaterRibbonCarrier`）与 `water_ribbon_stream.gdshader` 当前仅构建开放双面条带网格，法线呈片状侧凸且固定恒定 `TIME` 滚动，与 `kit_arc_segment` 大截面体量完全脱节，导致流股冻结呈现“细扁丝带突然冒出粗大冰块”的穿帮。
   - `game/world_law/capabilities/advected_gather_stream.gd`（`AdvectedGatherStream`）当前仅维护标量 `in_flight_mg`，`freeze_in_flight_to_rigid` 产出均质矩形段 `FrozenCurvedArch` 并硬置 `linear_velocity = Vector3.ZERO`、`angular_velocity = Vector3.ZERO`，既无法表现局部冰塞阻断上游来水与下游泄流，也导致半空悬停、不沿抛物线惯性甩出坠落。
   - `game/world_law/runner_ops/thermal_operations.gd` 中的 `_melt_ice_rigid_proxy` 当前按 `record.content.lot` 整块均匀扣减质量，局部火源或热锋面无法把冰拱/冰柱特定区段烧细熔断并触发上段失稳坍塌。
2. **明确复用、替换与业界参照**：
   - **保留复用**：`game/world_law/capabilities/advected_gather_stream.gd` 对外既有接口、`game/world_law/proxies/rigid_proxy.gd`、`game/world_law/runner_ops/thermal_operations.gd`、`game/art_kit/B_media/ice/ice_stylized_solid_v2.gdshader`、`game/art_kit/atoms_v2/ice/ice_world_presentation_bridge_v2.gd` 与 courtyard 2D 相场接收管线（`D02` 溅射、`D03` 融水滴落、`D06` 碎屑、`D08` 刚体断裂冲击、`D09` 热蒸气、`C07` 表面沉积、`C10` 断裂）。
   - **替代废除**：Batch 2C 新建真三维闭合管状载体 `WaterVolumetricStreamV2`（替代 `batch2_03` 中的片状 `WaterRibbonCarrier + kit_arc_segment` 拼贴假冻结）；流股表面波纹严格由 `WorldLaw` 积分流动相位与湍流度驱动，**严禁**片状条带或写死 `TIME * const` 滑行。
   - **成熟业界管线参照**：采用 **Bishop 旋转最小化标架（Rotation Minimizing Frame, RMF）闭合参数管网格 + 一维有限体积平流/冻结守恒槽 + 截面抗弯容量失稳判据（Euler-Bernoulli 临界屈曲/剪切喉道）**，确保物理账本轻量化、零网格扭转折痕、视觉与碰撞几何同源。
   - **语义 AI 严格隔离**：研究期语义转译与六面 DSL **严禁**暴露或指定 `turbulence`、冷却竞争分支、管道半径系数、冰塞位置或熔断阈值；一律由 `WorldLaw` 根据流场速度散度/雷诺数尺度特征、环境/法术冷源热通量比与结构几何受力自动裁决并单向发布至 `SpellReadoutBus`。

---

### 4.2 四项物理与视觉核心机制（Exact Paths · Channels · Interfaces）

#### 机制 1 · 真三维体积管状流股载体与原位等截面对接（`atom.A02 / A10 + B03 / B01`）

- **工程路径与类名**：
  - 新建 `game/art_kit/atoms_v2/ice/water_volumetric_stream_v2.gd`（`class_name WaterVolumetricStreamV2`）
  - 新建 `game/art_kit/atoms_v2/ice/shaders/water_ice_stream_phase_v2.gdshader`
  - 接线至 `game/art_kit/atoms_v2/ice/ice_world_presentation_bridge_v2.gd`（及 `ice_phase_transition_controller_v2.gd` 需要同步流态/相位时）
- **真三维闭合管网格与动态端帽**：
  - 使用沿样条弧长无扭转的 RMF 标架生成闭环圆柱截面管体（manifold surface），在有效存活起止段动态闭合前后半球/截锥端帽，杜绝开放纸片边缘与零厚度闪烁。
  - **质量-截面同源映射**：各轴向采样点的液态截面半径直接由 `WorldLaw` 下发的轴向线密度 $\lambda(s)$ 唯一决定：
    $$R_{\text{water}}(s) = \sqrt{\frac{\lambda(s)}{\pi \cdot \rho_{\text{water}}}}$$
  - **原位相变视觉同源与体积膨胀守恒**：冻结直接发生在同一管状流股实体或其等截面对接的分段冻结体上（复用同一组轴向半径分布与表面皱褶基准）。随固相比例提升，截面半径仅按水/冰有效密度比 $\sqrt{\rho_{\text{water}} / \rho_{\text{eff}}(s)}$ 呈单调小幅膨胀，**严禁**用不匹配尺寸的预制大块模型盖住细流，亦**严禁**沿弧长突变跳变半径。
- **贴图、顶点数据与 1D 状态通道契约**：
  - 顶点 `UV.x`：归一化弧长坐标 $u \in [0, 1]$（映射到实际物理弧长以保表面波纹与冰晶尺度物理比例稳定）；`UV.y`：环向角坐标 $v \in [0, 1]$；`CUSTOM0` 传递局部基准切线/标架参考以消除法线接缝。
  - 两条 1D 轴向状态纹理（`ImageTexture` / `FORMAT_RGBAF`，按轴向 bin 采样并由 `WorldLaw` 只读回执逐帧更新）：
    - **状态通道 A**：`(R_m, shell_ice_ratio, frazil_slush_ratio, core_lock_ratio)` —— 控制局部真实截面半径、透明外冰壳包覆、内部浑浊冰浆散射与核心完全固结态。
    - **状态通道 B**：`(turbulence, flow_phase_integrated, stress_ratio, alive_mask)` —— 驱动湍流褶皱位移、沿流向积分平流纹理推进（零 `TIME * const` 滑移，冻结后相位自然停驻）、体积膨胀内压应力比（仅高压时激活开裂纹理与屈服微裂纹）以及断流/排空区段硬裁切显示开关（`alive_mask`）。

#### 机制 2 · 层流 / 湍流（$\mathcal{T}$）× 无量纲冷却速率（$\Pi_{\mathrm{cool}}$）连续竞争演化

- **工程路径**：`game/world_law/capabilities/advected_gather_stream.gd` + `game/world_law/runner_ops/thermal_operations.gd`
- **第一性原理竞争变量（零 Case 分支、零 Runtime PDE）**：
  - 定义归一化湍流强度 $\mathcal{T} \in [0, 1]$ 与无量纲冷却速率竞争比：
    $$\Pi_{\mathrm{cool}} = \frac{t_{\mathrm{flow}}}{t_{\mathrm{freeze}}}$$
    其中 $t_{\mathrm{flow}} \sim l_{\mathrm{char}} / u$ 为局部特征流动更新时长，$t_{\mathrm{freeze}}$ 为局部移除显热与潜热所需的特征降温时间。
- **连续相轨演进（严格由连续耦合方程导出，而非硬编码剧本）**：
  1. **中低 $\Pi_{\mathrm{cool}}$ + 低 $\mathcal{T}$（平滑层流外冷）**：边界切变混合弱，外表面热量率先被抽走而形成连续、透亮的平滑外冰壳（`shell_ice_ratio` 快速上升），内部核心仍维持液态流动（`core_lock_ratio` 滞后）。若上游与下游被冰壳/端塞封闭且内部液态水继续冻结，体积膨胀驱动 `stress_ratio` 升高，触发外冰壳内压胀裂与未冻液态水沿裂缝挤出渗流（未封闭或无内压时 `stress_ratio` 为零，绝对光滑、零碎裂纹）。
  2. **中低 $\Pi_{\mathrm{cool}}$ + 高 $\mathcal{T}$（湍流冰花与冰浆阻滞）**：强湍流混合抑制稳定连续冰壳成膜，反而将微细冰晶打散并弥散到水柱内部形成混浊青白色冰浆（`frazil_slush_ratio` 优先增长），同时提高等效表观黏度、压低局部流速并受连续性方程约束令对应轴向截面轻微膨大，直至聚并堵塞（`throat_open_ratio -> 0`）。
  3. **高 $\Pi_{\mathrm{cool}}$（极速深冷 / 瞬时抽热定格）**：无论层流或湍流，$\Pi_{\mathrm{cool}}$ 跨越特征临界区时均直接拉高 `core_lock_ratio -> 1.0`：层流定格为完整通透光滑冰柱；湍流把当前瞬时凹凸外形、表面飞溅凸起及内部携带的气泡/示踪粒子空间分布（由平流相位停驻后锁定在 `water_ice_stream_phase_v2` / `ice_stylized_solid_v2` 内部散射层）**原地定格**，**强调只定格物质分布与外形、绝不定格虚假速度场本身**；无外力约束且 `stress_ratio == 0` 时零碎裂纹。

#### 机制 3 · 一维轴向质量/动量守恒槽、冰塞阻断、下游抛体泄流与断流惯性坠落

- **工程路径**：`game/world_law/capabilities/advected_gather_stream.gd`、`game/world_law/proxies/rigid_proxy.gd`、`game/world_law/runner_ops/world_capabilities.gd`
- **一维有限体积轴向守恒槽（Axial Conservation Bins）**：
  - 在 `AdvectedGatherStream` 内部建立有序一维轴向槽数组，每个槽严格保存：液态质量 `liquid_mg[i]`、冰浆/冰晶质量 `slush_mg[i]`、固态冰质量 `solid_ice_mg[i]`、槽速度向量 `velocity[i]`、横截畅通度 `throat_open_ratio[i]` 与外冰壳状态 `shell_ice_ratio[i]`。
  - 保留既有顶层聚合同步字段（如 `in_flight_mg`、`find_freezable_streams`、`sample_curved_spine`、`freeze_in_flight_to_rigid` 签名及 `arch_proxy._parts` 段数约束），保证已有门禁 `test_inflight_stream_flash_freeze.gd` 与 `v0_5_dag_runner.gd` 完全向前兼容。
- **冰塞阻塞、上游来水溢出、下游泄流与整段惯性抛落**：
  - **局部冰塞成喉**：当任意轴向区间 $[s_a, s_b]$ 凝固封闭（`throat_open_ratio -> 0`），连续流股在 $s_a$ 处被实体阻塞：
    - **上游来水**：在阻断面 $s_a$ 处停滞蓄压或沿接触边界偏转落地（触发 `contact_settlement` 账本转移与 `atom.D02` 溅射表现，**严禁**穿透冰塞瞬移到下游）。
    - **下游未锚定残余液水**：失去上游补给后不再虚空凭空补水，随重力加速度脱离原样条转为弹性/自由抛体水团（`ballistic_water_parcels`），沿切线初速度 + 重力抛物线轨迹下落，触地后通过 `atom.C07 / surface_deposit` 守恒并入礼拜堂中庭 2D 积水/雪相场并触发 `atom.D02` 飞溅。
  - **冻凝体惯性继承坠落**：全段冻结或分段断流形成脱离静态支撑锚点的 `FrozenCurvedArch` 刚体时（继承 `RigidProxy`），其 `linear_velocity` 与 `angular_velocity` 必须取自被冻结各槽的**质量加权真实线速度与角动量**（彻底废除硬写 `Vector3.ZERO`），并锁定 `gravity_scale = 1.0`；刚体先因动量惯性向前划出一段抛物弧线再坠地，碰撞冲击由 `RigidProxy` / `WorldLaw` 触发 `C10 + D08 + D06` 真实断裂碎块。
  - **零误差守恒铁律**：流股、上游滞留水团、下游抛体水团、冻结刚体、落地碎片及地表 `Pool` 之间所有质量转换与转移在每一物理步必须保持 `WorldLedger` 误差恒为 `0 mg`。

#### 机制 4 · 局部热源烧融截面缩颈与结构熔断坍塌（Localized Melt-Through Severing）

- **工程路径**：`game/world_law/runner_ops/thermal_operations.gd`（`_melt_ice_rigid_proxy`）、`game/world_law/proxies/rigid_proxy.gd`、`game/art_kit/atoms_v2/ice/ice_world_presentation_bridge_v2.gd`
- **分段质量与局部截面演化**：
  - 为复合段冰体刚体（冰柱、冰拱、冻结流股分段 `RigidProxy._parts`）引入逐段账本数组 `part_mass_mg[k]` 与局部截面缩径比，使热源/火焰作用场仅对空间射程/受热核内的区段扣减质量与半径。
  - **表现与物理同源**：受热区段在 `ice_stylized_solid_v2` / `water_ice_stream_phase_v2` 中显示湿润高光（wet sheen）、局部表面细化缩颈，并在热区下方同步提交滴水（`atom.D03`）与局部热气/水汽（`atom.D09`），融水按质量守恒通过 `C07` 落回地面 2D 积水场；远离热源的上下端段保持原有完整粗细与冷干高光，**严禁**整根冰柱等比例整体缩水消失。
- **截面承载失稳与双段解耦坍塌（`melt_sever`）**：
  - 当局部烧融段截面半径或残余抗弯模量跌破其所支撑上部荷载的临界承载条件时（或某中间段彻底熔穿归零），`WorldLaw` 自动裁决触发结构熔断 `melt_sever`：
    - 贴地且仍有完整基座支撑的下段残桩保留为稳定锚定段；
    - 失去下段支撑的上部未融完整冰体立即解耦为独立动态 `RigidProxy`（保留各自实际剩余 `part_mass_mg` 与真实几何截面），在 Jolt 重力下倾斜、失稳坠落并撞击地面触发 `C10 + D08 + D06` 碎裂。
  - 整个熔断—降落—碎裂—滴水并池过程严格保持总 $\text{H}_2\text{O}$ 质量 `0 mg` 账本误差。

---

### 4.3 `WorldLaw → SpellReadoutBus → Presentation` 单向数据流与反事实边界

1. **单向数据流**：
   - `WorldLaw`（`advected_gather_stream.gd` / `thermal_operations.gd` / `rigid_proxy.gd` / `world_capabilities.gd`）计算轴向守恒槽状态、`turbulence`、$\Pi_{\mathrm{cool}}$、抛体水团、`melt_sever` 事件与 `part_mass_mg[k]`。
   - `SpellReadoutBus` 仅承载只读结构化快照与类型化回执（管状采样点与 1D 轴向状态包、断流刚体生成/速度/断裂事件、局部段缩颈比例与 `D02/D03/D06/D08/D09` 原子请求）。
   - `Presentation`（`IceWorldPresentationBridgeV2` → `WaterVolumetricStreamV2` + `ice_stylized_solid_v2` + `D02/D03/D06/D08/D09` 原子效果）**只读消费**回执，严禁反写账本、严禁自造碎裂/流速逻辑。
2. **反事实边界（Counterfactual Verification）**：
   - 关闭热源 / 将冷源强度置零：流股保持纯净动态液态闭合体积管推进，不产生任何冰壳、冰浆或虚假缩颈。
   - 保持相同冷源通量，仅切换无因次状态参数（高 $\mathcal{T}$ 对低 $\mathcal{T}$、高 $\Pi_{\mathrm{cool}}$ 对低 $\Pi_{\mathrm{cool}}$、锚定 vs 悬空、无支撑热熔穿 vs 未熔穿）：所有 Morph 差异完全由同一套方程自然涌现，无任何法术名分支或 `if Case` 剧本表。

---

### 4.4 Batch 2C 自动化门禁、实机对照机位与一票否决淘汰红线

1. **自动化不变量门禁（全部必须退出码 `0`）**：
   - **新增专项门禁**：`game/world_law/tests/test_batch2c_stream_freeze_and_melt_sever.gd`，逐项锁定验证：
     1. 质量、截面半径与密度比转换 `0 mg` 守恒误差（流股液态 → 冰浆 → 冰壳/全冻 → 抛体水团 → 地表 `Pool` → 碎片）；
     2. $\mathcal{T} \times \Pi_{\mathrm{cool}}$ 连续矩阵（层流外冷形成外冰壳 + 内流、内压封堵致胀裂；湍流外冷形成 `frazil_slush` 增黏阻滞；极速深冷双态均 `core_lock_ratio -> 1.0` 且无内压时 `stress_ratio == 0` 零开裂）；
     3. 局部冰塞成喉后上游来水在断面上游触发阻断溅落、下游液态水按重力抛物线排空并沉积地表，冻结未锚定段继承真实质量加权动量并沿抛物线弧线坠地粉碎；
     4. 局部火源烧融仅缩细受热区间段、保持远处段原粗细，并可在颈缩临界触发 `melt_sever` 分离上段坠落碎裂；
     5. 对已有 `test_inflight_stream_flash_freeze.gd` 的兼容接口与段落约束无回归。
   - **全量回归**：同步复跑既定全部 9 项门禁（`test_batch2b_multiphase_triggers.gd`、`test_batch2_freeze_melt_conservation.gd`、`test_modulation_and_snow_phase.gd`、`test_unified_medium_fracture.gd`、`test_inflight_stream_flash_freeze.gd`、`v0_5_dag_runner.gd`、`audit_slice_imports.py --scope game`、`validate_atomic_blueprint_v2.py`、`git diff --exit-code docs/v0.3 tools/magic_dsl_v0_3`）。
2. **礼拜堂中庭标准机位实机证据包（Metal 真机渲染，经真实 `WorldLaw → SpellReadoutBus → Bridge` 驱动）**：
   - `batch2c_01_laminar_vs_turbulent_flash_freeze_drop_shatter.{gif,png}`：左右对照同一机位——左：层流脉冲瞬冻成透亮光滑弧形冰管并按原切向初速度沿抛物线惯性甩出坠地 `C10+D08` 粉碎；右：湍流（含表面凸起与内部示踪气泡分布）瞬冻保留瞬时粗糙廓形与冻结气泡轨迹后同样惯性飞落碎裂；
   - `batch2c_02_gradual_cooling_shell_vs_frazil_slush.{gif,png}`：左右对照同一机位——中速外冷条件下，左：层流先结透明外冰壳、内部仍见水柱推进与局部受封内压胀裂/渗水；右：湍流产生浑浊青白 `frazil_slush` 冰浆、流动显着变黏减速并局部胀粗堵塞；
   - `batch2c_03_midstream_ice_plug_upstream_splash_downstream_drain.{gif,png}` + 6 帧拆解 `batch2c_03_plug_sever_and_drop_strip.png`：中段局部急冷成塞后，上游来水撞击冰塞前端停滞下泄 `D02` 飞溅，下游孤立水段脱离样条按重力抛物线排空落地化池，冰塞随断流惯性坠落；
   - `batch2c_04_localized_fire_melt_sever_ice_arch_collapse.{gif,png}`：局部热源烘烤已冻结厚实冰拱/冰柱中下部——受热颈区明显蚀细、呈现湿润高光与 `D03/D09` 滴水蒸汽而上下端依旧厚实，熔穿失稳瞬间上段完整冰拱与残留基桩分离并在 Jolt 重力下坍塌碎裂；
   - 同步输出关灯零环境光辐射验证（确认无违规自发光作弊）。
3. **Batch 2C 一票否决淘汰红线（任意一条命中即退回重构）**：
   - ① 水柱冻结仍可见开放扁平纸片、网格扭曲折痕或尺寸突兀突变的大块假模盖住细流；
   - ② 液态水或刚冻住的无支撑悬空冰柱/弧段违反惯性与重力规则悬停在半空不动，或坠落瞬时线速度被清零；
   - ③ 冰塞形成后上游来水仍径直穿过冰塞，或下游水体凭空消失而非按抛体泄流并入地表账本；
   - ④ 流体波纹仍采用 `TIME * const` 匀速贴图滑行，冻结后表面仍在滚动或静水无风仍起浪；
   - ⑤ 无内压外力自由瞬冻出现人为预设碎裂纹；
   - ⑥ 局部火烧熔融出现整根冰柱均匀缩水消失而未体现局部颈缩熔断与上段重力坍塌。

---

## 第五章 · Stage R1 原设计记录：呈现层单消费者收敛、固相冰着色大一统、宿主相场解绑与伪物理底座退场

### 5.1 当时的代码与 `SpellReadoutBus` 订阅全量盘点及业界参照（四必须 ①）

1. **`SpellReadoutBus` 当前全量订阅与分裂病根盘点**：
   - **`flow_transfer` 双消费者冲突**：实机场景同时挂载 `SpellStage`（内含 `FormCarrierPool`）与 `IceWorldPresentationBridgeV2`；此前 `FormCarrierPool` 对 `&"fluid_arch"` 渲染旧扁平双面条带 `WaterRibbonCarrier`，而 `IceWorldPresentationBridgeV2` 旁路维护 `_volumetric_streams` 消费同一条 `flow_transfer` 回执，造成两套流体网格同台叠画。
   - **固相冰（`B01`）四套分裂着色器**：烘焙母件工具链验证过 `ice_stylized_solid_v2.gdshader`，但实机链路被拆成四套互不相通的着色器——`MediumMaterialLibrary.solid_pair("ice")` 与 `IceSpectacleFxV2` 绑定旧 `ice_solid_v2.gdshader`；`FormCarrierPool` 与 `MediumFracturePresenter` 绑定 `ice_volumetric_v2.gdshader`；旧 `atomic_studio` 另立 `ice_core_morph_v2.gdshader` 与 `ice_water_wall_morph_v2.gdshader`。
   - **`IceSpectacleFxV2` 双实例与雪斑叠画**：`LifecycleEffectPool` 与 `IceWorldPresentationBridgeV2` 各自 `new()` 一份 `IceSpectacleFxV2`，同时 `LifecycleEffectPool.update_snow_deposit` 在中庭已启用连续 2D 地表相场时仍叠加平面雪片四边面。
   - **场地硬编码与 Tier D 伪物理底座残余**：`IceCourtyardPhaseFieldV2` / `IceWorldPresentationBridgeV2` 仍耦合礼拜堂固定坐标常数；`ice_atom_studio.gd`、`IceMassFieldAuthority`、`IcePhaseMorphCarriersV2` 等约四千余行伪物理/摆拍脚本滞留仓库。
2. **明确保留、替换、收窄与退场清单**：
   - **唯一保留主链路**：`SpellStage`（`SpellReadoutPresenter` + `FormCarrierPool` + `MediumFracturePresenter` + `LifecycleEffectPool` + `SpellAudioPlayer`）作为一切空间/施法原子载体（`solid_accretion`、`flow_transfer`、`surface_deposit` 粒子微件、`thermal_impulse`、`brittle_fracture`）的唯一权威表现宿主。
   - **拔旧换新（单消费者收敛）**：`FormCarrierPool` 的 `&"fluid_arch"` 槽位直接内置预热后的 `WaterVolumetricStreamV2` 成为 `flow_transfer` **唯一消费者**；从 `IceWorldPresentationBridgeV2` 彻底拔除 `_volumetric_streams` 与 `flow_transfer` 分支；删除 `water_ribbon_carrier.gd` 与 `water_ribbon_stream.gdshader`；`IceWorldPresentationBridgeV2` 挂载至 `SpellStage` 时直接复用 `SpellStage.effect_pool.spectacle_fx` 并打开 `external_surface_phase_field_active` 阻断双层雪片。
   - **固相着色大一统**：以 `ice_stylized_solid_v2.gdshader` 作为全库唯一固相冰（`B01`）着色器，淘汰 `ice_solid_v2.gdshader`、`ice_volumetric_v2.gdshader`、`ice_core_morph_v2.gdshader` 与 `ice_water_wall_morph_v2.gdshader`。
   - **宿主相场解绑与 Tier D 退场**：`IceCourtyardPhaseFieldV2` / `IceWorldPresentationBridgeV2` 收窄并泛化为「自动扫描任意关卡 `HallWorld` 静态 `"surface"` 边界与 `WaterPoolProxy` 实例的宿主连续相场呈现器」；清空 Tier D 伪物理与摆拍脚本，将 `ice_atom_studio.gd` 瘦身为无伪物理的正交原子裸测台（仅挂载标准 `SpellStage` 与测试照明）。
3. **成熟业界工程管线参照**：
   - **单主权 ECS/Bus 消费管线（Single-Consumer Presenter Architecture）**：每类世界回执只允许注册一个空间呈现消费者，禁止边车旁路独立维护重名载体；
   - **统一材质变体门控（Unified Uber-Shader with UV-Source Switch）**：烘焙 UV 图集母件（`kit_*.glb`）与实时剖分/包络几何（无 UV 图集或三平面投影断口）共享同一套光照、孔隙率、次表面散射与受力裂纹物理方程，仅通过显式开关切换表面遮罩数据源，彻底杜绝断面接缝污染。

### 5.2 模块路径、顶点/贴图通道与预热内存契约（四必须 ②）

1. **统一固相冰着色器（[ice_stylized_solid_v2.gdshader](../../../game/art_kit/B_media/ice/ice_stylized_solid_v2.gdshader)）与材质工厂**：
   - 新增开关与五参数调制契约统一口：
     - `uniform bool has_baked_kit_uv = true;`
     - `uniform float sigma_impulse : hint_range(0.0, 1.0) = 0.0;`
     - `uniform float freeze_front_progress : hint_range(0.0, 1.0) = 1.0;`
   - **双模态表面数据源映射**：
     - 当 `has_baked_kit_uv == true`（由 `IceKitMeshLibraryV2.create_kit_material(...)` 为 `kit_*.glb` 装配）：从 UV1 图集采样 `kit_masks_tex`（`R` 局部厚度、`G` 棱脊凸度、`B` 腔体遮蔽、`A` 根部梯度）与 `kit_normal_tex`，并支持 `CUSTOM0 / CUSTOM1` 焊接丸化顶点通道；
     - 当 `has_baked_kit_uv == false`（由 `MediumMaterialLibrary.build_stylized_ice_material(is_cleavage, false)` 统一供给 `solid_pair("ice")`、`FormCarrierPool` `solid_accretion`、`MediumFracturePresenter` 实时平面投影断面及 `IceSpectacleFxV2`）：由顶点颜色 `COLOR`（`A01a/A01b` 写入锐度与根部权重，白顶点默认为中性薄厚分布）与局部法线/高度导出厚度、棱凸度与根部梯度，并以局部空间三平面投影采样 `cleavage_normal_tex`（`ice_v2_facet_normal.png`）与 `snow_rime_grain_tex`，确保实时布尔裁剪断面与程序包络体**绝不**出现 UV 图集错位缝，同时在 `freeze_front_progress < 1` 时沿根部梯度平滑裁切揭示。
   - **材质消费者收敛**：[medium_material_library.gd](../../../game/art_kit/B_media/medium_material_library.gd)（`solid_pair("ice")`）、[form_carrier_pool.gd](../../../game/art_kit/A_carriers/form_carrier_pool.gd)、[medium_fracture_presenter.gd](../../../game/art_kit/C_dynamics/medium_fracture_presenter.gd)、[ice_kit_mesh_library_v2.gd](../../../game/art_kit/C_dynamics/ice_kit_mesh_library_v2.gd) 与 `ice_spectacle_fx_v2.gd`（历史） 全部通过同一入口构建 `ice_stylized_solid_v2` 材质。
2. **唯一 `flow_transfer` 体积管流消费者（[water_volumetric_stream_v2.gd](../../../game/art_kit/A_carriers/water_volumetric_stream_v2.gd) + [form_carrier_pool.gd](../../../game/art_kit/A_carriers/form_carrier_pool.gd)）**：
   - `WaterVolumetricStreamV2` 提供显式 `warmup()` 阶段，在 `FormCarrierPool._build_slot(&"fluid_arch")` 预热期一次性分配 `MeshInstance3D`、`ArrayMesh`、`ShaderMaterial`（`water_ice_stream_phase_v2.gdshader`）及两张 `RGBAF` 1D 状态 `Image / ImageTexture`；施法运行期 `apply_flow_packet(...)` **严禁**新建任何 `Image`、`ImageTexture` 或 `ShaderMaterial`，仅调用原地像素写入与 `ImageTexture.update(...)`，保障 `new_expensive_resources_during_cast == 0`。
   - 状态通道契约：`StateTexA = (R_m, shell_ice_ratio, frazil_slush_ratio, core_lock_ratio)`；`StateTexB = (turbulence, integrated_flow_phase, stress_ratio, alive_mask)`。同时兼容完整轴向槽数据包与基础 `flow_transfer` 快照（缺省轴向数组时由 `thickness_m` 与 `progress` 确定性推导局部半径与存活门控，并由 `FormCarrierPool` 在 `rate_mg_s > 0` 时积分推进 `flow_phase`，`rate_mg_s == 0` 时零相位漂移）。
   - `water_ice_stream_phase_v2.gdshader` 补充标准五调制 uniform（`sigma_mass / sigma_flux / sigma_impulse / porosity_air / freeze_front_progress`），零 `TIME` 词法出现。
3. **宿主相场场地解绑（`ice_courtyard_phase_field_v2.gd`（历史） + `ice_world_presentation_bridge_v2.gd`（历史））**：
   - `IceCourtyardPhaseFieldV2.configure_from_world_surfaces(hall_world, ...)` 扫描任意 `HallWorld` 的 `WorldLedger` `"surface"` 记录自适应计算空间包络与贴图分辨率，脱离礼拜堂硬编码坐标；
   - `IceWorldPresentationBridgeV2.configure_for_world(hall_world, pools)` 自动收集现场 `WaterPoolProxy` 与地面场，并通过 `bind_spell_stage(stage_node)` 与 `SpellStage` 共享同一个 `IceSpectacleFxV2` 实例及开启 `external_surface_phase_field_active`。

### 5.3 `WorldLaw → SpellReadoutBus → SpellStage` 单向数据流与反事实边界（四必须 ③）

1. **单向数据流**：
   - `WorldLaw`（`HallWorld / DAGProcessRunner / Capabilities / Proxies`）全权计算质量、流速、热量、相分额与支撑骨折，只写标准化只读快照至 `SpellReadoutBus`。
   - `SpellStage`（`FormCarrierPool` 独占 `solid_accretion` 与 `flow_transfer`；`MediumFracturePresenter` 独占 `brittle_fracture`；`LifecycleEffectPool` 独占 `thermal_impulse` 及唯一 `IceSpectacleFxV2` 实例）+ `IceWorldPresentationBridgeV2`（仅负责静态 `WorldRecord` 地表与水池的连续 2D 相场）只读消费回执，**零回写** `WorldLedger`，**零自造停留秒表**。
2. **反事实边界**：
   - **全零静默基线**：未向 `SpellReadoutBus` 发布任何活跃回执时，全场景除原始建筑与静水外零附着冰体、零流股、零粒子；
   - **零流速停驻边界**：`flow_transfer` 发布 `rate_mg_s == 0` 时，连续物理帧推进期间 `integrated_flow_phase` 与波纹相位移变严格为零；
   - **无图集 UV 断面一致性**：未携带烘焙图集 UV 的实时切割断口与包络体在关灯审计下最大亮度严格为 `0.000`，且不出现错误 UV 图集错位条带。

### 5.4 Stage R1 零编排反摆拍双级验收与一票否决红线（四必须 ④）

1. **全量自动化门禁与架构纯净度断言（全部退出码 `0`）**：
   - 场景树内 `IceSpectacleFxV2` 节点数严格等于 `1`；
   - 活跃 `flow_transfer` 唯一载体属 `FormCarrierPool`（`WaterVolumetricStreamV2`），`IceWorldPresentationBridgeV2` 持有流体节点数为 `0`；
   - 全库固相冰材质（`MediumMaterialLibrary` / `FormCarrierPool` / `MediumFracturePresenter` / `IceSpectacleFxV2`）着色器路径严格收敛至 `ice_stylized_solid_v2.gdshader`；
   - `new_expensive_resources_during_cast == 0`、`verify_readout_pools.gd`、`test_unified_medium_fracture.gd`、`v0_5_dag_runner.gd` 及现有 Batch 1–2C 回归门禁全过；`audit_slice_imports.py --scope game` 零违规；`validate_atomic_blueprint_v2.py` 同步校验通过。
2. **两级零编排实机证据包（Metal 真机）**：
   - **一级 · 单原子正交裸测矩阵（`verify_stage_r1_single_consumer.gd`（历史） Level A）**：仅挂载裸 `SpellStage` + 中性石面与单向月光（零 `Bridge`、零外挂粒子/道具/补光），通过标准 `SpellReadoutBus` 输入对比「全零静默基线」、「致密/高孔隙 `B01` `solid_accretion`」与「层流/湍流 `A02` 体积管流（仅由 `FormCarrierPool` 唯一渲染）」。
   - **二级 · `CourtyardSliceStage` 全栈无干预 `AdmittedRecipe` 盲测（Level B）**：直接实例化真 `CourtyardSliceStage.tscn`（`HallWorld + DAGProcessRunner + SpellStage + CourtyardWorldProps`），保持常态俯视游戏机位，经真实 `AdmittedRecipe` 触发施法后零人工干预连续等物理步抽帧并合成连续 GIF。
3. **Stage R1 一票否决红线**：
   - ① 场景中仍存在双消费者叠画（两条重叠流股、两个 `IceSpectacleFxV2` 或双层叠加雪片）；
   - ② 运行期出现 `WaterRibbonCarrier` 或任何已淘汰分裂固相冰着色器残留引用；
   - ③ 取证脚本擅自绕过 `SpellReadoutBus` / `DAGProcessRunner` 私有驱动表现原子，或摆设假光源/假靶点道具；
   - ④ 施法期间发生显存昂贵资源运行期分配（`new_expensive_resources_during_cast > 0`），或无图集断面出现贴图撕裂/自发光穿帮（关灯亮度非零）。
