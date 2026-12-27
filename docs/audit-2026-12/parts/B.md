# Audit part B: flow, pnm, dem, voro (2026-12-27)

> **Corrected later the same day** ([CAPABILITIES](../CAPABILITIES.md) counts where it differs), from logs outside the repositories: flow passed its full CUDA tests on 22 December (294, none failed), pnm at 0d1ef44 (29/29), dem on 15 November (304/304), voro at d2363eb (31/31 and 18/18).
> voro's 22 % fault concerns a cell *capacity* of 128 planes and 256 triangles, not a grid; it is open and avoided. dem's file shift is at most half a voxel per axis; 0.8 voxel is the error of the field value at 16^3.

Audited: `origin/main` = flow `d719ddd` (12-24), pnm `0d1ef44` (12-08), dem `8e29ecb` (12-22), voro `d2363eb` (12-27).
Line numbers refer to those commits. "CI" = the newest GitHub Actions run of that commit; its log was read.
[M] = measured in this audit on existing host builds (nothing was built); the code lines cited are those of `origin/main`.
CI runs: flow 51488904875, pnm 48007693072, dem 51184665146, voro 52073403296. All four passed.

## 1. Capabilities

### 1.1 flow (`peclet.flow` 1.4.0; main is 427 commits ahead of the tag)

| item | state and evidence |
|---|---|
| OpenMP host | yes. CI: 143 ctests single-rank, 139 run (4 `bench` excluded), 3 of them skipped |
| CUDA | yes, not in CI. **No full CUDA battery is recorded for the present tip.** Commit `c420c67` (12-23) says "Not run at this commit: full ctest, CUDA"; `58a9aed` (12-22) "Not built or run on CUDA". Last named CUDA run found: 9 VoF ctests at `0c96871` (12-11). The three device-only gates `device_sync_budget`, `prefactor_hoist_bitwise`, `vofmom_sync_budget` are Skipped in CI |
| HIP | compiles only: container run 51085178685 (12-22, not published). Never run on AMD: umbrella `docs/LUMI_STATE.md:113-117` (G0 links PASS, G1 open) |
| MPI | yes, np 1, 2, 4; two tests at np 3, four at np 8. 200 ctests; CI runs 198, **the np = 3 ones never run** (`ci.yml:154-165` selects 1, 2, 4, 8). np 1 bitwise. np > 1 to tolerance: 1e-11 relative (`test_vof_twophase_mpi.cpp:278`), 2e-5 after a rebalance (`test_redistribute_mpi.cpp:208`) |
| not under MPI | refused: `set_exact_crossings`, `set_openness_override` (`flow_ibm_core.hpp:739,766`), fluid-only constraint `'star'` (`flow_ibm_geometry.hpp:640`), `init_mpi` after geometry (`flow_ibm_mpi.hpp:130`). Collocated at np >= 16: unresolved (CLAUDE.md "Open items") |
| MPI on GPUs without host copy | partly: core `GridHalo`, env `PECLET_CORE_GPU_AWARE_MPI` (`core grid_halo.hpp:137`). The bottom solve and the `SteadyStokes` pocket solve go through the host (commit `ab013c6`) |
| load balancing | yes, on the diagnostics tier only: `diagnostics.rebalance_by_weights` (`redistribute_mpi`, `vof_redistribute_mpi`, `porous_redistribute_mpi`). The collocated face field is re-seeded, not migrated: drift 5e-8 (CLAUDE.md "Open items") |
| boundaries | periodic, wall, inflow (with profile), outflow, slip per face (`bc`, `freeslip`, `openbc_solid`). Lees-Edwards: not found (searched `lees.?edwards` in the src, include and docs of all four) |
| physics | cut-cell flow (staggered, collocated), moving bodies, variable rho/mu, porous continuity, geometric VoF with wetting, blocks and phase change, scalars with conjugate solids, steady march, direct steady Stokes. `doc/vof.md` section 12 has a matrix of what may be combined |
| precision | double; FP32 V-cycle preconditioner is the default on devices; operator storage float by build option `PECLET_FLOW_OPERATOR_DOUBLE=OFF` |
| checkpoint / restart | **partly.** No save/load call. By hand with `get_field`/`set_field`. `set_state` loses the pressure (`doc/CLAUDE_reference.md:648`). Tested pieces: `pressure_restart`, `balanced_force_restart`. No list of the complete state for VoF, phase change or scalars found |
| Python API | full; stub `packaging/_flow.pyi`, every method documented; ctest `stub_sync` |
| wheels | PyPI `peclet-flow` (Linux x86/arm OpenMP; macOS arm and Windows with threads; sdist), `peclet-flow-cu13`; cp310-314 |
| tests | 343 registered: 143 single-rank, 200 MPI (72 cases times np). Physics gates: `verify_poiseuille_flow`, `verify_lid_cavity_sdflow`, `verify_colocated_taylor_green`, `regression_staggered`, 27 `scalar_cutcell_*` |
| validation | in ctest: Poiseuille, Ghia cavity, Taylor-Green. **Only scripts, no ctest:** Zick-Homsy, developing channel, backward step (README:21,93-97 calls them canonical). Gallery: `ten-cate-sphere` within 3.5 % |
| examples | 1 notebook in `examples/`, 3 in `notebooks/`; the gallery carries the rest |
| performance | gallery `release-1.1.0-scaling` (09-18): 30.8 to 19.8 Mcell/s per H100, 1 to 32 GPUs, 64 % weak, 1.81 Gcell. Channel (08-12): 86 % weak. Memory: `LUMI_STATE.md:58-70` |
| known defects | section 4; no TODO/FIXME in `src/` |

