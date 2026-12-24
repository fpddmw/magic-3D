"""Controlled v0.5 six-face extension for finite motion and material contributions.

One node per studied clause. Combining clauses requires a second admission.
Neither motion samples nor renderer parameters are authored here.
"""

from copy import deepcopy
from enum import Enum
from math import dist, floor, hypot, isfinite, pi
from pathlib import Path

from tools.magic_dsl_v0_3.admission import check
from . import material_process as timing
from tools.magic_dsl_v0_3.schema import REG, read

DATA = Path(__file__).resolve().parents[2] / "game/data/magic_v0_5/flow"
T = read(DATA / "tariff.json")
MATERIALS = read(DATA / "materials.json")
MOTION = read(DATA / "motion_contract.json")
GAS = read(DATA / "mixture_contract.json")
EDITION = T["edition"]
ORGANIZED = "0.5.flow.3"


def organize(recipe, plans, tree):
    """G1 lowers one cadence to ordinary release edges, after local renaming."""
    path = "organize"
    _fields(tree, "on body", path)
    body = tree["body"]
    _fields(body, "cadence prepare trigger release", path)
    check(body["cadence"] == "coil_snap", path, "unknown cadence")

    def leaves(node, depth=0):
        check(depth <= REG["limits"]["nodes"], path, "organize nesting limit")
        if type(node) is dict and "all" in node:
            _fields(node, "all", path)
            check(type(node["all"]) is list and node["all"], path, "empty parallel")
            return [k for child in node["all"] for k in leaves(child, depth + 1)]
        _fields(node, "act", path)
        key = node["act"]
        check(type(key) is str and key in plans and len(plans[key].processes) == 1, path, "unknown action")
        return [key]

    _fields(body["release"], "act", path)
    prep, post = leaves(body["prepare"]), leaves(body["release"])
    host = tree["on"]
    check(type(host) is str and host in prep and body["trigger"] == {host: "release"} and len(post) == 1
          and len(set(prep + post)) == len(prep) + 1, path, "one trigger, one distinct successor")

    def anchor(k):
        rule = plans[k]
        return dict(rule.bindings)[rule.selector.input]
    check(all(anchor(k) == anchor(host) for k in prep + post), path, "different anchors")
    schedule = dict(prepare=sorted(plans[k].entry for k in prep),
                    trigger=plans[host].entry, release=plans[post[0]].entry)
    proc = recipe["Processes"]
    proc["entry"].remove(schedule["release"])
    trigger = next(n for n in proc["nodes"] if n["id"] == schedule["trigger"])
    next(edge for edge in trigger["on"] if edge["event"] == "release")["to"] = [schedule["release"]]
    proc["cadence"] = schedule
    recipe["version"] = ORGANIZED
    recipe["Expression"] = [dict(cadence="coil_snap.1", **deepcopy(schedule))]


def _check_cadence(proc, nodes, subjects, expression, path):
    card = proc["cadence"]
    _fields(card, "prepare trigger release", path)
    prep, host, post = card["prepare"], card["trigger"], card["release"]
    check(type(prep) is list and all(type(k) is str and k in nodes for k in prep)
          and host in prep and type(post) is str and post in nodes and post not in prep
          and prep == sorted(set(prep)) and sorted(proc["entry"]) == sorted(nodes.keys() - {post})
          and expression == [dict(cadence="coil_snap.1", **card)], path, "invalid cadence binding")
    modes = set()
    flame = nodes[host]["active"][0].get("motion", {}).get("channel") == "flame"
    for k, node in nodes.items():
        check(node["on"] in ([dict(event="timeout", when="always", to=[]),
                              dict(event="release", when="always", to=[post] if k == host else [])],
                             [dict(event="release", when="always", to=[post] if k == host else []),
                              dict(event="timeout", when="always", to=[])]), path, "invalid release edge")
        check(len(node["active"]) == 1, path, "one action per use")
        op = node["active"][0]
        if op.get("selection") == "mixture":
            check(flame and k not in prep and k != post, path, "source cannot drive cadence")
            continue
        m = op.get("motion", {})
        mode = op.get("mode", op["ability"])
        geo = subjects[op["target"]]["spatial"]["geometry"]
        check(flame == (m.get("channel") == "flame"), path, "incompatible motion channels")
        if flame:
            check(geo["shape"] == "sphere" or geo["shape"] == "path" and len(geo["points_m"]) == 2,
                  path, "unsupported flame footprint")
        else:
            check(m.get("support") == "bulk" and m.get("selection") == "once"
                  and "follow" not in m, path, "unsupported membership")
        if k == post:
            check(mode == ("along" if flame else "impulse") and op.get("window_s", [0])[0] == 0,
                  path, "invalid successor")
            continue
        if k in prep:
            check(mode in ("tangent", "radial"), path, "unsupported preparation")
        elif flame:
            check(mode == "radial" and geo["shape"] == "sphere", path, "unsupported flame support")
        else:
            check(mode in ("plane", "counter_gravity"), path, "unsupported parallel support")
        role = (mode, geo["shape"])
        check(role not in modes, path, "duplicate driver")
        modes.add(role)


PUMP = "metered_gather"
CREATE = "metered_create"
INTERCEPT = "intercept_flux"
SUPPLIES = {PUMP: "draw", CREATE: "create", INTERCEPT: "intercept"}
METER = {"supply", "rate_kg_s", "speed_m_s", "offset_m", "launch"}
OPERATIONS = {
    "bias_growth": ("Constrain", {"direction", "strength"}),
    "exchange_heat": ("Exchange", {"selection", "direction", "power_w"}),
    PUMP: ("Transport", METER),
    INTERCEPT: ("Transport", {"supply", "rate_kg_s", "total_kg"}),
    CREATE: ("Create", METER | {"outlet", "total_kg"}),
    "counter_gravity": ("Drive", set()),
    "accelerate": ("Drive", {"direction", "distribution"}),
    "guide_velocity": ("Drive", {"mode", "reach_m", "speed_m_s", "response_s"}),
    "normal_boundary": ("Constrain", {"allowed_side", "tangent"}),
}


