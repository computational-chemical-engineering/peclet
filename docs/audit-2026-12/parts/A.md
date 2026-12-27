# Audit part A: core, geom, morton, amr, coupling

> **Corrected later the same day** ([CAPABILITIES](../CAPABILITIES.md) counts where it differs): core passed 105 tests on CUDA on 18 November; morton's own Kokkos code is not compiled in the HIP image, only its headers;
> the resolved coupling has one physics check, on a gallery page; not only amr and coupling but every package with tests is tested against core main; `geom/sdf.hpp` is used by amr's Python module.

Read-only audit, 2026-12-27, of `origin/main`: core `d385bb0` (v1.8.1 + 24), geom `7495009` (v1.0.1 + 15), morton `b4cc5e9` (v1.0.2 + 12),
amr `29cd1c7` (v0.2.0 + 34), coupling `9daf8d2` (v1.2.0 + 14). Nothing was built or run. Paths are relative to the suite root.
"CI" = the last CI run on that commit, read with `gh run view --log`; all five are green. "prep log" = the logs of release 1.5.0 outside the
repositories (22/23 Oct 2026). "claimed" = a document says so and I found no test.

---

## 1. Capabilities

### core (`peclet-halo`, C++ headers `peclet::core`)

| Row | State | Evidence |
|---|---|---|
| OpenMP host | yes | CI job `kokkos-openmp`: 32 single-rank + 66 MPI tests pass |
| CUDA | partly | not in CI. Last recorded run: 53 plain / 68 Kokkos tests "host and CUDA" (`docs/archive/RELEASE_PREP_1.0-1.1.md:422`, Sept). For 1.5.0 the CUDA cell is "not run" (`docs/RELEASE_PREP.md:92`). The Kokkos build now has 124 tests |
| HIP | compiled only | headers compile through consumers in the HIP image; "Nothing has run on AMD hardware" (`docs/LUMI_STATE.md`, section 1) |
| MPI | yes, np 1, 2, 4, 8 (repartition 1 to 8) | ctests `grid_halo_np*`, `particle_halo_np*`, `stage_repartition_np1..8`; grid halo bitwise (`grid_halo_variants*`). CI excludes np 8 |
| Does not work under MPI | Kokkos + no-MPI is unsupported; stages need real MPI (stub lacks the collectives) | `core/CLAUDE.md`, section on `decomp/stage_*` |
| MPI on GPUs without CPU copy | partly | `grid_halo.hpp:130-146`: automatic only if the MPI reports CUDA awareness (OpenMPI query) and a probe passes; else env var. Not detected on LUMI (`docs/LUMI.md:39`). No GPU ctest record found |
| Load balancing | yes | weighted ORB, `test_particle_rebalance`, `test_aligned_weighted{,_mpi}` |
| Boundaries | periodic or open per axis; **Lees-Edwards: no** | no hit for `lees`, `edwards`, `BoxLE` in the five packages; `CONVENTIONS.md:30` describes it, `ROADMAP.md` Phase 1 lists it open |
| Physics modules | VoF kernels, cut-cell closures, SDF geometry, linear solvers, Anderson; no solver | `include/peclet/core/{vof,scheme,geom,solver}` |
| Precision | templates; `Real` = double; ghost closure weights float | `common/types.hpp`, `scheme/ghost_closure.hpp` |
| Checkpoint / restart | no | searched `checkpoint`, `restart`, `save_state` |
| Python API | only the particle halo (`ParticleMigrator`, `ParticleHalo`), host arrays. Grid halo, decomposition, solvers not bound. Stub yes, stub test yes (`python_stub_sync`) | `python/packaging/_halo.pyi` |
| Wheels | none; sdist `peclet-halo` 1.8.1; `peclet-core` 1.8.1 is a pure-Python shell | PyPI JSON, 27 Dec |
| Tests | plain 78 + 1 bench; Kokkos 120 + 4 bench; Python 11; no-MPI 22 | CI "Total Tests" lines (79, 124, 11, 22) |
| Validation | heat diffusion against serial and around a solid; body properties against formulas | `test_diffusion`, `test_diffusion_sdf`, `test_geom_body` |
| Examples | none in the package | tree listing |
| Performance | `bench_halo`, `bench_grid_halo` exist, no result stored in the repo. Halo effect on flow: 1323 to 759 ms/step at np 32 (`docs/ROADMAP.md`, Phase 8) | |
| Known open defects | VTI writer/reader ASCII only (`geom/vti_io.hpp:8`, the only TODO in the source of the five packages) | |

