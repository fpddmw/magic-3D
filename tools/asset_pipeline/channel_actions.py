"""Bake the optional E03/E06 gesture library to the existing robed skeleton.

The source, skin, staff socket, scale, timing and retargeter are shared with
mage_motions. The gesture has no knowledge of what the actor is sustaining.
"""

from scipy.interpolate import PchipInterpolator

from retarget_character_motions import (
    Actor, Gltf, HAND_BASIS, MAGE_READY, REST_BODY, ROOT, SOURCE,
    check_source, resource, rx, ry, rz,
)

OUT = ROOT / "game/art_kit/E_director/channel/mage_channel.tres"
# Fixed feet. The breath travels from the pelvis through the shoulder to
# the supinating wrist, with a small delay on the return. Each key is
# frame, body, staff arm, free arm. Angles are anatomical degrees.
READY = (.46, 6, 8.54, 0, 17, 0, 0)
HOLD = ((.012, -.044, -.016, -8, -1, -13, -2, 0, 0),
        (3, 9, 25, -16, 67, -32, 6), (6, 57, 24, 26, 45, 63, -16))
KEYS = {
    "channel_loop": [
        (0, *HOLD),
        (21, (.006, -.041, -.023, -9, -2, -14, -2, 0, 0),
         (3, 11, 24, -16, 67, -33, 6), (6, 60, 24, 25, 42, 66, -16)),
        (46, (-.004, -.033, -.026, -9, -2, -15, -3, 0, 0),
         (4, 12, 23, -17, 65, -32, 6), (7, 61, 26, 23, 44, 71, -14)),
        (73, (.006, -.041, -.018, -8, -1, -14, -2, 0, 0),
         (3, 10, 24, -16, 66, -31, 6), (6, 58, 25, 25, 46, 66, -13)),
        (96, *HOLD),
    ],
    "channel_release": [
        (0, *HOLD),
        (6, (.014, -.041, -.017, -8, -2, -14, -3, 0, 0),
         (3, 9, 25, -15, 65, -34, 5), (7, 62, 24, 27, 43, 78, -10)),
        (13, (.012, -.052, -.014, -8, 1, -12, 2, 0, 0),
         (3, 10, 24, -16, 64, -35, 6), (4, 55, 28, 19, 26, 31, -26)),
        (21, (.008, -.046, -.006, -5, 2, -8, 4, 0, 0),
         (2, 7, 22, -14, 68, -33, 3), (2, 33, 25, 13, 22, 8, -14)),
        (31, (-.003, -.016, .003, -2, 0, -3, 2, 0, 0),
         (2, 4, 19, -9, 63, -33, 3), (1, 10, 14, 5, 15, -6, -4)),
        (42, REST_BODY, MAGE_READY, READY),
    ],
    "channel_interrupted": [
        (0, *HOLD),
        (7, (.018, -.067, .043, -12, 6, -14, 6, 0, 0),
         (1, 3, 32, -15, 76, -29, 8), (8, 32, 34, 31, 83, 26, -10)),
        (18, (.032, -.098, .062, -5, 8, -9, 7, 0, 0),
         (0, -6, 31, -17, 74, -35, 10), (4, 16, 21, 30, 68, 7, -12)),
        (33, (.018, -.044, .024, -2, 3, -4, 3, 0, 0),
         (1, 0, 24, -11, 63, -35, 5), (2, -1, 15, 6, 32, -5, -7)),
        (52, REST_BODY, MAGE_READY, READY),
    ],
}


class ChannelActor(Actor):
    action_keys = {k: [row[:3] for row in v] for k, v in KEYS.items()}
    free_hand = {k: PchipInterpolator([r[0] for r in v], [r[3] for r in v]) for k, v in KEYS.items()}

    def model_pose(self, clip, frame, total):
        m = super().model_pose(clip, frame, total)
        if clip not in KEYS:
            return m
        lift, elev, spread, roll, flex, twist, tip = self.free_hand[clip](frame)
        chest = self.id["UpperChest"]
        shoulder = self.id["LeftShoulder"]
        clavicle = m[chest, :3, :3] @ self.rest[chest, :3, :3].T @ rz(-lift)
        m[shoulder, :3, :3] = clavicle @ self.rest[shoulder, :3, :3]
        upper = clavicle @ rz(-spread) @ rx(elev) @ ry(roll)
        fore = upper @ rx(flex)
        self.set_arm(m, "Left", upper, fore, fore @ ry(twist) @ rx(tip) @ HAND_BASIS)
        for name in ("LeftUpperArm", "LeftLowerArm", "LeftHand"):
            i = self.id[name]
            parent = m[self.asset.parent[i]]
            m[i, :3, 3] = parent[:3, 3] + parent[:3, :3] @ self.asset.rest[i, :3, 3]
        return m


if __name__ == "__main__":
    check_source()
    OUT.parent.mkdir(parents=True, exist_ok=True)
    resource(ChannelActor("mage", Gltf(SOURCE)), clips=KEYS, destination=OUT)
