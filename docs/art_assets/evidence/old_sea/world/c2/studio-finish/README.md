# 旧海之下 · 女法师人体 · Studio R08

[R14 半束长发与人体复修](hair/README.md)可在 Godot 里对照发型、走跑和回身。

[后续 R09 比例修订与 Godot 并排查看](r09/README.md)沿用此处头模和姿势。下列图册与转台保留 R08 当时的记录。

**C2.3 待评**　[打开图册](index.html)　·　[自由旋转](orbit.html)　·　[05 待机转台](motion/orbit.mp4)　·　[双击进入原工作台](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/Edit.command)　·　[直接在 Blender 打开](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/FemaleMage-C23.blend)

![同机位看 05、屈膝和松手。每组左为 Studio B12，右为 R08](plates/overview.jpg)

从用户选定的 [Studio B12](../anatomy/README.md) 另存，保留 [01b 的形体依据](../design/anatomy/plates/01b-diagonal.png)、[33b 头模与发束](../../c1/r06/README.md)、7.8 头身、[05 普通待机](../design/05-idle.png)与[修订足位](../design/stance.svg)。她用左腿承重，右手握一根检查用直杆。灰蓝色直接分在人体表面。没有在她身上加衣服。

## 看哪几处

1. **形体。** [原画和白模](index.html#guide/shape)比四个近似方向。[撤发八向](index.html#pair/rest)看肩头到上臂、侧胸、腰背和膝。再回到[正面、侧面、背面](index.html#guide/stand)看体态。单看全身，两版的改变很小。脸与头发另见[33b 对照](index.html#guide/face)。
2. **动作。** 在[屈膝](index.html#motion/bend/257)、[松手](index.html#motion/release/505)和[移重](index.html#motion/shift/623)之间切换。播放键旁可选速度，左右键逐帧，曲线能定位。另有[六秒待机](motion/breathe.mp4)和[撤发转台](motion/turn.mp4)。手松开后杆仍立在原地，用于复查指腹间距。
3. **转到背后。** 从[左手](orbit.html#781/other)、[右膝与骨架](orbit.html#257/knee/bones)或[张开右手](orbit.html#505/palm)开始，拖动旋转、滚轮缩放，Shift 加拖动平移。H 切换发束，B 切骨架。「叠线」显示原版和修订版的轮廓。13 个可转姿势都从 Blender 实际曲面读取。移动中暂用一级，停下恢复选定级别。浏览器用紧凑坐标与简化明暗，细节以[真实三级原片](index.html#pair)及源件为准。
4. **分清细分和雕刻。** [三图](index.html#guide/levels)中的 R08 使用同一控制网、动作和相机。对着肩胛、腹部和膝窝，看普通三级细分能留下多少转面。此次写入的两处三级雕刻是前腋和腹中线，其他部位沿用既有雕刻，单独改大形、权重和姿态。
5. **回看每次修改。** [逐版对照](index.html#series/R08/25)可固定左边，拖动版本轴改变右边。17 版用同样 27 个画面。切到[垂手](index.html#series/R08/24)、[松杆](index.html#series/R08/17)、[肘窝](index.html#series/R08/27)。点图同步放大、拖动平移、空格交替，F 展开。有前后顺序的实际取舍见[改动记录](index.html#edits)和[制作记录](process.md)。[R05](index.html#edits/R05) 与 [R07b](index.html#edits/R07b) 都退修。统一机位缺图在收束后从保存版补齐，清单见[补拍记录](records/series.json)。

**仍需看实物的地方。** [高握](index.html#pair/high)时内肘的短暗折从斜后方看仍重。空手中指与食指在前方有重叠，拇指略张。腰背比原图直。站姿很安静，持杆手和试杆几乎固定。肩、肘、膝的变形可直接审，走跑速度、握力、外衣、皮肤、头发动态和游戏控制还不能由本册判断。当前停在 C2.3，未进入 C2.4。

[05 三向](plates/stand.jpg)　·　[01b 斜面](plates/guide.jpg)　·　[三级雕刻](plates/levels.jpg)　·　[肘与手](plates/details.jpg)　·　[两次退修](plates/branch.jpg)　·　[另一侧关节](plates/mirror.jpg)

## 源件与复作

- [人物源件和重放说明](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/README.md)保存完整交接工程与各版编辑数据。[本机 17 版](../../../../../../../.local/old_sea_characters/c23-studio/history.html#R08/front)在独立人物目录，逐版有控制网、Multires、动作和三个工作台机位。点击 [Edit.command](../../../../../../../tools/asset_pipeline/old_sea_world/c2/studio-finish/Edit.command) 是回到 R08 另开工作副本。继续自己的改动从工作台「人物工程」进入。
- [自由转看](orbit.html)需要保留仓库目录结构和工作台的 [WebGL 显示代码](../../../../../../../tools/asset_pipeline/old_sea_world/workbench/review/mesh.js)。直接在浏览器打开即可，支持 WebGL 2。无需起服务。无法启动三维显示时，可看[实拍转台](index.html#motion)或打开独立源件。图册在本机可打开中间工程，换机不带 `.local` 时用前述重放说明恢复。
- [工作台取舍](records/decisions.json)　·　[重开核对](records/reopen.json)　·　[完整动作与限制](process.md#movie)　·　[自审](process.md#final-views)　·　[生产规程](../../../../../v2/old_sea_character_production.md#body-finish)。版本归档的决定只代表内部留用、退修或待评。审美由用户决定。
- [工具 1–4](../../workbench/production/README.md)已先用独立试件完成。衣片、缝合、落布、褶皱和反例在[工具图册](../../workbench/production/index.html)。两边共用一个启动器和编辑能力，各存自己的工程、设计和观察记录。

### 换机与归档

仓库按现有规则忽略 `.blend`、证据目录的 `.mp4` 和 `.local`。这些文件已经在制作机落盘，普通 Git 同步不会带走它们。两份清单都用仓库相对路径。

- [本机源件与影片清单](records/local.sha256)列出独立 R08、12 部同机位影片和重放所需的 Studio B12。单独查看及修改人体只需独立 R08。复制图册要带整目录，保留与原设计图、工作台显示代码的相对位置。
- [本机版本清单](records/versions.sha256)列出交付时 17 个版本各自的源件、编辑记录和版本记录。要原样带走版本树，同时复制整个 `.local/old_sea_characters/c23-studio/`，包括各版 `views` 和首页。交接件的初始视口、细分显示和时间轴另设，文件摘要与版本树中的 R08 不同。[重开与重放](process.md#handoff)对照的是求值后的形体与动作。
