# 旧海造型工作台 · F4–F5 衣发动力学

已有纸样、成形面和绑定角色时，从同一份 F3 另存几套材料和挂法。先在 Blender 确认承力位置，再在 Godot 动作台换风、切动作、松手及检查里外层。更换造型只在输入清单和资产上操作。

[工作台](../README.md#dynamics) · [无身份试件与成本](../../../../../docs/art_assets/evidence/old_sea/world/workbench/tailoring/dynamics/README.md) · [开源原件与改写范围](../../../../../docs/art_assets/evidence/old_sea/world/workbench/tailoring/dynamics/sources.md) · [运行时](../../../../../game/art_lab/old_sea/motion/dynamics/) · [人物独立入口](../../c2/wardrobe/refit/README.md)

## 先用一套可拆装的试件

从仓库根目录执行。已实际使用 macOS、Apple 芯片、Clang C++17、Godot 4.5.1、Blender 4.5 和工作台 Python 3.11。Python 侧用 NumPy 2.4.6、SciPy 1.17.1 和 trimesh 5.2.2。`PANEL_PYTHON`、`BLENDER`、`GODOT_BIN` 可换本机路径。构建原生库需要目标引擎和 C++ 编译器，普通回看无需联网。`dynamics sources` 单独取得并校验研究原件，核对 [upstream.lock](upstream.lock) 和 [许可](notices/)。

```zsh
wb=tools/asset_pipeline/old_sea_world/workbench/studio.command
samples=docs/art_assets/evidence/old_sea/world/workbench/tailoring/dynamics
mkdir -p .local/old_sea_workbench/dynamics
trial=$(mktemp -d "$PWD/.local/old_sea_workbench/dynamics/study.XXXXXXXX")
tar -xJf "$samples/cases.tar.xz" -C "$trial"
"$wb" dynamics build
"$wb" dynamics fit "$trial/split-u.json" "$trial/fit"
"$wb" motion "$trial/fit"
"$wb" dynamics open "$trial/fit"
```

换成 `bias-q`、`sleeve-u`、`cord-fit`、`low-rod` 或 `long-rod` 时另给空的新路径。`elastic` 为 `split-u` 的材料对照，保持相同纸样和挂点，只改变细褶压缩柔度。`motion` 接受并排的两个包。`Y` 依次施加世界正 X、负 X 和静风，`K` 切换空气，`N` 撤回或恢复层间接触，`B` 比较原始绑定。带释放挂点的包可用 `P` 逐一松手，`Shift+P` 重新挂好并放回初态。关接触后允许自由穿过，重新开启不会自动解开已经打好的结。换片或重新放置可以重新观察。

## 在既有面板编辑

1. 从已发布的 F3 工作区进入，或用 `dynamics open` 打开试穿。在 Blender 三维视图侧栏选择「旧海 → F4–F5 · 受力面与试穿」。旧工作区有 S4 时沿用它。独立包从发布时留存的造型面、支撑和引导线开始。
2. 分别显示造型、受力网和引导线。点裁片进入编辑模式，橙点为已选挂点。调整选择后用「固定所选」或「松开所选」。在右侧改主挂点、面密度、织物厚度、经纬和斜向刚度、抗弯、褶量、压缩、摩擦与风阻。逐片改材质只为所选片另存参数。同一组挂点重复标记保留已有约束顺序。
3. 用「另存受力网、材料和试穿包」。在 `.local/old_sea_workbench/dynamics/edits/` 的新目录留下 `edit.blend`、清单和 `fit/`。可在通用动作台播放或与上版对照。人物的美术灯光与局部图集由独立看样入口装入。
4. 需要改变剪裁、网格、开口或静止轮廓时回 F1–F3 再发布，重新核对挂点和显示映射。工作台拒绝拿改过位置或拓扑的旧支撑覆盖纸样。改变支撑间距也要重选按点登记的固定端和缝。

## 换成新资产

`dynamics prepare F3目录 新清单.json --spacing 0.034` 适合已有 `fit-N.npz` 的工作台试件。较复杂的工作区以一份 `schema=1` 的清单引用 F2 与 F3。路径相对清单解析。发布顺序见 [publish.py](publish.py)。

| 交接 | 用途 |
|---|---|
| `source`、可选 `fitting_basis` | 不含新驱动的 `old-sea/movement-1`。核对 GLB 摘要、原骨、必需片与每片关联的显示面。可选字段指定源文件里的逆装配变换表。无表用原骨架，多个表须明示。与当前播放的动作无关 |
| `sheets`、`materials` | 每片引用 `key`、`paper`、`material`、`spacing`、`attach`。可给 `formed`、`register`、`detail` 和 `developed`。按原纸样的经纬和松量形成质量、边长与弯曲。挂点来自纸样、`paint` 蒙版以及 `holds` 的覆盖。完全自由的片需明示 `loose` |
| `assembly`、`seams`、`withdraw` | `stack` 只在装配时分开已知上下层，不进入运行时。`seams` 连接一对裁片的真实点。`withdraw` 让指定片及其支撑一起退出本次发布，保留源件。单纯隐藏显示面仍有接触 |
| `releases`、`obstacles`、`mounts` | 可释放的固定关系，运动边界的两端、半径和摩擦，刚性附件的实际安装基准。端点随相应骨的完整变换移动。没有按速度变化的隐形支架 |
| `fibres`、`accessories` | 附件独立 GLB、根、原曲线和连通岛。可从发卷分出有自己质量和抗弯的支束，保留母束接点。分支或独立根的选择属于造型数据 |
| `solver` | SI 单位，Y 向上。`hz` 控制最大物理步长，`passes` 是每小步约束轮数，`margin` 扩张候选接触查找范围。接触厚度、褶面和摩擦分别来自材料和几何 |

## 运行与可继承范围

- [fabric.py](fabric.py) 将材料面、缝合邻接、局部法向余量、线束、刚性边界、有效质量与固定端编入 `dynamics.f32`。默认沿用 4407，区分材料芯、能承重的褶高和未受压的完整褶高。早期 4403–4406 用于回读试件。Godot 读取 `extra.dynamics` 后由一个实例推进衣发，旧 F4 支撑从新包中撤去。原显示包仍走原入口。
- 在 `solver` 里指定 `preserve_layers` 为 `true` 时输出 4408。运动边界先处理局部挤压，再求新交叉区域的共同位移与转动，避免最后单点投影挤穿相邻层。已经相穿的初态、完全夹死和钉住的交叉仍须回版。`contact_shells` 可引用拟合坐标下的边界三角，单位为米，字段为 `path`（NPZ 中 `xyz / triangles / anchors`）、`thickness`、`friction`，以 `with` 列出跟随撤件的支承片。边界没有显示面或第二套动画。首次读取 4408 需重建本机库。
- 同一个边界若跨关节，可另给 `bones / local / weight`。各行是骨名、相应的拟合点和非负贡献。加权后必须归一并恢复 `xyz`。发布器会使用 4409，将关节贡献写在文件末尾，使用现有采样时钟。支持面没有额外动画，不能恢复未写入的动态修形，所以还要留压缩余量。
- [surface.py](surface.py) 对应纸样顶点和简化三角面。[arrange.py](arrange.py) 只在初穿配准。显示三角的插值位置与离面细节分开，局部转动只转残差。GLB 的支撑逆绑定矩阵也是映射的一部分，不能直接把原始 POSITION 当成成形网格。`reference.npz` 保存中性造型与引导线，`supports.npz` 和 `binding.json` 可查对应关系。
- [contact.cpp](native/contact.cpp) 在点面、边边和活动障碍接触后，检查刚发生的独立面交叉。按局部相连区域估计这一个小步的共同运动。障碍直径比三角形的边短时，还要用上一时刻最近的几何特征约束单元内部，防止细杆从三点间穿过。运动停止或接触解除后没有残留的跟随关系。
- 查询和求解分开。macOS 上由系统调度队列并发查活动障碍、点面候选和边对，各自只写自己区间的临时量。先按点序合并并确定接触方向，再并发查边，按边序合并，最后顺序改动共享位置和速度。没有对应调度库时保留同序串行路径。并发区间数只影响工作分配。跨平台和跨编译器不承诺浮点结果相同。
- [solver.cpp](native/solver.cpp) 在受力点之后计算细褶压实程度。读取模式 `1` 取位置，`2` 取未压缩映射，`4` 取速度，`8` 加入褶高系数并补偿映射原点。引擎用 `2 | 8`，先读每个支撑的平移和转动，再读各支撑的比例。缩放中心位于材料三角形上的插值位置，不改动受力点。细褶卸压后按材料和点质量恢复。
- [guides.py](guides.py) 和 [tuft.py](tuft.py) 处理曲线、主束与散丝。原生核接收无名称的数组。只有固定端、移动障碍和根部进入姿态包。自由区持续保留位置、速度、局部弯扭与有效接触历史。换气流、改镜头、逐件隐藏均不重置求解。
- 同一束里有多道交叠的显示细丝时，在 `fibres` 内给主线和细丝设相同的正整数 `bundle`，仅细丝用 `loose: true`。同束内细丝可相互滑开，主线之间、异束、衣片、运动边界照常接触。`tether_slack` 为非负数时，独立悬挂的曲线像裁片一样受原弧长加余量限制，未拉直时不沿弦线牵引。该限制是单向力学约束，强挤压下仍可能局部伸长。组别要求 `preserve_layers`，发布为 4410，并对短障碍的两端和导段中部做接触。原先的包按既有逻辑读，首次制作请运行 `studio.command dynamics build`。
- [原生库](native/) 由本机 Godot 导出的接口头构建，工作台与引擎共用 `.local/old_sea_workbench/dynamics/platform`。相同环境下可对比 `build.json`、`binding.json` 和输出文件摘要。改引擎或架构后重建再验。原生库、Blender 编辑器和实时接触行为不能跟着单个 GLB 自动迁移。
- 本阶段接受外部提供的重力、地面、均匀风及空间局部风。人和杖提供运动边界，不接受布反作用。未对接世界物质、魔法、通用关卡地形或完整空气求解。多层深度穿入、极端扭转、已经打结、没有体积的单面穿戴与超大范围仍需另验。

### 带关节修形的支承与松线袢

使用原骨骼之外的形态通道时，配方用 `shape_rest` 保持制版值与顺序。4411 包把当前值和制版值的差送给同一时间步的边界与挂点。局部细分仍在同一片衣料上分配质量与显示权重。用 `stays` 声明挂点，用接缝的 `thread` 与 `length` 表达两片间最大松长，松弛时不拉近。旧包沿用各自格式，不为动作或影片选择支承。见 [整装试穿](../../c2/wardrobe/sculpt/README.md)。
