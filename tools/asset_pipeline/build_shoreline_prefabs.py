"""Generates 10 L2 Godot .tscn Prefabs in game/art_kit/architecture/shoreline/prefabs/
by instancing ONLY L1 .tscn modules (ZERO new .glb files, ZERO baked vegetation).

Run:
  python3 tools/asset_pipeline/build_shoreline_prefabs.py
"""
from math import cos, pi, sin
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PREFAB_DIR = ROOT / "game/art_kit/architecture/shoreline/prefabs"
BASE_RES = "res://art_kit/architecture/shoreline/"

L1_PATHS = {
    # kit_masonry (21)
    "ArchOculusQuarter": BASE_RES + "kit_masonry/ArchOculusQuarter.tscn",
    "ArchPointed3m": BASE_RES + "kit_masonry/ArchPointed3m.tscn",
    "ArchPointedCantileverStub": BASE_RES + "kit_masonry/ArchPointedCantileverStub.tscn",
    "ColumnButtressShaft4m": BASE_RES + "kit_masonry/ColumnButtressShaft4m.tscn",
    "CorniceFrieze3m": BASE_RES + "kit_masonry/CorniceFrieze3m.tscn",
    "FlyingButtressArm": BASE_RES + "kit_masonry/FlyingButtressArm.tscn",
    "MasonryAshlarBlock": BASE_RES + "kit_masonry/MasonryAshlarBlock.tscn",
    "MasonryFallenVoussoir": BASE_RES + "kit_masonry/MasonryFallenVoussoir.tscn",
    "ParapetBalustrade3m": BASE_RES + "kit_masonry/ParapetBalustrade3m.tscn",
    "PierCorbelCapital": BASE_RES + "kit_masonry/PierCorbelCapital.tscn",
    "PierPlinthBase": BASE_RES + "kit_masonry/PierPlinthBase.tscn",
    "ReliefAstrolabeSeal": BASE_RES + "kit_masonry/ReliefAstrolabeSeal.tscn",
    "RoofGable3m": BASE_RES + "kit_masonry/RoofGable3m.tscn",
    "SconceCorbelBracket": BASE_RES + "kit_masonry/SconceCorbelBracket.tscn",
    "SpireFacetBroken": BASE_RES + "kit_masonry/SpireFacetBroken.tscn",
    "SpireFacetTall": BASE_RES + "kit_masonry/SpireFacetTall.tscn",
    "SpirePinnacleCone": BASE_RES + "kit_masonry/SpirePinnacleCone.tscn",
    "TraceryQuatrefoilMedallion": BASE_RES + "kit_masonry/TraceryQuatrefoilMedallion.tscn",
    "WallAshlar3m": BASE_RES + "kit_masonry/WallAshlar3m.tscn",
    "WallAshlarBreached3m": BASE_RES + "kit_masonry/WallAshlarBreached3m.tscn",
    "WallBlindLancet3m": BASE_RES + "kit_masonry/WallBlindLancet3m.tscn",
    # kit_waterworks (6)
    "CanalJunctionHub3m": BASE_RES + "kit_waterworks/CanalJunctionHub3m.tscn",
    "CanalRunnelStraight3m": BASE_RES + "kit_waterworks/CanalRunnelStraight3m.tscn",
    "CanalSpoutLip": BASE_RES + "kit_waterworks/CanalSpoutLip.tscn",
    "PaverFlagstoneTile3m": BASE_RES + "kit_waterworks/PaverFlagstoneTile3m.tscn",
    "StairCheekParapet": BASE_RES + "kit_waterworks/StairCheekParapet.tscn",
    "StairFlight3m": BASE_RES + "kit_waterworks/StairFlight3m.tscn",
    # kit_geology (6)
    "RockBasaltColumnCluster": BASE_RES + "kit_geology/RockBasaltColumnCluster.tscn",
    "RockShaleCliffMassif": BASE_RES + "kit_geology/RockShaleCliffMassif.tscn",
    "RockShaleStrataLedge": BASE_RES + "kit_geology/RockShaleStrataLedge.tscn",
    "RockTalusBoulderM": BASE_RES + "kit_geology/RockTalusBoulderM.tscn",
    "RockTalusCobblesS": BASE_RES + "kit_geology/RockTalusCobblesS.tscn",
    "TravertinePoolBasin": BASE_RES + "kit_geology/TravertinePoolBasin.tscn",
}


def mat3_mul(a, b):
    return [
        [sum(a[r][k] * b[k][c] for k in range(3)) for c in range(3)]
        for r in range(3)
    ]


def xform_trs(pos=(0.0, 0.0, 0.0), rot_xyz=(0.0, 0.0, 0.0), scale=(1.0, 1.0, 1.0)):
    """Build Godot 4 Transform3D(Basis, origin) string in YXZ intrinsic Euler order."""
    rx, ry, rz = rot_xyz
    cx, sx = cos(rx), sin(rx)
    cy, sy = cos(ry), sin(ry)
    cz, sz = cos(rz), sin(rz)

    mx = [[1.0, 0.0, 0.0], [0.0, cx, -sx], [0.0, sx, cx]]
    my = [[cy, 0.0, sy], [0.0, 1.0, 0.0], [-sy, 0.0, cy]]
    mz = [[cz, -sz, 0.0], [sz, cz, 0.0], [0.0, 0.0, 1.0]]
    # Standard Godot Basis Euler order YXZ = Ry * Rx * Rz
    r_mat = mat3_mul(mat3_mul(my, mx), mz)
    # Apply local scale per column: Basis = R * diag(sx, sy, sz)
    m = [
        [r_mat[row][col] * scale[col] for col in range(3)]
        for row in range(3)
    ]
    ox, oy, oz = pos
    # Godot 4 .tscn Transform3D serializes Basis in ROW-MAJOR order:
    # (basis.x.x, basis.y.x, basis.z.x, basis.x.y, basis.y.y, basis.z.y, basis.x.z, basis.y.z, basis.z.z, ox, oy, oz)
    return (
        f"Transform3D("
        f"{m[0][0]:.5f}, {m[0][1]:.5f}, {m[0][2]:.5f}, "
        f"{m[1][0]:.5f}, {m[1][1]:.5f}, {m[1][2]:.5f}, "
        f"{m[2][0]:.5f}, {m[2][1]:.5f}, {m[2][2]:.5f}, "
        f"{ox:.4f}, {oy:.4f}, {oz:.4f})"
    )


