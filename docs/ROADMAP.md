# Roadmap

The one place for the order of work. Position of 27 December 2026; evidence in [audit-2026-12](audit-2026-12/CAPABILITIES.md). Settled choices are in the [decision register](DECISIONS.md); a roadmap item never overrules one.
Hours are rough estimates of agent work, without waiting for tests. "Decision" = the maintainer still decides before the item starts or lands; the order below was decided on 27 December 2026. "Done when" is the proposed test that closes the item.

## Where the suite stands

**Done.** One block decomposition and ghost exchange for all packages that run in parallel; load balancing in flow, dem, amr and coupling. flow: cut-cell flow on staggered and collocated grids, two-phase flow with wetting and phase change, scalars with conjugate solids, 32 GPUs at 64 % weak efficiency. dem: impulse and Hertz solvers, tested on up to 8 ranks.
voro: tessellation and flow on GPUs. pnm: two ways to extract a network, with flow on it. amr: distributed cut-cell flow in periodic boxes. coupling: gas with unresolved particles, tested on 4 ranks. Wheels for processors and CUDA (flow, dem, voro, pnm).

**In work.** flow: force on touching bodies; reacting pellets; time-step limit of 3-D two-phase flow; a new coarse operator for the velocity multigrid. dem: contact point; speed threshold for contacts with several points. amr: momentum balance between coarse and fine cells. voro: two phases on a moving grid, GPU repairs. pnm: laws for pore junctions learned from flow data.

**Gaps.** (1) Some results can be wrong without a message. (2) No record of what passed on a GPU; nothing has run on AMD. (3) The released versions are two to three months behind, with faults that main has repaired. (4) No complete restart. (5) amr only in periodic boxes. (6) No energy equation with reaction or variable density; no heat in coupling, amr or voro.
(7) Every package starts a parallel run in its own way.

## Phase 1. Results that can be trusted (January 2027)

| # | Item | Gain | Hours; machine | Needs | Done when |
|---|---|---|---|---|---|
| 1.1 | Land what is ready: force on touching bodies, contact point (dem), reacting pellets with the rebalance repair | correct forces in beds; conversion in pellets | 6; GPU 3 h | decision | on main, tests repeated |
| 1.2 | **Silent errors.** dem: file coordinates, radii of mixtures, threshold for several contact points, `step()` on several ranks. flow: drag in cut cells, a run without `set_dt`, traction on moving bodies. coupling: resolved driver on several ranks. amr: `set_dt`. pnm: origin in the README | no wrong numbers without a message | 25 to 35; GPU 4 h | started; a decision per package before landing | each has a test that fails today |
| 1.3 | **What was tested**: `VERIFIED.md`, written by a script, per package and backend; one full CUDA run of all nine; a test of MPI from GPU to GPU | everyone knows what works | 8 to 10; GPU 1 day | umbrella's pointer to pnm repaired | the file is made from logs |
| 1.4 | Missing GitHub tests: coupling on several ranks, a physics test of the resolved driver, morton with Kokkos, np 3, one build and test with the core that users get | faults found by a machine | 8 to 12 | - | green; what still never runs is in 1.3 |
| 1.5 | Solvers that stop wrongly: velocity multigrid stops early; pressure solves at their cap in one dense bed | large time steps you can rely on | 6 to 10; 4 cores | decision | the 8 known cases converge or warn; the cause of the second is written down |
| 1.6 | **Velocity multigrid with the true walls on every grid level** (planned): an option beside the present solver. A model of the method that reproduces the released solver on 187 cases reduces the error at least tenfold per cycle in 64 cases, up to very large time steps; the released solver does so by 6 % at worst, and diverges in one | fast implicit steps at large time steps, also in beds | 30 to 45; GPU 1 to 2 days | design note; a new decision for two parts that the register rejects (residual scaling, mask); a guard for a coarsest grid without solid | the 64 cases in flow itself: rate at most 0.15, same solution as the present solver; on GPU and 1, 2, 4 ranks |
| 1.7 | Two CUDA faults of voro: cells of capacity 128/256, abort of the mesh optimiser | the same answer on both backends | 8 to 15; GPU | - | state hashes complete on CUDA |
| 1.8 | **Release of the whole family** with this, about the end of January | users get it | 10 to 15; GPU 1 day | 1.1 to 1.4, decision; does not wait for 1.6 | wheels tested on a clean machine; one core version |