### 1.2 pnm (`peclet.pnm` 1.0.3; main +43)

| item | state and evidence |
|---|---|
| OpenMP host | yes. CI: 17 single-rank ctests, 2 skipped (`pnm_python_packing_ring`, `pnm_scene_plateau`: data not present), 12 MPI |
| CUDA | yes: CUDA 64/64 at `aaef503` (12-06); not at the tip (two merges later). Not in CI |
| HIP | compiled in the container of 12-22; never run |
| MPI | np 1, 2, 4. Segmentation bitwise (`pnm_mpi_np*`), flow data to 1e-13 (`pnm_flow_mpi_np*`), network solve to 2e-12 (`pnm_netsolve_mpi_np*`) |
| not under MPI | the public distributed solve is missing: only `_pnm._solve_network_flow_mpi`, marked provisional (CLAUDE.md) |
| MPI on GPUs without host copy | grid part through core `GridHalo`; network solve is staged through the host (CLAUDE.md on `network_solve_mpi.hpp`) |
| load balancing | no (static ORB from `mpi_block`) |
| boundaries | periodic in all directions, no switch (`docs/network_solve.md` "Conventions"). A bounded sample cannot be stated |
| modules | pore finding, watershed, topology, network flow from a flow field, Morse route (`scene=`), junction-law solve with adjoint |
| precision | SDF and geometry float32, flow data float64; no switch |
| checkpoint / restart | not applicable (functions); results are dict/arrays |
| Python API | stub with ctest `pnm_python_stub_sync`; C++ is header-level only |
| wheels | `peclet-pnm`, `peclet-pnm-cu13`, same platforms as flow |
| tests | 29: 17 + 12 MPI. Exact-count tests on synthetic fields |
| validation | `scripts/verify_network_flow.py` (\|Q\| = F to 1e-11 claimed): a script, no ctest, needs flow. No comparison with another extraction code or experiment found |
| examples | none; `scripts/` has 2 demos. Gallery `pore-network-extraction` (07-25), older than the Morse route and the solve |
| performance | none on record (searched README, docs, gallery benchmarks) |
| known defects | `docs/network_solve.md` "Known limits": box-wrapping pores, second leg of long throats, thread-order sums |

### 1.3 dem (`peclet.dem` 1.1.0; main +143)

| item | state and evidence |
|---|---|
| OpenMP host | yes. CI: 16 single-rank ctests (one is the whole pytest set), 251 MPI |
| CUDA | yes: ctest 303/303 at `4a5b86c` (2026-11-14); later commits record only builds, state hashes and one shaped-grain case (`b340a7d`, 12-18). CUDA-only fast paths (graphs, fused sweeps) are not reached in CI |
| HIP | compiled 12-22, never run; takes the slow general path (`LUMI_STATE.md:74`) |
| MPI | np 1, 2, 4, 8. Not bit-identical: np 1 agrees to 8.5e-5 over 15 steps, more ranks statistically (`docs/mpi.md:87,171`); converged positions to 1e-4 R (`position_agreement_np*`). **The 41 np = 8 tests never run in CI** (`ci.yml:168-178`) |
| not under MPI | island sleeping is **inert under MPI, no message** (`dem_bindings.cpp:941`, default ON); fused/graph paths. Hertz: periodic box and analytic planes refused on one rank (`solve_driver_force.hpp:206-208`) |
| MPI on GPUs without host copy | through core's particle halo, same env variable; the migration payload is host-staged (`docs/mpi.md:46`) |
| load balancing | yes: `rebalance()`, `rebalance_every=`, `migrate_to_weights(w, align)` (`rebalance_np*`, `align_np*`) |
| boundaries | box periodic per axis, planes, analytic and grid SDF walls, moving walls. No Lees-Edwards |
| physics | XPBD impulse solver (friction, restitution Moreau/Poisson, multilevel, sleeping), Hertz-Mindlin, growth, thermostat |
| precision | float only, no switch (`particles.hpp`; arrays are float32) |
| checkpoint / restart | **incomplete.** Getters exist for position, velocity, quaternion, angular velocity, scale, inertia, mass. Not for shape id, material id, particle id, contact impulses, Hertz history, sleep state (searched the stub) |
| Python API | documented; stub test `test_stub_sync.py`. Missing against need: contact list, contact forces, wall forces, particle ids |
| wheels | `peclet-dem`, `peclet-dem-cu13`, same platforms |
| tests | 308 distinct ctests (292 MPI, 16 other); 25 pytest files; 9 "mutant" tests that prove a gate can fail |
| validation | against theory in pytest: Hertz, cone friction, cooling rate (`test_colored_gs.py`). Gallery: `hcs-clustering` within 8 %, `rotating-drum`, `dem-bulk-dosta2024` |
| examples | 13 scripts in `examples/`; `driver_distributed.py` shows an abandoned scheme (section 3) |
| performance | gallery `dem-bulk-dosta2024` (07-23), older than the present solver; `docs/multi_gpu_testing.md` |
| known defects | overlap projection makes over-compressed beds worse (`docs/diagnosis_2026-12.md` section 2); two output defects found here (section 2.6) |

