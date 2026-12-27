# Where the packages differ (audit of 27 December 2026)

Measured against `CONVENTIONS.md`, `NAMING.md`, `INTERFACES.md` and against each other. File and line for every point: `parts/A.md` and `parts/B.md`, sections 2.1 to 2.7.
Cost: **S** hours, **M** one to three days, **L** a week or more. "Name" = a shipped public name changes. `NAMING.md` section 0 then asks for three steps: the new name beside the old one, one release later a warning, one release after that the removal; a renamed argument changes only at a major version. A change of *meaning* (origin, array order) always needs a new name.

## 1. What a user meets first

| # | Difference | Who notices | Proposal | Cost | Name? |
|---|---|---|---|---|---|
| 1 | Forgetting `set_dt`: flow runs with dt = 50, dem and voro raise, amr starts with 1e6 | everyone, wrong transient without a message | flow raises (scripts that relied on 50 stop: say so in the CHANGELOG); all give `dt` back | S | no |
| 2 | Nothing gives back `rho`, `mu`, `dt`, `time` in flow; dem and voro give `dt` | scripts, restarts | read-only properties | S | no (added) |
| 3 | `step`: dem and voro `step(n)`, flow `step()`, **amr `step(mom_iters, pres_iters)`** | anyone who uses two packages; amr `step(10)` does one step | `step(n=1)` everywhere (NAMING 1.5); amr's caps become setters, and the NAMING row that records `pres_iters` changes with them | S | amr yes (0.x) |
| 4 | Origin: corner of the domain in flow, dem; must be 0 in voro; **centre of the first cell in pnm** | anyone who passes a flow domain to pnm: half a cell | say it in pnm's README now; one meaning only under a new name | S / M | pnm yes |
| 5 | Field arrays: `(nx, ny, nz)` Fortran in flow; `zyx` in pnm; flat in geom `bake`, which dem no longer takes | chains flow to pnm, geom to dem | geom returns 3-D; pnm keeps `_zyx` (NAMING 1.7: a module never ships both orders) and shows the conversion | S | geom yes |
| 6 | Units: flow `get_u`, `get_p` physical, `get_field`, `set_field` internal; coupling `compute_forces`, `update_void_fraction` take index coordinates; one flow setter takes the slip length in cells, a second takes it in physical units under a name that says cells | drivers written by hand | physical units everywhere (Phase 4 of the units plan, not decided) | L | yes |

## 2. Parallel runs

| # | Difference | Proposal | Cost | Name? |
|---|---|---|---|---|
| 7 | Four ways to start: flow `mpi_block` + `Solver(*local)` + `init_mpi`; dem `init_mpi` + `enable_mpi_step` + **another stepper** `step_mpi`; amr and voro other classes; pnm other functions | one pattern: the same object and the same `step(n)`; the communicator is an argument. First step: dem `step()` after `init_mpi` either works or raises | first step S, whole L | yes |
| 8 | No package takes a communicator; it is always `MPI_COMM_WORLD`, so no ensembles in one job | optional `comm=` | M | no (added) |
| 9 | Refusal or silence: flow refuses by name what does not work in parallel; dem's sleeping and coupling's resolved driver go on without a message | refuse, or warn once | S | no |
| 10 | `rank()`, `size()` methods in flow; properties `rank`, `num_ranks` in voro; `size` in amr; only `rank` in dem | properties `rank`, `num_ranks` | S | yes |
| 11 | Rebalance: four names, three kinds of return value | after 7 | M | yes |
| 12 | `has_mpi` only in flow | add to dem, pnm, voro (amr always has MPI) | S | no |

## 3. Errors and messages

| # | Difference | Proposal | Cost |
|---|---|---|---|
| 13 | No written rule. A wrong array shape is RuntimeError in amr, pnm, voro and ValueError in geom, coupling; `set_dt` missing is RuntimeError in dem, ValueError in voro | rule in `STYLE.md`: a wrong value or shape is ValueError, a wrong type TypeError, a combination that is not supported RuntimeError; new code follows, old code when touched | S for the rule, M to apply |
| 14 | Messages: flow and amr print from C++ to stderr (a notebook does not show it), voro and dem's builder use Python warnings, pnm says nothing | one channel, Python `warnings`, by a small shared helper as voro has | M |
| 15 | Arguments that are ignored: amr setters after `set_solid`; flow `set_scalar_reactions(instance=)` is fixed on a branch | raise | S |

Checked and in order: **no environment variable changes a result**, in any package. core has five, three for the transport of messages and two for debugging; they are in no table.

## 4. Building and versions

| # | Difference | Proposal | Cost |
|---|---|---|---|
| 16 | The core that users get: 1.8.0 (flow), 1.7.0 (coupling), 1.3.0 (geom, amr, pnm, dem, voro); GitHub tests all of them against core main, and the check of the pin goes from a full build (voro) to nothing (amr, coupling) | one pin for a release of the family; one GitHub job per package that builds and tests with the pin | S |
| 17 | `-ffp-contract=off`: whole module in flow and amr, a part of pnm, not in dem, voro, geom, coupling, though core asks for it on arm and FMA machines. Effect not measured | measure once, then one rule | S |
| 18 | `PecletDeps.cmake` exists in seven versions in seven repositories; test options ON in core and morton, OFF elsewhere; MPI flags in two spellings (list and with spaces) | one file, copied by a script with a check in GitHub (asked for in QUALITY_PLAN C.3, not made yet) | M |
| 19 | dem's shape builder needs scikit-image and does not say so | declare an extra | S |
| 20 | Type stub and its test: missing in voro, morton, coupling | as in flow | S |

## 5. Files

| # | Difference | Proposal | Cost |
|---|---|---|---|
| 21 | VTK is written or read by core, dem, pnm, voro, amr and a script in flow, in ASCII or binary, on points or on cells. The files of dem cannot be read by pnm; dem's have wrong coordinates | first repair dem's; then one binary reader and writer (cells, origin at the corner, spacing). Its place must be chosen first: core's Python package is source only and needs MPI, so either a header compiled into each module, or `peclet.geom`, which has wheels | M |
| 22 | flow has no writer in its wheel, voro's is C++ only | comes with 21 | S |

## 6. `INTERFACES.md`

Of eight concepts one exists in the code (`Sdf`), and no solver uses it. Its sketches still use the old namespace `tpx`. The packages share by type (`BlockDecomposer`, `GridHalo`), and that works. Proposal: replace the document by a short list of the types that are shared, with their users.

## Order

First 1, 2, 7 (first step), 9, 15: no name changes, each removes a silent error. Then 13, 16, 19, 20, 21. The names (3, 4, 5, 6, 7, 10, 11) belong together in one 2.0, with what is already promised for it: removal of `peclet.core`, cell centers in cell units, `hydro_force_torque`, `enable_vof_momentum(rho_gas=)`, `predict_hierarchy`. Whether and when is a choice of the maintainer.