### geom (`peclet.geom`)

| Row | State | Evidence |
|---|---|---|
| OpenMP, CUDA, HIP, MPI, load balancing | not applicable: host only by design | CI job `no-mpi-no-kokkos` |
| Boundaries | none; flow applies periodic images itself | `_geom.pyi` |
| Modules | 9 leaf shapes, union / intersection / difference, instances, baking, mass properties | `geom_bindings_checks.hpp:88-104` |
| Precision | double; `bake` returns float32 | `_geom.pyi`, `bake` |
| Checkpoint | `encode()` gives flat arrays; no decode found in the Python API | `_geom.pyi` |
| Python API | one class. Grid SDF leaf and `rounded` shapes of core are not offered as a `kind` (searched the kind table) | same |
| Stub / stub test | yes / yes (`python/test_stub_sync.py`) | CI: 155 passed |
| Wheels | 25 wheels: Linux x86 and arm, Windows, macOS; cp310 to cp314 | PyPI JSON |
| Tests | 155 pytest cases, all input checks and stub. Correctness of the numbers rests on core's `geom_*` ctests and on the byte gate, **which CI skips** (gcc 15.2 runner against a gcc 14.2 reference) | CI log |
| Validation | tennis-racket page (gallery); core `test_geom_body` | |
| Examples | none in the package; 11 gallery pages use it | grep in peclet-examples |
| Performance | no number found | |
| Open defects | none recorded | |

### morton (`peclet.morton`)

| Row | State | Evidence |
|---|---|---|
| OpenMP host / CUDA / HIP | Kokkos bulk operations through `morton::kokkos` | `tests/kokkos/test_kokkos.cpp`; **the Kokkos test is in no CI job** (searched `ci.yml`). CUDA: one number, RTX 5080, undated |
| MPI, load balancing, boundaries, physics | not applicable | |
| Precision | integer codes up to 256 bit in C++; Python only 64-bit codes, dims 2 or 3 | `bindings/python/peclet/morton/__init__.py:85-110` |
| Python API | encode, decode, shift, neighbours, boxes. No range search (`bigmin`), no ancestor/child, no Z-step, no GPU arrays. Hand-written ctypes; **no stub** | same file |
| Wheels | 36, cp39 to cp314, Linux, macOS, Windows | PyPI JSON |
| Tests | 29 doctest cases (1.4 M assertions), 9 pytest; also under Intel SDE for AVX-512 | CI log |
| Validation | against libmorton and a bit-by-bit reference | `test_encode_decode.cpp` |
| Examples | none; no gallery page | grep |
| Performance | encode 1398 Mops/s (libmorton 1400), neighbour 2.5x faster than decode-encode; GPU 51 000 Mops/s | `morton/docs/EVALUATION.md:66-75`, `README.md:101` |
| Open defects | AVX-512 speed never measured on real hardware | `docs/ROADMAP.md`, "Remaining" |

### amr (`peclet.amr`, 0.x)

