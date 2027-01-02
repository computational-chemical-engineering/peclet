# What each package can do (audit of 27 December 2026)

State of `origin/main`: core d385bb0, geom 7495009, amr 29cd1c7, morton b4cc5e9, flow d719ddd, pnm 0d1ef44, dem 8e29ecb, voro d2363eb, coupling 9daf8d2.
Words: **yes**, **partly**, **no**, **?** (unknown), **-** (does not apply). "Yes" means a named test or measured number exists; a sentence in a document does not count.
The numbers in brackets point to the evidence below the table. Full evidence per package, with file and line: `parts/A.md` (core, geom, morton, amr, coupling) and `parts/B.md` (flow, pnm, dem, voro); where this page differs from them, this page is later.

| | core | geom | morton | amr | flow | pnm | dem | voro | coupling |
|---|---|---|---|---|---|---|---|---|---|
| OpenMP [1] | yes | - | partly | yes | yes | yes | yes | yes | yes |
| CUDA, last full pass known [2] | 18 Nov | - | ? | Sept | 22 Dec | **8 Dec, at main** | 15 Nov | **27 Dec, at main** | 23 Oct, 3 tests only |
| HIP [3] | compiles | - | headers only | compiles | compiles | compiles | compiles | compiles | compiles |
| MPI [4] | yes, np 8 | - | - | yes, np 8 | yes, np 4 (four tests at 8) | yes, np 4 | yes, np 8 | **partly** | **partly** |
| the same on any number of ranks [5] | bitwise | - | - | 3e-7 | 1e-11 to 2e-5 | 1e-13 | statistically | 1e-12 | 6e-8 |
| MPI from GPU to GPU without the CPU [6] | partly | - | - | partly | partly | partly | partly | no | through flow, dem |
| load balancing [7] | yes | - | - | yes | yes | no | yes | no | yes |
| boundaries other than periodic [8] | open | - | - | **no** | yes | **no** | yes | only an immersed solid | as flow |
| Lees-Edwards shear [9] | no | - | - | no | no | no | no | no | no |
| precision [10] | template | double | integer | double | double (float inside) | mixed | **float** | double | mixed |
| restart from a file [11] | no | - | - | no | partly | - | partly | no | no |
| Python API: complete, with type stub [12] | halo only | yes | partly, no stub | partly | yes | yes | partly | yes, **no stub** | yes, no stub |
| wheels: CPU / CUDA [13] | source only | CPU | CPU | source only | both | both | both | both | source only |
| tests registered [14] | 79 + 124 + 11 | 155 | 29 + 9 | 131 | 343 | 29 | 308 | 49 | 97 |
| of these never run on GitHub [15] | np 8 | byte gate | Kokkos test | np 8, parity | np 3, 3 GPU gates | 2 | 41 (np 8) | - | all MPI |
| validated against theory or experiment [16] | - | by core | yes | yes | yes | **partly** | yes | yes | yes; resolved: only a gallery page |
| scaling measured on several GPUs [17] | - | - | - | no | 32 | no | partly | yes | no |

## Physics

| | today | not there |
|---|---|---|
| flow | incompressible flow, staggered and collocated; cut-cell solids, moving bodies; two-phase (VoF) with wetting and phase change; porous continuity; scalars with walls and conjugate solids, natural convection through a cell force; march to steady state, direct steady Stokes | energy with reaction, density that follows temperature; reactions (built, not landed); contact between conducting bodies |
| amr | Stokes and Navier-Stokes around cut-cell solids, one fluid | inflow, outflow, walls at the domain edge; force on a solid in Python; scalars (code without a user interface); two phases |
| dem | impulse solver (friction, restitution, multilevel, sleeping), Hertz-Mindlin, growth, thermostat, any shape by SDF | contact and wall forces for the user; cohesion was not found |
| voro | Voronoi and power cells, compressible flow on moving cells, incompressible flow on fixed cells, mesh optimisers | two phases (in work); distributed flow from Python |
| pnm | pores and throats by watershed or by Morse theory (exact, for unions of spheres, boxes, cylinders in a cubic periodic box), network flow, junction law with adjoint | a sample that is not periodic; public distributed solve |
| coupling | gas with unresolved particles (8 drag laws, porous or not), gas with resolved spheres | heat and mass; lift; other shapes in the resolved driver; parallel resolved driver |

## Known wrong or misleading results (27 December, states of 29 December)

