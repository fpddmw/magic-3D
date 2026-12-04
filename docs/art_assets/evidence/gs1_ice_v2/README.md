# GS1 寒冰 v2（`GS1_ice`）常识连续演化、三源真实水波、实时自然碎裂与全实操工坊验收档案

- **工程基线**：`feat/world-assembly-0.1 @ 8d90b47`（单工作区严格并发隔离，仅写入 `game/art_kit/atoms_v2/ice/`、`game/art_lab/atomic_studio/`、`tools/asset_pipeline/ice_v2/`、`docs/art_assets/evidence/gs1_ice_v2/`）
- **覆盖原子**：`atom.A01.a`（离手凝铸冰矛/飞刃 + 霜丝尾流 + 低空掠水首波）· `atom.A01.b`（贴地生根破土冰脊 + 浅滩抽水向心波）· `atom.A13`（贴地与水渠表层水冰质量场 & 2D 阻尼浅水波动场）· `atom.B01`（深海青吸收核 × 1-seg 锐利切棱光学-物理同源表现包）· `atom.C01`（晶体连续凝结与斜刺生长）· `atom.C09`（刚体脱控交还世界）· `atom.C10`（64 槽环形复用 `ArrayMesh` 实时随机应力面真碎裂 + 落水浮沉同心波与顺风漂移）· `atom.C20`（水域与湿层六角枝晶连续冻结推进）· `atom.C24`（承载临界应力响应）· `atom.C34.c`（蓄势后拉与松手自动高速投射）· `atom.D06`（微缩三维冰晶细屑与刮擦/碎裂/落水声）· `atom.D08`（实时残缺断桩新鲜切面 & 不规则锯齿星裂破洞冰缘）· `atom.D11`（星裂尖角辐射细冰裂纹）· `atom.E13`（同源风场相位积分：水波毛细碎浪 + 迎风石岸风影静水带 + 浮冰漂流 + 法师 240Hz 弹簧骨披风）
- **当前双轨状态**：技术、物理因果、全链路鼠标键盘实操回归与 Apple M6 1080p Metal 性能门禁全部实机通过，提交用户（美术总监）进行 `Gate A / L4` 审美签字。

---

## 一、核心物理与常识铁律核验（含三源真实水波与玩家全实操控制）

| 序号 | 严禁红线 / 用户实测反馈项 | 本轮 GS1 v2 实现与实机证据核验 |
|---|---|---|
| **1** | **流体表面波纹三源因果律（严禁 `TIME * const` 假水波滚动）** | `grep -n "TIME" game/art_kit/atoms_v2/ice/shaders/ice_canal_field_v2.gdshader` **结果为空（0 匹配）**。新增 `32×96 RGBA8` 实时 2D 阻尼浅水波动解算器（`wave_field_tex`）+ CPU 连续积分 `E13` 风相与流速相：① **零风零扰动时 100% 恢复如镜静水**（`wave_peak_eta_mm == 0.0`）；② **水深决定波速**（干石与 `≤2mm` 湿膜波速恒为 `0`，绝不乱晃假水波）；③ **四壁石岸 Neumann 全反射 + `≥2.5cm` 实冰盖边缘 `η=0` 阻截反射**；④ **迎风石岸内侧 `0.35–0.46m` 风影遮蔽静水带 + 法师 240Hz 披风同源受风摆动**；⑤ 打通角色涉水 Kelvin 尾迹、重甲踩穿/右键重击扩圈水波、`C10` 碎冰落水浮沉同心波与顺风漂移、`A01.b` 抽水吸聚波、低空 `A01.a` 冰矛掠水首波与 `F` 键气压阵风五大物理入口。 |
| **2** | **彻底解决“没办法控制”：完整玩家移动与 3D 鼠标指哪打哪** | ① 开启 `mage.player_controlled = true` 并关闭 `mage.set_process_unhandled_input(false)` 防右键抢占，所有 HUD `Button` 强制 `FOCUS_NONE` 杜绝吞空格/键盘；② `PASSIVE_FROST_AURA` 默认由玩家亲自 `WASD` 走过干地/湿膜/浅洼/水渠触发无 `cast_id` 结冰；③ 实时 3D 鼠标射线瞄准 + `CursorAimRing`（纯截图自动隐藏）+ 光标水深/冰厚/承重实时探针；④ **左键按住对准星抽热/破土/凝矛（模式 ③ 松开左键瞬间自动向准星 `23.5 m/s` 高速飞射）**，**右键指哪切哪/指哪击水（直接实切点击处 `A01.b` 晶柱或击水生波/破薄冰，`Shift+右键` 轻敲）**，配齐 `K` 派骑士、`F` 吹阵风、`R` 断蓝坠矛、滚轮缩放、中键/`QE` 环绕平移与 `C` 复位镜头。 |
| **3** | **100% 实时随机应力切面自然碎裂（64 槽环形 `ArrayMesh` 复用）** | `IceNaturalCleaverV2` 预热 64 槽碎块环与 32 槽残桩环（`clear_surfaces()` 循环复用，零 RID 泄漏）：`A01.b` 支持任意点多次连续劈出截然不同 `Surface 1` 斜断口残桩 + 互补真碎冰；`A01.a` 沿三道随机斜冲击面切成 4–5 段长短断矛；水渠薄冰生成 7–9 条不等角锯齿星裂破洞 + 同厚凸楔形浮冰片。 |
| **4** | **五接口无 `cast_id` 全源复用 & 液水存量硬封顶（`0 mg` 误差）** | `[主动施法]`、`[被动寒霜光环 (cast_id="")]`、`[全局反常严寒气候 (cast_id="")]` 共驱同一套 `C20 + B01`；干石 `0.00 mm`、`2 mm` 湿膜硬封顶 `2.18 mm`、`3 cm` 浅洼硬封顶 `3.27 cm`、`11 m` 深水渠 `29.5 / 29.5 m²` 全池封满，整场质量守恒误差恒为 **`0 mg`**。 |

