# v0.5 deterministic clause compiler

Run from the repository root. The compiler uses the Python runtime and pinned dependency from `tools/magic_dsl_v0_3/requirements.txt`.

## Liquid sources and motion in AtomicStudio

The opt-in `0.5.flow.1` edition adds `FlowPort.HANDLE` only to fluid graphs.
Use `--flow --check` to check the eleven scoped exports. The original
`--check` still addresses the 29 older DAGs. One-off assemblies go to stdout
and never modify the fixtures. Every right-hand name must be a registered
clause. Keys on the left can be renamed.

```sh
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --study \
    channel=draw_liquid ceiling=keep_inside anchor=draw_near buoyancy=balance_weight
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --weather --study \
    intake=receive_fall ceiling=keep_inside anchor=align_inward buoyancy=balance_weight
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --outlet overhead --study \
    intake=scatter ceiling=keep_inside anchor=align_inward buoyancy=balance_weight
```

The [lab snapshot](../../game/data/magic_v0_5/flow/assemblies.json)
supplies the live addresses used at link time. The ledger checks the
principal, generation, lot, medium and role again at execution. See the
[contract and launch example](../../docs/v0.5/flow_contract.md) to load
the result with `--flow-study`. This edition only supports independent
sustained contributions on one controlled lot, with up to one source of pond water, incident liquid or authorized creation.

```python
from pathlib import Path
from tools.magic_dsl_v0_5 import (
    Body, ClauseLibrary, ClauseLinker, ClauseUse, LearnedClause, Locus,
    OutputRef, WorldAddress, WorldSnapshot,
)

library = ClauseLibrary()
for path in sorted(Path("game/data/magic_v0_5").glob("*.json")):
    library.register(LearnedClause.load(path))

here = Locus((0, 0, 0))
world = WorldSnapshot([Body("granite", 3, "rock", Locus((1, 0, 0)))])
cast = ClauseLinker(library).compose(
    [
        ClauseUse("get", "acquire_rock", {"anchor": here}),
        ClauseUse("hold", "sustain_hover", {"bodies": OutputRef("get", "bodies")}),
        ClauseUse("throw", "project_body", {
            "bodies": OutputRef("hold", "bodies"),
            "aim": Locus((0, 0, 8)),
        }, {"tracking": "follow", "target_media": "rock"}),
    ],
    world=world, actor="caster", mana_budget=100,
)
```

- A `WorldAddress("world", key, generation)` binds a controlled body. The
  `field` and `relation` namespaces can bind an active handle directly or
  explicitly expose its controlled bodies via the `members` view. A `Knot`
  pins a locus or a generation-specific address.
- `cast.admission_recipe` and `cast.quote` expose the six-face admission
  artifact and frozen tariff result. A scoped consumer must also interpret
  `cast.rules`, including original bindings, filtered targets, external
  aliases, and reserve obligations. A projection bridge binds its priced
  material declaration to live bodies. The world ledger owns freshness,
  control transfer, and actual spending at execution time.
- The frozen format uses one tariff scale and edition per cast. Raw CoGroups
  require altar study. Invoke the resulting registered clause by ID.

```sh
python3 -B -m unittest discover -s tools/magic_dsl_v0_5
PYTHONDONTWRITEBYTECODE=1 python3 -B -m unittest discover -s tests -p 'test_magic_v03.py'
```

## Godot DAG JSON

`exporter.export_dag(cast)` accepts the admitted result of `ClauseLinker.compose`.
The `magic_dag_v0_5` envelope uses JSON objects and arrays with stable key and
edge ordering. The five checked-in fixtures can be regenerated and checked
with these commands.

```sh
python3 -B -m tools.magic_dsl_v0_5.exporter
python3 -B -m tools.magic_dsl_v0_5.exporter --check
```

- `entry` lists process IDs. `nodes` retain ordered phase operations,
  contracts, joins, and any bounded repeat. Dependency edges carry
  `from`, `to`, `event`, `when`, and `handoff`. Same-source edges with
  the same event and guard dispatch together. A null destination
  represents a terminal route.
- `ports` identifies each rule's processes, typed ports, and completion
  event. A `port_binding` edge specifies the value source and receiving
  rule, process, and port. A published output uses the named input or
  the filtered result of that input, as specified by the output.
- Each rule defines `scope.filter`, `scope.act`, and `scope.collateral`.
  Apply the filter before running the addressed operation. An Act's
  `external_alias` instructs the runner to bind an existing handle and
  release only the local binding on close. Collateral follows physical
  transfer and adds no direct targets.
- Resolve `world_handle` and `knot` bindings against the live ledger.
  Generations are decimal strings to preserve identity through Godot's
  JSON number parsing. A Knot has a name and the pin checked by the
  linker. A moving position is still a live reference, and the
  `aim_binding` phase determines when to read it.
- `budget` carries the frozen tariff quote, physics and rendering limits,
  minimum starting mana, and external reserve obligations. Recheck
  live control and resources when consuming the graph. The fixture world
  uses principal `adventurer`, rock `courtyard_granite` (generation 3),
  aim object `courtyard_aim` (generation 1), and active relation
  `courtyard_suspension` (generation 5), as defined in `fixture_casts()`.

## Corpus validation and altar replay

The language fixtures contain the 38 historical topics retold in dignified Chinese
and nine authored attraction tiers indexed `A01`–`A09`, backed by a two-tier
Meaning-Scope lexicon (`30` base + `22` derived lexemes; see
[lexicon_and_corpus_v1.md](../../docs/v0.5/lexicon_and_corpus_v1.md)). The
validator checks coverage, Meaning-Scope structure, `derived_from` lineage,
relationship examples, and counterfactuals. Fluency and fidelity to the intended
scene remain editorial judgments.

```sh
python3 -B -m tools.magic_dsl_v0_5.corpus_validator
python3 -B -m tools.magic_dsl_v0_5.altar_service_harness
```

`AltarServiceHarness.research(request)` admits only the `research` phase.
A request has Chinese `intent`, a `surface_graph`, and optional explicit
`constraints` using material and mechanism allowlists and exclusions.
Pass precise restrictions through those structured fields. The harness
also recognizes standalone restriction phrases such as `只吸引岩石`,
`不碰金属`, and `不用重力`. A recognized cue with unresolved wording is
refused before the translator is called.

The translator response contains the full six-face `recipe`, an explicit
`scopes` array mapping selectors to delivered operations, independent
`learned_clauses`, and text-only `presentation_hints`. Admission checks
scope against the player restrictions and registers explicit proposals
through canonical deduplication. Replay matches the recorded request
and returns a fresh response copy without contacting a service.
