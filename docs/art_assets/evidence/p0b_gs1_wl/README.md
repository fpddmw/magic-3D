# `P0b + P0d + GS1-WL` 全源并发运行时与水冰连续场世界底座验收证据手账

- **通道归属**：Track 1（`P0b + P0d + GS1-WL` 纯 GDScript 运行时/世界底座与无头 Jolt 验收）
- **基线分支**：`feat/world-assembly-0.1 @ 8d90b47`
- **引擎环境**：Godot Engine `v4.5.1.stable.official` + `Jolt Physics`（无头实测，零 `--import`、零 `.glb/.png` 改动、零 `git` 写入）

---

## 一、改动手账（严格限定于 Track 1 独占可写目录）

### 1. `P0b + P0d` 四重正交身份、无 `cast_id` 全源通道与五接口池底座

| 文件路径 | 核心改造内容 |
|---|---|
| [`game/art_lab/admitted_spell_session.gd`](../../../../game/art_lab/admitted_spell_session.gd) | 移除单 `runner.running` 阻塞锁；在 `mount()` 预热 6 路 `DAGProcessRunner` 池（运行期施法 `0` 新增 `Node`），维护 `cast_sessions` 并发会话表，动作完结仅释放对应 `cast_id` 输入会话控制权。 |
| [`game/art_kit/spells/dsl_spell_adapter.gd`](../../../../game/art_kit/spells/dsl_spell_adapter.gd) | 绑定 `(cast_id, phenomenon_id, phenomenon_generation)`；**彻底删除 `_tint_impact_carriers()`**（消除 `G10` 发射端偷改空气锋浪颜色）；施法拒止时仅按 `phenomenon_id` 回滚当次视觉预留。 |
| [`game/art_kit/spells/spell_readout_bus.gd`](../../../../game/art_kit/spells/spell_readout_bus.gd) | 移除单一 `_cast_context` 排他拒绝与开局全局 `clear()`；按 `phenomenon_id` / `world_id` / 可选 `cast_id` 正交路由只读值树快照；支持无 `cast_id` 被动光环/地形冷源/反常气候事件直发；新增 `event_id` 一次性回执去重（`P0-T05`）而不丢弃同位置连续递进快照；扩充 `solid_establishment`、`flow_transfer`、`surface_deposit`、`joint_seam_state`、`relation_custody`、`perceptual_channel`、`gate_aperture` 与空间冰厚场 `phase_fraction`。 |
| [`game/art_kit/spells/spell_stage.gd`](../../../../game/art_kit/spells/spell_stage.gd) | 拆除 `cast_active` 排他锁（改为对活跃 `cast_id` 集合的只读推导属性，`can_begin_presentation()` 不再拒收并发新术或无 `cast_id` 现象）；接入 `validate_atom_dispatch()` 三类显式故障诊断（`P0-T07`）与 `new_expensive_resources_during_cast` 计量（`P0-T09`）；严格落实仅 `atom.E01–E08, E16` 允许要求 `cast_lifecycle`。 |
| [`game/art_kit/spells/spell_readout_presenter.gd`](../../../../game/art_kit/spells/spell_readout_presenter.gd) | 拆分为每现象独立 `PhenomenonTrack` + **持久世界实体表现绑定器 `_world_bound_entities`（按 `world_id + generation` 绑定，脱离 `cast_id` 后继续响应 `C10` 断裂、`C16/C09` 二次抓取脱控与 `C21` 融解，`P0-T03`）** + 全局导演令牌代理。 |
| [`game/art_kit/spells/form_carrier_pool.gd`](../../../../game/art_kit/spells/form_carrier_pool.gd) | 每槽位携带 `lease_id + lease_generation + owner_phenomenon_id + world_id`；**彻底移除 `retire()` 的 `0.46s` 统一缩放退场**，改为 `bind_lease / sample_lease / capture_visual / transition_lease / settle_lease` 五接口（各自走 `erosion/retreat`、幕布收卷、核坍缩或脱控丝光消退，GPU 粒子停发保尾，`visual_settled` 后递增 `lease_generation`）；预热 `solid_accretion` 连续包络槽并保持总预热槽数 `40` 不变。 |
| [`game/art_kit/spells/lifecycle_effect_pool.gd`](../../../../game/art_kit/spells/lifecycle_effect_pool.gd) | 废除单一全局 `_epoch`，升级为每槽 `lease_id + lease_generation + owner_phenomenon_id` 代际校验与过期事件安全丢弃（`P0-T04`）；池满优雅回退记录 `degradation_log`（`P0-T08`）。 |
| [`game/art_kit/spells/spell_audio_player.gd`](../../../../game/art_kit/spells/spell_audio_player.gd) | 16 路预热声道升级 `VoiceSlot`（`lease_id + lease_generation` 代际校验，`P0-T04`）及按 `phenomenon_id` 隔离的 `E14 / S14` 低通截止频率与混音压场多令牌仲裁（`P0-T02`）。 |
| [`game/art_kit/lighting/style_light_rig.gd`](../../../../game/art_kit/lighting/style_light_rig.gd) | 保持 `begin_takeover / end_takeover` 向后兼容的同时，实现按 `phenomenon_id + generation` 隔离的多现象主光接管（`E11`）与天光压暗（`E12`）加权令牌仲裁，现象 A 退场绝不误清现象 B 主光（`P0-T02`）。 |
| [`game/art_kit/lighting/style_camera_rig.gd`](../../../../game/art_kit/lighting/style_camera_rig.gd) | 保持 `set_omen_active` 向后兼容的同时，实现按 `phenomenon_id + generation` 隔离的 T3 抬镜（`E10` `35°`）与受限命中微震（`E09` 幅值封顶）令牌仲裁（`P0-T02`）。 |