| Row | State | Evidence |
|---|---|---|
| OpenMP host | yes | CI gcc, clang, Debug: 131 tests registered, np 8 and bench excluded |
| CUDA | **partly; the released version does not compile with nvcc 13.4** | commit `ae970b1` (24 Oct): "no CUDA build of amr has compiled since" 23 Sept; the fix is after tag v0.2.0 (27 Sept). Last recorded CUDA battery: 99/100 (`RELEASE_PREP_1.0-1.1.md:426`, Sept). No battery found after the fix |
| HIP | compiled in the HIP image (`containers/hip.def:65`); never run | `LUMI_STATE.md` |
| MPI | yes, np 1, 2, 4, 8; np 1 bitwise, others to about 3e-7 | 21 distributed binaries; `amr_distributed_flow_np*`, `amr_distributed_seam_np*` |
| Does not work under MPI | staircase velocity multigrid: falls back to Jacobi **without a message** (`flow.hpp:965-970`); momentum multigrid is local to each rank, so iterations may grow; Python `Poisson` takes the serial octree only | `flow.hpp:960-985`, `_amr.pyi:158` |
| MPI on GPUs without CPU copy | through core's halo; not measured | `amr_mg_core_boundary.md:272, 683`: "Not measured: np >= 16, GPU" |
| Load balancing | yes, with fields | `amr_distributed_rebalance_np*` |
| Boundaries | **triply periodic only**; a wall must be an immersed solid; no inflow, outflow or pressure drop | `docs/ROADMAP.md` E2, `README.md:115` |
| Physics modules | Stokes / Navier-Stokes with cut-cell solids, constant properties. Scalar transport and Barnes-Hut exist as headers, used by tests only | grep `scalar_transport.hpp`, `barnes_hut` |
| Precision | double; ghost overlay weights float, no switch | `CONVENTIONS.md` section 3 |
| Checkpoint / restart | no. `set_velocity` / `set_pressure` accept arrays, but the tree cannot be reloaded and the face velocity `uf` cannot be set | `_amr.pyi:244`, `flow.hpp:1669` |
| Python API | Octree, DistributedOctree, Poisson, Flow. **Missing: drag or force on a solid**, scalar transport. Stub and stub test yes | grep `drag`, `force`, `scalar` in `_amr.pyi` |
| Wheels | none, sdist 0.2.0 | PyPI JSON |
| Tests | 32 single-rank + 84 MPI + 5 bench + 10 Python = 131 | CI "Total Tests: 131" |
| Validation | Zick & Homsy (`amr_drag`), Poiseuille order 2.00, Taylor-Green order 2.22 (`python_amr_tg_graded`), flow parity 4.4e-11 (`python_flow_parity`). The last two and the byte gate **do not run in CI** (bench label; skipped) | CI log; `docs/amr_*.md` |
| Examples | `python/example_amr.py`; no gallery page | grep |
| Performance | 64^3: 1942 to about 300 ms/step, host, 4 threads (Sept, `ROADMAP.md` C1); H100 bed log `docs/data/amr_bed_graded_d8_h100.log`; no multi-GPU number | |
| Known open defects | net momentum created at 2:1 faces with the default scheme (`CLAUDE.md:301`) | in work |

### coupling (`peclet.coupling`)

| Row | State | Evidence |
|---|---|---|
| OpenMP host | yes | CI: 91 passed, 1 skipped, 5 deselected |
| CUDA | `CfdDem` yes: ctest 3/3 (prep log, 23 Oct). `ResolvedCfdDem`: no record in the package | |
| HIP | compiled in the HIP image; never run | `containers/hip.def:64` |
| MPI | `CfdDem` np 1, 2, 4; fixed bed exact, moving 2e-8 to 6e-8 | six `tests/test_mpi_*.py`, all PASS in the prep log. **No CI job runs them and they are no ctests** (`tests/CMakeLists.txt:7`, `ci.yml` pytest `-k`) |
| Does not work under MPI | **`ResolvedCfdDem`: no MPI code and no refusal**; it puts only this rank's particles in the scene and calls `dem.step` | `resolved.py:175, 302`; grep `mpi` empty |
| MPI on GPUs without CPU copy | through flow and dem; not measured | |
| Load balancing | yes: one weight field, `rebalance(gamma)`; gamma = 1, not calibrated | `driver.py:29-32`; `test_mpi_rebalance.py` |
| Boundaries | `CfdDem` per axis, walls, inflow, outflow. `ResolvedCfdDem`: all or none periodic; the reaction force refuses domain boundary conditions, so a box whose walls are domain boundaries (not immersed solids) only has the traction force (about 30 % low) | `resolved.py` mixed-triple check; flow `src/flow_bindings_geometry.hpp:168-170` |
| Physics modules | 8 drag laws, porous and non-porous mode, resolved spheres of one radius. No lift, no heat or mass, no lubrication found | `drag.hpp`, `resolved.py` |
| Precision | grid double, particle data float32 | `driver.py` |
| Checkpoint / restart | no | search as above |
| Python API | complete (pure Python). **No stub, no `py.typed`** | tree listing |
| Wheels | none, sdist 1.2.0. `peclet-cu13[cfd-dem]` installs the CPU flow and dem over the CUDA ones | PyPI JSON; `RELEASE_PREP.md:13-16` |
| Tests | 11 test files: 6 MPI, 4 physics / filter, 1 input validation | listing |
| Validation | Stokes 0.1 to 0.2 %, Schiller-Naumann 1.4 to 1.6 %, Ergun 0 % and about 3 % porous (single-rank, in CI); gallery fluidized-bed, segregation, bubble injection, clustering, rotating sphere | |
| Resolved driver | the package tests only its arguments. Physics evidence is outside: flow `tests/study/sdf_campaign/{settling,rotation}_gate.py`, **which cannot run any more** (they pass `rho_f=`, `move=`, `periodic=True`, removed in 1.0.0), and the gallery page | `rotation_gate.py:110-112`, `settling_gate.py:125-126` |
| Examples | `examples/fluidized_bed.py`, 7 gallery files | |
| Performance | none in the package | |
| Known open defects | wrong text on `buoyancy=` (section 4); "`dem.get_velocities()` fails after a periodic CUDA step" (`README.md:220`; not verified, resolved driver calls it) | |

