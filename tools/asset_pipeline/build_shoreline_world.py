"""Deterministic Generator for game/art_lab/shoreline_world/ShorelineWorld.tscn (Batch 6A/6B/6C).

Builds the 360-degree Open-World Shoreline & Sunken Sanctuary Showcase strictly from:
  - 40 L1 modular shoreline parts (kit_masonry, kit_waterworks, kit_geology, kit_flora)
  - 11 L2 pure-.tscn shoreline prefabs (prefabs/Prefab_*.tscn)
  - Astra's verified belfry/ and valley/ architectural modules (lantern, lancet, millgate, shutter, headrace, viaduct, citadel, escarpment, crags, pennon, swift)

Coordinate datum:
  - Main walkable threshold & canal avenue: y = 0.00 m
  - Sea level (MirrorSea): y = -0.32 m
  - 0 deg Seaward Sanctuary vista: -Z
  - 180 deg Inland Ruined Cloister Valley vista: +Z
"""
from math import cos, pi, sin
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
WORLD_TSCN = ROOT / "game/art_lab/shoreline_world/ShorelineWorld.tscn"

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_shoreline_prefabs import xform_trs
from build_shoreline_terrain import eval_basin_terrain

RESOURCES = {
    # L1 Masonry
    "PierPlinthBase": "res://art_kit/architecture/shoreline/kit_masonry/PierPlinthBase.tscn",
    "ColumnButtressShaft4m": "res://art_kit/architecture/shoreline/kit_masonry/ColumnButtressShaft4m.tscn",
    "PierCorbelCapital": "res://art_kit/architecture/shoreline/kit_masonry/PierCorbelCapital.tscn",
    "WallAshlar3m": "res://art_kit/architecture/shoreline/kit_masonry/WallAshlar3m.tscn",
    "WallAshlarBreached3m": "res://art_kit/architecture/shoreline/kit_masonry/WallAshlarBreached3m.tscn",
    "WallBlindLancet3m": "res://art_kit/architecture/shoreline/kit_masonry/WallBlindLancet3m.tscn",
    "ArchPointed3m": "res://art_kit/architecture/shoreline/kit_masonry/ArchPointed3m.tscn",
    "ArchPointedCantileverStub": "res://art_kit/architecture/shoreline/kit_masonry/ArchPointedCantileverStub.tscn",
    "CorniceFrieze3m": "res://art_kit/architecture/shoreline/kit_masonry/CorniceFrieze3m.tscn",
    "ParapetBalustrade3m": "res://art_kit/architecture/shoreline/kit_masonry/ParapetBalustrade3m.tscn",
    "ReliefAstrolabeSeal": "res://art_kit/architecture/shoreline/kit_masonry/ReliefAstrolabeSeal.tscn",
    "SconceCorbelBracket": "res://art_kit/architecture/shoreline/kit_masonry/SconceCorbelBracket.tscn",
    "SpirePinnacleCone": "res://art_kit/architecture/shoreline/kit_masonry/SpirePinnacleCone.tscn",
    "MasonryFallenVoussoir": "res://art_kit/architecture/shoreline/kit_masonry/MasonryFallenVoussoir.tscn",
    "MasonryAshlarBlock": "res://art_kit/architecture/shoreline/kit_masonry/MasonryAshlarBlock.tscn",
    # L1 Waterworks
    "PaverFlagstoneTile3m": "res://art_kit/architecture/shoreline/kit_waterworks/PaverFlagstoneTile3m.tscn",
    "CanalRunnelStraight3m": "res://art_kit/architecture/shoreline/kit_waterworks/CanalRunnelStraight3m.tscn",
    "CanalJunctionHub3m": "res://art_kit/architecture/shoreline/kit_waterworks/CanalJunctionHub3m.tscn",
    "CanalSpoutLip": "res://art_kit/architecture/shoreline/kit_waterworks/CanalSpoutLip.tscn",
    "WaterSpoutPlume": "res://art_kit/architecture/shoreline/kit_waterworks/WaterSpoutPlume.tscn",
    "StairFlight3m": "res://art_kit/architecture/shoreline/kit_waterworks/StairFlight3m.tscn",
    "StairCheekParapet": "res://art_kit/architecture/shoreline/kit_waterworks/StairCheekParapet.tscn",
    # L1 Geology
    "RockShaleCliffMassif": "res://art_kit/architecture/shoreline/kit_geology/RockShaleCliffMassif.tscn",
    "RockShaleStrataLedge": "res://art_kit/architecture/shoreline/kit_geology/RockShaleStrataLedge.tscn",
    "RockBasaltColumnCluster": "res://art_kit/architecture/shoreline/kit_geology/RockBasaltColumnCluster.tscn",
    "RockTalusBoulderM": "res://art_kit/architecture/shoreline/kit_geology/RockTalusBoulderM.tscn",
    "RockTalusCobblesS": "res://art_kit/architecture/shoreline/kit_geology/RockTalusCobblesS.tscn",
    "TravertinePoolBasin": "res://art_kit/architecture/shoreline/kit_geology/TravertinePoolBasin.tscn",
    "ShorelineBasinLandmass": "res://art_kit/architecture/shoreline/kit_geology/ShorelineBasinLandmass.tscn",
    # L1 Flora (100% decoupled)
    "TreeAncientOakA": "res://art_kit/architecture/shoreline/kit_flora/TreeAncientOakA.tscn",
    "TreeWindbentCoastalB": "res://art_kit/architecture/shoreline/kit_flora/TreeWindbentCoastalB.tscn",
    "RootStranglerDrapeA": "res://art_kit/architecture/shoreline/kit_flora/RootStranglerDrapeA.tscn",
    "IvyCurtainDrapeA": "res://art_kit/architecture/shoreline/kit_flora/IvyCurtainDrapeA.tscn",
    "FloraReedClump": "res://art_kit/architecture/shoreline/kit_flora/FloraReedClump.tscn",
    "FloraSedgeTuft": "res://art_kit/architecture/shoreline/kit_flora/FloraSedgeTuft.tscn",
    "FloraCreviceFern": "res://art_kit/architecture/shoreline/kit_flora/FloraCreviceFern.tscn",
    "FloraMeadowGrassClump": "res://art_kit/architecture/shoreline/kit_flora/FloraMeadowGrassClump.tscn",
    "FloraDunePlumeTuft": "res://art_kit/architecture/shoreline/kit_flora/FloraDunePlumeTuft.tscn",
    # L2 Prefabs
    "Prefab_SeawardGatePier": "res://art_kit/architecture/shoreline/prefabs/Prefab_SeawardGatePier.tscn",
    "Prefab_CloisterBlindBay": "res://art_kit/architecture/shoreline/prefabs/Prefab_CloisterBlindBay.tscn",
    "Prefab_CloisterPortalBay": "res://art_kit/architecture/shoreline/prefabs/Prefab_CloisterPortalBay.tscn",
    "Prefab_BrokenClerestoryBay": "res://art_kit/architecture/shoreline/prefabs/Prefab_BrokenClerestoryBay.tscn",
    "Prefab_SunkenAstrolabePier": "res://art_kit/architecture/shoreline/prefabs/Prefab_SunkenAstrolabePier.tscn",
    "Prefab_SanctuaryOculusGate": "res://art_kit/architecture/shoreline/prefabs/Prefab_SanctuaryOculusGate.tscn",
    "Prefab_SanctuaryRingBay": "res://art_kit/architecture/shoreline/prefabs/Prefab_SanctuaryRingBay.tscn",
    "Prefab_SanctuaryBrokenSpire": "res://art_kit/architecture/shoreline/prefabs/Prefab_SanctuaryBrokenSpire.tscn",
    "Prefab_TravertineCascade": "res://art_kit/architecture/shoreline/prefabs/Prefab_TravertineCascade.tscn",
    "Prefab_ValleyCliffCluster": "res://art_kit/architecture/shoreline/prefabs/Prefab_ValleyCliffCluster.tscn",
    "Prefab_BreachedAqueductSpan": "res://art_kit/architecture/shoreline/prefabs/Prefab_BreachedAqueductSpan.tscn",
    "Prefab_SunkenProcessionalPillar": "res://art_kit/architecture/shoreline/prefabs/Prefab_SunkenProcessionalPillar.tscn",
    # Astra belfry & valley assets (read-only reuse)
    "Lantern": "res://art_kit/architecture/belfry/lantern.glb",
    "Lancet": "res://art_kit/architecture/belfry/lancet.glb",
    "Millgate": "res://art_kit/architecture/belfry/millgate.glb",
    "Shutter": "res://art_kit/architecture/belfry/shutter.glb",
    "Headrace": "res://art_kit/architecture/belfry/headrace.glb",
    "Viaduct": "res://art_kit/architecture/valley/viaduct.glb",
    "Citadel": "res://art_kit/architecture/valley/citadel.glb",
    "Escarpment": "res://art_kit/architecture/valley/escarpment.glb",
    "Crags": "res://art_kit/architecture/valley/crags.glb",
    "Pennon": "res://art_kit/architecture/valley/pennon.glb",
    "Swift": "res://art_kit/architecture/valley/swift.glb",
}