### 2. `GS1-WL` 双权威世界物理底座（`WorldLaw`）

| 文件路径 | 核心改造内容 |
|---|---|
| [`game/world_law/proxies/water_pool_proxy.gd`](../../../../game/world_law/proxies/water_pool_proxy.gd) | 升级二维空间子格 `(m_water(x,z), m_ice(x,z))` 与真实水线向下增厚场 `h_ice(x,z) = m_ice / (ICE_DENSITY_MG_M3 * A_cell)`（彻底废除渠底向上缩放矩形盒旧错）；实现源无关冷/热通量 `apply_cooling_flux / apply_warming_flux`（顺连通有水子格蔓延、遇干岸止步、持续抽热封满全池、`Δm_ice <= m_water(x,z)` 存量硬封顶）；实现 `F_fail(x,z) = ICE_FLEXURAL_K_N_M2 * h_ice(x,z)^2` 局部承重（薄冰踩穿碎裂落水、厚冰稳承重甲）；支持 `warmup_subgrid()` 预热零施法期分配。 |
| [`game/world_law/capabilities/phase_change.gd`](../../../../game/world_law/capabilities/phase_change.gd) | 保持既有 `freeze / melt` 100% 兼容，新增源无关 `apply_thermal_flux()` 统一结算有限水域子格与陆地湿膜/干石板（`2mm` 湿膜冻透即停成 `0.002 m` 冰皮，干石 `0 mg` 结块）。 |
| [`game/world_law/capabilities/material_flow.gd`](../../../../game/world_law/capabilities/material_flow.gd) | 新增表层浮土存量 `configure_surface_earth` 与暴雨原位泥化 `settle_surface_mud_transform`（净青石板 `m_earth = 0` 泼暴雨严格 `0 mg` 泥化）。 |
| [`game/world_law/capabilities/thermal_exchange.gd`](../../../../game/world_law/capabilities/thermal_exchange.gd) | 新增有限可燃物存量 `configure_fuel(holder, fuel_mg, ...)`：`m_fuel -> m_char` 烧尽归零后即便身处永久灼热光环亦严格熄灭（`burning = false`）。 |
| [`game/world_law/world_ledger.gd`](../../../../game/world_law/world_ledger.gd) | 新增 `commit_advected_gather`（沿连通水源等毫克扣减液态水并同步更新水池子格水位，抽干即停）与 `commit_arcane_creation`（按实付 `material_kg / mana` 账户额度严格封顶创生，全程 `0 mg` 账本误差）及 `current_world_generation`。 |
| [`game/world_law/proxies/rigid_proxy.gd`](../../../../game/world_law/proxies/rigid_proxy.gd) | 新增连续固体凝结成立事务 `begin_continuous_establishment / step_continuous_establishment / finish_continuous_establishment / detach_established`：严分 `advected_gather` 与 `arcane_creation`、支持 `J08` 净空顶板射线组阻挡截停、区分 `ground_rooted`（`A01.b/A04` 撤法稳驻）与 `airborne_custody`（`A01.a` 半途打断经 `C09` 交 Jolt 坠落），每步同步更新单一连续包络 `mass / center_of_mass / inertia / CollisionShape3D`（`pre_cut_visibility_toggles == 0`），**仅在真实撞击超限或主动 `detach_established` 瞬间调用 `ShardPartitioner` 切块**。 |
| [`game/world_law/dag_process_runner.gd`](../../../../game/world_law/dag_process_runner.gd) & [`thermal_operations.gd`](../../../../game/world_law/runner_ops/thermal_operations.gd) | 运行器快照自动携带 `(phenomenon_id, phenomenon_generation)` 与一次性回执 `event_id`；热相变算子发布含局部 `h_ice_field / waterline_y / max_h_ice_m` 的 `phase_fraction` 快照。 |
| [`game/world_law/tests/test_gs1_wl_continuity_and_caps.gd`](../../../../game/world_law/tests/test_gs1_wl_continuity_and_caps.gd) | 新增 `GS1-WL` 双权威物理连续性与存量封顶无头 Jolt 验收脚本（14/14 全绿）。 |
| [`game/art_kit/spells/verify_p0b_t01_t10.gd`](../../../../game/art_kit/spells/verify_p0b_t01_t10.gd) | 新增 `P0-T01 .. P0-T10` 十项底座门禁逐项断言无头验收脚本（17/17 全绿）。 |

