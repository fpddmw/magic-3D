"""Validate Meaning-Scope vocabulary and the Milestone 1 corpus."""

from graphlib import CycleError, TopologicalSorter
from pathlib import Path
import re

from .schema import fields, identifier, labels, read, require, strict_json

RELATIONS = ("CoGroup", "DirectedRel", "CausalChain")
CORPUS_IDS = frozenset(
    f"{prefix}{n:02}" for prefix, count in (("J", 20), ("T", 18), ("A", 9))
    for n in range(1, count + 1)
)
CONSTRAINT_KEYS = ("only_media", "excluded_media", "only_mechanisms", "excluded_mechanisms")
LANGUAGE_DATA = Path(__file__).resolve().parents[2] / "game/data/magic_v0_5/language"
HAN = re.compile(r"[\u3400-\u4dbf\u4e00-\u9fff\U00020000-\U000323af]")
ENGINE_MARKER = re.compile(r"res://|\.gd\b|=>|::|@[a-z_]+|\b[a-z]+(?:_[a-z0-9]+)+\b", re.I)


FORCED_MAPPING = re.compile(
    r"(?:总是|一律|固定(?:要|为)?|必然|无条件|只能|必须|直接等于)(?:将|把|会|要)?"
    r"[^，。；！？]{0,12}(?:合并|映射|编译|解释|执行|变成|触发|对应|等于|等同|引擎节点)"
)


def natural_text(value, path, min_han=4):
    require(isinstance(value, str) and len(HAN.findall(value)) >= min_han
            and not ENGINE_MARKER.search(value),
            path, "expected readable Chinese prose without compiler tokens", "INVALID_LANGUAGE")


def _array(value, path, *, nonempty=True):
    require(type(value) is list and (value or not nonempty), path, "expected an array")


def _unique_rows(rows, path, keys, optional=()):
    _array(rows, path)
    known = set()
    for i, row in enumerate(rows):
        location = f"{path}[{i}]"
        fields(row, location, ("id", *keys), optional)
        identifier(row["id"], location + ".id")
        require(row["id"] not in known, location, "duplicate id")
        known.add(row["id"])
        yield location, row


def validate_surface_graph(graph, lexemes=None, path="surface_graph"):
    """Check surface topology without assigning execution semantics to edges."""
    fields(graph, path, ("nodes", "edges"))
    nodes = {}
    for location, node in _unique_rows(graph["nodes"], path + ".nodes", ("lexeme",)):
        identifier(node["lexeme"], location + ".lexeme")
        require(lexemes is None or node["lexeme"] in lexemes, location,
                "lexeme is missing from lexicon_v1", "UNKNOWN_LEXEME")
        nodes[node["id"]] = []
    _array(graph["edges"], path + ".edges", nonempty=False)
    edges = set()
    for i, edge in enumerate(graph["edges"]):
        location = f"{path}.edges[{i}]"
        require(type(edge) is dict and edge.get("kind") in RELATIONS, location,
                "expected CoGroup, DirectedRel or CausalChain", "INVALID_SURFACE_GRAPH")
        kind = edge["kind"]
        if kind == "CoGroup":
            fields(edge, location, ("kind", "members"))
            labels(edge["members"], location + ".members")
            require(len(edge["members"]) >= 2, location, "co-group needs at least two nodes")
            endpoints = tuple(sorted(edge["members"]))
        else:
            fields(edge, location, ("kind", "from", "to"))
            endpoints = edge["from"], edge["to"]
            for node in endpoints:
                identifier(node, location)
            require(endpoints[0] != endpoints[1], location, "a directed edge needs distinct endpoints")
        require(set(endpoints) <= nodes.keys(), location, "edge references an unknown node")
        require((kind, endpoints) not in edges, location, "duplicate surface edge")
        edges.add((kind, endpoints))
        if kind == "CausalChain":
            nodes[endpoints[1]].append(endpoints[0])
    try:
        tuple(TopologicalSorter(nodes).static_order())
    except CycleError:
        require(False, path, "causal chain contains a cycle", "INVALID_SURFACE_GRAPH")