class FlowPort(str, Enum):
    """Only available on an opted-in recipe, never on the frozen wire."""
    HANDLE = "FlowHandle"
    MATERIAL = "MaterialHandle"


FLOW = FlowPort.HANDLE
MATERIAL = FlowPort.MATERIAL
# All alternatives are authored on the learned clause. A metering choice
# is repriced as an inlet, never hidden in geometry or the quoted budget.
FLOW_SLOTS = {
    "inlet_speed": {"speed_m_s"},
    "aperture_dimensions": {"size_m"},
    "aperture_profile": {"shape", "weight"},
    "spatial_extent": {"geometry"},
    "guide_response": {"speed_m_s", "response_s", "reach_m"},
    "boundary_side": {"allowed_side"},
    "phase_filter": {"phase"},
    "motion_material": {"follow"},
    "motion_members": {"members"},
    "motion_receiver": {"channel", "selection"},
    "material_reference": {"track", "seek_m"},
    "seed_layout": {"count", "span_m", "spread_rad"},
    "cross_section": {"section_m", "taper_m_inv"},
    "steering": {"bend_rad_m"},
    "seed_depth": {"depth_m"},
    "face_mobility": {"lateral_ratio"},
    "substrate": {"attachment"},
    "inlet_capacity": {"rate_kg_s", "total_kg"},
}
PORTS = (FLOW, MATERIAL)


# A learned clause declares which bounded physical inputs may vary. They
# cannot replace its receiver, mechanism, authority, target or mass limit.
REGIONAL = {"geometry", "line_weights", "window_s"}
VALVE = {"rise_s", "fade_s"}


def regional_fields(op):
    if op.get("selection") == "mixture":
        if op["ability"] == "exchange_heat":
            return REGIONAL | VALVE | {"direction", "holding", "transfer", "power_w", "total_j"}
        if op["ability"] == "metered_dispersion":
            if "power_w" in op:
                return REGIONAL | VALVE | {"power_w", "total_j", "velocity_m_s"}
            return REGIONAL | VALVE | {"rate_kg_s", "total_kg", "velocity_m_s"}
    if "motion" in op:
        if op["ability"] == "impulse":
            return REGIONAL
        # Vary an existing response only. The acquisition envelope and
        # target distance are independent and both are checked at admission.
        fields = REGIONAL | {"holding", "rise_s"} | ({"response_s", "speed_m_s"} & op.keys())
        if op.get("mode") == "along":
            fields -= {"line_weights", "holding"}
        if "radius_m" in op:
            fields.add("target_radius_m")
            if op.get("mode") in ("radial", "inside", "outside"):
                fields.add("guide_frame")
        return fields
    return set()


def apply_regional(recipe, op, values):
    subject = next(s for s in recipe["Subjects"] if s["id"] == op["target"])
    spatial = subject["spatial"]
    for key, value in values.items():
        if key == "geometry":
            spatial[key] = deepcopy(value)
        elif key in ("rise_s", "guide_frame") and "motion" in op:
            op["motion"][key] = value
        elif key == "target_radius_m":
            op["radius_m"] = value
        else:
            op[key] = deepcopy(value)
    # The same envelope must bound acquisition and the final, priced act.
    _volume(subject, "region")
    geo = spatial["geometry"]
    check(geo["shape"] in ("sphere", "path"), "region", "expected a bounded point or path")
    return region_radius(geo)


def _regional_inputs(op, geo, path):
    if "line_weights" in op:
        weights = op["line_weights"]
        check(geo["shape"] == "path" and type(weights) is list and len(weights) == len(geo["points_m"])
              and all(_number(w, 1, -1) and w >= 0 for w in weights) and max(weights) == 1
              and (geo["points_m"][0] != geo["points_m"][-1] or weights[0] == weights[-1]),
              path, "expected continuous nonnegative line densities normalised to peak one")
    return {"line_weights", "window_s", "holding"} & op.keys()


def _holding_price(op, subject, span, path):
    # Charging and output are disjoint intervals, both bounded by the same
    # channel ceiling. Neither creates a new inventory of material.
    h = op["holding"]
    _fields(h, "evidence charge_s capacity_j draw_w release_w response_s speed_m_s width_m", path)
    kinetic = "motion" in op
    if kinetic:
        check(op["ability"] != "impulse" and op["motion"]["selection"] == "once"
              and h["evidence"] == "rotation", path, "unsupported mechanical source")
    else:
        check(op.get("selection") == "mixture" and op["ability"] == "exchange_heat"
              and op["direction"] == "supply" and h["evidence"] in ("reaction", "excess"),
              path, "unsupported heat source")
    limit = MOTION["total_energy_j"] if kinetic else op["total_j"]
    check(subject["spatial"]["geometry"]["shape"] == "sphere"
          and _number(h["width_m"], subject["spatial"]["geometry"]["radius_m"], .039)
          and _number(h["charge_s"], span, .033) and h["charge_s"] < span
          and _number(h["capacity_j"], limit) and _number(h["draw_w"], op["power_w"])
          and _number(h["release_w"], op["power_w"]) and _number(h["response_s"], 2., .039)
          and _number(h["speed_m_s"], T["max_speed_m_s"]), path, "invalid bounded support")
    price = MOTION["per_watt"] if kinetic else T["per_heat_w"]
    return (T["binding"] + T["guide_per_speed"]*h["speed_m_s"]
            + price*(h["draw_w"] + h["capacity_j"]/span))


