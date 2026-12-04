# 统一世界基座焊合与「冰系自由组合证真」无头回归证据报告

> **工作区**：`/Users/a17919/Documents/ChatGPT/city-fates-3d`（分支 `feat/world-assembly-0.1 @ f3689fe`，含主控复核修正）  
> **安全边界确认**：零 `git` 写入操作；未触碰 `docs/v0.3/`、`tools/magic_dsl_v0_3/`、`game/data/magic_v0_3/trials/aim_transfer/*`、`game/art_kit/atoms_v2/`、`game/art_lab/atomic_studio/`、`tools/asset_pipeline/ice_v2/` 及 `docs/art_assets/evidence/gs1_ice_v2/`。

---

## 一、六项统一世界基座焊合改造摘要

1. **二维空间子格局部冻水接入 `DAGProcessRunner`**：
   - [courtyard_world_props.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/art_lab/courtyard_slice/courtyard_world_props.gd)：为 `2.8 m × 11.0 m` 中庭水渠 `pool` 启用 `configure_subgrid(8, 28)` + `warmup_subgrid()`（施法期 `0` 节点分配），并安装 `courtyard_shoal`（浅水洼）、`courtyard_wet_stone`（`2 mm` 湿膜）、`courtyard_dry_stone`（`0 mg` 干石板）对照受体。
   - [thermal_operations.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/world_law/runner_ops/thermal_operations.gd) + [phase_change.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/world_law/capabilities/phase_change.gd)：将 `change_phase()` 全面切换为基于 `Phase.apply_thermal_flux(...)` 与 `center/radius` 的局部连续结冰/融化。
2. **双端口破冰 → 真 `medium="ice"` `WorldRecord` 动态碎冰**：
   - [water_pool_proxy.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/world_law/proxies/water_pool_proxy.gd)：`configure()` 挂载 `set_meta("mechanical_support", self)`（支持 `StoneKnight` `CharacterSupport.after_slide` 踩穿薄冰）；新增 `apply_structural_load(...)` 供 `arc_pressure_front` / `radial_pressure_wave` 按局部厚度极限击穿子格；涉水 `character_contact` 按水深脚高区分踩在冰面与踏在水底。
   - [world_contact.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/world_law/capabilities/world_contact.gd) + [world_capabilities.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/world_law/runner_ops/world_capabilities.gd)：区分冻结壳体的 `apply_structural_load` 与未冻结动态碎块的真实冲量受力。
3. **择冰牵引、悬浮/留障与再投射**：
   - [world_ledger.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/world_law/world_ledger.gd) + [dag_process_runner.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/world_law/dag_process_runner.gd) + [pure_gravity_well_proxy.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/world_law/proxies/pure_gravity_well_proxy.gd) + [admitted_spell_session.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/art_lab/admitted_spell_session.gd)：新增可变句柄锚珠 `rebind_knot("held_ice", ...)`、通用输出端口同步与持续通道平滑交接 `release_active_channels`。
   - 新增经 `v0.5` `ClauseLinker` 导出的 3 份准入 DAG：[gather_ice_sustain.json](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/data/magic_v0_5/admitted_dags/gather_ice_sustain.json)、[project_ice_volley.json](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/data/magic_v0_5/admitted_dags/project_ice_volley.json)、[raise_ice_barrier.json](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/data/magic_v0_5/admitted_dags/raise_ice_barrier.json)（与现有 21 份合计 24/24）。
4. **`warm` 通用融冰、岸上湿膜回写与蒸汽光学遮蔽**：
   - [thermal_operations.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/world_law/runner_ops/thermal_operations.gd)：`op.ability == "warm"` 统一覆盖 `thermal`、冰封 `WaterPoolProxy`、离体 `partitioned_section` 碎冰、冻结 `RigidProxy` 冰障及霜面；按潜热 `334_000 μJ/mg` 结算。
   - [water_pool_proxy.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/world_law/proxies/water_pool_proxy.gd)：`_writeback_detached_meltwater()` 将离体碎冰融水按实数 `mg` 回流至水渠或写入地面 `surface.wet_mass_mg` 后回收空壳。
   - [hall_world.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/world_law/hall_world.gd)：新增 `register_steam_occlusion(...)` 与可衰减体积球线段 `sight_transmission` 衰减，并发布 `surface_deposit`（`medium="steam"`）与 `perceptual_channel` 读数。
5. **借水连续立冰障（`solidify` → `RigidProxy`）与涉水结冰缚足（`ice_ankle_pin`）**：
   - [world_capabilities.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/world_law/runner_ops/world_capabilities.gd) + [rigid_proxy.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/world_law/proxies/rigid_proxy.gd)：`solidify` 接入 `RigidProxy` 连续 `advected_gather`（等毫克扣减连通水源、留驻为物理掩体、受超限冲击由 `apply_structural_load` 经 `ShardPartitioner` 拆出真实 `medium="ice"` 碎块）。
   - [water_pool_proxy.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/world_law/proxies/water_pool_proxy.gd)：涉水有水子格（`h_water > 0.015 m`）冻至 `h_ice >= 0.012 m` 时创建随 `h_ice^2` 定阈值的 `WorldLedger.RelationRecord`（`ice_ankle_pin`），避免干石板误缚或 Jolt 误弹射上浮，并于破冰/融穿后自动清除。
