"""Frozen six-face adapter. Scoped v0.5 execution requires the accompanying plan."""

from copy import deepcopy

from tools.magic_dsl_v0_3 import admission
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
    # Recipe runs structure, cross-face compatibility, graph/ownership proof,
    # schedule analysis and the frozen tariff in one pass.
    try:
        return admission.Recipe(recipe)
    except admission.Diagnostic as error:
        report = error.report
        raise admission.Diagnostic(report["code"], f"{path}.{report['path']}",
                                   report["message"]) from error


INTERNAL = {"form", "end", "charge"}


def delivery_ops(recipe):
    for node in recipe["Processes"]["nodes"]:
        for phase, index, op in operations(node):
            if op["ability"] not in INTERNAL:
                yield (node["id"], phase, index), op


def mechanism(op):
    return REG["delivery"].get(op["ability"], op["ability"])