def apply_flow_slots(recipe, op, changes):
    """Exactly one scoped operation. Modifiers belong to its private copy."""
    subject = next(s for s in recipe["Subjects"] if s["id"] == op["target"])
    for key, value in changes.items():
        if key in ("follow", "members", "channel", "selection"):
            op["motion"][key] = value
        elif key == "geometry":
            subject["spatial"]["geometry"] = value
        elif key in FLOW_SLOTS["material_reference"]:
            subject["spatial"]["reference"][key] = value
        elif (key in FLOW_SLOTS["inlet_capacity"] or key in FLOW_SLOTS["inlet_speed"]
              or key in FLOW_SLOTS["guide_response"] or key in ("allowed_side", "phase") or (key == "attachment" and "aperture" in op)):
            op[key] = value
        elif "aperture" in op:
            op["aperture"][key] = value
        else:
            op["front"][key] = value


def _number(x, cap, low=0):
    return type(x) in (int, float) and low < x <= cap and isfinite(x)


def _vector(x):
    return type(x) is list and len(x) == 3 and all(_number(v, 8, -9) for v in x)


def _fields(row, names, path):
    check(type(row) is dict and row.keys() == set(names.split()), path, "invalid or unexpected fields")


def _index(rows, cap, path):
    import re
    check(type(rows) is list and 0 < len(rows) <= cap, path, "invalid declaration count")
    result = {}
    for row in rows:
        key = row.get("id") if type(row) is dict else None
        check(type(key) is str and re.fullmatch(r"[a-z][a-z0-9_]{0,39}", key) and key not in result,
              path, "invalid or duplicate symbol")
        result[key] = row
    return result


def requires_material(op, spatial):
    return bool({"front", "phase", "aperture"} & op.keys()) or op["ability"] == "bias_growth" or (
        "track" in spatial["reference"] or spatial["geometry"]["shape"] in ("cylinder", "path"))


def _volume(subject, path):
    spatial = subject["spatial"]
    _fields(spatial, "carrier geometry reference", path)
    ref = spatial["reference"]
    if isinstance(ref, dict) and "track" in ref:
        _fields(ref, "anchor bind track seek_m", path)
        check(ref["track"] in ("material", "surface", "leading") and _number(ref["seek_m"], 2., .001),
              path, "unknown material reference or unbounded acquisition")
    else:
        _fields(ref, "anchor bind", path)
    check(spatial["carrier"] == "Region" and ref["anchor"] == "aim" and
          ref["bind"] in ("cast", "live", "enter"), path, "invalid flow frame")
    geo = spatial["geometry"]
    check(type(geo) is dict and geo.get("shape") in ("sphere", "box", "plane", "cylinder", "path"), path, "unknown flow region")
    if geo["shape"] == "sphere":
        _fields(geo, "shape radius_m", path)
        r = geo["radius_m"]
        check(_number(r, T["max_reach_m"], .04), path, "invalid radius")
        return 4 * pi * r**3 / 3
    if geo["shape"] == "cylinder":
        _fields(geo, "shape radius_m half_length_m", path)
        check(all(_number(geo[k], T["max_reach_m"], .015) for k in ("radius_m", "half_length_m")),
              path, "invalid cylinder")
        return 2 * pi * geo["radius_m"]**2 * geo["half_length_m"]
    if geo["shape"] == "path":
        _fields(geo, "shape radius_m points_m" + (" round_m" if "round_m" in geo else ""), path)
        if "round_m" in geo:
            check(_number(geo["round_m"], T["max_reach_m"]), path, "invalid bend radius")
        points, r = geo["points_m"], geo["radius_m"]
        check(type(points) is list and 2 <= len(points) <= 8 and _number(r, T["max_reach_m"], .015)
              and all(_vector(v) and hypot(*v)+r <= T["max_reach_m"] for v in points),
              path, "invalid swept region")
        lengths = [dist(a, b) for a, b in zip(points, points[1:])]
        check(min(lengths) >= .01 and sum(lengths) <= 2*T["max_reach_m"], path, "invalid path length")
        # Fillets only shorten the control polygon. Bill its full swept
        # length, also when the two endpoints close a circuit.
        return pi * r*r * (sum(lengths) + 4*r/3)
    _fields(geo, "shape half_m", path)
    half = geo["half_m"]
    check(_vector(half) and all(_number(v, T["max_reach_m"], .015) for v in half),
          path, "invalid finite extents")
    return 8 * half[0] * half[1] * half[2]


def _front(spec, radius, path):
    # A source footprint and a limit on change of direction per metre.
    # There is no named mesh, target length, growth clock or requested shape.
    check(type(spec) is dict, path, "expected a growth boundary")
    optional = {k for k in ("depth_m", "lateral_ratio", "attachment") if k in spec}
    check(spec.get("attachment", "open") in ("open", "solid"), path,
          "attachment requires an open outlet or a receiving solid")
    _fields(spec, "count span_m spread_rad section_m taper_m_inv bend_rad_m " + " ".join(optional), path)
    check(_number(spec.get("depth_m", 0), 2., -1) and spec.get("depth_m", 0) >= 0
          and _number(spec.get("lateral_ratio", 0), 4., -1) and spec.get("lateral_ratio", 0) >= 0,
          path, "invalid growth rates or seed depth")
    section = spec["section_m"]
    count = spec["count"]
    check(_number(count, 16) and int(count) == count and type(section) is list and len(section) == 2
          and all(_number(x, 1., .009) for x in section)
          and all(_number(spec[key], cap, -1.) and spec[key] >= 0 for key, cap in
                  (("span_m", 2.), ("spread_rad", 1.4), ("taper_m_inv", 4.), ("bend_rad_m", 6.)))
          and hypot(spec["span_m"], spec.get("depth_m", 0)) + sum(section) <= 2 * radius
          and (count > 1 or spec["span_m"] == spec["spread_rad"] == 0),
          path, "invalid growth footprint or curvature")
    check(not (spec.get("lateral_ratio", 0) and spec["bend_rad_m"]), path,
          "a single material frame cannot follow a curved extrusion")


