# D1–D7 的来源、移植范围与取舍

[回到试件](README.md) · [工作台源码](../../../../../../../../tools/asset_pipeline/old_sea_world/workbench/dynamics/) · [女法师试穿](../../../c2/wardrobe/refit/README.md)

## 交付的是同一套运行代码

Blender 端的纸样、放量、支点、障碍、发束与游戏面由既有 F3–F5 工作台交接。编辑器和命令行写数值包，离线直接调用动态库，Godot 用 GDExtension 调同一个实现。引擎原来负责刚体的 Jolt 不另算这批布点。人体和法杖在这一步是运动边界，衣发没有向人体回写力，尚未接世界物质账。

### 实际对照和改写的开源代码

[锁定表](../../../../../../../../tools/asset_pipeline/old_sea_world/workbench/dynamics/upstream.lock)逐份记录不可变提交和 SHA-256。执行 `studio.command dynamics sources` 可把原件恢复到本地工作台并校验。两个项目都保留了[原许可与署名](../../../../../../../../tools/asset_pipeline/old_sea_world/workbench/dynamics/notices/)，本机构建也带一份。下表的上游链接指向对应提交，未引入引擎外的第二套世界或运行依赖。

| 原始实现 | 吸收到本项目的内容 | 在哪里看差异 |
|---|---|---|
| PositionBasedDynamics 的[普通距离投影](https://github.com/InteractiveComputerGraphics/PositionBasedDynamics/blob/f8bf0670f95d94cd3231fedc3777c193dc369e02/PositionBasedDynamics/PositionBasedDynamics.cpp#L13)和 [XPBD 距离约束](https://github.com/InteractiveComputerGraphics/PositionBasedDynamics/blob/f8bf0670f95d94cd3231fedc3777c193dc369e02/PositionBasedDynamics/XPBD.cpp#L14) | 试验端对照硬约束、柔度和细分时间步。运行端保留每小步的拉格朗日乘子，加入应变率阻尼和材料拉直后的抗拉上限 | [原生材料实现](../../../../../../../../tools/asset_pipeline/old_sea_world/workbench/dynamics/native/material.cpp) · [D1](release/d1.mp4) |
| PositionBasedDynamics 的 [Cosserat 杆](https://github.com/InteractiveComputerGraphics/PositionBasedDynamics/blob/f8bf0670f95d94cd3231fedc3777c193dc369e02/PositionBasedDynamics/PositionBasedElasticRods.cpp#L20)和 Jolt 的[杆伸剪与弯扭](https://github.com/jrouwe/JoltPhysics/blob/f1b2b0a1291ab81529ebe2d1cb1e5783036a4475/Jolt/Physics/SoftBody/SoftBodyMotionProperties.cpp#L617) | 每段保留位置、方向、自然相对转角、弯曲、扭转和角速度。枝条在真实母束上共享连接点。只在根部固定所需自由度 | [分束](../../../../../../../../tools/asset_pipeline/old_sea_world/workbench/dynamics/tuft.py) · [附件装配](../../../../../../../../tools/asset_pipeline/old_sea_world/workbench/dynamics/guides.py) · [D5](release/d5.mp4) |
| Jolt 的[二面角弯曲](https://github.com/jrouwe/JoltPhysics/blob/f1b2b0a1291ab81529ebe2d1cb1e5783036a4475/Jolt/Physics/SoftBody/SoftBodyMotionProperties.cpp#L367)和[长程约束](https://github.com/jrouwe/JoltPhysics/blob/f1b2b0a1291ab81529ebe2d1cb1e5783036a4475/Jolt/Physics/SoftBody/SoftBodyMotionProperties.cpp#L679) | 共享边两侧求有符号折角，以静止褶量作为自然曲率。沿真实缝合图求到固定端的距离上界，只限制过度拉长，收拢时不撑开，松开固定端后相关上界失效 | [受力面编译](../../../../../../../../tools/asset_pipeline/old_sea_world/workbench/dynamics/fabric.py) · [D2](release/d2.mp4) · [D7](release/d7.mp4) |

### 参考方法与本次自行实现的部分

- [XPBD 原文](https://matthias-research.github.io/pages/publications/XPBD.pdf)与 [Small Steps](https://matthias-research.github.io/pages/publications/smallsteps.pdf)用于选择时间积分方法。固定工作量比较后仍须实测接触开销，小步越多，更新候选相遇对也越频繁。长程抗拉的物理意图见 [Long Range Attachments](https://matthias-research.github.io/pages/publications/sca2012cloth.pdf)。
- [Bridson 等的布面接触与摩擦](https://www.cs.ubc.ca/~rbridson/docs/cloth2002.pdf)、[Pixar 的交叉恢复](https://graphics.pixar.com/library/UntanglingCloth/paper.pdf)与 [Ye 等的离散边面交点处理](https://onlinelibrary.wiley.com/doi/10.1111/cgf.13287)用于判断漏检发生的位置。[接触代码](../../../../../../../../tools/asset_pipeline/old_sea_world/workbench/dynamics/native/contact.cpp)自行实现了相对扫掠区间、局部接触历史、点面和边边约束。对已有真实穿点沿错侧投影追踪，分别生成端点或相交边上的约束。接触一旦失去支承，旧方向不再有效。反转网格绕序也按同样条件处理。局部面积压缩保护只在三角形异常挤扁时介入，允许布面自由转动。当前只检查候选接触及邻面，尚无全局无穿插保证。
- [Bridson 等第 7.5 节](https://www.cs.ubc.ca/~rbridson/docs/cloth2002.pdf)的撞击区域用于最后一道保护。独立面在本小步新发生交叉时，合并共同相撞的顶点，由质量、惯量与位移估计共同平移和转动。每小步重新构造，固定点仍按运动边界处理。与[按交线解开已穿插衣片](https://graphics.stanford.edu/~wicke/publications/untangling/wlg-ucwb-06.pdf)区分。本次没有实现全局交线追踪、整步连续碰撞检测或严格的无交叉定理。
- 动态障碍补做[细杆斜扫](release/d3c.mp4)。障碍两端截面的最大直径小于局部最长边时，取上一步最近的端点与面、点与轴、边与轴的方向，随障碍轴转动得到当前的局部分离面。保持不可压厚度，离开即释放。该近似会漏掉一步内的二次穿越，也不能保证显示面上所有褶峰都离开杆身。
- [空气力](../../../../../../../../tools/asset_pipeline/old_sea_world/workbench/dynamics/native/air.cpp)按当前位置和表面速度取相对来流。用主来流方向上的投影估算遮蔽，运动边界、近侧衣片和背风面的相对速度会改变衰减。它不解完整流体，不会自行产生阵风，多个相反气流并存时遮蔽较粗。离开局部风区仍要经历惯性、静风阻力、重力和接触。
- Epic 的[独立模拟面和显示面](https://dev.epicgames.com/documentation/en-us/unreal-engine/panel-cloth-editor-overview)与[引导线驱动头发](https://dev.epicgames.com/documentation/unreal-engine/hair-physics-in-unreal-engine---overview?lang=en-US)用来对照交付形式。没有移植 Chaos、Groom 或 NvCloth 源码。保留当前工具的纸样与 GLB，沿缝合后的材料面做简化和近邻映射，测量褶峰两侧偏差，回装原有高面、里口和发束。地形、法术与服装造型无需在求解器里登记。
- [Godot 4.5 原生扩展接口](https://docs.godotengine.org/en/4.5/tutorials/scripting/gdextension/what_is_gdextension.html)用于在本机引擎与工作台间共享库。构建时由目标 Godot 导出接口头，实际验证平台为本机 macOS、Apple 芯片与 Metal。其他平台要重新编译和验收。
