"""Compile a profile and saved edits to ordinary relative shape keys."""

import json
from copy import deepcopy
from dataclasses import dataclass
from itertools import product
from pathlib import Path

import numpy as np

from .surface import bounded, fade, hash_array, reject_extra, triple
from .transfer import Direct, Library, Rails, Transfer, check_rows

FORMAT = "old-sea-studio/1"


def stable(obj):
    return json.dumps(obj, ensure_ascii=False, separators=(",", ":"), sort_keys=True, allow_nan=False)


@dataclass
class Key:
    name: str
    delta: np.ndarray
    # Tuple of (control name, direction). 0 is a signed, freely weighted layer.
    factors: tuple

    def amount(self, values):
        w = 1.0
        for label, sign in self.factors:
            v = values.get(label, 0.0)
            w *= max(0.0, v * sign) if sign else v
        return w


def apply_keys(keys, values, rest):
    result = rest.copy()
    for k in keys:
        w = k.amount(values)
        if w:
            result += k.delta * w
    return result


def normalize(d, peak):
    length = np.linalg.norm(d, axis=1).max()
    if length < 1.0e-7:
        raise ValueError("No displacement reached this region")
    return d * (bounded(peak, 0, 60, "peak") / length)


def offset_layer(surface, displacement, label="局部雕刻"):
    """Keep arbitrary edits as portable, topology-bound sparse millimetre vectors."""
    ids = np.flatnonzero(np.linalg.norm(displacement, axis=1) > 1.0e-5)
    if not len(ids):
        raise ValueError("No changed points to record")
    return {
        "tool": "delta",
        "name": label,
        "topology": surface.topology,
        "indices": ids.tolist(),
        "mm": displacement[ids].round(6).tolist(),
        "weight": 1.0,
    }


def sculpt_delta(surface, layer):
    if layer["topology"] != surface.topology:
        raise ValueError("Sculpt layer topology mismatch")
    ids = np.asarray(layer["indices"])
    d = np.array(layer["mm"], dtype=float)
    if (
        ids.ndim != 1
        or not np.issubdtype(ids.dtype, np.integer)
        or not len(ids)
        or ids.min() < 0
        or ids.max() >= surface.n
        or len(np.unique(ids)) != len(ids)
        or d.shape != (len(ids), 3)
        or not np.isfinite(d).all()
    ):
        raise ValueError("Invalid sparse sculpt data")
    out = np.zeros_like(surface.rest)
    out[ids] = d
    return out


def wrap_lid(points, d, eye):
    """Slide along the corneal arc instead of cutting through the eye."""
    x, y, z = points.T
    cx, cy, cz = eye["x"], eye["y"], eye["z"]
    rx, ry, rz = eye["radii"]
    u = np.abs(x)
    ease = fade((u - eye["inside"]) / 9.0) * fade((eye["outside"] - u) / 9.0)
    result = d * ease[:, None]

    def depth(height):
        return ry * np.sqrt(np.maximum(0.03, 1.0 - ((u - cx) / rx) ** 2 - ((height - cz) / rz) ** 2))

    influence = fade((y - cy) / 7.0) * fade((12.0 - z) / 6.0)
    result[:, 1] += (depth(z + result[:, 2]) - depth(z)) * influence
    return result