def validate_constraints(value, path="constraints"):
    fields(value, path, (), CONSTRAINT_KEYS)
    for key, items in value.items():
        labels(items, path + "." + key, nonempty=key.startswith("only_"))
    for axis in ("media", "mechanisms"):
        require(not set(value.get(f"only_{axis}", [])) & set(value.get(f"excluded_{axis}", [])),
                path, f"conflicting allow and exclude {axis} constraints", "CONSTRAINT_CONFLICT")


def validate_lexicon(data):
    strict_json(data, "lexicon")
    fields(data, "lexicon", ("version", "scopes", "lexemes", "relations"))
    require(data["version"] == "lexicon_v1", "lexicon.version", "expected lexicon_v1")
    scopes = set()
    for location, scope in _unique_rows(data["scopes"], "lexicon.scopes", ("label", "description")):
        natural_text(scope["label"], location + ".label", 2)
        natural_text(scope["description"], location + ".description")
        scopes.add(scope["id"])
    lexemes = {}
    lineage = {}
    words = set()
    populated = set()
    has_compound = False
    base_count = 0
    derived_count = 0
    for location, lexeme in _unique_rows(data["lexemes"], "lexicon.lexemes",
                                         ("word", "tier", "scope", "gloss", "example"), ("derived_from",)):
        fields(lexeme, location, ("id", "word", "tier", "scope", "gloss", "example"), ("derived_from",))
        word = lexeme["word"]
        require(isinstance(word, str) and word and all(HAN.fullmatch(c) for c in word),
                location + ".word", "expected a Chinese lexical form", "INVALID_LANGUAGE")
        has_compound |= len(word) > 1
        tier = lexeme["tier"]
        require(tier in ("base", "derived"), location + ".tier",
                "tier must be base or derived", "INVALID_LEXEME_LINEAGE")
        parents = lexeme.get("derived_from", [])
        labels(parents, location + ".derived_from", nonempty=False)
        if tier == "base":
            base_count += 1
            require(not parents, location + ".derived_from",
                    "base lexeme cannot declare derived_from", "INVALID_LEXEME_LINEAGE")
        else:
            derived_count += 1
            require(bool(parents), location + ".derived_from",
                    "derived lexeme requires non-empty derived_from", "INVALID_LEXEME_LINEAGE")
        lineage[lexeme["id"]] = (location, parents)
        identifier(lexeme["scope"], location + ".scope")
        scope = lexeme["scope"]
        require(scope in scopes, location, "lexeme must belong to a declared Meaning Scope")
        require((scope, word) not in words, location, "duplicate sense in this scope")
        words.add((scope, word))
        populated.add(scope)
        natural_text(lexeme["gloss"], location + ".gloss")
        natural_text(lexeme["example"], location + ".example")
        require(word in lexeme["example"], location, "usage example must use the lexical form")
        lexemes[lexeme["id"]] = lexeme
    require(base_count > 0 and derived_count > 0, "lexicon.lexemes",
            "lexicon must include both base and derived lexemes", "INVALID_LEXEME_LINEAGE")
    for lexeme_id, (location, parents) in lineage.items():
        for parent in parents:
            require(parent in lexemes and parent != lexeme_id, location + ".derived_from",
                    f"unknown or self-referential parent lexeme {parent!r}", "INVALID_LEXEME_LINEAGE")
    try:
        tuple(TopologicalSorter({key: value[1] for key, value in lineage.items()}).static_order())
    except CycleError:
        require(False, "lexicon.lexemes", "derived_from lineage contains a cycle", "INVALID_LEXEME_LINEAGE")
    require(populated == scopes, "lexicon.scopes", "every scope needs attested lexical forms")
    require(has_compound, "lexicon.lexemes", "a single-character primitive inventory is not a Meaning-Scope lexicon",
            "INVALID_LANGUAGE")

    mapping = data["relations"]
    fields(mapping, "lexicon.relations", RELATIONS)
    for kind, examples in mapping.items():
        path = "lexicon.relations." + kind
        fields(examples, path, ("examples", "counterexamples"))
        meanings = {}
        for group in ("examples", "counterexamples"):
            _array(examples[group], path + "." + group)
            meanings[group] = set()
            for i, example in enumerate(examples[group]):
                location = f"{path}.{group}[{i}]"
                fields(example, location, ("phrase", "meaning"))
                natural_text(example["phrase"], location + ".phrase")
                natural_text(example["meaning"], location + ".meaning")
                if group == "examples":
                    require(not FORCED_MAPPING.search(example["meaning"]), location,
                            "surface relationships must leave room for contextual interpretation",
                            "STRUCTURAL_COERCION")
                meanings[group].add(example["meaning"].strip())
        require(not meanings["examples"] & meanings["counterexamples"], path,
                "examples and counterexamples must distinguish contextual meanings")
    return frozenset(lexemes)


