# 旧海之下 · 织造与金工工作台

[三件实物对照页](index.html) · [三件同机位修改前后](plates/01-proofs.jpg) · [直接开 Godot](View.command) · [工作台操作手册](../../../../../../../../tools/asset_pipeline/old_sea_world/workbench/README.md#finish) · [上游和许可](sources.md) · [退修记录](../../../../../../v2/rejected_assets_tech_specs.md#os-finish-t0)

三件试样都不读取人物。先从控制网生成可雕工程，再出独立的近远面、材料域、法线和遮罩，最后重开、修改、再次发布。最小恢复单元是每件的压缩包，内有 `source.blend`、工艺数据、MTLX、三档 GLB、线性图、BC7、回到高层点和附着坐标的映射。另存版保留在本机。这里的孔雀石和绞线只用来试工具。

![三件独立试样的初版和另存版](plates/01-proofs.jpg)

[Godot 独立试件台](desk.jpg)

双击 [View.command](View.command)，选 1 布、2 扣、3 四料。命令行同一脚本加 `2 open` 在 Blender 打开扣的可编辑副本。解包前检查压缩包摘要，Godot 再检查运行件摘要。工作台构建不覆盖已存在目录。

左拖旋转，右拖平移，滚轮推近，空格转台。`L` 轮换五组光，`Q` 在近景、远景和高模间循环，`C` 比较 BC7 和 PNG。`1–8` 依次看整件、白泥、撤法线烘回、撤嵌件与织线、仅主体、撤笔触、撤微纹、固有色。`Tab` 换部件，`M` 换料，`X` 显隐，`I` 单看，`H` 隐藏说明，`R` 复位，`Esc` 退出。

## F6–F10 交接

| 试件 | 从哪里来与如何复开 | 同机位与实际观察 |
|---|---|---|
| [甲 · 翻口和织边](packages/fold.tar.xz)　[转台](motion/fold.mp4) | [控制网](../../../../../../../../tools/asset_pipeline/old_sea_world/workbench/finishing/forms/fold.json) 5 级，次褶最大 2.162 mm。原线在两端收针后 296.07 mm。推宽原笼、变化弯曲、增高一笔并换料后 334.84 mm，12 组改成 13 组，实际节距由 24.67 到 25.76 mm。里贴边宽 28.56 到 28.88 mm | [初样](early/fold02.jpg) · [贴边前](frames/fold-no-facing.jpg) / [贴边后](frames/fold-back.jpg) · [斜下](frames/fold-below.jpg) · [成件](frames/fold-front.jpg) / [另存](frames/fold-edit.jpg)。反面断线消失。最窄一褶的绞线投影相挤，侧光仍见转角。顶口和两侧是裁断边 |
| [乙 · 棕榈纹扣](packages/inlay.tar.xz)　[转台](motion/inlay.mp4) | [独立回转剖面与雕纹](../../../../../../../../tools/asset_pipeline/old_sea_world/workbench/finishing/forms/inlay.json)。叶片 4 级，最大 0.842 mm。另开工程，在顶端一叶增加独立高层位移 1.118 mm，局部笔画外最远侧偏差 0.0082 mm 以内。再次调整重复的侧脉，撤一圈珠点并取下嵌石，独立手改仍在 | [初样](early/inlay01.jpg) · [失效](early/buried.jpg) · [源面](frames/inlay-source_detail.jpg) / [减面](frames/inlay-unbaked_detail.jpg) / [烘回](frames/inlay-close.jpg) · [仅底座](frames/inlay-bare.jpg) / [成件](frames/inlay-front.jpg) / [另存](frames/inlay-edit.jpg)。斜看能辨凹脉和镶口，最细刀痕有压缩损失，未加背针 |
| [丙 · 四料同面](packages/swatch.tar.xz)　[转台](motion/swatch.mp4) | [四块同笼同雕面](../../../../../../../../tools/asset_pipeline/old_sea_world/workbench/finishing/forms/swatch.json) 4 级，雕层最大 1.154 mm。初版从左至右为麻、绸、厚毛织、皮。另存版把甲的海松色挪到第一片，交换绸与皮，把毛织换成陶棕 | [源面](frames/swatch-source.jpg) / [成件](frames/swatch-front.jpg) / [另存](frames/swatch-edit.jpg) · [冷光](frames/swatch-cool.jpg) / [掠射](frames/swatch-side.jpg)。绸的亮带最窄，皮面颗粒较圆，毛织扩散，麻保留交织方向。逆光展开时浅色较难分，粗细相近的面料需再做专属标定 |

补看 [外来无 UV 曲环](frames/new-input.jpg)。同一侧栏加入外来 Blender 网格，xatlas 得到 14 岛。第一遍减面动到了切开的 UV 岸，已在[自由件精简](../../../../../../../../tools/asset_pipeline/old_sea_world/workbench/finishing/forge.py#L172)显式锁住接缝。以扣件清单混入四料配方，显示端按 `recipe.json` 摘要拒绝。实机操作中切换了高低级、工艺模式、PNG、换料、独看和复位。三包均解包并核对源件与显示件摘要。

## 范围和开销

Apple M6 / Godot 4.5.1 Forward+ Metal，独立 1920 × 1080 视口，4× MSAA 加 FXAA。各档在预热后测 121 次连续转看，计相邻提交完成信号的墙钟间隔。异步提交会排队，数字不等于 GPU 时间或整关帧时。切换和导入不计入。金属驱动报告不支持采样器 LOD bias，未以偏置强拉清晰度。

| 样件 | 源面 / 近 / 远三角面 | 近档 BC7 含 mip 载入 | 近档中位 / P95 ms | 远档中位 / P95 ms | 分片 95 分位表面差的最大值，近 / 远 mm |
|---|---:|---:|---:|---:|---:|
| [布](frames/fold-distance.jpg) | 593814 / 101892 / 56754 | 11.33 MiB | 2.16 / 9.83 | 1.93 / 5.75 | 0.103 / 0.421 |
| [扣](frames/inlay-distance.jpg) | 846336 / 86986 / 20294 | 11.67 MiB | 1.91 / 4.62 | 1.73 / 5.12 | 0.076 / 0.175 |
| [四料](frames/swatch-distance.jpg) | 196608 / 15840 / 3536 | 12.00 MiB | 2.82 / 3.63 | 2.56 / 4.98 | 0.094 / 0.396 |

点击表中的样件看 18 m、52.5°、30° 视场的原尺寸。整组最慢帧 17.72 ms，出现在布的远档。显存读数随持有的视口资源变化，试件进程各段末读数最高约 345.4 MiB。还没有整关峰值、动态衣装和多角色成本。这里为查工艺保留大量实体线。正式距离扣只占数个像素，适合保留外轮廓和亮点，禁止把整套放大检视网直接铺到人物。

本机 `.local/old_sea_workbench/finishing/` 内保留 `sets/04/fold`、`sets/03/inlay`、`sets/03/swatch`。另存修改记录依次在 `edits/20261224-002744`、`edits/20261224-002353`、`edits/20261224-002429`。后两件的修改从修正坐标后的 02 源面另开，03 固化了自由件接缝保护。早期试件不混用。用户审美判断待看样。