---

## 二、一键启动 `IceAtomStudio.tscn` 与实操快捷键速查

```sh
# 1. 一键打开交互式 GS1 寒冰 v2 原子工坊（1920x1080 原生 Metal）
./.local/godot/Godot.app/Contents/MacOS/Godot --path game --rendering-driver metal --windowed --resolution 1920x1080 res://art_lab/atomic_studio/IceAtomStudio.tscn

# 2. 无头资产导入、零 TIME 静态检查与全库贴图压缩/Mipmap 合规门禁核验（0 违规）
grep -n "TIME" game/art_kit/atoms_v2/ice/shaders/ice_canal_field_v2.gdshader || true
./.local/godot/Godot.app/Contents/MacOS/Godot --headless --path game --import
python3 tools/asset_pipeline/audit_slice_imports.py --scope game

# 3. 复现全套 1080p Metal 实机抓拍（01a..06 共 7 张证据板）、交互控制自测与 M6 60 FPS 性能压测
./.local/godot/Godot.app/Contents/MacOS/Godot --path game --rendering-driver metal --windowed --resolution 1920x1080 --disable-vsync --max-fps 0 --script res://art_lab/atomic_studio/capture_ice_v2_metal.gd -- --out=/Users/a17919/Documents/ChatGPT/city-fates-3d/docs/art_assets/evidence/gs1_ice_v2
./.local/blender/Blender.app/Contents/MacOS/Blender --background --python tools/asset_pipeline/ice_v2/assemble_ice_v2_evidence_boards.py
```

### 工坊实操控制速查
- **`WASD` / `Space`**：控制法师全场自由移动涉水（激起真实 Kelvin 尾迹，涉入深水渠后向岸行走自动迈上石阶）与翻滚闪避。
- **`鼠标左键按住 / 松开`**：
  - 模式 ① 水渠场：围绕 3D 准星持续抽热推进六角枝晶；松手即时停长留存。
  - 模式 ② `A01.b` 破土冰脊：在法师身前朝准星扎根破土（按距离自动抽浅滩或水渠活水，水干停高）；松手即刻截断稳立为实体掩体；再次按住可在新位置重凝或续长。
  - 模式 ③ `A01.a` 空中冰矛：杖端连续凝矛并实时对准准星；**松开左键瞬间自动向准星以 `23.5 m/s` 高速投射**（掠过开阔水面自动激起低空压水首波）。
- **`鼠标右键点击`（`Shift + 右键` 为轻敲测试 `G03/C24`）**：
  - 指向 `A01.b` 冰脊：直接在鼠标三维命中点执行实时随机应力面真劈裂（生成 `Surface 1` 斜残桩 + 互补真碎冰迸飞，落入水渠自动溅起水波并随风漂浮）。
  - 指向水渠冰面 / 开阔水面 / `3cm` 浅洼：施加 `3600 N` 垂向重击（薄冰当场星裂穿洞，开阔水面激发扩圈重力水波并在四壁石岸反射、在实冰边受阻停波）。
- **`1 / 2 / 3`**：快速切换三大现象模式；**`K`**：派 `220 kg` 石甲骑士在鼠标当前 `Z` 坐标横渡水渠；**`F`**：从法师向准星吹出 `E13` 气压阵风；**`R`**：凝矛期间测试 `C09` 断蓝坠地；**`滚轮 / 中键拖拽 / Q E / C`**：缩放（`6–24 m`）、旋转/平移镜头及一键复位 `52.5°` 标准机位。

---

## 三、Apple M6 原生 1920×1080 Forward+ Metal 实测性能与交互回归（`perf_metrics_m6_metal.json`）