### 1.4 voro (`peclet.voro` 1.0.4; main +53)

| item | state and evidence |
|---|---|
| OpenMP host | yes. CI: 31 single-rank, 18 MPI |
| CUDA | 46/46 at `b7c81d7` (2026-11-27). **The five device-code commits of 12-26/27 (`60c3f11` to `d2363eb`) record no CUDA run** in their messages. The register's old item "CUDA `clipCellAgainstSdf` wrong by up to 22 %" (`docs/archive/RELEASE_PREP_1.0-1.1.md:254`): state unknown, no closing record found |
| HIP | compiled 12-22, never run |
| MPI | np 1, 2, 4. Tessellation: volumes to 1e-9, same neighbours; flow: np 1 bitwise, np 2/4 to 1e-12 (`test_flow_mpi.cpp:9-13`) |
| not under MPI | **from Python only the tessellation is distributed.** `FlowSolver` and `Simulation` have no MPI form (no MPI in `voro_flow.cpp`, `voro_simulation.cpp`); the distributed flow solver exists in C++ only (`fv/distributed.hpp`). `Simulation` and the optimisers have none at all |
| MPI on GPUs without host copy | no: staged (`fv/distributed.hpp:18-20`); `VoronoiHalo` works on `std::vector` |
| load balancing | no (searched `rebalance`, `imbalance` in `include/`, `src/`) |
| boundaries | box periodic on all axes, origin fixed at 0; both are checked. Walls only through an SDF |
| physics | Voronoi/power cells with repair, compressible Euler/NS on moving cells, incompressible NS on static cells, mesh and interface optimisers |
| precision | Python double (`voro_bindings_common.hpp:39`); float in C++ templates and benches only |
| checkpoint / restart | not offered. `Simulation` positions, velocities, time can be read; a restart was not found in any test |
| Python API | **no type stub and no `py.typed`** (flow, dem, pnm have both); no stub test |
| wheels | `peclet-voro`, `peclet-voro-cu13`, same platforms |
| tests | 49: 31 + 18. The Python side has 2 files |
| validation | `test_permeability` against Zick-Homsy (-0.37 % at 32 cells), `test_collocated_ns` Taylor-Green order 2; gallery `voronoi-sphere-drag`, `voronoi-taylor-green` |
| examples | `examples/packed_bed_voronoi` (C++ and scripts) |
| performance | gallery `voro-update-throughput` (09-05): 8.7x a cold build on host, 4.0-4.6x on H100, 80 % weak |
| known defects | section 4 |

## 2. Uniformity

### 2.1 Constructor, domain, time step, MPI

