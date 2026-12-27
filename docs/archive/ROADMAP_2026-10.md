> **Archived 2026-12.** The plan record of phases 0 to 8 (June to October 2026). The current plan is [ROADMAP](../ROADMAP.md).

# Suite Roadmap

> Status: **historical plan record.** Phases 1–7 (decomposition, async halo engine, GPU support,
> Python bindings, dynamic load balancing) are **done**; what remains here is at-scale multi-GPU
> tuning. The *active* work list for the next release is
> [QUALITY_PLAN.md](../QUALITY_PLAN.md) — start there, not here.
>
> Long-term plan to give the suite a shared MPI block decomposition with
> efficient asynchronous ghost-layer exchange, common SDF/IBM, GPU support, and Python bindings — while
> keeping each method its own code. See [ARCHITECTURE](../ARCHITECTURE.md) for the layering.
>
> **Kokkos is canonical.** flow (`flow`), pnm, dem (`dem`, ArborX broad-phase), and core all build on
> Kokkos (CUDA/HIP/OpenMP). See [PORTABILITY](../PORTABILITY.md) for the backend/toolchain contract.

## Guiding decisions

- Shared **`core`** library repo; method codes stay separate repos depending on it.
- **C++20 host & Kokkos device; `morton` pins C++17** (see [STYLE](../STYLE.md)).
- **Keep computation on the device; minimize host↔device movement** — the cross-cutting plan for
  migrating remaining host-only compute to Kokkos and removing avoidable data movement is in
  [DEVICE_RESIDENCY_PLAN](DEVICE_RESIDENCY_PLAN.md).
- One `HaloExchange` interface, two engines (NBX for dynamic, persistent-neighbor for static),
  GPU-aware. CPU-correct first, then GPU.
- First solver wired in: **flow** (most grid-native). `morton` is a core dependency.

## Phase 0 — Foundations (DONE)

- [x] Architecture, conventions, style, interfaces, roadmap documents (`suite/docs/`).
- [x] Link the documents from the top-level `suite/CLAUDE.md`.
- [x] Scaffold `core`: header-only C++20, CMake ≥3.24 with install/export target
      (`peclet::core::core`/`peclet::core::halo`), `include/peclet/core/{common,decomp,halo}/` layout, `.clang-format` from
      `voro`, auto-detects `morton`. Git repo initialized.
- [x] Extract the reusable code from `block_decomposer` into `peclet::core::decomp` + `peclet::core::halo` (ported &
      modernized): `BlockDecomposer` (+`ownerOf`), `BlockIndexer`, the `MPISync` NBX engine.
      (`GhostLayers`/`CellList` superseded by the owner-based `GridHalo`; `PbsCommon` → `common/types`.)

## Phase 1 — Halo engine v1 (CPU) (DONE except noted)

- [x] `GridHalo` with **topology/exchange separation** and **field-agnostic pack/unpack** (one path
      for grid fields and particle arrays via `GridFieldView` / the migrator).
- [x] `NbxEngine` (canonical NBX consensus) for dynamic/sparse; `GridHalo::exchangePersistent`
      (dist-graph + `MPI_Neighbor_alltoallv`) for static grid halos.