---

## 2. Uniformity

### Item 1. Constructor, domain, time step, MPI

| | Domain | Periodic | Time step | MPI |
|---|---|---|---|---|
| core Python | `(origin, extent, cells, periodic)`, all positional | 3 bools, required | none | always `MPI_COMM_WORLD`; `rebalance(positions, payload)` |
| core C++ | `Box{origin, length}`, `UniformGrid{box, cells}` with `resolution()`, `cellCentre()` | array of bool | | communicator argument |
| geom | `bake(root, origin, spacing, dims)`; `lo, hi` for mass properties | none | none | none |
| amr | `Octree(cells, *, lmax, origin, spacing or extent)`: canonical | `DistributedOctree(periodic=3)`, but `Poisson(periodic=bool)` (`_amr.pyi:158`); serial octree has none | constructor `dt=1e6` and `set_dt`; no `dt` read-back | another class (`DistributedOctree`), `MPI_COMM_WORLD`; `octree.rebalance(fields)` and `flow.rebalance_mpi(sdf)` |
| coupling | from flow | 3 bools | `fluid_dt=` in the constructor; no `set_dt`, no `dt` | detected from flow `has_mpi` and world size, `driver.py:276-283`; `rebalance(gamma)` |

Departures:
- **amr `Flow.step(mom_iters=100, pres_iters=60)`** (`_amr.pyi:313`): the canon is `step(n)`. `step(10)` runs one step with at most 10 iterations, and gives no message.
- amr `set_body_force(fx, fy, fz)` (`:222`), three numbers; elsewhere one 3-sequence. Recorded open in NAMING section 2.
- amr `set_cf_scheme(int)`, `set_advection_scheme(int)` (`:262, :267`); the canon is a string.
- amr `size` (`:477`), voro has `num_ranks`; `global_root_size`, `block_brick` have no counterpart.
- geom `dims` for `cells`; `num_nodes()`, `num_instances()` are methods, the canon says property (`geom_bindings.cpp:377, 384`).
- geom docstring uses "centre" next to argument `center`; core C++ `centre()`, `cellCentre()`, `faceCentre()` (`domain.hpp:49, 178, 188`).

### Item 2. Getters, shapes, units

- amr copies arrays out without `get_`: `velocity(c)`, `velocities()`, `pressure()`, `centers()`, `sizes()`, `levels()`, `codes()`, `face_field()`, `is_fluid()` (`amr_bindings.cpp:908-915, 1349-1363`). NAMING 1.2 asks `get_`; flow has `get_u`, dem `get_positions`. NAMING lists `centers` as canon in the amr table, so it contradicts its own rule.
- geom `bake` returns a **flat** float32 array (`_geom.pyi`, `bake`); CONVENTIONS section 6 says `(nx, ny, nz)` Fortran order, and dem now takes that 3-D array. The docstring still says the flat layout is what dem consumes.
- halo: `(N, 3)` and `(N, K)` float64, copies. `last_sent()`, `last_received()` are methods for stored counts.
- coupling: `update_void_fraction(pos)` and `compute_forces(pos, vel)` are public but take **internal index coordinates**, not physical ones (`driver.py`, docstrings). This is index-unit API.
- morton: returns tuples, uint64 codes; no overlap with the canon.
- Views: only through flow (`field_view`) and dem in coupling. amr and halo always copy to the host.

### Item 3. Errors

