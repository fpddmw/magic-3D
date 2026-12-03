# 原子演出体系分期研发与工程落地计划（`v2.0 · P0a 校准版`）

> 状态：**P0a 契约冻结中（已完成独立复审债务清偿；待复审通过后按 `P0b` 启动运行代码改造）**｜代码基线：`feat/world-assembly-0.1 @ a6cd63a5370931c3b07a650974028b172de34f54`
> 配套总纲：[atomic_presentation_blueprint.md](atomic_presentation_blueprint.md) · [P0a 修订对照](p0a_revision_notes.md) · [registry_v2.csv](registry_v2.csv) · [corpus_coverage_matrix.md](corpus_coverage_matrix.md)

---

## 一、施工总序：收束版 `P0a → P0b → P0c → P0d` 后再进 `GS1–GS4`

坚决避免“一上来写几千行通用抽象大框架”。先把 `P0` 拆为四道极小且可独立过检的子门禁，证明契约在真实游戏中成立后，再用 **`GS1–GS4` 黄金样板反过来约束组合器演化**：

```text
  [P0a] 规范校准与 L1+L2 契约冻结（本轮 · 0 运行代码改动）
     │  ├── 四级覆盖分级（L1/L2 vs L3/L4）与双轨签字状态（art_approved / world_integrated / production_ready）
     │  ├── 分型输入输出、子原子拆分（atom.C34.a-d / C29.a-d）、修复 U01 泥浆与 J01 反事实
     │  └── 明确 P0b 8 模块四重身份边界 & GS1-WL 增量固体成立权威归属 WorldLaw
     ▼
  [P0b] 运行时四重身份与多实例并发底座（单一纵向任务，禁止多人拆散乱改）
     │  ├── 纵向打通 Session / Adapter / ReadoutBus / Stage / Presenter / FormPool / EffectPool / 导演令牌
     │  └── 出口：两个同 DAG/异 DAG 实例并存、脱离 cast 的持久世界实体继续演进、互不污染（过 P0-T01..T05）
     ▼
  [P0c] 最小原子五接口与轻量检视台（复用现有验货台 + F03/F08，禁止预写 100 项大型框架）
     │  └── 出口：单原子 bind/sample/capture_visual/transition/settle + 25/55/85% 打断 + 去色/关Glow对照
     ▼
  [P0d] 现有资产回归迁移（真游戏实景证明，非仅工坊样本）
     │  ├── 废除 FormCarrierPool.retire() 0.46s 统一缩放与 DslSpellAdapter._tint_impact_carriers()
     │  └── 迁移 1 条真实压力弧刃 + 1 个脱离 cast 的留存固体（全绿过既有门禁 + P0-T07..T09）
     ▼
  [P1-GS] 四组黄金样板（逐组停下由负责人亲手拉滑条签字 `art_approved`，按世界就绪度签 `production_ready`）
     ├── 【前置世界能力 GS1-WL】WorldLaw 增量固体成立事务（rigid_proxy / world_ledger 同步提交质量、质心与碰撞块）
     ├── GS1 寒冰（9 项）：增量生长 25/55/85% + 真实脱控 + 高载真裂 + 水渠表层原位冻结
     ├── GS2 气压（8 项）：去银青化 + 分段绕柱局部涡散 + 空放衰散 + 动态主光/披风仲裁
     ├── GS3 岩石与真实动作（9 项）：重制全套发力/受击动作 + C34.a-c 悬停滞后投射 + E17/E18 承受者滑退硬直
     └── GS4 清水 vs 泥浆（11 项）：P1 仅在工坊验证 `B04/C03/C08/D04/D05` 达到 `art_approved`（无循环依赖卡死！）
     │
     ╳【硬刹车线】GS1–GS4 未获负责人审美签字，严禁开启 P1_curtain_load 及 P2/P3 量产！
     ▼
  [P1_curtain_load]（8 项）→ 收官 P1 全部 45 项，实机验收 P1 精确 6 题语料：
     `P1_CORPUS_SPELLS: [J01, J08, J10, A01, A02, A05]`
     ▼
  [P2] P2A（14 项）→ P2B（9 项 + 补齐泥浆代理将 GS4 泥浆 5 项升 `production_ready`）→ P2C（20 项，含 `atom.C34.d` 独立木偶步态）
     ▼
  [P3] 多相熔岩、导电铜路、草木滋长与双端门径（12 项）
```

