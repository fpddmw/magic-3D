# 统一世界基座焊合与「冰系自由组合证真」施工单

> **背景与纪律**：停止新建工坊与 `GS2–GS4` 扩建，彻底拆除独立工坊影子物理，将冰系全部因果能力焊合回唯一正式世界舞台（`HallWorld + WorldLedger + WaterPoolProxy + RigidProxy + DAGProcessRunner + AdmittedSpellSession + SpellStage + CourtyardSliceStage`）。  
> **安全边界**：严禁修改 `docs/v0.3/`、`tools/magic_dsl_v0_3/` 与 `game/data/magic_v0_3/trials/aim_transfer/*`；先写简明计划并立即 `exit_plan_mode`，交由执行器完成改码与回归。

---

## 六项焊合断点与验收要求

### 1. 二维空间子格局部冻水接入 `DAGProcessRunner`
- **目标文件**：`game/art_lab/courtyard_slice/courtyard_world_props.gd`、`game/world_law/runner_ops/thermal_operations.gd`
- **修改内容**：
  - 在 `courtyard_world_props.gd` 为 `2.8 m × 11.0 m` 中庭水渠 `pool` 启用 `configure_subgrid(8, 28)` + `warmup_subgrid()`（施法期 `0` 节点分配），并补充浅滩/地面湿膜受体以验证原地存量封顶；
  - 在 `thermal_operations.gd` 的 `change_phase()` 中废除旧的整池标量 `Phase.freeze / Phase.melt` 调用，改为调用 `Phase.apply_thermal_flux(state.flow, record.world_id, account_id, operation, -allotment if freezing else allotment, center, radius, ops.runner.readout_bus, ...)`，使 `freeze_water_surface.json` 按准星 `center` 与半径连续局部结冰、`h_ice(x,z)` 随持续抽热增厚并在松手瞬间停在实有质量。

### 2. 骑士踩冰与气压波破冰双端口 → 真 `medium="ice"` `WorldRecord` 碎冰
- **目标文件**：`game/world_law/proxies/water_pool_proxy.gd`、`game/runtime/courtyard_actors/stone_knight.gd`（如尚未调用 `CharacterSupport.after_slide`）
- **修改内容**：
  - 在 `WaterPoolProxy.configure()` 挂载 `set_meta("mechanical_support", self)`，保证 `CharacterSupport.after_slide` 踩踏薄冰时正确触发 `character_contact` → `_settle_subgrid_breakthrough`；
  - 在 `WaterPoolProxy` 实现 `apply_structural_load(force_vec: Vector3, mode: String, radius: float, source: String, point: Vector3) -> Dictionary`，让 `arc_pressure_front.json` / `radial_pressure_wave.json` 冲击冰面超越局部厚度极限时当场击穿子格，并在 `WorldLedger` 分账生成 `world_body` 组、可自由受力的真 `RigidBody3D` 碎冰（`freeze = false`、`medium_profile = "ice"`）。

### 3. 择冰牵引、悬浮/留障、随意再投射（解耦自动连发与静态石头）
- **目标文件**：`game/data/magic_v0_5/admitted_dags/`（新增纯正准入 DAG JSON）、`game/art_lab/admitted_spell_session.gd` / `game/world_law/dag_process_runner.gd`（仅当 `held_ice` 句柄更新需要通用端口同步时微调）
- **修改内容**：
  - 新增通过 `admitted_graph.gd` 严格校验的新增 DAG（严禁引擎名字分支特判）：
    - `gather_ice_sustain.json`：`sustained_channel`，通过 `get_ice`（`media: ["ice"]`, `radius_m: 4.5`）抓取现场真实碎冰维持在 `@aim` / 身前悬浮，并将控制句柄写入活跃 `Knot`（如 `held_ice`）；**松手即经 `C09` 交还世界物理坠落留作实体路障**；现场无冰时干净报 `"empty_selection"` 拒止（绝不凭空刷假冰）；
    - `project_ice_volley.json`：读取 `held_ice` 句柄或就近 `get_ice` 真碎冰朝 `@aim` 定向高速投射，真实碰撞击退/打断 `StoneKnight`（亦兼容直接搭配已有 `guided_ice_volley.json`）。

