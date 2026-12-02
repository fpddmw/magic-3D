# 产线 D · SpellBench

独立中性台复用产线 E 的 AgX、Fog、Glow 和 `2048 / SOFT_MEDIUM`，使用两具 C3 真实 GLB 角色、与对应的 UAL1 动作库。按 `1–4` 启动四份配方，`Esc` 中断当前表现和仍生效的能力，`R` 重置台架。J08 冻结后可用 WASD 走过冰桥。

## 八层接口

| 层 | 接口与表现 |
|---|---|
| L1 地面 | F16 写入轨迹、同心导线及接收真实表面深度的焦痕、裂纹、霜痕、湿痕与临时本影 |
| L2 时钟 | C3 `HumanoidRigAdapter` 的五个具名节拍 |
| L3 主体 | F03 分段压力刃、原场地石块、F11 冻结面、F01 日蚀 |
| L4 流体 | 四张灰阶图集，统一的深度软化着色器及五种运动签名 |
| L5 粒子 | GPU 火花、尘屑与寒晶 |
| L6 光 | `StyleLightRig.begin_takeover`，结束时复位 |
| L7 镜头 | T2 局部 50 ms 顿帧与取景偏移，T3 平滑升降共享镜头 |
| L8 声音 | `audio_cue(stage, family, position)` 的 `draw`、`impact`、`tail` |

`SpellPresentationSpec` 保存颜色、载体资源、运动、灯光及能力参数。编排器从节拍发出请求，再读已提交的接触与相变回执。台架的能力绑定调用冻结的 `SegmentedFront`、`ConstraintProxy`、`Phase.freeze` 和 `FieldProxy`。F03 的角色命中把一次已消耗的分段容量交给骑士已有冲量入口。B1 释放导引约束后，原 Jolt 刚体及其 lot 继续留场。J08 的同一水 lot 经热汇支付后转相，并由 `WaterPoolProxy` 生成可承载碰撞。T3 的向心冲量、功和反作用都由有限记录结算。

## 原子组合与 DSL v0.3

当前四份配方资源显式声明表现轨和能力步骤。`SpellPalette` 提供七组颜料，`SpellAtomTrack` 为地阵、载体、流体、粒子、灯光、镜头和地面痕迹提供参数。原有台架仍由兼容字段接入冻结的测试场景。`DslSpellAdapter` 可将 v0.3 配方转成多个能力描述，在中庭的一次施法中同时提交承载与热交换。

原子描述符和冻结 JSON 编译检查 **37/37**，既有 `verify_spell_bench.gd` **40/40**。中庭的实机 2×3 拼版覆盖三个 T3 瞄点、干湿相变、远近起石和 DSL 载体。[原子检查](spell_atoms_audit.json) · [实机拼版](../courtyard_slice/courtyard_spatial_atoms_proof.jpg)

## Look-dev 与实机取证

- [F03 银青释放与分段撞击](spell_f03_alignment.jpg)。宽弧身和尾部气雾共用同一份分节存活状态，青碧弧身、窄白青刃口及翼侧飞屑顺着传播方向运动。临时主光照到真实铺装、柱面和骑士。银青锋线在与柱相交的分节处断开，存活翼继续击中骑士并触发 50 ms 局部顿帧。图中是实机标定柱和浅池，布景与签字图的礼拜堂有差异。
- [T3 暗月预兆](spell_t3_alignment.jpg)。地阵在一次深度投影中绘制紫黑盘、宽紫环和细银边。三片厚薄不同的弯曲烟幕向日冕聚拢。肌理由中性 ribbon 体积密度着色，曲线上有 14 粒随流细矿屑。四块原石另由有限向心场驱动，最高抬升 2.43 m。冷银冠沿与外晕包围黑色实体，风格帧和 35° 实拍在上排，下排同时保留 Gate #1 的 31.5°／20.8 m 原相机变换。动画自然结束和中断均复位。
- [B1 提拉与 J08 冻结过程](spell_b1_j08_strips.jpg)。四块原石扩大了代表可见外廓的凸包，质量分别保持 16、18.5、21、23.5 kg。悬起、击中和落回使用相同的刚体和 lot。实测最高升起 1.53 m，发生 4 次柱或角色接触。沙尘贴随运动，地面留下起石裂痕。暖光从原石飞行弧线上方照下，压住了石棱的红通道高光。J08 在真实水位处起晶，低矮切面、折射冰板和贴水冷雾随相变扩展。以完整冰宽为基准，56f 为 55.0%、63f 为 69.3%、71f 为 74.7%、82f 为 87.4%、94f 为 97.1%。冰量 2,341,651,132 mg，法师跨过时记录 172 次承载，撤法后同一冰 lot 保留。
- [灰阶流体原语与实时着色色板](spell_fluid_primitives.jpg)。上排是既有四张无色 Mantaflow 8×8 原图，下排是四种密度在五种运动签名下的 Metal 画面。各拼版保留实机色彩，跨帧局部对照固定裁切窗口。

## 拼版目视复核

逐张检查了以上四张最终拼版。F03 的银青锋核和身后青雾在第 59 帧能分开，柱旁铺装和骑士受光清楚。与左侧签字帧相比，试台里的地阵线更规整，尾流也更收束。T3 的紫环在真实砖缝处断开，前后烟幕有弯折和遮挡，冷银冠沿连续。B1 抛出时能分辨四块原石及其落影。J08 第 56–94 帧的外缘沿水面推进，内侧裂面维持尺度，第 157 帧能看到角色站在同一片冰上。流体拼版可逐行核对四份中性密度与五列着色结果。

