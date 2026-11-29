# F13 分支网络与 F16 刻印

在 Godot 4.5.1 Forward+、Metal、Apple M6 与 Jolt 上完成两段验收。三份配方共用 F13、F16、一个关系脉冲场景和两条公共曲线。原子看台先验合法挂载与中断，大殿再验证实际加载的资源、路由与动作节拍。[第五节契约](../../thin_contract.md) · [Gate 1 记录](../F13_F16_atoms/gate1.json) · [Gate 2 组合审计](f13_f16_composition_audit.json)

## Gate 1 · 原子与跨宿主挂载

F13 主干与 F16 刻印在完全卸下脉冲挂件时均可独立建立。看台分别定格五个 F13 阶段、四个 F16 阶段，并隐藏 F13 载体的底色，单独显示 X 的传输带。F13-03 与 F16-03 两格展示挂件如何读取载体传出的弧长或笔序样本。[F13 与独立脉冲](../F13_F16_atoms/f13_stages.jpg) · [F16 单件](../F13_F16_atoms/f16_stages.jpg)

地面整石面、孤立浮石与墙柱各提供一个合法表面采样位姿。相同的 F16 与 X 场景沿刻纹传到笔序 0.55，三个宿主在笔画外的新增亮点均为 **0 像素**。测量采用 1080p 脉冲开关差分，给笔画边缘预留一个 FXAA 像素。移动石面而未重新采样时，刻印的世界位姿偏移为 0 米。H08-02 当帧清除在途脉冲，失联画面与同帧卸掉挂件的画面逐像素一致。[三宿主挂载对照](../F13_F16_atoms/f13_f16_atom_reuse.jpg)

H06 看台核验了非连通路由、未知边、在途束的后续边失供，以及断边后的旧授权重放。越过建立前沿的断点被裁回最后已达位置。25%、55%、85% 指建立时长的比例，相应可见弧长约为 0.078、0.615、0.890。三组的断前和断边当帧投影区间一致，420 ms 后两侧均已回缩。[中断图板](net_sigil_interrupt_check.png) · [逐阶段状态](interrupt.trace.json)

## Gate 2 · 三份配方的大殿观测

影片均为 1920 × 1080、30 fps，保留引擎混合的立体声音轨。V1、V2、V3 的前摇加源刻印建立分别为 1.24、1.00、1.00 秒。[暗殿关键帧](hall_keyframes.jpg)

| 配方与录像 | 实机观测 | 逐事件与 20 Hz 状态采样 |
| --- | --- | --- |
| [V1 守卫刻文 · 6.30 s](v1_guard.mp4) | 地面逐笔封记进入 72% 储备待发。2.52 s，Jolt 的感应区收到 3.2 kg 石块的 `body_entered`。2.70 s 发出寄托，4.62 s 门楣收到 0.50 份，地面逆序收笔。 | [V1 Trace](v1_guard.trace.json) |
| [V2 性质抽离 · 9.27 s](v2_extract.mp4) | 2.00 s 发出的刻痕以高碑为目的地。2.82 s 更换新束的路线后，首束仍于 4.58 s 抵达高碑。6.15 s 高支断裂，第三束在该边的 `u = 0.334` 撤销。高碑最终收到 0.16 份，门楣收到 0.48 份。 | [V2 Trace](v2_extract.trace.json) |
| [V3 外术抑制 · 10.00 s](v3_suppress.mp4) | 三支同时存在。3.00 s 中支受抑后织纹相位停驻。4.38 s 下支断裂，两次断边输入只产生一次分离反馈。5.50 s 移动原下端宿主，原边端点偏移保持冻结。中支先解抑、后复供，6.90 s 首次重新发束。 | [V3 Trace](v3_suppress.trace.json) |

