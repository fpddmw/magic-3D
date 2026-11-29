# Gate 1 · 大殿材质特写验货台

**技术门禁通过，视觉评审待签。** 基线为 `6138755`。四张 1920 × 1080 图板取自 Apple M6 上的 Godot 4.5.1 Metal Forward+。16 个镜位共采集 34 张原生 1080p 证据帧，包含同机位开关与重复曝光。图板仅做裁切、等比缩放、拼版和加字，未调色。各曝光的 PNG 哈希、机位、取样区、JPG 哈希及逐项测试结果见[机读审计](ld_gate1_audit.json)。

## 四张图怎么读

| 图板 | 实机观察与复核 |
| --- | --- |
| [冰体表面与断面](ld_01_ice_closeup.jpg) | 直径 0.96 m 的冰球上可辨冷色冰体、霜斑与暖色反射。F03 宽弧刃透出石面，切口使用独立劈裂材质。厚板正面在原厚度与 0.075 m 光程参数对照中的平均 RGB 为 (34.0, 74.4, 112.4) 与 (53.6, 72.7, 97.3)，厚板的红光衰减更强。只将切线射线位移归零，裂纹与气泡两层的合成画面平均变化 2.05/255。两层分别取自光学图 B、R 通道。冰球关闭殿内探针的平均变化为 4.50/255。 |
| [水槽、倒影与水帘](ld_02_water_closeup.jpg) | 水线 0.560 m，槽底 0.155 m。图中“探针开启／关闭”取自同一片水面。水内 86,829 像素的平均绝对通道差为 11.41/255，同状态复拍为 0.00000/255。96.1% 的像素至少一个色道变化超过 3/255。岸边湿带投影宽度上限 0.15 m，关闭湿带后全幅有 2.21% 的像素超过相同阈值。单独关掉槽底焦散项，水下采样区平均变化 0.39/255，弱于柱廊与暖光倒影。水帘以生产用折射薄片从石唇接入池面，右下角浅洼可沿地砖看清水迹边缘。 |
| [火幕、三态木梁与蒸汽](ld_03_fire_steam_wood.jpg) | 水平及斜挂 F08 各有 36 个随载体变形的挂点。两姿态的火舌都向世界 +Y 生长。关灯／开灯时，邻近石墩测点由 (115.0, 115.1, 117.3) 变为 (254.9, 237.5, 190.0)，亮部红色道接近饱和。三根实木网格依次显示湿木、干木和炭裂明火。蒸汽底部由 (39.8, 40.2, 51.6) 变为 (70.9, 48.2, 53.9)。火焰与蒸汽分别使用 4 × 4 序列图，蒸汽的立体感来自密度与受光梯度。 |
| [石作、角色尺度与桥面湿膜](ld_04_rock_dry_wet_hall.jpg) | 天文学家站在 J09 桥面上，可与旁边槽壁及柱基比较尺度。下排为同一网格同一时刻的材质切换，石缝位置一致。干面与湿膜测区平均 RGB 分别为 (65.2, 63.1, 71.5) 和 (57.6, 49.8, 51.9)，湿区压暗，火盆高光的小测区则由 (61.6, 61.3, 69.7) 升至 (150.2, 113.3, 85.3)。原始花岗岩和新断面 ORM 遮蔽通道的范围分别为 72–255、75–255。 |

以上读数均为输出图像的 8 位 RGB。平均差是逐像素、逐色道的绝对差。试片厚度是几何尺寸及材质光程参数。火幕、梁、汽云均用三线提供的美术接口摆位。该台展示材质响应，热量守恒与点燃时序由原回归覆盖。

## 导入、来源与回归