- core: `invalid_argument` 51, `runtime_error` 15, `logic_error` 8. **The ORB checks its contract with `assert` only** (`block_decomposer.hpp:111, 152-153, 166, 257-273`); in Release a wrong weight array or alignment is undefined behaviour (its own comment says so).
- amr: a bad number gives ValueError (checks header), a wrong shape or range gives RuntimeError (`amr_bindings.cpp:110, 144, 173, 195, 221, 435, 538, 541, 739, 976`). The test file fixes this split on purpose (`test_input_validation.py:230`).
- geom: ValueError and IndexError. coupling: ValueError and TypeError. morton: ValueError; missing library RuntimeError.
- Silent or nearly silent:
  - **amr `set_dt` after `set_solid`** stores the new dt only (`flow.hpp:549`). The next `step` uses rho/dt_new on the right-hand side (`:1351`) with an operator built with rho/dt_old (`:830`). The docstring warns; the code does not refuse.
  - amr setters marked "call before set_solid" (`flow.hpp:567-703`) accept later calls and do nothing until a rebuild.
  - amr falls back from ghost to aperture projection with a line on stderr only (`flow.hpp:861`); not visible in Python.
  - coupling `except Exception: self.mpi = False` (`driver.py:282`): a failed mpi4py import under mpirun gives uncoupled ranks without a message.
  - coupling warns (`warnings.warn`) for a too fine cell only if `radius` is a scalar (`driver.py:241-250`).

### Item 4. Environment variables

core, all in `halo/grid_halo.hpp:137-178`: `PECLET_CORE_GPU_AWARE_MPI` (old `..._CUDA_AWARE_MPI`), `PECLET_CORE_HALO_VERBOSE`, `..._HALO_TIMEOUT`, `..._HALO_SHM`, `..._HALO_SHM_GROUP`; transport or debug, bitwise neutral (gated by `grid_halo_variants_noshm*`). `cpu_budget.hpp:173-175` reads `KOKKOS_NUM_THREADS`, `OMP_NUM_THREADS`.
amr: `PECLET_AMR_PROFILE_SETUP`, `..._PROFILE_STEP`, `..._PROFILE_STEP_WINDOW`, `..._PRES_DEBUG` (debug). geom, morton, coupling: none. **No variable that changes a result was found.** core's five are listed in no single table.

### Item 5. Set-up

| | Test option (default) | MPI tests | Min. CMake / Python | Core pin |
|---|---|---|---|---|
| core | `PECLET_CORE_BUILD_TESTS` (ON), `PECLET_CORE_PYTHON_TESTS` (ON), Kokkos OFF by default | ctest, own `PinMpiexec` | 3.24 / 3.10 | |
| geom | none, plain pytest | none | 3.24 / 3.10 | v1.3.0 |
| morton | `MORTON_BUILD_TESTS` (ON) | none | 3.16 / 3.9 | |
| amr | `PECLET_AMR_BUILD_TESTS` (OFF) | ctest, copy of `PinMpiexec` | 3.24 / 3.10 | v1.3.0, CI uses core `main` |
| coupling | `PECLET_COUPLING_TESTS` (OFF), other pattern | by hand, `mpirun python test` | 3.24 / 3.10 | v1.7.0, CI uses core `main` |

- No package has a `CMakePresets.json`. Extras: none in the five; `[mpi]`, `[cfd-dem]` live in the metapackage.
- **The pinned combination that a user builds from the sdist is not what CI builds** (amr, coupling: core `main`). CI pins morton v0.2.1, the packages v1.0.1 (`core/.github/workflows/ci.yml:35`, `amr/.../ci.yml:46`), though the comment says "keep in lockstep".
- Vendored helper: `cmake/PecletDeps.cmake` has seven different versions (md5) in seven repositories.

### Item 6. Output

- core `geom/vti_io.hpp`: ASCII VTI, scalar and vector. No package uses it; dem, pnm, voro and amr each have an own VTK writer or reader (section 3).
- amr `write_vtu(path, name, field)`: ASCII, one scalar per file, one file per rank, no `.pvtu`, no level / rank field, no vector (`vtu_io.hpp:85-108`).
- geom, coupling, morton, halo: no output. Field names are the caller's.

### Item 7. Concepts of `INTERFACES.md`