| Package | What | Known how | State |
|---|---|---|---|
| dem | `export_sdf` places the field wrongly in the file: stretched by r/(r-1), up to half a voxel per axis | measured | repaired on main, 29 December |
| dem | `write_vtp`, `export_lammps`: in a bed of several shapes every grain is written with the base radius of the largest shape | measured (VTP) | repaired on main, 29 December |
| dem | speed threshold for contacts with several points: shaped grains lose support in the default mode | read | repaired on main, 29 December |
| dem | `step()` after `init_mpi`: each rank computes alone, no message | read | repaired on main, 29 December |
| dem | sleeping grains (on by default since 0.5.0) ignored outside forces, a new gravity or box and moved supports: a settled bed did not move under gas | measured | repaired on main, 29 December |
| dem | with sleeping on, grains of a settled bed creep into the floor (up to 22 % of their radius in a poured bed) and into each other (17 % of a diameter); `max_overlap` leaves sleepers out | measured | creeping repaired on main, 30 December; `max_overlap` too |
| dem | deep beds under gravity sink into themselves: in 1.1.0 60 layers end at 31 instead of 41 diameters, grains up to 0.97 d inside each other (from about 30 layers; weaker in 1.0.x) | measured against `step_hertz` | repaired on main, 30 December; warning at release 1.1.0 |
| dem | dense flow is too fast in 1.0.0 and 1.1.0: a hopper by 13 to 14 % at a time step of 0.03 sqrt(d/g), a drum by 4 to 15 % | measured against `step_hertz` | repaired on main, 30 December (hopper within 1 %, drum 1.4 % in speed and 1.4 degrees) |
| dem | a deep bed moves for a moment: a loaded contact is lost and the bed sinks 0.02 to 0.07 d, without overlap | measured | open, limit stated in `dem/docs/deep_beds.md` |
| dem | `set_restitution_model('poisson')` creates energy without bound in dense moving packings | measured | warning on main, 30 December; mode not repaired |
| dem | `step_hertz` in calls of 16 steps or fewer keeps its first list of pairs and walls (since 0.4.0): grains pass through each other and the floor | measured | repaired on main, 30 December |
| dem | `step_hertz` ignores analytic walls, external forces and torques, the thermostat and growth | measured | refused on main, 30 December |
| dem | elongated and flat grains: `step_hertz` has no gyroscopic term (14 % of the angular momentum in 0.8 turn); `step` gives a freely spinning body energy until NaN | measured | repaired on main, 30 December |
| dem | grains of a few millimeters in SI units: boxes and tubes hardly turn, `build_particle` gives a wrong inertia | measured | repaired on main, 30 December |
| dem | `step`, walls given as a grid: normals 21 degrees off for grains of 10 um; far from the origin grains fall through | measured | repaired on main, 30 December |
| dem | `step_hertz_mpi` after a rebalance, or after masses, materials or scales are set between calls: momentum 3 to 8 % off, or NaN | measured | repaired on main, 30 December |
| dem | `set_wall_velocity`, or adding a wall, drops the material id of a wall | measured | repaired on main, 30 December |
| dem | beds under gravity, sleeping on, with grains of very different size or weight (1.1.0: radius ratio above 2, 5 times the weight; 1.0.x: above 3.3 and 3 times): grains pressed into each other, blow-ups | measured in 1.0.0 to 1.1.0 | repaired on main, 1 January, up to a radius ratio of 4.5 and 70 times the weight |
| dem | the same at a radius ratio of 5 (one bed of 4 blows up) and 100 times the weight | measured | open, a design is in work; `step_hertz` is right |
| dem | beds of grains of different weight without friction do not come to rest, from a mass ratio of 3 on; cubes of two sizes can fall asleep while overlapping by 0.08 | measured | open |
| dem | sliding under gravity with friction: the friction limit counts the push of the overlap correction as load. 0.3 acts in five layers of spheres like 0.34 to 0.51 (1.1.0), 0.39 to 0.47 (1.0.2), 0.31 to 0.35 on main before 2027-01-02 and 0.27 to 0.30 since (the floor can give 0.30); cube up to 0.39 (1.1.0), 0.43 (main), plate 0.48, 0.56; drums too steep | measured in 1.0.2, 1.1.0, main; in the code since 0.4.0 | open, repair in work; `step_hertz` is right ([tables](../KNOWN_FAULTS_DEM.md)) |
| coupling | `CfdDem` and `ResolvedCfdDem` always move the grains with dem's `step` or `step_mpi`, so the faults of dem (friction while sliding, heaps, mixed grains) act in coupled runs, without a message; with sleeping on a settled bed ignores the gas in the releases | read in every release since 1.0.0 and on main; measured for the sleeping only | open until dem is repaired; `set_sleeping(False)` helps against sleeping grains and mixed grains; `step_hertz` takes no external forces |
| dem | heaps with sleeping on (the default): main 5 to 12 % too high on a rough floor, 25 to 115 % on a smooth one; 1.0.2 and 1.1.0 press grains into each other, up to half a diameter | measured, set-up checked independently; corrected on 2 January | open; main: `set_sleeping(False)`, releases: `step_hertz` |
| dem | heaps with sleeping off never come to rest and sink, in 1.0.2 and 1.1.0 | measured; corrected on 2 January (the first version said main too: wrong) | repaired on main since 30 December; releases: `step_hertz` |
| dem | sleeping on: a body at rest that is pulled just above its friction can fall asleep and never start | measured in 1.0.2, 1.1.0 and main | open; `set_sleeping(False)` |
| dem | friction at gravity exactly zero acts on pairs that do not touch yet: 0.6 to 6 times the right impulse (in the code since 0.1.0) | measured, also in 1.0.0 to 1.1.0 | repaired on main, 2 January; older versions: with a gravity of 1e-3 and sleeping off single impacts of spheres are within 4 % of the exact solution, of ellipsoids and cubes within 13 % (typically 5 to 8 %), and single bodies pressed by an external force slide with the right friction; not for beds of more than two or three layers that are pressed by external forces (ten layers are crushed in 1.1.0 and sink in 1.0.2) |
| dem | without gravity: the friction of a sliding grain that is not a sphere points up to 14 (ellipsoid 2:1.4:1), 30 (4:1:1) or 42 degrees (box 4:1:1) beside the sliding; its size is right | measured on main | open, a separate repair |
| dem | without gravity: a body that only turns into a wall gets no impulse, the overlap correction pushes it away | measured on main, releases not run | open; a gravity of 1e-3 towards the wall gives the bounce |
| dem | a body that changes ranks took at most 14 contacts along, and `step_mpi` dropped those without an impulse (since 0.4.0): force 0.19, torque 1.4, momentum 1.8e-2 off with 24 small grains on a large one | measured | repaired on main, 1 January |
| dem | deep beds of cubes keep overlaps of about 0.2 of their size | measured | open |
| dem | the overlap correction runs away in some dense beds | measured | designed, waits for a signature |
| dem | `step` on one rank with gravity and a periodic side: pairs across that side lost their stored impulse in about half of the substeps. With sleeping off 30 layers ended 0.9 to 1.3 d too low, 10 layers 0.2 to 0.3 d, and slopes of 5 to 20 degrees crept. Sleeping on (the default) hid it in level beds, not on a slope over fixed grains, where no grain falls asleep | measured on main (beds 3 starts, slopes 2). In 1.0.2 and 1.1.0 the fault is there (measured), but this repair alone brings no improvement: their fault of deep beds is larger. Since 0.4.0 (read in the code) | repaired on main, 2027-01-02; older versions: walls instead of periodic sides, no setting of `step` removes it |
| dem | `step`, a box thinner than 2.05 times the largest grain diameter along a periodic side: a contact across the side may not be solved at all (the grain is held in place, its velocity grows as in free fall), with or without gravity; below two diameters a pair can touch directly and across the side, and both contacts share one stored impulse (in `step_mpi` too) | measured on main: 14 of 160 places lost at 1.52 d, 1 of 160 at 2.02 and 2.04, 0 from 2.06 on; 1 of 244 beds of eight layers, 1.05 to 1.9 d thin, slid away as a whole. Releases not run | open; one message per simulation on main since 2027-01-02. Make the side longer |
| dem | `step_hertz_mpi` with `rebalance_every=0` (the default) and a periodic side: a grain that drifts across the side is not taken back into the box, loses its contacts and falls, without a message | measured on one rank on main: 5 of 8 slopes fell through their fixed grains, a drum showed 23 degrees instead of 32 and overlaps of 0.2 d. Several ranks and releases not run | open; with `rebalance_every=1` and calls of 500 or 1000 steps all 16 runs are right (main only: in the releases a rebalance has a fault of its own, above) |
| flow | force on single bodies that touch | measured | repaired on main, 28 December |
| flow | implicit drag in cells cut by an immersed wall: -86 to +78 % of the gas velocity there at strong drag | measured against an exact solution | repaired on main, 29 December |
| flow | boxes with 1 or 2 cells along a periodic axis, one rank: velocity 5 to 50 times too low (since 0.1.0); one cell with variable density, two phases or porous gas: NaN | measured | repaired on main, 31 December |
| flow | an outflow on the low side of an axis: the momentum solve ends too early, velocity off by up to 6 % of its largest value (since 0.5.0) | measured | repaired on main, 31 December |
| flow | a rank with one cell at a wall, inflow or outflow (two cells at a low face with advection, staggered): wrong by up to 50 % (0.3 %) | measured | refused on main, 31 December |
| flow | `set_velocity_solver("chebyshev")` with implicit advection: wrong velocity or a crash | measured | repaired on main, 31 December |
| flow | a momentum solve that uses up its iterations: the first steps from rest 11 to 24 % too slow at large time steps, no message | measured | counted, with a warning, on main, 31 December |
| flow | two or more outer iterations: pressure at block edges one iteration old, a uniform flow varies by up to 7 % | measured | repaired on main, 1 January |
| flow | collocated grid, momentum advection with a solid or variable density: mirrored flows differ by 0.1 to 5 % | measured | repaired on main, 31 December (density) and 1 January (solid) |
| flow | a body that moves on the collocated grid (since 0.5.0): the flow near it is 0.3 to more than 10 000 times its speed off, no message | measured, also in the releases | refused on main, 1 January |
| flow | `Solver` with `diagnostics.set_ghost_projection(True)` and a moving body: 3.4 to 9 times its speed off | measured | refused on main, 1 January |
| flow | default collocated scheme in a periodic box, a scalar without `cutcell=True` next to a solid (since 0.5.0): 1 becomes 0.70 to 1.24 | measured, also in the releases | refused on main, 1 January |
| flow | scalar advanced after a change of the collocated scheme and before the next step (since 0.5.0): 1 becomes 0.69 to 1.27 | measured, also in the releases | refused on main, 1 January |
| flow | outer iterations that end above the tolerance, or in NaN, say nothing (since 0.1.0) | measured | a warning on main, 1 January |
| flow | closed faces of an outlet count as reversed flow (low side since 1.1.0, high side since 1.4.0) | measured | repaired on main, 1 January |
| flow | a scalar without `cutcell=True` and a solid set with `cutcell_pressure=False`, or no geometry (since 0.3.0): not transported at all; collocated grid, after `rebuild_geometry` or `set_field("u")`: not advected until a step | measured, also in the releases | refused on main, 1 January |
| flow | VoF with `diagnostics.set_ghost_projection(True)` and a solid (since 0.5.0): smallest liquid fraction 0.48 instead of 0.86 | measured, also in the releases | refused on main, 1 January |
| flow | porous continuity switched on after the solid, with the same option (since 0.5.0): velocity 1e45 and more in 20 steps | measured, also in the releases | refused on main, 1 January |
| flow | a velocity that becomes NaN passes for converged in the momentum and pressure solves (since 0.5.0) | measured, also in the releases | a warning on main, 1 January |
| flow | block markers enabled in a box without a solid, then `set_solid`: the solid is ignored by the liquid, whose volume grows by 0.3 % in 20 steps (without the solid first, `enable_vof_blocks` refuses) | measured | open |
| flow | phase change enabled in a box without a solid, then `set_solid`: runs without a message (the other order is refused) | measured that it runs, result not judged | open |
| flow | collocated grid, `set_velocity`, `set_state` or (several ranks) a rebalance, followed by `advance_scalars()` without a step: averaged face velocities, a uniform 1 becomes 0.64 to 1.27, after a rebalance 0.92 to 1.07 (since 0.5.0) | measured, also in the releases | open |
| flow | collocated grid, `set_field("u", ...)` after steps: `advance_scalars()` still uses the face velocities of the last step | measured, also in the releases | open |
| flow | a NaN in a scalar gives no message (without `cutcell=True` it fills the box in a few steps) | measured | open |
| flow | a cut-cell scalar under the ghost projection, and VoF on the collocated grid with a solid set later, are refused only at the end of `step()`, after velocity and pressure changed | measured | open |
| flow | static contact angle 0 to 7 degrees off the one set, on a sphere up to 6 (since September in the history file only) | measured | open; in `doc/vof.md` |
| flow | VoF at density ratio 1000 in a packing: some starts end in a velocity burst (3 of 30); it starts in a nearly closed gap, away from the outlet | measured | open; `step_adaptive(max_growth=1.2)` stops the growth |
| flow | VoF with an open face: 1 and 2 ranks differ by up to 2e-5 near the outflow | measured | cause known, open |
| flow | without `set_dt` it runs with dt = 50, no message | measured | repaired on main, 29 December |
| flow | the velocity multigrid can stop too early without a message (8 of 240 cases, more levels than the default) | measured | a warning on main, 29 December |
| flow | after a rebalance with physical units distances to walls are scaled again; moving bodies then give a wrong flow | measured | fixed on a branch (reacting pellets) |
| flow | two-phase in 3-D: the admitted time step can let the liquid fraction leave 0..1 (-0.12 in a constructed case) | measured | being studied |
| flow | `set_velocity` before the first `set_dt` is mis-scaled | recorded, not repeated here | repaired on main, 29 December |
| flow | the fluid leaks through a plate one cell thick (staggered); collocated grid on 16 ranks or more unresolved | measured; recorded | open |
| flow | the surface-traction force is wrong on moving bodies with domain walls or implicit advection | recorded, not repeated here | open; the default reaction force is right |
| flow | several ranks: an inflow profile (`set_domain_bc_profile`) does not follow the blocks in `rebalance_by_weights`; the velocity is then wrong without an error, by up to 6.6e-2 of 0.09 on 2 ranks and 5.0e-2 on 3. The colour profile of a two-phase inflow (`set_vof_inflow_profile`) has the same fault (colour off by 5e-2, velocity by 0.26 on 2 ranks). One rank and runs without a rebalance are right. `CfdDem` with moving particles on several ranks rebalances when it is built (read, not run) | measured on main; the code is the same since 1.0.0 (read), no release run | open; way out, tested on 2 and 3 ranks: set the profile again on the new block right after the rebalance |
| flow | contact angle on immersed solids: near a block edge, also the periodic edge on one rank, the liquid fraction in solid cells comes from the wrong fluid cells. 4 ranks, sphere bed: velocity off by 4 % of its maximum after 5 steps (main); in 1.4.0 the curvature is wrong in 430 cells at the start | measured, also in the releases (one rank 1.0.0 to 1.4.0, several ranks 1.4.0) | repaired on main, 2 January |
| flow | contact angle on a wall of the domain after `init_mpi`, on one rank too: a drop set to 60 degrees goes to 86 | measured, also in 1.4.0 (1.0.0 to 1.3.0 read) | repaired on main, 2 January; without `init_mpi` right |
| flow | two-phase flow with `set_vof_backflow` or `set_vof_inflow_profile`: the result depends on the number of ranks, and on one rank on where the periodic edge lies (velocity off by 6e-3 of 0.56 and 0.2 of 0.78 after 30 steps) | measured, also in the releases (one rank 1.0.0 to 1.4.0, several ranks 1.4.0) | repaired on main, 2 January |
| flow | `set_contact_angle_dynamic` and `set_contact_angle_hysteresis` on a domain wall, and any contact angle on a domain wall with `enable_vof_blocks`, have no effect and give no message | measured in 1.0.0 to 1.4.0 | refused on main, 2 January |
| coupling | `ResolvedCfdDem` under mpirun: each rank sees its own particles only, no message | read | refused on main, 29 December |
| coupling | text of `buoyancy=` is the wrong way round | derived, measured | repaired on main, 28 December |
| coupling | `CfdDem` reads the gas velocity half a cell away from each grain (0.2.0 to 1.2.0): total drag off by up to 1.6 % in small uneven beds, single layers by up to 20 %, a bubbling bed 5 % too low | measured | repaired on main, 31 December |
| coupling | `CfdDem` on several ranks: a rank without grains passes old drag values to its neighbor; a bed that ends at an empty block blew up on 2 ranks | measured | repaired on main, 31 December |
| coupling | `CfdDem(porous=True)` erases an immersed body set with `set_solid(phi)`, without cut cells (0.3.0 to 1.2.0, with flow 0.4.0 or later): the gas goes through it, no message | measured with the released packages | refused on main, 31 December |
| amr | one rank, a solid, and an octree origin other than (0,0,0): the pressure solve uses a displaced solid (velocity 1 to 4 % off, or divergence) | measured | repaired on main, 28 December |
| amr | `set_outer_iterations(n > 1)` on several ranks can hang | measured | repaired on main, 28 December |
| amr | net momentum created where coarse and fine cells meet | measured | in work |
| amr | `set_dt` after `set_solid` gives an inconsistent step; `step(10)` is one step with ten iterations | read | open |
| voro | on CUDA, wall cells with capacity 128/256 off by up to 22 %; avoided by using 64/112 | measured, September | open, cause unknown |
| voro | `optimize_pore_mesh` aborts on CUDA | measured | in repair |
| pnm | `origin_zyx` is the center of the first cell, flow's and dem's domain origin is the corner: pores shift by half a cell if one passes the other; the README does not say it | read | open |

