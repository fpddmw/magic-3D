from copy import deepcopy
import json
import unittest
from unittest.mock import Mock

from tools.magic_dsl_v0_5 import (
    Body, ClauseLibrary, ClauseLinker, ClauseUse, Diagnostic, LearnedClause, LiveHandle, Locus,
    OutputRef, PortType, WorldAddress, WorldSnapshot, legacy,
)
from tools.magic_dsl_v0_5.altar_service_harness import AltarServiceHarness, ReplayTranslator
from tools.magic_dsl_v0_5.corpus_validator import LANGUAGE_DATA, validate_corpus, validate_lexicon
from tools.magic_dsl_v0_5.exporter import DATA, FORMAT, dag_bytes, export_dag, fixture_casts
from tools.magic_dsl_v0_5.schema import read


class DiagnosticTests(unittest.TestCase):
    def rejects(self, code, function, *args, **kwargs):
        with self.assertRaises(Diagnostic) as caught:
            function(*args, **kwargs)
        self.assertEqual(caught.exception.report["code"], code)
        return caught.exception.report


def _routes_recipe(wire):
    nodes = {row["id"]: {**row, "on": []} for row in wire["nodes"]}
    routes = {}
    for edge in wire["edges"]:
        if edge["kind"] != "dependency":
            continue
        source, event, guard = edge["from"], edge["event"], edge["when"]
        route_key = source, event, guard
        if route_key not in routes:
            routes[route_key] = {"event": event, "when": guard, "to": []}
            nodes[source]["on"].append(routes[route_key])
        if edge["to"] is not None:
            branch = routes[route_key]
            branch["to"].append(edge["to"])
            if edge["handoff"]:
                branch.setdefault("handoff", []).extend(
                    {"handle": handle, "to": edge["to"]} for handle in edge["handoff"])
    return {
        "version": wire["recipe_version"], "name": "round trip", "scale": wire["scale"],
        "Concepts": wire["concepts"], "Subjects": wire["subjects"], "Relations": wire["relations"],
        "Contracts": wire["contracts"], "Expression": wire["expression"],
        "Processes": {"entry": wire["entry"], "nodes": list(nodes.values())},
    }


class ExportTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.casts = fixture_casts()

    def test_all_five_fixtures_reproduce_and_readmit(self):
        self.assertTrue({"acquire_rock", "sustain_hover", "project_body",
                         "core_chain_follow", "live_handle_relay"} <= set(self.casts))
        self.assertGreaterEqual(len(self.casts), 19)
        for name, cast in self.casts.items():
            with self.subTest(fixture=name):
                payload = dag_bytes(cast, dag_id=name)
                self.assertEqual((DATA / "admitted_dags" / f"{name}.json").read_bytes(), payload)
                wire = json.loads(payload)
                self.assertEqual(wire["format"], FORMAT)
                self.assertEqual(wire["version"], "0.5")
                self.assertEqual(wire["id"], name)
                self.assertIn("sustain_mode", wire["cast_profile"])
                self.assertEqual(set(wire["port_types"]), {kind.value for kind in PortType})
                self.assertEqual(legacy.admit(_routes_recipe(wire)).budgets, cast.budgets)
                self.assertEqual(wire["budget"]["mana"], cast.quote)
                self.assertEqual(wire["budget"]["minimum_start_mana"], cast.minimum_start_mana)

    def test_fracture_fixtures_export_scoped_routes_and_typed_shards(self):
        for name in ("guard_ice_counter_volley", "guard_rock_counter_volley"):
            with self.subTest(name=name):
                graph = export_dag(self.casts[name])
                guard = graph["ports"]["guard"]
                routes = [e for e in graph["edges"] if e["kind"] == "dependency" and e["from"] == guard["entry"]]
                transfers = [e for e in routes if e["to"] == guard["completion"]["node"]]
                self.assertEqual({e["event"] for e in transfers}, {"contact", "release"})
                self.assertEqual(len(transfers[0]["handoff"]), 1)
                self.assertEqual(transfers[0]["handoff"], transfers[1]["handoff"])
                self.assertEqual({e["event"] for e in routes if e["to"] is None}, {"timeout", "interrupt"})
                self.assertEqual(guard["outputs"]["shards"]["type"], "BodySet")
                self.assertEqual(graph["scope"]["throw"]["act"][0]["aim_binding"], "live")
        graph = export_dag(self.casts["condense_lance_split_volley"])
        self.assertEqual(graph["ports"]["detach"]["outputs"]["shards"]["type"], "BodySet")
        self.assertEqual(graph["scope"]["detach"]["act"][0]["external_alias"]["port"], "bodies")

    def test_ice_fracture_guarantee_refuses_rock_projection(self):
        library = ClauseLibrary()
        for path in (DATA / "clauses/guard_ice_barrier_shards.json", DATA / "project_body.json"):
            library.register(LearnedClause.load(path))
        here = Locus((0, 0, 0))
        guard = ClauseUse("guard", "guard_ice_barrier_shards", {"anchor": here})
        shot = ClauseUse("shot", "project_body", {"bodies": OutputRef("guard", "shards"), "aim": here},
                         {"scale": "medium", "target_media": "rock", "tracking": "follow"})
        with self.assertRaises(Diagnostic) as error:
            ClauseLinker(library).compose([guard, shot], world=WorldSnapshot([]), actor="mage", mana_budget=300)
        self.assertEqual(error.exception.report["code"], "SELECTOR_MISMATCH")

    def test_contact_completion_must_be_a_declared_terminal(self):
        data = read(DATA / "clauses/detach_solid_shards.json")
        data["execution_boundary"]["completion"]["event"] = "contact"
        with self.assertRaises(Diagnostic):
            LearnedClause.from_dict(data)
        data["recipe"]["Processes"]["nodes"][0]["on"][0]["event"] = "contact"
        LearnedClause.from_dict(data)

    def test_chain_ports_follow_selector_and_terminal_routes(self):
        graph = export_dag(self.casts["core_chain_follow"])
        ports = graph["ports"]
        self.assertEqual(ports["get"]["inputs"]["anchor"]["type"], "Locus")
        self.assertEqual(ports["get"]["outputs"]["bodies"],
                         {"type": "BodySet", "from_input": "anchor", "value": "filtered"})
        dependencies = {(edge["from"], edge["to"], edge["event"]) for edge in graph["edges"]
                        if edge["kind"] == "dependency"}
        self.assertEqual(dependencies, {
            (ports["get"]["entry"], ports["hold"]["entry"], "timeout"),
            (ports["hold"]["entry"], ports["throw"]["entry"], "timeout"),
            (ports["throw"]["entry"], None, "timeout"),
        })
        for edge in graph["edges"]:
            if edge["kind"] == "port_binding" and edge["from"]["kind"] == "output":
                source, dest = edge["from"], edge["to"]
                self.assertEqual(ports[source["rule"]]["outputs"][source["port"]]["type"], edge["type"])
                self.assertEqual(ports[dest["rule"]]["inputs"][dest["port"]]["type"], edge["type"])
                self.assertIn((source["node"], dest["node"], source["event"]), dependencies)
        self.assertEqual(graph["scope"]["get"]["filter"]["media"], ["rock"])
        self.assertEqual(graph["scope"]["get"]["collateral"], {
            "mode": "physical_transfer", "direct_targets": False,
        })
        throw = graph["scope"]["throw"]["act"][0]
        self.assertEqual(throw["aim_binding"], "live")
        self.assertEqual(throw["external_alias"]["form"], "bind_existing")
        projectile = next(node for node in graph["nodes"] if node["id"] == throw["node"])
        self.assertEqual(projectile[throw["phase"]][throw["index"]]["target"], throw["external_alias"]["symbol"])

    def test_relay_serializes_live_knot_pins_without_snapshot_positions(self):
        graph = export_dag(self.casts["live_handle_relay"])
        knots = {edge["from"]["name"]: edge["from"]["pin"] for edge in graph["edges"]
                 if edge["kind"] == "port_binding" and edge["from"]["kind"] == "knot"}
        self.assertEqual(knots["retained_stone"], {
            "kind": "world_handle", "namespace": "relation", "id": "courtyard_suspension",
            "generation": "5", "view": "members",
        })
        self.assertEqual(knots["aim"], {
            "kind": "world_handle", "namespace": "world", "id": "courtyard_aim",
            "generation": "1", "view": "position",
        })

    def test_output_bytes_are_independent_of_use_order(self):
        library = ClauseLibrary()
        for name in ("sustain_hover", "project_body"):
            library.register(LearnedClause.load(DATA / f"{name}.json"))
        who = "mage"
        here = Locus((0, 0, 0))
        body = Body("rock", 1, "rock", here, controller=who)
        world = WorldSnapshot([body])
        hold = ClauseUse("hold", "sustain_hover", {"bodies": WorldAddress("world", body.key, 1)})
        throw = ClauseUse("throw", "project_body", {"aim": here, "bodies": OutputRef("hold", "bodies")})
        linker = ClauseLinker(library)
        kwargs = {"world": world, "actor": who, "mana_budget": 100}
        self.assertEqual(dag_bytes(linker.compose((hold, throw), **kwargs)),
                         dag_bytes(linker.compose((throw, hold), **kwargs)))

    def test_exports_internal_handoff_and_phase_operations(self):
        data = read(DATA / "sustain_hover.json")
        recipe = data["recipe"]
        work = recipe["Processes"]["nodes"][0]
        finish = deepcopy(work)
        finish.update(id="finish", enter=[])
        recipe["Processes"]["nodes"].append(finish)
        work["exit"] = []
        work["on"][0].update(to=["finish"], handoff=[{"handle": "effect", "to": "finish"}])
        data["scope"]["act"].append({"node": "finish", "phase": "active", "index": 0})
        data["execution_boundary"]["completion"]["node"] = "finish"
        library = ClauseLibrary()
        library.register(data)
        world = WorldSnapshot([Body("basalt", 1, "rock", Locus((0, 0, 0)), controller="mage")])
        use = ClauseUse("hold", data["id"], {"bodies": WorldAddress("world", "basalt", 1)})
        cast = ClauseLinker(library).compose([use], world=world, actor="mage", mana_budget=100)
        graph = export_dag(cast)
        path = next(edge for edge in graph["edges"] if edge["kind"] == "dependency" and edge["to"])
        self.assertEqual(len(path["handoff"]), 1)
        self.assertEqual(set(graph["ports"]["hold"]["processes"]), {path["from"], path["to"]})
        self.assertEqual(legacy.admit(_routes_recipe(graph)).quote, cast.quote)

    def test_field_reserve_and_exact_generation_cross_the_wire(self):
        data = read(DATA / "sustain_hover.json")
        exe = data["execution_boundary"]
        exe["inputs"] = {"bodies": {"type": "FieldHandle"}, "reserve": {"type": "ReserveHandle"}}
        exe["outputs"]["bodies"]["type"] = "FieldHandle"
        exe["modifier_slots"] = {}
        exe["reserves"] = {"reserve": {"minimum": 4, "spend": 2}}
        exe["minimum_mana"] = 35
        generation = 2**53 + 1
        library = ClauseLibrary()
        library.register(data)
        world = WorldSnapshot(handles={
            ("field", "well"): LiveHandle(PortType.FIELD, generation, "mage", signature="gravity"),
            ("reserve", "bank"): LiveHandle(PortType.RESERVE, 7, "mage", available=4),
        })
        use = ClauseUse("hold", data["id"], {"bodies": WorldAddress("field", "well", generation),
                                            "reserve": WorldAddress("reserve", "bank", 7)})
        graph = export_dag(ClauseLinker(library).compose([use], world=world, actor="mage", mana_budget=35))
        self.assertEqual(graph["ports"]["hold"]["inputs"],
                         {"bodies": {"type": "FieldHandle"}, "reserve": {"type": "ReserveHandle"}})
        exact = next(edge["from"]["generation"] for edge in graph["edges"] if edge.get("type") == "FieldHandle")
        self.assertEqual(int(exact), generation)
        self.assertEqual(graph["budget"]["external_reserve"][0]["spend"], 2)
        self.assertEqual(graph["budget"]["minimum_start_mana"], 35)

    def test_direct_relation_relay_carries_runtime_endpoint_aliases(self):
        data = read(DATA / "sustain_hover.json")
        data["id"] = "support_relay"
        data["recipe"] = read(DATA.parent / "magic_v0_3/recipes/bear_load.json")
        data["semantic_boundary"]["allowed_mechanisms"] = ["contact"]
        exe = data["execution_boundary"]
        exe["inputs"]["bodies"]["type"] = "RelationHandle"
        exe["outputs"]["bodies"]["type"] = "RelationHandle"
        exe["completion"]["event"] = "release"
        exe["modifier_slots"] = {}
        library = ClauseLibrary()
        library.register(data)
        ref = WorldAddress("relation", "support", 1)
        world = WorldSnapshot(handles={
            ("relation", "support"): LiveHandle(PortType.RELATION, 1, "mage", signature="mechanical"),
        })
        use = ClauseUse("hold", data["id"], {"bodies": ref})
        graph = export_dag(ClauseLinker(library).compose([use], world=world, actor="mage", mana_budget=100))
        self.assertEqual(graph["ports"]["hold"]["inputs"]["bodies"]["type"], "RelationHandle")
        alias = graph["scope"]["hold"]["act"][0]["external_alias"]
        relation = graph["relations"][0]
        self.assertEqual(alias["symbol"], relation["id"])
        self.assertEqual(alias["endpoints"], {"from": relation["from"], "to": relation["to"]})

    def test_rejects_raw_unadmitted_dsl(self):
        with self.assertRaises(TypeError):
            export_dag(self.casts["project_body"].admission_recipe)


