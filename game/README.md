# Magic 3D · 游戏运行与切片入口说明

使用 **Godot 4.5.1 Forward+（Metal / Vulkan）+ Jolt 3D** 运行本目录下的 `project.godot`。从仓库根目录运行前请先确保资源已完成导入（`godot --headless --path game --import`）。

---

## 一、现行主入口：礼拜堂中庭垂直切片（`CourtyardSlice`）

主场景：`res://art_lab/courtyard_slice/CourtyardSlice.tscn`  
实时调参台：`res://art_lab/asset_viewer/CourtyardWorkbench.tscn`

| 操作 | 按键 | 说明 |
|---|---|---|
| 移动（跟随 2.5D 相机方向） | `W / A / S / D` | 自由走位与绕石障周旋 |
| 翻滚规避 | `Space` | 躲避石甲骑士重斩前摇 |
| 选择并施放预设构筑 | `1 / 2 / 3 / 4` 或 `鼠标右键` | 对准地面碎石、水渠或骑士释放 `F03 / B1 / J08 / T3` |
| 取消当前引导 / 复位房间 | `Esc` / `R` | `Esc` 安全退出持续引导并交还实物；`R` 重置演武场景 |
| 显隐战斗 HUD | `H` | 切换屏幕提示与状态读数 |

- 完整实机穿行流程、空间探针与性能实测记录见 [礼拜堂中庭切片证据](docs/art_assets/evidence/courtyard_slice/README.md)（相对仓库根：`docs/art_assets/evidence/courtyard_slice/README.md`）。

---

## 二、专项验真台（Bench 入口）

- **角色动作与 240 Hz 披风验真台**：`res://art_lab/actor_bench/`（`verify_actor_bench.gd` / `verify_garment.gd`）
- **法术 8 层表现与空间原子台**：`res://art_lab/spell_bench/`（`verify_spell_bench.gd` / `verify_spell_atoms.gd`）
- **非网格固体局部断裂台**：`res://art_lab/wa_s7/bench.tscn`（`verify_wa_s7.gd`）
- **共享世界规律无头回归**：`res://world_law/tests/`（`batch0`, `batch1`, `batch2_thermal`, `batch2_support`, `s7_structural_detachment`, `s11_solid_fracture_rollout`, `gravity_selector_boundaries`, `v0_5_dag_runner`）

---

## 三、历史切片归档（`v0.3` 雨殿与早期 ArtLab）

> 以下为 `v0.3` 雨殿基线保留操作说明；其 `v0.3` 配方与计费表目录保留于 `data/magic_v0_3` 作为冻结基座与兼容性回归使用。

| 操作 | 按键 |
|---|---|
| 移动、转向、格挡 | `WASD`、鼠标、`Shift` |
| 翻滚、近战 | `Space`、鼠标左键 |
| 切换配方 | `Q / E` |
| 进入/释放构筑施法过程 | 按住 / 松开鼠标右键 |
| 在起点石坛恢复魔力 | 结束施法后按 `R` |
| 切断或接回水渠边 | 靠近渠段按 `F` |
| 释放鼠标 | `Esc` |

- 配方、计费表与准入目录：[data/magic_v0_3](data/magic_v0_3) · 验收记录：[雨殿切片](../docs/v0.3/雨殿切片.md)
- 早期 `ArtLab`（在雨殿按 `F8` 进入）按键与历史审阅记录见 [ArtLab 首版天体降临](../docs/art_research/reference_breakdowns/01_celestial_descent.md)。