---

## 二、既有回归测试全量实测结果（100% 通过）

执行命令模板：
```sh
.local/godot/Godot.app/Contents/MacOS/Godot --headless --path game [--fixed-fps 60] -s <script_path>
```

| 套件脚本 | 实测结果 | 关键输出摘要 |
|---|---|---|
| `res://world_law/tests/batch0.gd` | **PASS (65/65)** | `BATCH0 RESULT {"all_suites_completed":true, ...}` |
| `res://world_law/tests/batch1.gd` | **PASS (35/35)** | `BATCH1 RESULT {"all_suites_completed":true, ...}` |
| `res://world_law/tests/batch2_support.gd` | **PASS (69/69)** | `BATCH2 SUPPORT RESULT {"all_suites_completed":true, ...}` |
| `res://world_law/tests/batch2_thermal.gd` | **PASS (39/39)** | `BATCH2 THERMAL RESULT 39/39 {"all_suites_completed":true, ...}` |
| `res://world_law/tests/gravity_selector_boundaries.gd` | **PASS (17/17)** | `GATE_GRAVITY_SELECTOR 17/17 passed` (`peak_mass_error_mg: 0`) |
| `res://world_law/tests/s7_structural_detachment.gd` | **PASS (56/56)** | `S7 STRUCTURAL DETACHMENT 56/56 passed` |
| `res://world_law/tests/s8_dual_support.gd` | **PASS (28/28)** | `S8_DUAL_SUPPORT {"failed":[],"passed":28,"total":28}` |
| `res://world_law/tests/s9_compression_phases.gd` | **PASS (75/75)** | `GATE_S9_COMPRESSION 75/75 passed` |
| `res://world_law/tests/s10_comminution_cascade.gd` | **PASS (52/52)** | `GATE_S10_C3 52/52 passed` (`peak_lot_error_mg: 0`) |
| `res://world_law/tests/s11_solid_fracture_rollout.gd` | **PASS (18/18)** | `S11 SOLID FRACTURE ROLLOUT 18/18 passed` |
| `res://world_law/tests/test_physics_scales_v0_4.gd` | **PASS (140/140)** | `GATE_S0_SCALES 140/140 passed` |
| `res://world_law/tests/v0_5_dag_runner.gd` | **PASS (95/95)** | `GATE_V0_5_DAG 95/95 passed` (`canonical_dags: 21`, `peak_balance_error_mg: 0`) |
| `res://art_kit/spells/verify_readout_pools.gd` | **PASS (54/54)** | `SPELL_READOUT_POOLS 54/54 passed, shapes=40 effects=166 voices=16 played=10 new_during_cast=0 ice_bakes=1` |
| `res://art_lab/spell_bench/verify_spell_atoms.gd` | **PASS (69/69)** | `SPELL ATOMS 69/69 passed {}` |
| `res://art_lab/lighting_bench/verify_lighting_bench.gd` | **PASS (13/13)** | `LIGHTING BENCH RESULT` 13/13 `true` |

---

## 三、新增专项门禁实测证据

