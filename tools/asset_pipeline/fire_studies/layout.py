"""Lighting, reference optics and scales for the offline plates."""


def frame_camera(case, side=False):
    directions = {
        "hearth": ((0.67, -3.28, 0.82), (0, 0, 0.571), 3.22),
        "jet": ((1.68, -8.55, 2.73), (-0.53, 0.0, 1.46), 7.32),
        "breaker": ((1.15, -12.4, 2.74), (0.43, 0.0, 1.49), 10.35),
        "vigil": ((0.83, -20.1, 3.35), (0.29, 0, 2.93), 18.12),
        "338": ((0.22, -7.95, 1.76), (0.01, 0, 1.239), 5.28),
        "360": ((1.68, -27.5, 4.15), (0.47, 0.02, 2.77), 15.82),
    }
    eye, target, w = directions[case]
    if side:
        x, y, z = target
        if case == "breaker":
            target = (x, y, z - 0.45)
        eye = (x - w * 1.58, y - 0.67 * w, z + 0.24 * w)
        w *= 1.12
    return eye, target, w


# Each light is a basis response of the same receiving surface.
# (point, radius, radiometric control). No per-frame lighting animation.
def anchors(case):
    if case == "hearth":
        return [
            ((x, y, z), 0.24, 52)
            for x, y, z in (
                (-0.235, -0.018, 0.143),
                (0.024, 0.056, 0.24),
                (0.236, -0.046, 0.146),
                (0.0, 0.02, 0.72),
            )
        ]
    if case == "jet":
        return [
            ((x, 0, h), 0.47, 390)
            for x, h in ((-2.55, 1.12), (-1.51, 1.24), (-0.4, 1.36), (0.65, 1.58), (1.7, 1.88))
        ]
    if case == "breaker":
        return [
            ((x, 0.0, z), 0.83, 710)
            for x, z in [
                (-3.4, 0.71),
                (-2.02, 0.9),
                (-0.64, 0.67),
                (0.68, 0.81),
                (2.1, 1.0),
                (3.4, 1.65),
                (0.52, 2.98),
            ]
        ]
    if case == "vigil":
        return [
            ((x, y, z), 0.93, 1260)
            for x, y, z in (
                (-4.16, 0.12, 1.48),
                (-2.27, 1.53, 1.19),
                (0.0, 2.16, 0.93),
                (2.39, 1.86, 1.21),
                (4.14, 0.19, 1.68),
                (3.14, -1.1, 3.16),
                (1.18, -1.23, 3.82),
                (-1.52, -1.1, 3.53),
                (-3.36, -0.25, 2.77),
                (-1.06, -1.36, 1.18),
            )
        ]
    return []


SLAB_Z = -0.315


def floor_z(case):
    return SLAB_Z if case == "hearth" else -0.004


# Order shared by the transfer and two independent renderers.
CHANNELS = ("portions_J_m3", "one_per_cell_J_m3", "spread_J_m3", "light_W_m3")