- **测试设备与管线**：`Apple M6 (Apple9)` · Godot `4.5.1-stable` · `Forward+` (`metal`) · 原生 `1920×1080` · `VSync Disabled` · 显存峰值 **`314.5 MiB`**（`≤ 600 MiB`）· 贴图合规 `102/102`（`violations=0`）
- **自动化交互与三源水波回归（`passes_all_interactive_checks: true`）**：
  - `mage_player_controlled = true` · `mage_unhandled_input_disabled = true` · `all_hud_buttons_focus_none = true`
  - `zero_wind_mirror_flat = true`（`0 m/s` 静风无扰动波高与斜率恒为 `0.00`）
  - `mage_moved_dist_m = 2.03 m` & `wading_wave_peak_eta_mm = 52.30 mm`（`WASD` 涉水移动与尾迹验证通过）
  - `cloak_wind_force_at_8mps = 1.25`（`E13` 风场同步驱动法师 240Hz 披风弹簧骨验证通过）
  - `rmb_water_wave_peak_eta_mm = 68.00 mm` · `rmb_crest_cleave_count = 1` · `lmb_release_auto_launches_lance = true`
- **实时三维网格自然劈裂单次 CPU 耗时（64 槽环形复用，上限 `≤ 1.50 ms`）**：
  - `A01.b` 点1 **`1.024 ms`** · `A01.b` 点2 **`0.737 ms`** · `A01.a` 断矛 **`0.727 ms`** · 水渠星裂+浮冰楔总计 **`0.941 ms`**（全部 `≤ 1.50 ms` PASS）

| 实机压测场景（含实时浅水水波解算、风场、HUD、角色骨骼与 Jolt 物理） | Median 帧时 (`≤14.7ms`) | P95 帧时 (`≤16.6ms`) | Max 帧时 | 中位 FPS | 守恒误差 |
|---|---:|---:|---:|---:|---:|
| `mode0_canal_active_freeze`（水渠抽热推进 + `7m/s` 劲风 + 浅水冲击波） | **`8.626 ms`** | **`11.107 ms`** | `12.885 ms` | `115.93 FPS` | **`0 mg`** |
| `mode0_climate_full_seal_no_cast_id`（无 `cast_id` 严寒气候满池封冻） | **`8.695 ms`** | **`14.127 ms`** | `15.776 ms` | `115.02 FPS` | **`0 mg`** |
| `mode1_a01b_crest_erupt_and_c10`（`A01.b` 抽水破土 + 实时真劈裂迸溅） | **`7.968 ms`** | **`10.142 ms`** | `11.897 ms` | `125.51 FPS` | **`0 mg`** |
| `mode2_a01a_lance_launch_and_c10`（`A01.a` 凝矛高速射碎 + 掠水联动） | **`8.050 ms`** | **`10.789 ms`** | `11.338 ms` | `124.22 FPS` | **`0 mg`** |

---

## 四、多模态实机证据图板索引（`docs/art_assets/evidence/gs1_ice_v2/`）

1. **`06_water_wave_coupling_proof.png`（本轮专项：同机位 1080p Metal 三源真实水波 2×2 四格对照证明）**：
   - 左上（图格 1）：`0 m/s` 静风零扰动 -> `50 cm` 深水渠与 `3 cm` 浅水洼完全平整如暗青镜面（`2 mm` 湿膜仅湿润反光零假晃动）；
   - 右上（图格 2）：`8.8 m/s` 横渠劲风 -> 水面顺风铺展自然碎浪波列 + 迎风西岸内侧 `~0.42 m` 平静暗色风影遮蔽带 + 法师披风同向受风；
   - 左下（图格 3）：重甲踩穿薄冰与坠水冲击 -> 开阔水面清晰同心扩圈重力水波、东西石岸真实反射波、遇南侧实冰盖边缘受阻停波（`η = 0`）及 `C10` 浮冰漂流；
   - 右下（图格 4）：低空 `A01.a` 冰矛高速掠水激起长串压水首波 + 法师涉足 `3 cm` 浅水洼激起 V 形 Kelvin 尾迹。
2. **`05_natural_fracture_closeup_proof.png`（100% 实时随机应力切面自然碎裂六宫格近景证明）**
3. **`01a_compare_target_vs_metal_canal.png` & `01b_compare_target_vs_metal_crest_lance.png`（同机位概念靶图 vs 1080p Metal 对比板）**
4. **`02_quad_lit_gray_noglow_clay.png`（彩光 / 全去色灰度 / 关 Glow / 纯白模四联盲测板）**
5. **`03_canal_continuous_and_bearing_seq.png` & `04_crest_and_lance_sequences.png`（水渠封池承重反事实与冰脊/冰矛演化六联板）**
6. **`studio_ui_live_overview.png`（含风场控制行、光标实时探针与双行实操指南的工坊总览图）**