### 1. `test_gs1_wl_continuity_and_caps.gd`（`GS1-WL` 双权威底座专项）

执行命令：
```sh
.local/godot/Godot.app/Contents/MacOS/Godot --headless --path game --fixed-fps 60 -s res://world_law/tests/test_gs1_wl_continuity_and_caps.gd
```

实测输出：
```text
GS1_WL_METRICS {"bearing":{"f_east_N":5677.7746918202,"f_west_N":335.70337603308,"h_east_m":0.108759814612868,"h_west_m":0.0264458320610687},"establishment":{"fractured_shard_sum_mg":18000000,"j08_blocked_len_m":0.84999996103662,"ridge_dry_stop_mg":35000000,"spear_quota_cap_mg":18000000},"topdown_h_ice_m":[0.04,0.2,0.4]}
TEST_GS1_WL_CONTINUITY_AND_CAPS 14/14 passed
```

关键物理实测结论：
- **水面顶层向下凝结**：`0.40 m` 深水渠在 `10% / 50% / 100%` 冻结时冰顶严格锚定水线 `y = 0.0 m`，厚度依次向下增长为 `0.04 m / 0.20 m / 0.40 m`，下部液水通道保持畅通，水尽见底后超额冷账单 `spent_micro_J == 0`。
- **二维连通蔓延、遇干岸止步与封满全池**：含干石坎隔断的 `8x4` 水池在西侧持续抽热下封满西侧全部连通有水子格，而干石坎以东 `0 mg` 结冰；无隔断连通池从单角持续抽热自然封满全部 `24/24` 子格。
- **二次方厚度承重对比**：西侧薄冰（`h = 2.64 cm`，`F_fail = 335.7 N`）在 `115 kg` 重甲骑士（`1127 N`）踏上瞬间局部击穿碎裂并落水；东侧厚冰（`h = 10.88 cm`，`F_fail = 5677.8 N`）稳稳承托同一骑士。
- **连续固体包络与仅断裂切块**：`J08` 借水立冰遇 `y = 0.85 m` 顶板精确停在 `0.850 m` 并按实长扣水；浅水坑 `35,000,000 mg` 抽干即停；`A01.a` 显式创生严守 `18,000,000 mg` 付费额度，打断后交 Jolt 自由下落，且仅在 `detach_established` 瞬间切出总质量精确等于 `18,000,000 mg` 的子碎块（全程账本误差 `0 mg`）。

### 2. `verify_p0b_t01_t10.gd`（`P0-T01 .. P0-T10` 逐项门禁断言）

执行命令：
```sh
.local/godot/Godot.app/Contents/MacOS/Godot --headless --path game --fixed-fps 60 -s res://art_kit/spells/verify_p0b_t01_t10.gd
```

实测输出：
```text
P0B_T01_T10_REPORT {"P0-T01":{"leased_arcs":2,"phen_a":"phen_dual_a","phen_b":"phen_dual_b"},"P0-T02":{"cutoff_during_b_hz":696.979675292969,"restored_cutoff_hz":20000.0},"P0-T03":{"detach_events":1,"stale_world_drops":1},"P0-T04":{"audio_stale_drops":2,"effect_stale_drops":2,"form_stale_drops":2},"P0-T05":{"continuous_frames_accepted":12,"duplicate_event_drops":2},"P0-T06":{"cutoff_length_m":0.841444844972199,"established_mg":99999998,"pre_cut_toggles":0},"P0-T07":{"codes":["incompatible_carrier_appearance","missing_required_readout","world_capability_unimplemented"]},"P0-T08":{"effect_pool_misses":6,"form_pool_misses":3},"P0-T09":{"frame_ms_max":3.88,"frame_ms_p50":0.643,"frame_ms_p95":2.471,"frame_ms_p99":3.226,"new_expensive_resources_during_cast":0,"peak_engine_node_delta":0},"P0-T10":{"clean_stone_mud_mg":0,"equal_source_frozen_mg":45850000,"firewood_burning_after_exhaustion":false,"firewood_remaining_fuel_mg":0,"wet_film_cap_m":0.002}}
VERIFY_P0B_T01_T10 17/17 passed
```

`P0-T01 .. P0-T10` 逐项核对表：