组合审计把配方的场景与曲线路径逐项对回 Gate 1，并从大殿中的网络、源印、掌印与接收印实例读取实际绑定。常规录像的 20 Hz 采样中，693 个未供能边样本的亮头数均为 0。另对每份配方分别在建立时长 25%、55%、85% 注入 H06 断干与 H08 失联，断点取当时各自已达区间的中点。从交接前后直至配方结束，每个物理帧读取一次材质端点与亮头。18 组的归一化轮廓跳变量、最大回弹反向步长均为 **0**。V1 的常规录像保留实际入区触发，强制打断另行复演。[组合审计与采样值](f13_f16_composition_audit.json) · [大殿打断复演](../../../../game/art_lab/f13_f16/interrupt_probe.gd)

B12 用同一个天文学家骨架演出收掌、持印、交权和复位。待发时实测两腕间距约 0.188 m。掌间小印跟随两腕中点，落印、脉冲和石块感应分别读取自己的输入。古金刻写、细索弹音、断弦及接收回响各有独立音源。[大殿场景](../../../../game/art_lab/f13_f16/hall.tscn) · [JSON 配方](../../../../game/art_lab/f13_f16/recipes)

## 中性台与离线图板

| 图板 | 读取方法 |
| --- | --- |
| [灰模、表现包与笔序](net_sigil_gray_modes.png) | 纵向比较同一构形的灰模、P02 和 P18。横向比较细亮、宽索、刻线。底部五帧来自同一 F16 实例的连续书写。 |
| [25% / 55% / 85% 断边与擦除](net_sigil_interrupt_check.png) | 每一行让两束单向脉冲分处预定断点两侧。左列为断前，中列为断边输入当帧，右列为 420 ms 后。两段暗余线朝起端与已达末端分别收退。F16 在同一已写区间内从给定断点向两端退墨。 |
| [三种表面承载](surface_mounts.png) | 同一刻纹分别贴合水平石板、立壁和圆柱器物，器物格使用离线烘焙的包覆形态键。 |
| [P02 / P18 离线阈值](material_thresholds.png) | 两行分别展示底色、刻痕或丝线、侵蚀、0.56 阈值覆盖。 |
| [F16 离线笔顺自检](stroke_order_check.png) | 按归一化笔顺 15%、35%、55%、75%、100% 截取七笔 Mask。 |

中性台一并核对九个族内片段在三个打断点的状态交接，共 27 组。另测三次在子支仍有在途脉冲时切断主干。图板的断口宽度由原幅渲染像素测量，1.01 s 终帧回到背景色。报告保存了可见像素区间、断后峰值、影片帧数、音量与媒体 SHA-256。[中性台场景](../../../../game/art_lab/f13_f16/bench.tscn) · [中断 Trace](interrupt.trace.json) · [验证报告](validation.json)

## 资产与信号接口

- 内置 ImageGen 生成古金刻蚀、奥术细丝、七笔印记与一张四格概念分镜，原稿和提示词随包留存。三张原稿分别加工为着色或笔顺数据。[古金原稿](../../../../game/assets/vfx_source/F13_branch_net/P02_master.png) · [细丝原稿](../../../../game/assets/vfx_source/F13_branch_net/P18_master.png) · [刻印原稿](../../../../game/assets/vfx_source/F16_sigil/F16_master.png) · [概念分镜](../../../../game/assets/vfx_source/F13_branch_net/ward_sequence.png) · [完整提示词](../../../../game/assets/vfx_source/F13_branch_net/prompts.json)
- F13 有一条入边和三条有独立键的出边。每边 6,720 个三角形，三股编带与金属束箍一次烘焙。GLB 的 `TEXCOORD_1.x` 即 Godot 的 `UV2.x`，沿每边中心脊的累计弧长归一化。三种轮廓共用拓扑，张紧键单独控制弧垂。[F13 场景](../../../../game/art_kit/families/F13_branch_net/F13_branch_net.tscn) · [F13 资产卡与 H06 消息样例](../../../../game/art_kit/families/F13_branch_net/spec.json)
- F16 由原稿连通域和逐行截面生成 4,200 个三角形。线性贴图 R/G/B 分别保存覆盖、全局笔序、倒角权重。GLB 的第二组 UV 同时记录笔序与横向位置。储备由 `fill_bind` 调制已刻区域。自然收笔从当前前沿逆序擦除，失联时则冻结最后合法位姿，从采样断点双端退墨。[F16 场景](../../../../game/art_kit/families/F16_sigil/F16_sigil.tscn) · [F16 资产卡](../../../../game/art_kit/families/F16_sigil/spec.json)
- H06-01 接受资格与供给，H06-02 更新抑制与供给，H06-03 在指定边的局部弧长位置断开。断边后立即撤销相关在途束、停止采样原宿主，拒绝后续重复交权。实验中的性质键、份额、换路和供给取自 JSON 验货信号。石块进入感应区由实际物理解算触发。[只读信号消费者](../../../../game/art_kit/families/F13_branch_net/branch.gd)

