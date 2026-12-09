# 火、蒸汽、木梁与热源照明

`WA-LD-L3-FireSteamWoodMedia` 以 `6138755` 为基线。五张 1254 × 1254 PNG 是内置 ImageGen 的原始输出。每张的提示词、尺寸和 SHA-256 在 [prompts.json](prompts.json)。本目录的 `.gdignore` 将母版与验收截图留在源资产侧。

## 接入

| 对象 | 入口与生命周期 |
| --- | --- |
| F08 火幕 | 沿用 `set_medium_visual(load("res://art_kit/B_media/thermal/fire_veil.tres"))`。每种幕形有 36 个从原幕面取样的火舌根，继承五组形变、承重下垂及局部位移。宽度面向相机，火舌高度沿世界 +Y。收幕和换介质会释放主灯。 |
| F01 火核 | 实例化 `res://art_kit/B_media/thermal/thermal_core.tscn`。此场景继承原 F01，启动为 P12，内核与外层碎壳均取玄岩裂隙母版。它复用 F01 的 `FissureLight`、压力与消隐曲线。 |
| 可提供宿主网格的木梁 | 将 `ember_ignite.tscn` 挂在梁的起火处。调用 `bind_wood(mesh, local_ignition_x)`，其中第二项是梁长方向以中心为零的比例，范围 −0.5 到 0.5。以 `set_wood_state(wetness, char_fraction, burning)` 传入三个 0 到 1 的外观读数。比如湿木为 (1, 0, 0)，干木为 (0, 0, 0)，焦木的余烬与明火可以退去而保留炭层。脱离宿主时恢复原材质。 |
| 只提供着火接触点的事件 | 原 `ember_ignite.tscn` 路径直接工作。渐长的贴花把焦炭和窄红缝投在现有梁面上，粒子与暖光从该处升起。 |
| 蒸发事件 | 原 `steam_evaporate.tscn` 路径直接工作。粒龄驱动 16 帧体积翻卷，闪蒸与主烟柱使用同一组密度和梯度贴图。最长一支结束后释放整棵节点。 |

三个挂点使用 `#ff7a2a`、无阴影和每个 `World3D` 最多四盏可见热源主灯。幕、核、梁的衰减半径分别为 4.2、5.2、3.7 米。候补灯每 0.25 秒尝试接替空位。

**Gate 对接点**　基线的 J04 直接实例化 F01，S4/J04 的演示调用方还会额外创建一盏灯。串行集成时，J04 选用上述火核场景，S4/J04 移除各自手工追加的那盏灯。需要在点火前显示木料状态时，在已有木梁上挂一次效果，将宿主网格和热湿读数传入；点燃回执继续驱动同一个效果。集成改动属于演示调用方。

## 派生与复核

在仓库根执行 `python3 -B tools/asset_pipeline/process_ld_thermal_wood.py` 可重建运行纹理与两种火幕挂点网格。脚本先核对母版哈希。火焰图集 RG 存覆盖度和热度，蒸汽图集 RG 存两轴梯度、B 存受光密度。PBR 图的 RG 存法线分量，木料的 B 存粗糙度，焦木与玄岩的 A 存从母版红缝提取的发光掩码。贴图导入预设保留零发光区域的 RGB 数据。

[实机截图](review/) 取自 Godot 4.5.1、Apple M6、Metal Forward+ 的独立样例，分辨率 800 × 520。木梁和石台分别使用仓库的 H01 scarf_beam 和 sill_fragment。horizontal 与 tilted 为两种幕面姿态，wood 从左至右为湿、干、炭化起火。steam 与 steam_cool 是相同粒子时刻的开灯与关灯对照，lit 与 unlit 为同一地面测点。haze 是折射材质的编译与显示样例。

[复核脚本](review_thermal.gd) 覆盖幕面形变、换材与收束、粒子结束、木料的连续读数、斜梁火星方向、重复绑定和灯额让位。并行通道通过内存解码 PNG 与 GLB 运行了这些场景。串行 Gate 完成正常导入后，可以从仓库根使用下列命令复跑。首条只检查逻辑，第二条更新截图。

```sh
godot --headless --path game --fixed-fps 30 --script res://assets/vfx_source/lookdev_thermal_wood/review_thermal.gd
godot --path game --rendering-method forward_plus --resolution 800x520 --fixed-fps 30 --script res://assets/vfx_source/lookdev_thermal_wood/review_thermal.gd
```

本次 [Metal 检查日志](review/metal_checks.txt) 记录了 15 项通过。在 8 位输出截图中，地面区域 `[384,299)–[416,331)` 的平均 RGB 从关灯时的 (50, 62, 82) 变为开灯时的 (213, 128, 92)。云团区域 `[344,175)–[459,231)` 从 (114, 132, 158) 变为 (212, 161, 161)。坐标原点在截图左上。

完整大殿在游戏曝光设置下的 Bloom、1080p 帧时、整场显存及人工审美评议由 Gate 留证。