| | flow | dem | voro | pnm |
|---|---|---|---|---|
| domain | `Solver(cells, extent, origin, global_cells)`; also `Solver(nx, ny, nz)` in cell units | `set_domain(extent, origin, periodic)` or `(min, max)` | `set_domain(extent, origin, periodic)`; `VoronoiHalo(cells, *, extent, origin, periodic)` | `(sdf, origin_zyx, spacing_zyx)` per call |
| meaning of origin | lower corner | lower corner | must be 0 | **centre of the first cell** (`docs/network_solve.md:16`) |
| cell size given by user | no | no | no | yes (`spacing_zyx`) |
| `periodic` property | none; per face by `set_domain_bc` | yes | none | none |
| `set_dt` / `dt` | `set_dt`, **no `dt` property** | both | both | - |
| step before `set_dt` | **runs with dt = 50** (`flow_ibm.hpp:5206`) [M] | raises (`sim.hpp:372`) | raises | - |
| step | `step()` only, no count | `step(n)` | `step(num_steps)` | - |
| MPI on | `mpi_block(gnx, gny, gnz)`, `Solver(*local)`, `init_mpi(gnx, gny, gnz)`, then same `step()` | `init_mpi(origin, extent, cells, periodic)`, `enable_mpi_step(...)`, then **another** stepper `step_mpi` | other classes | other functions `*_mpi`, `mpi_block(global_shape_zyx)` |
| rank, size | methods `rank()`, `size()` | property `rank`, no size | properties `rank`, `num_ranks` | none (mpi4py) |
| rebalance | `diagnostics.rebalance_by_weights(w)` returns the alignment | `rebalance()`, `migrate_to_weights(w, align)` return the new count | none | none |

- Communicator: no package accepts one from Python; `MPI_COMM_WORLD` is fixed in the bindings (`flow_bindings_core.hpp:616`, `voro_mpi.cpp:63`; no `comm` argument found in any). An ensemble in one job is not possible.
- **[M] flow: `Solver` with an extent and no `set_dt` gives the numbers of `set_dt(50)` with no message** (8^3 slot: max u 6.8785 in both, 0.001 at dt = 1e-3). NAMING 1.5 asks for a `dt` read-back.
- flow has no read-back for `rho`, `mu`, `dt`, `time` or periodicity ([M] `hasattr` false for all five).
- **dem: after `init_mpi`, `step(n)` still runs the one-rank step on each rank, without a message** (`sim.hpp:774-780` has no check; read, not run). `enable_mpi_step` switches nothing on; it only stores options (`sim.hpp:836-845`).
- flow `predict_hierarchy(gnx, ..., np)`, `init_mpi(gnx, ...)`, `mpi_block(gnx, ...)` depart from `cells`, `num_ranks`; NAMING records only the first as open.

### 2.2 Getters, shapes, units, copies

- flow: Fortran order `(nx, ny, nz)` float64, copies. `get_field`/`set_field` give **internal units**, `get_u`/`get_p` physical (CONVENTIONS 7 records it): the main trap for a driver.
- flow collocated and staggered faces: `get_uf` is the -x face; pnm needs `.T` and `get_ox().T` from the user (pnm README "Network flow").
- **pnm origin against flow origin: half a cell.** flow samples at origin + (i + 1/2) h (`core domain.hpp:17`), pnm puts cell 0 at `origin_zyx`. The pnm README example passes `origin_zyx` without saying so. Pore positions shift by h/2 if a user passes `s.origin`.
- flow returns lists for `extent`, `cells`, `spacing`; dem returns tuples. A small thing that breaks `==`.
- dem: `(N, 3)` float32 copies; `get_*_view` are writable views on host builds. `set_positions` accepts `(N, 4)` with inverse mass, where 0 becomes 1 (documented).
- **dem keeps particle ids internally and does not return them.** After a migration under MPI a script cannot tell which grain a row is (no "gid" getter in `_dem.pyi`; `dem/CLAUDE.md` itself says state must be matched by gid).
- Cell units in public setters, against the directive: `set_contact_angle_dynamic(slip_length_cells=)` takes lambda/cell size (`flow_bindings_vof.hpp:147-161`); `set_wall_slip_length(lambda_cells=)` takes **physical** units under an extent although the name says cells (`:186-191`). Both set the same quantity, last call wins.
- flow non-snake public pair: `velocity_residual_tolerance()` is a method, `pressure_bottom_extent` a property; same kind of value. NAMING 1.2 asks for properties.
- voro `Simulation.init()` has no counterpart elsewhere.

### 2.3 Errors

| | RuntimeError | ValueError | logic_error |
|---|---|---|---|
| flow | 264 | 60 | 5 |
| pnm | 145 | 4 | 0 |
| dem | 42 | 24 | 2 |
| voro | 44 | 30 | 0 |

(counts of `throw` in `src/`, `include/`; `invalid_argument` becomes ValueError)
- No written rule which one to use for a bad argument (STYLE.md and CONVENTIONS searched for error, exception, throw). voro: a wrong array shape is RuntimeError (`voro_mpi.cpp:25`), a wrong length ValueError (`:58`). pnm: a shape error is RuntimeError.
- The same mistake, a step before `set_dt`: dem RuntimeError, voro ValueError (`voro_flow.cpp:134`), flow nothing.
- Notices: flow prints about 20 different notices with `fprintf(stderr)` from C++ (e.g. scheme fallback `flow_ibm_geometry.hpp:189`, viscous fallback `flow_ibm_closures.hpp:164`). A Jupyter user or `warnings.filterwarnings` does not see them. voro uses Python warnings (`voro_bindings_common.hpp:280`), dem's builder too. pnm never prints.
- Changes without a message: dem sleeping under MPI; dem `step()` on several ranks; flow default dt.
- dem comment `sim.hpp:390-392` says tangential restitution is unused; `:403` uses it. Stale comment.