def _motion_price(op, subject, path, totals):
    """Mechanical access to existing matter. No transport or phase authority."""
    volume = _volume(subject, path)
    spatial = subject["spatial"]
    geo = spatial["geometry"]
    mode = op.get("mode", op.get("ability"))
    check(type(mode) is str and mode in MOTION["modes"] and geo["shape"] in ("sphere", "path")
          and len(spatial["reference"]) == 2 and subject["source"] == {"kind": "Borrow", "ref": "@selection"},
          path, "unsupported motion scope")
    verb, ability, *params = MOTION["modes"][mode]
    pulse = ability == "impulse"
    limits = ("max_impulse_ns", "energy_j") if pulse else ("max_force_n", "max_accel_m_s2", "power_w")
    check(op.keys() == {"op", "ability", "target", "axis", "motion", *params, *limits, *_regional_inputs(op, geo, path)}
          and op["op"] == verb and op["ability"] == ability and op["axis"] == "aim",
          path, "invalid mechanical operation")
    shape = op["motion"]
    check(type(shape) is dict, path, "invalid motion sampling")
    # A path measure distributes a finite load. A path frame supplies
    # a local tangent or normal, with one shared effort ceiling.
    if "guide_frame" in shape:
        check(shape["guide_frame"] == "path" and mode in ("radial", "inside", "outside"),
              path, "unexpected mechanical reference")
    if mode == "along" or "guide_frame" in shape:
        check(geo["shape"] == "path" and "line_weights" not in op and "holding" not in op
              and "follow" not in shape and shape.get("members") == 1
              and shape.get("allocation") == "mass" and shape.get("support") == "distributed",
              path, "expected one distributed path reference")
    else:
        check("round_m" not in geo, path, "rounded motion requires a path frame")
    patch = shape.get("support") == "patch"
    scoped = "follow" in shape
    anchored = False
    if scoped:
        follow = shape["follow"]
        anchored = type(follow) is dict and follow.get("basis") == "component"
        _fields(follow, "basis phase" + (" frame offset_m seek_m" if anchored else ""), path)
        check(follow["basis"] in ("original", "current", "component")
              and follow["phase"] in ("any", "liquid", "solid") and mode != "attitude"
              and (follow["basis"] == "current" or shape.get("selection") == "once"),
              path, "invalid material membership")
        if anchored:
            check(follow["phase"] == "solid" and follow["frame"] in ("body", "aim")
                  and _vector(follow["offset_m"]) and _number(follow["seek_m"], geo["radius_m"])
                  and hypot(*follow["offset_m"]) + follow["seek_m"] <= geo["radius_m"],
                  path, "invalid material point")
    _fields(shape, "support allocation selection members rise_s" + (" follow" if scoped else "")
            + (" channel" if "channel" in shape else "") + (" guide_frame" if "guide_frame" in shape else "")
            + (" patch_m" if patch else "") + (" offset_m frame" if patch and not anchored else ""), path)
    if "channel" in shape:
        check(shape["channel"] == "flame" and not scoped and "holding" not in op
              and shape["support"] == "distributed" and shape["allocation"] == "mass"
              and shape["members"] == 1 and mode != "attitude", path, "invalid mobile receiver")
    count = shape["members"]
    check(type(count) is int and 1 <= count <= REG["limits"]["targets"]
          and shape["support"] in ("bulk", "distributed", "patch")
          and shape["allocation"] in ("mass", "equal", "radial")
          and shape["selection"] in ("once", "entering")
          and _number(shape["rise_s"], 5., -1.) and shape["rise_s"] >= 0
          and (not pulse or (shape["rise_s"] == 0 and shape["selection"] == "once"))
          and (mode != "attitude" or shape["support"] == "distributed"), path, "invalid motion sampling")
    if patch:
        check(_number(shape["patch_m"], geo["radius_m"], .01) and (anchored or (
              shape["frame"] in (("aim",) if scoped else ("body", "aim")) and _vector(shape["offset_m"])
              and hypot(*shape["offset_m"]) <= geo["radius_m"])),
              path, "invalid load footprint")
    if "direction" in params:
        check(_vector(op["direction"]) and abs(hypot(*op["direction"]) - 1.) < .0001, path, "expected a unit direction")
    if "response_s" in params:
        check(_number(op["response_s"], 5.) and op["response_s"] >= MOTION["minimum_response_s"], path, "invalid response")
    if "speed_m_s" in params:
        check(_number(op["speed_m_s"], T["max_speed_m_s"]), path, "invalid speed")
    if "radius_m" in params:
        check(_number(op["radius_m"], geo["radius_m"], -1.) and op["radius_m"] >= 0, path, "invalid range")
    totals["live"] += int(spatial["reference"]["bind"] == "live")
    price = T["provider_base"] + T["volume_per_m3"]*volume + MOTION["per_member"]*count
    if scoped:
        price += count * (MOTION["per_material_scope"] + (MOTION["per_material_point"] if anchored else 0))
    def bounded(key, value, limit):
        check(_number(value, limit), path, "invalid mechanical grant")
        totals[key] = totals.get(key, 0) + value
        check(totals[key] <= limit, path, "mechanical capacity exceeded", "OVER_BUDGET")
    if pulse:
        bounded("impulse_ns", op["max_impulse_ns"], MOTION["total_impulse_ns"])
        bounded("energy_j", op["energy_j"], MOTION["total_energy_j"])
    else:
        check(_number(op["max_force_n"], T["max_force_n"]) and _number(op["max_accel_m_s2"], T["max_accel_m_s2"])
              and _number(op["power_w"], MOTION["max_power_w"]), path, "invalid force or power")
        totals["sustained_force_ceiling_n"] += op["max_force_n"]
        totals["acceleration_ceiling_m_s2"] += op["max_accel_m_s2"]
        bounded("power_w", op["power_w"], MOTION["total_power_w"])
        price += (T["force_per_n"]*op["max_force_n"] + T["acceleration_per_unit"]*op["max_accel_m_s2"]
                  + MOTION["per_watt"]*op["power_w"])
    if count == 1:
        price += MOTION["per_focus"]
    return price + T["guide_per_speed"]*op.get("speed_m_s", 0.)


