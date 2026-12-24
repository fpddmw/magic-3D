"""Read-only, generation-aware input from the live world ledger."""

from dataclasses import dataclass
from math import dist, isfinite

from . import flow
from .schema import PortType, amount, port_type, require


@dataclass(frozen=True)
class Locus:
    xyz: tuple

    def __post_init__(self):
        require(isinstance(self.xyz, (tuple, list)), "locus",
                "expected three finite world coordinates", "INVALID_LOCUS")
        point = tuple(self.xyz)
        require(len(point) == 3 and all(type(x) in (int, float) and abs(x) <= 10**9
                                       and isfinite(x) for x in point),
                "locus", "expected three finite world coordinates", "INVALID_LOCUS")
        object.__setattr__(self, "xyz", point)


@dataclass(frozen=True)
class WorldAddress:
    kind: str
    key: str
    generation: int = None
    view: str = "handle"

    def __post_init__(self):
        require(isinstance(self.kind, str) and isinstance(self.key, str) and self.key,
                "address", "expected a namespace and key", "INVALID_BINDING")


@dataclass(frozen=True)
class Knot:
    target: object  # A Locus or a generation-pinned WorldAddress.


@dataclass(frozen=True)
class Body:
    key: str
    generation: int
    medium: str
    position: Locus
    tags: frozenset = frozenset()
    controller: str = None
    live: bool = True
    movable: bool = True  # Locus markers and static scenery can be read but never accelerated.

    def __post_init__(self):
        object.__setattr__(self, "tags", frozenset(self.tags))


@dataclass(frozen=True)
class LiveHandle:
    type: PortType
    generation: int
    controller: str
    members: tuple = ()  # Explicit generation-pinned body addresses.
    position: Locus = None
    available: float = 0
    active: bool = True
    signature: str = None  # Field nature, relation channel or transported medium.
    lot: str = None
    right: str = None
    outlets: tuple = ()

    def __post_init__(self):
        require(self.type in (*PortType, flow.FLOW), "handle", "unknown type", "INVALID_WORLD")
        object.__setattr__(self, "type", port_type(self.type))
        object.__setattr__(self, "members", tuple(self.members))
        object.__setattr__(self, "outlets", tuple(self.outlets))


@dataclass(frozen=True)
class Target:
    type: PortType
    bodies: tuple = ()
    position: Locus = None
    address: WorldAddress = None
    available: float = 0
    signature: str = None
    lot: str = None
    right: str = None
    outlets: tuple = ()


KINDS = {"flow": flow.FLOW, "body_set": PortType.BODY_SET, "field": PortType.FIELD,
         "relation": PortType.RELATION, "reserve": PortType.RESERVE}


class WorldSnapshot:
    def __init__(self, bodies=(), handles=None, knots=None):
        bodies = tuple(bodies)
        self._bodies = {body.key: body for body in bodies}
        require(len(bodies) == len(self._bodies), "world", "duplicate live body ids", "INVALID_WORLD")
        self._handles = dict(handles or {})
        self._knots = dict(knots or {})

    def resolve(self, address, expected, actor):
        if isinstance(address, Locus):
            target = Target(PortType.LOCUS, position=address)
        else:
            require(isinstance(address, WorldAddress), "binding",
                    "expected an explicit world address or locus", "INVALID_BINDING")
            target = self._resolve_address(address, actor)
        require(target.type == expected, "binding", f"expected {expected}, received {target.type.value}",
                "PORT_TYPE_MISMATCH")
        return target

    def _resolve_address(self, address, actor):
        kind, key, generation, view = address.kind, address.key, address.generation, address.view
        path = f"{kind}:{key}"
        if kind == "knot":
            knot = self._knots.get(key)
            require(isinstance(knot, Knot) and generation is None and view == "handle", path,
                    "named knot is absent or malformed", "STALE_HANDLE")
            pin = knot.target
            if isinstance(pin, Locus):
                return Target(PortType.LOCUS, position=pin)
            require(isinstance(pin, WorldAddress) and pin.kind != "knot" and type(pin.generation) is int,
                    path, "knot must pin a particular live generation", "INVALID_KNOT")
            return self._resolve_address(pin, actor)
        require(view in ("handle", "position", "members") or (kind == "flow" and view == "material"), path, "unknown world address view", "INVALID_BINDING")
        require(type(generation) is int and generation >= 0, path,
                "live address needs an explicit generation", "INVALID_BINDING")
        if kind == "world":
            body = self._get_body(address, actor, position_only=view == "position")
            if view == "position":
                return Target(PortType.LOCUS, position=body.position, address=address)
            require(view == "handle", path, "individual bodies have no members view", "INVALID_BINDING")
            return Target(PortType.BODY_SET, bodies=(body,), address=address)

        handle = self._handles.get((kind, key))
        require(isinstance(handle, LiveHandle) and kind in KINDS and handle.type == KINDS[kind]
                and handle.active and handle.generation == generation, path,
                "handle is absent, retired, or from a different generation", "STALE_HANDLE")
        require(handle.controller == actor, path, "caller lacks control of live handle", "CONTROL_REQUIRED")
        if handle.type == flow.FLOW:
            require((view == "handle" or (view == "material" and handle.right == "act")) and type(handle.lot) is str and handle.lot
                    and handle.right in ("draw", "create", "intercept", "act") and handle.signature in flow.MATERIALS
                    and not handle.members and generation > 0, path, "unusable material handle", "INVALID_BINDING")
            return Target(flow.MATERIAL if view == "material" else flow.FLOW, address=address, signature=handle.signature, lot=handle.lot, right=handle.right,
                          outlets=handle.outlets)
        if view == "position":
            require(isinstance(handle.position, Locus) and handle.type != PortType.RESERVE,
                    path, "handle has no world locus", "PORT_TYPE_MISMATCH")
            return Target(PortType.LOCUS, position=handle.position, address=address)
        if view == "members" or handle.type == PortType.BODY_SET:
            require(handle.type in (PortType.BODY_SET, PortType.FIELD, PortType.RELATION),
                    path, "handle has no controlled bodies", "PORT_TYPE_MISMATCH")
            bodies = {}
            for member in handle.members:
                require(isinstance(member, WorldAddress) and member.kind == "world" and
                        member.view == "handle" and type(member.generation) is int,
                        path, "member must pin a live body", "INVALID_WORLD")
                body = self._get_body(member, actor)
                bodies[body.key] = body
            return Target(PortType.BODY_SET, bodies=tuple(bodies[k] for k in sorted(bodies)),
                          address=address)
        if handle.type == PortType.RESERVE:
            amount(handle.available, path)
        return Target(handle.type, address=address, available=handle.available, signature=handle.signature)

    def _get_body(self, address, actor, *, position_only=False):
        body = self._bodies.get(address.key)
        require(isinstance(body, Body) and body.live and body.generation == address.generation,
                address.key, "body is absent, retired, or from a different generation", "STALE_HANDLE")
        require(position_only or body.controller == actor, address.key,
                "caller lacks control of live body", "CONTROL_REQUIRED")
        return body

    def acquire(self, locus, radius, actor):
        return tuple(body for _, body in sorted(self._bodies.items())
                     if body.live and body.controller in (None, actor)
                     and dist(locus.xyz, body.position.xyz) <= radius)