## M6 与回归

Apple M6、Godot 4.5.1 Forward+、Metal、原生 1920×1080、2048／SOFT_MEDIUM。Glow、体积雾、逐像素光与真实角色全程参与。每档 120 帧预热、360 帧采样。末次有效取证从 2026-12-01T12:53:49-08:00 至 2026-12-01T13:00:34-08:00，约每 0.5 秒检查建筑台进程，未观察到重叠。

| 配方 | 地面增量 ms | 主体增量 ms | 全开中位 ms | P95 ms | P99 ms | 峰值 MiB |
|---|---:|---:|---:|---:|---:|---:|
| F03 | -0.663 | +0.399 | 9.973 | 29.387 | 96.903 | 321.38 |
| B1 | +0.679 | -0.002 | 10.305 | 69.113 | 127.859 | 333.75 |
| J08 | -0.013 | -0.057 | 9.744 | 51.933 | 108.573 | 327.38 |
| T3 | -0.048 | -0.109 | 9.973 | 64.347 | 162.944 | 341.58 |

最大全开中位 **10.305 ms**，对应 11.5 ms 门限。地面／主体最大差分 **0.679／0.399 ms**，全批峰值显存 **341.58 MiB**。全开 P95 范围 **29.387–69.113 ms**，同轮基础场景 P95 **40.001–99.805 ms**。本批有超过 16.6 ms 的慢帧，尚不能据此认定持续稳帧。表中保留带符号帧时差及全部交错重测。[完整性能记录](spell_bench_perf.json)

F03 第 59 帧的刃口实测线性亮度 **5.893**。固定相机并保留主光，遮掉法术层、两名角色和水面，扫描全部 2,073,600 像素，石建材与背景最高 RGB 通道 **0.645**，Glow 阈值为 1.35。再单独遮盖临时主光，石面／柱身／法师／骑士最大线性亮度差分别为 **0.437／0.175／1.122／0.911**。四份配方分别隔离非魔法表面，最高 RGB 通道为 F03 0.645、B1 0.815、J08 0.197、T3 0.601。帧时采样时卸载 HDR 探针。

SpellBench 无头 **40/40**、Metal **82/82**，含原有检查、冰板实体、三片曲面和三张中间生长帧。Batch 1、Batch 2 thermal 与 support 分别为 **35/35、39/39、70/70**；wa_b1 压力／光学与 wa_b2 冰／核心分别通过 8、6、19、22 项，合计 55/55。全部四张法术纹理显存压缩并生成 mipmap，违规 0。Metal 驱动报告不支持 sampler LOD bias。[验真回执、HDR、资源摘要](spell_bench_audit.json)

## 复现

从仓库根执行。导入与验证使用 `.local/spell_build/project` 中的独立工程。烘焙暂存 OpenVDB，RGB 图集和其生成记录写入产线 D 的纹理目录。

```sh
.local/blender/Blender.app/Contents/MacOS/Blender -b -t 5 --python-exit-code 1 \
  -P tools/asset_pipeline/bake_spell_fluids.py --
sh game/art_lab/spell_bench/stage_spell_project.sh
python3 tools/asset_pipeline/audit_slice_imports.py --scope game/art_kit/spells

.local/godot/Godot.app/Contents/MacOS/Godot --headless --path .local/spell_build/project \
  --fixed-fps 60 --script res://art_lab/spell_bench/verify_spell_bench.gd \
  -- "$PWD/.local/spell_build"

python3 -B game/art_lab/spell_bench/measure_isolated.py

PYTHONDONTWRITEBYTECODE=1 .local/char3d/venv/bin/python game/art_lab/spell_bench/assemble_evidence.py
```

独占测量脚本将本次 JSON 写入 `.local/spell_build/measurements/`。在同一隔离工程复跑下列回归后可核对各自的 JSON 断言。

```sh
godot=.local/godot/Godot.app/Contents/MacOS/Godot
for suite in batch1 batch2_thermal batch2_support; do
  "$godot" --headless --path .local/spell_build/project --fixed-fps 60 --script "res://world_law/tests/${suite}.gd"
done
for entry in wa_b1:pressure wa_b1:optical wa_b2:ice wa_b2:core; do
  "$godot" --headless --path .local/spell_build/project --fixed-fps 60 --quit-after 800     "res://art_lab/${entry%:*}/bench.tscn" -- "--take=${entry#*:}"
done
```

性能采样涵盖基础场景、地面加临时主光、全表现三种状态。差分超过门限或出现明显负漂移时，改变次序再测两轮，保留全部原始记录。保持同配方的相机、场景、Fog、Glow、方向阴影及跟随光，持续激活实时报表所需的流体采样、主体和粒子。每档预热 120 帧并采样 360 个连续真实帧间隔。HDR 探针单独读取后透明阶段的线性缓冲，借助在独立采样时刻遮盖刃面测量锋核贡献，探针在计时前卸载。[Godot 4.5 CompositorEffect](https://docs.godotengine.org/en/4.5/classes/class_compositoreffect.html)

审美验收由用户签字。