| Concept | In code? | Used? |
|---|---|---|
| `Domain` | no concept; types `Box`, `UniformGrid` | **no package includes `core/domain.hpp`**; only `test_domain`. `CONVENTIONS.md:141` says every solver derives its spacing from it |
| `Decomposition` | no; `BlockDecomposer` | yes, by type |
| `Field` | no; duck-typed `bytesPerElem/pack/unpack` | yes |
| `HaloExchange` | no; `GridHaloTopology`, `GridHalo` | yes, by type |
| `SdfGeometry` | yes, named `Sdf` (`geom/sdf.hpp:100`) | concept constrains nothing outside its own header and tests; header used by amr |
| `ImmersedBoundary`, `Stepper` | no | no |
| `PythonModule` | text only | |

The file itself says it is a sketch, but uses the old namespace `tpx` in all seven signatures.

---

## 3. Structure and documents

### 3.1 Held twice, or in the wrong place

- core headers without any consumer (searched all files of eight packages, tests excluded): `domain.hpp`, `geom/vti_io.hpp`, `geom/grid_sdf.hpp`, `halo/particle_migrator_view.hpp` (the device migrator), `decomp/gather_by_global_id.hpp`, `decomp/morton_indexer.hpp`.
- Two sets of the same shapes in core: `Sphere`, `Box`, `HollowCylinder`, `Complement` in `geom/sdf.hpp:40-79` and in `geom/primitives.hpp:70-424`.
- VTK input/output four more times: dem `src/io.hpp`, pnm `src/pnm_bindings.cpp`, voro `fv/polymesh.hpp`, amr `vtu_io.hpp`, against core `vti_io.hpp`.
- Test support copied: `tests/test_util.hpp` and `test_skip_mpi.hpp` (core, amr); `PinMpiexec.cmake` (core, amr, dem); `state_hash.py` (core twice, geom, amr twice, plus flow, dem, pnm, voro); `SuiteNanobind.cmake` (umbrella, core, geom, identical).
- Argument checks written seven times: `{halo,geom,amr,flow,dem,pnm}_bindings_checks.hpp`, and in Python in coupling `_checks.py`.
- `ARCHITECTURE.md:84` describes a core module `ibm`; the code has `scheme/`. The repo `geom` is missing from its table of codes. `ARCHITECTURE.md:23` calls the resolved coupling "distributed when both are": **wrong** (section 1).
- amr `scalar_transport.hpp` and `barnes_hut.hpp`: code without a user. `flow_oracle.hpp` (957 lines) is a test oracle in the public include directory.
- coupling keeps the whole global grid on every rank: a weight array of `gnx*gny*gnz` doubles, passed to dem in every moving step, plus a global `Allreduce` at each rebalance (`driver.py:292, 763, 829-838`). At 1024^3 cells that is 8.6 GB per rank. No document names this limit.

### 3.2 Documents

| File | Judgement |
|---|---|
| core `CLAUDE.md` | current and rich, 311 lines; stale: CUDA path `cuda-13.2` (`:37`), "6 ctests" for Python (now 11), `:34` says 78 |
| core `README.md` | contradicts itself: 76/96, 72/87 ctests (now 78/120). `:179` "not yet adopted on the consumers' main branches": **wrong**, flow `src/mac_cutcell_mg.hpp` and amr `mg_stage.hpp` use the stages |
| core `docs/archive/` | history; the GPU-aware MPI recipe is there, the code comment points to the old place `core/docs/cuda-aware-mpi.md` |
| geom `README.md` | current; the example has `...` as arguments and cannot run. No `CLAUDE.md`, no list of shapes outside the docstring |
| morton `CLAUDE.md`, `DEVELOPMENT.md` | current except `cuda-13.2` (`DEVELOPMENT.md:152`) |
| morton `docs/ROADMAP.md` | stale: "next release is 1.0.0" (`:13`), "AMR lives in core/" (`:15`), oracle path in core (`:46`), "PyPI publishing still pending" (`:32`) |
| amr `CLAUDE.md` | current; test counts 116/129 (now 131), `cuda-13.2` (`:67`) |
| amr `README.md` | stale: 124 ctests (`:3`); "sibling-merge and repartition stages" open (`:116`), done 24 Sept by `ROADMAP.md` C1 |
| amr `docs/ROADMAP.md` | good single page, position of 23 Sept. **Does not list the momentum defect**, the CUDA gap or missing force output. Half of its text is finished items |
| amr `docs/amr_collocated_projection.md` | the build recipe `:112-120` is from before the split (`cd core`, target `amr_bindings`); "Open / next" item 2 was done in Sept |
| amr `pyproject.toml:36` | "Production/Stable", README says "0.x, under active development" |
| coupling `README.md` | the only document; long, detailed. Links to `../docs/MULTIPHYSICS_PLAN.md`, `ANALYTIC_SDF_GEOMETRY.md` (`:12, :98`): both moved to `archive/`. No roadmap, no `CLAUDE.md` |
| umbrella `CLAUDE.md:195`, `DEVELOPMENT.md:78` | copy command for coupling omits `_checks.py`; the package then does not import. CMake already copies all four files |
| `NAMING.md:3` | "seven repos and seven packages"; there are nine |
| `CORE_BOUNDARY.md` header | "proposal, nothing here is implemented"; the split shipped in 1.2.0 |
| `decisions/core.md:469` | Anderson "implementation pending"; shipped in core 1.4.0 |