class Model:
    """Per-mesh session. Edits refer only to stable group names, masks and profile coordinates."""

    def __init__(self, surface, profile, folder, library=None):
        self.surface = s = surface
        self.profile = profile
        self.library = library or Library()
        if profile["topology"] != s.topology or profile["unit"] != "mm":
            raise ValueError("Unexpected control cage. Supply a matching mapped profile.")
        pairs = Path(folder) / profile["mapping"] if "mapping" in profile else None
        if profile.get("native"):
            check_rows(profile, s)
        if profile.get("native") == "mpfb":
            self.transfer = Direct(self.library, s)
        elif profile.get("native") == "gnm":
            from .bases import gnm

            src = gnm()
            if not np.allclose(src["positions"][src["skin"]], s.rest, rtol=0, atol=2e-5):
                raise ValueError("GNM basis differs from the pinned template")
            self.transfer = Rails(self.library, s, pairs, profile)
        else:
            self.transfer = Transfer(self.library, s, pairs, profile.get("partitions", []))
        self.spec = {row["id"]: row for row in profile["channels"]}
        if len(self.spec) != len(profile["channels"]):
            raise ValueError("Duplicate channel")
        self.stamp = {
            "format": FORMAT,
            "profile": profile["id"],
            "basis": s.identity,
            "topology": s.topology,
            "rules": hash_array(
                np.frombuffer(
                    stable(
                        [
                            profile,
                            json.loads(pairs.read_text()) if pairs else None,
                            self.library.meta,
                            {k: hash_array(w.astype("<f4")) for k, w in s.groups.items()},
                        ]
                    ).encode(),
                    dtype="u1",
                )
            ),
        }
        self.endpoints = {
            (name, sign): self.endpoint(row, sign)
            for name, row in self.spec.items()
            for sign in (1, -1)
        }
        self.fixed = self.make_keys()

    def endpoint(self, row, sign):
        s = self.surface
        if "axis" in row:
            from .bases import gnm

            packed = gnm()
            return sign * packed["axes"][row["axis"], packed["skin"]].astype(float)
        src = row.get("source")
        mask = s.mask(row["mask"])
        d = np.zeros_like(s.rest)
        if src:
            if isinstance(src, str):
                v = self.transfer.channel(src, -sign if row.get("reverse") else sign)
                v *= mask[:, None]
            else:
                if len(row["mask"]) != len(src):
                    raise ValueError("One region per source required")
                v = sum(
                    self.transfer.channel(k, sign) * s.mask(zone)[:, None]
                    for k, zone in zip(src, row["mask"])
                )
            d += normalize(v * triple(row.get("axes", 1)), row["peak"])
        if "vector" in row:
            d += sign * s.brush({"tool": "move", "mask": row["mask"], "vector": row["vector"]}, s.rest)
        d = s.blur(d, row.get("soften", 2)) * np.minimum(1.0, mask[:, None] * 4)
        if row.get("wrap"):
            d = wrap_lid(s.rest, d, self.profile["eye"])
        return d * (1.0 - s.mask(row.get("protect", [])))[:, None]

    def make_keys(self):
        keys = []
        for (name, sign), v in self.endpoints.items():
            keys.append(Key(name + ("_Pos" if sign == 1 else "_Neg"), v, ((name, sign),)))
        for link in self.profile.get("corrections", []):
            a, b = link["pair"]
            for i, j in product((1, -1), repeat=2):
                da, db = self.endpoints[a, i], self.endpoints[b, j]
                # Only soften the excess in the common part, leaving each single channel intact.
                length = np.linalg.norm(da + db, axis=1)
                overlap = np.minimum(np.linalg.norm(da, axis=1), np.linalg.norm(db, axis=1))
                budget = link["soft_limit"]
                strength = fade(overlap / (0.28 * budget)) * fade((length / budget - 0.35) / 1.2)
                d = -0.23 * strength[:, None] * (da + db)
                if np.max(abs(d)) > 0.0001:
                    keys.append(Key(f"Pair.{a}{i:+}.{b}{j:+}", d, ((a, i), (b, j))))
        return keys

    def recipe(self, description):
        reject_extra(description, "format profile topology basis rules name controls layers locks")
        for k, v in self.stamp.items():
            if description.get(k, v) != v:
                raise ValueError("Incompatible " + k + ". Load the matching working copy.")
        if "format" in description and not set(self.stamp).issubset(description):
            raise ValueError("Saved study is missing an identity field")
        state = dict(
            self.stamp, name=description.get("name", "未命名"), controls={}, layers=[], locks=[]
        )
        if not isinstance(state["name"], str) or not state["name"].strip():
            raise ValueError("A study needs a name")
        for key, v in description.get("controls", {}).items():
            if key not in self.spec:
                raise ValueError("Unknown profile control " + key)
            state["controls"][key] = bounded(v, -1, 1, key)
        for field in ("layers", "locks"):
            if not isinstance(description.get(field, []), list):
                raise TypeError("Expected an array for " + field)
            state[field] = deepcopy(description.get(field, []))
        for op in state["layers"]:
            if not isinstance(op, dict) or "tool" not in op:
                raise ValueError("Each layer needs a tool")
            op.setdefault("name", op["tool"])
            if not isinstance(op["name"], str) or not op["name"].strip():
                raise ValueError("Layer name must be non-empty")
            op["weight"] = bounded(op.get("weight", 1.0), -2, 2, op["name"])
        return state

    def layer(self, op):
        s = self.surface
        reject_extra(
            op,
            "name weight when tool mask side protect symmetric source direction gain peak blur axes "
            "vector mm pivot factor degrees axis strength steps topology indices",
        )
        if op["tool"] == "delta":
            d = sculpt_delta(s, op) * s.selection(op)[:, None]
        elif op["tool"] == "target":
            direction = op.get("direction", 1)
            if direction not in (-1, 1):
                raise ValueError("Target direction must be 1 or -1")
            d = self.transfer.channel(
                op["source"], direction, op.get("blur", 0 if isinstance(self.transfer, Direct) else 3)
            )
            d *= s.selection(op)[:, None] * triple(op.get("axes", 1))
            if "peak" in op:
                d = normalize(d, op["peak"])
            d *= bounded(op.get("gain", 1), -4, 4, "gain")
        else:
            d = s.brush(op, s.rest)
        if not np.isfinite(d).all() or np.max(abs(d)) > 100.0:
            raise ValueError("Invalid layer displacement (mm)")
        return d

    def compile(self, state):
        s = self.surface
        state = self.recipe(state)
        open_mask = (1.0 - s.mask(state["locks"]))[:, None]

        def protected(k):
            if not self.profile.get("native") or not state["locks"]:
                return k.delta * open_mask
            # A partial lock must never separate a globe from its lid, or one
            # side of the closed mouth from the other. Freeze the coupled unit.
            prop = k.factors[0][0]
            weight = open_mask.copy()
            identity = "axis" in self.spec.get(prop, {})
            for core, area, enabled in (
                ("lid", "orbit", identity or prop in ("eye_span", "eye_depth")),
                ("seam", "mouth", identity or prop == "perioral"),
            ):
                if enabled and (weight[s.mask(core) > 0] < 1 - 1e-7).any():
                    weight = np.minimum(weight, (1 - s.mask(area))[:, None])
                    if not identity:
                        return np.zeros_like(k.delta)
            return k.delta * weight

        keys = [Key(k.name, protected(k), k.factors) for k in self.fixed]
        values = {label: state["controls"].get(label, 0.0) for label in self.spec}
        for i, op in enumerate(state["layers"]):
            slot = f"edit_{i:03d}"
            values[slot] = bounded(op.get("weight", 1.0), -2, 2, slot)
            factors = [(slot, 0)]
            when = op.get("when", {})
            if not isinstance(when, dict) or len(when) > 4:
                raise ValueError("Use at most four signed controls in a layer condition")
            for k, sign in when.items():
                if k not in self.spec or type(sign) != int or sign not in (1, -1):
                    raise ValueError("Use signed profile channels to trigger a correction")
                factors.append((k, sign))
            keys.append(Key(slot, self.layer(op) * open_mask, tuple(factors)))
        return keys, values
