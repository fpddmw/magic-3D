# `art_kit` 原子化演出资产总目

[F10 液体交接](../../docs/art_assets/v2/flow_constraints.md) · [逐文件台账](../../docs/art_assets/v2/flow_delivery.csv) · [现场操作](../README.md)

- A/B/C 的同一表面由 [LiquidSkin](A_carriers/water/LiquidSkin.tscn) 读取按份质量与运动重建。灯光响应只采场内已有光源。没有水团专用网格。
- D02 复用 [impact_drops](D_events/D02_water_spray/impact_drops.gd) 和种子网格。D03 的 [WetContact](D_events/D03_surface_film/WetContact.tscn) 只向本地接收材质提交真实膜厚，不产生飞沫。
- E03/E06 的[可选引导库](E_director/channel/mage_channel.tres)沿用原角色骨架。只绑定 F10 石池，旧库与旧皮肤保留。

本页记录文件与接口。实际入口见[清点与取舍](../../docs/art_assets/v2/asset_inventory.md)，工程边界见[总蓝图](../../docs/art_assets/v2/atomic_presentation_blueprint.md)，早期方案见[水冰研究稿](../../docs/art_assets/v2/side_view_water_ice_study.md)。同目录也保留[退回件](../../docs/art_assets/v2/rejected_assets_tech_specs.md)和未验证候选。预览、引用和审美批准分别记账。

## `A_carriers/` — 场域、锋面、流体与宿体载体
- **冰水相变与表面场原子（`A_carriers/ice/`）**
  - `CanalPhaseFieldAtom`（`canal_phase_field_atom.gd`）：渠道水/冰相变场独立原子。暴露 `configure_pool(id, origin_xz, size_xz, surface_y)`、`set_mass_grid(...)`、`set_uniform_preview(...)`、`set_melt_hole(locus_xz, radius_m, glaze_weight)`、`set_load_stress(world_xz, ratio)`、`set_flow_velocity(flow_xz)`、`add_ripple(world_xz, radius_m, strength_m)`、`advance(dt, raw_wind)`、`clear_surface()`。零风零扰动下水面平整如镜，风/热/载重连续驱动波纹、冰层与融洞。
  - `TerrainPhaseOverlayAtom`（`terrain_phase_overlay_atom.gd`）：地面附着与相变覆层独立原子（水沿砖缝镜面蓄积而砖面保留湿润缎光、透底黑曜釉冰含砖缝冻雾气泡、冷靛雪丘与风蚀边界）。暴露 `configure_bounds(rects_xz, base_y)`、`set_support_rects(rects_xz)`、`set_patch_preview(...)`、`apply_dry_frost(...)`、`apply_frost_sublimation(...)`、`paint_wet_water(...)`、`apply_glaze(...)`、`sync_snow_deposit(...)`、`clear_field()`。
  - `A01a_cast_ice_lance_v2.glb`、`A01b_ground_ice_crest_v2.glb` 与 `kit/` 5 件雕塑实体（`kit_spire_primary.glb`、`kit_crest_blade.glb`、`kit_buttress_chunk.glb`、`kit_arc_segment.glb`、`kit_bolus_core.glb`）：其中 `A01a`/`A01b` 经 Blender 细化并重雕冰晶阶状崩面，配合 `B_media/ice/ice_solid_kit.tres` 驱动形态与融雪状态。
- **体积水流与冻结截面（`water_volumetric_stream_v2.gd`）**
  - `WaterVolumetricStreamV2`：承重与落座待验。对齐 `A10` 路径流带母体的动态多股螺旋扭转载体，液态自动构造涡旋抽水颈口、多频行进水涌与甩尾薄鳍主带、随拱顶离心扬起的双股螺旋伴随水丝、波峰甩离飞珠（严格由 CPU 积分 `flow_phase` 驱动，零 `TIME` 假滚动）与尖削鞭梢；凝固态自动褪去伴随水丝并切换为静态非对称锯齿晶脊。暴露 `apply_flow_packet(packet)`、`build_solid_rmf_tube_visual(...)`、`update_segmented_neck_visual(...)`、`set_stream_preview(...)`、`advance_preview_phase(delta_phase)`、`clear_stream()`。