def write_prefab(name, items):
    """Write a pure .tscn L2 assembly referencing only L1 .tscn scenes."""
    used_types = []
    for _, l1_key, _, _, _ in items:
        if l1_key not in used_types:
            used_types.append(l1_key)
    ext_map = {k: str(i + 1) for i, k in enumerate(used_types)}

    lines = [
        f"[gd_scene load_steps={len(used_types) + 1} format=3]",
        "",
    ]
    for k in used_types:
        lines.append(f'[ext_resource type="PackedScene" path="{L1_PATHS[k]}" id="{ext_map[k]}"]')
    lines.append("")
    lines.append(f'[node name="{name}" type="Node3D"]')
    lines.append("")
    for node_name, l1_key, pos, rot, scl in items:
        lines.append(f'[node name="{node_name}" parent="." instance=ExtResource("{ext_map[l1_key]}")]')
        if pos != (0.0, 0.0, 0.0) or rot != (0.0, 0.0, 0.0) or scl != (1.0, 1.0, 1.0):
            lines.append(f"transform = {xform_trs(pos, rot, scl)}")
        lines.append("")

    PREFAB_DIR.mkdir(parents=True, exist_ok=True)
    (PREFAB_DIR / f"{name}.tscn").write_text("\n".join(lines), encoding="utf-8")