class CorpusTests(DiagnosticTests):
    def setUp(self):
        self.lexicon = read(LANGUAGE_DATA / "lexicon_v1.json")
        self.corpus = read(LANGUAGE_DATA / "corpus_v1.json")

    def test_full_natural_corpus_coverage(self):
        self.assertEqual(validate_corpus(self.corpus, self.lexicon), {
            "lexemes": 52, "base_lexemes": 30, "derived_lexemes": 22,
            "classics": 20, "extensions": 18, "attraction_tiers": 9,
        })

    def test_validates_base_and_derived_lexeme_lineage(self):
        missing_parent = deepcopy(self.lexicon)
        derived = next(row for row in missing_parent["lexemes"] if row["tier"] == "derived")
        derived["derived_from"] = []
        self.rejects("INVALID_LEXEME_LINEAGE", validate_lexicon, missing_parent)

        unknown_parent = deepcopy(self.lexicon)
        next(row for row in unknown_parent["lexemes"] if row["tier"] == "derived")["derived_from"] = ["no_such_root"]
        self.rejects("INVALID_LEXEME_LINEAGE", validate_lexicon, unknown_parent)

        base_with_parent = deepcopy(self.lexicon)
        next(row for row in base_with_parent["lexemes"] if row["tier"] == "base")["derived_from"] = ["pull"]
        self.rejects("INVALID_LEXEME_LINEAGE", validate_lexicon, base_with_parent)

        cyclic = deepcopy(self.lexicon)
        by_id = {row["id"]: row for row in cyclic["lexemes"]}
        by_id["blade"]["derived_from"] = ["cleave"]
        self.rejects("INVALID_LEXEME_LINEAGE", validate_lexicon, cyclic)

    def test_reports_a_missing_tier_and_duplicate_entry(self):
        last = self.corpus["entries"].pop()
        report = self.rejects("CORPUS_COVERAGE", validate_corpus, self.corpus, self.lexicon)
        self.assertIn(last["id"], report["message"])
        self.corpus["entries"].append(self.corpus["entries"][0])
        self.rejects("CORPUS_COVERAGE", validate_corpus, self.corpus, self.lexicon)

    def test_rejects_forced_primitive_inventory_and_fixed_graph_mapping(self):
        primitive = deepcopy(self.lexicon)
        for i, lexeme in enumerate(primitive["lexemes"]):
            word = chr(ord("一") + i)
            lexeme.update(word=word, example=f"试着用上这个字词{word}。")
        self.rejects("INVALID_LANGUAGE", validate_lexicon, primitive)

        self.lexicon["relations"]["CoGroup"]["examples"][0]["meaning"] = "共同组织一律合并为单一主体。"
        self.rejects("STRUCTURAL_COERCION", validate_lexicon, self.lexicon)

    def test_rejects_unknown_lexeme_and_compiler_syntax_in_intent(self):
        entry = self.corpus["entries"][0]
        entry["surface_graph"]["nodes"][0]["lexeme"] = "unlisted"
        self.rejects("UNKNOWN_LEXEME", validate_corpus, self.corpus, self.lexicon)
        entry["intent"] = "把岩石送去 res://node.gd 等候。"
        self.rejects("INVALID_LANGUAGE", validate_corpus, self.corpus, self.lexicon)