- [x] **Compute/comm overlap** API (`start` → compute interior → `wait`).
- [x] Port `BlockDecomposer`/`BlockIndexer` (x-fastest indexing per CONVENTIONS).
      [x] morton-based Z-order indexing option — `peclet::core::decomp::MortonIndexer` (`decomp/morton_indexer.hpp`,
          guarded `PECLET_CORE_HAVE_MORTON`): `codeOf`/`multiIndex` + Morton-space `neighborCode`, device-callable
          (`MORTON_HD`→`KOKKOS_FUNCTION`). The cache-friendly alternative to x-fastest (which stays the
          convention). Serial ctest `morton_indexer`. *(morton itself now ships a portable Kokkos backend;
          `voro`'s device tessellator also consumes `morton::Morton` for its Z-order grid ordering.)*
- [x] **Particle migration** (`ParticleMigrator`) — Lagrangian path, landed early (Phase 4 item).
- [x] Correctness tests under `mpirun -np {1,2,4,8}`: serial decomposition tiling/ownership; grid-halo
      vs analytic field (NBX≡persistent, periodic/open/mixed); particle migration conservation over
      random-walk steps; **end-to-end distributed diffusion vs serial reference**. Microbenchmark:
      NBX vs persistent weak scaling (persistent wins for the static pattern). **13/13 ctest pass.**
      [ ] Lees–Edwards halo variant (deferred to voronoi integration).
      [ ] Replace broken `Pbs`/`main.cpp` demo + finish/delete `NbrList` (in the old `block_decomposer`
          repo; lower priority now that the core supersedes it).

## Phase 2 — GPU-aware halo + unified geometry (halo done; geometry next)

- [x] GPU-resident halo (`peclet::core::halo::GridHalo`, `grid_halo.hpp` + `grid_halo_topology.hpp`): portable
      (Kokkos: CUDA/HIP/OpenMP) on-device pack/unpack/self-copy, **host-staged** MPI of the compact halo
      buffers (the full field stays on the device; opt-in GPU-aware via `PECLET_CORE_GPU_AWARE_MPI`). Validated
      bit-for-bit against the CPU path, np=1,2,4.
- [x] `geometry/SDF`: analytic primitives (`Sphere`, `Box`, `HollowCylinder`, `Complement`) + sampled
      `GridSdf` (trilinear) behind the `peclet::core::geom::Sdf` concept, shared sign convention, generic
      finite-difference normal, `sample()` to bake analytic → grid. Unit-tested.
      [x] VTI (.vti ImageData) ASCII read/write for sampled fields (`vti_io.hpp`), round-trip tested.
      [ ] binary/base64 "appended" VTI (existing files) + VTP; consolidate flow/packing readers.

## Phase 3 — Wire in flow (first Eulerian consumer) (working distributed solver)

A **complete distributed incompressible Navier–Stokes solver** is built on core and
validated; see the "MPI / flow" section of `flow/CLAUDE.md` for the current details. Opt-in
`-DCFD_BUILD_MPI=ON`; the production `pnm` module is untouched.

- [x] `flow/src/mac_halo.cuh` (`MacGridHalo`) — ORB decomposition + ghost exchange (width 1/2) for
      `double` MAC cell-fields, on `peclet::core::halo::DeviceGridExchange`. Validated against cfd's own `get_idx`
      stencils.
- [x] *(historical file names — the `.cuh` TUs below became Kokkos `.hpp` sources in 2026-06)*
      `flow/src/staggered_advection.cuh` — cfd's exact staggered Koren TVD advection (momentum-
      conserving), templated accessor for full-grid / local-block.
- [x] `flow/src/distributed_stokes.cuh` (`dstokes::DistributedStokes`) — reusable solver: implicit
      diffusion (RB-GS) + Chorin projection + optional nonlinear advection + body force + SDF solids
      (no-slip masking) + `gather_to_root` → VTI. Full Navier–Stokes.
- [x] Validated **cell-for-cell vs serial** and against analytics (Taylor–Green ~2e-15, Poiseuille,
      NS-around-solid), **36/36 ctests real multi-rank np=1,2,4**.
- [x] **Distributed Navier–Stokes solver (done):** the full cut-cell IBM + MG-PCG step runs
      multi-rank, bit-exact to single-rank — extended-block state/scratch + MPI global reductions
      (`max_abs`, `remove_mean`, pressure pin) + distributed **multigrid** (restriction/prolongation
      across blocks) + Robust-Scaled cut-cell IBM. `tests/kokkos_mpi`, 18 ctests np=1,2,4 (gated
      `PECLET_FLOW_MPI`).

## Phase 4 — Wire in dem (Lagrangian)

Concrete plan (dem's data is SoA `float4` arrays — `d_pos` [.xyz pos, .w inv_mass], `d_vel`,
`d_quat`, `d_ang_vel`, `d_inv_inertia`, `d_scale`, `d_shape_ids` — with `domain_min/max`, periodic
flags, and existing ghost-particle infrastructure `num_real`/`d_top_ghost`). The shared
`peclet::core::halo::ParticleMigrator` (validated in core) and block decomposition map directly:

- [x] **Step 1 — migration (done):** `dem/mpi/test_particle_migration.cpp` (removed in dem `ae88d3e`; the migration is now gated by `dem/tests/kokkos_mpi/test_migrate_mpi.cpp`) decomposes the
      periodic domain, builds a `DomainMap` from packing's domain+periodicity, and migrates
      packing-style particles (full SoA record as opaque payload) with `ParticleMigrator`. Conservation
      + correct placement validated over random-walk steps, np=1,2,4. Standalone build
      (`dem/mpi/`), decoupled from the dem (Kokkos+ArborX) build. Branch `mpi-integration`.
- [x] **Step 2 — ghost particles (done):** `ParticleMigrator::gatherGhosts(rcut)` gathers copies within
      one interaction radius of each block boundary (periodic images handled) for a local ArborX
      broadphase. Rigorously validated vs a brute-force reference in core's
      `test_ghost_particles_mpi` (np=1,2,4,8), and exercised on packing's layout.
- [x] **Per-step distributed loop (done):** `dem`'s `step_mpi` runs predict → migrate → gather ghosts
      → local ArborX broadphase + narrowphase + XPBD solve, with periodic **load rebalancing**
      (`enable_mpi_step(rebalance_every=…)` / `Sim.rebalance()` — SoA ownership migration on the
      weighted ORB). Validated in `tests/kokkos_mpi` (6 ctests).