---

## 二、`P0b–P0d` 运行时并发改造精确落点与新增底座测试

### 2.1 `P0b` 单一纵向并发改造清单（覆盖全部 8 个遗留单会话模块）

由唯一工程通道在 `P0b` 中**作为同一纵向闭环一次改通**，严禁只改 `SpellStage` 留下局部单会话炸弹：

| 模块 | 当前 `a6cd63a` 单会话阻断点 | `P0b` 四重身份对齐目标 |
|---|---|---|
| [`admitted_spell_session.gd`](../../../game/art_lab/admitted_spell_session.gd) (`L11-80`) | 单个 `runner`、单个 `cast_id`、`runner.running` 阻塞新施法 | 维护 `cast_sessions` 池或活跃施法表；每次合法施法分配独立 `cast_id` 与运行实例；动作完结仅释放 `cast_id` 会话控制权。 |
| [`dsl_spell_adapter.gd`](../../../game/art_kit/spells/dsl_spell_adapter.gd) (`L17-40, L160-180`) | 拒绝运行中 Runner；写单一施法上下文；`_tint_impact_carriers` 偷改介质 | 绑定 `(cast_id, phenomenon_id, generation)`；**彻底删除 `_tint_impact_carriers()`**，各 DAG 节点输出独立表现计划项。 |
| [`spell_readout_bus.gd`](../../../game/art_kit/spells/spell_readout_bus.gd) (`L19-44, L61-76`) | 单一 `_cast_context`；`publish` 拒绝其他 `cast_id`；新施法调 `clear()` 清空总线 | 按 `phenomenon_id` 索引活跃快照字典（兼保留 `cast_id` 溯源），移除开局全局 `clear()`，增加 `event_id` 递增防重检验（`P0-T05`）。 |
| [`spell_stage.gd`](../../../game/art_kit/spells/spell_stage.gd) (`L15, L50-105`) | `cast_active: bool` 排他锁；仅持有单一 `_presenter` | 拆除 `cast_active` 锁；分别维护 `_active_phenomena` 与**脱离 `cast` 存活的 `_world_bound_entities`（按 `world_id + generation` 绑定）**，让冰柱/碎石脱离原 `cast` 后仍持续响应新碰撞（`P0-T03`）。 |
| [`spell_readout_presenter.gd`](../../../game/art_kit/spells/spell_readout_presenter.gd) (`L327-403`) | 单一 `_plan / _cast_id`；`retire()` 调 `_restore_environment()` 恢复全场光照 | 拆分为每现象独立状态轨 + **全局导演仲裁代理**；现象退场仅归还其自身注册的光照/相机/混音令牌，绝不关闭仍在运行的其它现象环境光与低通（`P0-T02`）。 |
| [`form_carrier_pool.gd`](../../../game/art_kit/spells/form_carrier_pool.gd) (`L19-45, L336-367`) | 按局部键值复用未完全隔离施法实例；`retire()` `0.46s` 全局缩放 | 每个槽位携带 `lease_id + lease_generation + owner_phenomenon_id`；彻底删除 `0.46s` 缩放退场，仅在绑定 `C` 原子 `visual_settled` 后归还并递增 `lease_generation`。 |
| [`lifecycle_effect_pool.gd`](../../../game/art_kit/spells/lifecycle_effect_pool.gd) (`L15-32, L119-140`) | 依靠单一全局 `_epoch` 区分施法 | 改用每槽 `lease_id + lease_generation` + `phenomenon_id` 校验；旧现象延迟到达或已过期句柄严格拒绝写入新复用槽位（`P0-T04`）。 |
| `StyleLightRig / StyleCameraRig / S14` | 直接覆写主光强度或全局截止频率 | 升级为多令牌按权重/优先级合并输出，保证 `E10 / E11 / E12 / E14` 多术共存连续无跳变。 |