**In the released versions, besides the rows above:** flow 1.4.0 has three silent faults in cut-cell scalars, repaired on main on 23 December (a wall exactly on cell faces carries no flux; wrong body after a rebalance; stale read-outs). amr 0.2.0 does not compile for CUDA.

## Evidence

1. GitHub test runs on the commits above, all green; pnm's separate format check is red since 8 December. morton: the Kokkos test is in no GitHub job.
2. **There is no file that records GPU passes**; these dates come from logs, commit messages and release notes. core: 105 tests on 18 November. amr: 99/100 in September; it did not compile with nvcc between 23 September and 24 October. flow: 294 tests, 0 failed, 2 skipped, on 22 December;
   three landings since then had partial runs. pnm: 29/29 at 0d1ef44. dem: 304/304 at `256ac4b`. voro: 31/31 and 18/18 at d2363eb. coupling: 3 of its 97 tests; no GPU record for its parallel scripts and the resolved driver. morton: one undated timing.
3. The container build of 22 December compiles them (morton only as headers inside the others). Nothing has run on an AMD GPU (`LUMI_STATE.md`).
4. core `grid_halo_np*`; amr `amr_distributed_flow_np*`; flow `tests/kokkos_mpi`; pnm `pnm_mpi_np*`; dem `position_agreement_np*`; voro `test_flow_mpi`: from Python only the tessellation is distributed; coupling: `CfdDem` yes (six scripts, np 1, 2, 4), `ResolvedCfdDem` no.
5. Tolerances as written in those tests. dem: np 1 against serial 8.5e-5 after 15 steps, more ranks agree in the statistics and in converged positions (1e-4 R).
6. core `grid_halo.hpp:130-146`: automatic if the MPI library reports CUDA support, else an environment variable. flow's coarsest solve, dem's migration and pnm's network solve go through the CPU. No GPU test of this path was found.
7. core `test_aligned_weighted_mpi`; amr `amr_distributed_rebalance_np*`; flow `redistribute_mpi` (diagnostics tier); dem `rebalance_np*`; coupling `test_mpi_rebalance.py`.
8. flow `bc`, `openbc_solid`; dem planes, SDF walls, moving walls; amr `docs/ROADMAP.md` E2; pnm `docs/network_solve.md`.
9. Described in `CONVENTIONS.md:30`, in no code.
10. dem: float only, no switch. flow: double, with float in the multigrid preconditioner on GPUs. pnm: geometry float, flow data double. coupling: grid double, particles float.
11. flow: `pressure_restart`, `balanced_force_restart` test pieces; `set_state` loses the pressure; no list of the complete state. dem: getters for motion, none for shape, material, particle number, contact history.
12. Stub tests: flow, pnm, dem, geom, core, amr. Missing in Python: amr force and scalars; dem contact forces, wall forces, contacts, particle numbers; morton range search.
13. PyPI on 27 December, and the release workflows. **Main is ahead of the released version by** 427 commits (flow), 143 (dem), 53 (voro), 43 (pnm), 34 (amr), 24 (core).
14. From the GitHub logs, not from the README files (their counts are wrong in most packages).
15. `ci.yml` of each package. All packages with tests are tested there against core main; users get the pinned core. Against the pin, voro builds, dem compiles one file, flow and pnm only configure, amr and coupling do nothing.
16. flow: Poiseuille, cavity, Taylor-Green as tests, Zick-Homsy only as a script; dem: Hertz, cone friction, cooling rate; voro: Zick-Homsy, Taylor-Green; amr: Zick-Homsy, Taylor-Green; coupling: Stokes, Schiller-Naumann, Ergun. pnm: flow through the network against flow (script), no other code or experiment. The resolved
    coupling is tested for its arguments only; its two physics scripts no longer run; one gallery page compares a spinning sphere with a prediction.
17. flow: 1 to 32 H100, 64 % weak efficiency, 1.81 billion cells (September); voro: 80 % weak efficiency; dem: `docs/multi_gpu_testing.md`.