class AltarTests(DiagnosticTests):
    def setUp(self):
        self.record = read(LANGUAGE_DATA / "altar_replay.json")[0]
        self.request = self.record["request"]
        self.response = self.record["response"]

    def study(self):
        return AltarServiceHarness(ReplayTranslator([self.record])).research(self.request)

    def test_recorded_research_readmits_and_deduplicates_explicit_proposals(self):
        alias = deepcopy(self.response["learned_clauses"][0])
        alias.update(id="pull_stone_copy", label="把石头拉近")
        self.response["learned_clauses"].append(alias)
        result = self.study()
        self.assertEqual(result.quote, legacy.admit(self.response["recipe"]).quote)
        self.assertEqual(len(result.learned_clauses), 1)
        self.assertEqual(result.scopes[0]["selector"]["media"], ["rock"])
        self.assertEqual(len(result.presentation_hints), 1)

    def test_all_three_surface_forms_support_offline_research(self):
        for kind in ("CoGroup", "DirectedRel", "CausalChain"):
            with self.subTest(kind=kind):
                edge = {"kind": kind, "from": "intent", "to": "medium"}
                if kind == "CoGroup":
                    edge = {"kind": kind, "members": ["intent", "medium"]}
                self.request["surface_graph"]["edges"] = [edge]
                self.assertTrue(self.study().learned_clauses)

    def test_combat_never_calls_the_translator(self):
        translator = Mock(side_effect=AssertionError("research adapter was invoked during combat"))
        self.request["phase"] = "combat"
        self.rejects("RESEARCH_PHASE_REQUIRED", AltarServiceHarness(translator).research, self.request)
        translator.assert_not_called()

    def test_textual_rock_constraint_refuses_universal_or_widened_selector(self):
        self.request.pop("constraints")
        self.request["intent"] = "只吸引岩石。"
        for materials in ([], ["rock", "metal"], ["wood"]):
            with self.subTest(media=materials):
                self.response["scopes"][0]["selector"]["media"] = materials
                self.rejects("TRANSLATION_CONSTRAINT_VIOLATION", self.study)
        self.response["scopes"][0]["selector"]["media"] = ["rock"]
        self.assertEqual(self.study().scopes[0]["selector"]["media"], ["rock"])

        self.request["intent"] = "只吸引顽石，不碰金铁。"
        self.assertEqual(self.study().scopes[0]["selector"]["media"], ["rock"])
        self.request["intent"] = "只吸引岩石，不用重压。"
        self.rejects("TRANSLATION_CONSTRAINT_VIOLATION", self.study)

    def test_rejects_an_unscoped_side_effect_and_forbidden_mechanism(self):
        ops = self.response["recipe"]["Processes"]["nodes"][0]["active"]
        ops.append(deepcopy(ops[0]))
        self.rejects("TRANSLATION_CONSTRAINT_VIOLATION", self.study)
        ops.pop()
        self.request["intent"] = "只吸引岩石，不用重力。"
        self.rejects("TRANSLATION_CONSTRAINT_VIOLATION", self.study)

    def test_exclusion_only_constraint_and_unknown_restriction(self):
        self.request.pop("constraints")
        self.request["intent"] = "把东西拉过来，不碰金属。"
        self.response["scopes"][0]["selector"]["media"] = []
        self.rejects("TRANSLATION_CONSTRAINT_VIOLATION", self.study)
        self.response["scopes"][0]["selector"]["excluded_media"] = ["metal"]
        self.assertTrue(self.study().scopes)
        self.request["intent"] = "只吸引没有封蜡的石头。"
        translator = Mock()
        report = self.rejects("TRANSLATION_CONSTRAINT_VIOLATION",
                              AltarServiceHarness(translator).research, self.request)
        self.assertEqual(report["path"], "intent")
        translator.assert_not_called()

    def test_candidate_validations_reject_dropped_faces_and_side_effect_hints(self):
        recipe = self.response["recipe"]
        expression = recipe.pop("Expression")
        self.rejects("INVALID_STRUCTURE", self.study)
        recipe["Expression"] = expression
        self.response["presentation_hints"][0]["impulse"] = 999
        self.rejects("INVALID_CLAUSE", self.study)

    def test_restricted_projection_requires_explicit_existing_body_alias(self):
        self.request["intent"] = "只投射岩石。"
        self.request["constraints"] = {"only_media": ["rock"]}
        projection = read(DATA / "project_body.json")
        projection["scope"]["selector"]["media"] = ["rock"]
        self.response["recipe"] = projection["recipe"]
        self.response["learned_clauses"] = [projection]
        scoped = {"node": "work", "phase": "enter", "index": 1}
        self.response["scopes"][0]["act"] = [scoped]
        self.rejects("TRANSLATION_CONSTRAINT_VIOLATION", self.study)
        scoped["external_alias"] = "effect"
        self.assertEqual(self.study().scopes[0]["act"][0]["external_alias"], "effect")

    def test_independent_candidate_cannot_widen_player_scope(self):
        clause = self.response["learned_clauses"][0]
        clause["scope"]["selector"]["media"] = []
        clause["semantic_boundary"]["allowed_media"] = []
        self.rejects("TRANSLATION_CONSTRAINT_VIOLATION", self.study)
        clause["scope"]["selector"]["media"] = ["rock"]
        clause["proposal"]["origin"] = "RuneContributions"
        self.rejects("INVALID_CLAUSE", self.study)

    def test_replay_copies_records_and_refuses_unknown_requests(self):
        translator = ReplayTranslator([self.record])
        copy = translator(self.request)
        copy["scopes"].clear()
        self.assertTrue(translator(self.request)["scopes"])
        self.request["intent"] = "请把岩石拉过来。"
        self.rejects("REPLAY_MISSING", AltarServiceHarness(translator).research, self.request)


if __name__ == "__main__":
    unittest.main()
