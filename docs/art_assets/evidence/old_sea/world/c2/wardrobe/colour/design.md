# 4.1.1 · 色彩与工艺设计

[正背配色](plates/01-palette.jpg) · [定姿分区](plates/02-static.jpg) · [织样](plates/03-weave.jpg) · [饰件](plates/04-fittings.jpg) · [工艺剖面](plates/05-section.jpg) · [画稿原件和提示词](prompts.md)

**输入。** [C0 r02](../../../c0/approved/dress.png)管衣身白、腰与下裙蓝、局部金的面积关系。按[正面和发色](../../../c0/approved/faces.png)、[独杖](../../../c0/approved/staff.png)、[草海](../../../c0/approved/meadow.png)与[湖岸](../../../c0/approved/lake.png)补看脸周、逆光和抬步。结构服从 [C2.4](../../design/dress/README.md) 01a–b、04、05、06、07、08 及 [Refit21](../refit/README.md)。[工具试件](../../../workbench/tailoring/finishing/README.md)独立。

- **能在原画中查到。** 单一肩扣压在左前肩，薄白从这里向右腰落下。手腕有较暖的贴袖。腰封和裤裙可分深浅，前襟从腰带下方向另一边走。小珍珠、杖首的蓝石、细金边。没有沿全身排一圈几何回纹的依据。
- **由已有结构确定。** 先沿工作台的 05 第 781 帧检查 A1–H1 和发组。用 C07 单场景工程的求值网格临时看对象色和体积，未保存工程。右侧明度图用于核对穿法，发束和眼部为旧工作对象。实际运动和最终分区一律读 Refit21。腰封由 D1、D2、D3 三片组成，C1–C6 随交叠改变可见面积。前后披布、翻口和左右袖分别有表面。靴楦为单槽。[H1 径向点](../../../../../../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/fibula/clasp.py#L11)定义 40.96 mm 外径和背销。双金线 11.67 与 20.22 为[原肩袖带内名义位置](../../../../../../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/fibula/paint.cpp#L91)，实际随弧长、片内比例、收口变化。不是新加到全身的尺寸。
- **这次的取舍。** 用珠白、暖白和冷白分别看披、襟和袖。腰封哑暗，蓝裙偏雾灰，靴子压回灰褐。保留原画双线 A 的疏密，B 水波和 C 叶纹仅为备选。建议用短环单珠，暂按 6 × 9 mm、总垂长 18 mm 评估。发束与耳坠间隙以后才能核实。不移植试件的孔雀石或绞线。
- **需要防的偏差。** 新画稿提高了右手，右腰处蓝裙露量更大，蓝褶上还出现了小金点。日轮图把宽窄瓣画得接近。均保留为色彩或工艺意向，不改变母版。工艺图正视为示意，剖线来自原数据。第 781 帧与 A01 低握分开观察，不为对齐画面推手、移动杖或重裁。
- **交到 4.1.2。** [65 个材质槽](../../../../../../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/colour/zones.json)对应 53 个显示对象，颜料和识别色分开。先看 [00](../../../../../../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/colour/00.json) 再看 [01](../../../../../../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/colour/01.json)。以整身和背面先裁定明度关系。破坏穿法回衣层，换光失效回色板，出现受力改变须撤掉分色挂接。
