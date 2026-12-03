from copy import deepcopy
from pathlib import Path
import unittest
from unittest.mock import patch

from tools.magic_dsl_v0_3.schema import DATA, read

from tools.magic_dsl_v0_5 import (
    Body, ClauseLibrary, ClauseLinker, ClauseUse, Constraints, Diagnostic, Knot, LearnedClause,
    LiveHandle, Locus, OutputRef, PortType, WorldAddress, WorldSnapshot,
)
from tools.magic_dsl_v0_5 import legacy

FIXTURES = DATA.parent / "magic_v0_5"
ORIGIN = Locus((0, 0, 0))
AIM = Locus((0, 0, 8))
ROCK = WorldAddress("world", "granite", 3)
RING = WorldAddress("relation", "suspension", 5, "members")
FIELD = WorldAddress("field", "suspended", 4, "members")


class CompilerTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.clauses = {path.stem: LearnedClause.load(path) for path in FIXTURES.glob("*.json")}

    def setUp(self):
        self.library = ClauseLibrary()
        for clause in self.clauses.values():
            self.library.register(clause)
        self.linker = ClauseLinker(self.library)
        self.bodies = (
            Body("granite", 3, "rock", Locus((1, 0, 0)), controller="mage"),
            Body("slate", 1, "rock", Locus((8, 0, 0)), controller="mage"),
            Body("iron", 1, "metal", ORIGIN, controller="mage"),
            Body("fence", 1, "wood", ORIGIN, controller="mage"),
            Body("guard", 1, "actor", ORIGIN, controller="mage"),
            Body("stale", 1, "rock", ORIGIN, live=False),
            Body("rival_stone", 1, "rock", ORIGIN, controller="rival"),
        )

    def world(self, *, budget=7, relation_generation=5, relation_active=True, signature="mechanical"):
        handles = {
            ("relation", "suspension"): LiveHandle(
                PortType.RELATION, relation_generation, "mage", (ROCK,),
                active=relation_active, signature=signature),
            ("field", "suspended"): LiveHandle(
                PortType.FIELD, 4, "mage", (ROCK,), position=ORIGIN, signature="gravity"),
            ("reserve", "bank"): LiveHandle(PortType.RESERVE, 2, "mage", available=budget),
            ("body_set", "mixed"): LiveHandle(
                PortType.BODY_SET, 1, "mage",
                (ROCK, *(WorldAddress("world", name, 1) for name in ("iron", "fence", "guard")))),
        }
        knots = {
            "anchor": Knot(ORIGIN),
            "hung_stone": Knot(RING),
            "aim": Knot(WorldAddress("world", "slate", 1, "position")),
        }
        return WorldSnapshot(self.bodies, handles, knots)

    def compile(self, *uses, world=None, **kwargs):
        kwargs.setdefault("mana_budget", 100)
        return self.linker.compose(uses, world=world or self.world(), actor="mage", **kwargs)

    def rejects(self, code, fn, *args, **kwargs):
        with self.assertRaises(Diagnostic) as raised:
            fn(*args, **kwargs)
        self.assertEqual(raised.exception.report["code"], code)
        return raised.exception.report

    @staticmethod
    def acquire(anchor=ORIGIN):
        return ClauseUse("get", "acquire_rock", {"anchor": anchor})

    @staticmethod
    def hover(target=ROCK, key="hold", clause="sustain_hover", **inputs):
        return ClauseUse(key, clause, {"bodies": target, **inputs})

    @staticmethod
    def project(target=ROCK, aim=AIM, modifiers=None):
        return ClauseUse("throw", "project_body", {"bodies": target, "aim": aim}, modifiers)

    def test_explicit_proposal_and_independence(self):
        for clause in self.clauses.values():
            self.assertEqual(clause.data["proposal"]["origin"], "explicit_altar_proposal")
            self.assertEqual(len(clause.normalization_hash), 64)
        original = self.clauses["project_body"].data
        forged = deepcopy(original)
        forged["proposal"]["origin"] = "RuneContributions"
        self.rejects("INVALID_CLAUSE", LearnedClause.from_dict, forged)
        missing_aim = deepcopy(original)
        del missing_aim["execution_boundary"]["inputs"]["aim"]
        self.rejects("INVALID_CLAUSE", LearnedClause.from_dict, missing_aim)
        unpaid = deepcopy(original)
        unpaid["execution_boundary"]["reserves"]["implicit"] = {"minimum": 1, "spend": 1}
        self.rejects("INVALID_CLAUSE", LearnedClause.from_dict, unpaid)
        undocumented_act = deepcopy(original)
        undocumented_act["scope"]["act"] = []
        self.rejects("INVALID_CLAUSE", LearnedClause.from_dict, undocumented_act)
        invalid_graph = deepcopy(original)
        invalid_graph["recipe"]["Processes"]["nodes"][0]["enter"].pop(0)
        self.rejects("INVALID_RECIPE", LearnedClause.from_dict, invalid_graph)

    def test_three_core_laws_causally_link_without_reselecting(self):
        get = self.acquire(WorldAddress("knot", "anchor"))
        hold = self.hover(OutputRef("get", "bodies"))
        throw = self.project(OutputRef("hold", "bodies"), WorldAddress("knot", "aim"),
                             {"tracking": "follow", "target_media": "rock"})
        cast = self.compile(throw, hold, get)
        again = self.compile(get, hold, throw)
        self.assertEqual((cast.admission_recipe, cast.rules, cast.quote), (again.admission_recipe, again.rules, again.quote))
        self.assertEqual([rule.key for rule in cast.rules], ["get", "hold", "throw"])
        self.assertTrue(all([body.key for body in rule.selected.bodies] == ["granite"] for rule in cast.rules))
        self.assertEqual(cast.rules[-1].act[0].aim_binding, "live")
        self.assertIsNotNone(cast.rules[-1].act[0].external_alias)
        self.assertEqual(cast.rules[-1].collateral, "physical_transfer")
        nodes = cast.admission_recipe["Processes"]["nodes"]
        self.assertEqual([row["on"][0]["to"] for row in nodes],
                         [[nodes[1]["id"]], [nodes[2]["id"]], []])
        self.assertEqual(cast.admission_recipe["Processes"]["entry"], [nodes[0]["id"]])

    def test_missing_upstream_handle_blocks_projection(self):
        self.rejects("UNBOUND_PORT", self.compile,
                     ClauseUse("throw", "project_body", {"aim": AIM}))
        self.rejects("UNBOUND_PORT", self.compile, self.project(OutputRef("absent", "bodies")))
        self.rejects("UNBOUND_PORT", self.compile, self.acquire(), self.project(OutputRef("get", "wrong")))
        self.rejects("PORT_TYPE_MISMATCH", self.compile, self.project(ORIGIN))

    def test_unstudied_cogroup_requires_altar_study(self):
        report = self.rejects("ALTAR_STUDY_REQUIRED", self.compile, self.acquire(), self.project(),
                              co_groups=(("acquire_rock", "project_body"),))
        self.assertEqual(report["path"], "CoGroup")
        self.assertIn("altar study", report["message"])

    def test_rock_only_selector_excludes_metal_wood_actor_and_ignores_collateral(self):
        cast = self.compile(self.acquire(), constraints=Constraints(only_media=frozenset({"rock"})))
        self.assertEqual([body.key for body in cast.rules[0].selected.bodies], ["granite"])
        mixed = WorldAddress("body_set", "mixed", 1)
        projected = self.compile(self.project(mixed, modifiers={"target_media": "rock"}))
        self.assertEqual([body.medium for body in projected.rules[0].selected.bodies], ["rock"])
        for name in ("iron", "fence", "guard"):
            with self.subTest(name=name):
                self.rejects("EMPTY_SELECTION", self.compile, self.project(WorldAddress("world", name, 1)),
                             constraints=Constraints(only_media=frozenset({"rock"})))
        self.rejects("SEMANTIC_CONFLICT", self.compile, self.acquire(),
                     constraints=Constraints(only_media=frozenset({"metal"})))
        self.rejects("SEMANTIC_CONFLICT", self.compile, self.acquire(),
                     constraints=Constraints(excluded_mechanisms=frozenset({"gravity"})))

    def test_causal_selector_needs_guaranteed_compatibility(self):
        self.rejects("SELECTOR_MISMATCH", self.compile, self.hover(),
                     self.project(OutputRef("hold", "bodies"), modifiers={"target_media": "rock"}))
        narrowed = ClauseUse("hold", "sustain_hover", {"bodies": ROCK}, {"target_media": "rock"})
        cast = self.compile(narrowed, self.project(OutputRef("hold", "bodies"),
                                                   modifiers={"target_media": "rock"}))
        self.assertEqual(cast.rules[1].selected.bodies[0].key, "granite")

    def test_live_world_relation_field_and_knots_relay_existing_bodies(self):
        for ref in (ROCK, RING, FIELD, WorldAddress("knot", "hung_stone")):
            with self.subTest(ref=ref):
                cast = self.compile(self.project(ref))
                self.assertEqual(cast.rules[0].selected.bodies[0].key, "granite")
                self.assertEqual(cast.rules[0].selected.bodies[0].generation, 3)
        self.rejects("STALE_HANDLE", self.compile, self.project(WorldAddress("knot", "hung_stone")),
                     world=self.world(relation_generation=6))
        self.rejects("STALE_HANDLE", self.compile, self.project(RING),
                     world=self.world(relation_active=False))
        self.rejects("CONTROL_REQUIRED", self.compile,
                     self.project(WorldAddress("world", "rival_stone", 1)))

    def test_direct_typed_interventions_validate_the_handle_signature(self):
        field = self.clauses["sustain_hover"].data
        field["id"] = "field_relay"
        field_exe = field["execution_boundary"]
        field_exe["inputs"]["bodies"]["type"] = "FieldHandle"
        field_exe["outputs"]["bodies"]["type"] = "FieldHandle"
        field_exe["modifier_slots"] = {}
        self.library.register(field)
        cast = self.compile(self.hover(WorldAddress("field", "suspended", 4), clause="field_relay"))
        self.assertEqual(cast.rules[0].selected.type, PortType.FIELD)
        self.assertIsNotNone(cast.rules[0].act[0].external_alias)

        contact = deepcopy(field)
        contact["id"] = "contact_relay"
        contact["semantic_boundary"]["allowed_mechanisms"] = ["contact"]
        contact["recipe"] = read(DATA / "recipes/bear_load.json")
        contact_exe = contact["execution_boundary"]
        contact_exe["inputs"]["bodies"]["type"] = "RelationHandle"
        contact_exe["outputs"]["bodies"]["type"] = "RelationHandle"
        contact_exe["completion"]["event"] = "release"
        self.library.register(contact)
        ref = WorldAddress("relation", "suspension", 5)
        relay = self.hover(ref, clause="contact_relay")
        cast = self.compile(relay)
        self.assertEqual(cast.rules[0].selected.type, PortType.RELATION)
        self.assertEqual([role for role, _ in cast.rules[0].act[0].alias_endpoints], ["from", "to"])
        self.rejects("HANDLE_SIGNATURE_MISMATCH", self.compile, relay,
                     world=self.world(signature="optical"))

    def test_mana_and_external_reserve_depletion_reject_cleanly(self):
        self.rejects("OVER_BUDGET", self.compile, self.project(), mana_budget=0)
        guarded = self.clauses["sustain_hover"].data
        guarded["id"] = "reserve_hover"
        exe = guarded["execution_boundary"]
        exe["inputs"]["reserve"] = {"type": "ReserveHandle"}
        exe["reserves"]["reserve"] = {"minimum": 4, "spend": 4}
        self.library.register(guarded)
        address = WorldAddress("reserve", "bank", 2)
        hold = self.hover(clause="reserve_hover", reserve=address)
        cast = self.compile(hold)
        self.assertEqual(cast.rules[0].reserves[0].address, address)
        self.assertEqual(cast.rules[0].reserves[0].spend, 4)
        self.rejects("RESERVE_DEPLETED", self.compile, hold, world=self.world(budget=0))
        again = self.hover(OutputRef("hold", "bodies"), key="second",
                           clause="reserve_hover", reserve=address)
        self.rejects("RESERVE_DEPLETED", self.compile, hold, again)
        self.assertEqual(len(self.compile(hold, again, world=self.world(budget=8)).rules), 2)

    def test_functional_dedup_ignores_provenance_layout_and_local_ids(self):
        original = self.clauses["acquire_rock"].data
        alias = deepcopy(original)
        alias["id"] = "stone_pull"
        alias["label"] = "牵引石块"
        alias["proposal"]["study"] = "independent_replication"
        alias["recipe"]["name"] = "other presentation"
        mapping = {"nature": "local_concept", "effect": "local_field",
                   "supply": "local_contract", "work": "local_process"}
        alias["recipe"] = legacy.rename(alias["recipe"], mapping.__getitem__)
        alias["scope"]["act"][0]["node"] = "local_process"
        alias["scope"]["selector"]["radius_m"] = 3.0
        alias["execution_boundary"]["entry"] = "local_process"
        alias["execution_boundary"]["completion"]["node"] = "local_process"
        alias["semantic_boundary"]["contexts"].reverse()
        self.assertIs(self.library.register(alias), self.library["acquire_rock"])
        self.assertEqual(len(self.library), 3)
        alias["scope"]["selector"]["radius_m"] = 2
        self.rejects("CLAUSE_ID_CONFLICT", self.library.register, alias)

    def test_full_readmission_runs_exact_nonlinear_tariff_without_tax(self):
        hold = self.hover()
        throw = self.project(WorldAddress("world", "slate", 1))
        single_hold = self.compile(hold)
        single_throw = self.compile(throw)
        with patch.object(legacy.admission, "price", wraps=legacy.admission.price) as price:
            cast = self.compile(hold, throw)
        price.assert_called_once()
        rated = legacy.admission.price(cast.admission_recipe)
        self.assertEqual(cast.quote, rated)
        self.assertEqual(cast.budgets["mana"], rated)
        single_total = single_hold.quote["max_paid_mana"] + single_throw.quote["max_paid_mana"]
        self.assertGreater(rated["max_paid_mana"], single_total)
        self.assertNotAlmostEqual(rated["max_paid_mana"], single_total * 1.10)
        self.assertEqual(self.compile(hold, throw, mana_budget=rated["max_paid_mana"]).quote, rated)
        self.rejects("OVER_BUDGET", self.compile, hold, throw, mana_budget=rated["max_paid_mana"] - .001)

    def test_parallel_disjointness_and_global_schedule_gate(self):
        self.rejects("PARALLEL_HANDLE_CONFLICT", self.compile, self.hover(), self.project())
        exclusive = self.clauses["sustain_hover"].data
        exclusive["id"] = "focused"
        exclusive["recipe"]["Contracts"][0]["focus"] = "exclusive"
        self.library.register(exclusive)
        a = self.hover(clause="focused")
        b = self.hover(WorldAddress("world", "slate", 1), key="other", clause="focused")
        report = self.rejects("INVALID_RECIPE", self.compile, a, b)
        self.assertTrue(report["path"].startswith("composed."))

    def test_rejects_cycles_and_unadvertised_modifiers(self):
        self.rejects("UNBOUNDED_GRAPH", self.compile, self.hover(OutputRef("throw", "bodies")),
                     self.project(OutputRef("hold", "bodies")))
        self.rejects("INVALID_MODIFIER", self.compile, self.project(modifiers={"unknown": "follow"}))
        self.rejects("INVALID_MODIFIER", self.compile, self.project(modifiers={"target_media": "wood"}))

    def test_context_threshold_and_execution_conflicts_are_enforced(self):
        expensive = self.clauses["sustain_hover"].data
        expensive["id"] = "precombat_hover"
        expensive["semantic_boundary"]["contexts"] = ["precombat"]
        expensive["execution_boundary"]["minimum_mana"] = 75
        expensive["execution_boundary"]["conflicts"] = ["project_body"]
        self.library.register(expensive)
        hold = self.hover(clause="precombat_hover")
        self.rejects("SEMANTIC_CONFLICT", self.compile, hold)
        self.rejects("OVER_BUDGET", self.compile, hold, context="precombat", mana_budget=74)
        self.assertLess(self.compile(hold, context="precombat").quote["max_paid_mana"], 75)
        self.rejects("CLAUSE_CONFLICT", self.compile, hold,
                     self.project(WorldAddress("world", "slate", 1)), context="precombat")

    def test_does_not_mutate_authored_clause_or_expose_mutable_price(self):
        recipe = self.clauses["project_body"].data["recipe"]
        cast = self.compile(self.project(modifiers={"tracking": "follow"}))
        self.assertEqual(self.clauses["project_body"].data["recipe"], recipe)
        self.assertEqual(self.compile(self.project()).rules[0].act[0].aim_binding, "enter")
        payload = cast.admission_recipe
        payload["Subjects"].clear()
        self.assertTrue(cast.admission_recipe["Subjects"])
        quote = cast.quote
        quote["max_paid_mana"] = 0
        self.assertGreater(cast.quote["max_paid_mana"], 0)


if __name__ == "__main__":
    unittest.main()
