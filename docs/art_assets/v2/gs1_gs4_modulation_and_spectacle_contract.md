# GS1–GS4 跨尺度四维连续调制、水冰相变奇观与单源焊接契约

> **文档状态**：`Phase 0 锁定定稿`（`2026-12-06`）  
> **上游权威**：[atomic_presentation_blueprint.md](atomic_presentation_blueprint.md) · [registry_v2.csv](registry_v2.csv) · [visual_style_spec_v0.md](../../v0.4/visual_style_spec_v0.md) · [magic_language_and_compilation_spec.md](../../v0.5/magic_language_and_compilation_spec.md)  
> **双轨并行分工**：
> - **Track A（视觉母体与四维拉杆工坊）**：会话 `e6ce93f9-3ada-4cb5-b2eb-a5558d2bec91`（`[统一基座焊合]`）
> - **Track B（`WorldLaw` 双相物理、解理张量与可读数调制总线）**：Codex `01a23675-6859-76e3-b16e-2ce4f6cc7556`（`WL-S7-StructuralDetach`, `gpt-6.2-sol + xhigh`）

---

## 1. 跨尺度四维物理调制总线（严禁 `spell_name` 或 `tier` 假大招分支）

所有水/冰/霜/雪相关 `A/B/C/D/E` 原子**严禁**接收法术名称、阶位（`T1/T2/T3`）或脚本表演参数。`SpellReadoutBus` 仅从世界物理真实观测量通过确定性单调对数函数发布 `[0.0, 1.0]` 归一化四维坐标：

```gdscript
# 1) 物质量对数尺度 [2 kg -> 600 kg]
sigma_mass = clampf(log(1.0 + float(mass_mg) / 2_000_000.0) / log(1.0 + 600_000_000.0 / 2_000_000.0), 0.0, 1.0)

# 2) 热力学潜热通量/场强密度 [15 kW -> 2.5 MW]
sigma_flux = clampf(log(1.0 + maxf(0.0, latent_flux_w) / 15_000.0) / log(1.0 + 2_500_000.0 / 15_000.0), 0.0, 1.0)

# 3) 碰撞冲量/解封应变能 [80 N·s -> 8,000 N·s]
sigma_impulse = clampf(log(1.0 + maxf(0.0, impulse_ns) / 80.0) / log(1.0 + 8_000.0 / 80.0), 0.0, 1.0)

# 4) 气孔率相态轴 [0.00 玄冰 -> 0.45 雾凇硬霜 -> 0.85 暴雪积雪]
porosity_air = clampf(raw_porosity, 0.0, 0.90)
```

### 1.1 `SpellReadoutBus` 与 Shader 统一字段锁死

- **Readout 快照统一挂载子字典**（挂于 `solid_establishment`、`flow_transfer`、`phase_fraction`、`structural_detach`、`contact_settlement`、`surface_deposit`）：
  ```gdscript
  "modulation": {
      "sigma_mass": float,
      "sigma_flux": float,
      "sigma_impulse": float,
      "porosity_air": float,
  }
  ```
- **核心 Shader Uniform 锁死**（`game/art_kit/atoms_v2/ice/` 全部主着色器统一声明，含安全默认值保持向后兼容）：
  ```glsl
  uniform float sigma_mass : hint_range(0.0, 1.0) = 0.35;
  uniform float sigma_flux : hint_range(0.0, 1.0) = 0.35;
  uniform float sigma_impulse : hint_range(0.0, 1.0) = 0.0;
  uniform float porosity_air : hint_range(0.0, 1.0) = 0.0;
  uniform float freeze_front_progress : hint_range(0.0, 1.0) = 1.0;
  ```

### 1.2 同源资产内跨尺度自发演化四律（方案 C 核心机制）

1. **世界空间公制细节 + 三级谐波结构（`A01 / A04 / A08`）**：
   - 严禁“小模型统一 `scale * 5`”导致倒角变钝、像放大塑料玩具；倒角棱线 `bevel_wear` 与纹理频率绑定世界尺度（或随 `sigma_mass` 连续提升局部采样密度）；
   - **`sigma_mass < 0.30`（微术）**：仅显现干净利落的一级主棱骨；
   - **`0.30 <= sigma_mass < 0.70`（中术）**：连续隆起二级晶肋与冰封流纹切面；
   - **`sigma_mass >= 0.70`（巨术）**：解锁三级浪冠尖锋、深层视差内部折光裂隙与细密六方霜冠。
   - **包络诚实约束**：三级谐波位移严格钳制在 `WorldLaw` 核准碰撞凸包偏差 `<= 5%` 以内。
