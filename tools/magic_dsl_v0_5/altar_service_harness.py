"""Offline contract for research-only translation and explicit learned proposals."""

from copy import deepcopy
from dataclasses import dataclass
import json
import re

from . import legacy
from .corpus_validator import (
    CONSTRAINT_KEYS, LANGUAGE_DATA, natural_text, validate_constraints, validate_lexicon,
    validate_surface_graph,
)
from .schema import ClauseLibrary, PortType, fields, identifier, labels, read, require, strict_json

MEDIA = {
    "岩石": "rock", "顽石": "rock", "石块": "rock", "石头": "rock",
    "金铁": "metal", "金属": "metal", "铁器": "metal", "铁钉": "metal", "铁环": "metal",
    "草木": "wood", "木材": "wood", "木头": "wood", "藤木": "wood",
    "流水": "water", "活水": "water", "水": "water",
    "寒冰": "ice", "坚冰": "ice", "冰": "ice",
    "火焰": "fire", "火": "fire",
    "迷雾": "mist", "雾": "mist",
    "尘土": "earth", "空气": "air", "活体": "actor",
}
MECHANISMS = {
    "重力": "gravity", "重压": "gravity", "失重": "gravity",
    "气压": "pressure", "风压": "pressure",
    "接触": "contact", "机械接触": "contact",
    "灼热": "thermal", "传热": "thermal", "热传导": "thermal",
    "雷霆": "conduction", "电弧": "conduction", "导电": "conduction",
    "坍缩": "compression", "压碎": "compression", "凝聚": "compression",
}
POSITIVE = r"只能|只许|只准|只可|仅限于|仅限|仅可|仅能|限定为|限定在|限于|限为|仅|(?<![一两二三四五六七八九十几每])只"
NEGATIVE = r"不允许|不能|不得|不可|切勿|不许|禁止|不要|避免|排除|别"
TARGET_ACTIONS = r"作用于|拉动|移动|吸引|牵引|影响|触及|碰到|碰|投射|抛射|拉"
CUE = re.compile(
    rf"(?P<positive>{POSITIVE})|{NEGATIVE}|不(?={TARGET_ACTIONS}|使用|借助|靠|用|以|压碎)"
    r"|除非|除此之外|除此以外|一律除外|专用|唯独|惟独"
)
TARGET_VERB = re.compile(rf"^(?:把|对)?(?:{TARGET_ACTIONS})(?:附近的)?")
MECHANISM_VERB = re.compile(r"^(?:使用|借助|依靠|靠|用|以)")
STOP = re.compile(r"[，,。；;：:\n！!?？]")
TERM_JOIN = re.compile(r"和|与|及|、")


@dataclass(frozen=True)
class ResearchResult:
    admission_recipe: dict
    quote: dict
    scopes: tuple
    learned_clauses: tuple
    presentation_hints: tuple


def _translation_require(condition, path, message):
    require(condition, path, message, "TRANSLATION_CONSTRAINT_VIOLATION")


def _explicit_constraints(intent, structured):
    """Recognize supported explicit restrictions, and refuse unresolved cues."""
    policy = {key: set(structured.get(key, ())) for key in CONSTRAINT_KEYS}
    for part in STOP.split(intent):
        match = CUE.search(part)
        if match is None:
            continue
        phrase = part[match.end():].strip(" \t“”「」『』\"'（）()")
        target = TARGET_VERB.sub("", phrase)
        mechanism = MECHANISM_VERB.sub("", phrase)
        if target != phrase:
            vocabulary, axis, terms = MEDIA, "media", TERM_JOIN.split(target)
        elif mechanism != phrase or phrase in MECHANISMS:
            vocabulary, axis, terms = MECHANISMS, "mechanisms", TERM_JOIN.split(mechanism)
        else:
            vocabulary, axis, terms = MEDIA, "media", TERM_JOIN.split(phrase)
        _translation_require(all(term in vocabulary for term in terms), "intent",
                             "explicit wording is unresolved; use a supported restriction phrase")
        values = {vocabulary[term] for term in terms}
        if match.group("positive"):
            key = f"only_{axis}"
            policy[key] = policy[key] & values if policy[key] else values
            _translation_require(policy[key], "intent", "explicit allowlists disagree")
        else:
            policy[f"excluded_{axis}"].update(values)
    for axis in ("media", "mechanisms"):
        allowed, excluded = policy[f"only_{axis}"], policy[f"excluded_{axis}"]
        if allowed:
            allowed.difference_update(excluded)
            _translation_require(allowed, "intent", f"no {axis} remain under the explicit restrictions")
    return policy


