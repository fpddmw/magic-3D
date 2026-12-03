# 角色 C3 · 握拳雕塑、蒙皮与实机姿态

两具角色都有 23 根基础人形骨、22/22 个身体骨映射及胸前的 `CloakAnchor`。右拳握孔轴线对应法师的 `StaffSocket` 和骑士的 `SwordSocket`。Godot 实际加载四份 GLB，并在持械动作中核对握柄上的 `Grip`。[原生绑定及网格审计](rig_audit.json)

| 原生资产 | 三角面 | 高度或全长 |
|---|---:|---:|
| [法师](../../../../game/assets/models/characters/mage.glb) | 9,874 | 1.80 m |
| [石甲骑士](../../../../game/assets/models/characters/stone_knight.glb) | 9,968 | 2.20 m |
| [法杖](../../../../game/assets/models/characters/mage_staff.glb) | 1,800 | 1.75 m |
| [石巨剑](../../../../game/assets/models/characters/stone_greatsword.glb) | 2,100 | 1.65 m |

## 披风与后摆

法师在原网格上增加 16 根次级骨。肩披左右各一条链，从肩部向下分四节。后摆左右各一条链，从小腿后方沿袍褶向下分四节。侧褶的内外层共用大腿和小腿的混合权重，保留腰、踝过渡。Godot 导入后法师为 39 骨、每顶点最多 8 个权重。石甲骑士保留 23 骨。GLB 签名、蒙皮归一化、实际父骨和步态网格回归见[当次绑定回读](garment_rig.json)。

可从[Blender 动作控制曲线](equipped_controls.zip)分别打开两份 `equipped_controls.blend`，在 Graph Editor 中检查重心与持械手臂的控制曲线。项目使用的骨骼动画由重定向脚本根据这些曲线、定标的 UAL1 源和持械约束导出。[原生片段来源](../../../../game/assets/animations/LICENSES.md)

## 手型与握柄

Blender 4.5.3 在右手局部空间重建掌丘、分节的四指、虎口和扣在食指及中指外的拇指。法师的皮手套与骑士的石甲片有各自的指端轮廓。掌根接回原腕部，接缝共享位置并过渡法线。手部使用原 2K 图集中的空白区域重建厚涂反照率、局部细节法线及 ORM。身体与武器继续使用原签字切图和高模烘焙的其余区域。四份交付网格均为单一闭合体，UV 内部重叠、开边、退化三角面及非法坐标均为 0。[握持正侧面](../actor_bench/hand_grip_closeups.jpg) · [相同腕部机位前后对照](../actor_bench/grip_revision_ab.jpg)

按实物截面局部修细握柄，并平滑接回原杖身与剑柄。法杖握处的两条半轴约为 18.9 × 18.0 mm，剑柄约为 26.9 × 24.8 mm。每只手从 4 个纵向截面各发射 360 条径向射线，全部命中拳体。树皮凹处测得最大表面间隙为 3.19 mm，石剑为 1.49 mm；两件武器挂点的最大偏心均为 0 mm。正侧面实拍中未见贯通虎口的亮缝。[各截面的测量](../actor_bench/motion_qa_audit.json)

每件资产交付三张 2048² 贴图，分别为 albedo、切线空间 normal 和 ORM。12 张纹理全部启用 VRAM 压缩与 mipmap。[角色贴图](../../../../game/assets/models/characters/textures/) · [角色多角度](character_textured_turntable.jpg) · [待机、迈步、蓄力与释放](character_pose_deform_check.jpg) · [动作、性能与回归](../actor_bench/README.md)

## 复现

从仓库根运行。工作目录中的 `base/` 保存握拳重修前的模型与图集，供本轮对照和重复雕塑。完整原高模构建入口为同一脚本的 `build` 子命令。动作脚本会生成双方可在 Blender 中编辑的 `equipped_controls.blend`。[角色构建脚本](../../../../tools/asset_pipeline/rig_and_bake_characters.py) · [动作构建脚本](../../../../tools/asset_pipeline/retarget_character_motions.py) · [CC0 来源](../../../../game/assets/animations/LICENSES.md)

```sh
export PYTHONDONTWRITEBYTECODE=1
scratch=.local/char3d/grip-sculpt
py=.local/char3d/venv/bin/python
godot=.local/godot/Godot.app/Contents/MacOS/Godot
"$py" tools/asset_pipeline/rig_and_bake_characters.py rework-grips --work "$scratch"
"$py" tools/asset_pipeline/rig_and_bake_characters.py follow-chains --work "$scratch"
"$py" tools/asset_pipeline/retarget_character_motions.py
"$py" tools/asset_pipeline/rig_and_bake_characters.py import-rework --work "$scratch"
"$godot" --headless --path "$scratch/game" --fixed-fps 60 \
  --script "$PWD/docs/art_assets/evidence/character_rig/verify_characters.gd" -- "$PWD/$scratch"
```

骨架无头与 Metal 回读均为 0 错误。两张角色拼图及 ActorBench 的五张实拍已逐张视觉复核，审美签字待用户审阅。
