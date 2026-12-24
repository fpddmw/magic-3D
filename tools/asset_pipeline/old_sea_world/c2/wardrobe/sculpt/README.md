# 女法师整装高模 · S89

[看样与限制](../../../../../../docs/art_assets/evidence/old_sea/world/c2/wardrobe/sculpt/README.md) · [打开实机](View.command) · [另存可编辑工程](Edit.command)

- 双击 View.command。左拖旋转、右拖平移、滚轮缩放。W 走、Shift 慢跑、Ctrl 快跑、A/D 转向、S 收步、F 提杖、V 连看。空格暂停，Tab 清界面。1–8 及机位菜单切换视角，M 白泥、X 撤饰、9 分区、0 固有色、L 换光。X 不解除布上承托。命令行参数 `--review` 连续看，`--clips` 选片。
- Edit.command 把 781 母版另存到现有工作台。制版姿势下按部件检查形态键。高模留在制版坐标，连续运动用试穿包。不要把母版当作已完成 4.2 的游戏网格。
- 在本目录运行 `./Build.command 新版号` 时用英文字母和数字命名，例如 `./Build.command StudyB`，不覆盖已有版本。以 `SCULPT_EDITION=StudyB ./View.command` 复开。另存从头部截面、受力片、贴里和配色到高模、金工、发束和 Blender 母版，默认读取现有 20-sweep、C07 与 Refit21。先备齐本机 .local 源件和工作台的 Blender 4.5、Python、Godot 4.5 与动力原生库。缺少库或原生源更新时试穿入口会调用既有工作台构建。
- 输出在仓库 `.local/old_sea_characters/dress/sculpt` 下。bench/版号/edit.blend 为母版，forms 为分件和分层数据，actors 为试穿包。seam.json 保存纸样、余量与缝合。各版本的装配意图和来源见看样页的逐版记录。
