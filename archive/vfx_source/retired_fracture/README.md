# 旧机械致裂路径 · R53

这里原样保存 `34b59aa` 的 `game/world_law/capabilities/quadrature/` 中五个头文件，供[退回原因](../../../docs/art_assets/v2/rejected_assets_tech_specs.md#r53)与[当时的输出](../../../docs/art_assets/evidence/structure_world/README.md)复核。原来的入口是 `material_cells.cpp` 包含 `bearing.hpp`，在 `transport.hpp` 调用截面失效逻辑。复盘必须用原版本的调用方和数据布局。

当前构建不读取本目录。不得按某种载荷、样本或场景重新启用这一分支。活动实现与局限见[实体与接触](../../../docs/art_assets/v2/structure_and_custody.md#contact)。