| 用例 ID | 验收断言 | 实测指标 | 状态 |
|---|---|---|---|
| **`P0-T01`** | 同一 `arc_pressure_front` DAG 同帧双发，快照与载体按 `phenomenon_id` 隔离互不串线 | `phen_dual_a != phen_dual_b`，独立 `leased_arcs = 2`，左右 `x = -5 / +5` 互不覆盖 | **PASS** |
| **`P0-T02`** | 施法 A 退场时保留施法 B 载体、`E11` 主光、`E10` `35°` 抬镜与 `E14/S14` 低通压场；零 `0.46s` 缩放 | A 退场后 B 维持 `35.0°` 镜头、`cutoff = 696.98 Hz`、主光常亮；B 退场后恢复 `52.5°` 与 `20000 Hz` | **PASS** |
| **`P0-T03`** | 脱离原 `cast_id` 的持久冰体/飞矛（`world_id + generation`）继续响应二次抓取、碰撞断裂与融解 | `cast_active == false` 下完成二次抓取脱控、碰撞碎裂（`detach_events = 1`）、融解回收及旧代际拦截（`stale_world_drops = 1`） | **PASS** |
| **`P0-T04`** | `FormCarrierPool / LifecycleEffectPool / AudioPool` 槽位复用后拦截旧租约延迟事件 | 三池复用同 `lease_id` 后 `lease_generation + 1`，旧句柄调用 100% 拦截（`drops = 2 / 2 / 2`），新槽零污染 | **PASS** |
| **`P0-T05`** | 相同 `event_id` 仅触发一次 `D` 反馈，同位置连续快照不丢帧 | 重复回执拦截 `duplicate_event_drops = 2`（仅触发 1 次 `detach`）；同床位 12 帧连续相变 `12/12` 全收 | **PASS** |
| **`P0-T06`** | 连续固体任意时刻截断时扣料 `mg`、质量、质心/惯量、碰撞 `AABB` 与 `C01` 外轮廓五者一致 | `established_mg = 99,999,998 == deducted_mg`，截断高 `0.8414 m`，碰撞与视觉 `AABB` 误差 `< 1e-4 m`，`pre_cut_toggles = 0` | **PASS** |
| **`P0-T07`** | 三类故障分别输出准确诊断标签，且非个人动作原子不要求 `cast_lifecycle` | 精确输出 `incompatible_carrier_appearance`、`missing_required_readout`、`world_capability_unimplemented`；`atom.C20` 无 `cast_lifecycle` 正常通过 | **PASS** |
| **`P0-T08`** | 故意压满载体池与特效池后优雅降级，绝不篡改 `WorldLaw` 物理结算 | 记录 `form_pool_misses = 3, effect_pool_misses = 6`，水池冻结 `mg`、射线碰撞与 `0 mg` 守恒完全不变 | **PASS** |
| **`P0-T09`** | 预热后并发现象运行期零新增昂贵资源，采集真实步进耗时分布 | `new_expensive_resources_during_cast = 0`、`peak_engine_node_delta = 0`；无头并发步进 `P50 = 0.643 ms / P95 = 2.471 ms / P99 = 3.226 ms / Max = 3.880 ms` | **PASS** |
| **`P0-T10`** | 全源无 `cast_id` 等量驱冻复用 + `2mm` 湿膜 / 净石暴雨 / 木柴燃尽三项存量硬封顶 | 主动施法/被动光环/地形冷源/反常气候等量冻结 `45,850,000 mg`（`h = 0.05 m`）并驱动同款冰面；`2mm` 湿膜封顶 `0.002 m`、净石暴雨泥量 `0 mg`、木柴 `40,000 mg` 烧尽在永久灼热光环中严格熄灭 | **PASS** |

---

## 四、并发隔离与禁区零触碰核查

- 修改与新增文件全部位于 Track 1 独占白名单路径（`game/world_law/`、`game/art_kit/spells/`、`game/art_lab/admitted_spell_session.gd`、`game/art_kit/lighting/`、`docs/art_assets/evidence/p0b_gs1_wl/README.md`）。
- 禁区路径 `game/art_kit/atoms_v2/`、`game/art_lab/atomic_studio/`、`tools/asset_pipeline/ice_v2/`、`docs/art_assets/evidence/gs1_ice_v2/`、`docs/art_assets/v2/*`、`docs/v0.3/`、`tools/magic_dsl_v0_3/`、`game/data/magic_v0_3/trials/aim_transfer/*` 保持 **0 触碰**。
- 未执行任何 `Godot --import`，未新增 `.glb/.png` 资源，未执行任何 `git` 写入操作。