def _check_selector(selector, policy, path):
    fields(selector, path, ("target_type", "media", "excluded_media", "tags_all"))
    target = selector["target_type"]
    require(target in (PortType.BODY_SET, PortType.LOCUS, PortType.FIELD, PortType.RELATION),
            path, "expected a selectable port type", "INVALID_TRANSLATION")
    for key in ("media", "excluded_media", "tags_all"):
        labels(selector[key], f"{path}.{key}")
    media, excluded = set(selector["media"]), set(selector["excluded_media"])
    require(not media & excluded, path, "selector allowlist and exclusions overlap", "INVALID_TRANSLATION")
    if media or excluded or selector["tags_all"]:
        require(target == PortType.BODY_SET, path, "material and tag predicates require BodySet",
                "INVALID_TRANSLATION")
    only, forbid = policy["only_media"], policy["excluded_media"]
    if only or forbid:
        _translation_require(target == PortType.BODY_SET, path, "material constraints require a BodySet selector")
    if only:
        _translation_require(media and media <= only, path, "selector dropped or widened the explicit material allowlist")
    if forbid:
        _translation_require(not (forbid & media) if media else forbid <= excluded, path,
                             "selector can affect an explicitly excluded material")


def _check_mechanism(op, policy, path):
    mechanism = legacy.mechanism(op)
    allowed = policy["only_mechanisms"]
    _translation_require((not allowed or mechanism in allowed) and mechanism not in policy["excluded_mechanisms"],
                         path, f"admitted operation uses excluded mechanism {mechanism}")


def _check_scopes(scopes, admitted, policy):
    require(type(scopes) is list and scopes, "scopes", "candidate requires explicit object scopes",
            "TRANSLATION_CONSTRAINT_VIOLATION")
    delivery = dict(legacy.delivery_ops(admitted.data))
    seen = set()
    aliases = set()
    for i, scope in enumerate(scopes):
        path = f"scopes[{i}]"
        fields(scope, path, ("selector", "act", "collateral"))
        _check_selector(scope["selector"], policy, f"{path}.selector")
        require(scope["collateral"] in ("none", "physical_transfer"), path,
                "collateral must be incidental physical transfer", "INVALID_TRANSLATION")
        require(type(scope["act"]) is list and scope["act"], path, "missing scoped act", "INVALID_TRANSLATION")
        for act in scope["act"]:
            fields(act, path + ".act", ("node", "phase", "index"), ("external_alias",))
            identifier(act["node"], path + ".act.node")
            require(act["phase"] in ("enter", "active", "repeat", "exit") and type(act["index"]) is int,
                    path, "invalid operation address", "INVALID_TRANSLATION")
            key = act["node"], act["phase"], act["index"]
            require(key in delivery and key not in seen, path, "act must reference one real operation once",
                    "INVALID_TRANSLATION")
            seen.add(key)
            op = delivery[key]
            _check_mechanism(op, policy, path)
            target = scope["selector"]["target_type"]
            if "external_alias" in act:
                alias = act["external_alias"]
                require(op["ability"] == "project" and target == PortType.BODY_SET and alias == op["target"],
                        path, "only projection can alias a material declaration to selected bodies",
                        "INVALID_TRANSLATION")
                aliases.add(alias)
            if target == PortType.FIELD:
                require(admitted.subjects.get(op["target"], {}).get("kind") == "Field",
                        path, "field selector does not match the act target", "INVALID_TRANSLATION")
            elif target == PortType.RELATION:
                require(op["target"] in admitted.relations, path,
                        "relation selector does not match the act target", "INVALID_TRANSLATION")
    _translation_require(seen == delivery.keys(), "scopes", "every delivered operation requires an explicit scope")
    for node in admitted.nodes.values():
        for _, _, op in legacy.operations(node):
            require(op["target"] not in aliases or op["ability"] in ("form", "end", "project"),
                    "scopes", "a material alias has an independent world effect", "INVALID_TRANSLATION")
    if policy["only_media"] or policy["excluded_media"]:
        # Material manifestation is a direct world change outside a body filter in
        # the frozen DSL. A restricted proposal must instead use scoped effects.
        _translation_require(not any(
            subject["kind"] == "Material" and subject["source"]["kind"] == "Manifest"
            and subject["id"] not in aliases
            for subject in admitted.subjects.values()
        ), "recipe.Subjects", "restricted candidate cannot manifest a material outside its selector")