### 2.4 Environment variables

- flow: 5 names, all printing (`PECLET_FLOW_MG_DEBUG`, `_MG_DEBUG_SOLVES`, `_AGMG_DEBUG`, `_GP_DEBUG`, `_GP_DEBUG_FILE`; `mac_cutcell_mg.hpp:1069,1076,7763`, `ghost_projection_debug.hpp:52,239`); gate `no_env_knobs`. CLAUDE.md names three.
- dem: 1, `PECLET_DEM_HERTZ_PROFILE` (`solve_driver_force.hpp:285`); gate `test_no_env_knobs.py`. pnm, voro: none, no gate.
- Through core: `PECLET_CORE_GPU_AWARE_MPI`, `_HALO_SHM`, `_HALO_SHM_GROUP`, `_HALO_TIMEOUT`, `_HALO_VERBOSE` (`grid_halo.hpp:137-178`). They change transport, not results. **None of the four READMEs or CLAUDE files names them** (grep); only dem `docs/multi_gpu_testing.md:61` explains the first, which every multi-GPU user needs.

### 2.5 Set-up

| | flow | pnm | dem | voro |
|---|---|---|---|---|
| MPI option | `PECLET_FLOW_MPI` | `PECLET_PNM_MPI` | `PECLET_DEM_MPI` | `PECLET_VORO_MPI` |
| test option | `PECLET_FLOW_BUILD_TESTS` | `PECLET_PNM_BUILD_TESTS` | `PECLET_DEM_BUILD_TESTS` | `PECLET_VORO_BUILD_TESTS` |
| extra switches | - | - | - | `PECLET_VORO_KOKKOS`, `PECLET_VORO_BUILD_PYTHON` must be ON; a plain configure builds nothing |
| cmake minimum | 3.24 | 3.24 | 3.24 | 3.16 (`CMakeLists.txt:1`), while pyproject asks 3.24 |
| pinned core | **v1.8.0** | v1.3.0 | v1.3.0 | v1.3.0 (`cmake/PecletDeps.cmake:19`) |
| `-ffp-contract=off` on host | yes, whole module | only the Morse stages | **no** | **no** |
| `has_mpi` in Python | yes (`flow_bindings.cpp:296`) | no | no | no |
| MPIEXEC_PREFLAGS form | list `--bind-to;none` | space | space | list (umbrella CLAUDE.md) |

- core v1.8.1's changelog says consumers that build its headers for FMA targets or aarch64 need contract-off too. dem, voro and pnm ship aarch64 wheels without it. Effect on results: not measured.
- CI builds against a core checkout, the wheel against the pinned tag. dem and voro have a compile check for the pin; core is now 1.8.1, so the pins of three packages are five minor versions behind.
- Extras: none in any `pyproject.toml`. dem `build_particle` needs scikit-image, which is **not declared** (`particle_builder.py:303`, `scene_particle.py:88`; dependencies are numpy only).
- No `CMakePresets.json` in the packages; the umbrella has one. No package has a CHANGELOG; the umbrella holds it, and its Unreleased part has **no voro entry** although voro is 53 commits past its tag.
- pnm Quality job: **red on main HEAD** (run 48007693143, 12-08): the clang-format step fails.

### 2.6 Output

| writer / reader | format | field name | where the value sits |
|---|---|---|---|
| dem `export_sdf` | VTI ASCII | `sdf` | declared as points, origin at the corner |
| dem `write_vtp`, `export_lammps` | VTP ASCII, dump | `Position`, `Radius`, `Velocity` | - |
| flow `cfd_utils/vti.py` = pnm `scripts/vti.py` (identical files) | VTI raw | free | cells, extent 0..N |
| pnm `SDFReader.read_vti` | raw appended, one Float32 | `SDF` in the suite file | point count |
| core `vti_io.hpp` | ASCII | free | points |
| voro `polymesh.hpp` `writeVtu` | C++ only | `volume` | cells |