2. **相变副产物非线性激活膝点（`D06 / D09 / A13`）**：
   - `D09`（过冷沉雾）：`emission_rate ~ smoothstep(0.22, 0.90, sigma_flux)`——微术几乎无雾不糊屏，高通量冰墙/陨核表面倾泻贴地流淌的乳白过冷寒雾；
   - `A13`（辐射霜花脉络）：残余冷通量越过膝点 `sigma_flux > 0.35` 时沿**真实支撑地面几何**蔓延零厚度六方白霜（严格裁剪在物理支承面以内，悬空处零贴花）；
   - `D06 + D08`（晶簇星尘与折光爆闪）：随 `sigma_impulse` 幂律上升，撞击刹那释放 `0.05s` 高 HDR 青白折光白闪与高光钻石星尘喷流。
3. **全局导演令牌门限调制（`E09–E15`）**：
   - `E11` 动态主光权重、`E09` 微顿冷却、以及 `E12` 天光压暗随 `(sigma_flux, sigma_impulse)` 平滑插值；`E10` 抬镜至 `~35°` 仅响应高储备/高相变 T3 构筑现象令牌；绝不由几何或粒子原子私自加灯或震屏。
4. **单原子调制 vs 多原子因果组合红线（反假奇观铁律）**：
   - 单段 `【聚水凝核 + 重砸】` 即使达到巨型尺度，撞地也**只能**释放陨核自身的高能斜劈碎冰楔（`C10`）、星尘暴（`D06`）、沉雾霜环（`D09 + A13`）及将落点已有液水冻成真冰（`C20`）——**严禁在无水干地上凭空演出假破地冰花！**
   - 只有在 DAG 中存在明确二段因果接续 `【陨核重砸 ⇒ 触地引爆破地冰簇】` 时，才由 `WorldLaw` 在落点真实核准并调用 `atom.A01.b + C01` 拔起带碰撞体积、扣真实预算的实体冰棘花环。

---

## 2. 「玄冰 · 雾凇 · 暴雪」二维相态空间与流体塑形交接

### 2.1 `B01` 双参数物理与视觉相态坐标 `(h_thickness, porosity_air)`

| `porosity_air` 区间 | 物理对应介质态 | 有效密度 `ρ_eff` | 表现光学特征（`B01`） | 力学归属与触地行为 |
|---|---|---|---|---|
| **`[0.00, 0.20]` 玄冰态** | 静压/稳定流冻结致密晶体冰 | `~917 kg/m³` | Beer-Lambert 深海青透明核 `#0c2d38 -> #1b5868`、深层折光裂隙、锐利 `#d2fafd` 倒角锋线 | `SolidState` 刚体；受力超限走 **`C10 + D06 + D08`** 斜劈楔形碎裂 |
| **`[0.20, 0.60]` 雾凇态** | 快速凝华晶针硬霜壳 | `450–750 kg/m³` | 半哑光晶针簇绒表皮、散射增强、中等 `ROUGHNESS` | 可作 `A15` 附魔霜壳、冰墙迎风面霜冠及受寒宿主挂霜 |
| **`[0.60, 0.90]` 暴雪/积雪态** | 旋风雾化急冻高孔隙雪团 | `180–400 kg/m³`（体积扩张约 `2.5–5×`） | 米氏高漫反射冷粉白 `#cbe9ee -> #eef9fc`、絮状雪团凹凸、无琉璃高光 | 高孔隙屈服颗粒团；触地走 **`C08` 雪崩轰塌 → `A13` `h_snow` 积雪沉积 → `E19` 拔腿阻滞**，受热按 `334 kJ/mg` 融回等量液水 |

### 2.2 借水塑形锁相链（`advected_gather`） vs 无水创生（`arcane_creation`）

1. **借水凝墙（`A10 → A05 + C02 → C20 → A04`）**：
   - `WaterRibbonCarrier` 将池水汇入平面力场母体 `A05`（**翻涌流动水幕墙**，带浪冠与 `B03` 折射流丝）；
   - 当 `freeze_front_progress` 从 `0 -> 1` 推进，六方枝晶前沿从底部/冷源沿水幕极速扫过，将翻涌浪花瞬时定格为内置流纹气泡、顶部保留锯齿浪锋的 **`A04` 冰晶长墙**；撤法保留并稳立碰撞。
2. **高空聚水凝核（`A10 → A09 → C20 → A08` 或 `A09 + A12 → C08`）**：
   - 低气孔静压路线：`A09` 旋转液核被 `C20` 由表及里锁死为多面棱晶 **`A08` 玄冰陨核**，随 `sigma_flux` 环绕微晶环与拖曳 `D09` 下沉冷雾尾迹；
   - 高气孔旋风雾化路线：`A09 + A12` 形成内卷风眼、外裹厚雪雾的**暴雪球**，砸地不调刚体拆片 `C10`，而是经 **`C08` 雪崩铺展** 化作白毛风雪浪并落下真实 `h_snow` 积雪带。
3. **无水干地创生（`arcane_creation`）**：
   - 不生成液水拉丝与水幕过渡，直接由 `C01` 在过冷寒雾核中凝华生长（`A01.a` 冰矛 / `A01.b` 破地刺簇）。