def region_radius(geo):
    """Enclose the whole swept inlet, not just its first sample."""
    return geo["radius_m"] + max((hypot(*p) for p in geo.get("points_m", [])), default=0)


def _gas_price(op, subject, medium, path, totals):
    volume = _volume(subject, path)
    frame = subject["spatial"]["reference"]
    geo = subject["spatial"]["geometry"]
    check(geo["shape"] in ("sphere", "path") and "round_m" not in geo and "track" not in frame
          and op.get("axis") == "aim" and op.get("selection") == "mixture",
          path, "invalid air feed")
    totals["live"] += int(frame["bind"] == "live")
    price = T["volume_per_m3"] * volume
    optional = "".join(" " + k for k in _regional_inputs(op, geo, path))
    optional += "".join(" " + k for k in VALVE if k in op)
    if medium == "air":
        _fields(op, "op ability target axis selection direction power_w total_j" + optional
                + (" transfer" if "transfer" in op else ""), path)
        check(op.get("transfer", "heat") in ("heat", "excitation")
              and (op.get("transfer") != "excitation" or op.get("direction") == "supply"),
              path, "only a positive supply can excite a gas")
        check(op["op"] == "Exchange" and op["ability"] == "exchange_heat"
              and subject["source"] == {"kind": "Borrow", "ref": "@selection"}
              and op["direction"] in ("supply", "extract")
              and _number(op["power_w"], GAS["max_feed_w"])
              and _number(op["total_j"], GAS["max_release_j"]), path, "invalid bounded heat")
        totals["heat_w"] = totals.get("heat_w", 0) + op["power_w"]
        return price + T["provider_base"] + op["power_w"] * T["per_heat_w"]
    if medium == "flame":
        _fields(op, "op ability target axis selection power_w total_j velocity_m_s" + optional, path)
        check(op["op"] == "Create" and op["ability"] == "metered_dispersion" and "holding" not in op
              and subject["source"] == {"kind": "Create", "ref": "@caster"}
              and _number(op["power_w"], GAS["max_feed_w"]) and _number(op["total_j"], GAS["max_release_j"])
              and _vector(op["velocity_m_s"]) and hypot(*op["velocity_m_s"]) <= T["max_speed_m_s"],
              path, "invalid mobile supply")
        totals["heat_w"] = totals.get("heat_w", 0) + op["power_w"]
        return price + T["pump_base"] + op["power_w"]*T["per_heat_w"] + hypot(*op["velocity_m_s"])*T["guide_per_speed"]
    _fields(op, "op ability target axis selection rate_kg_s total_kg velocity_m_s" + optional, path)
    check(op["op"] == "Create" and op["ability"] == "metered_dispersion"
          and subject["source"] == {"kind": "Create", "ref": "@caster"}
          and _number(op["rate_kg_s"], GAS["max_gas_kg_s"])
          and _number(op["total_kg"], GAS["max_gas_kg"]) and op["total_kg"] >= 1.e-6
          and _vector(op["velocity_m_s"]) and hypot(*op["velocity_m_s"]) <= T["max_speed_m_s"],
          path, "invalid dispersed supply")
    rate, speed = op["rate_kg_s"], hypot(*op["velocity_m_s"])
    stored = rate * GAS["volatile_j_kg"]
    totals["transport_kg_s"] += rate
    totals["creation_kg_s"] = totals.get("creation_kg_s", 0) + rate
    totals["creation_kg"] = totals.get("creation_kg", 0) + op["total_kg"]
    totals["chemical_w"] = totals.get("chemical_w", 0) + stored
    totals["launch_ns_s"] += rate*speed
    totals["launch_j_s"] += rate*speed*speed*.5
    return (price + T["pump_base"] + stored*T["per_heat_w"] + rate*(T["transport_per_kg"]
            + speed*T["momentum_per_ns"] + speed*speed*.5*T["work_per_j"]))


