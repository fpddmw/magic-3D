# Quaternius Universal Animation Library

The animation source is Quaternius's Universal Animation Library Standard, distributed under [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/). The asset mirror and its license are available at [J-Ponzo/gltf-universal-animation-library](https://github.com/J-Ponzo/gltf-universal-animation-library/tree/e24c23cf2a1323488a3faa226ea7ea21f644b73e).

The pinned revision is `e24c23cf2a1323488a3faa226ea7ea21f644b73e`. The Standard glTF provides 46 source clips. Model and material assets have separate provenance.

| Source file in `glTF/` | SHA-256 |
|---|---|
| `AnimationLibrary_Godot_Standard.gltf` | `0ff075c7ad6855c5c2c37a171592ee8f0d6ab2f58259e2be77a9b63dd8027765` |
| `AnimationLibrary_Godot_Standard.bin` | `6e65377d81558333c4093dbb144a48fd19019343d82b1a3a7992a98ec0e0543c` |

The importer checks both source digests above and the CC0 license digest `a2010f343487d3f7618affe54f789f5487602331c0a8d03f49e9a7c547cf0499` before rebuilding.

| Role | Clip | Source contribution and authored changes |
|---|---|---|
| Both | Reference | `A_TPose` supplies the calibration frame. |
| Both | `idle` | `Idle_Loop` supplies a small chest and pelvis residual. Each equipped stance has its own clavicle, elbow, wrist and planted feet. |
| Mage | `move` | `Walk_Loop`, fitted to the robe, with a counter-rotating shoulder girdle and carried staff. |
| Mage | `cast` | `Idle_Loop` supplies the neutral torso residual and `Walk_Loop` contributes the lead-leg pose. The weight transfer, staff draw, extension and return are newly keyed. |
| Mage | `dodge` | `Roll` supplies the forward revolution and tuck. Forearm pronation carries the staff through the roll in 0.65 seconds. |
| Mage | `channel_loop` | `Idle_Loop` supplies breathing. A keyed, lowered pelvis, staggered stance and raised staff form a 96-frame closed loop. |
| Mage | `channel_release`, `channel_interrupted` | Both begin in the held stance. The release drives the staff forward on frame 12. The interruption uses a `Hit_Chest` residual, a backward step and a newly keyed staff recovery. |
| Mage | `cast_t1_quick`, `cast_t3_ritual` | Separate `Idle_Loop`-based controls drive the short snap and the long overhead draw. Release occurs at frames 14 and 144 respectively. |
| Knight | `move` | `Walk_Formal_Loop` supplies the armored gait. The sword arm follows the shoulder. |
| Knight | `heavy_cleave` | `Idle_Loop` supplies the neutral torso residual. The load over the rear foot, raised sword, passing strike, braking and return are newly keyed. |
| Knight | `stagger` | `Hit_Chest` supplies the recoil residual. The right foot steps back, accepts weight and returns. |
| Knight | `poise_break` | `Hit_Chest` starts the recoil. Authored leg and pelvis curves carry the armored body down onto the right knee, hold the load and raise it back into guard over 142 frames. |

The seven carried-arm channels and nine weight-transfer/stance channels are editable Blender 4.5 Bezier F-curves. The build samples the Blender Actions at 120 Hz and exports local bone rotations and one pelvis translation track. The game controller owns horizontal locomotion. Both combat clips retain the original five 60 Hz markers. Native control Actions are saved under `.local/motion_lib/equipped/{mage,stone_knight}/equipped_controls.blend` during a rebuild.

Run after importing the two bodies and their weapons.

```sh
PYTHONDONTWRITEBYTECODE=1 .local/char3d/venv/bin/python tools/asset_pipeline/retarget_character_motions.py
```

## Optional sustaining gestures

The [E03/E06 library](../../art_kit/E_director/channel/mage_channel.tres) uses
the same pinned UAL1 calibration and idle residual. The interruption also
uses the `Hit_Chest` residual. The [gesture authoring pass](../../../tools/asset_pipeline/channel_actions.py)
keys the pelvis, planted stance, clavicles, elbows and wrists for sustained
hold, deliberate release and interruption. It preserves the original library
and beat markers. The [free-hand skin](../models/characters/free_hand/mage.glb)
is a weight revision of the existing mage, with the same geometry, UVs,
skeleton and texture files. The [skin pass](../../../tools/asset_pipeline/free_hand_skin.py)
removes stray leg and hip influence on the distal free arm. Both are currently
bound only to the AtomicStudio gallery.