### 2.2 部分固体成立拆工：`P0c` vs `GS1-WL`

- **`P0c`（纯表现接口，不碰物理结算）**：仅验证预制分块几何、断面槽与 `atom.C01` 五接口艺术生长采样映射。
- **`GS1-WL`（`GS1` 前置世界能力，改 `world_law/proxies/rigid_proxy.gd` 与 `world_ledger.gd`）**：实现增量固体成立事务——每次增量增长同步提交水量扣除（整数 `mg`）、已成立体积质量累加、自定义 `center_of_mass` 重算、转动惯量更新与对应 `CollisionShape3D` 激活，通过 `solid_establishment` 只读发布（`P0-T06`）。

### 2.3 P0 新增九项底座架构验收清单（`P0-T01 .. P0-T09`）

与现有 `G01–G16` 反事实总纲并列，作为 **`P0b–P0d` 收官强制门禁**：

| 用例 ID | 验收断言 | 对应解决的风险 |
|---|---|---|
| **`P0-T01`** | 同一 DAG 同时施放两次，相同局部 `process_id` 的快照、载体与反馈完全按 `phenomenon_id` 隔离，互不串线。 | 消除 `step_id` 同名覆盖 |
| **`P0-T02`** | 施法 A 结束退场时，同时在场的施法 B 的主体轮廓、动态主光（`E11`）、镜头（`E09/E10`）、低通压场（`E14`）与音效完全不受影响。 | 消除 `_restore_environment()` 误杀 |
| **`P0-T03`** | 脱离原 `cast_id` 留存在场的冰体/碎石（`world_id`），在原施法彻底结束后仍能被后续碰撞（`C10`）、二次牵引（`C16`）或融解（`C21`）正确更新表现。 | 落实 `world_id` 持久绑定 |
| **`P0-T04`** | 视觉/音频槽位提前复用后，原租约残留或延迟送达的旧事件被 `lease_generation` 校验安全拦截，绝不污染新槽位状态。 | 消除池化串味与鬼影 |
| **`P0-T05`** | 相同 `event_id` 的重复回执只触发一次一次性 `D` 反馈，而同位置连续递进的快照更新不会被错误去重丢帧。 | 兼顾不漏帧与不重播 |
| **`P0-T06`** | 部分固体成立至 `25% / 55% / 85%` 打断时，世界侧扣料 `mg`、刚体总质量、实测质心、激活碰撞域、接缝及 `C01` 视觉前沿五者精确一致。 | 堵死 `rigid_proxy` 质量悖论 |
| **`P0-T07`** | 当故意制造「载体/表现不兼容」、「必需只读快照缺失」、「世界尚未实现对应能力」三类故障时，日志与工作台分别输出准确诊断标签，严禁静默失败或报错成同一句话。 | 排障可观测性 |
| **`P0-T08`** | 人为压满视觉池/粒子池触发枯竭后，系统按既定优雅降级策略安全回退并记录 `pool_miss`，绝不因此改写世界物理结算、碰撞或隐藏危险边界。 | 守住世界权威不可侵 |
| **`P0-T09`** | 完成区域预热后实测单次及并发施法：`new_expensive_resources_during_cast == 0`（无新建 Node/Mesh/Material/Collision），同时采集真实 M6 1080p Metal 的 CPU/GPU P50/P95/Max 帧时。 | 拒绝仅靠“池容量没涨”自欺 |

---

## 三、双轨签字解决 `P1 / P2` 循环依赖与各期精确验收范围