## Phase 2. Easier to use, for people and for agents (January to February)

| # | Item | Gain | Hours | Needs | Done when |
|---|---|---|---|---|---|
| 2.1 | `CLAUDE.md` for geom and coupling; flow's to 250 lines; misleading documents corrected; a rule for errors and messages | an agent starts right | 10 to 14 | - | a fresh agent builds, tests and changes each package from its files alone |
| 2.2 | One reader and writer for VTK, used by all | files pass between packages | 10 to 15 | 1.2; choose its place | pnm finds the same pores from dem's file as from dem's arrays |
| 2.3 | dem: contact and wall forces, contacts, particle numbers in Python | stress, wall load, own analysis | 8 to 12 | - | wall forces carry the weight of a bed at rest, on 1 and 4 ranks |
| 2.4 | Complete restart: dem, then flow | long runs on clusters | 15 to 25 | 2.3 | 2n steps = n, save, load, n, to the last digit on one thread |
| 2.5 | A "first result" page per package, run by a test | new users | 8 to 12 | 1.8 | pages run in GitHub |

## Phase 3. New capabilities (from February)

Order: close contacts first (3.1), amr beside it (3.4), heat after the reacting pellets have landed (3.2). The others follow, or run beside these when someone needs them.

| # | Item | Gain | Cost | Needs | Done when |
|---|---|---|---|---|---|
| 3.1 | **Close contacts in dense beds**: finer cells in the gap, or a lubrication term | drag and transfer above a solid fraction of 0.3 | 1 to 2 months | design | drag in a random bed at 0.45 changes less than 1 % between two grids |
| 3.2 | **Heat**: energy with reaction, then variable density, then several species | reactors, drying | design 10 h; build 1 to 2 months | 1.1 | exact solutions; a non-isothermal pellet against a reference |
| 3.3 | Contact between two conducting or reacting pellets | heat through beds | 20 to 40 h | 1.1 | two spheres against a resolved solution |
| 3.4 | amr: momentum balance; inflow, outflow, walls, pressure drop; force on a solid; restart | first real use of amr | 50 to 75 h | - | a sphere in a channel, against flow |
| 3.5 | Resolved gas-solid flow: other shapes than spheres | rings and cylinders in motion | 2 to 4 weeks | 1.4 | a settling cylinder |
| 3.6 | The same on several ranks | larger systems | not estimated | 1.4 | same result on 1 and 4 ranks |
| 3.7 | Unresolved gas-solid flow: compare filter, kernels and a diffusion equation for the void fraction | results that do not depend on the grid | 30 to 50 h | design | pressure drop within 2 % for cells of 1 to 4 particle diameters |
| 3.8 | dem: beds that are too full; damping per pair in the Hertz solver | dense packings of shaped grains; restitution as prescribed | 25 to 40 h; 2 weeks | 1.2 | the gates of their design notes |
| 3.9 | Particle tracers on a flow field; wall traction that agrees with the reaction force | dispersion; wall shear maps | 2 to 3 weeks; 2 to 4 weeks | - | dispersion in a tube; both forces converge to each other |
| 3.10 | voro: moving grid in Python, two phases on several ranks | bubbles and drops without a fixed grid | not estimated | names | its own gates |
| 3.11 | pnm: public parallel network solve | large samples | not estimated | one owning cell per pore | same network and flow on 1 and 4 ranks |

## Phase 4. Scale (when the machines are there)

LUMI: flow and dem on one and eight GPUs first, then flow on many nodes (closed at the moment; the other packages only compile there). A bed of 10^7 particles needs coupling without the global grid on every rank. The collocated grid on 16 ranks or more is unresolved.

## Phase 5. One interface: version 2.0

What differs ([UNIFORMITY](audit-2026-12/UNIFORMITY.md)) changes together, in the three steps of [NAMING](NAMING.md): new name, warning, removal. With it go the removals already promised for 2.0.0. Once and not in pieces, because it breaks scripts; when is decided after the release of 1.8.

## Not planned for now

Lees-Edwards shear, double precision and cohesion in dem, contact-line mobility in two-phase flow, AMD runs of voro, pnm and amr. voro's distributed flow solver exists in C++; its Python binding is not scheduled, nor is a distributed form of `Simulation` and the mesh optimisers. Each can be asked for.
