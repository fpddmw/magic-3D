# Stage 0 · 物理量纲标尺与跨相态读数契约 (`v0.4`)

> 状态：**Stage 0 已冻结基线**（对应代码 [physics_scales_v0_4.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/world_law/physics_scales_v0_4.gd) 与单测 [test_physics_scales_v0_4.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/world_law/tests/test_physics_scales_v0_4.gd)）。所有 `WorldLaw` 新能力、`AtomBenchV04` 视觉原子与 `SpellReadoutBus` 编排适配器均严格共享本页定义的只读物理量纲，严禁各自拍脑袋写死魔法数值或按法术名分支。

---

## 一、结构结合与热脆化极限（`STRUCTURAL_TIERS`）

| 结构档位 | `tensile_limit_N` | `shear_limit_N` | `puncture_limit_Pa` | 典型应用场景 |
|---|---:|---:|---:|---|
| `loose` | `0.0` | `0.0` | `25,000` | 散石、冰渣、地面浮尘（初级场即可卷起） |
| `timber_light` | `850.0` | `620.0` | `48,000` | 木栏、腐木吊灯挂梁、普通轻障（强风/中阶引力可撕裂） |
| `mortared_stone` | `3,400.0` | `2,800.0` | `185,000` | 灰浆嵌合地砖、普通石墙砌块（简并核潮汐力或高阶土术可撬离） |
| `monolith_armor` | `9,200.0` | `7,600.0` | `520,000` | 厚石柱基座、石甲骑士重盾/躯干护甲 |

- **热脆化削弱系数** `thermal_weakening_factor(temp_K, shock_delta_K) -> float ∈ [0.35, 1.0]`：
  - 受高温烘烤（`> 520 K`）或剧烈冷热冲击（`ΔT > 120 K`）后，结构极限最低可打 `0.35` 折，使原本拉不动的 `monolith_armor` 也能在「先烧再冻 / 先热后劈」的组合下被撕裂。

---

## 二、双轨支撑标尺（接触压强极限 vs 反重力烧蓝率）

1. **接触结构局部压强**：`contact_pressure_Pa(force_N, contact_radius_m) = force_N / max(π·r², 1e-4)`。
   - 当重物总重未达 `capacity_N`、但因高密度小体积导致局部压强 `> puncture_limit_Pa` 时，仅发生**局部穿刺破口（`punctured = true`）**，高密物体穿落而其余低压强物体仍可被托住。
2. **重力场蓝耗率**：`gravity_mana_rate_micro_s(volume_m3, delta_g_m_s2) = round(volume_m3 * (|Δg| / 9.8)^1.5 * 420,000)`。
   - **完全与域内物体质量无关**：无论是 `0.2 kg` 碎石还是 `4,500 kg` 断桥巨梁，在相同体积的 `0g` 区域内受力均为零且消耗完全相同；仅与空间体积 `volume_m3` 和改写幅度 `|Δg|` 严格成正比；耗尽立即恢复自由落体。

---

## 三、异常引力源 / 挤压相变五态方程（`evaluate_compression_state`）

输入 `(mass_mg, field_G, compression_work_J)`，输出只读字典（供物理结算与视觉表现层共同消费）：

| 阶段 | `phase` (`phase_index`) | 触发判定 | 典型物理表现（与 `WorldLaw` 耦合） | 视觉渲染只读映射 |
|---|---|---|---|---|
| **0** | `bare_well` (`0`) | `mass_mg < 1,000,000` (`< 1 kg`) | 只有无质量异常引力场（`2m` 拉力 `380 * G` N）；空放永远留在此相 | **0 球体，0 阴影**；只有透明针孔径向空间弯折与游尘内吸 |
| **1** | `compacted_solid` (`1`) | 吞入质量 `≥ 1 kg`，未达熔融温度 (`T < 1350 K`) | 机械做功缓慢积聚，碎石冷压成高密度固体；撤法留存实心石弹 | 多面暗玄武矿岩嵌合块，哑光高粗糙度（无高温自发光） |
| **2** | `molten_reactor` (`2`) | `T ≥ 1350 K`，未入简并态 | 挤压功转为高热辐射 `radiative_power_W > 0`，通过 `ThermalExchange` 点燃干木与蒸发水膜 | 压裂岩壳透出真实黑体白金-炽橙熔岩光并真正照亮暗殿 |
| **3** | `degenerate_core` (`3`) | `deg_term ≥ 2.2` 或 `T ≥ 4600 K` | 核体积急剧塌缩、`ρ` 飙升、潮汐拉拔力 `> 3,400 N` 可直接撬起地面镶嵌石砖 | 体积缩半、紫白/蓝白极光脉冲与外围高频空间折光 |
| **4** | `horizon_collapsed` (`4`) | `horizon_ratio (χ = rs / R) ≥ 1.0` | **事件视界闭合**：`horizon_quench = 0`，对外热辐射与光照瞬间锁死归零，仅余极端潮汐与坍缩引力波 | **彻底无影纯黑吞光核** + 连续平滑 `1/r²` 爱因斯坦环光线弯折；退出触发真空静默爆震波 |


---

## 四、连续序参量（禁止离散 `if (phase == ...)` 硬切）与逐级粉碎标尺（Stage 0 增量）

1. **`evaluate_compression_state` 额外只读 `[0, 1]` 序参量**：
   - `compaction_progress` (`0→1` 随 `0→18 kg` 压实)
   - `melt_nucleation` (`smoothstep(880 K, 1950 K, temp_K)`：暗红渗缝成核 → 熔脉爬满 → 沸腾熔岩)
   - `degenerate_crush` (`0→1` 驱动心跳失稳坍缩与蓝白电离)
   - `redshift_quench` (`smoothstep(0.68, 1.0, chi)`：红移变暗 → 抽声 → 视界吸收)
   - `horizon_closure` (`smoothstep(0.96, 1.04, chi)`：事件视界最终闭合)
2. **四级粉碎与洛希撕裂只读函数**：
   - `roche_limit_m(field_G, core_mass_kg, tier_name)`：计算潮汐撕裂半径 `~1.25–2.65 m`；
   - `tidal_stress_ratio(distance_m, body_span_m, field_G, core_mass_kg, effective_tensile_N)`：远场起裂与洛希二分裂解判据；
   - `ablation_rate_fraction_s(distance_m, core_radius_m, roche_m, field_G)`：内圈多帧持续剥离速率，禁止单帧凭空删除大块实体。