1. **解决 `P1` 泥浆依赖矛盾**：`GS4_water_mud` 中的 **`B04, C03, C08, D04, D05`** 依赖 `world_capability_p2`（`ViscoplasticMudProxy`）。按第 0.3 节双轨状态机，它们在 `P1-GS` 阶段于 `Atomic Studio` `[SYNTHETIC SAMPLE]` 完成去色对比与连续性打磨后即可合法取得 **`art_approved`**，**不阻碍 `P1` 收官与进入 `P2`**；待 `P2B` 世界端 `ViscoplasticMudProxy` 完成后再升级为 `world_integrated` → **`production_ready`**。
2. **`P1` 语料精确范围对齐**：与 [corpus_coverage_v2.json](corpus_coverage_v2.json) 计算严格一致，只靠 `P1` 已建成资产即可全链路打通的 6 题标准语料为：
   - **`J01`（三石归掌）**、**`J08`（借水立冰）**、**`J10`（分水辟径）**、**`A01`（指石来掌）**、**`A02`（择石弃铁）**、**`A05`（起石悬投）**，外加未见组合盲测 **`U05`**（55% 断弧崩裂再投）。
   - *注*：由于 `atom.C34.d`（多关节驱策步态）已拆入 `P2` 且木/铁/金石纹部分在 `P2/P3`，`J13` 与 `T15` 归入 `P3`/`P2` 收官，不再错误宣称为 `P1` 语料。

---

## 四、旧资产台账（`v1.1`）→ 新五库（`v2.0`）迁移对照表

> 迁移纪律：旧 [catalog.md](../../catalog.md) 与 [ledger.csv](../../ledger.csv) 保留作历史档案索引；在对应新资产未达 `production_ready` 前不直接删旧运行资源：

| 旧体系类别（`v1.1` 共 266 项 + `atoms_v0_4`） | v2.0 精确去向 | 说明 |
|---|---|---|
| `F01–F18` 主体母体（17）+ 族内动画（79） | 拆入 **`atom.A01–A16`** + **`atom.C01–C36`** | 剥离 `F03` 银青色与 `F11` 水底方块；提取可用廓形网格与断面槽。 |
| `H01–H05` 宿主（5）+ 演出（16） | 并入 **`atom.A15`** + **`C09/C10/C16/C34`** + **`E17–E19`** | 保留真实刚体原体碰撞，活体反馈升级为承受者原子 `E17–E19`。 |
| `H06–H08` 非实体协议（12） | 拆入 **`atom.A12/A14/B14`** + **`C11/C12/C19/C29/C30`** | 以读数 `relation_custody / perceptual_channel` 驱动。 |
| `P01–P24` 表现包（21） | 收束为 **`atom.B01–B15`（15 项）** | 合并同源介质，新增高粘泥浆 `B04` 与联结咬合 `B15`。 |
| `TR01–TR16`（16）+ `X01–X21`（21）+ `atoms_v0_4`（8） | 归入 **`atom.C*` / `atom.D01–D14`** | `irregular_fracture_cavity` 归 `D08`；`X13` 归 `D11`；`X07` 归 `D01/D13`。 |
| `B01–B16` 动作（16）+ `D01–D03`（3）+ `S01–S16` | 重制整合入 **`atom.E01–E19`（19 项）** | 彻底废弃基于 `Idle_Loop` 的手 K 脚本；`S14` 保留为共享音频总线。 |
| `C01–C12` 曲线（12）+ `M01–M20` 模式（20）+ `F10`（6）+ `X22` + `D04–D08` | **降级为底层基础设施** | 采用 **`curve.C01..C12` / `mode.M01..M20`** 独立命名空间，不与 `atom.*` 混淆。 |

---

## 五、16 项「绝对禁止发生」全系统验收矩阵（`G01–G16`）

*(保留完整 `G01–G16` 条目与 [corpus_coverage_matrix.md](corpus_coverage_matrix.md) L3/L4 实机验证挂钩，并在实景闭环前一律不得标记 `L3/L4` 完成：)*

