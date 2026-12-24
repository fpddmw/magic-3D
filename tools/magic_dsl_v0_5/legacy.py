"""Frozen six-face adapter. Scoped v0.5 execution requires the accompanying plan."""

from copy import deepcopy

from tools.magic_dsl_v0_3 import admission

from .flow import EDITION, ORGANIZED, FlowAdmission
from . import material_process
from tools.magic_dsl_v0_3.schema import REG

FACES = ("Concepts", "Subjects", "Relations", "Contracts")


def declarations(recipe):
    for face in FACES:
        yield from recipe[face]
    yield from recipe["Processes"]["nodes"]


def operations(node):
    for phase in ("enter", "active", "exit", "repeat"):
        ops = node.get(phase, [])
        if phase == "repeat" and ops:
            ops = ops["actions"]
        for index, op in enumerate(ops):
            yield phase, index, op


def rename(recipe, rename_id):
    """Rename all local definitions and references; leave vocabulary untouched."""
    result = deepcopy(recipe)

    def map_keys(row, *keys):
        for key in keys:
            if key in row and not row[key].startswith("@"):
                row[key] = rename_id(row[key])

    for row in declarations(result):
        map_keys(row, "id")
    for row in result["Subjects"]:
        map_keys(row, "concept")
        map_keys(row["source"], "ref")
        for prop in row.get("properties", []):
            map_keys(prop, "via")
    for row in result["Relations"]:
        map_keys(row, "from", "to")
    for row in result["Contracts"]:
        map_keys(row, "provider", "supply_link")
    processes = result["Processes"]
    processes["entry"] = [rename_id(name) for name in processes["entry"]]
    for row in processes["nodes"]:
        map_keys(row, "contract")
        for _, _, op in operations(row):
            map_keys(op, "target")
        for edge in row["on"]:
            edge["to"] = [rename_id(name) for name in edge["to"]]
            for handoff in edge.get("handoff", []):
                map_keys(handoff, "handle", "to")
    for row in result["Expression"]:
        map_keys(row, "process", "subject")
    return result


def admit(recipe, path="recipe"):
    if type(recipe) is dict and recipe.get("version") in (EDITION, ORGANIZED, material_process.EDITION):
        return FlowAdmission(recipe, path)
    # The frozen graph validator prices and proves custody for every node. For
    # v0.5 manifested solids, its water-only solidify signature has no matching
    # frozen action. Prove that narrow extension with the existing, no-cheaper
    # material Transform at the same address, then retain the authored action.
    try:
        admission.structure(recipe, "Recipe")
    except admission.Diagnostic as error:
        report = error.report
        raise admission.Diagnostic(report["code"], f"{path}.{report['path']}",
                                   report["message"]) from error
    proof = deepcopy(recipe)
    subjects = {s["id"]: s for s in proof.get("Subjects", [])}
    natures = {c["id"]: c["nature"] for c in proof.get("Concepts", [])}
    nodes = {n["id"]: n for n in proof.get("Processes", {}).get("nodes", [])}
    projected = []
    for node in nodes.values():
        for i, op in enumerate(node.get("enter", [])):
            body = subjects.get(op.get("target"), {})
            symbol = body.get("id")
            if (op.get("ability") != "solidify" or op.get("op") != "Transform"
                    or set(op) != {"op", "ability", "target"}
                    or natures.get(body.get("concept")) not in {"earth", "wood"}
                    or body.get("source") != {"kind": "Manifest"}
                    or body.get("spatial", {}).get("carrier") != "Body"
                    or not any(a.get("ability") == "form" and a.get("target") == symbol
                               for a in node["enter"][:i])
                    or not any(
                        edge.get("event") in {"contact", "release"}
                        and any(move.get("handle") == symbol
                                and any(a.get("ability") == "fracture" and a.get("target") == symbol
                                        for a in nodes.get(move.get("to"), {}).get("enter", []))
                                for move in edge.get("handoff", []))
                        for edge in node.get("on", []))):
                continue
            projected.append(op)
            op["ability"] = "fracture"
    try:
        admitted = admission.Recipe(proof)
    except admission.Diagnostic as error:
        report = error.report
        raise admission.Diagnostic(report["code"], f"{path}.{report['path']}",
                                   report["message"]) from error
    if projected:
        authored = deepcopy(recipe)
        admitted.data = authored
        admitted.nodes = {n["id"]: n for n in authored["Processes"]["nodes"]}
    return admitted


INTERNAL = {"form", "end", "charge"}


def delivery_ops(recipe):
    for node in recipe["Processes"]["nodes"]:
        for phase, index, op in operations(node):
            if op["ability"] not in INTERNAL:
                yield (node["id"], phase, index), op


def mechanism(op):
    if "motion" in op:
        return op.get("mode", op["ability"])
    if op["ability"] == "accelerate" and "distribution" in op:
        return "flow_drive"
    return REG["delivery"].get(op["ability"], op["ability"])
