"""Re-skin the robed free hand without changing the shared mesh or textures.

The source rig is retained until the alternative skin is signed off. Export
a full GLB so that inspection and re-import never depend on runtime patching.
"""

import numpy as np

from rig_and_bake_characters import ASSETS, accessor, glb_read, skin_channels, write_glb


def free_hand_skin(source, out):
    doc, raw = glb_read(source)
    binary = bytearray(raw)
    surface, = doc["meshes"][0]["primitives"]
    attributes = surface["attributes"]
    joints, weight = skin_channels(doc, binary, attributes)
    names = np.asarray([doc["nodes"][b]["name"] for b in doc["skins"][0]["joints"]])
    skin = names[joints]
    # Forearm and hand vertices should not move with a nearby fold of
    # the robe. Feather out toward the elbow, retaining the original
    # distribution among arm / glove joints and all non-arm vertices.
    distal = (weight * np.isin(skin, ["LeftHand", "LeftLowerArm"])).sum(axis=1)
    amount = np.clip((distal - .2) / .45, 0., 1.)
    amount = amount * amount * (3. - 2. * amount)
    lower = np.isin(skin, ["Hips", "LeftUpperLeg", "LeftLowerLeg", "RightUpperLeg", "RightLowerLeg"])
    selected = ((weight * lower).sum(axis=1) > 0.) & (amount > 0.)
    if not selected.any():
        raise ValueError("No cross-body influence on the free hand")
    w = weight[selected] * (1. - amount[selected, None] * lower[selected])
    w /= w.sum(axis=1, keepdims=True)
    order = np.argsort(-w, axis=1, kind="stable")
    joints[selected] = np.take_along_axis(joints[selected], order, axis=1)
    weight[selected] = np.take_along_axis(w, order, axis=1)
    for k in range(weight.shape[1] // 4):
        group = slice(4 * k, 4 * k + 4)
        accessor(doc, binary, attributes[f"WEIGHTS_{k}"])[:] = weight[:, group]
        accessor(doc, binary, attributes[f"JOINTS_{k}"])[:] = joints[:, group]
    for image in doc["images"]:
        image["uri"] = "../" + image["uri"]
    out.parent.mkdir(parents=True, exist_ok=True)
    write_glb(out, doc, binary)


if __name__ == "__main__":
    free_hand_skin(ASSETS / "mage.glb", ASSETS / "free_hand/mage.glb")