- **[M] Defect, dem `export_sdf`: the file places the field wrongly.** `generateSdf` samples voxel centres with spacing L/r (`output_sdf.hpp:41,93`); `writeSdfVti` writes origin = corner and spacing L/(r-1) (`io.hpp:89-99`). At 16^3 the field is right to 6e-4 at the centres and wrong by 0.052 (0.8 voxel) at the coordinates in the file. Any later step that reads the file gets a bed stretched by r/(r-1) and shifted by up to half a voxel. `get_sdf_grid` itself is correct but its docstring does not say "cell centres". Not in the register or the gallery's ISSUES.md. No test covers `export_sdf`.
- **[M] pnm cannot read the file dem writes**: `RuntimeError: Could not find AppendedData tag`. The README chain "packing.vti -> pores" does not start from dem's own exporter. ROADMAP:69 has an unticked box for this.
- **[M] Defect, dem `write_vtp` / `export_lammps` with a mixture: every radius is the largest shape's** (`sim.hpp:803,1176` use the registry maximum; `shape_registry.hpp:458`). Two spheres 0.25 and 0.1 are written as 0.25 and 0.25. For tubes and boxes it is the circumscribed radius. No shape id is written. `export_lammps` marks all axes periodic if one is (`sim.hpp:804`, `io.hpp`).
- flow has **no writer in the wheel**; `cfd_utils` is not installed (no mention in CMakeLists.txt or pyproject). voro's VTU writer is not bound to Python.

### 2.7 Concepts of INTERFACES.md

Only `Sdf` exists as a C++ concept (`core geom/sdf.hpp:100`). No use of the word `concept` or of `geom::Sdf` in flow, pnm, dem or voro sources. Domain, Decomposition, Field, HaloExchange, ImmersedBoundary, Stepper: not in code; INTERFACES.md says so itself. `s.time()` of the Stepper exists only in voro. `step(dt)` there contradicts NAMING 1.5.

## 3. Structure and documents

### 3.1 Overlap and place

- VTI: five implementations (table above) where core `vti_io.hpp` should serve; two Python files are byte-identical copies.
- `cmake/PecletDeps.cmake`: four copies that differ by 14-23 diff lines; each carries ArborX although only dem links it.
- Two incompressible NS solvers with the same projection idea (flow collocated, voro `CollocatedNS`): by design; core's GraphAMG is shared by both.
- `march_to_steady`'s Anderson and VoF kernels are in core as intended. The FGMRES of flow (`src/fgmres.hpp`, "generic") is the exception.
- pnm Morse geometry: exact scene queries (`src/morse/`, 16 files) stand beside core's scene code; ARCHITECTURE.md does not mention it.
- Large files: `mac_cutcell_mg.hpp` 8112 lines, `flow_ibm.hpp` 5855, dem `mpi_halo.hpp` 2850.

### 3.2 Documents

| file | state |
|---|---|
| flow `README.md` | partly stale: "156 registered" tests (:98; CI has 343), "twelve headers" (:41; CLAUDE.md says thirteen, `src/flow_ibm_*.hpp` are 21). Presents `SteadyStokes`, which is **not in the PyPI wheel 1.4.0**, without a version note |
| flow `CLAUDE.md` | current in substance, 46 kB; count stale (:58 "290 registered") |
| flow module docstring | **contradicts**: "This is the single-rank module" (`flow_bindings.cpp:182-184`), shown by `help(peclet.flow)` also in MPI builds |
| flow `doc/README.md` | **31 of the notes in `doc/` are missing from the index**, among them `mg_depth_policy.md`, `steady_acceleration.md`, the VoF partition and GPU designs, `collocated_varrho_forces.md`, which CLAUDE.md calls required reading |
| flow `doc/vof.md`, `doc/steady_stokes.md` | current; the only two user guides |
| flow `doc/*_brief*.md`, `*_log.md`, `*_code_review.md` (16) | history, by the rule in `doc/README.md` they belong in `history/` |
| flow `doc/vof_overlap_STATE.md`, `vof_perf_STATE.md`, `steady_acceleration_STATE.md` | history or stale: "Where" names branches of September and October |
| flow `docs/` | holds only the Doxyfile, beside `doc/`; confusing |
| pnm `CLAUDE.md`, `README.md` | **do not mention the Morse route at all** (0 hits), which is most of the code (`src/morse/`, five `*morse*` binding files) and is reached by the public argument `scene=`; "14 tests" (:159; 17, or 29 with MPI) |
| pnm `docs/network_solve.md` | current, good; it is not named in the README's text on `solve_network_flow` (function absent from README) |
| dem `README.md` | stale: "friction ... currently weaker than ideal" (:190), register says fixed (`decisions/dem.md:1657`); CUDA path 13.2 (:87) |
| dem `CLAUDE.md` | counts stale (:86 "78 tests (11 without ...)"; CI 308 and 16); docs list (:305) lacks five files |
| dem `docs/contact_physics_followups.md` | history with open-looking items; :488 one-way shell "open; user decision" is done (`set_shell_detection`) |
| dem `examples/driver_distributed.py` | **misleads**: "FROZEN scheme ... the EXACT scheme is the next step", years behind `step_mpi`; README still points to it |
| voro `README.md` | features current; lists a folder `benchmarks/` that does not exist (:90); half of it is a measurement log, not a user text |
| voro `CLAUDE.md` | says "43 = 25 + 18" (:29) and "= 31" further down; CI 31 + 18 |
| voro `docs/distributed_voronoi.md` | mostly the story of removed scripts; the shipped classes are in one sentence |
| voro `docs/performance_report.md` | points to a plan now in `archive/`; numbers undated |
| voro `.github/agents/scientific-coder.agent.md` | stale (CUDA code, no Kokkos) |
| `history/`, `archive/` in flow, dem, voro | history, marked so |