def validate_corpus(data, lexicon):
    lexemes = validate_lexicon(lexicon)
    strict_json(data, "corpus")
    fields(data, "corpus", ("version", "entries"))
    require(data["version"] == "corpus_v1", "corpus.version", "expected corpus_v1")
    _array(data["entries"], "corpus.entries")
    seen = set()
    intents = set()
    for i, entry in enumerate(data["entries"]):
        path = f"corpus.entries[{i}]"
        fields(entry, path, ("id", "title", "intent", "expected_outcome",
                             "constraints", "surface_graph", "counterfactual"))
        key = entry["id"]
        require(isinstance(key, str) and key in CORPUS_IDS and key not in seen, path + ".id",
                "unexpected or duplicate corpus id", "CORPUS_COVERAGE")
        seen.add(key)
        natural_text(entry["title"], path + ".title", 2)
        natural_text(entry["intent"], path + ".intent", 8)
        natural_text(entry["expected_outcome"], path + ".expected_outcome")
        intent = re.sub(r"[^\w]", "", entry["intent"])
        require(intent not in intents, path + ".intent", "duplicate scene intent", "CORPUS_COVERAGE")
        intents.add(intent)
        validate_constraints(entry["constraints"], path + ".constraints")
        validate_surface_graph(entry["surface_graph"], lexemes, path + ".surface_graph")
        counterfactual = entry["counterfactual"]
        fields(counterfactual, path + ".counterfactual", ("change", "outcome"))
        for name, text in counterfactual.items():
            natural_text(text, path + ".counterfactual." + name)
        require(counterfactual["outcome"].strip() != entry["expected_outcome"].strip(),
                path, "counterfactual needs a distinguishable outcome")
    require(seen == CORPUS_IDS, "corpus.entries",
            "missing entries: " + ", ".join(sorted(CORPUS_IDS - seen)), "CORPUS_COVERAGE")
    base_count = sum(1 for row in lexicon["lexemes"] if row["tier"] == "base")
    derived_count = sum(1 for row in lexicon["lexemes"] if row["tier"] == "derived")
    return {
        "lexemes": len(lexemes),
        "base_lexemes": base_count,
        "derived_lexemes": derived_count,
        "classics": 20,
        "extensions": 18,
        "attraction_tiers": 9,
    }


def main():
    import argparse

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--lexicon", type=Path, default=LANGUAGE_DATA / "lexicon_v1.json")
    parser.add_argument("--corpus", type=Path, default=LANGUAGE_DATA / "corpus_v1.json")
    args = parser.parse_args()
    try:
        counts = validate_corpus(read(args.corpus), read(args.lexicon))
    except (OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")
    print(", ".join(f"{key}: {value}" for key, value in counts.items()))


if __name__ == "__main__":
    main()