- **宏观锋面与形态载体（纯几何/材质，无内置粒子或私建灯光）**
  - `F03_arc_blade/F03_arc_blade.tscn`（`arc_blade.gd`）：`A03` 气压折射弧刃载体（已接入受光/雾效与分段接口 `apply_segment_states`，**尚留存旧版半透发白外壳感，已列入 [R04](../../docs/art_assets/v2/rejected_assets_tech_specs.md) 待 `GS2` 按无形场本构彻底去塑料感重调**）。
  - `F04_wave/F04_wave.tscn`（`wave.gd`）：`A07` 闭合环形前沿载体（已接入受光与分段接口，**同列入 [R04](../../docs/art_assets/v2/rejected_assets_tech_specs.md) 待 `GS2` 去灰白圆环感重构**）。
  - `F08_open_veil/F08_open_veil.tscn`（`veil.gd`）：`[已退回隔离 · R01]` 旧 `v1.1` 双层三片丝绸浴帘范式废除（未删除原件以供对照），见 [R01](../../docs/art_assets/v2/rejected_assets_tech_specs.md) 待按无形场本构重构为彻底去介质化的单层洁净 `A06` 薄曲面。
  - `F16_sigil/F16_sigil.tscn`（`sigil.gd`）：地面 V 型凿刻古铜镶嵌印记载体，采样宿体石砖法线与砖缝切口（过砖缝自动断开暗凹）、沿笔顺切向映射錾刻浮雕、无充能时靠 PBR 金属与深凿槽成影且零光污染，暴露 `observe(kind, pose)`、`conform(wrap)`、`reserve(fraction)`、`enter(clip, seconds)`、`set_presentation(sigil_color, rim_hdr, motion_signature)`。
- **物理压缩核与透镜（`atoms_v0_4/`）**
  - `compressed_matter_core/CompressedMatterCore.tscn`（`compressed_matter_core.gd`）：致密压缩岩核（常温黑曜玄武岩带 `cleavage_field` 深裂隙 AO 与崩边高光），暴露 `set_compression_state(value)`（含 `compaction_progress`、`radius_m`、`melt_nucleation`、`degenerate_crush`、`redshift_quench`、`horizon_closure`、`temperature_K`、`radiative_power_W`）与 `add_orbit_shards(count, temp_k)`。
  - `optical_field_lens/OpticalFieldLens.tscn`（`optical_field_lens.gd`）：折射场透镜原子。
- **石构建筑宿体与道具（`H01/` & `props/`）**
  - `props/*.tscn`（`plinth`、`cistern`、`cistern_wall`、`j09_bridge_panel`、`j09_bridge_pier`）与 `H01/models/*.glb`（`cornice`、`fluted_drum`、`leaf_capital`、`sill_fragment`、`voussoir`）：全部经 `props_import.gd` 绑定至 `B_media/rock/rock_stylized.tres`，与礼拜堂架构共享明度上限（峰 ≤ `0.315`）。
  - `H01/H01.tscn`（`host.gd`）：可受载宿主容器。

## `B_media/` — 介质着色器、贴图库与可复用材质预设
- **`ice/`**：
  - 核心着色器：`ice_stylized_solid_v2.gdshader`（5 层实体冰/雾凇/融水/积雪着色器，暴露 `porosity_air`、`melt_progress`、`rime_coat_weight`、`load_stress_ratio`、`freeze_front_progress`）、`ice_terrain_phase_v2.gdshader`、`ice_canal_field_v2.gdshader`、`water_ice_stream_phase_v2.gdshader`、`ice_snow_deposit_v2.gdshader`。
  - 可复用 `.tres` 预设：`ice_solid_kit.tres`、`ice_solid_cleaved.tres`、`ice_terrain_phase.tres`、`ice_canal_field.tres`、`water_stream_phase.tres`。
- **`rock/`**：`rock_stone_stylized.gdshader`、`rock_stylized.tres`、`powder_card.tres` 及石材笔触/浮雕贴图。
- **`water/`**：`water_surface.gdshader`、`water_surface_stylized.tres`、`water_emitter_reflection.gd`（真实反射通道）。
- **`thermal/`**：`ThermalBrazier.tscn`（`thermal_brazier.gd`、`brazier_flame.gdshader`、`brazier_coals.gdshader`、`steam_particle.gdshader`、`brazier_smoke.tres`）与通用热感/木燃材质预设（`heat_haze.tres`、`fire_veil.tres`、`burning_wood.tres`）。
- **`fluid_textures/`、`optical/`、`pressure/`、`medium_material_library.gd`**：共享流体翻页纹理（`fluid_*_8x8.png`）与只读 `MediumMaterialLibrary` 查找表。

