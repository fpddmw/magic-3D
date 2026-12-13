# 钟楼水口 · 从一股水到一段能承重的冰

> 早期封闭水箱版本。回放中的停供由操作者给出，不足以判断连续来水如何封口。当前请先看[明渠实验](river_study.md)。检视台的 `F8` 现已指向新样场，以下独立启动命令仍可复核旧版。

2026-12-12 · 横版 2.5D 工程样场，待人审。 [研究目标](side_view_water_ice_study.md) · [施工计划](execution_roadmap.md) · [返工记录](rejected_assets_tech_specs.md)

**这轮最有用的观察在撤岸时。** 铜球滚到右岸，右岸移开，原来稳住的冰向下倾倒，左端受冲击断裂。单独取消冷却，水就流走。将同样的冷量集中到左侧或右侧，结壳的位置也随之改变。用这几处差异判断复用程度。

![同一横版镜头下的引水、结壳、落球与失支](../evidence/sluice/comparison.jpg)

## 怎么看，怎么改

从仓库根目录运行 Godot 4.5.1。首次导入按[游戏说明](../../../game/README.md)执行。主场景保留礼拜堂。

```sh
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot
"$GODOT" --path game res://art_lab/atomic_studio/sluice/SluiceStudy.tscn
```

进入[样场](../../../game/art_lab/atomic_studio/sluice/SluiceStudy.tscn)按 `P` 回放。按 `R` 清空现场重来。`H` 切换提示。独立运行时 `F8` 可返回单件检视。

| 要试的事 | 输入 | 观察点 |
| --- | --- | --- |
| 只引水 | 空格开始，流头到拱顶时按 `D` | 入口断开，余水继续流向目标。没有冰或碰撞面。 |
| 只冻半程 | 水头到拱顶时再按空格悬停，按住 `F` | 支撑不足，冻成的半段会掉落。 |
| 把冬天移到另一岸 | 水流抵达后按空格悬停，鼠标左键按住流柱上的某一点。重置，换到另一侧。 | 霜边先出现在实际受冷处。未全冻的柱体仍由外力约束。 |
| 试两端落座 | 引水约三秒，按住 `F`，一秒后再按空格停流，继续施冷到落稳。在拱顶略右按 `B` | 在指针横坐标上方投放 8 kg 空心铜球。观察接触、滚动与落点。 |
| 拿走一端 | 成冰后按 `X` 移开右岸 | Jolt 重算接触，水口、石台、碰撞与灯一起移动。再次按下收回。 |
| 改跨度 | 先按 `X`，等右岸移动，再引水 | 第一次取水时确定目标位置。已经发出的水不会因移岸被强行拉长。 |
| 在半空留个缺口 | 移远右岸，空格引水约 1.2 秒，按 `D` 让余水走约 0.8 秒。空格再引水约 1 秒，再按一次悬停，按住 `F`。 | [同机位看两段冰](../evidence/sluice/gap.jpg)。空隙一直存在，两个刚体分别落下，近岸一段在撞击后碎裂。碎片的切面还偏平。 |

[操作记录](../../../game/art_lab/atomic_studio/sluice/operator.tres) 是可删换的 Godot AnimationLibrary。仅写供水、输运、施冷和移动支点开关，并投球一次。开关时间依次约为 1.0 秒引水、4.13 秒施冷、5.17 秒悬停、9 秒松开冷源、10 秒投球、12.83 秒撤岸。没有冰量、网格、落座、碎裂或铜球运动的关键帧。输入中途可以接管。重新看整段先按 `R`。

## 制作和复用

| 部分 | 本轮制作 | 下次更换什么 |
| --- | --- | --- |
| 构图与光 | [BelfrySetting](../../../game/art_lab/atomic_studio/sluice/BelfrySetting.tscn) 用 30° 纵向视角、6° 俯角、固定透视相机。远城在景深后方，全场独立布置月光、反光、灯光、环境遮蔽和辉光。 | 替换远景和建筑，保留水口定位与石台接触。远景是平面景片，适合横向观察。 |
| 模型 | [Blender 源程序](../../../tools/asset_pipeline/build_belfry.py) 离线生成石台、断拱、灯、水口、铜球五件 [GLB](../../../game/art_kit/architecture/belfry/)。米制、独立枢轴、顶点色、等尺度 UV、既有石纹与法线。石圈碰撞留出空心内孔。 | 单件能独立导出。灯的光源归场景，球的刚体归 Weight，水口的承面归 Spring。 |
| 世界输入 | [FlowFixture](../../../game/art_lab/atomic_studio/sluice/flow_fixture.gd) 给现有 HallWorld 装上有限蓄水池、接收端、下游池与冷量账户。供水、维持流速、移除热量可分别操作。 | 可改水量、口径、速度、抽热功率、位置。机关、玩家输入和未来受准入的编排都应能操作同一组能力。 |
| 世界结算 | [AdvectedGatherStream](../../../game/world_law/capabilities/advected_gather_stream.gd) 沿已有弧线输运，24 段按批次记质量与潜热。受控流速为零时保留外力，保持重力对已脱离物体的作用。 | 支撑、冻结和外力分开。完全冻结的连续段分别移交动态刚体，空段不共用碰撞。回到无外加驱动的原调用时保留原始输运速度。 |
| 连续变化 | [读数总线](../../../game/art_kit/stage/spell_readout_bus.gd) 把流头流尾、占据、局部半径、壳、芯、扰动与流相交给[现有水流载体](../../../game/art_kit/A_carriers/water_volumetric_stream_v2.gd)。沿中心线用最小旋转标架扫截面。低扰动接近圆截面，强扰动才展开侧鳍与绕股。 | 受控流的真实空段关闭插补。液态和固态取同一组截面中心。64 点状态纹理只影响显示。 |
| 笔触与交接 | [笔触函数](../../../game/art_kit/B_media/ice/phase_strokes.gdshaderinc) 让水线随流相移动，冰面用局部弧长固定。既有霜裂纹、法线、折射继续使用。真实断裂后，[碎片表现器](../../../game/art_kit/C_dynamics/medium_fracture_presenter.gd) 用世界切面裁出原表皮，残体扣除断开截面。 | 本轮采用程序笔触和已有纹理。后续画师可替换局部纹样，保持弧长、相位与壳芯读数接口。 |