- [x] Decision (resolved): the distributed step lives inside the `dem` module itself
      (`enable_mpi_step`), driven from Python under `mpirun` — no separate C++ driver.
- [ ] **Event-level (Poisson) restitution** for the impulse solver: per-pair compression-impulse
      bank (warm-carried like λt/posImpulse), released as a budget-capped separation-velocity
      target during unloading. Closes the structural rebound gap of per-substep Newton
      restitution on multi-substep impacts (25k Dosta impact: e_eff ≈ 0.13 with the multilevel
      stabilizer vs ≈ 0.40 for MUSEN/Hertz) and should lift the drum-amplitude residual.
      Bookkeeping is per-contact local (GPU-trivial); the care items are the energy-bomb gate
      (bank kinetic compression only) and binary-impact exactness (test_colored_gs contract).

## Phase 5 — voro (mixed) + Python parity

- [x] Add nanobind bindings (Kokkos device module) — first Python surface for voro, on the shared
      zero-copy bridge, following the binding conventions.
- [x] Block decomposition + ghost particles (one interaction radius) so boundary Voronoi cells close
      correctly — `VoronoiHalo` / the distributed moving tessellation on the core particle halo
      (`PECLET_VORO_MPI`), validated against the single-rank tessellation; device-packed ghost exchange.
- [x] `FlowSolver`: covolume / collocated Navier–Stokes on the Voronoi mesh (2026-09; see
      [VORONOI_METHODS_PLAN](VORONOI_METHODS_PLAN.md) for the open method items).

## Phase 6 — Consolidation

- [ ] Promote the common **IBM** library; share cut-cell machinery between Eulerian solvers.
- [ ] Cross-code verification harness (same SDF geometry through CFD + packing + voronoi).
- [x] Unified Python packaging + CI templates across all repos: one `peclet.*` namespace, family
      releases on PyPI (CPU + CUDA wheels, `peclet` / `peclet-cu13` metapackages), per-repo
      `ci.yml` / `docs.yml` / `release.yml`, GHCR containers — see [RELEASE](../RELEASE.md).
- [x] **CFD-DEM coupling** as its own package (`peclet-coupling`): unresolved volume-averaged
      (`CfdDem`) and resolved cut-cell (`ResolvedCfdDem`) drivers over `flow` + `dem`, distributed
      when both are (see [MULTIPHYSICS_PLAN](MULTIPHYSICS_PLAN.md)).
- [ ] **Porosity-field methods for unresolved CFD-DEM — investigate, then implement properly**
      (user request 2026-10-08). Today ε is a trilinear deposit, optionally followed by explicit
      diffusive sweeps (`smooth_length`, MFIX `DES_DIFFUSE_WIDTH`); at h ≈ d_p the deposit is not a
      volume filter and can drive a cell's ε towards 0, which is why `eps_min` exists (now only a
      0.05 division guard — register, coupling: "the void-fraction floor eps_min is a division
      guard"). Candidates to compare as selectable methods:
      (a) deposit + smoothing filter (the current path, made a first-class option);
      (b) smoothed delta-function kernels — Peskin-type (3-/4-point, Roma–Peskin) and the
      Deen et al. kernels — with kernel width decoupled from the fluid cell;
      (c) a diffused field from solving a PDE — implicit diffusion over a physical length
      (Capecelatro–Desjardins / Sun–Xiao style), on device and MPI-distributed through the existing
      MG.
      Criteria: grid independence at h/d_p from ~1 to ≥ 4, volume conservation, wall handling
      (the current deposit is wall-aware), positivity of ε without the floor, cost per step, and
      drag accuracy against the fixed-bed Ergun and the moving-bed tests. Design through the
      architect before implementing.
- [ ] Reconcile remaining divergences (namespaces, C++ standard, dep management).

## Phase 7 — Dynamic load balancing (cross-cutting infra) — DONE

Both consumers create *non-uniform* work that the equal-cell-count ORB does not balance:
**AMR** dynamically refines (a feature refined into one block leaves that rank heavier — see
`docs/archive/AMR.md`, `distributedAdapt`), and **dem** packs particles densely (particle counts per block
drift far apart). The fix is the same primitive for both, so it lives in `core`.

- [x] **Weighted ORB** — `peclet::core::decomp::BlockDecomposer::init(numBlocks, globalSize, weights)`. The split
  position is chosen on the integer cell boundary whose **cumulative weight** along the largest axis is
  closest to the sub-block's target fraction, balancing total weight per block instead of cell count.
  Factored through a shared `splitPosition()` helper so the unweighted `init()` is byte-identical and
  equal weights reduce to it bit-for-bit. (`test_decomposition`.)