6. **`CourtyardSliceStage` 单一不重置中庭与因果证明**：
   - [courtyard_slice_stage.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/art_lab/courtyard_slice/courtyard_slice_stage.gd)：保留 `KEY_1..KEY_8`，在 `KEY_9/0/-/=` 挂载 4 个冰系自由组合热键及 `switch_or_start_spell(...)`，全程严禁重置世界；并于 `_physics_process` 实时同步鼠标地面落点到 `session.aim_node`（确保引导态 `9` / `2` / `0` 随鼠标准星动态重定向）。
   - [water_pool_proxy.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/world_law/proxies/water_pool_proxy.gd) + [form_carrier_pool.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/art_kit/spells/form_carrier_pool.gd) + [spell_readout_presenter.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/art_kit/spells/spell_readout_presenter.gd)：二维子格冻冰池发布 `subgrid_spatial` 与 `locus`，隐藏整池居中的 `IceFloe` 幽灵片（保留 `form_pool.has_sheet_at` 池占用契约），仅在真实子格坐标显示冰片与涟漪效果。
   - [thermal_operations.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/world_law/runner_ops/thermal_operations.gd) + [dsl_spell_adapter.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/art_kit/spells/dsl_spell_adapter.gd) + [spell_readout_bus.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/art_kit/spells/spell_readout_bus.gd)：为 `warm`（`KEY_EQUAL` `thermal_warm_pulse`）接入 `radial_wave` + `surface_deposit`（保留 `position`）零分配蒸汽表现；并使 [verify_orthogonal_atom_reuse.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/art_lab/spell_bench/verify_orthogonal_atom_reuse.gd) 对齐 `f3689fe` 的 G10 规则与 `Thermal.configure`。
   - [test_ice_free_composition_proof.gd](file:///Users/a17919/Documents/ChatGPT/city-fates-3d/game/world_law/tests/test_ice_free_composition_proof.gd)：在**单个永不重置的 `CourtyardSlice.tscn` 实例**内跑通全部 24 项因果、反事实顺序、表现层同步与 `0 mg` 质量守恒断言。

---

## 二、全量无头 Jolt 与蓝图门禁实测结果

### 1. 主证真：冰系自由组合因果与守恒实测（`24/24`）
```sh
./.local/godot/Godot.app/Contents/MacOS/Godot --headless --path game --script res://world_law/tests/test_ice_free_composition_proof.gd
```
实测输出关键指标：
- `ICE_FREE_COMPOSITION_PROOF 24/24 passed`
- `initial_water_mg: 11340966538`, `final_water_mg: 11340966538` → **`water_conservation_error_mg: 0`**, **`lot_balance_error_mg: 0`**
- 局部子格冻结与表现对齐：`south_h_m: 0.016338 m`, `far_north_h_m: 0.0 m`，`subgrid_spatial` 下整池居中片体隐藏且子格片体可见
- 踩冰与气压双端口破冰：`thin_h_m: 0.003187 m`, `shards_after_step: 18`, `shards_after_wave: 24`
- 融冰湿膜、暖波与蒸汽遮蔽：`dry_wet_after_mg: 118033`, `pool_ice_melted_mg: 32771586`, `steam_los_pool: 0.33`, `perc_pkt.transmission: 0.33`, `dep_pkt.medium: "steam"`, `dep_pkt.position: (3.8, -0.033, 9.1)`，`new_expensive_resources_during_cast: 0`
- 借水立障严守等量扣减：`barrier_mg: 300102660`, `barrier_src_deducted_mg: 300102660`
- 涉水缚足与温脉解冻：`wade_cell: (4, 3)`, `wade_h_m: 0.022049 m`, `knight_y: -0.3994 m`（水下踏底），`pinned_disp_m: 0.03897 m` → 解冻后 `free_disp_m: 0.51018 m`

### 2. 既有全量回归与蓝图一致性验收
| 验证脚本 / 命令 | 实测结果 |
|---|---|
| `python3 tools/asset_pipeline/validate_atomic_blueprint_v2.py` | **PASS**（`100` 原子 / `52/52` 词汇 / `47/47` 语料 / `24/24` 准入 DAG / `8/8` 未见用例 / 文档全表同步） |
| `python3 tools/asset_pipeline/audit_slice_imports.py --scope game` | **PASS**（`102/102` VRAM compressed + mipmaps, `0 violations`） |
| `./.local/slice-gate-wave1-v9uuflyk/venv/bin/python3 -B -m unittest discover -s tools/magic_dsl_v0_5` | **PASS**（`38/38`） |
| `./.local/slice-gate-wave1-v9uuflyk/venv/bin/python3 -B -m unittest discover -s tests -p test_magic_v03.py` | **PASS**（`16/16`） |
| `.../Godot --headless --path game --script res://world_law/tests/test_gs1_wl_continuity_and_caps.gd` | `TEST_GS1_WL_CONTINUITY_AND_CAPS 14/14 passed` |
| `.../Godot --headless --path game --script res://art_kit/spells/verify_p0b_t01_t10.gd` | `VERIFY_P0B_T01_T10 17/17 passed`（`new_expensive_resources_during_cast: 0`） |
| `.../Godot --headless --path game --script res://art_kit/spells/verify_readout_pools.gd` | `SPELL_READOUT_POOLS 57/57 passed, new_during_cast=0` |
| `.../Godot --headless --path game --script res://art_lab/spell_bench/verify_orthogonal_atom_reuse.gd` | `ORTHOGONAL ATOM REUSE 66/66 passed, runtime_allocations_during_cast=0` |
| `.../Godot --headless --path game --script res://world_law/tests/v0_5_dag_runner.gd` | `GATE_V0_5_DAG 95/95 passed`（`canonical_dags: 24`, `peak_balance_error_mg: 0`） |
| `.../Godot --headless --path game --script res://art_lab/courtyard_slice/verify_courtyard_slice.gd` | `COURTYARD SLICE 26/26 passed` |
| `.../Godot --headless --path game --script res://art_lab/courtyard_slice/verify_courtyard_v0_4_arsenal.gd` | `COURTYARD ARSENAL v0.5 42/42 passed` |