## `C_dynamics/` — 动态切割、形态曲线与破碎原子
- `MediumFracturePresenter`（`medium_fracture_presenter.gd`）与 `convex_clipper.gd`：只读物理分区网格与断裂呈现。
- `IceKitMeshLibraryV2`（`ice_kit_mesh_library_v2.gd`）：加载 `kit/*.glb` 与 `kit_melt_deltas_v2_3.json`。
- `meshes/C10_ice_cleavage_shards_v2.glb`：高细度阶状贝壳状解理冰晶碎片集（配合 `ice_solid_cleaved.tres`）。
- `curves/*.tres`：标准动态时间曲线（`C01–C05`、`C_condense_lock`、`C_edge_tear`、`C_gentle_open`、`C_ground_surge`、`C_implosion_snap`、`C_path_retract`）。
- `atoms_v0_4/`：`comminution_gravel_stream/`（`[已退回隔离 · R02]` 旧 `SurfaceTool` 代码八面体+三角尖刺待改用 Blender 崩裂岩块重构）、`interphase_byproducts/`（烟尘已接入实景受光）、`irregular_fracture_cavity/`（`cavity.gd`）、`procedural_clipped_shards/`（`clipped_shards.gd`，绑定冷板岩凹凸法线与深寒冰晶清晰度）、`structural_tear_puncture/`（`structural_tear_puncture.gd`）。

## `D_events/` — 独立事件粒子与局部边沿原子
- `D02_water_spray/D02_water_spray.tscn`（`WaterSprayAtom`、`D02_droplet_v2.glb`、`water_spray_atom.gd`、`water_spray.gdshader`）：独立控水/甩珠水花与细水雾原子（`spray_mode`: `0 TangentDroplets` 真 3D Blender 液滴水珠网格 + 速度对齐拉伸 + Fresnel 折射、`1 FineMistVeil` 受光细水雾），暴露 `set_spray_state(mode_idx, level, tangent_vel, spread, emitting_enabled)` 与 `apply_state(emitting_enabled)`，严格遵守无光关灯零像素与零私建光源/声效。
- `D03_lit_vapor_mist/D03_lit_vapor_mist.tscn`（`LitVaporMistAtom`）：受光米氏散射贴地横卷寒雾 / 多斑片雪絮阵列 / 蒸汽云粒子原子（`fx_mode`: `0 ColdMist`, `2 SnowFlake`, `3 VaporCloud`, `4 WindStreamline`），暴露 `set_mist_state(mode_idx, level, ext_alpha, air_porosity, emitting_enabled)` 与 `apply_state(emitting_enabled)`，关灯零像素、零私建光源/声效。
- `D06_ice_flakes/D06_ice_flakes.tscn`（`IceFlakesAtom`）：雕塑碎冰飞溅原子，暴露 `set_flake_state(air_porosity, melt_p, front_prog)`。
- `D08_ice_cavity_rim/D08_ice_cavity_rim.tscn`（`IceCavityRimAtom`）：孔洞冰缘原子，暴露 `set_rim_state(radius, air_porosity, melt_p, front_prog)`。
- `lifecycle_effect_pool.gd`：上述独立 D 层原子与辐射补光的轻量对象池。

## `E_director/`、`architecture/`、`stage/` — 导演灯光、冷板岩架构与只读舞台装配
- `architecture/`：`arch_stone_stylized.gdshader`、`flagstone.tres`、`trim.tres`、`baked_masonry.gd` 与礼拜堂破损架构 `.glb` 资产。
- `E_director/`：`StyleLightRig.tscn`、`StyleCameraRig.tscn`、`courtyard_style_env.tres`、`D01.tscn`、`room_tone.tscn` 及音频总线 `observatory_buses.tres`。
- `stage/`：`SpellStage`（`spell_stage.gd`）、`SpellReadoutBus`（`spell_readout_bus.gd`）、`SpellReadoutPresenter`（`spell_readout_presenter.gd`）、`DslSpellAdapter`（`dsl_spell_adapter.gd`）、`SpellAtomAssets`（`spell_atom_assets.gd`）、`SpellPresentationSpec`（`spell_presentation_spec.gd`）——只读消费物理层回执并将独立状态分派给单一对应原子。

## 检视台与垂直切片入口（`art_lab/`）
- 单原子检视台：[IceAtomStudio.tscn](../art_lab/atomic_studio/IceAtomStudio.tscn)（`SSAO` + 冷暖夜穹 `IBL Sky` + `ReflectionProbe` + 对向暖火反光 + ORM 石板地砖；`1–7` 切换 7 类独立原子检视模式，`[/]` 切换子状态，`V` 切换受光/纯灰白模，`C` 切换近景；Mode 4 实时推进 `A10` 多股水带 `flow_phase` 并支持标准涌流/高速鞭扫/缓聚三档子状态对比液态—半冻—固态冰桥，Mode 7 包含 `D02/D03/D06/D08`）。
- 礼拜堂垂直切片：[CourtyardSlice.tscn](../art_lab/courtyard_slice/CourtyardSlice.tscn)。
