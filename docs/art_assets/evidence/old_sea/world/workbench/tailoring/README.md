# 服装工具 F1–F5 · 第一轮独立试身

以下限制与照片记录第一轮。D10 退回后的新版见[第二轮独立制衣工作台](drape/README.md)与[三件试样](drape/review.html)。

[在动作台打开两版](View.command) · [连续运动对照](trial.mp4) · [工作台操作与重建](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/README.md#wardrobe) · [生产要求](../../../../../v2/old_sea_workbench.md#dress-tools)

双击 View.command。随动 B、避让 N、侧风 Y。用分层菜单单独查看每片，拖动旋转、滚轮缩放。随动关时仍有基础骨架和裙围支撑。试件是短裙、开口袖、收省前片、后披和代替后发的色条。它们刻意保留不同的边缘和活动方式，不能据此判断女法师成衣。

![同一动作台的两份试件](desk.png)

## 吸收及改造

- F1 复用 [GarmentCode](https://github.com/maria-korosteleva/GarmentCode/tree/d449629979028123a5c4dc9e732a2ec19b7fce31) 的既有纸样表示和项目的 Blender 缝合流程。从[初版](initial-pattern.json)到[新纸样](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/recipes/wardrobe/fit.json)，可拆直边、收省、从配边端点留出开衩。看[展开](paper.svg)和侧边。弧线省和任意内部开洞还需拆片。
- F2 同一片可分别设壳厚、内折和滚边，原工作层仍保留褶与手修。F3 接入 [meshoptimizer](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/library/README.md#meshopt)。先保护边界、别针和折线，再由存留顶点取回来源数据，走 Blender 随附的 [glTF 导出器](https://github.com/KhronosGroup/glTF-Blender-IO)。保留[原件交接](source/motion.json)、[发布对应](finished/tailoring.json)和[发布参数](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/recipes/wardrobe/game.json)。五件外层合计 8,905 → 4,623 三角面，加内面、折边和滚边后，发布包服装实际 **16,100** 三角面。试件特意开足边饰。生产时应只给能看见的厚边增加几何，另做饰边 UV。
- F4 参考 [PositionBasedDynamics](https://github.com/InteractiveComputerGraphics/PositionBasedDynamics) 的位置约束与 [Godot SpringBoneSimulator3D](https://docs.godotengine.org/en/4.5/classes/class_springbonesimulator3d.html) 的骨链思路。独立实现辅助骨段、长度回正、骨段避让、支撑片间距与共用腿围，未将这两套求解器复制进来。F5 在原 Godot 动作台读取同一交接包，复用原动作、机位和灯。

![边缘对比](edges.jpg)

## 保留失败

[初版驱动](early.json)使两腿把同片拉开。修订后沿裙围一起包住两腿，片与片之间只沿指定方向留间距。下图同帧依次是首次、修订关避让、修订开避让。视频依次看举臂、跑、收步，再换斜角加侧风。动作来源见[署名](finished/CREDITS.txt)。

![相同姿态的困难帧](movement.jpg)

大步时会出现过圆的前缘，硬杆仍可穿过试件。头发试片只检验前后次序。骨段、裙围与支持方向都只是近似，对连续布面自撞、杆身扫过、散发或任意换装没有无穿插保证。成衣须单独复查高握、跑停及回转。试件的运行观察不能替代正式场景的性能和审美验收。

## 可重开工程

本机保留 [缝合与折线](../../../../../../../.local/old_sea_workbench/wardrobe/trial.blend) 和 [接好动作](../../../../../../../.local/old_sea_workbench/wardrobe/trial_action.blend) 两份工作台原件。其他工作区按上方操作页的两条 make 命令复建。分片、导出副本和普通交接包分开。重复从纸样重建后，导出的 body.glb 和顶点对应表与本页发布件一致。

Blender 导出器遍历场景时提示部分蒙皮物件按名称寻找骨架。此次原版和发布版 GLB 内各只有一套 skin，五个试件均挂在同一套上，并在 Godot 中回放。若以后同一文件放入多套实例，应复查实例绑定。随动层目前接受普通骨骼蒙皮衣片，不能直接接带形态键的衣片。手修从原裁片回改，按对应表复作。没有以试件替换角色。