```sh
.local/blender/Blender.app/Contents/MacOS/Blender --background --factory-startup --python-exit-code 1 --python tools/asset_pipeline/build_belfry.py
```

以上会重新生成五件模型。在命令末加 `-- lip weight` 只导出两件。重新导入后检查[白模和上色对照](../evidence/sluice/kit.png)。本轮增量独立于清理前的[盘点快照](asset_inventory.md)。

## 哪些结论已经有画面

[单件参考图](../evidence/sluice/sections.png) 每行从左到右为水、壳与芯、冰。上两行用 8°，下两行用 52°，视角 30°，距离 10.5 m。同一照明和同一股水在每个镜头先看白模，再看材质。按 `4`、`I`、`V` 和方括号可复看。横版更容易分辨拱下是否有空隙。单看白模，水与冰的外轮廓仍太接近。

[初版失败帧](../evidence/sluice/first_pass.png) 同时暴露了绸带形水流和悬空湿地。现在单独处理低扰动截面，离开石台的滴水会落进下游池，湿痕范围按实际石台裁剪。投球和撤岸使用同一个刚体，场中没有跨越空隙的托板。刚体承重采用分段近似，断面细节和同帧裁切开销仍需审查。

本机评议文件放在 `.local/reviews/sluice/`。`belfry.mp4` 为 15.8 秒连续镜头，`variations.mp4` 为 8.3 秒四组独立操作同机位对照。Godot Forward+、Metal、Jolt，固定帧步取样为 1920×1080、30 fps。主片后期混入仓库的水、冰、石和环境采样以及合成钟音，四格对照静音。录像帧率不能说明实时性能。影片保留在本机，工程和静帧可独立复核。

## 下一步按什么顺序做

1. **先看清变化。** 遮掉提示，观察者能否说出流向、冻结位置、支撑消失的一刻。若像软管，先改流头、下垂和截面变化。若冰纹太齐，换成少量手绘断笔和晶面，复查同机位、停流与接手瞬间。
2. **再验可玩性。** 现在的取水来自封闭水口，路径借用既有输运弧线，维持悬停没有进入正式计价。还要补明渠水位、维持成本、中段融断、受力极限和角色落脚。8 kg 球的结果不能外推成人物通行。
3. **验证语义的入口。** 先把真实可用的取水、约束、施冷目标和释放条件接入现有准入及执行链。让同一句话在浅水、缺支点、换冷源时有不同后果。当前直接操作世界能力，尚未接诗句、LLM 或正式 DSL 配方。
4. **用另一种物质反证。** 以“顽石归乡”复用时机、目标、移交和失支，改用刚体与石材表面。记录要新增的模型、笔触、读数和分支。两个样本都能拆开且通过审美、可读性与实时预算评议后，再决定主关卡是否转向。

## 远景来源

[暮色废城原图](../../../game/art_kit/E_director/environment/mattes/drowned_city.png) 由内置 imagegen 生成。近景模型、水、冰与动作均由工程产生。最终提示词如下。

```text
Original 16:9 wide landscape panoramic hand painted matte for the far background plane of a side-scrolling 2.5D dark high fantasy game. A vast drowned city of broken cathedrals in a mountain gorge at the last minutes of twilight. Front elevation viewed horizontally from far away, with strong layered atmospheric perspective. A remarkable jagged silhouette of a crumbling high Gothic bell tower with a broken open belfry at the RIGHT third, flanked by a few slender spires, a cluster of distant castle rooftops and cliffs high on the far left. Tiny crows in the sky. A wan circular ivory moon above the left of center partly lost behind wind-torn clouds, long slanting pale gold light grazing the edge of the towers. Broken flying buttresses sink into a soft deep blue fog. Scattered pinpricks of warm amber lit lancet windows. Lower half of canvas must be quiet, dark and low-contrast, receding into great masses of smoky blue-black cliff and mist over an abyss. Keep the middle of the composition open and tranquil for a later layer of game action. Restrained oil gouache, visible square angled bristle marks, rich painterly chiaroscuro, muted cool petrol-blue, deep midnight indigo, desaturated lilac and a hint of old gold, exquisite carved architectural detail in focus areas, strong graphic masses in shadow. A melancholy and majestic world. Fill the entire frame. Distant scenery only. No foreground objects, no foreground arches, no columns near the camera, no pathways, no platform, no bridge across the center, no water stream or fountain, no character, no action, no magic, no symbols, no UI, no frame, no text, no logo.
```
