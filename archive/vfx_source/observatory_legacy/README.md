# 观星台旧场景的角色与纹理

2026-12-12 从 `game/` 移出，保留相对路径与原始导入设置。来源为 `b06de8c` 开始的旧 ArtLab。恢复点为 `d82cbb1de583c8062f06ec214f2d192033545034`，归档时对照该版本逐字节核验。旧场景已经撤下，当前两个入口、其余游戏文件和导入配置中均未发现对这组路径及九个资源 UID 的引用。归档只表示用途结束，不对美术品质做判决。

- `game/assets/models/astronomer.glb` 和 `game/assets/textures/observatory/` 下的八张纹理与各自的 `.import` 成对保存。这里的 `res://` 指向复原后的游戏目录。
- 五条仍在使用的 WAV 留在 `game/assets/audio/observatory/`。`tools/art_assets/sources/` 保留原图。旧模型和纹理若需重烘，输出落在 `.local/observatory_rebuild/`，`bake.py` 仍会重写游戏音轨。夜空图 `dark_sky.jpg` 没有对应生成步骤，需要从归档恢复。
- 在本目录运行 `shasum -a 256 -c SHA256SUMS`。恢复时先查原位冲突，按清单把需要的文件连同 `.import` 放回仓库根目录下相同路径，再重新导入。可单独从上述恢复点取回每个文件。