def _price(op, subject, medium, path, totals):
    if medium in ("air", "volatile", "flame"):
        return _gas_price(op, subject, medium, path, totals)
    if medium == "inertia":
        return _motion_price(op, subject, path, totals)
    ability = op.get("ability")
    check(type(ability) is str and ability in OPERATIONS, path, "unsupported fluid operation")
    verb, extra = OPERATIONS[ability]
    keys = {"op", "ability", "axis", "target"} | extra
    creating = ability == CREATE
    origin = {"kind": "Create", "ref": "@caster"} if creating else {"kind": "Borrow", "ref": "@flow"}
    check(subject["source"] == origin, path, "material origin disagrees with operation")
    inlet = ability in (CREATE, PUMP)
    aperture = inlet and "aperture" in op
    solid = inlet and ("front" in op or op.get("entry_phase") == "solid")
    if aperture:
        keys.update(("entry_phase", "aperture", "attachment"))
        ap = op["aperture"]
        _fields(ap, "shape size_m weight", path)
        check(op.get("entry_phase") in ("solid", "liquid") and op.get("attachment") in ("open", "solid")
              and (solid or op["attachment"] == "open")
              and (op.get("launch") == "local" if creating or solid else op.get("launch") in ("direct", "low_arc"))
              and not {"width_m", "spread_rad", "distribution", "front"} & op.keys()
              and ap["shape"] in ("ellipse", "band") and ap["weight"] in ("uniform", "center", "rim")
              and type(ap["size_m"]) is list and len(ap["size_m"]) == 2
              and all(_number(t, 3., .009) for t in ap["size_m"]), path, "invalid apportioned inlet")
    if solid:
        if not aperture:
            keys.add("front")
        check(op.get("launch") == "local" and _number(op.get("speed_m_s"), 0., -1.)
              and op["speed_m_s"] == 0 and op.get("offset_m") == 0
              and not {"distribution", "spread_rad", "pulse", "width_m"} & op.keys(),
              path, "solid growth and free emission are distinct inlets")
    if ability not in SUPPLIES and ability != "bias_growth" and "phase" in op:
        keys.add("phase")
        check(op["phase"] in ("liquid", "solid"), path, "invalid phase filter")
    if ability in (PUMP, INTERCEPT) or creating and "distribution" in op:
        check(MATERIALS[medium]["wet_surface"], path, "no registered surface or weather exchange")
    if ability in (PUMP, CREATE) and "spread_rad" in op:
        keys.add("spread_rad")
        check(_number(op["spread_rad"], 1., -1.) and op["spread_rad"] >= 0.,
              path, "invalid jet half-angle")
    if ability in (PUMP, CREATE) and "pulse" in op:
        keys.add("pulse")
        valve = op["pulse"]
        _fields(valve, "period_s open_s", path)
        check(_number(valve["period_s"], 8, .25) and _number(valve["open_s"], valve["period_s"], .25),
              path, "invalid valve timing")
    if creating and "width_m" in op:
        keys.add("width_m")
        check(not solid and op.get("launch") == "local" and "distribution" not in op
              and _number(op["width_m"], 2 * T["max_reach_m"], .02), path, "invalid slot inlet")
    if creating and "distribution" in op:
        keys.add("distribution")
        disc = op["distribution"]
        _fields(disc, "shape radius_m", path)
        check(disc["shape"] == "disc" and _number(disc["radius_m"], T["max_reach_m"], .04)
              and op.get("launch") == "local", path, "invalid emission footprint")
    if ability not in SUPPLIES and ability not in ("exchange_heat", "bias_growth"):
        keys.update(("max_accel_m_s2", "max_force_n"))
    check(op.keys() == keys and op["op"] == verb and op["axis"] == "aim", path, "invalid operation signature")
    volume = _volume(subject, path)
    spatial = subject["spatial"]
    ref = spatial["reference"]
    tracking = 0.
    if ref["bind"] == "live":
        totals["live"] += 1
    if "track" in ref:
        check(ability != INTERCEPT and not (creating and "distribution" in op), path, "sparse tracking unavailable")
        totals["live"] += 1
        tracking = ref["seek_m"] * T["tracking_per_m"]
    if aperture:
        size = op["aperture"]["size_m"]
        volume += size[0]*size[1]*T["disc_depth_m"]
        if spatial["geometry"]["shape"] == "sphere":
            check(hypot(*size) <= 2*spatial["geometry"]["radius_m"], path, "inlet exceeds scope")
    if ability == "bias_growth":
        check(_number(op["strength"], 1.) and _vector(op["direction"]) and
              abs(sum(x*x for x in op["direction"]) - 1.) < 1.e-5, path, "invalid formation field")
        totals["growth_bias"] = totals.get("growth_bias", 0) + op["strength"]
        return tracking + T["provider_base"] + T["growth_bias_per_unit"]*op["strength"] + volume*T["volume_per_m3"]
    if ability == "exchange_heat":
        watts = op["power_w"]
        check(op["selection"] in ("region", "material") and op["direction"] in ("supply", "extract")
              and _number(watts, T["max_heat_w"]),
              path, "invalid heat exchange")
        totals["heat_w"] = totals.get("heat_w", 0) + watts
        return tracking + T["provider_base"] + watts * T["per_heat_w"] + volume * T["volume_per_m3"]
    if ability == INTERCEPT:
        check(type(op["supply"]) is str and op["supply"] and _number(op["rate_kg_s"], T["max_rate_kg_s"])
              and _number(op["total_kg"], T["max_mass_kg"]) and op["total_kg"] >= 1e-6
              and subject["spatial"]["geometry"]["shape"] in ("sphere", "box"),
              path, "invalid interception window or allowance")
        # The pre-existing incident velocity is preserved. A change of
        # momentum must be funded by a separate contribution.
        totals["transport_kg_s"] += op["rate_kg_s"]
        return T["pump_base"] + op["rate_kg_s"] * T["transport_per_kg"] + volume * T["volume_per_m3"]
    if ability in SUPPLIES:
        rate, speed = op["rate_kg_s"], op["speed_m_s"]
        local = (creating or solid) and op["launch"] == "local"
        check((local or op["launch"] in ("direct", "low_arc")) and type(op["supply"]) is str and op["supply"] and _number(rate, T["max_rate_kg_s"])
              and (solid or _number(speed, T["max_speed_m_s"])) and _number(op["offset_m"], 2, -1)
              and op["offset_m"] >= 0 and (subject["spatial"]["geometry"]["shape"] == "sphere" or aperture),
              path, "invalid metered inlet")
        conditioning = 0.
        if solid:
            if not aperture:
                _front(op["front"], subject["spatial"]["geometry"]["radius_m"], path)
            if not creating:
                check((op if aperture else op["front"]).get("attachment") == "solid", path, "transport needs a receiving solid")
                speed += T["inherit_m_s"]
                check(speed <= T["max_speed_m_s"], path, "inlet exceeds launch envelope")
            conditioning = rate * MATERIALS[medium]["solid_entry_j_kg"]
            totals["solid_entry_w"] = totals.get("solid_entry_w", 0) + conditioning
        if creating:
            check(type(op["outlet"]) is str and op["outlet"] and _number(op["total_kg"], T["max_mass_kg"])
                  and op["total_kg"] >= 1e-6 and (not local or op["offset_m"] == 0),
                  path, "invalid outlet or creation allowance")
            if "width_m" in op:
                check(op["width_m"] * .5 <= subject["spatial"]["geometry"]["radius_m"],
                      path, "inlet exceeds scope")
                volume += op["width_m"] * T["disc_depth_m"]**2
            if "distribution" in op:
                radius = op["distribution"]["radius_m"]
                check(radius <= subject["spatial"]["geometry"]["radius_m"], path, "outlet exceeds scope")
                volume += pi * radius**2 * T["disc_depth_m"]
            # Only the world host authorizes a moving mouth. Price the full
            # inherited velocity envelope even for a temporarily still one.
            speed += T["inherit_m_s"]
            check(speed <= T["max_speed_m_s"], path, "outlet exceeds launch envelope")
            totals["live"] += 1
            totals["creation_kg_s"] = totals.get("creation_kg_s", 0) + rate
            totals["creation_kg"] = totals.get("creation_kg", 0) + op["total_kg"]
        totals["transport_kg_s"] += rate
        totals["launch_ns_s"] += rate * speed
        totals["launch_j_s"] += .5 * rate * speed**2
        return (tracking + T["pump_base"] + conditioning * T["per_heat_w"] + rate * (T["transport_per_kg"] + speed * T["momentum_per_ns"]
                + .5 * speed**2 * T["work_per_j"]) + volume * T["volume_per_m3"])
    force, accel = op["max_force_n"], op["max_accel_m_s2"]
    check(_number(force, T["max_force_n"]) and _number(accel, T["max_accel_m_s2"]), path, "invalid capacity")
    totals["sustained_force_ceiling_n"] += force
    totals["acceleration_ceiling_m_s2"] += accel
    extra_price = 0
    if ability == "normal_boundary":
        check(op["allowed_side"] in ("inside", "outside") and op["tangent"] == "free",
              path, "invalid one-sided constraint")
    if ability == "accelerate":
        check(_vector(op["direction"]) and abs(sum(x*x for x in op["direction"]) - 1) < 1e-5
              and op["distribution"] in ("uniform", "opposed", "tapered"), path, "invalid drive direction")
    if ability == "guide_velocity":
        check(op["mode"] in ("approach", "slide", "align", "circulate", "entrain", "along", "swirl") and _number(op["reach_m"], T["max_reach_m"])
              and _number(op["speed_m_s"], T["max_speed_m_s"]) and _number(op["response_s"], 5, .015),
              path, "invalid velocity guide")
        if op["mode"] == "along":
            check(spatial["geometry"]["shape"] in ("path","cylinder"), path, "missing tangent")
        if op["mode"] == "circulate":
            check(subject["spatial"]["geometry"]["shape"] == "sphere", path, "angular guide needs radius")
        if op["mode"] == "swirl":
            check(spatial["geometry"]["shape"] == "cylinder", path, "swirl needs an axial region")
        extra_price = T["guide_per_speed"] * op["speed_m_s"] * (1 + op["reach_m"] / T["max_reach_m"])
        if op["mode"] in ("align", "circulate", "entrain", "swirl"):
            extra_price *= T["alignment_factor"]
    return (tracking + T["provider_base"] + force * T["force_per_n"] + accel * T["acceleration_per_unit"]
            + volume * T["volume_per_m3"] + extra_price)