两族都以公共 `C_gentle_open` 推进合法前沿，以单调非线性的 `C_path_retract` 收退。脉冲场景取得现有 Blender 网格，在每个实例自己的叠加材质中裁剪已达弧长或已写笔序。公共 X07 连同所需的 dust/grains、D01/D04/S14 和既有三条曲线按 `10f8f5c` 同步。[独立脉冲](../../../../game/art_kit/effects/X_path_pulse/X_path_pulse.tscn) · [公共曲线](../../../../game/art_kit/curves)

## 复验

在仓库根目录运行。现成证据的校验需要 Python 3、NumPy 与 Pillow。

```sh
python3 -B tools/asset_pipeline/build_net_sigil_checks.py
```

本机重录命令使用已有的 Godot 4.5.1 与 FFmpeg。脚本在本证据目录的忽略目录 `build/` 下创建新的工程副本进行导入，先录制并检验 Gate 1，再重录三份大殿配方与九次 60 Hz 打断复演，最后从交付影片解码关键帧。录制器以持续更新的 1080p SubViewport 采集每一帧，窗口被遮挡时也保留动作。图板排版可通过 `NET_FONT`、`NET_SERIF_FONT` 指定中文字体路径。

```sh
python3 -B tools/asset_pipeline/build_net_sigil_evidence.py --capture \
  --godot ../../godot/Godot.app/Contents/MacOS/Godot \
  --ffmpeg ../../art_lab/venv/lib/python3.9/site-packages/imageio_ffmpeg/binaries/ffmpeg-macos-aarch64-v7.1
```

其他机器可通过同一命令的 `--godot`、`--ffmpeg` 传入本机可执行文件。Linux 使用 `--driver vulkan`。直接验看可从隔离工程副本启动 `res://art_lab/f13_f16/bench.tscn` 或 `res://art_lab/f13_f16/hall.tscn`，大殿接受 `-- --recipe=res://art_lab/f13_f16/recipes/v3_suppress.json`。

从原稿重建通道、载体与音色时，可用以下命令创建依赖环境。Blender 使用 4.3.0 Python 模块导出 GLB。

```sh
export UV_CACHE_DIR="$PWD/docs/art_assets/evidence/F13_F16/build/uv-cache"
export UV_PYTHON_INSTALL_DIR="$PWD/docs/art_assets/evidence/F13_F16/build/interpreters"
uv run --no-project --python 3.11 --with numpy --with pillow python -B tools/asset_pipeline/process_f13_channels.py
uv run --no-project --python 3.11 --with numpy --with scipy --with pillow python -B tools/asset_pipeline/process_f16_strokes.py
uv run --no-project --python 3.11 --with bpy==4.3.0 --with numpy==1.26.4 python -B tools/asset_pipeline/build_net_sigil_meshes.py
uv run --no-project --python 3.11 --with numpy python -B tools/asset_pipeline/build_net_sigil_audio.py
```

本轮证据覆盖隔离验货台的渲染、声音、只读关系信号和指定的物理感应。人工审美评议、玩家对抑制与断边的盲辨，以及中端独显的实时帧率和显存预算仍待实测。