Entry points. New user: core, morton, amr, geom: README; coupling README starts well but has no minimal script. Agent: core, morton, amr have `CLAUDE.md`; **geom and coupling have none**, and there is no decision file for geom or morton.
What an agent must know that no file (or only a hidden place) says:
- which tests CI never runs: np 8, all coupling MPI tests, Kokkos morton, byte gates (skipped by compiler version), flow parity;
- the date and commit of the last CUDA run per package;
- that `ResolvedCfdDem` is single-rank;
- that sdist pins differ from CI.

### 3.3 What would help most

| Package | New user | Agent |
|---|---|---|
| core | a C++ example (decompose, exchange, step); a Python halo example; one correct test count | a list of headers with their consumers; a table of env variables; a record of CUDA runs |
| geom | a runnable first example with a picture; a table of the shapes with sketches; `bake` returning a 3-D array | a `CLAUDE.md` (what lives in core, how to change both); a physics test in this repo; a byte gate that runs in CI |
| morton | a "when to use it" example (neighbour list); a stub; range search in Python | a corrected roadmap; a Kokkos CI job; one line that core, amr and voro use it |
| amr | force and drag on a solid; walls and inflow or outflow; a gallery page | the momentum defect and CUDA status in the roadmap; a guard in `set_dt`; strings and `step(n)` as in flow |
| coupling | a 30-line first example; the right buoyancy text; a statement of what runs under MPI | a `CLAUDE.md` with build and test recipe; MPI tests as ctests in CI; repaired resolved gates |

---

## 4. Open items

