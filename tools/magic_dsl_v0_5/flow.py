"""Controlled v0.5 six-face extension for independent contributions to a fluid.

One node per studied clause. Combining clauses requires a second admission.
Neither motion samples nor renderer parameters are authored here.
"""

from copy import deepcopy
from enum import Enum
from math import isfinite, pi
from pathlib import Path

from tools.magic_dsl_v0_3.admission import check
from tools.magic_dsl_v0_3.schema import REG, read

DATA = Path(__file__).resolve().parents[2] / "game/data/magic_v0_5/flow"
T = read(DATA / "tariff.json")
EDITION = T["edition"]
PUMP = "metered_gather"
CREATE = "metered_create"
INTERCEPT = "intercept_flux"
SUPPLIES = {PUMP: "draw", CREATE: "create", INTERCEPT: "intercept"}
METER = {"supply", "rate_kg_s", "speed_m_s", "offset_m", "launch"}
OPERATIONS = {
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


FLOW = FlowPort.HANDLE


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


def _volume(subject, path):
    spatial = subject["spatial"]
    _fields(spatial, "carrier geometry reference", path)
    ref = spatial["reference"]
    _fields(ref, "anchor bind", path)
    check(spatial["carrier"] == "Region" and ref["anchor"] == "aim" and
          ref["bind"] in ("cast", "live", "enter"), path, "invalid flow frame")
    geo = spatial["geometry"]
    check(type(geo) is dict and geo.get("shape") in ("sphere", "box", "plane"), path, "unknown flow region")
    if geo["shape"] == "sphere":
        _fields(geo, "shape radius_m", path)
        r = geo["radius_m"]
        check(_number(r, T["max_reach_m"], .04), path, "invalid radius")
        return 4 * pi * r**3 / 3
    _fields(geo, "shape half_m", path)
    half = geo["half_m"]
    check(_vector(half) and all(_number(v, T["max_reach_m"], .015) for v in half),
          path, "invalid finite extents")
    return 8 * half[0] * half[1] * half[2]


def _price(op, subject, path, totals):
    ability = op.get("ability")
    check(type(ability) is str and ability in OPERATIONS, path, "unsupported fluid operation")
    verb, extra = OPERATIONS[ability]
    keys = {"op", "ability", "axis", "target"} | extra
    creating = ability == CREATE
    origin = {"kind": "Create", "ref": "@caster"} if creating else {"kind": "Borrow", "ref": "@flow"}
    check(subject["source"] == origin, path, "material origin disagrees with operation")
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
    if creating and "distribution" in op:
        keys.add("distribution")
        disc = op["distribution"]
        _fields(disc, "shape radius_m", path)
        check(disc["shape"] == "disc" and _number(disc["radius_m"], T["max_reach_m"], .04)
              and op.get("launch") == "local", path, "invalid emission footprint")
    if ability not in SUPPLIES:
        keys.update(("max_accel_m_s2", "max_force_n"))
    check(op.keys() == keys and op["op"] == verb and op["axis"] == "aim", path, "invalid operation signature")
    volume = _volume(subject, path)
    if subject["spatial"]["reference"]["bind"] == "live":
        totals["live"] += 1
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
        local = creating and op["launch"] == "local"
        check((local or op["launch"] in ("direct", "low_arc")) and type(op["supply"]) is str and op["supply"] and _number(rate, T["max_rate_kg_s"])
              and _number(speed, T["max_speed_m_s"]) and _number(op["offset_m"], 2, -1)
              and op["offset_m"] >= 0 and subject["spatial"]["geometry"]["shape"] == "sphere",
              path, "invalid metered inlet")
        if creating:
            check(type(op["outlet"]) is str and op["outlet"] and _number(op["total_kg"], T["max_mass_kg"])
                  and op["total_kg"] >= 1e-6 and (not local or op["offset_m"] == 0),
                  path, "invalid outlet or creation allowance")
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
        return (T["pump_base"] + rate * (T["transport_per_kg"] + speed * T["momentum_per_ns"]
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
              and op["distribution"] in ("uniform", "opposed"), path, "invalid drive direction")
    if ability == "guide_velocity":
        check(op["mode"] in ("approach", "slide", "align") and _number(op["reach_m"], T["max_reach_m"])
              and _number(op["speed_m_s"], T["max_speed_m_s"]) and _number(op["response_s"], 5, .015),
              path, "invalid velocity guide")
        extra_price = T["guide_per_speed"] * op["speed_m_s"] * (1 + op["reach_m"] / T["max_reach_m"])
        if op["mode"] == "align":
            extra_price *= T["alignment_factor"]
    return (T["provider_base"] + force * T["force_per_n"] + accel * T["acceleration_per_unit"]
            + volume * T["volume_per_m3"] + extra_price)


class FlowAdmission:
    """A bounded subset. No implicitly owned water, silent graph rewrites or FX."""

    def __init__(self, raw, path):
        _fields(raw, "version name scale Concepts Subjects Relations Processes Contracts Expression", path)
        self.data = data = deepcopy(raw)
        check(data["version"] == EDITION and data["scale"] == "medium" and type(data["name"]) is str
              and data["Relations"] == [] and data["Expression"] == [], path, "invalid flow edition")
        self.relations = {}
        self.charge_node = None
        lim = REG["limits"]
        proc = data["Processes"]
        _fields(proc, "entry nodes", path)
        self.nodes = _index(proc["nodes"], lim["nodes"], path)
        self.subjects = _index(data["Subjects"], lim["subjects"], path)
        concepts = _index(data["Concepts"], lim["subjects"], path)
        contracts = _index(data["Contracts"], lim["nodes"], path)
        names = [*self.nodes, *self.subjects, *concepts, *contracts]
        check(len(set(names)) == len(names), path, "duplicate declaration")
        entries = proc["entry"]
        check(type(entries) is list and len(entries) == len(self.nodes) <= lim["entry"]
              and all(type(i) is str for i in entries) and set(entries) == self.nodes.keys(),
              path, "flow contributions require independent bounded entries")
        for concept in concepts.values():
            _fields(concept, "id nature", path)
            check(concept["nature"] == "water", path, "no ledger binding for this medium")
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
            check(type(node["on"]) is list and len(node["on"]) == 2 and all(
                {"event": event, "when": "always", "to": []} in node["on"] for event in ("release", "timeout")),
                path, "unbounded process or unsupported causal link")
            name = node["contract"]
            check(type(name) is str and name in contracts and name not in leased, path, "missing or shared contract")
            leased.add(name)
            contract = contracts[name]
            _fields(contract, "id provider max_s mass_kg", path)
            check(contract["provider"] == "@caster" and _number(contract["max_s"], lim["duration_s"], .249)
                  and _number(contract["mass_kg"], T["max_mass_kg"]), path, "invalid control contract")
            rate = 0
            for op in node["active"]:
                target = op.get("target") if type(op) is dict else None
                check(type(target) is str and target in self.subjects and target not in owners,
                      path, "missing or reused operation target")
                owners.add(target)
                rate += _price(op, self.subjects[target], path, totals)
            rates[key] = rate * (1 + (contract["mass_kg"] / T["max_mass_kg"])**2)
        check(owners == self.subjects.keys() and leased == contracts.keys(), path, "unowned flow declaration")
        check(totals["sustained_force_ceiling_n"] <= T["sum_force_n"]
              and totals["acceleration_ceiling_m_s2"] <= T["sum_accel_m_s2"]
              and totals["transport_kg_s"] <= T["max_rate_kg_s"], path, "flow capacity exceeded", "OVER_BUDGET")
        factor = 1 + T["superposition"] * (len(owners) - 1)
        rates = {key: round(rate * factor, 6) for key, rate in rates.items()}
        issuance_rate = totals.get("creation_kg_s", 0) * T["creation_micro_per_mg"]
        check(sum(rates.values()) + issuance_rate <= lim["mana_per_s"], path, "excess sustained mana", "OVER_BUDGET")
        upfront = round(T["setup"] + len(entries)*T["entry"] + T["binding"]*totals["live"], 6)
        # A grant is a ceiling. Actual mass is invoiced once by the ledger,
        # independently of the non-linear effort rates above.
        grant = totals.get("creation_kg", 0) * T["creation_micro_per_mg"]
        paid = round(upfront + grant + sum(round(rates[k]*contracts[n["contract"]]["max_s"], 6)
                                   for k, n in self.nodes.items()), 6)
        self.quote = dict(tariff_version=T["version"], upfront_mana=upfront, rates=rates, max_paid_mana=paid)
        self.budgets = {"mana": self.quote, "physics": totals}
