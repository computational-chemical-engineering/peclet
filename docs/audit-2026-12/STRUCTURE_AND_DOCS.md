# Structure and documents (audit of 27 December 2026)

Evidence with file and line: `parts/A.md` and `parts/B.md`, section 3.

## 1. Is the division into packages right?

Mostly yes. Each package has one subject, dependencies point downward, and the split of geom and amr out of core is finished. No package should be merged or split now. What is off:

| What | Where | Proposal |
|---|---|---|
| Shared code that nobody uses: `domain.hpp`, `geom/vti_io.hpp`, `geom/grid_sdf.hpp`, `halo/particle_migrator_view.hpp`, `decomp/gather_by_global_id.hpp`, `decomp/morton_indexer.hpp` | core | use `vti_io` (see UNIFORMITY 21); mark the others "no user" in core's list of headers; remove at the next major version if still so |
| The same shapes twice: `geom/sdf.hpp` and `geom/primitives.hpp` | core | keep `primitives.hpp`; amr's Python module uses the other and moves first |
| VTK in five packages, argument checks in seven | all | VTK in core; the checks may stay (small, and each names its own arguments) |
| `state_hash.py`, `PinMpiexec.cmake`, `test_util.hpp`, `PecletDeps.cmake` copied and drifting | all | one source and a copy script with a check |
| A test oracle of 957 lines in the public headers, two headers without a user (`scalar_transport.hpp`, `barnes_hut.hpp`) | amr | move the oracle to the tests; keep or remove the rest |
| Every rank holds the whole grid and passes it on at each step (8.6 GB per rank at 1024^3) | coupling | state the limit now; remove it before large fluidized beds |
| `ARCHITECTURE.md` describes a core module `ibm` that is called `scheme`, omits geom, and calls resolved coupling distributed | umbrella | correct |

## 2. A new user

There is a good front page and a gallery; each package has a README. What is missing is the step between them: **no package shows a first result from start to end, with units, a check and the next page to read.** coupling has no short example; geom's cannot be run; pnm does not say which of its two methods to choose;
dem's parallel example shows a scheme that was given up; flow's README offers `SteadyStokes`, which the released wheel does not contain.

## 3. An agent with an empty context

`CLAUDE.md` works well as a list of rules, and the decision register prevents old choices from being undone. Four things cost time or lead to errors:

1. **No current plan and no single place for open work.** `ROADMAP.md` called itself historical; open items stand in the `CLAUDE.md` files, three roadmaps (umbrella, amr, morton), several STATE files, the register and the gallery's list of issues.
2. **What was really tested is not written anywhere:** the last GPU pass per package, and the tests that GitHub never runs.
3. **geom and coupling have no `CLAUDE.md`.** flow's is 565 lines (46 kB), read in full before the first edit.
4. **Numbers typed by hand go stale:** test counts are wrong in core, amr, flow, pnm, dem and voro.

Stale or contradicting documents, to correct or to move to `archive/` (listed per package in the parts): first those that mislead: `help(peclet.flow)` says single-rank; `CORE_BOUNDARY.md` says nothing is implemented; morton's roadmap describes the time before 1.0; dem `README.md` says friction is weak (fixed); 31 of flow's notes are missing from
its index; pnm's documents do not mention the Morse route, which is most of its code; two links in coupling's README are dead.

## 4. The smallest set of changes that helps most

| # | Change | For whom | Cost (agent-hours, rough) |
|---|---|---|---|
| 1 | The new `ROADMAP.md`, two screens, as the one place for order and status; every other list points to it | all | in this work |
| 2 | `docs/VERIFIED.md`: per package the last commit that passed on host, CUDA, HIP and on GitHub, with counts, **written by a script** after a test run; hand-typed counts are removed | agents, releases | 4 to 6 |
| 3 | `CLAUDE.md` for geom and coupling, at most 100 lines each: what it is, how to build and test, what not to do | agents | 2 to 3 |
| 4 | Correct the documents that mislead (list above) | users, agents | 4 to 6 |
| 5 | flow's `CLAUDE.md` to at most 250 lines: rules and traps stay, reference moves to `doc/`, and `doc/README.md` lists every note | agents | 3 to 4 |
| 6 | One page "first result" per package, each run by a test | new users | 8 to 12 |
| 7 | One paragraph in `STYLE.md` on errors and messages | agents | 1 |

Not proposed: a new documentation system, merging the repositories, or rewriting the registers. They work.
