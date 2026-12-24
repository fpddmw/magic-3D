# 火焰运动研究的离线制作源

[原速片与对照结论](../../../docs/art_assets/evidence/flame_studies/README.md) · [F-A 至 F-E 的范围](../../../docs/art_assets/v2/combustion.md#flame-study)

F-A 与 F-B 制作动态参考和信息损失对照。手势、布光与模拟时序留在工具端。F-C 的 `fittings.py` 单独导出静态检视布景。Blender 负责气体、角色、布景和受光，OpenVDB 传递格点，独立的 Metal 核负责离线体积积分与重建。制作机使用 Apple Silicon。缓存、EXR、母片、分镜工程都在仓库忽略的 `.local/pyro_studies/`。单次完整烘焙和出片应预留数十 GB 本机空间。

## 从头生成

在仓库根目录的 zsh 中执行。此处使用 Blender 4.5.3 自带的 OpenVDB Python 绑定，需相同小版本的 CPython。字体由 macOS 提供。现有缓存可直接从对应步骤继续，新的运动版本请换输出目录名。`bake.py` 会拒绝覆盖已有的 `sim.json`。

```sh
M="$PWD/.local/pyro_studies"
S="$PWD/tools/asset_pipeline/fire_studies"
B="$PWD/.local/blender/Blender.app/Contents/MacOS/Blender"
V="$M/python/bin/python3"
mkdir -p "$M"
if [[ ! -x "$V" ]]; then
    uv venv --python 3.11.18 "$M/python"
fi
uv pip install --python "$V" numpy==1.26.4 scipy==1.16.3 opencv-python-headless==4.11.0.86 \
  OpenEXR==3.5.5 pyobjc-framework-Metal==13.1 Pillow==13.0.0 imageio-ffmpeg==0.8.2 av==18.1.1
export PYTHONPATH="$S:$PWD/.local/blender/Blender.app/Contents/Resources/4.5/python/lib/python3.11/site-packages"
export PYTHONDONTWRITEBYTECODE=1
function fire_study_blender() {
    local program="$1"
    shift
    "$B" -b -noaudio --factory-startup --python-exit-code 1 -P "$S/$program.py" -- "$@"
}
```

### 1 · 运动与场地

```sh
fire_study_blender bake hearth --name hearth5
fire_study_blender bake jet --name jet6
fire_study_blender bake breaker --name wave7
fire_study_blender bake vigil --name vigil7
fire_study_blender gallery hearth jet breaker --samples 26
fire_study_blender gallery vigil --samples 24
```

- `bake.py` 保存 `inlets.blend`、`sim.json` 和每步的 `data/fluid_data_*.vdb`。炉火从炭缝送入，喷涌在同一喷口改变速度，横浪沿地面两道错开的窄缝推进。回引是随手势张开的移动供给，输入含位置、速度、宽度、时序和扰动。它不能证明仅靠牵引既有火焰就能得到同样的火势。没有手绘火舌、指定断裂时刻或反向写入世界的动作曲线。
- `gallery.py` 生成布景、基础色和各处局部受光的 Cycles 响应图。`layout.py` 中的镜头和灯位只给展示用。固定布景在每个机位可重复使用。`conductor.py` 读取既有 [人物](../../../game/assets/models/characters/free_hand/mage.glb)，用骨骼动作给回引提供约 1.8 m 的标尺。
- 布景中的地面、木料、人物与喷口属于检视台。喷涌、横浪和回引的底面在模拟时封闭。没有在 Blender 重演游戏燃烧、体表伤害或角色与流体的双向碰撞。不同处理器、线程数、求解器版本下的细涡不要求逐像素一致。

### 2 · 粗数据和角色受光

```sh
clips=(hearth5 jet6 wave7 vigil7)
for clip in "${clips[@]}"; do
    "$V" "$S/pyramid.py" "$clip"
done
"$V" "$S/plates.py" vigil7
fire_study_blender conductor --source vigil7 --samples 48
fire_study_blender conductor --source vigil7/relit --samples 48
```

`pyramid.py` 分别写 `block_4`、`block_8`。每个目录都有 `layout.json` 和每帧一份 `.npz`，单独复制该目录即可用 `LowPlayer` 顺序解码。`plates.py` 为原场与四倍粗场重建分别计算受光。两遍角色渲染共享动作与几何，各自读取 `lighting.npy`。分段制作可以用 `pyramid.py --start/--stop`、`plates.py --end`、`conductor.py --start`，帧号从 1 起算，含首尾。换镜头要重出布景和人物，换受光算法要重新生成两份受光和相应的 EXR。

### 3 · 原速母片和同屏对照

```sh
stills=(hearth5@153 jet6@48 wave7@111 vigil7@232)
windows=(hearth5@153@630,327,95,202 jet6@48@600,346,26,133 wave7@111@435,420,47,154 vigil7@232@930,246,157,264)
"$V" "$S/master.py" "${stills[@]}"
"$V" "$S/master.py" --pair "${stills[@]}"
"$V" "$S/reconstruction_film.py" "${stills[@]}"
"$V" "$S/reconstruction_film.py" --detail "${windows[@]}"
"$V" "$S/reconstruction_film.py" --compact "${windows[@]}"
"$V" "$S/reconstruction_film.py" --pixels "${windows[@]}"
"$V" "$S/reconstruction_film.py" --orbit "${clips[@]}"

"$V" "$S/master.py" --join "${clips[@]}"
"$V" "$S/master.py" --pair --join "${clips[@]}"
"$V" "$S/reconstruction_film.py" --join "${clips[@]}"
for mode in detail compact orbit pixels; do
    "$V" "$S/reconstruction_film.py" --"$mode" --join "${clips[@]}"
done
"$V" "$S/cinema.py" hearth5@153@210 jet6@48@164 wave7@111@206 vigil7@232@176
```

`@` 后是留样帧。局部再指定 1080p 画幅中 640 × 360 窗口的左上角 x、y 和首尾帧。连续重建总从第 1 帧开始，局部只改变观察范围与剪辑。`--pixels` 使用不依赖前帧的单次展开，直接读取指定时段的粗包。中、右两栏共用同一份重建体积，分别按 1920 × 1080 与 960 × 540 对同一视锥积分。低分辨率结果在线性光下双线性放大，再应用同一个颜色变换。下排从三份完整图像中裁出相同区域，不向重建传入裁框。正侧面灰度读的是沿视线积分的火焰标记。`furnace.metal` 中的发光与消光另算。镜面响应、局部伴光、人物与光晕均不进入重建输入。`embers.py` 只给炭床上方的热区提供独立的火星层，带景对照的两侧都关掉它。

`cinema.py` 最后一条命令只做排版，参数分别是源目录、左侧留样帧和 640 × 360 画面中自上往下数的行号（从 0 起）。读取已编码三栏片上排，在各帧同一行取色，按每帧一行向下排列。该图供肉眼追踪运动。误差统计读取编码前的图像，成片亮起和消失的时刻另从编码后的画面复核。

## 数据如何通过 F-B

1. `studio.Bake.read` 在 Blender 米制空间中读取 `flame`、`temperature`、`density` 和 `velocity`。NumPy 数组的前三维是 X、Y、Z，Z 向上。上传为三维纹理后，最快变化的一维是 Z。因此着色器中的位置、漂移与矩按 Z、Y、X 顺序存放。漂移按烘焙时间尺度和轴长折算为每帧占域长的比例。回溯共用一项经验校准，不能当作 Godot 世界速度的单位换算。
2. `recover.metal` 的 `reduce_volume` 在每个粗格内独立统计。边界不足一格补零。头文件中的 `interior` 是六个固定的模拟边界坐标，按 X、Y、Z 给出含下界、不含上界的有效区间。封闭面的边界层在三种解码中都保持为空。它不携带逐帧火焰形状。令 `u` 是以粗格宽为 1、格心为原点的细格中心位置，`F` 是火焰标记。把 `F` 投影到常数、`u`、`u²−均方值` 和三个交叉项。一次项记录偏向，二次项记录展宽和倾斜。加上火焰加权的平均漂移、温度、烟和 `F²` 的均值，每格共 16 个半精度数。

| 包内键 | 前三通道 | 末通道 |
|---|---|---|
| `mean` | 火焰、温度、烟的均值 | 火焰平方的均值 |
| `drift_xx` | 平均漂移 | 第一个对角项 |
| `first_yy` | 火焰一次项 | 第二个对角项 |
| `mixed_zz` | 火焰交叉项 | 第三个对角项 |

3. `predict` 同时给出均值三线性基线和连续重建的初值。只沿当前粗速度回查上一份已重建体积，按当前格内起伏限制其影响。`residual` 检查候选体积投回粗格后还差多少，`correct` 按相邻格平滑插值误差，默认三轮。当前插值范围没有火就不留历史火。这里尚无游戏墙体与遮挡判定。
4. `spatial` 是简化对照。沿用同一组空间系数，一次展开，不读速度、方差和前帧。实际文件仍含全部 16 通道。`comparison.mp4` 对照的是同格距下不同信息量，不能称为等带宽比较。
5. `LowPlayer` 只接收粗包目录，重建期间没有镜头、法术、角色、工坊组号、未来帧或原始细场。`reconstruction_film.py` 在解码之后再读原片作同屏比较。`span.json` 是室内尺度记录，`loss.json` 与 `compact.json` 是曝光后、编码前的图像和帧差读数，均不参与生成。

### 哪些数据能从离散样本取得

粗格内有若干非负权重 `wᵢ` 与格心坐标 `uᵢ`，坐标仍以一格宽为单位。记权重之和为 `W₀`，在选定的可视化尺度下，格均值为 `μ`。以 `wᵢ / W₀` 为权计算中心 `c` 和协方差 `C`。空格直接清零。这样可以得到和 `reduce_volume` 同义的空间投影。

- 一阶矩是 `μ c`，二阶矩是 `μ (C + c cᵀ)`。这一步还不需要生成细体素。
- 每边缩小 `r` 倍时，令 `b = (1 − 1/r²) / 12`。一次系数除以 `b`，交叉系数除以 `b²`。对角项先减去 `μ b`，再乘 `180 / ((1 − 1/r²)(1 − 4/r²))`。前提是把样本看作格内的点。样本本身有宽度时要把各自的内部分布计入 `C`。
- 位置协方差与火焰强度的方差是两个量。中心和展宽不能还原 `mean(F²)`、温度、烟、燃烧前沿或两股相反速度。单次展开可单独检验空间项。只用现有份额和对应的释放去定形、定光仍是待验证方案。不得把 kg、J、W 直接冒充无量纲的 `F`，也不得从重建的亮点倒写世界。

## 工坊反向输入

第 338 和 360 组的原始二进制读数仅留本机 `.local/pyro_studies/godot/`。它们来自无窗口 [PhaseFrontStudio](../../../game/art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn) 的既有步进。先发布上一步，再 `advance()` 一次，读取同一 `bench.air.reaction` 的 `motion_sample()` 与 `sample()`，每组取 [phase_desks.json](../../../game/art_lab/atomic_studio/hydric/phase_desks.json) 给出的完整 `end` 步。当前为 219、282 步，每秒 60 步。新机器需用临时导出器按下述约定重新取得输入，不能用研究片替代。

- 两个流都按步写入小端无符号 32 位字节数和紧随其后的原始字节。`编号.bin` 是每份 8 个 float32，依次为位置三元、余量 J、速度三元和受控标记。`编号.gas` 前 `nx × ny × nz` 个空气格按 X 最快排列，每格 16 个 float32，依次为速度三元、温度、功率密度、烟、汽、阻塞、偏移三元、移动占比、漂移三元、反应读数，尾部其它记录不参与。格式变化时对照 [combustion.hpp](../../../game/world_law/capabilities/quadrature/combustion.hpp)。
- `exchange.py` 将 Godot 的 `(x,y,z)` 映为 `(x,−z,y)`。前三路来自同一份剩余火量，第二路只留重心与平均速度，第三路再留六个位置协方差分量。用对称矩阵平方根展开八个等权积分点，继承同一个均速，不产生新的世界份额。第四路取真实功率密度及发光偏移，单位不同。四路用相同的 1/120 秒曝光近似、三线性投放和 0.32 格宽的高斯核，导出四个 OpenVDB 标量场。J、W 分开定标，整段固定。
- `volume_print.py` 用 Cycles 独立读取代表帧。`relay_film.py` 从同一批场制作原速片，使用共同的可视化映射。这里的标量无法还原原先缺失的焰面、速度分支和燃气微结构。

```sh
"$V" "$S/exchange.py" 338 360
fire_study_blender volume_print 338 112 --width 960 --samples 20
fire_study_blender volume_print 360 111 --width 960 --samples 20
"$V" "$S/relay_film.py"
```

## F-C · 只导出工坊的静态参照物

在上述环境中运行 `fire_study_blender fittings`。复用 `gallery.py` 的造型源，导出空炉、喷口与远处柱廊到 [solids](../../../game/art_lab/atomic_studio/hydric/solids/)。出入口中心为本地原点，沿用米制。重导后保留同名导入设置，核对炉体、喷口的独立碰撞代理与开口。柱廊只作远处参照，未设碰撞。

运行时不读取 Blender 域、体积缓存、灯、角色动作或模拟时间线。火流由[工坊输入](../../../game/README.md#flame-realtime)生成。离线同机位取自 `layout.py` 的 `frame_camera`，对照方法与两种原始读数的区别见[实机对照](../../../docs/art_assets/evidence/flame_realtime/README.md)。