Entry points. User: the README in each; flow, dem, voro have a runnable start, but none has a page "from zero to a first result with units and a check". Agent: `CLAUDE.md` in each; good for rules, but flow's is 46 kB to read before the first edit.

What an agent must know that no file in the package says:
- which commit last passed on a GPU (no record file; only commit messages);
- that tests at np 3 (flow) and np 8 (dem) and the device-only gates are never run by CI;
- pnm: that a second extraction route exists, and which one a result came from;
- dem: that `step()` and `step_mpi()` are different engines under MPI, and that the VTI export is off;
- which core version the package is really developed against (CI and local use the checkout, the wheel uses the pin).

### 3.3 Three things that would help most

| | new user | agent |
|---|---|---|
| flow | refuse `step()` without `set_dt`, and give `dt`, `rho`, `mu`, `time` back; a field writer in the wheel; a table "feature, grid, MPI, GPU" for all of flow, like `vof.md` section 12 | a complete `doc/README.md` index; test counts generated instead of typed; a file with the last GPU battery |
| pnm | a page on which route to use (watershed or Morse) with one example each; reading what dem and flow write; one origin rule | Morse route in CLAUDE.md; a ctest of `verify_network_flow` with stored fields; the packing-ring data available to CI |
| dem | contact and wall forces, and ids, as getters; right VTI and radii; one stepper for one or many ranks | current test counts; remove `driver_distributed.py`; a test for each writer |
| voro | distributed `FlowSolver` in Python or a clear statement that it is absent; a VTU writer in Python; short README | a type stub and its test; a state file for open items; a CUDA record for the 12-26 changes |

## 4. Open items recorded by the packages

| what | where recorded | who notices |
|---|---|---|
| flow: conjugate scalar, particles in contact do not converge at R/h 8-32 | CLAUDE.md "Open items" 1 | heat transfer users |
| flow: Dirichlet inflow of scalars, first face off by gh/6; Koren scheme may be another kappa scheme | CLAUDE.md item 3 | accuracy studies |
| flow: cut-cell scalars at collocated open faces; exact bottom for the scalar multigrid | CLAUDE.md item 4 | collocated users, large runs |
| flow: multigrid repartitioning of middle levels at scale | CLAUDE.md, `DECOMPOSITION_AND_MULTIGRID.md` 2.8 | large runs |
| flow: coarsening aware of coefficient contrast | CLAUDE.md | two-phase runs |
| flow: collocated np >= 16 | CLAUDE.md | collocated MPI |
| flow: drag 9 % below van Wachem | CLAUDE.md | drag studies |
| flow: wall traction consistent with the reaction force | CLAUDE.md "PLANNED" | users of the traction |
| flow: collocated face field not migrated in a rebalance | CLAUDE.md | balanced collocated runs |
| flow: V8 collocated multiphase with solids | `doc/collocated_multiphase_solids_plan.md` | two-phase in beds |
| flow: layered two-phase case unstable at large viscous number; order along the interface | CLAUDE.md (sharp stress) | viscous two-phase |
| flow: `muscl_mixed` goes to a wrong limit, cause unknown | CLAUDE.md | only opt-in users |
| flow: `clang-format` skips six files for the parked branch `vof-w4` | `quality.yml:40-44` | agents |
| flow: physical units Phase 4 (retire cell units) | `doc/units_escalation.md`, units plan | everybody |
| flow: `check_decomposition.py` unusable above 100 ranks | `SCALING_ISSUES.md` #6 | cluster users |
| flow: old names `enable_vof_momentum(rho_gas=...)`, `hydro_force_torque` to be removed | NAMING.md | scripts |
| flow: `predict_hierarchy` argument names | NAMING.md | scripts |
| flow, gallery: contact angle -3.6 degrees above 90; drop frequency 4 % low; PCG stop test on a field at rest | peclet-examples `ISSUES.md:1235,1105,666` | two-phase users |
| pnm: public input for the distributed network solve | CLAUDE.md | MPI users |
| pnm: known limits of box-wrapping pores | `docs/network_solve.md:120` | small samples |
| dem: overlap projection in over-compressed beds; retry and convergence remedies | `docs/diagnosis_2026-12.md` 2, 3 | dense packings |
| dem: contact point refinement: several patches, PGS and friction path, moving walls, curved body-body targets | `docs/impulse_contact_point.md` 5b | shaped grains |
| dem: `solver_friction` load estimate uses a mixed frame | `contact_physics_followups.md` R-B7 | friction accuracy |
| dem: persistent overlap on thin-walled concave grains | gallery `ISSUES.md:825` | ring packings |
| dem: at-scale multi-GPU tuning | README "Status" | large runs |
| dem: Poisson restitution unticked | `ROADMAP.md:116`; **done** (`set_restitution_model('poisson')`, pytest `test_restitution*.py`) | - |
| dem: one-way shell detection | `contact_physics_followups.md:488`; **done** as an option | - |
| dem: body friction too weak | README:190; **done** by the register, except g = 0 and Jacobi | - |
| voro: exact gradient of the curved-wall cut; wall layer of PolyMesh not conforming | README (rungs A1, B3) | mesh optimiser, VTU users |
| voro: covolume scheme first order on unstructured meshes; DEC remedy shelved | README (C2a) | covolume users |
| voro: weights changed between steps, near-miss bound | `docs/DESIGN_NOTE_OUTSIDE_SEED.md` R5 | power-cell users |
| voro: CUDA SDF clip off by up to 22 % at 128/256 grids | `docs/archive/RELEASE_PREP_1.0-1.1.md:254`; state unknown | GPU with grid walls |
| suite: Lees-Edwards halo; VTI/VTP consolidation; shared IBM; cross-code harness | `ROADMAP.md:55,69,137` | all |