- **导入**　先按引擎常规流程统一导入，再移开三线 58 个已生成缓存产物，执行编辑器导入，58 个全部重建。120 个原生资源逐项加载，场景逐个实例化。两步均为 0 错误。两个 `lookdev_*` 母版目录按资产方的 `.gdignore` 保持离线，原图单独解码验哈希。Metal 实拍报告一条采样器 LOD bias 不受支持的驱动警告。
- **来源**　29 张主介质及石作图达标，其中 26 张为 1024²，3 张 CC0 石材摄影图为 2048²。核对了 14 张原始母版的 SHA-256，从母版重算冰、石、水的 19 张图及热介质的 9 张图，逐像素一致。F08 的两张 1024² 载体控制图另列。两张 512² 接触焦痕贴花、六张 256–512 的 Batch 2 历史图也在清单中，后者仍有霜线与灼痕的辅助引用。
- **光照**　两枚盒投影探针采集柱廊、石作和火盆。四组镜头逐帧观察到的魔法暖光峰值为 1 盏，建筑火盆另计 14 盏。生产灯额脚本实测七个候选光源同时竞争，最多四盏发光，释放名额后候补灯接替。热视觉专项 15 项全部通过。
- **回归**　`hall_v03` 30/30、`batch0` 65/65、`batch1` 35/35、`batch2_support` 70/70、`batch2_thermal` 39/39、封存 `python_v03` 32/32，合计 271/271。Python 套件取自发布提交 `1a303ae4f1411018cf9be864f5b1a4870889b74c`。相对基线扫描 `game/world_law/`，已跟踪与新增文件改动均为 0。
- **拼装适配**　两处旧大殿调用方接到新版 `stage.moon` 接口。J09 保留按米平铺的石纹 UV，只在传入局部 XZ 范围时用独立坐标投影湿膜遮罩。Gate 2 的大殿图板与录像留在原封存版本，等待本轮人工评审。

## 复验

在仓库根目录执行。图板脚本默认使用 macOS 的黑体与宋体。其他系统可用 `LD_FONT`、`LD_TITLE_FONT` 指向中文字体。交互验货时左右方向键切换镜位。

```sh
export GODOT="$PWD/.local/godot/Godot.app/Contents/MacOS/Godot"
work="$PWD/.local/ld-gate1"
mkdir -p "$work/frames" "$work/published"

"$GODOT" --headless --editor --path game --import
python3 tools/asset_pipeline/ld_gate1_import.py
uv run --no-project --python 3.12 --with pillow --with numpy python -B \
  tools/asset_pipeline/process_ld_ice_rock_water.py --check > "$work/ice-rock-water.log" 2>&1
uv run --no-project --python 3.11 --with bpy==4.5.3 --with manifold3d --with scipy \
  python -B tools/asset_pipeline/build_ld_props.py --verify-only > "$work/props.log" 2>&1
"$GODOT" --headless --render-thread separate --path game --fixed-fps 30 \
  --script res://assets/vfx_source/lookdev_thermal_wood/review_thermal.gd > "$work/thermal-checks.log" 2>&1

for suite in batch0 batch1 batch2_support batch2_thermal; do
  "$GODOT" --headless --path game --fixed-fps 60 --quit-after 1400 \
    --script "res://world_law/tests/$suite.gd" > "$work/$suite.log" 2>&1 || exit 1
done
uv run --no-project --python 3.12 --with jsonschema==4.26.0 python -m tools.magic_dsl_v0_3.engine_check \
  "$GODOT" --output "$work/hall.json" > "$work/hall.log" 2>&1
git archive 1a303ae4f1411018cf9be864f5b1a4870889b74c -- tests tools/magic_dsl_v0_3 \
  game/data/magic_v0_3 docs/v0.3.1/column_field_observations.json | tar -xf - -C "$work/published"
(cd "$work/published" && uv run --no-project --python 3.12 --with jsonschema==4.26.0 \
  python -m unittest discover -s tests -v > "$work/python.log" 2>&1)

"$GODOT" --path game --rendering-driver metal --resolution 1920x1080 --fixed-fps 30 \
  --quit-after 1100 res://art_lab/lookdev/MaterialStudio.tscn -- \
  "--ld-out=$work/frames" > "$work/studio.log" 2>&1
uv run --no-project --python 3.12 --with pillow --with numpy python -B \
  tools/asset_pipeline/ld_gate1_evidence.py
```
