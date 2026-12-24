# v0.5 deterministic clause compiler

Run from the repository root. The compiler uses the Python runtime and pinned dependency from `tools/magic_dsl_v0_3/requirements.txt`.

## Mechanical contributions

Use `python3 -m tools.magic_dsl_v0_5.exporter --motion --check` to check the [mechanical studies](../../game/data/magic_v0_5/motion/assemblies.json). The [contract and working example](../../docs/v0.5/flow_contract.md#motion) cover the shared flow linker, ordinary bodies, material handles, the optional `@pivot` binding and how to load an independent study in Godot.

## Local flow and independent anchors

The [liquid motion example](../../docs/v0.5/flow_contract.md#flow-motion) rebuilds a curved stream with custom occurrence names. Use `--aim eddy=pivot` with `--study` to move just the axial `swirl` influence to an independent locus. The clause must expose a compatible `aim` input. Supply, material rights, heat ports and pricing remain subject to full admission. [Studio observations and limitations](../../docs/art_assets/evidence/liquid_motion/README.md) cover desks 81–88.

## Material processes in Atomic Studio

`0.5.flow.2` adds bounded process contracts to existing learned material operations. Use
[the process reference](../../docs/v0.5/material_processes.md) and
[source assemblies](../../game/data/magic_v0_5/flow/sequences.json).
Each occurrence on the left of `=` must appear exactly once in the process map.
References use these local names. The linker resolves them before full admission.
This example works on desk 49 with a shallow water stock.

```sh
work=$(mktemp -d)
printf '%s\n' '{"freeze":{"duration_s":2.65,"frame":"front","speed_m_s":1.22,"gain":0.25,"rise_s":0.08}}' > "$work/processes.json"
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --processes "$work/processes.json" \
  --study freeze=chill_at > "$work/custom.json"
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- \
  --desk 49 --flow-study "$work/custom.json"
```

The study needs an existing matching domain and the engine needs a current
[quadrature build](../../game/world_law/capabilities/quadrature/build.sh).
`--weather` binds an existing incident stream. `--outlet` requests a permitted creation outlet.
An omitted process map retains the previous scoped edition. A malformed one is rejected.

## Heat at an interface

On an `exchange_heat` occurrence, `via` defaults to `volume`. The four boundary modes
`surface`, `bed`, `phase` and `contact` require `0 < flux_w_m2 <= 500000000`.
They restrict the original paid power. The active `contact` mode requires a spherical
scope, a live `impact` frame and a `while` contact condition. Desk 68 supplies
the rolling visitor. Desks 69, 70, 79 and 80 use the same graph with different
physical inputs. A body with its own temperature can exchange heat without a graph.
See the [interface contract](../../docs/v0.5/thermal_interfaces.md).

```sh
work=$(mktemp -d)
printf '%s\n' '{"touch":{"duration_s":6,"frame":"impact","when":{"mode":"while","fact":"contact"},"via":"contact","flux_w_m2":405000000,"gain":0.19}}' > "$work/processes.json"
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --processes "$work/processes.json" \
  --study touch=chill_at > "$work/custom.json"
"$GODOT" --path game res://art_lab/atomic_studio/hydric/PhaseFrontStudio.tscn -- \
  --desk 68 --flow-study "$work/custom.json"
```

## Liquid sources, motion and thermal exchange in AtomicStudio

The opt-in `0.5.flow.1` edition adds `FlowPort.HANDLE` only to fluid graphs.
Use `--flow --check` to check the scoped exports in `flow/assemblies.json` and `flow/sequences.json`. The original
`--check` still addresses the 29 older DAGs. One-off assemblies go to stdout
and never modify the fixtures. Every right-hand name must be a registered
clause. Keys on the left can be renamed.

```sh
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --study \
    channel=draw_liquid ceiling=keep_inside anchor=draw_near buoyancy=balance_weight
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --study \
    shove=push_liquid arc=orbit_liquid extract=chill_region
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --weather --study \
    intake=receive_fall ceiling=keep_inside anchor=align_inward buoyancy=balance_weight
python3 -B -m tools.magic_dsl_v0_5.exporter --flow --outlet overhead --study \
    intake=scatter ceiling=keep_inside anchor=align_inward buoyancy=balance_weight
```

The second example uses an existing lot with no inlet. In [PhaseFrontStudio](../../game/README.md#固液相界检视台),
desk 1 opens with that water on the bed. An explicit draw still uses an
upstream reservoir. `push_liquid` applies `accelerate` with a `tapered`
spatial distribution. The same force and acceleration ceilings apply.

For [surface supply and phase changes](../../docs/v0.5/flow_contract.md#已有表面与定向供料),
`draw_surface` requires draw rights, a receiving locus, an existing solid
and a heat sink. `supply_surface:surface=attached` needs creation rights
and the same contact check. `draw_section` and `release_section` feed
liquid through the same section profiles. The receiving surface confers
no supply rights. A study requiring contact waits in an empty domain.
`bias_growth` can independently influence new formation in a local region.
Its absence leaves ordinary surface accretion and in-place freezing available.
The fine domain rejects legacy `front` descriptions. Use the original
coarse fluid bench for those studies.

`extract_heat` and `supply_heat` sample the live region on each step.
`cool_share` and `warm_share` select existing material on first activation.
Each takes a controlled lot and a separate thermal locus. Phase changes and
load-bearing contacts are resolved by the world. See the [phase handoff](../../docs/art_assets/v2/matter_phase.md).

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
