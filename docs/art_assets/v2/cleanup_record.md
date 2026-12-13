# 2026-12-12 清库记录

复核基线 `d82cbb1de583c8062f06ec214f2d192033545034`。清理已经撤下的入口及占位，核对制作脚本去向，恢复视觉参考。游戏运行、法则、审美状态和冻结的配方均保留。

## 完整移存

[观星台旧场景归档](../../../archive/vfx_source/observatory_legacy/README.md) 保存 1 个模型、8 张纹理及 9 份导入设置，共 13,116,895 字节。[清单](../../../archive/vfx_source/observatory_legacy/SHA256SUMS) 逐项列出原路径与 SHA-256。旧入口已撤下，逐一核对当前游戏树内的路径、文件夹名、资源 UID 和拼接加载点。`spell_audio_player.gd` 与 `stems.gd` 仍按名字加载观星台声音，五个 WAV 全部原位保留。移存缩小 Godot 扫描范围，仓库保留完整字节。

## 撤掉空占位

下列文件均为模式 `100644`、长度 0、Git 对象 `e69de29bb2d1d6434b8b29ae775ad8c2e48c5391`。逐项比对基线原件后移除。角色、音频和模型已有实际目录，旧纹理移存，场景与着色器已随资产就近组织。没有删除场景或着色器内容。需要恢复时，在这些相对路径创建同名空文件即为原件。

- `game/assets/animations/.gitkeep`
- `game/assets/audio/.gitkeep`
- `game/assets/models/.gitkeep`
- `game/assets/textures/.gitkeep`
- `game/scenes/characters/.gitkeep`
- `game/scenes/magic/.gitkeep`
- `game/scenes/world/.gitkeep`
- `game/shaders/.gitkeep`

## 原位保护

[R01–R04](rejected_assets_tech_specs.md) 保持原位隔离，现有依赖照旧。未引用名单只用于复查，旧图板只作原机位参考。未跟踪的 `aim_transfer` 三件试验和诗性语言草稿、`archive/pre-v0.3`、`.local` 工具链与历史工作区、Godot 缓存均原样保留。

## 找回的视觉依据

从 `cfea51e981ec8d3c08cf5c5b48ac16c56cdb8e88` 取回视觉规范明确引用的[四张中庭原图](../../../archive/vfx_source/courtyard_style_frames/README.md)。以原始 Git blob 逐张比对。静帧、弧刃与预兆图留作原机位的美术参照。历史签字不覆盖当前资产，也不延伸到横版。

## 生产工具去向

这些路径以仓库根目录为起点。脚本位于 [tools/asset_pipeline](../../../tools/asset_pipeline) 与 [tools/art_assets](../../../tools/art_assets)。现役输出会覆盖同名文件，清点期间只在临时目录试烘。再次生产前先确认要修改的单件。

| 生产入口 | 整理后的写入位置与保护 |
|---|---|
| `ice_v2/build_ice_v2_meshes.py` | 默认 A01a、A01b 归 A，C10 归 C，D06、D08 归 D。现役清单写入 `game/art_kit/A_carriers/ice`。只有显式选择 A04、A05 才重建旧研究件，单独写入 `.local/legacy_art/serac`。允许混选，分别维护清单 |
| `ice_v2/render_ice_v2_clay_board.py` | 从 A、C、D 读实际母件，`--step1-serac` 只看本地旧研究件。新草图默认落在 `.local/ice_boards` |
| `ice_v2/build_ice_kit_v2_3.py`、`build_ice_v2_textures.py`、`build_ice_snow_rime_textures_v2_5.py` | 冰母件和融蚀数据归 `A_carriers/ice/kit`，纹理归 `B_media/ice/textures`。只在缺少导入设置时创建初始文件，保留已有 UID 和人工设置。导入规范另由 `enforce_ice_v2_imports.py` 维护 |
| `build_atoms_v0_4.py` | 玄武岩母体及劈裂场与破片库分别写入 `A_carriers/atoms_v0_4` 和 `C_dynamics/atoms_v0_4` |
| `bake_spell_fluids.py`、`bake_thermal_mantaflow.py` | 离线图集分到 `B_media/fluid_textures`、`B_media/thermal/textures`。热流烘焙记录进 `.local/thermal_bake` |
| `build_architecture_kit.py` | 建筑件仍归 `game/art_kit/architecture`。旧 KitBench 布局、光照贴图与证据留在 `.local/arch_build`。完整旧验收依赖本地留存的 KitBench，无法从当前受控树独立复原 |
| `build_stylized_media.py` | 旧岩石与冰的联合试制落在 `.local/legacy_art/media`。旧证据分支还依赖已退役的专项场景和脚本，不作当前验收命令 |
| `build_h01_hosts.py`、`build_ld_props.py` | 旧 H01 生成 11 件，现用目录仅 5 件。旧宿主与石作试制都改到 `.local/legacy_art`。仓库缺少 `pilot_glb` 和 `build_b1_chunks` 等历史依赖，保留成品，不声称能完整重建 |
| `tailor.py`、`bake.py` | 旧角色和纹理试制去 `.local/observatory_rebuild`。`bake.py` 仍写五条现役 WAV。试烘只重建了七张纹理，`dark_sky.jpg` 必须从原档恢复 |