| Item | Recorded | Who would notice |
|---|---|---|
| core: Lees-Edwards halo | `docs/ROADMAP.md` Phase 1 | shear flow in dem, voro |
| core: binary VTI, VTP, one shared reader | `ROADMAP.md` Phase 2, `vti_io.hpp:8` | users with large fields |
| core: shared IBM library | `ROADMAP.md` Phase 6 | maintainers. Partly done: `scheme/` |
| core: Anderson "implementation pending" | `decisions/core.md:469` | **done**, core 1.4.0 |
| core: remove shell `peclet.core` at 2.0.0 | `CORE_BOUNDARY.md` step 3 | old scripts |
| core: GPU-aware MPI detection outside OpenMPI | `LUMI_STATE.md` fact 3 | LUMI users |
| morton: AVX-512 timing, wider SIMD, MSVC dispatch | `morton/docs/ROADMAP.md` | few |
| morton: radix sort, GPU arrays in Python, GPU CI, Hilbert | same | GPU users |
| morton: "PyPI publishing pending" | same, `:32` | **done** (1.0.2) |
| amr: momentum at 2:1 faces | `amr/CLAUDE.md:301`; not in the roadmap | anyone with multiphase or long periodic runs; in work |
| amr: A2 aperture pair, A3 cut cells under advection (1.6e-4) | `amr/docs/ROADMAP.md` A | parity users |
| amr: re-take the mixed-band numbers after the A5 fix | same, A5 | readers of the +0.256 % figure |
| amr: A'1 string selectors, A'3 automatic solver choice | same, A' | Python users |
| amr: B1 mixed-level band accuracy, B3 sub-face closures, B6 | same, B | accuracy studies |
| amr: B4 corrected pressure gradient | same | parked with a trigger |
| amr: iteration growth, bottom threshold, WO8 velocity multigrid | same, C1 | large runs |
| amr: C2 set-up cost with a Python SDF (over 1 h 43 min at 11 M leaves) | same | users with shapes other than spheres |
| amr: D1 cluster runs, D2 `rho` / `max_samples`, D3 adapt during run | same, D | decision of the maintainer |
| amr: E1 validation page, E2 boundary conditions | same, E | new users |
| amr: exact momentum multigrid across ranks | `flow.hpp:965-970` | runs at large np. Not in the roadmap |
| amr: `set_body_force` form | `NAMING.md` section 2, amr table | users of two packages |
| amr: README "stages open" | `amr/README.md:116` | **done** 24 Sept |
| coupling: buoyancy text is reversed | repaired on a branch, **not on main** on 27 December | anyone who follows the docstring: settling force wrong by rho_p/(rho_p - rho), or buoyancy counted twice |
| coupling: porosity-field methods (filter, kernels, PDE) | `docs/ROADMAP.md` Phase 6 (user request 8 Oct) | beds with cells near the particle size |
| coupling: calibrate gamma | `driver.py:29-32` | large runs |
| coupling: `peclet-cu13[cfd-dem]` installs CPU packages | `RELEASE_PREP.md:13-16` | GPU users of pip |
| coupling: viscous form with eps, implicit particle drag, kernel width | `README.md:240` | stiff moving beds |
| coupling: a wall traction that agrees with the reaction | `decisions/coupling.md:208` | wall-bounded resolved runs |
| coupling: unstable dilute settling at np > 1 | `README.md:214` | users of that set-up |
| coupling: `dem.get_velocities()` on CUDA | `README.md:220` | resolved driver on GPU; age unknown |
| coupling: GraphAMG with domain boundaries | `decisions/coupling.md:96` | listed as one of three fixed bugs in the entry at `:309`; not verified |

---

## 5. End

Searched: file trees, README, `CLAUDE.md`, roadmaps, CI and release workflows, stubs, bindings, all `throw`, `getenv`, TODO/FIXME; includes of core headers in all packages;
CI logs, PyPI JSON; `docs/decisions/{core,amr,coupling}.md` by headings and by words for open items; release records; gallery by grep.

Not checked: nothing was compiled or run. Not known: whether amr and geom at their pins (core v1.3.0) still build from `main`; whether amr main passes on CUDA today;
the detailed open lists inside the long amr notes (`amr_mg_depth` 11, `amr_mg_core_boundary` 9, `amr_cf_flux_gate` 11, `amr_cf_convective` 10, `amr_anisotropic` 10) were located, not read item by item;
the C++ of the solvers, only the interfaces; ROADMAP of the umbrella against the code of group B; whether the CUDA defect of `dem.get_velocities()` still exists; the pages on the web site.

### Ten most important findings

1. `ResolvedCfdDem` has no MPI support and does not refuse; `ARCHITECTURE.md:23` says it is distributed. Under mpirun each rank would see only its own particles.
2. The physics of `ResolvedCfdDem` has no working test: the package tests arguments only, and the two gate scripts in flow use argument names removed in 1.0.0.
3. The docstring of `buoyancy=` in `ResolvedCfdDem` is reversed on main and in the released 1.2.0; following it gives a wrong particle weight. The fix waits on a local branch.
4. CUDA is tested by hand and rarely: amr 0.2.0 on PyPI does not compile with nvcc 13.4, nobody saw it for a month, and no CUDA battery of core or amr is recorded after September.
5. amr creates net momentum at coarse-fine faces with its default scheme. The defect stands in `CLAUDE.md`, not in the roadmap or README.
6. amr cannot be used for most applications yet: only periodic boxes, no force on a solid in Python, no restart.
7. amr traps in the interface: `step(10)` limits iterations, not steps; `set_dt` after `set_solid` gives an inconsistent step without an error.
8. CI has gaps that no document lists: all coupling MPI tests, np 8, Kokkos morton, the byte gates (skipped, compiler differs), flow parity; and it builds core `main`, not the pins that users get.
9. The shared layer is less shared than the documents say: `UniformGrid`, the VTI reader, the device migrator and three more core headers have no user; VTK code exists in five packages, argument checks in seven.
10. `CfdDem` under MPI holds the global grid on every rank and hands it over each moving step; this limits large runs, and is not documented.