| 编号 | 测试情景 | 必须观测到的正确现象 | 绝对禁止发生的反例 |
|---|---|---|---|
| **G01** | 冰弧增量生长 `25% / 55% / 85%` 中断 | `WorldLaw` 已成立预切冰块（含精确质量/质心/碰撞）留在现场，前端停长。 | 补齐未生成段、假碰撞、质量质心错位、或整弧缩没。 |
| **G02** | 冰弧 / 浮石中途解除控制 | 仅退控制丝光（`E06+C09`），脱离 `cast` 由 `world_id` 绑定继续依 Jolt 坠地且可再抓取。 | 撤法碎裂、线性淡出或随 `cast_id` 销毁。 |
| **G03** | 冰弧低速擦碰 vs 高速重撞 | 低速仅出 `D06` 细屑刮擦；高速重撞超限才触发 `C10+D08` 真分裂。 | 只要 `medium == ice` 一碰就炸碎。 |
| **G04** | 水渠原位结冰（含横石板与分段 `J08/T03`） | 从液面辐射向下凝结；遇顶板停在真实净空；未冻段照常流动。 | 水底长出矩形冰盒、穿顶板或干地生冰。 |
| **G05** | 同形同量清水 vs 泥浆解除支撑（去色盲测） | 水薄尖拉丝成亮湿膜（`D03`）；泥钝厚坍缩成厚泥滩（`D05`）。 | 泥浆只是棕色水，或用平面贴花假冒厚泥堆。 |
| **G06** | 气弧部分撞柱、半侧开放穿过 | 被挡 `segment` 原地 `C06+D01` 涡散，开放段 `C05` 继续前进交付。 | 全弧同帧爆炸或整条缩小。 |
| **G07** | 气弧空放耗尽 vs 正中骑士 | 空放仅播 `C06` 自然耗散，零火花；正中按真实冲量触发 `E17/E18`。 | 未碰物体就在末端假爆、震屏或冒火星。 |
| **G08** | 岩石聚拢悬投（`J01/A05`）与 `min_count` 边界 | 至多 3 块且仅 2 块时拉 2 块；要求必须足 3 块时仅 2 块直接起势拒止（`E07`）。 | 鼠标死绑平移，或凭空刷第 3 块假石凑数。 |
| **G09** | 承受光幕 vs 纯光学幕受撞 | 承受幕依 `load_ratio` 出现 `C24+D11` 挠曲应力；纯光学幕零报警零挡物。 | 纯遮光/幻象幕冒承载裂纹或弹回飞石。 |
| **G10** | 压力波触发下游冻结 / 引燃 | 飞行波前始终是 `A03+B06` 空气前沿；到场有水/可燃物才启动下游 `C20/C13`。 | 发射端把空气波偷染成实冰刀或火焰。 |
| **G11** | 多现象与多 `cast` 同场并存交接 | 满足 `P0-T01..T04`，结束前术不清除后术主光/低通或地上留存物。 | `can_begin_presentation()` 拒收新术或误删留存物。 |
| **G12** | 压缩核缺料与零储备解封（`A07/J16`） | 迟到外石不入核账；止势无碰撞时解封平顺坠落静默无声。 | 无物料画假石核，或 `0 J` 放空气冲击波。 |
| **G13** | 导电 / 黏网 / 桥墩局部断开（`J06/J09/J11`） | 仅断口之后或失支段失效掉落，完好支路与锚点不动。 | 砸断一处导致全网熄灭或跨干石跳电弧。 |
| **G14** | 寄托宿主毁损与沉默界域（`J14/J15`） | 毁柱立即清零刻文；沉默域仅压暗外术关系而不删天然岩石/寒冰。 | 宿主碎后仍响警报，或沉默场删真实冰块。 |
| **G15** | 池复用与区域卸载（含 `P0-T04`） | `lease_generation` 拦截旧事件；连续重播无残影；持久世界物还在。 | 池回收删掉世界物理体或鬼影污染新槽。 |
| **G16** | 冻结合同后盲测 `U01–U06` 与降级诊断 | 零硬编码分支；世界合法但缺艺术覆盖时按 `P0-T07` 输出中性轮廓与诊断标签。 | 为跑通单题悄悄在 `shader/runner` 写特判。 |

---

## 六、单工作区并发所有权（严格收敛）

- **`P0b` 唯一纵向所有权**：在 `P0b` 阶段，跨 `admitted_spell_session / dsl_spell_adapter / readout_bus / stage / presenter / pools / 导演令牌` 的四重身份打通必须由**同一纵向工程通道**统一交付并跑过 `P0-T01..T09`，严禁拆给多个代理并行改写接口；
- **`docs/v0.3/` 与 `tools/magic_dsl_v0_3/`** 维持 `0 diff` 绝对冻结，提交推送均经唯一 `Gate` 核验后执行。