class SceneAssembler:
    def __init__(self):
        self.used = []
        self.nodes = []  # (parent, name, kind, key_or_type, trs, extra_lines)

    def _ext_id(self, key):
        if key not in self.used:
            self.used.append(key)
        return str(self.used.index(key) + 10)  # reserve 1..9 for scripts/materials

    def add_instance(self, parent, name, key, pos=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
        eid = self._ext_id(key)
        self.nodes.append((parent, name, "instance", eid, xform_trs(pos, rot, scale), []))

    def add_group(self, parent, name, script_id=None):
        extra = [f'script = ExtResource("{script_id}")'] if script_id else []
        self.nodes.append((parent, name, "Node3D", None, None, extra))


def _s3(s):
    return (s, s, s) if isinstance(s, (int, float)) else s


def build_world():
    sa = SceneAssembler()

    # Containers
    for grp in ["GroundAndCanals", "ThresholdGate", "CloisterValley", "GeologyAndCoast", "Flora", "SeawardSanctuary", "DistantValley"]:
        sa.add_group(".", grp)
    sa.add_group("ThresholdGate", "BelfryLanterns", script_id="3")  # painted_module.gd -> paint.tres
    sa.add_group("CloisterValley", "HeadworksMasonry", script_id="3")
    sa.add_group("CloisterValley", "Pennons")
    sa.add_group("Flora", "GrassFields", script_id="6")
    swift_eid = sa._ext_id("Swift")

    # -----------------------------------------------------------------------
    # 1. Ground, Seaward Threshold Deck & 78m Bronze Canal Avenue (y = 0.00 m)
    # -----------------------------------------------------------------------
    # Seaward weir discharge spout projecting to -Z (rot_y = pi)
    sa.add_instance("GroundAndCanals", "SeawardSpout", "CanalSpoutLip", (0.0, 0.0, 0.0), (0.0, pi, 0.0))

    # Central Bronze Canal Spine z = +1.5 .. +76.5 m (26 modules of 3.0 m, hubs at z=27.0 and z=54.0)
    for k in range(26):
        zc = 1.5 + k * 3.0
        if abs(zc - 27.0) < 1.6:
            if k == 8:
                sa.add_instance("GroundAndCanals", "CanalHubMid", "CanalJunctionHub3m", (0.0, 0.0, 27.0))
        elif abs(zc - 54.0) < 1.6:
            if k == 17:
                sa.add_instance("GroundAndCanals", "CanalHubUpper", "CanalJunctionHub3m", (0.0, 0.0, 54.0))
        else:
            sa.add_instance("GroundAndCanals", f"CanalMain_{k}", "CanalRunnelStraight3m", (0.0, 0.0, zc))

    # Lateral diversion runnels at hubs z = 27.0 and z = 54.0 feeding side pools
    for hub_tag, hz in [("Mid", 27.0), ("Upper", 54.0)]:
        for sx in (-1, 1):
            sa.add_instance("GroundAndCanals", f"Hub{hub_tag}Wing_{sx}", "CanalRunnelStraight3m", (sx * 3.0, 0.0, hz), (0.0, pi * 0.5, 0.0))
            sa.add_instance("GroundAndCanals", f"Hub{hub_tag}Spout_{sx}", "CanalSpoutLip", (sx * 4.9, 0.0, hz), (0.0, sx * pi * 0.5, 0.0))

    # Walkable Flagstone Courtyard & 78m Avenue (Pavers x = +-2.25, +-5.25; plus front threshold at +-2.25, +-5.25)
    for k in range(26):
        zc = 1.5 + k * 3.0
        if k == 8 or k == 17:
            # Skip paver slot directly occupied by lateral runnel at x = +-2.25..4.5, pad beside it cleanly
            for sx in (-1, 1):
                sa.add_instance("GroundAndCanals", f"PaverHubPad_{k}_{sx}", "PaverFlagstoneTile3m", (sx * 5.25, -0.02, zc))
            continue
        for sx in (-1, 1):
            sa.add_instance("GroundAndCanals", f"PaverIn_{k}_{sx}", "PaverFlagstoneTile3m", (sx * 2.25, 0.0, zc))
            sa.add_instance("GroundAndCanals", f"PaverOut_{k}_{sx}", "PaverFlagstoneTile3m", (sx * 5.25, 0.0, zc))

    # Outer shore quay apron step-out behind travertine cascades (z = 7.5 only, freeing z = 1.5..4.5 for sand)
    for zc in (7.5,):
        for sx in (-1, 1):
            sa.add_instance("GroundAndCanals", f"QuayFlank_{int(zc)}_{sx}", "PaverFlagstoneTile3m", (sx * 8.25, -0.04, zc))

    # -----------------------------------------------------------------------
    # 2. Seaward Threshold Gate Piers & Astra Starlight Lanterns (z = +2.4, human-scale 3.3m piers)
    # -----------------------------------------------------------------------
    for sx, tag in [(-1, "West"), (1, "East")]:
        px = sx * 3.05
        pz = 2.40
        sa.add_instance("ThresholdGate", f"GatePlinth_{tag}", "PierPlinthBase", (px, -0.15, pz), (0.0, 0.0, 0.0), _s3(0.86))
        sa.add_instance("ThresholdGate", f"GateShaft_{tag}", "ColumnButtressShaft4m", (px, 0.45, pz), (0.0, 0.0, 0.0), _s3(0.62))
        sa.add_instance("ThresholdGate", f"GateCap_{tag}", "PierCorbelCapital", (px, 2.55, pz), (0.0, 0.0, 0.0), _s3(0.74))
        sa.add_instance("ThresholdGate", f"GateSeal_{tag}", "ReliefAstrolabeSeal", (px, 1.75, pz - 0.39), (0.0, pi, 0.0), _s3(0.68))
        # Breached flanking wing wall stepping down outward toward sea/travertine edge
        wing_rot = 0.0 if sx > 0 else pi
        sa.add_instance("ThresholdGate", f"GateWingWall_{tag}", "WallAshlarBreached3m", (sx * 4.85, -0.35, pz), (0.0, wing_rot, 0.0), _s3(0.82))
        # Inward-facing Sconce bracket + Astra belfry/lantern.glb hanging over bronze canal!
        sconce_rot = -pi * 0.5 if sx > 0 else pi * 0.5
        sa.add_instance("ThresholdGate", f"GateSconce_{tag}", "SconceCorbelBracket", (px - sx * 0.38, 1.05, pz), (0.0, sconce_rot, 0.0), _s3(0.88))
        sa.add_instance("ThresholdGate/BelfryLanterns", f"GateLantern_{tag}", "Lantern", (px - sx * 0.70, 1.62, pz), (0.0, sconce_rot, 0.0), _s3(0.88))

    # Scattered fallen voussoirs & blocks near breached gate wings
    sa.add_instance("ThresholdGate", "GateRubble1", "MasonryFallenVoussoir", (-5.6, 0.0, 4.1), (0.0, 0.55, 0.0))
    sa.add_instance("ThresholdGate", "GateRubble2", "MasonryFallenVoussoir", (5.8, 0.0, 3.8), (0.0, -0.75, 0.0))
    sa.add_instance("ThresholdGate", "GateBlock1", "MasonryAshlarBlock", (-4.9, 0.0, 1.3), (0.0, 0.25, 0.0))

    # -----------------------------------------------------------------------
    # 3. Walkable 2-Story Cloister Valley Walls & Double-Flight Stairs (z = 12..72 m)
    # -----------------------------------------------------------------------
    for sx, side_name in [(-1, "West"), (1, "East")]:
        bay_rot = pi * 0.5 if sx < 0 else -pi * 0.5
        wall_x = sx * 11.25  # front arcade sits at x = +-9.75, rear wall at +-12.75

        # Lower foreground hero cloisters (z = 15..24 m): blind lancet bay + deep portal bay + upper broken clerestory arches!
        sa.add_instance("CloisterValley", f"{side_name}CloisterForeBlind", "Prefab_CloisterBlindBay", (wall_x, 0.0, 15.0), (0.0, bay_rot, 0.0))
        sa.add_instance("CloisterValley", f"{side_name}CloisterForePortal", "Prefab_CloisterPortalBay", (wall_x, 0.0, 21.0), (0.0, bay_rot, 0.0))
        # Second-story ruined clerestory silhouette framing the foreground oaks & sky (y = +4.56)
        sa.add_instance("CloisterValley", f"{side_name}ForeUpperPier1", "ColumnButtressShaft4m", (sx * 9.75, 4.56, 13.5), (0.0, 0.0, 0.0), (0.85, 0.85, 0.85))
        sa.add_instance("CloisterValley", f"{side_name}ForeUpperArch1", "ArchPointed3m", (sx * 9.75, 4.56, 15.0), (0.0, bay_rot, 0.0), (1.0, 0.95, 0.95))
        sa.add_instance("CloisterValley", f"{side_name}ForeUpperPier2", "ColumnButtressShaft4m", (sx * 9.75, 4.56, 16.5), (0.0, 0.0, 0.0), (0.85, 0.85, 0.85))
        sa.add_instance("CloisterValley", f"{side_name}ForeUpperStub", "ArchPointedCantileverStub", (sx * 9.75, 4.56, 18.0), (0.0, bay_rot, 0.0))
        # Astra lanterns hung along foreground portal & blind gallery piers
        lantern_x = sx * 9.05
        for k_l, lz in enumerate([15.0, 18.0, 21.0]):
            sa.add_instance("CloisterValley", f"{side_name}GalSconce_{k_l}", "SconceCorbelBracket", (sx * 9.45, 2.05, lz), (0.0, bay_rot, 0.0))
            sa.add_instance("ThresholdGate/BelfryLanterns", f"{side_name}GalLantern_{k_l}", "Lantern", (lantern_x, 2.70, lz), (0.0, bay_rot, 0.0))

        # Symmetrical Double-Flight Stone Stairs (z = 27.0..33.0 m): Climb y=0 -> +1.80 -> +3.60 m!
        f1_rot = sx * pi * 0.5  # East (+1): +pi/2 climbs toward +X; West (-1): -pi/2 climbs toward -X!
        sa.add_instance("CloisterValley", f"{side_name}StairFlight1", "StairFlight3m", (sx * 8.25, 0.0, 28.50), (0.0, f1_rot, 0.0))
        sa.add_instance("CloisterValley", f"{side_name}StairCheek1A", "StairCheekParapet", (sx * 8.25, 0.0, 26.78), (0.0, f1_rot, 0.0))
        sa.add_instance("CloisterValley", f"{side_name}StairCheek1B", "StairCheekParapet", (sx * 8.25, 0.0, 30.22), (0.0, f1_rot, 0.0))
        # +1.80 m mid-landing platform + backing wall + side balustrade
        sa.add_instance("CloisterValley", f"{side_name}MidLanding", "PaverFlagstoneTile3m", (sx * 11.25, 1.80, 28.50))
        sa.add_instance("CloisterValley", f"{side_name}MidLandingBack", "WallBlindLancet3m", (sx * 12.75, 1.80, 28.50), (0.0, bay_rot, 0.0))
        sa.add_instance("CloisterValley", f"{side_name}MidLandingParapet", "ParapetBalustrade3m", (sx * 11.25, 1.80, 26.82), (0.0, 0.0, 0.0))
        # Flight 2: climbs along +Z (rot_y = 0) from z = 30.0 (y = +1.80) to z = 33.0 (y = +3.60)!
        sa.add_instance("CloisterValley", f"{side_name}StairFlight2", "StairFlight3m", (sx * 11.25, 1.80, 31.50), (0.0, 0.0, 0.0))
        sa.add_instance("CloisterValley", f"{side_name}StairCheek2A", "StairCheekParapet", (sx * 9.53, 1.80, 31.50), (0.0, 0.0, 0.0))
        sa.add_instance("CloisterValley", f"{side_name}StairCheek2B", "StairCheekParapet", (sx * 12.97, 1.80, 31.50), (0.0, 0.0, 0.0))
        # Sconce lantern mounted high on the +1.80m landing's rear blind lancet wall (zero stair headroom collision!)
        sa.add_instance("CloisterValley", f"{side_name}StairSconce", "SconceCorbelBracket", (sx * 12.35, 3.95, 28.50), (0.0, bay_rot, 0.0))
        sa.add_instance("ThresholdGate/BelfryLanterns", f"{side_name}StairLantern", "Lantern", (sx * 11.95, 4.60, 28.50), (0.0, bay_rot, 0.0))

        # Mid-valley cloister bays (z = 36..42 m) + +3.60 m upper balcony docking flush onto meadow hillside (z = 45..51 m open!)
        sa.add_instance("CloisterValley", f"{side_name}CloisterMidBlind", "Prefab_CloisterBlindBay", (wall_x, 0.0, 36.0), (0.0, bay_rot, 0.0))
        sa.add_instance("CloisterValley", f"{side_name}CloisterMidBroken", "Prefab_BrokenClerestoryBay", (wall_x, 0.0, 42.0), (0.0, bay_rot, 0.0))
        for k_up in range(6):
            uz = 34.5 + k_up * 3.0
            sa.add_instance("CloisterValley", f"{side_name}UpperDeck_{k_up}", "PaverFlagstoneTile3m", (sx * 11.25, 3.60, uz))
            if k_up in (1, 3):
                sa.add_instance("CloisterValley", f"{side_name}UpperRail_{k_up}", "ParapetBalustrade3m", (sx * 9.85, 3.60, uz), (0.0, bay_rot, 0.0))

    # Inland Sluice Headworks & Upstream Dam Wall across valley at z = +78.5 m
    sa.add_instance("CloisterValley/HeadworksMasonry", "InlandMillgate", "Millgate", (0.0, -0.05, 78.2), (0.0, pi * 0.5, 0.0), _s3(1.45))
    sa.add_instance("CloisterValley/HeadworksMasonry", "InlandShutter", "Shutter", (0.0, 0.05, 78.0), (0.0, pi * 0.5, 0.0), _s3(1.45))
    sa.add_instance("CloisterValley/HeadworksMasonry", "InlandHeadrace", "Headrace", (0.0, -0.05, 81.0), (0.0, pi * 0.5, 0.0), _s3(1.45))
    for sx, tag in [(-1, "W"), (1, "E")]:
        sa.add_instance("CloisterValley", f"HeadworksDamWall_{tag}1", "Prefab_CloisterBlindBay", (sx * 7.6, -0.10, 78.5), (0.0, pi, 0.0), _s3(1.05))
        sa.add_instance("CloisterValley", f"HeadworksDamWall_{tag}2", "Prefab_BrokenClerestoryBay", (sx * 13.8, -0.10, 78.5), (0.0, pi, 0.0), _s3(1.08))

    # Wind-driven cloister pennons (4 foreground bays + 2 hilltop ruin pennons)
    for idx_p, pz_pen in enumerate([16.5, 22.5]):
        sa.add_instance("CloisterValley/Pennons", f"Pennon_West_{idx_p}", "Pennon", (-9.55, 3.85, pz_pen), (0.0, -0.22, 0.0), _s3(1.15))
        sa.add_instance("CloisterValley/Pennons", f"Pennon_East_{idx_p}", "Pennon", (9.55, 3.85, pz_pen), (0.0, pi + 0.22, 0.0), _s3(1.15))

    # -----------------------------------------------------------------------
    # 4. 280m x 250m Coastal Basin Terrain, Beaches, Sandbars & Meadow Landmarks
    # -----------------------------------------------------------------------
    sa.add_instance("GeologyAndCoast", "BasinLandmass", "ShorelineBasinLandmass", (0.0, 0.0, 0.0))

    # Foreground Seaward & Inland Travertine Cascades
    sa.add_instance("GeologyAndCoast", "TravertineSeaLeft", "Prefab_TravertineCascade", (-7.6, -0.35, 3.6), (0.0, 2.55, 0.0), _s3(0.88))
    sa.add_instance("GeologyAndCoast", "TravertineSeaRight", "Prefab_TravertineCascade", (7.6, -0.35, 3.8), (0.0, -2.55, 0.0), _s3(0.88))
    sa.add_instance("GeologyAndCoast", "TravertineForePoolL", "TravertinePoolBasin", (-6.25, -0.24, 5.8), (0.0, 0.55, 0.0), _s3(0.86))
    sa.add_instance("GeologyAndCoast", "TravertineForePoolR", "TravertinePoolBasin", (6.25, -0.24, 5.9), (0.0, -0.65, 0.0), _s3(0.86))
    sa.add_instance("GeologyAndCoast", "TravertineForePoolLowL", "TravertinePoolBasin", (-7.45, -0.44, 4.0), (0.0, 1.25, 0.0), _s3(0.94))
    sa.add_instance("GeologyAndCoast", "TravertineForePoolLowR", "TravertinePoolBasin", (7.45, -0.44, 4.1), (0.0, -1.20, 0.0), _s3(0.94))
    sa.add_instance("GeologyAndCoast", "TravertineInlandWest", "Prefab_TravertineCascade", (-5.35, -0.14, 15.6), (0.0, 1.38, 0.0), _s3(0.78))
    sa.add_instance("GeologyAndCoast", "TravertineInlandEast", "Prefab_TravertineCascade", (6.5, -0.10, 52.0), (0.0, -1.45, 0.0), _s3(0.82))

    # Coastal Headlands & Outer Valley Ridges framing the wide 280m x 250m basin
    for sx, tag in [(-1, "W"), (1, "E")]:
        y_head = eval_basin_terrain(sx * 84.0, -16.0)
        sa.add_instance("GeologyAndCoast", f"CoastalHeadlandBasalt_{tag}", "RockBasaltColumnCluster", (sx * 82.0, y_head - 0.35, -18.0), (0.0, sx * 0.45, 0.0), _s3(1.55))
        sa.add_instance("GeologyAndCoast", f"CoastalHeadlandCliff_{tag}", "RockShaleCliffMassif", (sx * 86.0, y_head - 0.45, -12.0), (0.0, -sx * 0.55, 0.0), _s3(1.65))
        sa.add_instance("GeologyAndCoast", f"ValleyShoulderBack_{tag}", "Prefab_ValleyCliffCluster", (sx * 46.0, eval_basin_terrain(sx * 46.0, 84.0) - 0.3, 84.0), (0.0, sx * -1.20, 0.0), _s3(1.55))
        sa.add_instance("GeologyAndCoast", f"CanalRibLedge_{tag}", "RockShaleStrataLedge", (sx * 19.5, eval_basin_terrain(sx * 19.5, 3.0) - 1.25, 3.0), (0.0, sx * 0.35, 0.0), _s3(1.05))
        # Canal-side talus cobbles softening flagstone borders along open meadow valley
        for tz, tr in [(12.0, 0.4), (24.2, 1.1), (46.5, 0.8), (58.0, 1.8), (68.0, 2.4)]:
            sa.add_instance("GeologyAndCoast", f"CanalBoulder_{tag}_{int(tz)}", "RockTalusBoulderM", (sx * 7.2, -0.05, tz), (0.0, tr, 0.0), _s3(0.85))
            sa.add_instance("GeologyAndCoast", f"CanalCobble_{tag}_{int(tz)}", "RockTalusCobblesS", (sx * 6.4, -0.02, tz + 1.4), (0.0, tr + 0.7, 0.0), _s3(1.1))

    # --- Walkable West Beach & Tidal Sandbar Landmarks ---
    y_wpier = eval_basin_terrain(-42.0, -5.5)
    sa.add_instance("CloisterValley", "WestBeachWatchPier", "Prefab_SeawardGatePier", (-42.0, y_wpier - 0.25, -5.5), (0.04, 0.45, -0.06), _s3(0.85))
    sa.add_instance("ThresholdGate/BelfryLanterns", "WestBeachWatchBeacon", "Lantern", (-41.2, y_wpier + 1.35, -5.0), (0.0, 0.45, 0.0), _s3(0.92))
    sa.add_instance("GeologyAndCoast", "WestSandbarBoulder", "RockTalusBoulderM", (-39.0, eval_basin_terrain(-39.0, -15.2) - 0.14, -15.2), (0.0, 0.72, 0.0), _s3(1.25))
    sa.add_instance("CloisterValley", "WestSandbarVoussoir1", "MasonryFallenVoussoir", (-36.0, eval_basin_terrain(-36.0, -14.5) - 0.08, -14.5), (0.04, 0.35, 0.05))
    sa.add_instance("CloisterValley", "WestSandbarVoussoir2", "MasonryFallenVoussoir", (-33.5, eval_basin_terrain(-33.5, -13.0) - 0.08, -13.0), (-0.05, -0.82, 0.03))

    # --- Walkable East Cove Beach & Surf Tide Arch Landmarks ---
    sa.add_instance("CloisterValley", "EastSurfTideArch", "Prefab_BreachedAqueductSpan", (46.0, eval_basin_terrain(46.0, -4.0) - 0.10, -4.0), (0.0, -0.35, 0.0), _s3(0.95))
    sa.add_instance("GeologyAndCoast", "EastBeachTidepool", "TravertinePoolBasin", (24.0, eval_basin_terrain(24.0, 4.5) - 0.12, 4.5), (0.0, -0.50, 0.0), _s3(0.92))

    # --- West & East Rolling Meadow Hill Ruins ---
    y_wknoll = eval_basin_terrain(-28.0, 52.0)
    sa.add_instance("CloisterValley", "WestMeadowKnollRuin", "Prefab_BrokenClerestoryBay", (-28.0, y_wknoll - 0.55, 52.0), (0.0, 0.65, 0.0), _s3(1.0))
    sa.add_instance("CloisterValley/Pennons", "Pennon_WestHill", "Pennon", (-26.2, y_wknoll + 3.55, 51.0), (0.0, 0.65, 0.0), _s3(1.15))

    y_ebluff = eval_basin_terrain(30.0, 44.0)
    sa.add_instance("CloisterValley", "EastMeadowBluffArch", "Prefab_CloisterPortalBay", (30.0, y_ebluff - 0.55, 44.0), (0.0, -0.75, 0.0), _s3(1.0))
    sa.add_instance("ThresholdGate/BelfryLanterns", "EastMeadowBluffLantern", "Lantern", (28.5, y_ebluff + 2.05, 43.2), (0.0, -0.75, 0.0), _s3(0.96))
    sa.add_instance("CloisterValley/Pennons", "Pennon_EastHill", "Pennon", (28.6, y_ebluff + 3.50, 43.0), (0.0, -0.75, 0.0), _s3(1.15))

    # -----------------------------------------------------------------------
    # 5. 100% Decoupled Flora Dressing (Trees, Draping Roots, Swallowtail Ivy, Wetland)
    # -----------------------------------------------------------------------
    # Signature root-embracing oaks atop foreground cloisters + meadow hills (all terrain-anchored!)
    sa.add_instance("Flora", "ForeOak_West", "TreeAncientOakA", (-8.95, 4.45, 18.8), (0.0, 0.42, 0.0), _s3(1.16))
    sa.add_instance("Flora", "ForeOak_East", "TreeAncientOakA", (8.95, 4.45, 18.8), (0.0, -2.45, 0.0), _s3(1.16))
    sa.add_instance("Flora", "MidOak_WestCloister", "TreeAncientOakA", (-12.5, 4.48, 36.5), (0.0, 1.25, 0.0), _s3(0.95))

    meadow_oak_pts = [
        ("WestKnollOak", (-31.5, 54.5), 0.72, 1.12),
        ("WestSlopeOak", (-38.0, 36.0), -1.10, 0.96),
        ("WestHighOak", (-54.0, 64.0), 2.15, 1.08),
        ("EastMidOak", (24.0, 34.0), -0.85, 0.98),
        ("EastSlopeOak", (42.0, 56.0), 1.45, 1.06),
        ("EastHighOak", (56.0, 66.0), -2.30, 1.10),
    ]
    for otag, (ox, oz), orot, oscl in meadow_oak_pts:
        oy = eval_basin_terrain(ox, oz)
        sa.add_instance("Flora", otag, "TreeAncientOakA", (ox, oy - 0.16, oz), (0.0, orot, 0.0), _s3(oscl))

    # Braided Strangler Roots & Asymmetric Gothic Ivy draped onto wall & hillside ruin faces
    sa.add_instance("Flora", "RootDrape_West1", "RootStranglerDrapeA", (-8.95, 4.50, 18.8), (0.0, pi * 0.5, 0.0), _s3(1.14))
    sa.add_instance("Flora", "RootDrape_East1", "RootStranglerDrapeA", (8.95, 4.50, 18.8), (0.0, -pi * 0.5, 0.0), _s3(1.14))
    sa.add_instance("Flora", "RootDrape_West2", "RootStranglerDrapeA", (-9.48, 4.52, 36.8), (0.0, pi * 0.5, 0.0), _s3(1.02))
    sa.add_instance("Flora", "IvyDrape_West1", "IvyCurtainDrapeA", (-9.42, 4.45, 19.6), (0.0, pi * 0.5, 0.0), _s3(1.15))
    sa.add_instance("Flora", "IvyDrape_East1", "IvyCurtainDrapeA", (9.42, 4.45, 14.5), (0.0, -pi * 0.5, 0.0), _s3(1.10))
    sa.add_instance("Flora", "IvyDrape_East2", "IvyCurtainDrapeA", (9.42, 4.45, 22.8), (0.0, -pi * 0.5, 0.0), _s3(1.05))
    sa.add_instance("Flora", "IvyDrape_West2", "IvyCurtainDrapeA", (-9.42, 4.45, 42.2), (0.0, pi * 0.5, 0.0), _s3(1.08))
    sa.add_instance("Flora", "IvyDrape_WestKnoll", "IvyCurtainDrapeA", (-27.0, y_wknoll + 3.4, 51.0), (0.0, 0.65, 0.0), _s3(1.05))

    # Wind-bent coastal dune trees anchored accurately along crescent dunes
    coastal_tree_pts = [
        ("WindTree_WestDuneA", (-24.0, 10.5), 0.45, 0.96),
        ("WindTree_WestDuneB", (-48.0, 2.5), 0.72, 0.94),
        ("WindTree_WestDuneC", (-68.0, -2.5), 0.25, 0.88),
        ("WindTree_EastDuneA", (24.0, 10.0), 2.65, 0.94),
        ("WindTree_EastDuneB", (50.0, 2.0), 2.40, 0.92),
        ("WindTree_EastDuneC", (70.0, -3.5), 2.95, 0.88),
    ]
    for ttag, (tx, tz), trot, tscl in coastal_tree_pts:
        ty = eval_basin_terrain(tx, tz)
        sa.add_instance("Flora", ttag, "TreeWindbentCoastalB", (tx, ty - 0.18, tz), (0.0, trot, 0.0), _s3(tscl))

    # Marsh Reeds, Sedge Tufts & Crevice Ferns at water edges, travertine basins & wall toes
    wetland_pts = [
        ("FloraReedClump", (-5.4, -0.05, 10.4), 0.2, 0.95),
        ("FloraReedClump", (-6.2, -0.05, 14.0), 1.4, 1.05),
        ("FloraReedClump", (5.6, -0.05, 11.8), 0.8, 1.00),
        ("FloraReedClump", (6.3, -0.05, 18.2), 2.1, 0.95),
        ("FloraReedClump", (-7.6, -0.30, 6.5), 0.5, 1.02),
        ("FloraReedClump", (7.8, -0.30, 6.9), 1.9, 1.00),
        ("FloraSedgeTuft", (-4.8, -0.02, 8.6), 0.6, 1.05),
        ("FloraSedgeTuft", (5.1, -0.02, 9.2), 1.2, 1.00),
        ("FloraSedgeTuft", (-5.8, -0.02, 19.2), 2.4, 1.08),
        ("FloraSedgeTuft", (6.0, -0.02, 23.0), 0.4, 1.00),
        ("FloraSedgeTuft", (-11.8, -0.30, 2.8), 1.0, 1.15),
        ("FloraSedgeTuft", (11.5, -0.30, 3.1), 2.2, 1.15),
        ("FloraCreviceFern", (-9.0, 0.02, 13.8), 0.3, 1.05),
        ("FloraCreviceFern", (9.0, 0.02, 15.2), 1.7, 1.05),
        ("FloraCreviceFern", (-6.8, 0.02, 29.8), 2.5, 1.10),
        ("FloraCreviceFern", (6.8, 0.02, 29.9), 0.9, 1.10),
        ("FloraCreviceFern", (-9.2, 3.60, 36.2), 1.1, 1.00),
        ("FloraCreviceFern", (9.2, 3.60, 39.4), 2.3, 1.00),
    ]
    for idx, (fkey, fpos, frot, fscl) in enumerate(wetland_pts):
        sa.add_instance("Flora", f"Wet_{fkey}_{idx}", fkey, fpos, (0.0, frot, 0.0), _s3(fscl))

    # -----------------------------------------------------------------------
    # 6. 0 deg Seaward Processional Sunken Pillars & R=32m Circular Sanctuary
    # -----------------------------------------------------------------------
    # Twin wide processional avenue of 14 flat-topped blind-lancet sea monoliths (z = -12.5 -> -81.5 m)
    # Tapering subtly with distance (0.98 -> 0.69) so R=32m Sanctuary commands the horizon!
    for idx in range(7):
        t = idx / 6.0
        pz = -12.5 - idx * 11.5
        px_base = 10.6 + t * 12.8
        for sx, s_tag in [(-1, "L"), (1, "R")]:
            px = sx * px_base + (0.45 if idx % 2 else -0.35) * sx
            py = -0.75 - 0.38 * idx
            tilt_z = sx * (0.030 + 0.080 * t * (1.0 if idx % 2 == 0 else -0.6))
            tilt_x = 0.032 * (1.0 if idx % 3 == 0 else -0.6)
            scl = 0.98 - 0.048 * idx
            rot_y = (0.12 if sx < 0 else -0.12) + idx * 0.08
            sa.add_instance("SeawardSanctuary", f"SeaPier_{s_tag}_{idx}", "Prefab_SunkenProcessionalPillar", (px, py, pz), (tilt_x, rot_y, tilt_z), _s3(scl))
            if idx in (0, 2, 4):
                sa.add_instance("Flora", f"SeaPierMoss_{s_tag}_{idx}", "IvyCurtainDrapeA", (px, py + 7.4 * scl, pz + 1.05 * scl), (0.0, rot_y, tilt_z), _s3(0.85))

    # R = 32.0 m Monumental Circular Sunken Sanctuary centered at (8.5, -1.05, -118.0)
    sanct_cx, sanct_cy, sanct_cz = 8.5, -1.05, -118.0
    R_sanct = 32.0
    sa.add_instance("SeawardSanctuary", "SanctuaryOculusGate", "Prefab_SanctuaryOculusGate", (sanct_cx, sanct_cy, sanct_cz + R_sanct), (0.0, 0.0, 0.0), _s3(1.20))

    # Outer Ring Bays arrayed around circle (6m chord / 32m radius = ~0.1875 rad; omit gate sector + 2 ruined collapse gaps)
    ring_thetas = []
    th = 0.42
    while th < 2.0 * pi - 0.40:
        ring_thetas.append(th)
        th += 0.195
    for ri, ang in enumerate(ring_thetas):
        if ri in (8, 9, 21):
            # Ruined collapse gap with tilted broken stubs for dramatic chiaroscuro skyline!
            bx = sanct_cx + R_sanct * sin(ang)
            bz = sanct_cz + R_sanct * cos(ang)
            sa.add_instance("SeawardSanctuary", f"SanctuaryGapStub_{ri}", "ColumnButtressShaft4m", (bx, sanct_cy + 0.5, bz), (0.08, ang, 0.12), _s3(0.95))
            continue
        bx = sanct_cx + R_sanct * sin(ang)
        bz = sanct_cz + R_sanct * cos(ang)
        sa.add_instance("SeawardSanctuary", f"SanctuaryRing_{ri}", "Prefab_SanctuaryRingBay", (bx, sanct_cy, bz), (0.0, ang, 0.0), _s3(1.06))

    # Monumental Hollow Broken Spire soaring off-center-right above sanctuary ring!
    sa.add_instance("SeawardSanctuary", "SanctuaryBrokenSpire", "Prefab_SanctuaryBrokenSpire", (sanct_cx + 11.0, sanct_cy + 0.6, sanct_cz - 8.0), (0.0, -0.32, 0.0), _s3(1.42))
    # Central submerged shrine glimpsed right through the Oculus Gate opening
    sa.add_instance("SeawardSanctuary", "SanctuaryInnerAltarPier", "Prefab_SunkenAstrolabePier", (sanct_cx, sanct_cy + 0.4, sanct_cz + 2.0), (0.0, 0.25, 0.0), _s3(1.25))

    # -----------------------------------------------------------------------
    # 7. 180 deg Distant Valley Broken Viaduct, Mountain Citadel & Escarpment Ridges
    # -----------------------------------------------------------------------
    # Broken aqueduct spanning the inland valley at z = +162.0 m (y = +15.0 m, scale = 2.4)
    v_z, v_y, v_s = 162.0, 15.0, 2.4
    for sx in (-1, 1):
        for bi in range(4):
            vx = sx * (15.0 + bi * 12.0)
            sa.add_instance("DistantValley", f"DistantViaduct_{sx}_{bi}", "Viaduct", (vx, v_y, v_z), (0.0, 0.0, 0.0), _s3(v_s))
    sa.add_instance("DistantValley", "DistantViaductBreach", "Prefab_BreachedAqueductSpan", (0.0, v_y, v_z), (0.0, 0.0, 0.0), _s3(v_s))

    # Upper-right Mountain Citadel (when looking 180 deg toward +Z, camera right is -X!)
    sa.add_instance("DistantValley", "MountainCitadel", "Citadel", (-34.0, 34.0, 204.0), (0.0, 0.45, 0.0), _s3(4.8))
    sa.add_instance("DistantValley", "MountainCitadelSpur", "Escarpment", (-44.0, 18.0, 214.0), (0.0, 0.55, 0.0), _s3(4.8))
    # Secondary ruined watchtower on left valley shoulder (+X)
    sa.add_instance("DistantValley", "LeftShoulderRuin", "Prefab_BrokenClerestoryBay", (46.0, 22.0, 198.0), (0.0, -0.35, 0.0), _s3(2.4))

    # Flanking & horizon mountain ridges framing central sunset chasm (wider valley gap x in [-30, +30] so Citadel & sunrise pass read clearly!)
    ridge_specs = [
        ("Escarpment", (-74.0, 10.0, 150.0), (0.0, 0.82, 0.0), (4.6, 5.2, 4.6)),
        ("Escarpment", (74.0, 10.0, 154.0), (0.0, -0.82, 0.0), (4.6, 5.0, 4.6)),
        ("Crags", (-102.0, 16.0, 235.0), (0.0, 0.52, 0.0), (5.5, 6.2, 5.5)),
        ("Crags", (98.0, 15.0, 240.0), (0.0, -0.58, 0.0), (5.5, 5.8, 5.5)),
        ("Crags", (-66.0, 14.0, 310.0), (0.0, 0.28, 0.0), (5.2, 5.4, 5.2)),
        ("Crags", (68.0, 14.0, 315.0), (0.0, -0.25, 0.0), (5.2, 5.0, 5.2)),
    ]
    for ridx, (rkey, rpos, rrot, rscl) in enumerate(ridge_specs):
        sa.add_instance("DistantValley", f"ValleyRidge_{ridx}", rkey, rpos, rrot, rscl)

    # Stepped canyon gorge floor & base ledges sealing z = 88..210 m beneath DistantViaduct
    gorge_specs = [
        ("RockShaleStrataLedge", (0.0, -4.4, 96.0), (0.0, 0.22, 0.0), _s3(4.2)),
        ("RockShaleStrataLedge", (-14.0, -3.4, 128.0), (0.0, 0.65, 0.0), _s3(4.5)),
        ("RockShaleStrataLedge", (14.0, -3.4, 128.0), (0.0, -0.55, 0.0), _s3(4.5)),
        ("RockShaleStrataLedge", (0.0, -4.0, 130.0), (0.0, 1.40, 0.0), _s3(4.2)),
        ("RockShaleStrataLedge", (-18.0, -1.6, 162.0), (0.0, 0.42, 0.0), _s3(4.8)),
        ("RockShaleStrataLedge", (18.0, -1.6, 162.0), (0.0, -0.48, 0.0), _s3(4.8)),
        ("RockShaleStrataLedge", (0.0, -2.6, 162.0), (0.0, 0.08, 0.0), _s3(4.6)),
        ("Escarpment", (-16.0, 4.0, 198.0), (0.0, 0.35, 0.0), _s3(4.0)),
        ("Escarpment", (16.0, 4.0, 198.0), (0.0, -0.35, 0.0), _s3(4.0)),
    ]
    for gidx, (gkey, gpos, grot, gscl) in enumerate(gorge_specs):
        sa.add_instance("DistantValley", f"GorgeFloor_{gidx}", gkey, gpos, grot, gscl)

    # Live WaterSpoutPlume waterfall discharges under $Water/Waterfalls
    sa.add_group("Water", "Waterfalls")
    sa.add_instance("Water/Waterfalls", "Plume_SeawardSpout", "WaterSpoutPlume", (0.0, -0.06, -0.46), (0.0, pi, 0.0), _s3(1.0))
    sa.add_instance("Water/Waterfalls", "Plume_HubMid_W", "WaterSpoutPlume", (-5.35, -0.06, 27.0), (0.0, -pi * 0.5, 0.0), _s3(1.0))
    sa.add_instance("Water/Waterfalls", "Plume_HubMid_E", "WaterSpoutPlume", (5.35, -0.06, 27.0), (0.0, pi * 0.5, 0.0), _s3(1.0))
    sa.add_instance("Water/Waterfalls", "Plume_HubUpper_W", "WaterSpoutPlume", (-5.35, -0.06, 54.0), (0.0, -pi * 0.5, 0.0), _s3(1.0))
    sa.add_instance("Water/Waterfalls", "Plume_HubUpper_E", "WaterSpoutPlume", (5.35, -0.06, 54.0), (0.0, pi * 0.5, 0.0), _s3(1.0))
    sa.add_instance("Water/Waterfalls", "Plume_TravertineFore_L1", "WaterSpoutPlume", (-6.75, 0.33, 5.05), (0.0, -2.55, 0.0), _s3(1.0))
    sa.add_instance("Water/Waterfalls", "Plume_TravertineFore_R1", "WaterSpoutPlume", (6.75, 0.33, 5.05), (0.0, 2.55, 0.0), _s3(1.0))
    sa.add_instance("Water/Waterfalls", "Plume_TravertineFore_L2", "WaterSpoutPlume", (-7.95, 0.14, 3.25), (0.0, -2.65, 0.0), _s3(1.38))
    sa.add_instance("Water/Waterfalls", "Plume_TravertineFore_R2", "WaterSpoutPlume", (7.95, 0.14, 3.25), (0.0, 2.65, 0.0), _s3(1.38))
    sa.add_instance("Water/Waterfalls", "Plume_TravertineInlandW_1", "WaterSpoutPlume", (-4.55, 0.58, 15.10), (0.0, 1.25, 0.0), _s3(0.95))
    sa.add_instance("Water/Waterfalls", "Plume_TravertineInlandW_2", "WaterSpoutPlume", (-3.85, 0.24, 14.75), (0.0, 1.32, 0.0), _s3(0.95))

    # -----------------------------------------------------------------------
    # Serialize complete ShorelineWorld.tscn
    # -----------------------------------------------------------------------
    ext_lines = [
        '[ext_resource type="Script" path="res://art_lab/shoreline_world/shoreline_world.gd" id="1"]',
        '[ext_resource type="Script" path="res://art_lab/shoreline_world/shoreline_player_rig.gd" id="2"]',
        '[ext_resource type="Script" path="res://art_kit/architecture/belfry/painted_module.gd" id="3"]',
        '[ext_resource type="Material" path="res://art_lab/shoreline_world/shaders/sky_shoreline_twilight.tres" id="4"]',
        '[ext_resource type="Script" path="res://art_kit/architecture/valley/roost.gd" id="5"]',
        '[ext_resource type="Script" path="res://art_lab/shoreline_world/shoreline_grass_field.gd" id="6"]',
    ]
    for key in sa.used:
        eid = sa._ext_id(key)
        ext_lines.append(f'[ext_resource type="PackedScene" path="{RESOURCES[key]}" id="{eid}"]')

    load_steps = len(ext_lines) + 14
    header = f'''[gd_scene load_steps={load_steps} format=3]

''' + "\n".join(ext_lines) + f'''

[sub_resource type="Sky" id="ShorelineSky"]
sky_material = ExtResource("4")
radiance_size = 3
process_mode = 3

[sub_resource type="Environment" id="ShorelineEnv"]
background_mode = 2
sky = SubResource("ShorelineSky")
ambient_light_source = 2
ambient_light_color = Color(0.18, 0.25, 0.40, 1)
ambient_light_energy = 0.46
ambient_light_sky_contribution = 0.35
reflected_light_source = 2
tonemap_mode = 4
tonemap_exposure = 1.04
ssr_enabled = true
ssr_max_steps = 56
ssr_fade_in = 0.12
ssr_fade_out = 1.6
ssr_depth_tolerance = 0.45
ssao_enabled = true
ssao_radius = 0.65
ssao_intensity = 1.65
glow_enabled = true
glow_intensity = 0.30
glow_bloom = 0.05
glow_blend_mode = 0
glow_hdr_threshold = 1.02
fog_enabled = true
fog_light_color = Color(0.052, 0.072, 0.118, 1)
fog_density = 0.0015
fog_aerial_perspective = 0.32
fog_sky_affect = 0.04
fog_height = 1.8
fog_height_density = 0.055

[sub_resource type="PlaneMesh" id="SeaPlane"]
size = Vector2(2400.0, 2400.0)

[sub_resource type="PlaneMesh" id="CanalWaterMainMesh"]
size = Vector2(0.86, 78.0)

[sub_resource type="PlaneMesh" id="CanalWaterWingMesh"]
size = Vector2(11.0, 0.86)

[sub_resource type="PlaneMesh" id="CanalHubWaterMesh"]
size = Vector2(2.20, 2.20)

[sub_resource type="CylinderMesh" id="PoolWaterDisc"]
top_radius = 1.15
bottom_radius = 1.15
height = 0.02
radial_segments = 24

[sub_resource type="BoxShape3D" id="SeabedCol"]
size = Vector3(320.0, 1.0, 320.0)

[sub_resource type="CapsuleShape3D" id="PlayerCap"]
radius = 0.31
height = 1.80

[node name="ShorelineWorld" type="Node3D"]
script = ExtResource("1")
clay_mode = false

[node name="WorldEnvironment" type="WorldEnvironment" parent="."]
environment = SubResource("ShorelineEnv")

[node name="SunKey" type="DirectionalLight3D" parent="."]
rotation_degrees = Vector3(-15.0, -167.0, 0.0)
light_color = Color(0.92, 0.80, 0.66, 1)
light_energy = 1.18
light_specular = 0.0
shadow_enabled = true
directional_shadow_max_distance = 145.0

[node name="SkyFill" type="DirectionalLight3D" parent="."]
rotation_degrees = Vector3(-20.0, 14.0, 0.0)
light_color = Color(0.84, 0.56, 0.44, 1)
light_energy = 0.48

[node name="Water" type="Node3D" parent="."]

[node name="MirrorSea" type="MeshInstance3D" parent="Water"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -0.32, -80.0)
mesh = SubResource("SeaPlane")
cast_shadow = 0

[node name="CanalWaterMain" type="MeshInstance3D" parent="Water"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -0.055, 39.0)
mesh = SubResource("CanalWaterMainMesh")
cast_shadow = 0

[node name="CanalWaterMidWing" type="MeshInstance3D" parent="Water"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -0.055, 27.0)
mesh = SubResource("CanalWaterWingMesh")
cast_shadow = 0

[node name="CanalWaterUpperWing" type="MeshInstance3D" parent="Water"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -0.055, 54.0)
mesh = SubResource("CanalWaterWingMesh")
cast_shadow = 0

[node name="HubWaterMid" type="MeshInstance3D" parent="Water"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -0.055, 27.0)
mesh = SubResource("CanalHubWaterMesh")
cast_shadow = 0

[node name="HubWaterUpper" type="MeshInstance3D" parent="Water"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -0.055, 54.0)
mesh = SubResource("CanalHubWaterMesh")
cast_shadow = 0

[node name="PoolWaterForeL" type="MeshInstance3D" parent="Water"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 0.78, -6.25, 0.34, 5.80)
mesh = SubResource("PoolWaterDisc")
cast_shadow = 0

[node name="PoolWaterForeR" type="MeshInstance3D" parent="Water"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 0.78, 6.25, 0.34, 5.90)
mesh = SubResource("PoolWaterDisc")
cast_shadow = 0

[node name="PoolWaterForeLowL" type="MeshInstance3D" parent="Water"]
transform = Transform3D(0.94, 0, 0, 0, 1, 0, 0, 0, 0.74, -7.45, 0.16, 4.00)
mesh = SubResource("PoolWaterDisc")
cast_shadow = 0

[node name="PoolWaterForeLowR" type="MeshInstance3D" parent="Water"]
transform = Transform3D(0.94, 0, 0, 0, 1, 0, 0, 0, 0.74, 7.45, 0.16, 4.10)
mesh = SubResource("PoolWaterDisc")
cast_shadow = 0

[node name="PoolWaterInlandW" type="MeshInstance3D" parent="Water"]
transform = Transform3D(1.1, 0, 0, 0, 1, 0, 0, 0, 0.85, -5.35, 0.62, 15.60)
mesh = SubResource("PoolWaterDisc")
cast_shadow = 0

[node name="PoolWaterInlandE" type="MeshInstance3D" parent="Water"]
transform = Transform3D(1.05, 0, 0, 0, 1, 0, 0, 0, 0.82, 6.50, 0.64, 52.00)
mesh = SubResource("PoolWaterDisc")
cast_shadow = 0

[node name="PoolWaterEastCove" type="MeshInstance3D" parent="Water"]
transform = Transform3D(0.92, 0, 0, 0, 1, 0, 0, 0, 0.76, 24.0, {eval_basin_terrain(24.0, 4.5) + 0.48:.4f}, 4.5)
mesh = SubResource("PoolWaterDisc")
cast_shadow = 0

[node name="ShallowSeabed" type="StaticBody3D" parent="Water"]

[node name="Floor" type="CollisionShape3D" parent="Water/ShallowSeabed"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -1.25, 25.0)
shape = SubResource("SeabedCol")

[node name="AtmosphericLife" type="Node3D" parent="."]

[node name="SanctuarySwifts" type="MultiMeshInstance3D" parent="AtmosphericLife"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 19.5, 23.5, -126.0)
script = ExtResource("5")
shape = ExtResource("{swift_eid}")
count = 9
orbit_radius = 13.5
air_speed = 3.8

[node name="ViaductSwifts" type="MultiMeshInstance3D" parent="AtmosphericLife"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -8.0, 29.5, 154.0)
script = ExtResource("5")
shape = ExtResource("{swift_eid}")
count = 7
orbit_radius = 15.5
air_speed = 3.6

[node name="PlayerRig" type="CharacterBody3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 1.15, 0.05, 6.80)
script = ExtResource("2")

[node name="CollisionShape3D" type="CollisionShape3D" parent="PlayerRig"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0.90, 0)
shape = SubResource("PlayerCap")

[node name="CameraRig" type="Node3D" parent="PlayerRig"]

[node name="PitchPivot" type="Node3D" parent="PlayerRig/CameraRig"]

[node name="SpringArm3D" type="SpringArm3D" parent="PlayerRig/CameraRig/PitchPivot"]
spring_length = 4.6

[node name="Camera3D" type="Camera3D" parent="PlayerRig/CameraRig/PitchPivot/SpringArm3D"]
fov = 46.0
far = 1200.0

[node name="InspectionCameras" type="Node3D" parent="."]

[node name="Cam1_SeawardVista" type="Camera3D" parent="InspectionCameras"]
transform = ''' + xform_trs((0.75, 4.35, 13.8), (-0.09, -0.04, 0.0)) + '''
fov = 50.0
far = 1200.0

[node name="Cam2_InlandVista" type="Camera3D" parent="InspectionCameras"]
transform = ''' + xform_trs((0.0, 3.10, 8.80), (-0.04, pi, 0.0)) + '''
fov = 50.0
far = 1200.0

[node name="Cam3_WestSandyBeach" type="Camera3D" parent="InspectionCameras"]
transform = ''' + xform_trs((-52.0, eval_basin_terrain(-52.0, 3.2) + 1.85, 3.2), (-0.08, -1.16, 0.0)) + '''
fov = 50.0
far = 1200.0

[node name="Cam4_MeadowBluffOverlook" type="Camera3D" parent="InspectionCameras"]
transform = ''' + xform_trs((34.0, eval_basin_terrain(34.0, 35.0) + 2.30, 35.0), (-0.17, 0.58, 0.0)) + '''
fov = 50.0
far = 1200.0

[node name="Cam5_Tactical25D" type="Camera3D" parent="InspectionCameras"]
transform = ''' + xform_trs((-13.5, 16.2, 15.5), (-0.9163, -0.15, 0.0)) + '''
fov = 30.0
far = 1200.0

[node name="Cam6_WorldOverview" type="Camera3D" parent="InspectionCameras"]
transform = ''' + xform_trs((96.0, 82.0, 38.0), (-0.62, 1.34, 0.0)) + '''
fov = 46.0
far = 1200.0

[node name="HUD" type="CanvasLayer" parent="."]

[node name="Panel" type="PanelContainer" parent="HUD"]
offset_left = 14.0
offset_top = 14.0
offset_right = 560.0
offset_bottom = 110.0

[node name="Margin" type="MarginContainer" parent="HUD/Panel"]
layout_mode = 2
theme_override_constants/margin_left = 10
theme_override_constants/margin_top = 8
theme_override_constants/margin_right = 10
theme_override_constants/margin_bottom = 8

[node name="InfoLabel" type="Label" parent="HUD/Panel/Margin"]
layout_mode = 2
text = "Shoreline World"
'''

    node_lines = []
    for parent, name, kind, eid, trs, extra in sa.nodes:
        if kind == "instance":
            node_lines.append(f'[node name="{name}" parent="{parent}" instance=ExtResource("{eid}")]')
            if trs:
                node_lines.append(f"transform = {trs}")
        else:
            node_lines.append(f'[node name="{name}" type="Node3D" parent="{parent}"]')
            for ex in extra:
                node_lines.append(ex)
        node_lines.append("")

    WORLD_TSCN.parent.mkdir(parents=True, exist_ok=True)
    WORLD_TSCN.write_text(header + "\n" + "\n".join(node_lines), encoding="utf-8")
    print(f"Generated {WORLD_TSCN} ({len(sa.nodes)} scene nodes, {len(sa.used)} distinct asset refs).")


if __name__ == "__main__":
    build_world()