### 4. `warm` 通用加热融冰、岸上湿膜回写与蒸汽光学遮蔽
- **目标文件**：`game/world_law/runner_ops/thermal_operations.gd`、`game/world_law/proxies/water_pool_proxy.gd`
- **修改内容**：
  - 在 `thermal_operations.gd` 让 `op.ability == "warm"`（如 `thermal_warm_pulse.json` / `arc_heat_front.json`）同等地结算带木石的 `thermal`、带冰的 `WaterPoolProxy`（`total_ice_mg() > 0`）与 `partitioned_section` 离体碎冰刚体，统一通过 `Phase.apply_thermal_flux` 按潜热 `334_000 μJ/mg` 减薄融化并降低残余承载极限；
  - 岸上离体碎冰融尽后将液水 `mg` 回写到接触地面 `surface.wet_mass_mg`（水渠内则回流归槽）后安全销毁空壳，保持 `0 mg` 总账本守恒误差；
  - 当融冰/炙烤产生剧烈蒸发相变时，向 `HallWorld.optical` 注册可衰减白气遮蔽区（降低 `sight_transmission`）并发布蒸汽读数（`D09`）。

### 5. 借水连续立冰障（`solidify` → `RigidProxy`）与涉水结冰缚足（`RelationRecord`）
- **目标文件**：`game/world_law/runner_ops/world_capabilities.gd`、`game/world_law/proxies/water_pool_proxy.gd`、`game/world_law/proxies/rigid_proxy.gd`、`game/data/magic_v0_5/admitted_dags/raise_ice_barrier.json`
- **修改内容**：
  - 在 `world_capabilities.gd` 将 `op.ability == "solidify"`（针对 `Body` 主体）对接 `RigidProxy` 连续成立事务（`advected_gather` 等毫克扣减连通 `WaterPoolProxy` 液水，水尽或遇顶板阻挡即停；停手后作为实体冰障留驻，后续承受重击则经 `ShardPartitioner` 拆成 `medium="ice"` 真碎块并可被另一发气压波轰向敌人）；
  - 在 `WaterPoolProxy` 冻结过程中，若活跃 `CharacterBody3D` 正浸没立于有水子格（`h_water > 0.015 m`）且结成足够厚度（`h_ice >= 0.012 m`），自动为其建立/刷新随 `h_ice^2` 定阈值的 `WorldLedger.RelationRecord`（`ice_ankle_pin`）牵制抗拔力与 `move` 阻滞；干石板无水时 `pin` 恒不成立；薄冰被挣断/气压破冰或被 `warm` 融穿后约束自动解除。

### 6. `CourtyardSliceStage` 单一不重置中庭接入与无头因果证明
- **目标文件**：`game/art_lab/courtyard_slice/courtyard_slice_stage.gd`、`game/world_law/tests/test_ice_free_composition_proof.gd`、`docs/art_assets/evidence/ice_free_composition/README.md`
- **修改内容**：
  - 让 `CourtyardSliceStage` 直接搭载最新热键配方与 `WaterPoolProxy` / `RigidProxy` / `SpellStage` 只读视觉绑定（严禁切换技能时重置世界）；
  - 新建无头 Jolt 实测脚本 `test_ice_free_composition_proof.gd`，在**同一个永不重置的中庭实例**内验证：
    1. 玩家自主局域冻渠 → 骑士踩穿/气压震碎生出真碎冰 → `gather_ice_sustain` 抓起悬浮再自主投射 / 改选松手落地作障碍；
    2. 同批残冰与未破冰桥被 `thermal_warm_pulse` 融回液水、湿膜并触发 `HallWorld.optical` 视线衰减；
    3. 变更施法顺序（无冰先抓必拒止；干地无水冻不出缚足与冰障；借水 `solidify` 立盾受击拆片后借气压波反轰骑士）；
    4. 涉水骑士被局部冻水成冰缚足，以及整条连环过程 **`0 mg` 水冰总质量守恒误差**；
  - 同时确认原有 `test_gs1_wl_continuity_and_caps.gd`（14/14）、`verify_p0b_t01_t10.gd`（17/17）与 `validate_atomic_blueprint_v2.py` 全绿。