class FlowAdmission:
    """A bounded subset. No implicitly owned water, silent graph rewrites or FX."""

    def __init__(self, raw, path):
        _fields(raw, "version name scale Concepts Subjects Relations Processes Contracts Expression", path)
        self.data = data = deepcopy(raw)
        timed = data["version"] == timing.EDITION
        organized = data["version"] == ORGANIZED
        check((timed or organized or data["version"] == EDITION) and data["scale"] == "medium" and type(data["name"]) is str
              and data["Relations"] == [] and (organized or data["Expression"] == []), path, "invalid flow edition")
        self.relations = {}
        self.charge_node = None
        lim = REG["limits"]
        proc = data["Processes"]
        _fields(proc, "entry nodes cadence" if organized else "entry nodes", path)
        self.nodes = _index(proc["nodes"], lim["nodes"], path)
        self.subjects = _index(data["Subjects"], lim["subjects"], path)
        concepts = _index(data["Concepts"], lim["subjects"], path)
        contracts = _index(data["Contracts"], lim["nodes"], path)
        names = [*self.nodes, *self.subjects, *concepts, *contracts]
        check(len(set(names)) == len(names), path, "duplicate declaration")
        entries = proc["entry"]
        check(type(entries) is list and 0 < len(entries) <= lim["entry"]
              and all(type(i) is str for i in entries)
              and (timed or organized or (len(entries) == len(self.nodes) and set(entries) == self.nodes.keys())),
              path, "flow contributions require independent bounded entries")
        for concept in concepts.values():
            _fields(concept, "id nature", path)
            check(type(concept["nature"]) is str and (concept["nature"] in MATERIALS or
                  (not timed and concept["nature"] in ("inertia", "air", "volatile", "flame"))), path, "no ledger binding for this medium")
        for subject in self.subjects.values():
            _fields(subject, "id concept kind source spatial", path)
            check(type(subject["concept"]) is str and subject["concept"] in concepts
                  and subject["kind"] == "Material", path, "invalid flow subject")
        check({s["concept"] for s in self.subjects.values()} == concepts.keys(), path, "unreferenced concept")
        totals = dict(sustained_force_ceiling_n=0, acceleration_ceiling_m_s2=0,
                      transport_kg_s=0, launch_ns_s=0, launch_j_s=0, live=0)
        rates = {}
        owners = set()
        leased = set()
        for key, node in self.nodes.items():
            _fields(node, "id contract join enter active exit on", path)
            check(node["join"] == "all" and node["enter"] == [] and node["exit"] == []
                  and type(node["active"]) is list and node["active"], path, "expected sustained contributions")
            check(timed or organized or type(node["on"]) is list and len(node["on"]) == 2 and all(
                {"event": event, "when": "always", "to": []} in node["on"] for event in ("release", "timeout")),
                path, "unbounded process or unsupported causal link")
            name = node["contract"]
            check(type(name) is str and name in contracts and name not in leased, path, "missing or shared contract")
            leased.add(name)
            contract = contracts[name]
            _fields(contract, "id provider max_s mass_kg" + (" process" if timed else ""), path)
            check(contract["provider"] == "@caster" and _number(contract["max_s"], lim["duration_s"], .249)
                  and _number(contract["mass_kg"], T["max_mass_kg"]), path, "invalid control contract")
            rate = 0
            sampling = set()
            for op in node["active"]:
                target = op.get("target") if type(op) is dict else None
                check(type(target) is str and target in self.subjects and target not in owners,
                      path, "missing or reused operation target")
                owners.add(target)
                subject = self.subjects[target]
                rate += _price(op, subject, concepts[subject["concept"]]["nature"], path, totals)
                if "window_s" in op:
                    span = op["window_s"]
                    check(type(span) is list and len(span) == 2
                          and all(_number(t, contract["max_s"], -1) for t in span)
                          and 0 <= span[0] < span[1], path, "invalid active interval")
                if "holding" in op:
                    check(len(node["active"]) == 1, path, "one support per controller")
                    start, end = op.get("window_s", [0, contract["max_s"]])
                    rate += _holding_price(op, subject, end-start, path)
                if op.get("selection") == "mixture":
                    check(len(node["active"]) == 1, path, "one metered contribution per clause")
                    if VALVE.intersection(op):
                        start, end = op.get("window_s", [0, contract["max_s"]])
                        check("holding" not in op and all(_number(op[k], 5., -1.) and op[k] >= 0
                              for k in VALVE if k in op) and
                              sum(op.get(k, 0) for k in VALVE) <= end-start + 1.e-9,
                              path, "invalid metered opening")
                m = op.get("motion")
                sampling.add((m["members"], m["selection"], m.get("channel")) if m else None)
                if m:
                    check(m.get("follow") == node["active"][0].get("motion", {}).get("follow"),
                          path, "inconsistent material membership")
            check(len(sampling) == 1, path, "one selection policy per scoped contributor")
            policy = next(iter(sampling))
            if policy and policy[0] == 1:
                totals["focused"] = totals.get("focused", 0) + 1
                check(totals["focused"] <= MOTION["focused_controls"], path, "too many independent controls", "OVER_BUDGET")
            if timed:
                rate += timing.SPEC["listen_per_s"]
            rates[key] = rate * (1 + (contract["mass_kg"] / T["max_mass_kg"])**2)
        check(owners == self.subjects.keys() and leased == contracts.keys(), path, "unowned flow declaration")
        if organized:
            _check_cadence(proc, self.nodes, self.subjects, data["Expression"], path)
        if timed:
            self.horizon = timing.audit(self.nodes, entries, contracts, self.subjects, SUPPLIES, path, totals)
        check(totals["sustained_force_ceiling_n"] <= T["sum_force_n"]
              and totals["acceleration_ceiling_m_s2"] <= T["sum_accel_m_s2"]
              and totals.get("heat_w", 0) + totals.get("solid_entry_w", 0) + totals.get("chemical_w", 0) <= T["sum_heat_w"]
              and totals["transport_kg_s"] <= T["max_rate_kg_s"], path, "flow capacity exceeded", "OVER_BUDGET")
        factor = 1 + T["superposition"] * (len(owners) - 1)
        rates = {key: round(rate * factor, 6) for key, rate in rates.items()}
        issuance_rate = totals.get("creation_kg_s", 0) * T["creation_micro_per_mg"]
        check(sum(rates.values()) + issuance_rate <= lim["mana_per_s"], path, "excess sustained mana", "OVER_BUDGET")
        entry_cost = T["entry"] + (timing.SPEC["setup_per_record"] if timed else 0)
        upfront = round(T["setup"] + len(self.nodes)*entry_cost + T["binding"]*totals["live"]
                        + T["work_per_j"]*totals.get("energy_j", 0) + T["momentum_per_ns"]*totals.get("impulse_ns", 0), 6)
        # A grant is a ceiling. Actual mass is invoiced once by the ledger,
        # independently of the non-linear effort rates above.
        grant = totals.get("creation_kg", 0) * T["creation_micro_per_mg"]
        # Runtime charges positive cumulative effort with roundi. A
        # half-micro tie must not fail the second admission of a short pulse.
        def charge(key, node):
            value = rates[key] * contracts[node["contract"]]["max_s"]
            return floor(value * 1e6 + .5) / 1e6 if timed else round(value, 6)

        paid = round(upfront + grant + sum(charge(k, n) for k, n in self.nodes.items()), 6)
        self.quote = dict(tariff_version=timing.SPEC["version"] if timed else T["version"], upfront_mana=upfront, rates=rates, max_paid_mana=paid)
        self.budgets = {"mana": self.quote, "physics": totals}