已在临时目录试跑观星台、旧材质、冰件默认与研究输出、霜纹、雪粒、玄武岩和破片生成。建筑隔离导入也已跑通，旧布局留在临时烘焙工程。试烘只验证目录与保护行为。未重跑全套 Cycles、Mantaflow、旧专项验收和原生画面签字。现有资料与源文件之间缺失的历史工具不借此恢复为现役入口。

## 2026-12-13 里程碑收口、视频剥离与复用清点

1. **Git 体积收口**：`.gitignore` 新增 `docs/art_assets/evidence/**/*.mp4`，将 `docs/art_assets/evidence/` 下 17 个未跟踪录屏（253.6 MB）保留在本地磁盘但不纳入 Git 版本库；移除空目录 `docs/art_assets/evidence/vespers`。
2. **保留为现役基座**：
   - 连续液体与分散液体本构栈：`fluid_constitution.gd`、`water_motion.tres`、`fluid_motion.gd`、`liquid_parcels.gd`、`dispersed_liquid.gd`、`liquid_coalescence.gd`、`flow_admission.gd`、`flow_operations.gd`、`liquid_occupancy.glsl`、`liquid_skin.gd`、`B_media/droplets/`、`B_media/optical/`。
   - 3D 废城建筑与角色资产：`game/art_kit/architecture/belfry/`、`game/art_kit/architecture/valley/`、`game/art_kit/A_carriers/props/vespers/`、`game/assets/models/characters/free_hand/`。
   - 连续液体语义条款与检视场：`game/data/magic_v0_5/flow/`（17 条条款、11 份 DAG）、`tools/magic_dsl_v0_5/flow.py`、F10 过肩检视场（`ContinuityStudio.tscn`、`CisternStudy.tscn`、`OutletStudy.tscn`、`PrecipitationStudy.tscn`）、静态对比图/CSV 证据，以及 `archive/vfx_source/{observatory_legacy,courtyard_style_frames,river_prototypes}/`。
3. **冻结隔离待迁移（防断链，禁止继续扩产）**：
   - `sluice/` 横版河渠与水车研究（`SluiceStudy` / `MillStudy` / `RiverStudy`、`open_water_reach.gd`、`shallow_reach.gd`、`paddle_load.gd`、`spherical_immersion.gd`、`axle_contact.gd`）：已确定 3D 第三人称自由视角方向后冻结演进；其中建筑 GLB 与 `river_paint.gdshaderinc` 可跨场景复用。
   - F9 旧球体工坊（`HydricStudio.tscn`、`cohesive_volume.gd`、`A_carriers/hydric/Globe.tscn`）：已由 R05 退回隔离；同目录 `shelf.glb`、`terrace.gd` 仍由 F10 复用。
   - 旧版 1D 体积流与介质查表（`water_volumetric_stream_v2.gd`、`advected_gather_stream.gd`、`medium_material_library.gd`）：仍被 `CourtyardSlice`、`IceAtomStudio`、`hall_world.gd`、`thermal_operations.gd` 引用，待主场景切到统一基座后集中替换退役。
4. **相变与介质复用定位**：
   - 相变：`phase_change.gd`（含通用 `convert_share`）、`thermal_exchange.gd`、`snow_field.gd`、`water_pool_proxy.gd` 与 `B_media/ice/`、`A_carriers/ice/` 可直接复用；新质团水尚缺「空间冷热采样 → 扣减 parcel → `convert_share` 潜热结算 → 交接 `RigidProxy`/静态冰壳」桥接层。
   - 介质层：`medium_physics_registry.gd`（物理常量与断裂律，待剥离 `presentation_pack`）与 `fluid_constitution.gd`（纯数值流变 `.tres`）可复用；`B_media/medium_material_library.gd` 仅作旧场景过渡纹理库，不再作为正交介质层主干。
5. **受保护未跟踪项**：`game/data/magic_v0_3/trials/aim_transfer/{admitted,provenance,record}.json` 保持未跟踪原样，严禁暂存或改动。