4. **在途控水流索半空瞬冻交接与骨架解耦原则（`v2.2 In-Flight Flash-Freeze Handoff`）**：
   - 严禁依赖按单一海浪/立墙离线雕死的 `.glb` 道具冒充流体相变；冰柱、弯水索、水幕与球核统一由参数化连续骨架（`SpineSweptFieldCarrier / CurtainSheetFieldCarrier / GeodesicCoreFieldCarrier / TerrainThicknessFieldCarrier`）承载，并在跨越 `freeze_front_progress (0 → 1)` 时通过**通用六方结晶算子（法向 `60°` 折面坍缩 + 局部流速剪切驱动各向异性出刺）**实时结晶——静压竖直冰柱（`J08`）敦实无浪刺，猛掀高速浪缘自然拉出冰刺；
   - **半空瞬冻转刚体**：当在途控水流索 `AdvectedGatherStream` 尚在空中盘旋即遇急冷全冻时，脊线当场定格为该帧三维弯曲冰索，由 `WorldLaw` 沿脊线采样复合凸包无缝交接至等质量（`in_flight_mg`、`0 mg` 误差）`RigidProxy` 经 `C09` 自由坠地，触地按真实弯矩由通用 `IceNaturalCleaverV2`（`C10 + D08`）摔裂为带 3D 阶梯断面的弯弧冰段。

---

## 3. 寒冰 `60°` 斜劈楔形解理与三尺度断裂规范

1. **淘汰竖切方砖（`ShardPartitioner`）**：
   - 对 `medium == "ice"`：移除强制垂直横轴的 `cross_cut` 偏置，改用**冲击锥面 + `60°` 六方晶体斜切面**（严格限制非轴向斜切，在水平/侧向撞击下产生 `0.24 <= |normal.y| <= 0.82` 的斜劈法向），`aspect_limit` 由 `2.5` 放宽至 `3.8`，生成 **`2–5` 块锐角尖楔/矛片碎块**（保持精确 `0 mg` 质量与凸包封闭性）。
2. **三尺度同源爆发**：
   - **宏观实体层（`C10`）**：`2–5` 块真实斜劈大冰楔，沿真实冲量方向带有初始残余速度滑行，可二次推撞后排或被再抓取；
   - **中观喷射层（`D06`）**：预热池发射细碎冰针与高光钻石星尘微粒；
   - **微观瞬态层（`D08 + D09`）**：断面 `0.05s` 内折光高亮闪白 + 霜化残缘 + 一团急冷白雾噗散。

---

## 4. `Atomic Studio` 四大验收硬门禁

1. **四维滑杆连续无跳变（Continuous Sweep）**：在 `0.0 -> 1.0` 连续拖动 `sigma_mass / sigma_flux / sigma_impulse / porosity_air` 时，几何谐波、相态透射/散射与冷雾密度连续演进，零突然切换假模型阈值。
2. **Jolt 包络诚实度（`<= 5%`）**：叠加 Jolt 碰撞线框时，三级晶冠棱刺的主轮廓均位于物理凸包 `<= 5%` 容差内（只有粒子雾 `D06/D09` 和非实体大气包络 `A12` 允许外溢）。
3. **去色与关 Glow 可读性**：`52.5°` 实机机位关闭 Glow 并切灰度后，玄冰棱面反差、暴雪团絮状粉白体量、微术与巨术三级形状节奏仍一眼可辨。
4. **悬空窄桥反假奇观反事实**：巨型冰陨核砸中悬空窄石梁时，石梁两侧无支承悬空区**零地面白霜贴花、零假破地冰花**，仅空中散落 `D06` 星尘与 `D09` 下沉寒雾。

---

## 5. 双轨绝对互斥目录所有权与集成交接

| 通道 | 独占修改目录（Whitelist） | 严禁触碰（Hard Blacklist） |
|---|---|---|
| **Track A (`e6ce93f9`)** | `game/art_kit/atoms_v2/**`、`game/art_kit/media/water/**`、`game/art_kit/media/ice/**`、`game/art_lab/atomic_studio/**` | `game/world_law/**`、`game/art_kit/spells/**`、`game/runtime/**`、`docs/**`、`tools/magic_dsl_v0_3/**`、`tools/magic_dsl_v0_5/**`、`git` 写命令 |
| **Track B (`01a23675`)** | `game/world_law/**`、`game/art_kit/spells/{spell_readout_bus.gd,dsl_spell_adapter.gd,spell_readout_presenter.gd,form_carrier_pool.gd,medium_fracture_presenter.gd}`、`game/runtime/courtyard_actors/**` | `game/art_kit/atoms_v2/**`、`game/art_kit/media/**`、`game/art_lab/atomic_studio/**`、`docs/**`、`tools/magic_dsl_v0_3/**`、`git` 写命令 |
| **Phase 2 主控合流 (`33ef49cf`)** | 待 Track A 与 Track B 双线均完工验收后，由主控统一将 Track A 的新形态/特效池无缝挂载入 `FormCarrierPool / LifecycleEffectPool / IceWorldPresentationBridgeV2` 并跑通全量 13 门禁与实景 GIF | — |