def _check_proposal(clause, policy):
    data = clause.data
    scope = data["scope"]["selector"]
    semantic = data["semantic_boundary"]
    allowed = scope["media"] or semantic["allowed_media"]
    kind = ("BodySet" if scope["acquire"]
            else data["execution_boundary"]["inputs"][scope["input"]]["type"])
    selector = {
        "target_type": kind, "media": allowed, "excluded_media": semantic["excluded_media"],
        "tags_all": scope["tags_all"],
    }
    _check_selector(selector, policy, f"learned_clauses.{data['id']}.selector")
    for _, op in legacy.delivery_ops(data["recipe"]):
        _check_mechanism(op, policy, f"learned_clauses.{data['id']}")


def _check_hints(hints, admitted):
    require(type(hints) is list, "presentation_hints", "expected a list", "INVALID_TRANSLATION")
    for i, hint in enumerate(hints):
        path = f"presentation_hints[{i}]"
        fields(hint, path, ("process", "cue", "note"))
        identifier(hint["process"], path + ".process")
        require(hint["process"] in admitted.nodes and hint["cue"] in ("enter", "active", "exit"),
                path, "hint must refer to a live process phase", "INVALID_TRANSLATION")
        natural_text(hint["note"], path + ".note")


def _replay_key(request):
    return json.dumps(request, ensure_ascii=False, sort_keys=True, separators=(",", ":"), allow_nan=False)


class ReplayTranslator:
    """Return a fresh copy of an exact recorded request's response."""

    def __init__(self, recordings):
        self._responses = {}
        for recording in recordings:
            strict_json(recording, "recording")
            fields(recording, "recording", ("request", "response"))
            key = _replay_key(recording["request"])
            require(key not in self._responses, "recording", "duplicate recorded request", "REPLAY_CONFLICT")
            self._responses[key] = deepcopy(recording["response"])

    def __call__(self, request):
        key = _replay_key(request)
        require(key in self._responses, "request", "no recorded translation for this request", "REPLAY_MISSING")
        return deepcopy(self._responses[key])


