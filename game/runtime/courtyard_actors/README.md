# 礼拜堂中庭角色接入

在 Godot 运行 [ActorBench.tscn](../../art_lab/actor_bench/ActorBench.tscn) 查看角色验真台。工作区含 `CourtyardWorkbench.tscn` 时，可打开调参台进行场景联动，角色回归也会运行调参台检查。调参台优先载入 `CourtyardSlice.tscn`，其次载入 `CourtyardGreybox.tscn`。正式场景可提供 `MageSpawn`、`KnightSpawn` 两个标记、`CourtyardCamera`、`Moonlight` 和 `WorldEnvironment`。灰盒使用 Gate #1 的角色站位。WASD 移动，空格翻滚，右键以指针落点施法。启用「持续预览法术光」可在静止时调光。预设按文件名读写，`gate_01_still` 为初始机位及灯光参数。

## 模型与动捕替换

- 模型以米为单位，Y 向上，脚底归零。法师高 1.80 m，骑士高 2.20 m。将导入模型拖到角色子节点 `HumanoidRig` 的 `model_scene`。角色正面为 −Z。随 Godot 人形参考姿势导入、面向 +Z 的模型可将 `model_yaw_degrees` 设为 180。
- 骨骼接收 `SkeletonProfileHumanoid` 命名或标准 Mixamo 命名，包括 `mixamorig:`、`mixamorig_` 和带数字的导入前缀。映射覆盖标准 Mixamo 的 22 根身体骨与 30 根指骨。其余四个 Godot 档案骨 `Root`、`Jaw`、`LeftEye`、`RightEye` 按同名识别。
- 模型可提供命名为 `StaffSocket`、`SwordSocket`、`CloakAnchor` 的附着节点或骨骼。缺省时以右手和上胸骨生成附着点，通过 `rig.socket(名称)` 取得。骑士同时接受历史调用中的 `StaffSocket`。
- 通过 Godot 的 `SkeletonProfileHumanoid` + `BoneMap` 为模型和共享动捕库设置一致的骨骼静止轴。共享动捕库启用 `Overwrite Axis` 与 `Normalize Position Tracks`。替换库赋给 `motion_library`，按 `idle`、`move`、法师的 `dodge`／`cast` 或骑士的 `heavy_cleave`／`stagger` 匹配片段。可逐个替换。适配器保留骨骼旋转与髋部垂直起伏。角色位移由控制器与碰撞决定。[Godot 4.5 骨骼重定向文档](https://docs.godotengine.org/en/4.5/tutorials/assets_pipeline/retargeting_3d_skeletons.html)
- 场景运行时可调用 `rig.set_assets(model_scene, motion_library)`。两份 C3 原生 GLB 自动加载各自的 Quaternius UAL1 重定向库。缺失文件或库目标不符时返回错误。空模型保留旧代理接口。动作进行中返回 `ERR_BUSY`，以保持当前动作的时钟和事件顺序。[CC0 来源与映射](../../assets/animations/LICENSES.md)

## 武器挂点

法师与骑士均提供 `attach_prop(prop_scene, socket_name = &"StaffSocket", prop_name = &"EquippedProp")`。同一挂点的武器可直接更换，传入 `null` 可卸下。有效挂载会随模型切换迁移到新挂点，代理自带的武器会自动隐藏。武器场景可将根原点设在抓握点，或提供名为 `Grip` 的局部标记以对齐挂点。

模型切换与武器挂载后，角色的全部 `VisualInstance3D` 重新应用渲染掩码。法师使用 Layer 1 + 2（`3`），骑士仅使用 Layer 1（`1`）。这是渲染掩码，承载与碰撞沿用原有配置。

## 节拍与承载

`begin_cast(point, tier = 2)` 接受世界坐标目标并返回是否起手。T1 第 14 帧释放、第 28 帧结束。T2 使用原来的 `cast`。T3 第 132 帧仰杖达到预兆峰值，第 144 帧释放，第 174 帧结束。以上帧数均按 60 Hz。

`begin_channel(point)` 锁定目标并循环持杖。`end_channel()` 接出收势，第 12 帧只发出一次 `cast_requested`。`interrupt_channel()` 可打断引导或释放前摇，进入退步受创。越过释放点或重复请求时返回 `false`。蓄积量和命中由调用方处理。

`apply_external_wind(force_vec)` 接受世界方向的持续外力。传 `Vector3.ZERO` 撤风，可在角色入树前设定。适配器限制向量长度为 1.8，并将它传给原生弹簧模拟器。旧代理和无披风的替换模型也接受调用。左右肩披和左右后摆各有一条链，股部与小腿各挂一个随骨移动的碰撞胶囊。

`trigger_poise_break(hit_point)` 接受已判定的重创，进入跪地、停留和起身。单次韧性伤害达到 `max_poise` 也走此反应。小伤累积耗尽韧性先进入短 `stagger`，此时一次重创可升级成长硬直。两种动作共用现有 `staggered` 信号，升级不重复报告同一次失衡。

`cast`、`heavy_cleave` 的节拍依序为 `windup_start`、`omen_peak`、`commit_release`、`recovery_start`、`recovery_end`。C3 法师对应 60 Hz 第 1、32、48、55、72 帧，骑士对应第 1、54、68、80、130 帧。自定义库可提供完整且递增的节拍，缺省沿用代理片段的相对时刻。

规则层可订阅 `cast_requested(aim_point)` 或 `cleave_requested(origin, direction)`，在释放点解析世界状态、提交结算。`cast_window(beat, aim_point)` 提供完整节拍。调参台订阅施法触发来演示临时照明。双方在 `move_and_slide()` 后报告承载体接触。骑士接收 `apply_world_impulse(impulse_Ns, hit_point, poise_damage)`，单位依次为 N·s、世界坐标米、韧性点数。顿帧为局部动画播放速度暂停 50 ms，惯性位移沿用物理时钟。

```sh
.local/godot/Godot.app/Contents/MacOS/Godot --headless --path game --fixed-fps 60 --script res://runtime/courtyard_actors/test_courtyard_actors.gd
```