pnm and voro have no STATE or roadmap file of their own; their open items are only in the running text.

## 5. Searched, and not reached

Searched: all CLAUDE.md, README.md, the four CMakeLists, PecletDeps, pyproject and workflow files; the stubs (flow, dem, pnm) and voro bindings by name; all `throw`, `getenv`, `stderr`, TODO in `src/` and `include/`; the CI logs of the four tips; PyPI; the registers by keyword; commit messages since 2026-10 for GPU evidence; gallery titles, dates, ISSUES.md.

Not reached:
- numerics of any kernel; no convergence claim was repeated;
- the GPU and HIP runs themselves; GPU evidence is commit messages only, so an unrecorded run is possible;
- the flow diagnostics tier (156 methods) and the 212 study files one by one;
- whether every number in the design notes still holds;
- `init_mpi` misuse in dem was read in the source, not run on several ranks;
- content of the gallery pages beyond title, date and a few lines; notebooks were not run;
- effect of the missing contract-off flag in dem, voro, pnm;
- the Doxygen sites, containers for CPU and CUDA, open pull requests other than their titles (only dependabot).

## 6. Ten most important findings, in order

1. **dem `export_sdf` writes wrong coordinates** (stretched by r/(r-1), up to half a voxel off) [M]; no test. Every packing passed on by file is affected.
2. **flow runs with a built-in dt = 50 when `set_dt` is forgotten**, no message [M]; dem and voro raise. No read-back of dt, rho, mu, time.
3. **No GPU evidence for the present tips.** flow's last commits say CUDA was not run; voro's device changes of 12-26 record none; dem's last full battery is of 11-14. Device-only gates are skipped in CI. HIP has never run.
4. **MPI is switched on in four different ways.** In dem, `step()` after `init_mpi` runs one-rank physics on each rank without a message; voro has no distributed flow solver in Python; no package takes a communicator.
5. **dem gives no contact forces, wall forces, contact list or particle ids**, and writes one radius for all shapes of a mixture [M]. A restart is incomplete.
6. **pnm's `origin_zyx` is a cell centre, elsewhere origin is the corner** (half a cell); and pnm cannot read dem's VTI [M]. The file chain dem to pnm does not close.
7. **pnm's Morse route, most of its code, is absent from README and CLAUDE.md**; the distributed network solve is private.
8. **Set-up drift:** core pinned at 1.8.0 in flow and 1.3.0 in the other three; contract-off only in flow; voro without a type stub; dem's scikit-image undeclared; pnm Quality red on main.
9. **CI covers less than the counts suggest, and the counts in the documents are wrong:** flow np 3 and 41 dem np 8 tests never run; documents say 156/290, 78, 43, 14 where CI lists 343, 308, 49, 29. Zick-Homsy is not a ctest in flow.
10. **Documents:** 31 flow notes missing from the index, `help(peclet.flow)` calls it single-rank, dem's distributed example shows an abandoned scheme, flow's README offers a class the released wheel does not have.