class AltarServiceHarness:
    def __init__(self, translator, lexicon=None):
        self._translator = translator
        self._lexemes = validate_lexicon(lexicon) if lexicon is not None else None

    def research_motion(self, request, *, world, actor, anchor, aim, mana_budget):
        """Propose a reference and a handoff for a *pointed* rock study.

        The caller supplies the trusted scene pins. Only a linked AdmittedCast
        can be previewed. This does not teach either clause or equip a spell.
        """
        from .exporter import DATA
        from .linker import ClauseLinker, ClauseUse, Constraints, OutputRef
        from .world import Locus, WorldAddress

        strict_json(request, "request")
        fields(request, "request", ("phase", "intent", "constraints"))
        require(request["phase"] == "research", "phase", "altar only", "RESEARCH_PHASE_REQUIRED")
        natural_text(request["intent"], "intent")
        validate_constraints(request["constraints"])
        policy = _explicit_constraints(request["intent"], request["constraints"])
        _translation_require(policy["only_media"] == {"rock"}, "constraints", "select rock explicitly")
        _translation_require(isinstance(anchor, Locus) and isinstance(aim, WorldAddress)
                             and aim.view == "position" and aim.kind == "world",
                             "mentions", "expected area and identified position")

        reading = self._translator(deepcopy(request))
        strict_json(reading, "reading")
        fields(reading, "reading", ("decision", "reference", "release"))
        decision = reading["decision"]
        bind, tail = reading["reference"], reading["release"]
        if decision in ("ask", "outside"):
            _translation_require((bind, tail) == ("none", "none"), "reading", "unresolved action")
            require(False, "reading", decision,
                    "CLARIFICATION_REQUIRED" if decision == "ask" else "UNSUPPORTED_INTENT")
        _translation_require(decision == "study" and bind in ("enter", "live")
                             and tail in ("drop", "hover"), "reading", "invalid motion proposal")

        # One source of truth. The semantic choice changes the actual reference
        # on the studied operation. The linker derives its scope and full price.
        draw = read(DATA / "clauses/gather_rock_sustain.json")
        reference, = (s["spatial"]["reference"] for s in draw["recipe"]["Subjects"]
                      if s["spatial"]["reference"]["anchor"] == "aim_point")
        reference["bind"] = bind
        library = ClauseLibrary()
        library.register(draw)
        uses = [ClauseUse("draw", draw["id"], {"anchor": anchor, "aim": aim})]
        if tail == "hover":
            library.register(read(DATA / "sustain_hover.json"))
            uses.append(ClauseUse("stay", "sustain_hover", {"bodies": OutputRef("draw", "members")},
                                  {"target_media": "rock"}))
        limits = Constraints(**{k: frozenset(v) for k, v in policy.items()})
        return ClauseLinker(library).compose(uses, world=world, actor=actor, mana_budget=mana_budget,
                                             constraints=limits, context="precombat")

    def research(self, request):
        strict_json(request, "request")
        fields(request, "request", ("phase", "intent", "surface_graph"), ("constraints",))
        require(request["phase"] == "research", "phase", "translation is only available at the altar",
                "RESEARCH_PHASE_REQUIRED")
        natural_text(request["intent"], "intent")
        validate_surface_graph(request["surface_graph"], self._lexemes)
        constraints = request.get("constraints", {})
        validate_constraints(constraints)
        policy = _explicit_constraints(request["intent"], constraints)

        response = self._translator(deepcopy(request))
        strict_json(response, "response")
        fields(response, "response", ("recipe", "scopes", "learned_clauses", "presentation_hints"))
        admitted = legacy.admit(response["recipe"], "candidate")
        _check_scopes(response["scopes"], admitted, policy)
        _check_hints(response["presentation_hints"], admitted)
        proposals = response["learned_clauses"]
        require(type(proposals) is list, "learned_clauses", "expected explicit proposals", "INVALID_TRANSLATION")
        library = ClauseLibrary()
        unique = {}
        for proposal in proposals:
            clause = library.register(proposal)
            _check_proposal(clause, policy)
            unique[clause.normalization_hash] = clause
        return ResearchResult(
            admitted.data, admitted.quote, tuple(deepcopy(response["scopes"])),
            tuple(unique[key] for key in sorted(unique)), tuple(deepcopy(response["presentation_hints"])),
        )


def main():
    from pathlib import Path
    import argparse

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--recordings", type=Path, default=LANGUAGE_DATA / "altar_replay.json")
    parser.add_argument("--lexicon", type=Path, default=LANGUAGE_DATA / "lexicon_v1.json")
    args = parser.parse_args()
    try:
        recordings = read(args.recordings)
        harness = AltarServiceHarness(ReplayTranslator(recordings), read(args.lexicon))
        results = [harness.research(row["request"]) for row in recordings]
    except (OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")
    print(f"{len(results)} research replay(s) admitted")


if __name__ == "__main__":
    main()