# ---------------------------------------------------------------------------
# Prefab Definitions (10 L2 Prefabs)
# ---------------------------------------------------------------------------
def build_prefabs():
    # 1. Prefab_SeawardGatePier (~3.6 x 3.6 m base, ~13.7 m beacon pier)
    write_prefab("Prefab_SeawardGatePier", [
        ("PlinthBase", "PierPlinthBase", (0.0, 0.0, 0.0), (0.0, 0.0, 0.0), (1.25, 1.0, 1.25)),
        ("ShaftLower", "ColumnButtressShaft4m", (0.0, 0.80, 0.0), (0.0, 0.0, 0.0), (1.18, 1.0, 1.18)),
        ("CapitalMid", "PierCorbelCapital", (0.0, 4.80, 0.0), (0.0, 0.0, 0.0), (1.08, 1.0, 1.08)),
        ("ShaftUpper", "ColumnButtressShaft4m", (0.0, 5.85, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("CapitalTop", "PierCorbelCapital", (0.0, 9.85, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("CrownCone", "SpirePinnacleCone", (0.0, 10.90, 0.0), (0.0, 0.0, 0.0), (1.25, 1.0, 1.25)),
        ("SealFront", "ReliefAstrolabeSeal", (0.0, 2.75, 0.72), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("SealBack", "ReliefAstrolabeSeal", (0.0, 2.75, -0.72), (0.0, pi, 0.0), (1.0, 1.0, 1.0)),
        ("SconceFront", "SconceCorbelBracket", (0.0, 1.65, 0.70), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
    ])

    # 2. Prefab_CloisterBlindBay (6.00 m wide tileable gallery bay, dx = 6.00 m)
    write_prefab("Prefab_CloisterBlindBay", [
        ("PaverBackL", "PaverFlagstoneTile3m", (-1.50, 0.0, -0.30), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("PaverBackR", "PaverFlagstoneTile3m", (1.50, 0.0, -0.30), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("PaverFrontL", "PaverFlagstoneTile3m", (-1.50, 0.0, 2.70), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("PaverFrontR", "PaverFlagstoneTile3m", (1.50, 0.0, 2.70), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("CanalL", "CanalRunnelStraight3m", (-1.50, 0.0, 3.45), (0.0, pi * 0.5, 0.0), (1.0, 1.0, 1.0)),
        ("CanalR", "CanalRunnelStraight3m", (1.50, 0.0, 3.45), (0.0, pi * 0.5, 0.0), (1.0, 1.0, 1.0)),
        ("BlindWallL", "WallBlindLancet3m", (-1.50, 0.0, -1.50), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("BlindWallR", "WallBlindLancet3m", (1.50, 0.0, -1.50), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("RearPierL", "ColumnButtressShaft4m", (-3.00, 0.0, -1.65), (0.0, 0.0, 0.0), (0.85, 0.90, 0.85)),
        ("RearPierC", "ColumnButtressShaft4m", (0.00, 0.0, -1.65), (0.0, 0.0, 0.0), (0.85, 0.90, 0.85)),
        ("RearPierR", "ColumnButtressShaft4m", (3.00, 0.0, -1.65), (0.0, 0.0, 0.0), (0.85, 0.90, 0.85)),
        ("RearCorniceL", "CorniceFrieze3m", (-1.50, 3.60, -1.50), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("RearCorniceR", "CorniceFrieze3m", (1.50, 3.60, -1.50), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("RearParapetL", "ParapetBalustrade3m", (-1.50, 4.56, -1.50), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("RearParapetR", "ParapetBalustrade3m", (1.50, 4.56, -1.50), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("FrontPlinthL", "PierPlinthBase", (-3.00, 0.0, 1.50), (0.0, 0.0, 0.0), (0.82, 1.0, 0.82)),
        ("FrontPlinthC", "PierPlinthBase", (0.00, 0.0, 1.50), (0.0, 0.0, 0.0), (0.82, 1.0, 0.82)),
        ("FrontPlinthR", "PierPlinthBase", (3.00, 0.0, 1.50), (0.0, 0.0, 0.0), (0.82, 1.0, 0.82)),
        ("FrontPierL", "ColumnButtressShaft4m", (-3.00, 0.80, 1.50), (0.0, 0.0, 0.0), (0.88, 0.70, 0.88)),
        ("FrontPierC", "ColumnButtressShaft4m", (0.00, 0.80, 1.50), (0.0, 0.0, 0.0), (0.88, 0.70, 0.88)),
        ("FrontPierR", "ColumnButtressShaft4m", (3.00, 0.80, 1.50), (0.0, 0.0, 0.0), (0.88, 0.70, 0.88)),
        ("FrontArchL", "ArchPointed3m", (-1.50, 0.80, 1.50), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("FrontArchR", "ArchPointed3m", (1.50, 0.80, 1.50), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("FrontCorniceL", "CorniceFrieze3m", (-1.50, 3.60, 1.50), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("FrontCorniceR", "CorniceFrieze3m", (1.50, 3.60, 1.50), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("FrontParapetL", "ParapetBalustrade3m", (-1.50, 4.56, 1.82), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("FrontParapetR", "ParapetBalustrade3m", (1.50, 4.56, 1.82), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("CenterSeal", "ReliefAstrolabeSeal", (0.0, 2.75, 2.02), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
    ])

    # 3. Prefab_CloisterPortalBay (6.00 m wide monumental gatehouse bay)
    write_prefab("Prefab_CloisterPortalBay", [
        ("PaverBackL", "PaverFlagstoneTile3m", (-1.50, 0.0, -0.30), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("PaverBackR", "PaverFlagstoneTile3m", (1.50, 0.0, -0.30), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("PaverFrontL", "PaverFlagstoneTile3m", (-1.50, 0.0, 2.70), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("PaverFrontR", "PaverFlagstoneTile3m", (1.50, 0.0, 2.70), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("CanalHub", "CanalJunctionHub3m", (0.0, 0.0, 3.45), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("CanalWingL", "CanalRunnelStraight3m", (-2.25, 0.0, 3.45), (0.0, pi * 0.5, 0.0), (1.0, 1.0, 0.50)),
        ("CanalWingR", "CanalRunnelStraight3m", (2.25, 0.0, 3.45), (0.0, pi * 0.5, 0.0), (1.0, 1.0, 0.50)),
        ("RearArch", "ArchPointed3m", (0.0, 0.80, -1.50), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("RearWingL", "WallAshlar3m", (-2.10, 0.0, -1.50), (0.0, 0.0, 0.0), (0.60, 1.0, 1.0)),
        ("RearWingR", "WallAshlar3m", (2.10, 0.0, -1.50), (0.0, 0.0, 0.0), (0.60, 1.0, 1.0)),
        ("PortalPlinthL", "PierPlinthBase", (-2.10, 0.0, 1.65), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("PortalPlinthR", "PierPlinthBase", (2.10, 0.0, 1.65), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("PortalShaftL", "ColumnButtressShaft4m", (-2.10, 0.80, 1.65), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("PortalShaftR", "ColumnButtressShaft4m", (2.10, 0.80, 1.65), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("PortalCapL", "PierCorbelCapital", (-2.10, 4.80, 1.65), (0.0, 0.0, 0.0), (0.95, 1.0, 0.95)),
        ("PortalCapR", "PierCorbelCapital", (2.10, 4.80, 1.65), (0.0, 0.0, 0.0), (0.95, 1.0, 0.95)),
        ("PortalConeL", "SpirePinnacleCone", (-2.10, 5.85, 1.65), (0.0, 0.0, 0.0), (1.05, 1.0, 1.05)),
        ("PortalConeR", "SpirePinnacleCone", (2.10, 5.85, 1.65), (0.0, 0.0, 0.0), (1.05, 1.0, 1.05)),
        ("PortalArch", "ArchPointed3m", (0.0, 1.20, 1.50), (0.0, 0.0, 0.0), (1.0, 1.0, 1.12)),
        ("PortalCornice", "CorniceFrieze3m", (0.0, 4.00, 1.50), (0.0, 0.0, 0.0), (1.12, 1.0, 1.0)),
        ("PortalGable", "RoofGable3m", (0.0, 4.96, 1.50), (0.0, 0.0, 0.0), (1.12, 1.0, 1.0)),
        ("PortalRose", "TraceryQuatrefoilMedallion", (0.0, 5.25, 2.04), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("SconceL", "SconceCorbelBracket", (-2.10, 1.85, 2.24), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("SconceR", "SconceCorbelBracket", (2.10, 1.85, 2.24), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
    ])

    # 4. Prefab_BrokenClerestoryBay (6.00 m wide ruined open-sky two-tier bay)
    write_prefab("Prefab_BrokenClerestoryBay", [
        ("PaverBackL", "PaverFlagstoneTile3m", (-1.50, 0.0, -0.30), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("PaverBackR", "PaverFlagstoneTile3m", (1.50, 0.0, -0.30), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("PaverFrontL", "PaverFlagstoneTile3m", (-1.50, 0.0, 2.70), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("PaverFrontR", "PaverFlagstoneTile3m", (1.50, 0.0, 2.70), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("RearWallIntact", "WallAshlar3m", (-1.50, 0.0, -1.50), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("RearWallBreach", "WallAshlarBreached3m", (1.50, 0.0, -1.50), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("RearCorniceL", "CorniceFrieze3m", (-1.50, 3.60, -1.50), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("FrontPlinthL", "PierPlinthBase", (-3.00, 0.0, 1.50), (0.0, 0.0, 0.0), (0.88, 1.0, 0.88)),
        ("FrontPlinthC", "PierPlinthBase", (0.00, 0.0, 1.50), (0.0, 0.0, 0.0), (0.84, 1.0, 0.84)),
        ("FrontPierL", "ColumnButtressShaft4m", (-3.00, 0.80, 1.50), (0.0, 0.0, 0.0), (0.90, 0.70, 0.90)),
        ("FrontPierC", "ColumnButtressShaft4m", (0.00, 0.80, 1.50), (0.0, 0.0, 0.0), (0.88, 0.70, 0.88)),
        ("FrontArchL", "ArchPointed3m", (-1.50, 0.80, 1.50), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("FrontStubR", "ArchPointedCantileverStub", (1.50, 0.80, 1.50), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("FrontCorniceL", "CorniceFrieze3m", (-1.50, 3.60, 1.50), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("ClerestoryPier", "ColumnButtressShaft4m", (-2.85, 4.56, 1.50), (0.0, 0.0, 0.0), (0.78, 0.85, 0.78)),
        ("ClerestoryStub", "ArchPointedCantileverStub", (-1.35, 5.15, 1.50), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("OuterButtressPlinth", "PierPlinthBase", (-5.80, 0.0, 1.50), (0.0, 0.0, 0.0), (0.90, 1.0, 0.90)),
        ("OuterButtressShaft", "ColumnButtressShaft4m", (-5.80, 0.80, 1.50), (0.0, 0.0, 0.0), (0.85, 0.85, 0.85)),
        ("OuterButtressCap", "SpirePinnacleCone", (-5.80, 4.20, 1.50), (0.0, 0.0, 0.0), (0.85, 0.85, 0.85)),
        ("FlyingButtress", "FlyingButtressArm", (-5.80, 4.00, 1.50), (0.0, 0.0, 0.0), (0.92, 0.92, 0.92)),
        ("RubbleVoussoir1", "MasonryFallenVoussoir", (1.20, 0.0, 0.70), (0.0, 0.65, 0.0), (1.0, 1.0, 1.0)),
        ("RubbleVoussoir2", "MasonryFallenVoussoir", (2.15, 0.0, 1.85), (0.0, -1.10, 0.0), (1.0, 1.0, 1.0)),
        ("RubbleVoussoir3", "MasonryFallenVoussoir", (0.75, 0.0, 2.35), (0.0, 2.15, 0.0), (0.9, 0.9, 0.9)),
        ("RubbleAshlar1", "MasonryAshlarBlock", (1.65, 0.0, 0.15), (0.0, 0.40, 0.0), (1.0, 1.0, 1.0)),
        ("RubbleAshlar2", "MasonryAshlarBlock", (2.35, 0.0, 0.55), (0.0, 1.25, 0.0), (1.0, 1.0, 1.0)),
        ("RubbleAshlar3", "MasonryAshlarBlock", (1.35, 0.36, 0.25), (0.0, -0.35, 0.0), (0.95, 0.95, 0.95)),
    ])

    # 5. Prefab_SunkenAstrolabePier (~4.8 x 4.8 m base, ~12.2 m 4-sided lake tower)
    write_prefab("Prefab_SunkenAstrolabePier", [
        ("SubmergedPlinth", "PierPlinthBase", (0.0, 0.0, 0.0), (0.0, 0.0, 0.0), (2.25, 1.40, 2.25)),
        ("CoreShaft", "ColumnButtressShaft4m", (0.0, 1.12, 0.0), (0.0, 0.0, 0.0), (1.45, 1.0, 1.45)),
        ("CornerNW", "ColumnButtressShaft4m", (-1.15, 1.12, -1.15), (0.0, 0.0, 0.0), (0.78, 1.0, 0.78)),
        ("CornerNE", "ColumnButtressShaft4m", (1.15, 1.12, -1.15), (0.0, 0.0, 0.0), (0.78, 1.0, 0.78)),
        ("CornerSW", "ColumnButtressShaft4m", (-1.15, 1.12, 1.15), (0.0, 0.0, 0.0), (0.78, 1.0, 0.78)),
        ("CornerSE", "ColumnButtressShaft4m", (1.15, 1.12, 1.15), (0.0, 0.0, 0.0), (0.78, 1.0, 0.78)),
        ("BeltCapital", "PierCorbelCapital", (0.0, 5.12, 0.0), (0.0, 0.0, 0.0), (2.05, 1.0, 2.05)),
        ("SpoutSouth", "CanalSpoutLip", (0.0, 5.18, 1.72), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("SpoutNorth", "CanalSpoutLip", (0.0, 5.18, -1.72), (0.0, pi, 0.0), (1.0, 1.0, 1.0)),
        ("SpoutEast", "CanalSpoutLip", (1.72, 5.18, 0.0), (0.0, pi * 0.5, 0.0), (1.0, 1.0, 1.0)),
        ("SpoutWest", "CanalSpoutLip", (-1.72, 5.18, 0.0), (0.0, -pi * 0.5, 0.0), (1.0, 1.0, 1.0)),
        ("SealS", "ReliefAstrolabeSeal", (0.0, 3.05, 0.92), (0.0, 0.0, 0.0), (1.15, 1.15, 1.15)),
        ("SealN", "ReliefAstrolabeSeal", (0.0, 3.05, -0.92), (0.0, pi, 0.0), (1.15, 1.15, 1.15)),
        ("SealE", "ReliefAstrolabeSeal", (0.92, 3.05, 0.0), (0.0, pi * 0.5, 0.0), (1.15, 1.15, 1.15)),
        ("SealW", "ReliefAstrolabeSeal", (-0.92, 3.05, 0.0), (0.0, -pi * 0.5, 0.0), (1.15, 1.15, 1.15)),
        ("LanternArchS", "ArchPointed3m", (0.0, 6.17, 1.15), (0.0, 0.0, 0.0), (0.78, 0.92, 0.78)),
        ("LanternArchN", "ArchPointed3m", (0.0, 6.17, -1.15), (0.0, pi, 0.0), (0.78, 0.92, 0.78)),
        ("LanternArchE", "ArchPointed3m", (1.15, 6.17, 0.0), (0.0, pi * 0.5, 0.0), (0.78, 0.92, 0.78)),
        ("LanternArchW", "ArchPointed3m", (-1.15, 6.17, 0.0), (0.0, -pi * 0.5, 0.0), (0.78, 0.92, 0.78)),
        ("PinnacleNW", "SpirePinnacleCone", (-1.28, 6.17, -1.28), (0.0, 0.0, 0.0), (0.75, 0.85, 0.75)),
        ("PinnacleNE", "SpirePinnacleCone", (1.28, 6.17, -1.28), (0.0, 0.0, 0.0), (0.75, 0.85, 0.75)),
        ("PinnacleSW", "SpirePinnacleCone", (-1.28, 6.17, 1.28), (0.0, 0.0, 0.0), (0.75, 0.85, 0.75)),
        ("PinnacleSE", "SpirePinnacleCone", (1.28, 6.17, 1.28), (0.0, 0.0, 0.0), (0.75, 0.85, 0.75)),
        ("ApexSpire", "SpirePinnacleCone", (0.0, 8.70, 0.0), (0.0, 0.0, 0.0), (1.35, 1.05, 1.35)),
    ])

    # 6. Prefab_SanctuaryOculusGate (complete 4x ArchOculusQuarter circular sea gate + pylons + flying buttresses)
    write_prefab("Prefab_SanctuaryOculusGate", [
        ("OculusQ0", "ArchOculusQuarter", (0.0, 5.65, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("OculusQ1", "ArchOculusQuarter", (0.0, 5.65, 0.0), (0.0, 0.0, pi * 0.5), (1.0, 1.0, 1.0)),
        ("OculusQ2", "ArchOculusQuarter", (0.0, 5.65, 0.0), (0.0, 0.0, pi), (1.0, 1.0, 1.0)),
        ("OculusQ3", "ArchOculusQuarter", (0.0, 5.65, 0.0), (0.0, 0.0, -pi * 0.5), (1.0, 1.0, 1.0)),
        ("PylonPlinthL", "PierPlinthBase", (-6.10, 0.0, 0.0), (0.0, 0.0, 0.0), (1.55, 1.0, 1.55)),
        ("PylonPlinthR", "PierPlinthBase", (6.10, 0.0, 0.0), (0.0, 0.0, 0.0), (1.55, 1.0, 1.55)),
        ("PylonShaftL1", "ColumnButtressShaft4m", (-6.10, 0.80, 0.0), (0.0, 0.0, 0.0), (1.42, 1.0, 1.42)),
        ("PylonShaftR1", "ColumnButtressShaft4m", (6.10, 0.80, 0.0), (0.0, 0.0, 0.0), (1.42, 1.0, 1.42)),
        ("PylonCapL1", "PierCorbelCapital", (-6.10, 4.80, 0.0), (0.0, 0.0, 0.0), (1.28, 1.0, 1.28)),
        ("PylonCapR1", "PierCorbelCapital", (6.10, 4.80, 0.0), (0.0, 0.0, 0.0), (1.28, 1.0, 1.28)),
        ("PylonShaftL2", "ColumnButtressShaft4m", (-6.10, 5.85, 0.0), (0.0, 0.0, 0.0), (1.28, 1.0, 1.28)),
        ("PylonShaftR2", "ColumnButtressShaft4m", (6.10, 5.85, 0.0), (0.0, 0.0, 0.0), (1.28, 1.0, 1.28)),
        ("PylonCapL2", "PierCorbelCapital", (-6.10, 9.85, 0.0), (0.0, 0.0, 0.0), (1.16, 1.0, 1.16)),
        ("PylonCapR2", "PierCorbelCapital", (6.10, 9.85, 0.0), (0.0, 0.0, 0.0), (1.16, 1.0, 1.16)),
        ("PylonSpireL", "SpirePinnacleCone", (-6.10, 10.90, 0.0), (0.0, 0.0, 0.0), (1.25, 1.05, 1.25)),
        ("PylonSpireR", "SpirePinnacleCone", (6.10, 10.90, 0.0), (0.0, 0.0, 0.0), (1.25, 1.05, 1.25)),
        ("WingLancetL", "WallBlindLancet3m", (-7.85, 0.80, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("WingLancetR", "WallBlindLancet3m", (7.85, 0.80, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("OuterPlinthL", "PierPlinthBase", (-9.45, 0.0, 0.0), (0.0, 0.0, 0.0), (1.10, 1.0, 1.10)),
        ("OuterPlinthR", "PierPlinthBase", (9.45, 0.0, 0.0), (0.0, 0.0, 0.0), (1.10, 1.0, 1.10)),
        ("OuterShaftL", "ColumnButtressShaft4m", (-9.45, 0.80, 0.0), (0.0, 0.0, 0.0), (1.0, 1.15, 1.0)),
        ("OuterShaftR", "ColumnButtressShaft4m", (9.45, 0.80, 0.0), (0.0, 0.0, 0.0), (1.0, 1.15, 1.0)),
        ("OuterPinnacleL", "SpirePinnacleCone", (-9.45, 5.40, 0.0), (0.0, 0.0, 0.0), (0.95, 0.95, 0.95)),
        ("OuterPinnacleR", "SpirePinnacleCone", (9.45, 5.40, 0.0), (0.0, 0.0, 0.0), (0.95, 0.95, 0.95)),
        ("FlyingArmL", "FlyingButtressArm", (-9.30, 5.20, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.25)),
        ("FlyingArmR", "FlyingButtressArm", (9.30, 5.20, 0.0), (0.0, pi, 0.0), (1.0, 1.0, 1.25)),
        ("BridgeCornice1", "CorniceFrieze3m", (-4.50, 11.05, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.40)),
        ("BridgeCornice2", "CorniceFrieze3m", (-1.50, 11.05, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.40)),
        ("BridgeCornice3", "CorniceFrieze3m", (1.50, 11.05, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.40)),
        ("BridgeCornice4", "CorniceFrieze3m", (4.50, 11.05, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.40)),
        ("UpperArchL", "ArchPointed3m", (-1.50, 12.01, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.20)),
        ("UpperArchR", "ArchPointed3m", (1.50, 12.01, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.20)),
        ("UpperPierC", "ColumnButtressShaft4m", (0.0, 12.01, 0.0), (0.0, 0.0, 0.0), (0.88, 0.72, 0.88)),
        ("UpperPinnacleL", "SpirePinnacleCone", (-3.10, 12.01, 0.0), (0.0, 0.0, 0.0), (0.95, 1.0, 0.95)),
        ("UpperPinnacleR", "SpirePinnacleCone", (3.10, 12.01, 0.0), (0.0, 0.0, 0.0), (0.95, 1.0, 0.95)),
        ("ApexGable", "RoofGable3m", (0.0, 14.80, 0.0), (0.0, 0.0, 0.0), (1.20, 1.05, 1.15)),
        ("ApexRose", "TraceryQuatrefoilMedallion", (0.0, 13.55, 0.56), (0.0, 0.0, 0.0), (1.10, 1.10, 1.10)),
        ("PylonSconceL", "SconceCorbelBracket", (-6.10, 2.40, 0.92), (0.0, 0.0, 0.0), (1.1, 1.1, 1.1)),
        ("PylonSconceR", "SconceCorbelBracket", (6.10, 2.40, 0.92), (0.0, 0.0, 0.0), (1.1, 1.1, 1.1)),
    ])

    # 7. Prefab_SanctuaryRingBay (6.00 m chord reusable straight, square, OR around any circular radius!)
    write_prefab("Prefab_SanctuaryRingBay", [
        ("PlinthL", "PierPlinthBase", (-3.00, 0.0, 0.0), (0.0, 0.0, 0.0), (1.05, 1.0, 1.05)),
        ("PlinthC", "PierPlinthBase", (0.00, 0.0, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("PlinthR", "PierPlinthBase", (3.00, 0.0, 0.0), (0.0, 0.0, 0.0), (1.05, 1.0, 1.05)),
        ("LowerPierL", "ColumnButtressShaft4m", (-3.00, 0.80, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("LowerPierC", "ColumnButtressShaft4m", (0.00, 0.80, 0.0), (0.0, 0.0, 0.0), (0.95, 1.0, 0.95)),
        ("LowerPierR", "ColumnButtressShaft4m", (3.00, 0.80, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("LowerArchL", "ArchPointed3m", (-1.50, 2.00, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("LowerArchR", "ArchPointed3m", (1.50, 2.00, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("MidCorniceL", "CorniceFrieze3m", (-1.50, 4.80, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("MidCorniceR", "CorniceFrieze3m", (1.50, 4.80, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("SeawardSpout", "CanalSpoutLip", (0.0, 4.86, 0.92), (0.0, 0.0, 0.0), (0.95, 0.95, 0.95)),
        ("OuterPlinthL", "PierPlinthBase", (-3.00, 0.0, 3.20), (0.0, 0.0, 0.0), (0.95, 1.0, 0.95)),
        ("OuterPlinthR", "PierPlinthBase", (3.00, 0.0, 3.20), (0.0, 0.0, 0.0), (0.95, 1.0, 0.95)),
        ("OuterShaftL", "ColumnButtressShaft4m", (-3.00, 0.80, 3.20), (0.0, 0.0, 0.0), (0.92, 1.0, 0.92)),
        ("OuterShaftR", "ColumnButtressShaft4m", (3.00, 0.80, 3.20), (0.0, 0.0, 0.0), (0.92, 1.0, 0.92)),
        ("OuterPinnacleL", "SpirePinnacleCone", (-3.00, 4.80, 3.20), (0.0, 0.0, 0.0), (0.92, 1.0, 0.92)),
        ("OuterPinnacleR", "SpirePinnacleCone", (3.00, 4.80, 3.20), (0.0, 0.0, 0.0), (0.92, 1.0, 0.92)),
        # +pi/2 around Y maps local +X toward -Z (from z=+3.20 inward to z=0.0!)
        ("FlyArmL", "FlyingButtressArm", (-3.00, 4.40, 3.20), (0.0, pi * 0.5, 0.0), (1.0, 1.0, 1.0)),
        ("FlyArmR", "FlyingButtressArm", (3.00, 4.40, 3.20), (0.0, pi * 0.5, 0.0), (1.0, 1.0, 1.0)),
        ("UpperPierL", "ColumnButtressShaft4m", (-3.00, 5.76, 0.0), (0.0, 0.0, 0.0), (0.85, 0.72, 0.85)),
        ("UpperPierC", "ColumnButtressShaft4m", (0.00, 5.76, 0.0), (0.0, 0.0, 0.0), (0.82, 0.72, 0.82)),
        ("UpperPierR", "ColumnButtressShaft4m", (3.00, 5.76, 0.0), (0.0, 0.0, 0.0), (0.85, 0.72, 0.85)),
        ("UpperArchL", "ArchPointed3m", (-1.50, 5.76, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("UpperArchR", "ArchPointed3m", (1.50, 5.76, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("TopCorniceL", "CorniceFrieze3m", (-1.50, 8.56, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("TopCorniceR", "CorniceFrieze3m", (1.50, 8.56, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("TopParapetL", "ParapetBalustrade3m", (-1.50, 9.52, 0.34), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("TopParapetR", "ParapetBalustrade3m", (1.50, 9.52, 0.34), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
    ])

    # 8. Prefab_SanctuaryBrokenSpire (~11 x 11 m base, ~24.4 m tall octagonal crossing + hollow spire)
    spire_items = []
    r_corner = 3.45
    r_face = 3.12
    for k in range(8):
        ang_c = k * (pi / 4.0) + (pi / 8.0)
        cx, cz = r_corner * sin(ang_c), r_corner * cos(ang_c)
        spire_items.extend([
            (f"OctPlinth{k}", "PierPlinthBase", (cx, 0.0, cz), (0.0, ang_c, 0.0), (1.0, 1.0, 1.0)),
            (f"OctShaftLo{k}", "ColumnButtressShaft4m", (cx, 0.80, cz), (0.0, ang_c, 0.0), (0.95, 1.0, 0.95)),
            (f"OctCap{k}", "PierCorbelCapital", (cx, 4.80, cz), (0.0, ang_c, 0.0), (0.92, 1.0, 0.92)),
            (f"OctShaftHi{k}", "ColumnButtressShaft4m", (cx * 0.96, 5.85, cz * 0.96), (0.0, ang_c, 0.0), (0.84, 1.0, 0.84)),
            (f"OctPinnacle{k}", "SpirePinnacleCone", (cx * 1.02, 10.81, cz * 1.02), (0.0, ang_c, 0.0), (0.88, 0.95, 0.88)),
        ])
        ang_f = k * (pi / 4.0)
        fx, fz = r_face * sin(ang_f), r_face * cos(ang_f)
        spire_items.extend([
            (f"BelfryWallLo{k}", "WallBlindLancet3m", (fx, 0.80, fz), (0.0, ang_f, 0.0), (0.86, 1.10, 0.92)),
            (f"BelfryArchHi{k}", "ArchPointed3m", (fx, 5.85, fz), (0.0, ang_f, 0.0), (0.86, 1.40, 0.92)),
            (f"BelfryCornice{k}", "CorniceFrieze3m", (fx, 9.85, fz), (0.0, ang_f, 0.0), (0.90, 1.0, 0.96)),
        ])
        if k % 2 == 0:
            spire_items.append((f"LucarneGable{k}", "RoofGable3m", (fx * 0.94, 10.81, fz * 0.94), (0.0, ang_f, 0.0), (0.84, 1.0, 0.92)))
        # Hollow octagonal spire: k in {7, 0, 1} front faces broken exposing interior; k in {2..6} intact!
        facet_type = "SpireFacetBroken" if k in (7, 0, 1) else "SpireFacetTall"
        spire_items.append((f"SpireFacet{k}", facet_type, (0.0, 10.81, 0.0), (0.0, ang_f, 0.0), (1.0, 1.0, 1.0)))
    write_prefab("Prefab_SanctuaryBrokenSpire", spire_items)

    # 9. Prefab_TravertineCascade (stepped stack of TravertinePoolBasin + talus rocks)
    write_prefab("Prefab_TravertineCascade", [
        ("PoolTop", "TravertinePoolBasin", (0.0, 2.00, -2.55), (0.0, 0.12, 0.0), (1.15, 1.05, 1.15)),
        ("PoolMidL", "TravertinePoolBasin", (-1.65, 1.52, -1.05), (0.0, -0.45, 0.0), (0.96, 1.00, 0.96)),
        ("PoolMidR", "TravertinePoolBasin", (1.60, 1.32, -0.80), (0.0, 0.55, 0.0), (1.04, 1.00, 1.04)),
        ("PoolCenter", "TravertinePoolBasin", (-0.30, 0.92, 0.60), (0.0, 0.08, 0.0), (1.20, 1.02, 1.20)),
        ("PoolLowR", "TravertinePoolBasin", (1.85, 0.45, 1.85), (0.0, -0.35, 0.0), (0.92, 0.96, 0.92)),
        ("PoolLowL", "TravertinePoolBasin", (-1.35, 0.05, 2.25), (0.0, 0.42, 0.0), (1.05, 0.96, 1.05)),
        ("FlankBoulderL", "RockTalusBoulderM", (-3.15, 0.0, 0.85), (0.0, 0.65, 0.0), (1.10, 1.10, 1.10)),
        ("FlankBoulderR", "RockTalusBoulderM", (3.10, 0.0, -0.25), (0.0, -0.85, 0.0), (1.05, 1.05, 1.05)),
        ("ToeCobbles1", "RockTalusCobblesS", (0.20, 0.0, 3.35), (0.0, 0.30, 0.0), (1.15, 1.15, 1.15)),
        ("ToeCobbles2", "RockTalusCobblesS", (-2.65, 0.0, 2.95), (0.0, -1.10, 0.0), (1.05, 1.05, 1.05)),
    ])

    # 10. Prefab_ValleyCliffCluster (coherent layered coastal cliff massif + ledges + basalt + talus)
    write_prefab("Prefab_ValleyCliffCluster", [
        ("CliffMassifMain", "RockShaleCliffMassif", (-2.60, 0.0, -1.10), (0.0, 0.14, 0.0), (1.0, 1.05, 1.0)),
        ("CliffMassifFlank", "RockShaleCliffMassif", (2.85, -0.35, -0.55), (0.0, 0.32, 0.0), (0.88, 0.92, 0.88)),
        ("StrataShelfL", "RockShaleStrataLedge", (-1.85, 0.0, 2.45), (0.0, -0.20, 0.0), (1.05, 1.0, 1.05)),
        ("StrataShelfR", "RockShaleStrataLedge", (2.65, 0.55, 1.95), (0.0, 0.28, 0.0), (0.95, 0.95, 0.95)),
        ("BasaltToeL", "RockBasaltColumnCluster", (-4.85, 0.0, 2.25), (0.0, 0.45, 0.0), (1.05, 1.10, 1.05)),
        ("BasaltToeR", "RockBasaltColumnCluster", (4.95, 0.0, 2.45), (0.0, -0.60, 0.0), (0.95, 0.95, 0.95)),
        ("TalusB1", "RockTalusBoulderM", (0.15, 0.0, 3.85), (0.0, 0.40, 0.0), (1.15, 1.05, 1.15)),
        ("TalusB2", "RockTalusBoulderM", (-3.25, 0.0, 4.15), (0.0, -0.95, 0.0), (0.95, 0.95, 0.95)),
        ("TalusC1", "RockTalusCobblesS", (2.05, 0.0, 4.10), (0.0, 0.25, 0.0), (1.10, 1.10, 1.10)),
        ("TalusC2", "RockTalusCobblesS", (-1.15, 0.0, 4.45), (0.0, 1.65, 0.0), (1.00, 1.00, 1.00)),
    ])

    # 11. Prefab_BreachedAqueductSpan (10.0 m chasm bridge aligning with valley/viaduct.glb y=-3.9..+4.22m)
    write_prefab("Prefab_BreachedAqueductSpan", [
        ("PierShaftL", "ColumnButtressShaft4m", (-3.75, -3.90, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("PierShaftL2", "ColumnButtressShaft4m", (-3.75, -0.45, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("PierShaftR", "ColumnButtressShaft4m", (3.75, -3.90, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("PierShaftR2", "ColumnButtressShaft4m", (3.75, -0.45, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("ArchStubL", "ArchPointedCantileverStub", (-2.10, 0.10, 0.0), (0.0, 0.0, 0.0), (1.15, 1.15, 1.15)),
        ("ArchStubR", "ArchPointedCantileverStub", (2.10, 0.10, 0.0), (0.0, pi, 0.0), (1.15, 1.15, 1.15)),
        ("DeckCorniceL", "CorniceFrieze3m", (-3.50, 3.25, 0.0), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("DeckParapetL", "ParapetBalustrade3m", (-3.50, 4.18, 0.32), (0.0, 0.0, 0.0), (1.0, 1.0, 1.0)),
        ("DeckSpoutL", "CanalSpoutLip", (-2.00, 3.65, 0.0), (0.0, pi * 0.5, 0.0), (0.90, 0.90, 0.90)),
        ("CenterFallenPlinth", "PierPlinthBase", (-0.30, -3.90, 0.0), (0.0, 0.15, 0.0), (1.15, 1.15, 1.15)),
        ("CenterBrokenShaft", "ColumnButtressShaft4m", (-0.30, -2.85, 0.0), (0.0, 0.15, 0.08), (0.90, 0.90, 0.90)),
        ("BreachedWallR", "WallAshlarBreached3m", (3.65, 0.45, 0.0), (0.0, pi, 0.0), (1.0, 1.0, 1.0)),
    ])

    # 12. Prefab_SunkenProcessionalPillar (flat-topped Gothic blind-lancet sea monolith, ZERO spires!)
    write_prefab("Prefab_SunkenProcessionalPillar", [
        ("PlinthBase", "PierPlinthBase", (0.0, 0.0, 0.0), (0.0, 0.0, 0.0), (1.85, 1.85, 1.85)),
        ("CoreShaftLower", "ColumnButtressShaft4m", (0.0, 1.20, 0.0), (0.0, 0.0, 0.0), (1.85, 1.85, 1.85)),
        ("CoreShaftUpper", "ColumnButtressShaft4m", (0.0, 4.30, 0.0), (0.0, 0.0, 0.0), (1.75, 1.75, 1.75)),
        ("FaceSouth", "WallBlindLancet3m", (0.0, 1.20, 0.92), (0.0, 0.0, 0.0), (0.78, 0.78, 0.78)),
        ("FaceNorth", "WallBlindLancet3m", (0.0, 1.20, -0.92), (0.0, pi, 0.0), (0.78, 0.78, 0.78)),
        ("FaceEast", "WallBlindLancet3m", (0.92, 1.20, 0.0), (0.0, pi * 0.5, 0.0), (0.78, 0.78, 0.78)),
        ("FaceWest", "WallBlindLancet3m", (-0.92, 1.20, 0.0), (0.0, -pi * 0.5, 0.0), (0.78, 0.78, 0.78)),
        ("SealS", "ReliefAstrolabeSeal", (0.0, 3.65, 1.24), (0.0, 0.0, 0.0), (1.05, 1.05, 1.05)),
        ("SealN", "ReliefAstrolabeSeal", (0.0, 3.65, -1.24), (0.0, pi, 0.0), (1.05, 1.05, 1.05)),
        ("SealE", "ReliefAstrolabeSeal", (1.24, 3.65, 0.0), (0.0, pi * 0.5, 0.0), (1.05, 1.05, 1.05)),
        ("SealW", "ReliefAstrolabeSeal", (-1.24, 3.65, 0.0), (0.0, -pi * 0.5, 0.0), (1.05, 1.05, 1.05)),
        ("FlatCapital", "PierCorbelCapital", (0.0, 7.15, 0.0), (0.0, 0.0, 0.0), (1.42, 1.42, 1.42)),
    ])

    print("Generated all 12 L2 Prefab .tscn scenes in", PREFAB_DIR)


if __name__ == "__main__":
    build_prefabs()