- [x] **AMR rebalance** — `peclet::core::amr::DistributedOctree::rebalance(fields)`. weight = octree leaf-count per
  global root cell (SUM-Allreduce) → weighted re-decompose → migrate leaves (global Morton code + level)
  **and field columns** to new owners over NBX → rebuild each rank's local octree (`BlockOctree::assign`)
  + swap in the new decomposition/block geometry. A pure migration of the *same* global mesh: exactly
  conservative, field bit-identical. (`test_amr_distributed_rebalance_mpi`, np=1,2,4,8: WORLD==SELF mesh
  + field, Σ V·f + leaf count conserved, max/mean imbalance drops.)
- [x] **Lagrangian rebalance** — `peclet::core::halo::rebalanceByParticleCount(dec, mig, pos, payload, …)`: bin
  particles onto the grid → weighted re-decompose in place → migrate with the existing
  `peclet::core::halo::ParticleMigrator`. The dem consumer (`ParticleHalo::rebalance`) packs the committed
  SoA, migrates ownership, and re-uploads; wired into `demStepMpi` via
  `enable_mpi_step(rebalance_every=N)` / the `rebalance()` binding. (`test_particle_rebalance` np=1,2,4,8;
  dem `tests/kokkos_mpi/test_rebalance_mpi` np=1,2,4 on OpenMP + CUDA/Blackwell.)
- [x] **Python**: `peclet.core.mpi.Migrator.rebalance()` (core, mpi4py) and `Sim.rebalance()` /
  `enable_mpi_step(rebalance_every=…)` (dem) expose it; validated count-conserving with an imbalance drop.

## Phase 8 — At-scale multi-GPU tuning (2026-08 status)

The "remaining work is at-scale tuning" phase now has measured campaigns behind it
(peclet-examples `benchmarks/porous-scaling` + `parallel-scaling`, Snellius gpu_h100 1→32):

- [x] **Coarse-level solve**: agglomerated bottom fixed on the IBM path (per-component null-space
      projection) and promoted to the default, gated to singular operators (flow `3493a89`;
      [DECOMPOSITION_AND_MULTIGRID](../DECOMPOSITION_AND_MULTIGRID.md) §2.7).
- [x] **Porous-bed weak-scaling + permeability study** — cut-cell iterations flat to 537 M cells;
      refine ladder: cut-cell/ghost k∞ agree to 0.1 %; study page live in peclet-examples.
- [x] **Communication scaling** ([COMMUNICATION_SCALING](COMMUNICATION_SCALING.md)): the porous
      35 % weak-efficiency toll diagnosed as latency-bound halo events; halo–compute overlap in
      every distributed RB-GS sweep + communication-avoiding smoothing (2-deep ghosts, one
      exchange per RB pair, `PECLET_FLOW_CA`) shipped bit-exact — np=32 cut-cell 1323→759 ms/step,
      **35 % → 62 %** weak efficiency, numerics identical to every digit.
- [x] **dem H100 packing corruption** root-caused by a 7-round on-cluster probe ladder +
      compute-sanitizer: `ensureCapacity` missed `materialId` → silent OOB ghost-slot writes with
      allocator-layout-dependent damage (dem `17288f8`). Voxel-fraction gates remain at both ends
      of the packing→flow pipeline.
- [x] **FoxBerry head-to-head scaling** (`peclet-examples/benchmarks/foxberry-scaling`, 384³,
      genoa 24→1536 ranks): peclet 8.0–9.4× faster than FoxBerry single-phase, 3.9–5.7× on the
      packed bed; near-linear to 384 ranks, 67 % at 1536 with the whole loss algorithmic (time
      per iteration scales at 156 %). Surfaced six issues, prioritized in
      [SCALING_ISSUES](../SCALING_ISSUES.md) — the top two are correctness, not performance.
- [ ] **Open**: fat-block ablation rung (512³ cells/GPU, script ready); ghost-projection march
      instability at large elongated rungs + ghost hardening phases B/C
      (`flow/doc/history/ghost_hardening_plan.md` — active); warmstart divergence on steady marches;
      anchored-path (outflow) agglomerated-bottom floor (open problem 3); dem main build has no
      ctests — a memcheck'd periodic-packing smoke test is the suggested CI gate.

## Cross-cutting / ongoing

- Keep `morton` as the spatial-index primitive; adopt its octree where hierarchical indexing
  helps. **Integrated (2026-06-22):** `morton` ships a portable Kokkos backend and is consumed
  through the Kokkos-MPI build by `core` (`MortonIndexer`) and `voro` (device
  tessellator Z-order grid ordering); raw CUDA in `morton` retired.
- Each phase lands with tests + docs; no method depends on another method (dependencies point down).
