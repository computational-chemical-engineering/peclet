# Changelog

All notable changes to the peclet suite are documented here. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project aims to follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### LUMI and the HIP image

- **Release 1.5.0 built from source runs on LUMI-G** (AMD MI250X; one node, small tests): the first run of peclet on AMD GPUs.
  `tools/hpc/install_lumi.sh` can build on a CPU node (`GPU_CHECK=0`), loads the GPU library of Cray MPICH when Python starts, and runs with
  the MPI it was built with ([docs/LUMI.md](docs/LUMI.md)).
- **Known fault: the published `peclet-hip` image of 1.5.0 does not work.** Its flow, dem, voro and pnm modules lack symbols and
  cannot be loaded. The image build now loads every module and fails if one is broken (`tools/release/check_modules_load.py`).

### `peclet-voro` 1.0.5

No public Python name is added or removed. `diagnostics.build_report()` has one new key, `degenerate`.
The wheel builds against core v1.8.1 (was v1.3.0).

#### Fixed

- **Boxes that are not cubes.** After a `step` (`Tessellation`, `Simulation`, `DistributedTessellation`), and in `energy_forces` and
  `FlowSolver`, the nearest image of a neighbor was taken with one box length on all three axes (for the forces of weighted cells,
  with `Lx`). The geometry across the other periodic boundaries was wrong; `FlowSolver` runs in such boxes gave NaN. Each axis now
  has its own length.
- **Boxes with few search cells on an axis** (fewer than 7 on the shortest): a few cells could lack a neighbor, without a warning.
  Those cells are now built again from all seeds within half the shortest box length plus one search cell.
- **A warning for cells that are not certified** now comes from `Tessellation.build` and `step`, `FlowSolver`, `Simulation` and
  `DistributedTessellation`: a cell that reaches beyond half the box or beyond the examined seeds, or that is over a capacity.
  `build(strict=True)` raises instead.
- **Power cells with the seed outside** were returned empty, with zero volume, although they exist. They are now built.
  A power cell that is really empty is exact: it is counted as `buried` in `build_report()`, no longer warns or raises, and `step`
  looks for it again each time.
- **Exactly cospherical seeds** (for example an exactly mirrored seed set): `build` could return a wrong partition with a clean
  status (total volume off by 2e-2), or overflow. A topological rule now decides these cuts; `build_report()['degenerate']` counts
  the cells it decided (they are valid, and `strict=True` does not raise for them). Seeds in general position give the same results
  as before.
- **Weighted tessellations in `energy_forces` and `FlowSolver`** were re-published with Voronoi bisectors in place of the radical
  planes, that is with Voronoi geometry on the power topology.
- **Facet connectors and volume derivatives of weighted cells** were scaled by a factor that depends on the weights. This also
  entered `optimize_volume_mesh` with weights, which in a test case of 500 seeds now converges (maximum volume error 2.2e-15) where
  it was at 1.0e-4 after 20 iterations.
- **Results that depended on the thread count or the run.** Tessellations and face meshes built with several host threads could
  differ in the last digits and in the order of facets; `energy_forces` and `minimize_interface` differed in the last digits between
  runs on a GPU and between thread counts on the host. These now repeat bit for bit.
- **`optimize_pore_mesh` on a GPU** aborted. It now runs.

#### For C++ users

- On CUDA, the SDF clip of cells with capacity 128/256 gave wrong volumes (nvcc drops the `=` copy of so large a cell). Cells are
  now copied slot by slot. The Python module does not use this capacity.
- The facet arrays of a cold build are stored in cell order; read them through the per-cell offsets.
- `fv::GhostExchange::exchange`: a rank that sends and has no ghost cells now takes part.
- Code-health changes restructure the sources and do not change results.

#### Known limitations

- The default method of `optimize_pore_mesh`, `graphamg`, is sensitive to rounding: the optimized positions on a GPU and on the
  host differ by up to 2.2e-4 of the box.

### `peclet-core` 1.8.0, 1.8.1

#### Added

- **`vof/plic_regions.hpp`** — the PLIC area fractions of the planar MAC stress regions (a face, a
  shear-link hat kernel, a cell midsection) on the fluid side of a PLIC plane; container-free
  compositions of `plicVolume`, exact for a plane. Additive header (flow's sharp viscous interface).
- **Stacked and reduced-depth grid halo** — `GridHalo::init(topo, k, stride)` exchanges k fields
  stacked at offsets j·stride of one view in ONE exchange (one gather, one message per partner),
  bitwise k single exchanges; `GridHaloTopology::buildTopology(..., depth)` fills only the ghosts
  within `depth` cells of the inner block. Defaults leave every caller byte-identical. Gate
  `grid_halo_stacked_np{1,2,4,8}`.

#### Fixed (1.8.1)

- **Host builds compile with `-ffp-contract=off`** (GNU/Clang, directory-scoped; CUDA/HIP device code
  untouched). On an FMA-capable target (`-march=x86-64-v3`, which the ubuntu-26.04 GCC uses by default)
  GCC's `-ffp-contract=fast` fused a*b+c depending on the inlining context, so the scene-tree and
  direct SDF evaluations — and the VoF region-fraction paths — stopped agreeing bitwise
  (geom_scene, geom_owner, geom_quadrature, vof_pvcache, vof_plic_regions). Generic x86-64 binaries
  are byte-identical; a CI job at `-march=x86-64-v3` now guards it. Consumers that build core headers
  with an FMA-capable `-march` (or on aarch64) need the same flag; flow already has it.

### `peclet-flow`

#### Added

- `step_adaptive(max_growth=None)`: the time step grows by at most this factor over that of the last step that was made, or of a later `set_dt`; a step that
  raised does not count. None, the default, changes nothing. (ctest `step_adaptive`.)
- `diagnostics.num_momentum_capped_solves`: how many momentum solves used up their sweeps, Chebyshev iterations or V-cycles above the tolerance. The first
  one above max|r|/max|b| = 1e-2 raises a `RuntimeWarning`, once per solver: a steady state is not spoiled, but the velocity of that step is off by about half of
  the ratio (the first step from rest 11 to 24 % too slow in a test at large time steps). No result changes. `last_momentum_residual()` is now set by the Chebyshev solve at its cap too.
- Read-only properties `dt`, `rho`, `mu` on `Solver` / `SolverColocated`, in the caller's units.
- A momentum solve that stops above its tolerance because the residual no longer falls raises one
  `RuntimeWarning` per solver, with that solve's own residual, on every rank at the same point (the default
  filters print it on rank 0 only); `diagnostics.num_momentum_stalled_solves` counts them. No result changes.
- **`peclet.flow.SteadyStokes(solver)`: a direct solve of the steady Stokes equations, on the whole periodic box or on a region of it.**
  `set_region(mask)` takes a cell mask; `solve(u, v, w, p, rtol=1e-10, max_iter=400, restart=40)` solves the region's velocities and
  pressures with everything else held at the input, and returns `(u, v, w, p, result)` in physical units. The equations are the ones
  `step()` is stationary for (same cut-cell stencil, same divergence), so no time march is needed: 100 further steps move the solution by
  3.3e-14 of the largest velocity. Restarted flexible GMRES with a block-triangular preconditioner built on flow's velocity and
  pressure multigrid; runs on the device and under MPI. A 64³ crop of a packed bed of cubes (3.3e5 unknowns) takes 46 iterations.
  *Scope:* staggered `Solver`, cut-cell pressure, `set_advection(False)`, single phase, constant density and viscosity, a periodic box,
  static geometry (`rebuild_geometry()` after a new instance transform) and static cell forces. Everything else is refused by name: `SolverColocated`, advection, VoF, variable properties, porous continuity, drag,
  domain boundary conditions, the ghost projection or fluid-only constraint, the non-incremental scheme, moving instances, phase change
  or a divergence source, `set_superficial_velocity`. `solve` also refuses when density, viscosity, dt, the geometry, the wall slip, the
  momentum stencil or the partition changed since `set_region`. A refused call leaves the Solver's u, v, w, p as they were. Held data with a net flux into a closed component is reported as
  `'inconsistent'` and the input is returned. Tuning setters and the set-up record: `SteadyStokes.diagnostics`. Guide: `doc/steady_stokes.md`.
  *Convergence:* 30 to 70 iterations is usual, but some regions of a dense cube bed, with a part connected only through gaps thinner than
  a cell, converge very slowly: 3 of 54 closed regions stopped at 400 iterations. A longer restart helped one of them (6.9e5 unknowns:
  1393 iterations with `restart=40`, 123 with `restart=63`), not all. `result.reason` says `'max_iterations'` when the solve stopped at `max_iter`.
- **`diagnostics.steady_residual(u, v, w, p)`**: the residual of those steady equations for given fields (internal units, developer tier). It
  rebuilds the momentum stencil at every call, so a mode that was on earlier and is off now (implicit advection, variable viscosity or
  density, porous continuity, a stopped wall) leaves nothing behind in the residual or in `SteadyStokes`.
- **The MG-PCG and flexible-CG pressure drivers re-check their true residual once per solve** — a
  safety net: a solve that capped, broke down, or stopped above max(10·rtol, 1e-8)·r0 is counted
  and reported on stderr instead of returning a wrong field silently. Since A3 (the SPD V-cycle)
  that silent-wrong-field mode is reproducible only with the trilinear V-cycle
  (`diagnostics.set_pressure_vcycle_symmetric(False)`: flexible CG at density ratio 1e5 stops
  "converged" at 5·10¹⁰× its tolerance); on the default V-cycle PCG/FCG at 1e3–1e4 stay silent. A
  one-time notice names Chebyshev when PCG/FCG is forced on the trilinear V-cycle at
  ρmax/ρmin ≥ 1e3. New: `diagnostics.num_pressure_unconverged_solves`,
  `diagnostics.last_pressure_true_residual()`. Results are bitwise unchanged.
- **`diagnostics.set_velocity_mg_coarse("cut_cell")` (experimental, off by default): a velocity multigrid whose coarse levels see
  the solid by its signed distance**, with the last few V-cycles combined. For large time steps (nu dt/h^2 above 16; below that the
  existing solver runs). On a GPU at 256^3 a whole step in beds of spheres took 0.35 to 0.83 of the time (nu dt/h^2 = 100 and 1e4); for a single
  sphere at 1e4, where the existing solve stalls, it converges in 13 cycles. The solution is the same within the tolerance; with the option off nothing
  changes. It needs about 0.5 GiB more GPU memory at 256^3 (one rank).
  *Scope:* staggered `Solver`, constant properties, any number of ranks, stretched cells, domain boundary conditions around a solid.
  Refused by `step()` with a ValueError: implicit advection (always on with a solid and domain boundaries unless
  `set_advection(False)`), implicit drag, porous continuity, an outflow on the low side of an axis, domain boundaries without a solid,
  wall slip, the Chebyshev smoother.
  *Limits:* slow, or stalled with a warning, on strongly stretched cells and when one axis of the box is odd or thin; a solve that ends on the
  cap of its cycles gives no message (`last_momentum_residual()` shows it). Design: `doc/velocity_mg_sw_design.md`.

#### Changed

- **VoF beside a solid with `diagnostics.set_ghost_projection(True)` is refused** in a moving fluid (`step()`, `step_adaptive()`, `advect_vof()`,
  `advect_vof_blocks()`: ValueError). The liquid was carried with face velocities that are not free of divergence: in a box full of liquid the smallest volume
  fraction past a sphere was 0.48 after 20 steps, 0.86 without the option, without a message. The way out is `diagnostics.set_ghost_projection(False)`, then
  `step()`. In the releases 0.5.0 to 1.4.0 that way is not open after the solid was set (`step()` stops at a large CFL number): do not switch the option on there. (ctest `ghost_vof_refused`.)
- **`set_porous_continuity(True)` after the geometry, with the same option, is refused** at the head of `step()` (RuntimeError). It ran on, to a velocity of
  1e45 and more in 20 steps. Releases 0.5.0 to 1.4.0. Without a solid it was right, and is refused all the same, as the other order already was. Variable density and `set_pressure_chebyshev(True)` after the geometry raised already, but only after the
  velocity had changed; they raise before it now, also for the default scheme of `SolverColocated`. (ctest `ghost_vof_refused`.)
- **A scalar without `cutcell=True` that nothing would transport is refused** (RuntimeError):
  - after `set_solid(..., cutcell_pressure=False)`, or without any geometry, it was neither advected nor diffused, on both grids (since 0.3.0 by the code; run with
    0.5.0, 1.0.0 and 1.4.0). Use `set_solid(..., cutcell_pressure=True)`, or `set_pressure_geometry` in a box without a solid. For a field that is only stored (a
    temperature for the viscosity) use `add_field`; as a scalar it ran until now;
  - `SolverColocated`, `advance_scalars()` after `set_field("u", ...)` on a new geometry, or after `rebuild_geometry` (the latter in 1.4.0; 0.5.0 and 1.0.0 used the
    velocity from before it): the scalar was diffused but not advected. Call `step()` first.
  (ctest `scalar_not_transported`.)
- The message of a cut-cell scalar on `SolverColocated` without face velocities names `step()` only. It also named `set_state` and `set_velocity`, whose face
  velocities are averages: a uniform 1 became 0.64 to 1.27 in 20 advances.
- **`SolverColocated` refuses moving bodies.** `set_instance_motion` and `set_scene` raise `ValueError` for a nonzero velocity. The flow
  near a moving body was wrong, without a message, with every collocated scheme, on one rank and on several, in 0.5.0 to 1.4.0: off by
  0.4 to more than 10 000 times the speed of the body with the default scheme, by 0.3 to 0.6 times with `"gauge-exact"`; a finer grid did not help.
  Use `Solver` (the staggered grid), which is right in the same tests (1e-11). Bodies at rest are not affected. Refused although it was right: a flat
  wall that slides in its own plane, along the grid. `Solver` with `diagnostics.set_ghost_projection(True)` refuses a moving body too, whichever is set first: the
  velocity was off by 3.4 to 9 times that of the body. (ctest `moving_body_domain_walls`.)
- **`SolverColocated` refuses a scalar without `cutcell=True` next to a solid under its default scheme in a periodic box (`"ghost"`)**, and so does
  `Solver` with `diagnostics.set_ghost_projection`. `step()` and `advance_scalars()` raise `ValueError` before a field changes. Until now a uniform scalar did not stay
  uniform there, without a message: 1 became 0.70 to 1.24 after 20 steps past a sphere (12 cells across the box; 0.84 to 1.20 with 48); run with the releases 0.5.0 to 1.4.0: 0.70 to 1.23.
  Use `set_collocated_scheme("gauge-exact")` (then `step()`, if steps were made before), or `Solver`: 1 stays 1 to 1e-13. Not refused: no solid, a fluid at rest without a force, walls or open faces
  (there the default is `"gauge-exact"`). Refused although it was right: flow parallel to a flat wall. (ctest `ghost_scalar_refused`.)
- **There is no default time step.** `step()`, `advance_scalars()`, `march_to_steady()`,
  `SteadyStokes.set_region()` and `diagnostics.steady_residual()` raise `RuntimeError` until `set_dt` was called
  (`step_adaptive` sets one). They used to run with dt = 50. A script that relied on it needs `set_dt(50)`.
- **`vof_max_courant()` and `diagnostics.reaction_budget_terms()` raise without a time step.** `vof_step_limits()`
  still answers without one, so a driver can take its first dt from it: `cfl_dt`, `capillary_dt`, `binding` and
  `capillary_binds` do not depend on dt, and `courant` is `None` until `set_dt` was called (it was the number of
  dt = 50). `step_adaptive()` works as the first call. (ctest `time_step_required`.)
- **`set_velocity` / `set_state` raise under an `extent` before the first `set_dt`**: the field was converted
  with a time unit of 1 and read back 1/dt times too large afterwards.
- **Less memory: the momentum cut-cell data is stored for the cut cells only.** The overlay of each velocity component had one row of
  280 bytes per cell, cut or not. It now reserves the number of cut cells found plus 10 %, and grows when a moving or new solid needs more.
  Peak GPU memory of a sphere bed: 6446 → 3542 MiB at 160³, 10754 → 5714 MiB at 192³ (−45 %, −47 %). No result changes: u, v, w, p are
  bit for bit those of the previous version on 1 to 8 ranks, host and CUDA, with moving solids and rebalancing. Because the storage follows the
  solid, a moving solid can now run out of GPU memory during a run, on one rank, where before the full size was taken at the start.
- **`march_to_steady` accelerates static cell force fields.** `force_x|y|z`, written after `enable_cell_force()` and before the march, are a
  constant right-hand side like `set_body_force`; the accelerated march used to refuse them. Writing them during a march resets the
  Anderson history. Still refused: a closure (`set_property_model`, `set_property_table`) that writes one of them every step. Marches without cell
  forces are bitwise unchanged.
- **`march_to_steady` warns when `rtol` is smaller than its stop test guarantees.** The limit is
  `roundoff / (1 - slow_rate**check_every)`, 6.7e-10 with the defaults. Below it the march could report `converged=True` without having
  reached `rtol`. The `RuntimeWarning` names the smallest `rtol` guaranteed and the `roundoff` to pass instead. No result changes.
- **`SteadyStokes` with many sealed pockets is faster on a GPU.** Above 32 pockets in a group, a device now solves the group with a team of
  threads. A case with 2397 pockets in one group, on one GPU: 878 → 35 s on 1 rank, 1753 → 88 s on 2, 4409 → 202 s on 4. Host results are
  bit for bit unchanged; on CUDA the fields of groups above 32 pockets change in round-off.
- **Behaviour change — "sharp viscous interface": the viscous stress at a VoF interface is the
  sharp conservative operator by default.** `set_vof_viscous_interface("auto" | "sharp" |
  "averaged")`, default `"auto"`: on the staggered `Solver`, with VoF, a varying μ = LinearMix(C)
  and the full viscous stress active, and no immersed solid, porous momentum, moving scene or phase
  change, every band edge takes the row's own PLIC face-fraction viscosity, plus a per-link
  interface-traction correction from a kinked least-squares fit and the cell-midsection force of
  the normal-stress jump (explicit on uⁿ). Second order where every average (arithmetic, harmonic,
  4-cell, sub-cell) is first order on an oblique interface: Hadamard–Rybczynski drag at viscosity
  ratio 1e2 order 2.14 (averaged 1.08); walled shear gate N32 error 5.8e-3 (averaged 3.2e-2). Outside
  that scope AUTO keeps `"averaged"` with a one-time stderr notice; `SolverColocated` always does.
  `"averaged"` reproduces earlier numbers bitwise. **VoF runs with a variable viscosity change
  numbers**: bubble rise P1 d/h 24 Re 38.0075 (averaged 38.0006). Host step cost 1.11–1.15×.
  Read-outs `diagnostics.vof_viscous_interface_census()` / `vof_viscous_interface_fit()`. Not yet
  established: the stability of the predictor + projection composite (a layered periodic case is
  unstable at D_hi ≥ 100 sharp, ≥ 1 averaged) and the order of one steady along-interface mode (§6.8
  D of `doc/vof_sharp_viscous_stress.md`, under study). Edge-owner ties are averaged, never broken: each
  band edge's outputs (face fraction, link fractions, interface traction) are the weighted mean over the
  candidate cells whose PLIC plane lies within 1e-5 cells of the closest (weight 1 up to 1e-6, a C¹
  smoothstep to 0 at 1e-5; the closest always weight 1). The operator is then reflection-equivariant
  (`mirror_symmetry` velocity ≤ 1e-12 in every row, was 3e-5–8e-5) and continuous in the plane
  distances, so round-off cannot switch an edge's owner; tie-free edges are bitwise unchanged. INFO
  census keys `tied_edges`, `blended_edges`, `max_tie_spread`, `min_untied_gap`. GPU kernel time on P1
  d/h 24: 1.08× 'averaged'. Requires peclet-core 1.8.0.

- **Behaviour change — "advection default": momentum advection is ON by default** in `Solver` and
  `SolverColocated` (it was off, so a script that never called `set_advection` solved unsteady
  Stokes; the bubble-column benchmark and the case-A bubble array ran that way unnoticed). The
  scheme is unchanged: SOU, with implicit FOU + deferred correction on the domain-BC path.
  **Scripts that want Stokes (creeping flow, permeability, Poiseuille, steady Stokes marches) must
  now call `set_advection(False)`.** Under `enable_vof_momentum` the VoF fluxes carry the momentum
  advection and `set_advection` is inert (it used to throw on a domain-BC box when on). Every
  test, verify script and study that relied on the old default now sets it explicitly; those
  whose physics is Navier–Stokes but which had run as Stokes are marked `NS physics` and kept off.
- **`enable_vof_momentum(rho_gas, rho_liquid)` checks its densities against the density closure.**
  The pair means rho at C = 0, then rho at C = 1, whichever phase that is (when C = 1 marks the
  gas, `rho_gas` is the liquid density). When a `'rho'` closure on `'C'` is registered
  (`set_property_model` linear, or `set_property_table`), a pair that does not match it at C = 0
  and C = 1 now raises, naming both and saying when the pair is swapped; a swapped pair used to
  run silently with the momentum carried at the wrong phase's density. With no such closure yet,
  unchecked as before. Results of correctly called scripts are unchanged.
- **Behaviour change — "full viscous stress": variable viscosity uses the full deviatoric stress by
  default** in `Solver` (staggered). `set_viscous_stress` gains `"auto"`, the new default: it resolves to
  `"full"`, ∇·(μ(∇u + ∇uᵀ)), when μ is variable, the face viscosity is arithmetic, momentum is not porous,
  no scene instance moves and no immersed solid is present; otherwise to `"laplacian"`, with a one-time
  stderr notice. The Laplacian form imposed the wrong tangential stress condition at a viscosity jump
  (case A, bubble array at μ ratio 0.1: +20 % rise velocity against Basilisk; with full stress and
  advection it agrees with Basilisk extrapolated to h → 0, ΔRe = 0.09 ± 0.10). **Published variable-μ
  numbers change**; constant-μ runs, runs with solids, and every state_hash case are byte-identical.
  Explicit `set_viscous_stress("full")` with solids is allowed but drops the transpose flux across the
  staircase face (an O(γh) near-wall error; the repair is open). Scripts that want the old operator call
  `set_viscous_stress("laplacian")`. `SolverColocated` is unchanged (Laplacian; AUTO prints the notice).
  Distributed: the kept outflow face's transverse ghost ring now carries its single-rank value for the
  transpose term. Design: flow `doc/full_viscous_stress.md`.
- **`enable_vof_momentum` takes `rho_c0`, `rho_c1`**: the density at C = 0 and at C = 1, whichever
  phase that is. The former keywords `rho_gas`/`rho_liquid` misled when C = 1 marks the gas; they stay
  as an overload (bitwise the same), gain a `DeprecationWarning` in the next release and go at 2.0.0.
  Positional calls are unchanged; a mixed call raises `TypeError`. The swapped-pair error names rho_c0 / rho_c1.
- **The pressure-multigrid depth is derived by default** (`set_pressure_multigrid(on, levels=0)`,
  was `levels=4`; flow `doc/mg_depth_policy.md`): the shallowest depth ≥ 4 whose global coarsest
  grid the exact bottom solver admits (≤ 8192 cells, a plane of ≤ 192), or where coarsening ends by
  itself. Grids whose depth-4 bottom was already admissible (≤ 96³, the bubble column 128×96×64,
  every operator with an outflow face) are bit-identical; larger grids get a deeper hierarchy and
  leave the host GraphAMG bottom (swarm 192³ on an RTX 5080: 155.6 → 81 ms/step), with results
  moving within the pressure tolerance. `levels ≥ 1` is still exact; the resolved depth is
  `len(diagnostics.pressure_mg_level_ratios())`.
  An axis that stops coarsening (an odd extent such as 128×128×25) leaves the depth rule unchanged;
  such grids converge in more V-cycles than at depth 4 but run faster (128×128×25: 16.4 vs 47.7
  ms).
- **Changed: line relaxation on blocked-axis pressure-MG levels** (default on;
  `diagnostics.set_pressure_line_relaxation(False)` restores point smoothing). A level whose only strong
  axis cannot coarsen (128×128×25) is smoothed by zebra lines along that axis: M10 8.1 pressure
  iterations per step instead of 10.1 at depth 4. Grids where no smoothed level triggers are bitwise
  unchanged; the `scalar` state-hash case moves (host fc99aa51→b9fc5744, CUDA 83554517→27445fd8).
- **Changed: the pressure V-cycle is symmetric by default**: piecewise-constant prolongation P = c·Rᵀ
  and a palindromic smoothed bottom (an SPD preconditioner for CG). Every pressure result moves within
  solve tolerance (state_hash host 51fec031→805e3e99, CUDA 83377527→e7edbb47);
  `diagnostics.set_pressure_vcycle_symmetric(False)` restores the trilinear V-cycle bit for bit. Under it the
  Chebyshev driver's cold λmax is the top Ritz value of a short PCG run (broadband np-independent seed, margin on
  the lmin shift, bounds ratchet; a wall-bounded case diverged with the old estimate), and its growth guard tests
  the M⁻¹-norm r·z instead of max|r| (no false trips on healthy solves).
- **Changed: communication-avoiding smoothing is off by default on GPU backends** (on for host backends;
  bit-identical, faster on H100); `set_comm_avoiding` selects it explicitly.
- **Changed: `predict_hierarchy(..., telescope=True)` is now the default**, matching the Solver's
  telescoping default; pass `telescope=False` for the in-place-only forecast.
- **Behaviour change — "VoF momentum flux": `enable_vof_momentum` transports momentum with the
  second-order `'muscl_phase'` flux by default** (it was first-order donor-cell upwind). Each phase's
  mass flux carries its own face velocity, from an interface-biased MC slope of the one control-volume
  velocity, scaled by a mass-aware cap: a per-sweep discrete maximum principle at any density ratio,
  the uniform-velocity identity bit-exact. Rising bubble at ratio ~1e3 (P1), d/h 16 / 24 / 32 / 48:
  Re 37.44 / 38.00 / 38.29 / 38.52 against the reference 38.60 (upwind: 35.33 at d/h 16, 36.41 at 24),
  measured no slower per step than upwind. New selector `diagnostics.set_vof_momentum_scheme('upwind' |
  'muscl_mixed' | 'muscl_mixed_capped' | 'muscl_phase')` and getter `vof_momentum_scheme()`;
  `vof_momentum_diagnostics()['capped']` counts the faces the cap scaled.
  `set_vof_momentum_muscl(on)` stays as the former spelling (`'muscl_mixed'` / `'upwind'`).
  `'muscl_mixed'` (MinMod of the mixed velocity) converges to a wrong limit (+3 % at P1) and is kept
  opt-in only as a control. **Results of VoF-momentum runs change**; `set_vof_momentum_scheme('upwind')`
  reproduces the old default. Design and gates: flow `doc/vof_momentum_second_order.md` §9, §12.
- `set_viscous_stress("auto")` now resolves to the full stress also with immersed solids (static SDF solids on the
  staggered grid with variable mu): the near-wall excess rule removes the O(gamma h) staircase transpose-flux defect
  (sphere array, eps 1e-9: max|u_full - u_lap|/U 4.1e-2 -> 3.7e-11). AUTO still falls back to the Laplacian form,
  with the one-time notice, for the collocated grid, harmonic face viscosity, porous momentum or moving scene instances.
- Sharp VoF viscous stress now runs with static immersed solids (`set_vof_viscous_interface('auto')` and an explicit
  `'sharp'`; the refusal "does not support immersed solids (v1)" is gone). Interfacial cells within 2 cells (Chebyshev)
  of a solid use the averaged stress; the census gains the key `num_solid_excluded_cells`. Results of VoF runs with
  solids and variable mu change (AUTO now resolves to the full stress and to sharp there).
- Full stress with cut-cell immersed solids (explicit `"full"` and AUTO): the near-wall defect is repaired; results move by O(gamma h).
  Staircase solids (`set_solid(..., cutcell_pressure=False)`) are unchanged: AUTO stays laplacian, explicit `"full"` computes as before.
- Sharp viscous stress with solids: a block thinner than 2 cells or a staircase solid now raises a RuntimeError naming the cause.
- A faster sharp viscous stress with identical results (flow dd65c0f): interface properties are evaluated only on rows that hold interface
  cells. One GPU, interface in 4.85 % of the cells: stress kernels 5.08 -> 0.93 ms per step, whole step 11-17 % shorter with the interface
  normal along x, 0.5 % along z; about 25 bytes more memory per cell.
- **A step limit for 3-D VoF: the Courant numbers of the axes together may be at most 1/2 near the interface** (flow 7eddbcf). The old limit alone
  (1/4 per axis) let a 3-D step make volume fractions outside 0 to 1. A step above the new limit raises, as with the old one; there is no
  switch. **3-D runs with a fixed time step near 1/4 on all axes at once are now refused**; `step_adaptive()` at the defaults gives the
  same steps. `vof_step_limits()` also returns `courant_sum` and `cfl_sum_dt`. Not proved, but limited in the same way: cut cells,
  phase change, the shifted momentum volumes, and pure cells away from the interface in 3-D.

#### Fixed

- **The contact-angle fill of the solid cells no longer depends on where the block edge lies** (wrong in 1.0.0 to 1.4.0). In a sphere bed some solid cells at a rank edge, or at
  the periodic edge on one rank, took their colour from other fluid cells than they would inside a block: in a 24x24x16 piece of a bed at 60 degrees the velocity on
  4 ranks was off by 4 % of its maximum after 5 steps. A solid cell now reads only cells within 3 of it, and the first pass of the fill is exchanged. **Runs with a contact
  angle change on one rank too:** by about 0.1 % with flat walls (1 % with the dynamic angle), but beside curved solids the velocity changes locally by 9 to 70 % rms in the beds we tried (spheres of 4
  to 12 cells radius); averages move less (kinetic energy by up to 15 %).
  Against a run on a finer grid the new results are not more accurate, nor less. Runs without a contact angle are bitwise the same.
- **A contact angle on a wall of the domain is right with `init_mpi`**, on both grids. A 60 degree cap went to 86 degrees, on one rank too (measured in 1.4.0).
- **The colour at an open face no longer depends on the number of ranks:** the backflow colour of `set_vof_backflow`, the ghost columns of
  `set_vof_inflow_profile`, and blocks of 2 cells at an open face. On one rank both settings also depended on where a periodic edge lies (velocity off by 6e-3
  and 0.2 after 30 steps when the scene is shifted); such one-rank runs change (1.0.0 to 1.4.0).
  With MPI every rank gives its part of the face to `set_vof_inflow_profile`; a rank away from the face may pass an empty array or call `set_vof_inflow`.
- **Refused with a `ValueError`, because they had no effect and gave no message**: `set_contact_angle_dynamic` and `set_contact_angle_hysteresis` with a `'wall'` or
  `'slip'` domain face, also when that wall is far from every contact line (1.0.0 to 1.4.0); when the wall or `enable_vof()` comes after the setter, `step()`, `step_adaptive()`,
  `advect_vof()`, `compute_vof_curvature()` and `contact_angle_diagnostics()` raise it. Also a contact angle on such a face together with `enable_vof_blocks` (1.0.0 to 1.4.0: 30 and 150 degrees give the same velocity to the last bit).
- New tests: `vof_band_reach_mpi`, `dynamic_angle_domain_wall`, `blocks_wetting_wall`.
- **A NaN or an infinity in the flow** (since 0.5.0 by the code; run with 1.0.0 and 1.4.0)**:** the momentum and pressure solves took it for converged, and a run whose
  velocity was NaN in every cell gave no message. The solves now end, `step()` gives one RuntimeWarning per solver ("met a value that is not finite"),
  `diagnostics.last_momentum_residual()` is infinite, `diagnostics.pressure_solve_failed()` is True, and with `diagnostics.set_pressure_strict(True)` and the
  cut-cell pressure `step()` raises (without that pressure it warns; with `set_velocity_residual_tolerance(0)` as well, no message). It holds for a NaN in the velocity, the pressure, a body force or a fluid property. A NaN in a scalar that does not act on the flow gives no message.
  Results without a NaN are the same to the last bit. (ctest `not_finite`.)
- **Several outer iterations per step** (`diagnostics.set_outer_iterations(2)` or more; the default is 1). Three faults:
  - from the second iteration on, the pressure gradient at the edges of the box and between ranks used the pressure of the step
    before. A flow uniform along z varied along z, typically by 1e-3 to 1e-2 and up to 7e-2, and ranks gave different results; at
    large time steps a decaying flow could grow. Every release since 0.1.0;
  - porous continuity lost d(eps)/dt from the second iteration on: the gas did not feel that the porosity changed. Since 0.3.0;
  - with `set_outer_tolerance`, each rank stopped on its own, and the run hung when they disagreed. Since 0.2.0.
  Converged, a step is now the fully implicit one, with the incremental pressure (the default). Two warnings: with explicit advection
  many iterations at a large time step can make the velocity grow without bound (use `set_implicit_advection(True)`); the tolerance
  bounds the last change, not the error. (ctest `outer_iterations`.)
- **`set_outer_tolerance` and a velocity that is not finite** (since 0.1.0)**:** a NaN counted as converged, without a message. The iterations now end and
  `step()` warns, once per solver. (ctest `outer_iterations`.)
- **Outer iterations that end above `set_outer_tolerance`** (since 0.1.0)**:** `step()` said nothing; it now warns, once per solver, with the last change and the
  tolerance. The iterations converge on both grids, but beside a solid, and on the collocated grid also between walls, slowly: after 100 of them the first
  step past a sphere was off by 6e-4 of the velocity (staggered), 3e-3 (collocated, `"ghost"`) and 1e-2 (`"gauge-exact"`). (ctest `outer_iterations`.)
- **`SolverColocated` with a solid and momentum advection:** the advecting velocity on closed faces held an arbitrary pressure
  increment. The flow past a cylinder varied along the cylinder, by up to 0.3 of the largest velocity in the first steps with an inflow
  and an outflow, 0.01 later; 1e-4 to 1e-3 in a channel or a periodic box with the gauge-exact scheme. With the ghost scheme (default
  for periodic boxes) no variation, but transients at large time steps change by up to 9 %, steady results not (1e-12). Steady results of
  the gauge-exact scheme move by up to 2.6e-4 of the velocity and 7e-5 of the pressure drop. A `cutcell=False` scalar next to the solid moves
  by up to 7e-2 under the ghost scheme, also without momentum advection (see the limitations). Since 1.2.0.
  The closed faces of an outlet, on a low or a high face of the box, also counted as reversed flow in `diagnostics.outflow_backflow()` (48 of 144 for a cylinder
  across the outlet, now 0) and could print the reversed-flow warning. In that case: low faces since 1.1.0, high faces since 1.4.0 (run with the releases 1.0.0 to 1.4.0).
  (ctest `colocated_advection_symmetry`.)
- **Scalars after a change from the scheme `"ghost"`** (the default of `SolverColocated` in a periodic box) **to another one:** `advance_scalars()` and
  `solve_scalar_steady()` before the next `step()` used the face velocities of the old scheme, without a message, and a uniform scalar did not stay uniform: past
  a sphere 1 became 0.69 to 1.26 in 20 advances, and 0.72 to 1.27 with `cutcell=True`; `Solver` after `diagnostics.set_ghost_projection(False)` 0.52 to 1.46 and 0.63 to 1.53.
  They now raise `ValueError` and name the way out: call `step()` once, which gives 1 to 1e-13. So do `advect_vof` (which refused already, with another message) and the first step with
  `enable_vof_momentum`. Since 0.5.0 (run with the releases 0.5.0 to 1.4.0), with `cutcell=True` since 1.4.0, the first release that has it. (ctest `ghost_face_field_stale`.)
- **`SolverColocated.set_collocated_scheme("ghost")` after `set_solid`** raised, as it must, but had already changed a chosen `"gauge-exact"` to `"plain"`
  (the next step past a sphere changed by 8e-3). A refused call now changes nothing. Releases not checked. (ctest `ghost_face_field_stale`.)
- **Warning of a momentum solve at its cap:** the advice fits the solver: more cycles (`set_velocity_multigrid(True, vcycles=...)`) with the
  velocity multigrid, not more sweeps. (ctest `momentum_capped_solves`.)
- **Boxes with 1 or 2 cells along a periodic axis.** The ghost cells of the momentum sweeps were left unfilled there: the
  velocity came out 5 to 50 times too low, at a momentum residual of 1e-11. In every release since 0.1.0; not under MPI with
  several ranks. With 3 cells or more nothing changes. With ONE cell the red-black sweeps also stopped too early in the first
  steps at mu dt/(rho h^2) of 20 and more (velocity off by 0.2 to 1 of its final value); they no longer do.
  (ctest `thin_periodic_box`.)
- **An outflow on the low side of an axis** (`set_domain_bc("-x", "outflow")`): every momentum solve of the component normal to
  the face ended early, at a residual of 0.09 to 1; the velocity was off by up to 6e-2. The backflow stabilization did nothing
  there, and on the collocated grid advection read the wrong velocity on that face. The result is now the mirror image of an
  outflow on the high side. (ctest `low_side_outflow`.)
- **A rank with one or two cells at a wall, an inflow or an outflow.** The next rank reads two cells deep, and with ONE cell
  there it took the second one from behind the face: wrong by 2e-6 to 0.5, mostly without a message, in momentum, scalars and
  VoF, on both grids. On the staggered grid momentum advection was also wrong with TWO cells at a LOW face (1e-4 to 1e-2 where
  the flow enters through an outflow; 3e-3 at an inflow whose value changes). `step()`, `advance_scalars()` and `advect_vof()`
  now raise on every rank and name the axis and the face; use fewer ranks or more cells. The partitioner makes such blocks
  only on small grids: at most 562 cells per rank in a scan of 70965 partitions. (ctest `one_cell_block_np2`.)
- **One cell along a periodic axis with variable density, two phases or porous gas gave NaN** with the default pressure solver,
  without a message. The coupling of that cell to itself is now left out of the pressure operator, where it is zero; at constant
  density the pressure solve takes 11 iterations instead of about 140. (ctest `thin_periodic_box`.)
- **`diagnostics.set_velocity_solver("chebyshev")` with implicit advection** gave a wrong velocity (4090 for 4.67 in the second
  step past a cylinder), without a message, or crashed (endless recursion); it also crashed in a box that is all solid. The
  red-black sweeps now run there, always. (ctest `momentum_capped_solves`.)
- **Collocated grid, a wall or an inflow on the low side of an axis:** the momentum solve did not check its residual in the first
  row of cells there. From rest, an inflow at -x was not seen: the first solve ran to its cap (202 sweeps for 70). Results of
  such runs move within the tolerance of the momentum solve (one of the 27 reference results, by 4e-10). (ctest `low_side_outflow`.)
- **Fix (moving bodies between domain walls):** a moving scene instance in a box with closed domain faces (`set_domain_bc(..., "wall")`, free slip, or a face velocity along the wall)
  made these faces move fluid at the speed of the nearest body. In a closed box the flux through every plane was 1.0 U times the cross section where it must be zero, so the **whole flow
  was wrong**, on the staggered grid, also in the released 1.4.0 (on the collocated grid the repair removed
  only the flux through the walls; the flow near a moving body stayed wrong, and `SolverColocated` now refuses it). **Results change** for these runs; without a moving body the flow does not change. The traction
  (`diagnostics.hydro_force_torque_traction()`) counted the domain walls as body surface for fixed bodies too, and changes there. Sphere moving in a closed box: traction within
  0.3 % of the same box made as a body in the scene, which is also the workaround for older versions. ctest `moving_body_domain_walls`, also np 2 (flow e55310d).
- **Fix (collocated two-phase flow with implicit advection):** with variable density the matrix and the right-hand side of the momentum equation used different densities, so the error
  depended on the direction of the axis: for a drop of 10 times the density the mirrored problem differed from the mirrored flow by 4.6 % of the largest velocity. **Results change** for
  `SolverColocated` with variable density and advection, if `set_implicit_advection(True)` is set or a domain face is a wall or open (implicit advection is then automatic). Rising bubble at density
  ratio 10: peak velocity +0.27 %. The fault is also in 1.4.0. ctest `density_mirror` (flow bc399f6).
- **Fix (sharp viscous stress near an outflow face):** the interface fit read a tangential velocity beyond the outflow face that was never set. Runs on one rank and on several differed by 2e-5 of the
  inflow velocity in a small test, now by 5e-15. **Results change** slightly for staggered VoF runs with two viscosities whose interface is close to an outflow face. ctests `sharp_stress_outflow_np1`, `_np2` (flow dc79bec).
- **Change (`set_collocated_scheme("embed")`):** `step()` raises `ValueError` while momentum advection is on (the default). The scheme has no advection term and returned the Stokes result without a message.
  Call `set_advection(False)`, or choose another scheme. ctest `embed_stokes_only` (flow 12c77a7).
- **Fix (implicit drag in cut cells; results change with drag AND an immersed solid):** the drag coefficient of
  `enable_drag()` was added to the momentum row of a cut cell without the row's cut-cell scale D, so it acted as
  beta/D (five times too strong at 0.17 cell from a flat wall). Results with drag AND cut cells change; without
  a cut cell or without drag they are bit-identical. In porous mode one step now removes a pressure disturbance
  at an immersed wall (6 to 42 % of it was left). Between FIXED walls on a coarse grid the error of dp/dx becomes
  slightly larger (porous slit, beta W^2/mu = 200, 12 cells: 1.5 % against 0.4 %), because the old fault cancelled
  part of the wall closure's error. In channels of 12 cells and wider dp/dx shifts by about 1 to 3 %; in a round vessel 5 cells wide
  (`coupling/examples/fluidized_bed.py`, one run each) the drag over the weight of the grains changes from 0.66 to 0.55 at half the minimum
  fluidization velocity and from 0.74 to 0.81 at that velocity. (`doc/porous_drag_scheme.md` §2, ctests `drag_cut_cells`, `drag_pressure_loop`.)
- **Fix (outflow backflow stabilization in cut cells):** the term acted as beta/D there. Affected: a
  solid that reaches an outflow face and reversed flow in its cut cells; the term is on by default (0.2). Every
  other run is bit-identical. (ctest `backflow_cut_cells`.)
- **Fix (velocity multigrid with a drag):** its coarse operators held no drag; selected explicitly in a
  periodic box (`diagnostics.set_velocity_solver('multigrid')`) at a large time step it diverged. The default
  solver never uses it with a drag. (ctest `drag_velocity_solver`.)
- **Fix (first step of a VoF run with an extent and an inflow face):** `step_adaptive()` as the first call, or with VoF
  blocks `vof_step_limits()` before the first `set_dt`, left inflow values in the wrong unit in the velocity the first
  step starts from (largest difference 5.3e-5 at an inflow speed of 0.3 in a small test). Runs with a `set_dt` first and
  runs in cell units are bit-identical. (ctest `time_step_required`.)
- **The force on single bodies that touch or nearly touch** (`hydro_force_torque_reaction`; **results change** for bodies closer than two
  cells to another, or to a wall that is a body of the scene). It contained a part that depended on the constant in the pressure: 7 % of the
  mean drag (rms) in a random packed bed at 20 cells per diameter, 3.5 % at 40; a sphere on the floor of a tank read 12 to 50 % of its
  buoyancy, now 98.8 to 99.4 %. Totals, mean drag, single bodies and bodies more than two cells apart are unchanged. Also fixed: a grid plane
  exactly midway between two bodies could leave its pressure on one of them, at any distance. Limits: walls at least three cells thick; shift a
  packing that is aligned with the grid by 1e-4 of a cell (docstring). One force call takes a bit more than twice as long.

- **Fix (moving bodies with implicit advection):** the moving-wall term of the momentum right-hand side was one Picard iteration old, and had no
  upwind part in the first step after `refresh_wall_velocity`, `rebuild_geometry` or a rebalance. Affected: moving scene instances with
  walls or open faces, or with `set_implicit_advection(True)`; worst when the geometry is rebuilt every step. Test, sphere and fluid moving together
  (exact solution): velocity off by 32 % in the first step, 43 % when refreshed every step, now 4e-16. **Results change** for these runs (flow c420c67).
  ctest `moving_wall_term`, also np 2.
  `ResolvedCfdDem` with `set_implicit_advection(True)` and the traction force, a settling sphere at Re about 25: 26 % below the result with 6 outer iterations, now
  4 % above it. This is not the accuracy of the settling velocity: against the default run (explicit advection, reaction force) the difference grows from 7 % to
  32 %, because the traction force is too low here and the two errors used to cancel in part. Use the default there; it is not changed.
- **Also changed, fixed bodies (results change):** staggered variable density with implicit advection (VoF without `enable_vof_momentum`, or a density field): the
  right-hand side read the density ghosts of the previous step. Everything shifted along a periodic axis: VoF 1.3e-4 of max|u|, now 1.2e-13; a density field
  written before every step up to 3.9e-2 after 60 steps, now below 1e-9. Collocated scheme 'embed', which solves Stokes flow only: other transient with implicit
  advection (6.8e-1 of max|u| at step 6 in an open box, closer to the Stokes run than before), and no effect of the backflow term at an outlet, also without
  advection (4.9e-2 at the default beta with reversed flow).
- **Fix (porous flow with walls, no solid, no drag):** the momentum operator had no porosity while the right-hand side had it.
  Affected: `set_porous_continuity(True)` with domain BCs, without a solid and without `enable_drag`, with advection off (every
  solver) or with `set_velocity_solver('multigrid')`; for example `CfdDem(porous=True, implicit_drag=False, advection=False)`
  in a box with walls. Test: mean u 4.31e-3, right 1.070e-1 (Stokes). **Results change** for these runs (flow cf79612). ctest `porous_walls_momentum`.
- **Fix (`set_mu` after `set_property_mode('variable')`):** the default viscosity field kept the old value. Affected: runs that
  never write the 'mu' field and call `set_mu` after choosing the mode. Test: velocity off by 29 % and 33 %, now bitwise that of the new
  viscosity. **Results change** for these runs; a field written by the user or a closure is never touched (flow e7e2349). ctest `late_scalar_viscosity`.
- **Fix (exact wall crossings after a rebalance):** `diagnostics.set_exact_crossings_from_scene` was lost on ranks whose cell count
  changed and wrong on the others. Test, against a run without the rebalance: 3.6e-2 of max|u| at np 2 and 7.3e-2 at np 3, now below 4e-16.
  **Results change** for these runs. Crossings from `set_exact_crossings` are now dropped on all ranks when a block moves (flow 741c684).
  ctest `exact_crossings_rebalance_np2`, `_np3`. Still open: a wall crossing on a grid segment between two blocks is read wrongly at np > 1.
- **Fix (collocated grid, walls, no solid, 'multigrid' selected):** the setting made the advection explicit, although the grid always runs
  the 'gauss_seidel' sweeps there. Test: velocity off by 2.8e-2 after 50 steps, NaN at 7 cells per step; now bitwise 'gauss_seidel'.
  **Results change** for these runs (flow 94a973e). ctest `velocity_mg_walls_fallback`.
- **Fix (`diagnostics.velocity_solver()`, `velocity_multigrid_active()`):** they returned the setting; they now name the solver that runs. A
  selected 'multigrid' that is replaced by 'gauss_seidel' is reported once on stderr. No result changes (flow 4ea0139). ctest `velocity_solver_name`.
- **Fix (collocated default scheme):** after a fallback from 'ghost' to 'gauge-exact' (variable density, VoF, domain BCs, ...) the
  next geometry build or rebalance returned to 'ghost'. Affected: runs with the default scheme; with surface tension `step()` then
  refused to run, otherwise the scheme changed (test: 2.5e-2 of max|u|). The fallback is now kept, and VoF enabled before the geometry
  also selects 'gauge-exact'. **Results change** for these runs, not for an explicit scheme (flow dfb6d0e). ctest `collocated_auto_kept`, also np 2.
- **Fix (momentum stencil after a mode is switched off):** the constant-coefficient steps that followed
  `set_property_mode('constant')`, `set_density_mode('constant')`, `set_porous_continuity(False)` or switching
  implicit advection off kept solving with the last mode's stored momentum stencil until the next `set_dt` /
  `set_mu` (16^3 test cases: velocity or pressure off by 0.3 % to order 1 after 5 steps). The stencil is now rebuilt at the first
  such step (flow e0bdb0e). Runs that never switch a mode off are bit-identical to before. Falsifier ctest
  `operator_mode_switch_off` (flow 013c994).
- **Fix (pressure operator after a mode is switched off):** `set_density_mode('constant')` and
  `set_porous_continuity(False)` left the mode's face coefficients in the pressure multigrid, so later steps projected
  with the wrong operator (sphere, density about 3 times the reference: the velocity diverged within 20 steps). The first projection after
  the switch now restores the constant-density operator and drops the mode's Chebyshev bounds (flow 481c61d). Runs that
  never switch are bit-identical. ctest `pressure_operator_switch_off`, also at np 2.
- **Fix (viscosity set after the geometry, domain walls without a solid):** a `set_mu` after `set_pressure_geometry` kept
  the old wall friction (test channel: mean u 0.0037 instead of 0.0053), and in a physical domain a first `set_dt` after
  the geometry gave a wrong wall drag (velocity 53 times too large in the test). The stored wall terms are now rebuilt
  when the viscosity or the unit scales change (flow b9874e3). Runs that set both before the geometry are bit-identical. ctest
  `late_viscosity_wall_fold`.
- **Fix (outflow backflow stabilization in Stokes flow past a solid):** the term that `set_backflow_stabilization` adds
  for reversed outlet flow (default beta 0.2) stayed in the stored momentum operator and was added again every step
  and every outer iteration, so the reversed velocity at the outlet decayed (test: outlet minimum -0.148 / -0.063 /
  -0.022 at steps 10 / 100 / 800; now steady at -0.416). It is now added once (flow 5fcdf93). Single-phase
  Navier-Stokes runs and runs without reversed outlet flow are bit-identical; VoF or variable-density runs with reversed outlet flow
  and more than one outer iteration change too. ctest `backflow_term_once`.
- **Fix (drag ignored with an explicit velocity multigrid):** with domain walls, a solid and advection,
  `set_velocity_solver('multigrid')` together with `enable_drag` solved without the drag and without the implicit
  advection (test: mean u 5.35e-2 instead of 1.72e-4); with variable density the same combination gave NaN. It now gives the
  'gauss_seidel' result, which is the solver that runs there (flow 37d99be). ctest `drag_velocity_solver`.
- **Fix (velocity multigrid kept from an earlier setup):** choosing `set_velocity_solver('multigrid')` after the first
  step, a new geometry, or a rebalance (also with the default solver, when it selects multigrid) used the hierarchy of
  the old setup and crashed. It is now rebuilt (flow 0e88ccf). ctest `velocity_mg_rebuild`, also at np 2.
- **Fix (geometry or variable viscosity set before the first `set_dt`, physical domain):** the wall velocity of a moving body
  and the default viscosity field of `set_property_mode('variable')` kept the old time unit (tests: max|u| 88 instead
  of 0.69, and 9.0e-4 instead of 0.108). Both now follow the units fixed by the first `set_rho` / `set_dt` (flow 01b891c, 6a88470).
  Runs that call `set_dt` first are
  unchanged. `field_view('mu')` of that default field before the scales are fixed now raises an error. ctest `late_time_unit`.
- **Fix (ghost projection switched off after the geometry):** `set_ghost_projection(False)` or another collocated scheme
  after the geometry kept the ghost projection's binary face openness (staggered: the run diverged; collocated: velocity
  off by 2 %, divergence 3e-2). The geometric openness is now restored (flow 61d0a0c). ctest `ghost_projection_off`.
- **Fix (explicit velocity multigrid with walls and no solid):** drag, variable density and implicit advection were
  dropped from the momentum solve (test with drag: mean u 7.4e-2 instead of 2.0e-4; the lid-driven cavity converged to a wrong
  state). On the staggered grid these runs now give the 'gauss_seidel' result, which is the solver that runs there (flow 0627383). ctest
  `velocity_mg_walls_fallback`.
- **Fix (dynamic contact angle in a physical domain):** `mu_liquid` kept the time unit in force at the call and `sigma` was never
  converted, so the capillary number of the contact line was wrong. **Results change** for physical-domain runs that
  pass `sigma`, or that call `set_contact_angle_dynamic` before the first `set_rho` or `set_dt` (flow 9f25b03).
- **Fix (body owners after a rebalance):** the deprecated `hydro_force_torque` returned zeros after a rebalance that changed the block
  size, and used the wrong owners after a move to a block of the same size (flow 9dabaac).
- **Fix (collocated variable density or VoF, automatic fallback from
  the ghost projection):** the fallback kept the binary face openness. **Results change** for collocated runs that stay in variable
  density or VoF, with aperture order 1, cut faces and no solid cell centre (the probe runs at the default order 2 are bit-identical): max u by 5e-6 to 8e-5 relative, div/u from about 1e-3 to 1e-13
  (flow c967a43). ctest `ghost_fallback_openness`.
- **Cut-cell scalars (`cutcell=True`): a flat wall on a plane of cell faces is no longer lost.** Round-off decided whether it carried any
  flux, without a warning (flow 1.4.0). Samples within 1e-9 of a cell from the wall now count as solid; a census value and one warning
  report any wall that carries no flux.
- **Cut-cell scalars: solid cells keep their body after `redistribute()` / a rebalance**; before, uncut cells got the properties of body 0.
- **Cut-cell scalar read-outs raise after a rebalance or a new geometry** until the next advance or steady solve; before, they returned
  values of the old operator and could corrupt memory. *Behaviour change.*
- **MPI, communication-avoiding momentum sweeps: a mid-run stencil rebuild now re-exchanges the
  stencil ring.** A call that rebuilds the momentum stencils during a run (`set_dt`, `set_rho`,
  `set_mu`, ...) did not re-exchange the CA stencil and mask ghost ring, so at np > 1 the next sweeps
  read stale ring rows. Affected: constant-property runs with explicit advection at np > 1 whose dt or
  properties change during the run; the result then depended on the rank count (1.7e-2 at np 2,
  4.9e-2 at np 4, relative to np 1). Every stencil builder now marks the ring dirty (flow `3578a9c`);
  np 2 and 4 agree with np 1 to 5e-16, and runs without a mid-run change are bit-identical to before.
  Falsifier ctest `ca_stale_ring_mpi_np{1,2,4}` (flow `00de956`).

- **`redistribute` resets the sharp viscous interface's per-step state with the block.** After a
  rebalance the sharp band assembly still indexed the old block's colour and plane fields — an
  out-of-bounds read: a host SEGFAULT in `vof_redistribute_mpi_np{2,4}`, silent on CUDA. The interface
  now re-decides at the next step.
- **`VofCurvature::compact`: two redundant bare `Kokkos::fence()` calls after the compaction scans
  removed** (a scan into a host scalar already waits on its own instance). The sharp interface reaches
  `compact()` every device step, so they broke the no-global-sync rule (`device_sync_budget` 2.00 →
  0.00 global fences/step on CUDA). No arithmetic change.

- **A distributed run with comm-avoiding smoothing on a periodic axis of ODD global extent (e.g. nz = 25)
  no longer differs from single rank.** The comm-avoiding red-black pairs (pressure MG coarse levels and
  the momentum sweep) re-swept the ghost ring in the wrong colour across such a wrap: np 1 differed from
  single rank by 7e-7 in p, np 2/4 by 4e-4 in the MG solution. Comm-avoiding is now off there (the
  per-colour exchange runs instead); even extents are bitwise unchanged. Pre-existing; gate
  `ca_odd_periodic_mpi`.
- VoF after a load rebalance (`rebalance_by_weights` / redistribute) with a cut-cell solid or a wetting wall: the advector's
  geometry and wetting buffers kept the old block size, a heap overflow when a rank's block grew (pre-existing; ASan).

#### Known limitations

- **VoF at a large density ratio in a packing:** the gas velocity in nearly closed gaps can show short, high peaks. With a time step that is re-picked every
  step, by a script or by `step_adaptive`, the peaks can grow without bound (trickle flow at ratio 1000: 3 of 30 starts). Use
  `step_adaptive(max_growth=1.2)`: it stops the growth of the peaks, not the peaks themselves; check the largest gas velocity.
- **Static contact angle** (`set_contact_angle`): the drop settles at an angle that differs from the one set. Flat wall, set 30, 60, 90, 120, 150 degrees: +0.7,
  0.0, -1.2, -3.1, -3.8 at density ratio 1; 0.0, -1.2, -1.5, -3.5, -7.0 at ratio 100. Sphere, set 60, 90, 120: +4.5, -2.7, -6.4 at ratio 1. One resolution
  (24 cells per drop diameter on the wall; sphere of 12 cells radius), staggered grid. (`doc/vof.md` section 6.)
- Collocated grid: `set_velocity`, `set_state` or a rebalance, followed by `advance_scalars()` without a step, carries a scalar with averaged face velocities: a uniform
  1 becomes 0.64 to 1.27 in 20 advances. Call `step()` first. A NaN in a scalar gives no message.

### `peclet-dem`

#### Added

- `Simulation.solver_iterations` (read-only): the (position, velocity) iterations.
- One `UserWarning` when gravity or an external force acts with 0 velocity iterations (the default: the velocity of grains at rest then
  grows as g t), and one when `step_mpi` runs without the sleeping that is switched on. No result changes.
- A `UserWarning`, once per simulation, when `set_restitution_model('poisson')` runs under gravity with a restitution above 0: a dense,
  moving packing can gain kinetic energy without bound (a settled or a falling bed did not). 1.1.0 did so without a word from e 0.9 at
  packing 0.58; the new version also at lower e and packing (`dem/docs/deep_beds.md`).

#### Changed (named numerics change)

- `step` and `step_mpi` give one `UserWarning` per simulation when a periodic side of the box is shorter than 2.05 times the largest particle diameter
  (for a shape that is not a sphere: the diameter of the sphere around it), with or without gravity: see "Thin periodic boxes" below. No result changes.
- `step` and `step_mpi` give one `UserWarning` per simulation when a tangential restitution is set, a contact can rub and
  there is no gravity: it has no effect there (as before).
- **Rotation of elongated and flat grains (results change).** `step_hertz` had no gyroscopic term: the angular momentum of a free body turned
  with it, 14 % off after 0.8 turn for moments 1:2:3. `step` had one that gave a freely spinning body energy without limit: NaN within 100 turns at
  100 steps per turn. Both now use a second-order splitting (100 turns: angular momentum within 1.2e-5). Every body with unequal moments
  changes, tubes included; spheres and cubes do not. Bed of 512 ellipsoids with `step`: height 4.59(4) before, 4.58(3) after; small silo of
  ellipsoids, 15 starts: 129(2) and 123(3) grains per time, difference -5 +- 3 %. Packings of cylinders and rings without gravity, 8 starts each:
  no change of the packing fraction found (at most 0.01 to 0.02).
- `step_hertz` and `step_hertz_mpi` raise `RuntimeError` for what they do not have and dropped without a word: walls made with `add_analytic_wall`
  (grains fell through; use `add_sdf_wall` or `build_wall_sdf`), external forces and torques, the thermostat, particles that are still growing.
- After `step_hertz` the properties `num_contacts`, `num_manifolds` and `max_overlap` raise instead of showing numbers of an earlier step;
  `compute_overlaps()` measures and fills `num_contacts` and `max_overlap`. `diagnostics.profiling_info()` gives `None` for what is not there.
- **Every bed under gravity changes.** Beds of the impulse solver come to rest (mean speed below 0.001 diameters per time unit at the end
  instead of 0.3 to 3.8; a deep bed can still move for a moment, see below) and are higher and looser than in 1.1.0 (10 layers of spheres
  +11 %, 20 layers +10 %, 60 layers +31 %) and in 1.0.0 (+8 to 9 %), as in a Hertz simulation of the same bed (1.1 % lower at 60 layers).
  Dense flow changes too: a hopper lets 12 to 13 % fewer grains through and agrees with Hertz within 1 %. Runs without gravity and
  `step_hertz` are bit-identical.
- Under gravity the overlap projection runs at omega 1 (1.5 before, and still without gravity). It keeps beds up without friction, at
  large time steps, without stabilization and under a strong external force. A loop that may converge needs about three times the
  iterations.
- Time per step on a GPU, 96 000 grains, 60 layers: 5 to 9 % more in the first two time units, then half; 20 layers: equal, then 30 to
  45 % less.
- **The impulsive (`g = 0`) restitution solve applies a grid-SDF body's impulse at a refined contact
  point** — the deepest point of the body's surface in its target — instead of the centroid of the
  first shell points to cross; the centroid is kept for flat faces and multi-patch contacts. Oblique
  impacts of non-spherical bodies now have the prescribed restitution at the contact point,
  independent of the shell density (ellipsoid on a wall, e = 0.5, 10-80 deg: max error 5.2e-4, was
  2.7e-2 at 2104 shell points). **Results change** for every impulsive run with grid-SDF bodies,
  grid-SDF spheres at non-aligned orientation included (0.468-0.4998 -> 0.500000). Analytic shapes,
  the gravity (PGS) path, friction and the Hertz engine are bitwise unchanged. GPU cost about +1 %
  per step. Design and evidence: `dem/docs/impulse_contact_point.md`.

#### Fixed

- **`step` on one rank, gravity, a periodic side: beds no longer creep and sink (results change).** Pairs across a periodic side lost their stored
  impulse in about half of the substeps. On main before this repair, with sleeping off, a level bed of 30 layers of spheres ended 0.9 to 1.3
  diameters too low after 20 time units (packing 0.61 to 0.63 instead of 0.59), one of 10 layers 0.2 to 0.3, and a bed on a slope of 15 degrees
  never came to rest. A smooth drum, periodic along its axis, stood at 36.5 degrees, now at 31.5 +- 2.6 (`step_hertz_mpi` 32.4 +- 0.5). Five layers of
  spheres sliding on a floor of friction 0.3 felt 0.31 to 0.35, now 0.27 to 0.30 (the floor can give 0.30). With sleeping on (the default) level
  beds showed no difference beyond the scatter. Runs without gravity, without a periodic side, with `step_mpi` and with the Hertz steps keep every digit.
- 1.0.2 and 1.1.0 have this fault too, but this repair alone brings no improvement there: their fault of deep beds (see above) is larger.
- **Friction without gravity.** `step` and `step_mpi` at gravity exactly zero took the friction of a collision from
  every pair in the contact list, touching or not, in every iteration and without the restitution. One sliding
  collision got 0.64 to 5.9 times the right tangential impulse, depending on the gap at the start of the step. The
  friction now belongs to the normal impulse that is applied: the impulse that stops the sliding of the contact point,
  at most the friction coefficient times the normal impulse. One collision of spheres, with each other or with a wall,
  now agrees with the rigid-body solution within 0.2 % (the gaps above: within 2 %, the size of one step).
  **Results of runs without gravity and with friction change:**
  - cooling gases;
  - grains pressed together by an external force without gravity, where the change is largest: the old friction held them
    far above its limit. A cube on a plane, friction 0.3, restitution 0, pressed by 9.81 per mass and pulled sideways by
    0.35 of that: speed after 1 s 0.494 now, 0.003 before, exact 0.490; at a pull of 0.50 1.964 now, 0.01 to 0.16 before,
    exact 1.962. At 0.28 it rests, as it should. `ResolvedCfdDem` with `rho_p` is such a run when the dem has no gravity
    and a friction is set: it gives dem the weight of the grains as an external force;
  - packings grown with friction. The packing fraction does not move (1000 spheres, friction 0.1, mean of six starts
    0.6374, before 0.6370). `examples/pack.py` takes longer: 1.0 to 1.7 times, about 1.4 on average. The step is not
    slower; the right friction takes less energy out, the jammed grains keep moving more, and the script calls `relax`
    more often.

  Runs with gravity, runs without friction and `step_hertz` are bit-identical on the CPU.
- A friction set only with `set_pair_material` was ignored without gravity. It acts now.
- **`step_mpi` / `step_hertz_mpi`: a body with more than 14 contacts lost the rest when bodies were handed to new ranks** (`rebalance`,
  `migrate_to_weights`, or a body anywhere that drifted out of its block), if the other bodies of those contacts were on another rank.
  The body itself need not move. In all versions since 0.4.0. `step_hertz_mpi`: the large body lost tangential springs that the small ones
  kept; with 24 small spheres on a large one the velocities were off by 0.08 and the momentum by 3e-2 of the sum of |m v|. `step_mpi`:
  these contacts started from zero, speeds off by 0.12 (momentum was kept). Every contact now goes along. Runs on one rank, and runs
  without such a body, are unchanged bit for bit.
- **A sleeping particle is now heavy to turn as well as to push.** `immovable_frac` scaled the inverse mass of a sleeper in the solve, not
  its inverse inertia, so a sleeper turned along under friction.
  Results of `step` with sleeping on (the default) change slightly; without sleeping nothing changes.
- **`step_mpi`: a migration dropped every contact whose last impulse was zero** (`rebalance`, `migrate_to_weights`, a drift). Such a
  contact came back as a new one, without the stabilization of a lasting contact: speeds in a collapsing bed 0.15 to 0.18 off. Now a
  migration inside the blocks changes nothing, bit for bit (one thread per rank; with more, two equal runs differ anyway).
- **`step` with sleeping on (the default): beds of grains of very different size or weight blew up, or the heavy grains were pressed into the others.** In every release
  since 0.5.0 by the code (run in 1.0.0 to 1.1.0): 1.1.0 from a radius ratio of 2.5 or 5 times the weight on, 1.0.x above 3.3 and 3 times, blow-ups from a radius ratio of 4.5 (1.1.0), 5 (1.0.x); on main from 29 December 2026 to 1 January already at a radius ratio of 3.3. A
  sleeper counts as 100 times heavier in the solve. The one-sided stabilization pass pushed it against an awake grain below, held for that moment; the impulse stayed with the
  contact, and the next step gave it to the light awake grain as well. A sleeper is no longer pushed one-sidedly. The same slip was behind the NaN with
  `set_sleeping(immovable_frac=0)` and the blow-up of beds of equal grains with a small fraction. **Now right, with friction, up to a radius ratio of 4.5 and up to 70 times the
  weight (4 starts each); at a radius ratio of 5 one bed of 4 still blows up (17 times the speed of free fall), and at 100 times the weight single grains can leave the box**
  (`docs/deep_beds.md`). Without friction beds of different weights do not come to rest, as before.
- **`step_hertz` / `step_hertz_mpi` in calls of 16 steps or fewer never renewed the list of candidate pairs and walls** (since 0.4.0). Grains that
  were not neighbors in the first step passed through each other and through the floor (360 grains settling: overlap 0.97 of a diameter with calls
  of 1 or 10 steps, 0.004 with 100). `n` calls of one step now do exactly what one call of `n` steps does.
- **`step_hertz`: renewing the pair list changed a collision of bodies with a point shell**, by up to 1.6 % of the impact speed for a soft ellipsoid
  and 3e-4 for a stiff one, depending on `skin_frac`. Now it has no effect, bit for bit, also when the pair changes ranks.
- **Small grains in SI units.** Limits that were fixed numbers are relative to the grain. Boxes with a side of 2.4 mm or less turned about 1e6
  times too slowly, tubes below a radius of 1.0 to 1.4 mm the same; `build_particle` gave one axis 70 % of its inverse inertia at a radius of 5 mm, less for
  smaller ones; the thermostat did nothing below a temperature of 1e-6; overlaps of grains above 2e6 mass units were not removed; `get_sdf_grid` stopped at
  100 length units, and `export_lammps` lost digits of small positions.
- **`step`: normals of grid walls** (`add_sdf_wall`, `build_wall_sdf`) are the slope of the interpolated samples. For grains of size 1 near the origin
  they differ by rounding (at most 0.75 degree); for grains of 10 um they were 21 degrees off on a round wall, and at 10 000 diameters from the
  origin no wall held.
- `max_overlap` counts the contacts of sleeping grains with each other and with walls.
- `step_hertz_mpi`: a body that came to a rank by `rebalance`, `migrate_to_weights` or `rebalance_every` got a left-over force (momentum 2.7 % of the sum of
  |m v|); masses, materials and shapes set between two calls reached the neighbor ranks late (8 %); `set_scales` between two calls gave NaN.
- `step_hertz`: walls and larger shapes added after the first call were not seen; springs were lost when the pair list outgrew its buffer or a body migrated
  twice; a grain near three or four separate SDF walls could miss one of them.
- `set_wall_velocity`, or adding another wall, dropped the id given with `set_wall_material_id`. Both solvers.
- **Deep beds no longer fall through themselves.** With gravity on, the velocity solve keeps every pair that touches at the start or at the
  predicted end of a step. 1.1.0 lost loaded pairs, and beds of more than about 30 layers were crushed (60 layers: height 31 instead of 41
  diameters, grains 0.97 diameters inside each other). Law, results, limits and the range of the time step: `dem/docs/deep_beds.md`.
- A sleeping grain does not move while it sleeps; it crept into the floor and into its neighbors.
- `split_stats()["orphan_clamps"]` no longer counts round-off.
- **Default results of non-spherical grains change.** The two stabilization passes (`set_stabilization` `'onesided'`, the default, and
  `'multilevel'`) compared a normal speed summed over the points of a contact with a speed. A face contact of n points counted as
  ballistic at 1/n of the intended limit, 8 g dt. The limit no longer depends on the number of points. In settled beds of 400 cubes with
  the default pass the kinetic energy per grain is 58 % higher (95 % interval 16 to 99 %) and the bed 1.9 % higher (0.6 to 3.2 %), as
  without the pass; the mean overlap is unchanged. For cylinders and trilobes no change was seen.
- Spheres change only with `'multilevel'` and only where one touches several walls. If it approaches a single one of them the limit is
  1.41 (edge) or 1.22 (corner) times the exact one.
- **Sleeping grains did not react (results change).** A sleeping grain ignored external forces, a new gravity, box, size or state, and
  supports that were moved or taken away: a settled bed did not move when gas was blown through it. All of these wake the bed now, and while
  an external force acts or a wall has a surface velocity nothing sleeps, so such runs are slower.
- **Kept pair lists** (`set_verlet_skin`, `step_hertz`) missed contacts after a change of size, after `compute_overlaps`, and after an
  impulse step.
- `step`, `relax` and `step_hertz` raise on a simulation distributed over several ranks; they moved each rank's grains as if alone.
- The thermostat of `step_mpi` uses one temperature for all ranks.
- `write_vtp` and `export_lammps` write each grain's own radius and shape; `export_sdf` places its samples on the cell centers;
  `get_sdf_grid` draws boxes and is right for voxels with unequal sides.
- `set_sdf_shape` with an empty shell samples one from the field; it crashed.
- An exception in the solve no longer leaves sleepers with a hundred times their mass.

- **Impacts of sampled shapes at zero gravity: the search for the contact point ends when it has converged**, with at most 8
  steps instead of a fixed 4. For bodies with two different curvatures 4 steps could miss the point: of 1001 ellipsoid impacts 4
  missed their restitution limit, now none; the largest energy error falls from 1.9e-3 to 2.8e-4. No measurable cost (GPU, 12
  start states: -0.1 +- 0.3 % per step). Results of such impacts change slightly; analytic shapes and runs under gravity do not.

#### Known limitations

- **Thin periodic boxes: do not use `step` in a box thinner than 2.05 times the largest grain diameter along a periodic side.** A contact across the side may not be
  solved at all: the grain is held in place, but its velocity grows as in free fall (a grain pressed on a fixed one: at 14 of 160 places in a box of 1.52 diameters, 1 of 160 at 2.02
  and 2.04, none from 2.06 on; also without gravity; older than this release). And below two diameters a pair can touch directly and across the side; both contacts share one stored
  impulse. One of 244 such beds slid away as a whole. `step_mpi` loses no contact there, but shares the impulse, and its beds keep shaking. Make the side longer. `step` and
  `step_mpi` say so (new message above).
- **Friction while grains slide under gravity is too large, in every release since 0.4.0 (by the code; run in 1.0.2 and 1.1.0) and on main.** The limit of the friction counts the push of the overlap correction as load. A friction of 0.3 acts in five layers of spheres like 0.34 to 0.51
  (1.1.0), 0.39 to 0.47 (1.0.2), 0.31 to 0.35 on main before 2027-01-02 and 0.27 to 0.30 since (the floor can give 0.30); for a single cube like up to 0.39 (1.1.0) and 0.43 (main), for a plate 0.48 and 0.56. A drum of 100 cubes stands 10 to 14 degrees too steep in 1.1.0 and on main, 0 to 10 in 1.0.2. `step_hertz` is right. Coupled runs (`CfdDem`,
  `ResolvedCfdDem`) always use `step` and cannot use `step_hertz`; `set_sleeping(False)` helps against the other faults there, not against this one. A repair is in work.
- **Heaps, slopes and collapses** (corrected on 2 January 2027; the first version of this entry, of 1 January, rested on a faulty reference). On a rough floor main with sleeping off comes to rest about 2 % higher than `step_hertz`; with sleeping on (the default) it freezes too
  early, 5 to 12 % too high and 2 to 5 degrees too steep. The releases 1.0.2 and 1.1.0 press grains into each other with sleeping on, by up to half a diameter, and never come to rest with sleeping off. On a smooth floor a heap of spheres keeps spreading with `step_hertz` and with
  sleeping off, which is no fault; with sleeping on it freezes, on main 25 to 115 % too high after 40 time units. Tables, and what to know before using `step_hertz`: [`docs/KNOWN_FAULTS_DEM.md`](docs/KNOWN_FAULTS_DEM.md).
- **Beds of grains of very different weight:** with friction and sleeping on right up to a radius ratio of 4.5 and 70 times the weight (4 starts each). **At a radius ratio of 5 one
  bed of 4 still blows up** (17 times the speed of free fall), at 100 times the weight single grains can leave the box. Use `step_hertz` there. With sleeping off such beds do not
  blow up, but do not come to rest from about 30 times the weight on. Without friction beds of different weights do not come to rest from a mass ratio of 3 on (0.05 is enough).
  Cubes of two sizes can fall asleep while they overlap by 0.08 to 0.09 of the large one. (`dem/docs/deep_beds.md`.)
- **Friction of sliding grains that are not spheres, without gravity:** its size is right, but it does not point straight
  against the sliding. Angle between the two in random impacts on a plane: ellipsoid 2:1.4:1 median 5, largest 14 degrees;
  cube 3 and 22; ellipsoid 4:1:1 11 to 14 and 30; box 4:1:1 13 and 42. Under gravity (ellipsoid 4:1:1) the median is 3.
- **A body that only turns into a wall, without gravity, gets no impulse** (with friction or without; main before and after this change, the releases were not run). An
  ellipsoid 4:1:1 at rest whose end turns into a plane at 1 rad/s keeps its spin of 1 and gets no velocity; the overlap
  correction pushes it 0.19 (its long half axis is 1) away in 0.4 time units. With a drift of 0.01 towards the plane it
  bounces: velocity 0.29, spin -0.10. A gravity of 1e-3 towards the plane does the same (0.30 and -0.07).
- Positions are single precision. `step` is good up to about 1000 diameters from the origin. `step_hertz` needs a displacement per step above 1e-6 of the
  largest coordinate: at the limit a collision is 7 % off, and slower grains stand still.
- `step_hertz`: the first step of a flat contact is damped too much (0.5 % of the impact speed for a cube landing flat at t_c/530).
- A deep bed can still move for a moment: it sinks 0.02 to 0.07 diameters, without overlap (60 layers, 25 of 48 runs).
- Nearly elastic dense flow under gravity loses energy it kept before (restitution 1: -69 % in 3 time units; no difference at 0.9).
- Grains pass into each other for a moment when the impact speed times the time step exceeds 0.15 diameters. A bed pressed only by external
  forces, without gravity, is still crushed.

### `peclet-pnm`

#### Added

- **`extract_network_flow` (single-rank and `_mpi`) returns the per-throat and per-pore quantities
  needed for an energy balance of the network** (paper A7, step 0).
  - Per throat, per unit density and oriented like `throat_flow`: `throat_momentum_flux_zyx`,
    `throat_kinetic_energy_flux`, `throat_pressure_work_flux`, `throat_normal_zyx`,
    `throat_centroid_zyx`, and `throat_dp_mean` (the volume-mean-pressure difference including the
    drive).
  - Per pore, over its watershed segment: `pore_volume`, `pore_mean_pressure`,
    `pore_mean_kinetic_energy`, `pore_mean_velocity_zyx`, `pore_volume_centroid_zyx`.
  - The existing outputs are byte-identical (`tests/regression/state_hash.py`). The new arrays agree
    across MPI ranks to the atomic-sum order, as the existing ones do.
  - `scripts/verify_network_flow.py` gains momentum, kinetic-energy and per-pore energy-balance
    checks. It now pins `set_advection(False)` for its Stokes cases, which follows the flow advection
    default above.

- **`extract_network_flow(..., labels=)`** (single-rank and `_mpi`): run every stage after the segmentation on given
  pore labels (int32, 1..N, 0 = none). pnm's own ascent labels reproduce the default result bitwise.
- **`extract_network_flow(..., segmentation="morse", scene=, max_ascent_step=)`** (single-rank and `_mpi`): pores
  from the partition of the particles' analytic distance function (unions of spheres, boxes and finite cylinders,
  the `scene` tuple of `peclet.flow.Solver.set_scene`) instead of the voxel ascent; windows between pores found as
  saddles of that function, measured by rays; the flow outputs on the merged labels carry the prefix `pnm_`.
- **Per-patch moment frames and film ties** in `extract_network_flow`: `pore_frame_status`, `throat_frame_status`,
  `throat_tie_faces`, `num_tie_faces`, `throat_area_moment_zyx`, `throat_flux_moment_zyx`, `throat_leg_zyx`,
  `throat_inscribed_radius`, `pore_gyration_zyx`.
- **`solve_network_flow(network, coefficients, rho, mu, grad_p_zyx, ...)`**: flow on the extracted network from a
  convex per-throat and per-pore dissipation law (damped Newton on the element-condensed system), returning throat
  flows, pore potentials, dissipation and a `state` whose `adjoint` gives loss gradients; `NetworkFlowState`,
  `DistributedNetworkFlowState`.
- Input validation of `extract_network_flow(_mpi)`, `mpi_block` and `solve_network_flow`: a triple of the wrong
  length, a non-finite value or a non-positive spacing raises `ValueError` naming the argument (collectively in MPI).
- `docs/network_solve.md`: what the extraction and the network solve compute, units, conventions and known limits.

#### Changed

- **Behavior change: film faces split equally among their nearest core patches.** A film face (a face with a
  solid-centered cell) at equal face-hop distance from m core patches now contributes 1/m of every summed quantity
  to each of them; before, it joined the minimum-label reachable core patch. `throat_flow` and `throat_area` change where such
  ties occur: 10 of the default-path `tests/regression/state_hash.py` lines (`network_flow` throat_flow/throat_area)
  differ from pnm 1.0.3. More than 4 tied patches raise.

#### Fixed

- **The umbrella's `pnm` pointer was wrong since `1fc2131` (2026-12-08)**: that commit names pnm `0d1ef44` but recorded
  `3f646ed` (2026-11-17), so an umbrella checkout had a pnm without the Morse route, the network flow solve and
  `labels=`. It now records `85cea18` (`0d1ef44` plus line breaks in three files). pnm's own main was right throughout.
- **`SDFReader.read_vti` refuses a header with missing or unreadable numbers** (pnm `fba4eb1`). An incomplete `Origin` or
  `Spacing` was read without an error and gave wrong positions or cell sizes. A file without `Spacing` is now refused too;
  a missing `Origin` stays 0 0 0.

### `peclet-amr`

#### Changed

- **Behaviour change — "advection default": momentum advection is ON by default** in `Flow`
  (`AmrFlow` and its host oracle), as in `peclet-flow`; a script that never called
  `set_advection` used to solve unsteady Stokes. Scheme unchanged (SOU, implicit FOU + deferred
  correction). **Stokes scripts must now call `set_advection(False)`**; every amr test, benchmark
  and example that relied on the old default does.
- The CUDA build compiles again (device-kernel member functions of the AMG bottom solve and the
  multigrid made public, as nvcc requires; no numerics change).

### `peclet-coupling`

#### Changed (named numerics change)

- **The numbers of every `CfdDem` run on the staggered solver change: the drag now sees the gas velocity in the grain's own cell.** flow
  keeps u, v and w on the lower faces of a cell; the drag read them as if they were cell values, half a cell off along each axis. Now it takes
  the mean of the two faces of the cell, so gas and grains exchange the same momentum. Fixed beds: drag over pressure drop times area
  1.0000 instead of 0.984 to 1.014 in small uneven beds and 1.001 to 1.002 in random beds; the lowest layer of a bed gets 0.83 of the Ergun drag of
  the layers inside (0.67 before). A bubbling bed of 24,300 grains, 10 cells of 3 grain diameters high, at 1.8 times the minimum
  fluidization velocity (8 pairs of runs): drag -0.6 % of the weight (standard error 0.15), pressure drop unchanged, load on floor and
  walls +0.5 %, **bed height +5.6 %**. `SolverColocated` keeps its velocity in the cell: only its ghost values at walls change.
- At a side that is not periodic, the velocity beyond the boundary is that of the cell at the boundary, as for the void fraction. Before,
  the value of the opposite side of the box stood there. The upper face of the last cell is flow's own (wall, inflow, outflow), in every
  evaluation, also in calls of `compute_forces` between two steps; until the first `step()`, after `rebalance()`, and in a loop of your own with
  `flow.step()` the lower face of that cell stands in, because flow does not say whether its outer face is up to date.
- **`CfdDem(porous=True)` raises `ValueError` for a body set with `set_solid(phi)`**, without cut cells: set it with `set_solid(phi, True)`.
  See Fixed.
- `last_slip` and `slip()` are the slip that the drag law used. Next to an immersed solid they were another one.
- The drag step costs 0.84 to 0.88 of the time it took.

#### Fixed

- **On several ranks, a rank without grains no longer adds old drag to its neighbor.** Where a bed ended at the block of an empty rank, the drag
  coefficient of its last layer grew in every step, and the gas stopped or diverged. Only with a flow built with MPI (its wheels on PyPI have none).
- **`CfdDem(porous=True)` no longer erases an immersed body.** The volume-averaged gas needs flow's cut-cell pressure operator; where flow had none,
  the driver installed one with a geometry of fluid alone, also over a body set with `set_solid(phi)`. The gas then went through the body, without a
  message. In peclet-coupling 0.3.0 to 1.2.0 with peclet-flow 0.4.0 or later. A body set with `set_solid(phi, True)` or
  `set_solid_from_scene()` was never touched, nor was `porous=False`.
- **`ResolvedCfdDem` raises when `flow` or `dem` is distributed over ranks.** It has no parallel form; each rank resolved its own grains
  only. A simulation of its own on every rank is allowed.
- **An `mpi4py` that cannot be imported, or that belongs to another MPI and reports one rank, raises** in a run on several ranks; both
  drivers counted it as one rank and coupled every rank for itself.
- **`step()` of both drivers raises when gravity acts in `dem` and its velocity iterations are 0**, dem's default: the velocity of grains
  at rest then grows as g t, and the fluid sees grains that fall. Call `dem.set_solver_iterations(10, 8)` or similar. Needs a `peclet.dem`
  with `solver_iterations`; with an older one nothing is checked.
- **`examples/fluidized_bed.py` is a fluidized bed now**: 0.5 mm glass in air at 1.8 times the minimum fluidization velocity, in SI units. It
  used to run at 1500 times that velocity.

#### Removed

- The private function `_coupling.interpolate_velocity`; the kernels `compute_drag_implicit` and `compute_drag_feedback` return the gas
  velocity at the grains and take it as an argument. Nothing in the public API changes.

#### Changed

- `CfdDem(advection=False)` now switches the gas advection off explicitly instead of relying on
  flow's former default (the default `advection=True` is unchanged).

#### Documentation

- `examples/fluidized_bed.py` returns `pressure_drop`, times the area of the open cells over the weight, and says that flow charges whole cells;
  `tests/test_fluidized_bed.py` holds the drag to it within 0.3 %.
- README: what gas and grains exchange, and what is left (the lag of the semi-implicit drag, first order in `fluid_dt`, zero in a steady
  state). `examples/fluidized_bed.py`: its table is measured again with flow e55310d and dem 27b7e48.
- `ResolvedCfdDem(buoyancy=)`: the text had it the wrong way round. `True` (the default) belongs to a fluid without gravity, the usual
  periodic box; with gravity in the fluid equations use `False`, or the buoyancy is counted twice. Behaviour and default are unchanged.

## [1.5.0] — 2026-10-23 — a faster distributed VoF step, solids in scalar transport, and balanced partitions by default

`peclet-flow` 1.4.0 · `peclet-coupling` 1.2.0 · metapackages `peclet` and `peclet-cu13` 1.5.0.
Unchanged and still pinned: `peclet-dem` 1.1.0, `peclet-pnm` 1.0.3, `peclet-voro` 1.0.4,
`peclet-morton` 1.0.2, `peclet-geom` 1.0.1, `peclet-amr` 0.2.0 (their commits since their tags touch
docs, scripts or packaging metadata only). They keep their `PECLET_CORE_TAG v1.3.0` pins: the pin is
build-time only, and the one run-time contract between packages that core touched since — the
weighted ORB that flow and dem build the shared CFD-DEM partition from — is byte-identical from core
v1.3.0 to v1.7.0 (`SplitAxis::Balanced` applies only to unweighted decompositions that ask for it).
`peclet-halo` / `peclet-core` 1.5.0, 1.6.0 and 1.7.0 were released on their own (sections below);
flow and coupling pin `v1.7.0`, and `peclet[mpi]` now installs `peclet-core` 1.7.0.

### `peclet-flow` 1.4.0

#### Added

- **Cut-cell scalar transport with solids** (opt-in: `add_scalar(name, D, cutcell=True)`). A
  transported scalar sees the immersed bodies as cut cells with a probe-flux wall condition, second
  order for Neumann, Dirichlet and Robin walls (`set_scalar_wall`), conjugate transport into the
  solid (`set_scalar_solid`, `get_scalar_solid`), sources (`set_scalar_source`), a mean-gradient
  closure for periodic beds (`set_scalar_mean_gradient`, `diagnostics.scalar_mean_flux`), and a
  steady solve (`solve_scalar_steady`) beside the transient advance; `set_scalar_residual_tolerance`
  (the velocity solver's criterion, one spelling), `diagnostics.set_scalar_max_iterations(max_iter)`;
  per-body wall fluxes `diagnostics.scalar_wall_flux`, budgets and
  solver statistics `diagnostics.scalar_budget` / `scalar_census`, the cut-cell record
  `diagnostics.scalar_geometry` / `scalar_facets`. Conservation is exact in the discretization; the
  solver residual is reported, never fixed up. Staggered grids and the collocated cut-cell
  projection; refused by name: the collocated `'ghost'` scheme, collocated open faces, porous
  continuity, moving scenes. Legacy scalars (`cutcell=False`, the default) are unchanged.
- `diagnostics.set_pressure_vcycle_precision('fp64' | 'fp32' | 'auto')` and
  `diagnostics.pressure_vcycle_precision` — an FP32 V-cycle below the exact FP64 PCG/FCG, with an
  FP64 restart (latched for the run) on a cap or breakdown; single rank and distributed.
- `diagnostics.set_pressure_initial_guess('zero' | 'projected')` (opt-in; default `'zero'`):
  A-norm projection onto the last one or two pressure solutions.
- `diagnostics.set_pressure_prefactor_hoist(bool)`, `diagnostics.num_pressure_prefactors`,
  `diagnostics.num_pressure_chebyshev_restarts` (developer tier).
- With np > 1, `init_mpi` prints one line on rank 0 naming ranks whose OpenMP threads straddle L3
  (CCD) domains (no result effect). `initMpi(dec)` refuses, on every rank, a decomposition the ranks
  do not share.

#### Changed (named numerics changes)

- **The GPU pressure V-cycle defaults to `'auto'`**: FP32 where eligible on device backends, at
  every np, with the FP64 restart; host `'auto'` is `'fp64'`, so host results are bitwise unchanged.
  Device fields move in the last digits (~1e-13 relative); 66 probe configurations 0 violations,
  2000 steps 0 restarts. ~5 % per step on one H100 (16.9 → 16.1 ms), −28 % projection on an
  RTX 5080, never slower at np > 1. `'fp64'` restores the previous solve.
- **The default decomposition (`set_decomposition(0)`) is the AUTO policy**: the legacy aligned ORB
  where it is exactly balanced (bit-identical there), otherwise a balance-aware coarse-first
  partition (core `SplitAxis::Balanced`), otherwise the better of legacy and the balance-aware
  aligned ORB; it never cuts an axis the legacy ORB leaves whole. **np > 1 partitions change where
  the legacy split is inexact** (bubble column np 3/12/24): fields within 5.9e-14 of the legacy
  partition, iterations identical; the bubble column at 24×1 was 2:1 imbalanced under legacy.
  `set_decomposition(1)` is the legacy ORB; explicit levels ≥ 2 are unchanged (2394/2394 published
  partitions byte-identical). The policy keeps legacy's set of split axes unless legacy's max/mean
  load is ≥ 5/4; this guard reverts 14 census configurations to the legacy partition (128×96×64
  at np 12 among them). The box-shell launch of the auto 12×2 column no longer runs serially on one
  thread (6.2 ms/step on genoa); bitwise.
- **Host backends use the `'direct'` pressure bottom where eligible** (single rank: FP32
  block-tridiagonal factor + FP64 FCG, replacing GraphAMG; distributed: solved redundantly on every
  rank from the allgathered bottom). 50-step difference 3.3e-14 single rank, 2.3–3.6e-14 at np > 1,
  pressure iterations identical; `set_pressure_bottom_solver('algebraic')` restores GraphAMG.
  Workstation 8×3: 61.4 → 53.6 ms/step.
- VoF tier-3 curvature fallback (core 1.5.0's moment kernels): a recorded round-off change, 50-step
  max relative 2.7e-14 host / 2.5e-14 CUDA, iterations identical; tier 3 3.55 → 0.58 ms on an
  RTX 5080.
- Host pressure-MG sum reductions run in pencil order; the Chebyshev driver re-estimates its spectral
  bounds from the previous estimate after a variable-density rebuild (cold re-estimate on a guard,
  counted); VoF block statistics are reduced in one launch per step (device: fixed 512-cell tiles) —
  diagnostics order only.
- **Scalar and phase-change energy inputs are physical under an armed extent** (a fix of the
  physical-units contract): `add_scalar`'s diffusivity, mass fluxes, latent heat, conductivity,
  ρc_p and the closures on ρ/μ/forces are converted at the boundary; the getters report physical.
  Scripts that passed cell-unit values to a solver built with `extent=` change result.
- **VoF blocks under a physical domain** (`Solver(cells, extent=…)` with `enable_vof_blocks`): the
  step handed its internal dt to the physical-unit block advector, which converted it a second
  time (the first step hit the Weymouth–Yue cap), and the block CSF kept a σ from before the first
  `set_dt` (1/t_ref² too strong). Both fixed; cell-unit runs are bitwise unchanged (ctest
  `vof_blocks_physical_units`).
- **Open boundaries keep their high-side face plane.** Ghost fills of the MAC face fields wrapped
  every axis, so a non-periodic high-side face (outflow or inflow) carried the low boundary's
  face; the collocated projection and the collocated VoF bridge exposed it, and legacy scalars
  read the wrapped plane. Periodic axes are untouched (ctest `open_face_plane`, np 1–3).
- **Scalar inflow.** A scalar's ghosts are filled before the old state is frozen, so the first
  step after `set_field` (or a coupling or VoF write) no longer upwinds from stale ghosts; at a
  Dirichlet face that is also a velocity inflow the advection upwinds the prescribed value, not the
  Dirichlet reflection (a plug's inventory was U t + 0.5 cells; now U t to 6e-14, ctest
  `scalar_inflow`). Results change for scalars written before the first step (state hash
  `scalar`). Trade: on a smooth inflow profile the first interior face carries an O(h) error
  (gh/6 coded limiter, gh/4 second-order upwind).

#### Changed (performance, bitwise)

- Distributed host step: the pressure-MG stencil exchanges are faces-only with rank-local periodic
  axes read in-kernel; core 1.6.0's halo transport (persistent requests, one pack launch, on-node
  shared memory: 10.9–12.5 → 1.1–1.7 µs per exchange); fused host Krylov reductions; host VoF
  kernels and momentum ghost fills in fewer launches.
- Device step: no global synchronization inside `step()` (ctest `device_sync_budget`), GPU-resident
  coarse tail with the bottom factor on a side execution instance.

#### Known limitations

- Cut-cell scalars: particles in contact do not converge at R/h 8–32 (no contact model yet);
  collocated open faces are refused.
- Distributed host runs: threads per rank must divide the cores of an L3 domain; 8×3-type layouts
  on 8-core CCDs are slow (+17.6 ms kernel time on genoa), whatever the partition.
- `peclet-cu13[cfd-dem]` also installs the CPU `peclet-flow` and `peclet-dem` (coupling's own
  dependencies; 1.1.1 had the same), which overwrite the `-cu13` modules: CFD-DEM then runs on the
  host backend. Install `peclet-cu13`, then `pip install --no-deps peclet-coupling`
  (docs/DEPLOYMENT.md). Fix in the next cycle.

### `peclet-coupling` 1.2.0

#### Changed

- **The void-fraction floor `CfdDem(eps_min=…)` defaults to 0.05, down from 0.25** (also the default
  of `_coupling.compute_void_fraction`). The floor is a division guard for the 1/ε factors in the
  drag closures and the porous projection, not a physical packing limit: the minimum voidage
  depends on particle shape and size distribution (spheres ~0.36, wide bidisperse mixes and
  ellipsoids ~0.25, space-filling shapes → 0), so 0.25 capped the drag of dense non-spherical and
  polydisperse beds. Results change wherever a cell's ε fell below 0.25. For a noisy deposit at a
  cell of about one particle diameter, set `smooth_length` (~1.5 d_p); pass `eps_min=0.25` to
  reproduce earlier runs.
- Pins core `v1.7.0`.

## [1.4.0] — 2026-10-04 — steady states in a third of the steps, and the force on a body by its name

`peclet-flow` 1.3.0 · `peclet-coupling` 1.1.1 · metapackages `peclet` and `peclet-cu13` 1.4.0.
Unchanged and still pinned: `peclet-dem` 1.1.0, `peclet-pnm` 1.0.3, `peclet-voro` 1.0.4,
`peclet-morton` 1.0.2, `peclet-geom` 1.0.1, `peclet-amr` 0.2.0 (their commits since their tags touch
docs, scripts or packaging metadata only). `peclet-halo` / `peclet-core` 1.4.0 was released on its
own earlier the same day (section below); flow and coupling pin its headers (`PECLET_CORE_TAG
v1.4.0`) and `peclet[mpi]` now installs it.

### `peclet-flow` 1.3.0

#### Added

- **`peclet.flow.march_to_steady(solver, monitor, ...)`** marches a solver to its steady state and
  returns a `MarchResult` (`converged`, `steps`, `accelerated_steps`, `reason`, `num_restarts`,
  `monitor`). By default the march is Anderson-accelerated (type II, on the device, through core's
  `AndersonCore`); `accelerate=False` is the plain march with the same stop test. On a dense
  staggered bed (φ 0.6, N = 64) it certifies in 93 steps instead of 325, 3.4–3.9× less wall time.
  Staggered `Solver`, and `SolverColocated` with the `'ghost'` scheme; configurations the
  accelerator cannot take (VoF, variable ρ/μ, moving scenes, cell forces, …) raise with the reason
  and point at `accelerate=False`.
- `diagnostics.set_pressure_bottom_solver('auto' | 'direct' | 'algebraic')` (developer tier)
  selects the engine of the agglomerated pressure bottom.

#### Changed (named numerics changes)

- **On GPU backends the pressure multigrid's bottom is solved on the device** (`'auto'`, the
  default, selects `'direct'` where eligible: single rank, a bottom of at most 8192 cells with at
  most 64 fluid components, solids allowed): an FP64 flexible CG to 1e-5, preconditioned by an
  FP32 block-tridiagonal direct factor refactored once per operator change, with no host transfer.
  It replaces the host GraphAMG bottom there. Bubble column on an RTX 5080: 42.6 → 36.1–37.4 ms
  per step; over 50 steps the fields differ from the GraphAMG bottom by at most 2.7e-14 (relative)
  with identical outer iterations on every step. Host backends and the distributed path keep
  GraphAMG and are bitwise unchanged; `'algebraic'` restores the previous engine on a GPU.

#### Changed

- A faster VoF step with identical results (bitwise on CUDA and host): the parabolic-fit
  curvature fallback runs one GPU team per target cell (core 1.3.2's `pvFitTerm` / `pvFitAccum`
  split), and the batched marker-block container's last tier runs on persistent warp teams
  (14.8 → 7.4 ms per call on the bubble column).

#### Deprecated

- **`Solver.hydro_force_torque()` is deprecated and warns: it is not the force on the bodies.**
  It returns the reconstructed surface-traction integral, which under-reads the drag by ~30 % at
  every resolution (traction / reaction 0.685–0.730 over φ 0.008–0.45 and N 24–128; the central
  difference spans the wall, so the deficit is in the viscous part) and a spinning sphere's torque
  by 28–41 %. The force and torque on the bodies is **`hydro_force_torque_reaction()`** — the
  discrete momentum reaction, exactly conservative; its torque reads 1.019–1.027 of the exact
  periodic-array value at 6–12 cells per radius. The traction, with its pressure/viscous split,
  is **`diagnostics.hydro_force_torque_traction()`**. The old name returns the same array as before
  and raises a `DeprecationWarning` naming both; it goes at the next major release. A consistent
  traction (from the momentum operator's small-cell-robust wall reconstruction) is planned.

#### Fixed

- `hydro_force_torque()` (the traction) applied the index → physical conversion twice under a
  physical domain: 0.019× the reaction at `extent` 1, 3e-8× at 7.3. Cell units were unaffected.
- `enable_vof_momentum` together with the VoF marker-block container now raises (in either
  order). Momentum-consistent transport skips the step that advects the markers, so with both on
  every marker stayed frozen while the momentum moved.
- Pinned to core v1.4.0.

#### Known limitations

- **`march_to_steady`'s `converged=True` certifies stationarity at the given dt**: the state passed
  the stop test on consecutive plain steps. It does not certify that a plain march from the initial
  state would reach it. Without advection (Stokes) the steady state is unique. With advection,
  above a flow instability (a wake past its Hopf point) Anderson can converge to an *unstable*
  steady branch that a time march would never show; check such cases with `accelerate=False` or by
  stepping on from the result. The stop test assumes no mode decays slower than `slow_rate` per
  step; where one does it under-reads the remainder (dense bed at rtol 1e-10: ~1.4e-8 from the
  steady state), so treat certificates below ~1e-8 on such geometries as approximate.
- **The pressure in sealed fluid pockets is arbitrary.** Fluid cells that no open face connects to
  the rest of the flow are out of reach of the pressure projection, so their pressure level is
  undetermined (a dense sphere bed, φ 0.6 at N 64, has 126 such cells in 115 pockets). The force on
  each body and the permeability, from `hydro_force_torque_reaction()`, are unaffected: they move
  by at most 1e-7. The surface-traction diagnostic `diagnostics.hydro_force_torque_traction()` is
  affected: per-body forces by about 2e-4 of the force, and on the collocated grid the bed-total
  traction is biased as well. Averages of `get_p()` that include pocket cells shift by 1e-3 to 4e-3
  of the pressure range for each pressure range by which the pockets are offset. A pocket mask and
  a corrected traction are planned after this release.
- **In cell units, `cell_centers()` and an analytic scene disagree by half a cell.** Without an
  `extent`, `cell_centers()` returns `i + 1/2` (origin 0, spacing 1), while `set_scene` places cell
  (i, j, k)'s centre at (i, j, k). An SDF sampled on `cell_centers()` for `set_solid` and the same
  body given to `set_scene` are therefore offset by half a cell. With a physical domain (`extent=`)
  both use `origin + (i + 1/2) h` and agree. The docstrings now say so; unifying the cell-unit
  convention changes results and is deferred to 2.0.0.

### `peclet-coupling` 1.1.1

- `ResolvedCfdDem(force_method="traction")` reads flow's `diagnostics.hydro_force_torque_traction()`,
  and falls back to `hydro_force_torque()` on flow 1.2.0 and older (no `diagnostics` namespace).
  The default `"reaction"` is unchanged.
- Pinned to core v1.4.0.

### Metapackages `peclet` / `peclet-cu13` 1.4.0

- Pins `peclet-flow` 1.3.0 / `peclet-flow-cu13` 1.3.0 and `peclet-coupling` 1.1.1; `[mpi]` installs
  `peclet-core` 1.4.0.
- The PyPI page no longer claims Lees–Edwards boxes for `peclet.voro`: they existed only in the
  retired half-edge engine.
- The containers install `peclet.geom` in every image and `peclet.amr` in `peclet-cpu`, so the
  images carry the family the container docs describe; the documentation site generates its Python
  API pages from the released `peclet-cpu` image.

### Tested

On the workstation (RTX 5080), 2026-10-03/04, against the host-openmp and nvidia-cuda prefixes with
MPI on:

- `peclet-flow` 1.3.0: 194 of 194 ctests on each backend (kernel tests, the distributed suite at
  np 1, 2, 4 and one np 8 rung, and the Python tests; the two `bench` instruments excluded). The
  analytic verifications pass on both: periodic spheres (exact no-slip Stokes), the developing
  channel, and the backward-facing step (reattachment x_r/S = 5.26 and 8.16 at Re_S 100 and 200,
  identical on the two backends).
- `peclet-coupling` 1.1.1: 3 of 3 on each backend; `force_method="traction"` runs on flow 1.3.0
  without a `DeprecationWarning` and fills the pressure/viscous split.
- The quick start on `README.md`, `docs/index.md` and the Colab notebook executes against flow
  1.3.0 (N = 32: k = 1.2410e-01), and every peclet call on the doc pages and member READMEs exists.

## [1.3.0] — 2026-09-27 — one partition for fluid and particles, and a distributed DEM that conserves momentum

`peclet-flow` 1.2.0 · `peclet-dem` 1.1.0 · `peclet-coupling` 1.1.0 ·
`peclet-amr` 0.2.0 · `peclet-pnm` 1.0.3 · `peclet-voro` 1.0.4 · `peclet-morton` 1.0.2 · `peclet-geom`
1.0.1 · metapackages `peclet` and `peclet-cu13` 1.3.0. `peclet-halo` / `peclet-core` 1.3.0 was
released on its own on 2026-09-26 (section below) and every member now pins its C++ headers
(`PECLET_CORE_TAG v1.3.0`); `peclet[mpi]` installs 1.3.1, which adds only the promised
`DeprecationWarning` on the old `peclet.core.*` spellings (section below; headers identical).

### `peclet-flow` 1.2.0

#### Changed (named numerics changes)

- **Volumetric forces are applied where the velocity lives.** A per-cell body force
  (`enable_cell_force`: the CFD-DEM feedback, Boussinesq buoyancy) and the drag coefficient
  (`enable_drag`) are now evaluated at the velocity unknown's position by one rule for every
  equation: on the staggered grid the mean of the two cells sharing the face, on the collocated grid
  the cell value. Before, the constant-density path applied the cell value half a cell off the face
  (first order), and on the variable-density, non-porous path the drag's right-hand side and its
  implicit diagonal used different values. Surface forces (pressure, viscous stress, surface
  tension) are unchanged: they are integrals over the control volume's faces, not interpolated
  cell values.
- **Variable viscosity on the staggered grid is taken on the velocity control volume's own faces.**
  Each velocity component used to see the viscosity half a cell shifted. A mirror-symmetric pair of
  runs now stays symmetric to round-off (asymmetry 1e-2…3e-2 → 1e-14); in the bubble column the
  bubbles had collected at one wall.
- **Collocated variable density and surface tension.** The pressure, surface-tension and body
  forces enter the implicit momentum predictor instead of a face-acceleration kick after it, and a
  balanced-force pre-projection (`set_balanced_force_projection`) is on by default in that
  configuration (off, with a one-time notice, when the domain has an inflow or outflow face): a
  fluid at rest under gravity with a density jump stays at rest to ~1e-12.
- **Collocated advection uses the projected, divergence-free face velocity** (the
  Almgren–Bell–Colella prescription) instead of the average of the two cell velocities, so the
  advective flux is conservative. This was the last uniform-grid difference from `peclet.amr`.

#### Changed (API)

- `diagnostics.rebalance_by_weights(w)` builds a weighted partition whose cuts sit on multiples of
  `2^a` — so the pressure multigrid can coarsen `a` levels in place before any redistribution —
  and **returns that alignment**. A code that co-decomposes with flow must build its partition from
  the same weights *and* this alignment (dem's `migrate_to_weights(w, align=)`).
- `predict_hierarchy(..., weights=)` forecasts the multigrid ladder after such a rebalance and then
  returns `(rows, align)`; without `weights` it returns the rows alone, exactly as before.
- **`init_mpi` must precede the geometry**, and now raises otherwise. A geometry built first left
  each rank with a pressure hierarchy for its own block as if it were a periodic domain: every solve
  converged, but the projected velocity kept each block's divergence (max |div u| 7.5e-2 at np 2).
- A variable viscosity with an explicitly requested velocity multigrid raises `ValueError` (the
  V-cycle takes a constant viscosity and used to ignore the closure silently).
- `set_superficial_velocity(enabled, axis, velocity)` holds the mixture superficial velocity along
  a periodic axis.

#### Added

- **Coarse-level multigrid stages** from core 1.2.0: the telescope's stage policy and field movement
  are core's, and a weighted level-0 partition takes a Repartition stage instead of collapsing onto
  few ranks.
- VoF marker blocks: a curvature admissibility clip (|κ| ≤ 1/Δ_min), removal of sub-grid debris
  with its volume returned exactly to the interface, and a capillary time-step bound that
  accounts for overlapping (gas–gas) interfaces (`diagnostics.set_vof_phantom_capillary_bound`,
  default on). The overlap failure of colliding bubbles traced to debris curvature.
- A faster VoF step with identical results: face-form pressure-operator storage (32 instead of 56
  bytes per cell per read), fused periodic wraps, device-resident Krylov scalars, and batched
  kernels across all local marker blocks.

#### Fixed

- **ε^n survives a rebalance.** A redistribution whose blocks changed size reset the previous
  porosity to zero before the migrated field arrived, so the first porous projection after the move
  saw dε/dt = ε/dt (pressure off by 2e2 in coupling's rebalance test).
- VoF markers touching a low no-slip wall no longer gain or lose volume through it (per-marker
  volume drift 3.9e-3 → 7.7e-15 over 3000 steps).
- **The pressure solve no longer discards its correction on a uniform periodic bed.** When the
  right-hand side is round-off on a constant (the null space of the periodic pressure operator), the
  bottom-level CG divided 0 by 0; the NaN made the multigrid preconditioner report a non-finite
  value, and the solver zeroed the whole correction and marked the step CAPPED. The bottom CG now
  stops when p·Ap = 0, as core's GraphAMG PCG already did. Paths with p·Ap > 0 are bitwise
  unchanged; the porous fixed-bed Ergun case goes from 63 CAPPED warnings to none. Double operator
  storage had been credited with curing this; it did not.
- Pinned to core v1.3.0.

### `peclet-dem` 1.1.0

#### Changed — the distributed step

- **Momentum is conserved across rank boundaries.** Each contact now has exactly one owning rank,
  and ghost contributions are summed back onto their owners at every synchronisation, so a contact
  across a block face is resolved once rather than twice or not at all. Energy created at rank faces
  is gone (a restitution test gives the single-rank kinetic energy at np 2, 4 and 8), the tangential
  (Mindlin) spring no longer flips sign when a particle migrates (momentum drift 9e-4 → 3e-8 through
  18 migrations), and the multilevel coarse cycle treats aggregates as rigid bodies, conserving
  angular momentum to ~1e-7 (was 3e-3).
- **Run-to-run reproducible at every rank count.** The local particle order is canonical (by
  sending rank) instead of MPI message-arrival order, which at np ≥ 4 changed the contact
  colouring and hence the result from run to run.
- **No contact is missed across a rank face or a periodic wrap.** The ghost band is the global
  contact reach, 2.1 × the largest radius anywhere (was the rank's own largest radius); with core
  1.3.0 every periodic image of a particle within the band is exchanged (13–27 missed periodic pairs
  → 0 at np 2–8).
- **The overlap projection converges to one answer.** Positions are corrected by an accumulated,
  retractable push per contact: converged positions agree across rank counts to 5e-5 R (was
  1e-2 R), and clusters converge in about 3x fewer iterations.
- The cost of all this over the previous distributed step is +2–6 % per step.

#### Changed — contact physics (named numerics changes)

- **Restitution follows Moreau's law**: every closed contact approaching faster than the resting
  threshold targets a separation velocity of −e times its approach velocity. The previous rule gave
  a pre-separating contact the target zero, which created energy (+13 % in one step of a dense
  e = 1 cluster). The `'poisson'` restitution model is unchanged.
- **Tubes and boxes are found by their circumscribed radius**, so end and corner contacts are
  detected (two coaxial tubes overlapping by 0.3 used to produce no contact at all).
- In the Hertz engine, a sphere's contact radius is its own radius, not the largest radius in the
  shape registry (in a mixture with tubes a sphere read up to 1.8x its size).
- The overlap projection weights each contact by the translational effective mass only, matching the
  translation-only correction it applies. Spheres without spin are unchanged; non-spherical bodies
  and spinning spheres change within the solver tolerance.

#### Added

- **`migrate_to_weights(w, align=)`**: rebuilds exactly the aligned weighted partition flow's
  `rebalance_by_weights` returns, so particles and fluid own the same blocks. `align=1` (default) is
  the previous weighted partition.
- **Opt-in two-way shell detection**, `set_shell_detection('one_way' | 'two_way')` (XPBD engine): a
  thin rim or edge of one body pressed into a flat face of another, between its surface sample
  points, is seen (a tube dropped on a box falls through with `'one_way'` and rests with
  `'two_way'`). The default `'one_way'` is byte-identical to before.

#### Fixed

- Two deadlocks of the distributed step at np ≥ 2–4: a rank that received no ghosts skipped the
  ghosts it owed its neighbour, and the Verlet-skin rebuild was decided per rank while the rebuild is
  collective. An empty rank no longer forces a halo rebuild on every step.
- An explicit ghost band below the contact reach is raised to it.
- README and PyPI page: the MPI tests run on `peclet.halo`; the CUDA distribution is named.

### `peclet-coupling` 1.1.0

- **One partition for fluid and particles from construction on.** `CfdDem` builds its first
  partition from the combined CFD + DEM cost and re-balances onto the same combined weights, with
  dem following flow's *aligned* partition (`migrate_to_weights(w, align=)`); co-location is
  asserted after every co-rebalance and at the first moving step. Before, flow and dem started on
  different partitions (48³ at np 4 put 11107 particles outside their rank's flow block). Fixed
  beds are not re-partitioned. **Requires `peclet-flow` 1.2.0 and
  `peclet-dem` 1.1.0.**
- **Particle radii follow their particles through every migration.** Multi-rank, the driver kept
  the construction-time radius array in the pre-migration order, so after a rebalance particles
  were handed another particle's radius — wrong drag in any polydisperse moving run. The radii are
  now re-derived from dem's migrated per-particle scales.
- Every kernel is ordered against flow's and dem's CUDA streams; the smoothing kernel iterates
  x fastest on every backend.
- The PyPI page names the distribution it ships; pinned to core v1.3.0.

### `peclet-amr` 0.2.0

#### Changed

- **Public names follow `peclet.flow`**: `Flow.set_pressure_bottom(mode=)`,
  `Flow.set_pressure_bottom_extent(cells=)`, `Flow.pressure_bottom_extent`, `predict_hierarchy`
  (none shipped in 0.1.1, so no aliases), and the pressure driver is `Flow.set_pressure_pcg(on)`.
- **Coarse-level multigrid stages are on by default.** Where the distributed pressure ladder can no
  longer coarsen in place, a level merges onto sibling ranks or is repartitioned (core 1.2.0),
  falling back to a replicated tail only where nothing lifts; the coarsest level of a badly factored
  mesh is solved exactly (AMG-preconditioned CG) instead of smoothed. The multigrid now continues
  below the root brick.
- **The quadratic coarse/fine flux (`cf=1`) is the default** on graded meshes: the solver is second
  order across a 2:1 interface. `set_cf_scheme(0)` reproduces pre-0.2.0 graded results (and, like
  `cf=1`, must precede `set_solid`).
- At a 2:1 seam the convective flux reconstructs from the upwind side with level-aware samples.

#### Fixed

- **A cut-cell wall at a coarse octree level was 4^L too stiff** (an effective viscosity μ·4^L in
  the wall cells): plane Poiseuille came out as the exact parabola shifted bodily by up to 1.4.
- The advecting face velocity is conservative again on graded meshes (a coarse/fine correction had
  re-introduced a divergence of 7e-3).

#### Added

- `Flow.set_pressure_tolerance(rtol)` and `Flow.set_momentum_tolerance(rtol)` (defaults are the
  previously hard-coded values).

### `peclet-pnm` 1.0.3 · `peclet-voro` 1.0.4 · `peclet-morton` 1.0.2 · `peclet-geom` 1.0.1

No change to results or Python API.

- **voro 1.0.3 was tagged but never published**: its CUDA wheel build ran the hosted runner out of
  memory (the runner itself was killed, so the fallback to fewer `nvcc` threads never ran). The
  CUDA wheel compiles voro's split per-subsystem sources, and the build ran six of them at once,
  each compiler peaking at up to 6.2 GB. 1.0.4 is the same code, with the CUDA wheel built from the
  split sources one compilation at a time, at one `nvcc` thread (identical results to the unity
  build the CPU wheels use).

- PyPI metadata: keywords, real classifiers, project links, and a `Changelog` URL pointing at this
  file; one citable author identity with the ORCID.
- READMEs (the PyPI pages) name the CUDA distribution and how to install either; voro's code sample
  calls `peclet.geom`, not `peclet.core.geom`. Every tag is gated on its landing page not naming a
  retired spelling.
- The `peclet-voro-cu13` wheel can build 3.1x faster with `nvcc --threads` (2268 s → 735 s on four
  cores, given the memory); the hosted release runner is capped at one thread (above). The sources
  are split into one translation unit per subsystem for development, and the wheel keeps a unity
  build so the split costs it nothing.
- pnm, voro and geom pin core v1.3.0 (geom's vendored headers are byte-identical).

## `peclet-halo` / `peclet-core` 1.7.0 — 2026-10-22 — a balance-aware split axis, on request

A core-only minor release (C++ headers; the Python surface `peclet.halo` is unchanged). No numerics
change for any existing caller.

#### Added

- **`decomp::SplitAxis::Balanced`**, an opt-in split rule of the unweighted `BlockDecomposer::init`
  (aligned overload taking a `SplitAxis`): each split takes the axis whose aligned cut is most
  exact, and the identical tree wherever `Longest` is exact. `Longest` stays the default; 2030
  existing decomposer constructions are byte-identical to v1.6.0, and weighted decompositions never
  use the rule. Built for flow 1.4.0's AUTO default decomposition.

## `peclet-halo` / `peclet-core` 1.6.0 — 2026-10-19 — the distributed halo transport

A core-only minor release (C++ headers; `peclet.halo` unchanged). Every change is bitwise for the
exchanged values.

#### Changed

- **`GridHalo` on host memory spaces**: the gather (self-copy + pack) is one launch; gathers and
  unpacks of at most 2048 elements run on the calling thread; tag 0 runs on persistent requests built
  at `init`; on-node partners exchange through an MPI-3 shared window with sequence flags (off-node
  partners keep MPI). Measured per exchange: 10.9–12.5 µs → 1.1–1.7 µs.
- `GridHalo` fences only where MPI needs it (a ~6 ms/step saving on flow's device np = 1
  distributed path).
- **`GridHalo::init` and the instance's destruction are collective** over the node communicator:
  every consumer creates and destroys instances at the same program point on every rank (flow and
  pnm verified).

#### Added

- `GridHaloTopology` `Neighborhood::Faces` — a faces-only ghost topology for stencil exchanges.
- Debug-only environment variables (no result effect): `PECLET_CORE_HALO_SHM=0` (the kill switch of
  the on-node transport), `PECLET_CORE_HALO_SHM_GROUP=k`, `PECLET_CORE_HALO_TIMEOUT`.

## `peclet-halo` / `peclet-core` 1.5.0 — 2026-10-09 — cut-cell geometry kernels and cheaper VoF curvature

A core-only minor release (C++ headers; `peclet.halo` unchanged).

#### Added

- `scheme/cut_cell_geometry.hpp` and `scheme/probe_flux.hpp`: the cut-cell geometric record and the
  probe-flux kernels (lattice offsets, fan-face apertures) shared by flow's cut-cell scalar transport
  and, later, amr and the VoF species hook.
- CI: an MPI-side header manifest gate.

#### Changed

- **VoF tier-3 curvature cost kernels**: per-cell polygon and area-moment caches, a support
  prefilter, lower-triangle accumulation and per-entry device accumulation. The device accumulation
  is a recorded round-off change in flow's tier-3 fallback (max relative 2.7e-14 over 50 steps,
  iterations identical; flow 1.4.0's entry).

## `peclet-halo` / `peclet-core` 1.4.0 — 2026-10-03 — Anderson acceleration of steady marches

A core-only minor release. One `v*` tag in `peclet-core` publishes `peclet-halo` and the
`peclet-core` compatibility shell at 1.4.0. It carries everything in 1.3.2 plus the C++ header below;
the Python surface (`peclet.halo`) is unchanged.

#### Added

- **`peclet::core::solver::AndersonCore`** (`solver/anderson.hpp`) — type-II Anderson acceleration of
  a steady march, grid-agnostic and on device. The caller owns the fixed-point map (one time step)
  and describes its state with an `AndersonState` (padded views, roles Velocity / Carried, ghost
  width); the metric is the velocity alone. It has no instability guard: stability evidence comes
  from the caller's plain steps (design: flow `doc/steady_acceleration.md`, revision 2). A restart
  restores the last map output, so the state never holds a rejected evaluation. MPI-free; its two
  collectives come from `solver/anderson_mpi.hpp` (`andersonComm(MPI_Comm)`), and np = 1 is
  bit-identical to serial (ctests `anderson`, `anderson_mpi` np 1/2/4). Built for flow's
  `march_to_steady`, which reaches steady state on a dense staggered bed in 93 steps instead of 325
  (3.4–3.9× less wall time); flow pins `PECLET_CORE_TAG v1.4.0`.

## `peclet-halo` / `peclet-core` 1.3.2 — 2026-10-03 — the PV-fit split

A core-only patch. One `v*` tag in `peclet-core` publishes `peclet-halo` and the `peclet-core`
compatibility shell at 1.3.2. Cut from `cb4c7ba`, not from core main's tip, which carries
unreleased Anderson-acceleration work; the release commit is merged back into main.

#### Added

- **`peclet::core::vof::pvFitTerm` / `pvFitAccum`** — `pvFitAdd` split into the per-neighbour term
  and its accumulation, with the arithmetic unchanged; `pvFitAdd` is their composition (ctest
  `vof_pvfit`: bitwise on 1e5 random cases including rejected ones, host and CUDA). Every existing
  caller is bit-identical. flow's team-per-target PV curvature fallback needs it, so flow pins
  `PECLET_CORE_TAG v1.3.2`.

## `peclet-halo` / `peclet-core` 1.3.1 — 2026-09-27 — the promised DeprecationWarning

A core-only patch released with family 1.3.0. One `v*` tag in `peclet-core` publishes
`peclet-halo` and the `peclet-core` compatibility shell at the same number. The C++ headers are
byte-identical to 1.3.0 (`git diff v1.3.0 v1.3.1 -- include/` is empty), so consumers keep
`PECLET_CORE_TAG v1.3.0`; `peclet-halo` is re-released only to keep the pair at one version.

#### Deprecated

- **`import peclet.core.geom` and `import peclet.core.mpi` now warn** — step 2 of the ladder in
  `docs/CORE_BOUNDARY.md`, which 1.3.0 shipped without:

  > DeprecationWarning: peclet.core.geom is peclet.geom since peclet 1.2.0 — use
  > `from peclet import geom`. peclet.core is removed in peclet 2.0.0.

  and the same for `peclet.core.mpi` → `peclet.halo`. The objects are unchanged (still the same
  objects as `peclet.geom` / `peclet.halo`); only the import warns. `import peclet.core` alone does
  not. The shell's pins move to `peclet-geom>=1.0,<2`, `peclet-halo>=1.2,<2`.

#### Tests

- `python_shell_deprecation_{geom,mpi}`: `python -W error::DeprecationWarning -c "import
  peclet.core.<old>"` exits non-zero with the shell's message (an ImportError cannot pass for it),
  the default filters show the warning, and the canonical `peclet.geom` / `peclet.halo` imports are
  silent under `-W error`. Against the 1.3.0 shell both tests fail. Core CI now installs
  `peclet-geom` so the geom half runs rather than skipping.
- The suite's own callers (flow's study gates, voro's MPI validation drivers and docs, dem's
  `scene_particle` docs, the quick-start notebook) use the canonical names, so no suite test sees
  the warning.

## `peclet-halo` / `peclet-core` 1.3.0 — 2026-09-26 — every periodic image in the particle halo, and a faster halo build

A core-only release (the family version is unchanged). One `v*` tag in `peclet-core` publishes
`peclet-halo` and the `peclet-core` compatibility shell at the same number; the C++ headers are
versioned by the same tag, which consumers pin as `PECLET_CORE_TAG`. No change to the `peclet.halo`
Python API; the new capability is C++, for `peclet.dem`'s distributed contact solve. Design:
`dem/docs/contact_solve_framework.md` §5.3 (WO-8); evidence `dem/docs/contact_evidence/FOLLOWUPS.md`
§4b.

#### Added

- **`ParticleHaloTopology::build(pos, rcut, includePeriodicSelf = false, allImages = false)`** —
  the new, opt-in `allImages` sends **every** periodic image of a particle within `rcut` of another
  rank's block, one send entry per image, instead of only the image nearest that block. On a
  periodic axis the ORB leaves undecomposed (a cube at np 2 and 4, a slab split along its length)
  the nearest image is always the unshifted one, so a wrapped image inside the band was never sent
  and a pair crossing a rank face while wrapping that axis was seen by neither owner (2–3 of 5754
  pairs in dem's strong-jitter lattice at np 2 and 4). With the flag an owned index may repeat in
  one rank's send list; a receiver identifies a ghost by (owner id, shift), each shift is exactly
  0 or ±L per axis, and `forward`, `forwardPositions` and `reverse` (host and the Kokkos
  `ParticleHalo`, whose atomic reverse sums repeated entries) work per entry. It also covers a
  decomposed periodic axis whose block is narrower than twice the band.

- **`FlatTopo::sendShift`**, parallel to `sendIdx`: the periodic image offset of each send entry.
  A consumer can then identify an entry by (rank, image) without re-deriving core's image
  enumeration. `peclet.dem`'s image-aware contact ownership reads it.

#### Changed (faster; results unchanged)

- **`ParticleMigrator::imagesWithinRcutOfBlock`** used to walk all 3^Dim shift combinations. It now
  prefilters the candidates per axis: a combination can qualify only if each of its per-axis gaps
  does. It returns the same set in the same order, with the same summation. This runs for every
  owned particle × every rank at every topology build. With `allImages` it was the dominant host
  cost of dem's distributed step: +19 % ms/step at np 8.
- **`ParticleHaloTopology::build`** loops only over candidate ranks: those whose block comes within
  `rcut` of the owned particles' bounding box, images included, tested by the new
  `ParticleMigrator::boxWithinRcutOfBlock`. The candidates are a superset of every rank any particle
  can qualify for, so the send lists (entries and order) are unchanged. The per-particle work drops
  from O(numRanks) to O(neighbours).

#### Unchanged

- With `allImages` off (the default) the halo is byte-identical to 1.2.0: every existing ctest,
  and a byte comparison of the full flattened topology, ghost positions, forwarded ids and reverse
  sums for two all-periodic scenes at np 1, 2, 4 and 8 against a build of the 1.2.0 headers.

#### Tests

- `particle_halo_images_np{1,2,4,8}`: a slab periodic on every axis whose z the ORB never splits,
  against a hand-enumerated 27-image oracle — received (id, image) set exact with no duplicate,
  per-particle send-entry counts, bitwise ghost positions, reverse of image-coded values summing
  every image, the default equal to an independent reimplementation of the one-image rule, and the
  flag inert at np 1.
- `particle_halo_exchange_np{1,2,4}` (Kokkos) also runs an `allImages` topology and requires repeated
  send entries to occur and the device forward/reverse to match the host bit for bit.
- dem's contact and momentum batteries, 264 ctests at np 1–8, are byte-identical across the
  prefilter and the candidate-rank loop.

The `peclet-core` compatibility shell does not yet emit DeprecationWarnings.
`docs/CORE_BOUNDARY.md` ties those to the *family* 1.3.0; this is a core-only 1.3.0. (They
arrived in 1.3.1, above.)

## `peclet-halo` / `peclet-core` 1.2.0 — 2026-09-24 — coarse-level multigrid stages, and an aligned weighted ORB

A core-only release (the family version is unchanged). Its consumers adopted it before the tag
with no core change needed: `peclet-amr`'s pressure multigrid moves coarse levels through these
stages and turns them on by default (amr `2d3fe0e`…`4ee0f99`), and `peclet.flow`'s telescope
delegates to them byte-identically and gains a Repartition stage after a weighted rebalance (flow
`4da7171`…`d907c57`); both reach PyPI with those packages' next releases. One `v*` tag in `peclet-core` publishes two distributions at
the same number: `peclet-halo` (`peclet.halo`, sdist, needs MPI) and the pure-Python `peclet-core`
compatibility shell. The C++ headers (`peclet/core/...`) are versioned by the same tag, which the
consumers pin as `PECLET_CORE_TAG`.

No change to the `peclet.halo` Python API (docstrings only); the new capability is C++, for the
multigrid hierarchies of `flow` and `peclet-amr`. Design: `amr/docs/amr_mg_core_boundary.md`
(§4, §11); decision "Coarse-level redistribution lives in core; the hierarchies stay in the
methods" ([docs/decisions/core.md](docs/decisions/core.md)).

#### Added

- **Coarse-level multigrid stages** (`include/peclet/core/decomp/`): where a multigrid level goes
  when it can no longer coarsen on its own decomposition, and how its fields get there and back.
  - `stage_target.hpp` — `chooseStageTarget(cur, levelGrid, liftable, minExtent,
    maxBlockCells = 0)`, a pure, replicated policy over the caller's lift predicate: `InPlace`,
    `SiblingMerge` (the ORB tree truncated), `Repartition` (a proportional ORB on `np_L` ranks,
    rounded up to a power of two and never above the extent cap) or `Replicated`. With
    `maxBlockCells = 0` it is flow's telescope search verbatim (4872 ladder levels compared, all
    identical). Also `shallowestLiftableMerge`, `repartitionTarget`, `largestBlockCells`,
    `minBlockExtent`, `StageKind`, `StageTarget`, `SiblingMergeChoice`.
  - `stage_comm.hpp` — `makeStageComm(parent, target)` → `StageComm`, the stage's group and
    owners-only sub-communicators (flow's `Telescope` splits verbatim for a sibling merge; for a
    repartition the group is the parent itself). RAII, `MPI_Finalized`-guarded.
  - `redistribute_topology.hpp` — `RedistributeTopology<Dim, T>`: build the movement once from the
    two decompositions and the caller's index functors, then `forward` / `backward` every V-cycle
    with no handshake — group `Gatherv`/`Scatterv`, `Allgatherv`, or planned point-to-point over
    the box intersections (tags 1–10, one per level). Pure copies, bitwise.
  - `gather_by_global_id.hpp` — `gatherByGlobalId`, the id-keyed replicated gather that flow's
    GraphAMG bottom and amr's replicated tail wrote inline.
- **Aligned weighted ORB** (`block_decomposer.hpp`): `BlockDecomposer::init(numBlocks, globalSize,
  weights, align)` balances a work field while keeping every block a multiple of `align` —
  coarse-first (sum onto the align-grid, weighted ORB there, `refined(align)` back), never snapped
  after — and is `init(…, weights)` bit for bit at `align = 1`. `chooseAlignedWeighted(numBlocks,
  G, weights, budget = 1.05, aMax)` picks the deepest `align = 2^a` whose `weightImbalance` stays
  within the budget, else today's partition.
- A `landing-pages` job in `release.yml` that `publish` needs: the tag fails before upload if this
  README (the PyPI page of both distributions) names a retired spelling.

#### Fixed

- `redistributeGridFields` no longer reads out of range when the new decomposition has fewer
  blocks than ranks (a rank beyond it only sends). Inert for every existing caller: the MPI test
  prints the same bytes at np 1/2/4/8.
- CI on `main` was red from the 1.2.0 boundary split (2026-09-21, so also at the 1.1.1 tag): the
  Kokkos + Python job still imported `peclet.core`, which this repository no longer builds, and
  its Python ctests never ran. It imports `peclet.halo` now.

#### Documentation

- Doxygen contracts for every new type and function: what is replicated and what is collective,
  preconditions, what throws and which throws are rank-local (and therefore fatal).
- `peclet.halo` docstrings say what is collective, that MPI must already be initialised, what
  `gather_ghosts` does and does not return, and that `reverse` returns a new array. The type stub
  is regenerated to match.
- README: an install section, the new features, measured test counts, absolute links (the
  relative ones resolved neither on PyPI nor on GitHub).

#### Tested

72 ctests in the plain host + MPI build, 87 with Kokkos (OpenMP), 6 Python ctests (the
`state_hash` byte gate passing, not skipped) — np 1–8, `OMP_NUM_THREADS=2`. New:
`test_stage_target`, `test_stage_redistribute_mpi` (bitwise against flow's `Telescope` and amr's
`ReplicatedTailStage`), `test_stage_repartition_mpi` (bitwise against `redistributeGridFields`),
`test_aligned_weighted` and `_mpi`.

## [1.2.1] — 2026-09-21 — the landing pages, corrected

A refresh release: **no code changes in any package**. `peclet` / `peclet-cu13` 1.2.1 and
`peclet-halo` / `peclet-core` 1.1.1 exist only to replace landing pages that described the layout
1.2.0 had just replaced — the `peclet` page still listed `peclet-core | peclet.core (.mpi, .geom) |
… sdist only (peclet[mpi])`, i.e. it told a reader that scene authoring was behind the MPI extra,
which is precisely what 1.2.0 fixed.

A PyPI long description is package metadata baked into the upload; pypi.org has no "edit README".
Correcting one therefore costs a version, which is why this release exists at all.

### Added

- **`tools/release/check_landing_pages.py`**, so this stops recurring. It derives its rules from
  [docs/NAMING.md](docs/NAMING.md) §2 — every `| former | canonical | status |` row marked
  removed/aliased/planned — and greps every landing page for the retired spellings, so a rename is
  covered the day it is recorded there. It also checks that a package's page names the distribution
  it ships. It runs in the release pre-flight **and** as a `landing-pages` job that the umbrella's
  `publish` job needs: the last moment the mistake is still cheap.

  Naming an old spelling is not a failure if the replacement is named within three lines — that is
  what migration prose looks like. A deliberate mention with nothing to replace it is marked
  `<!-- landing-ok: why -->`.

### Fixed

- Landing pages across the suite: `dem` told readers to build `peclet.core.mpi`; `voro`'s code
  sample called `peclet.core.geom.SceneBuilder()`; **`coupling`'s page never named
  `peclet-coupling` at all**, so its PyPI page carried no install line; `core`'s was titled and
  badged for `peclet-core` while publishing `peclet-halo`. The `dem`, `voro`, `pnm` and `coupling`
  fixes are on their `main` branches and reach PyPI with those packages' next release — they are
  deliberately **not** re-released here, because each carries unrelated unreleased work that a
  documentation fix should not ship.

## [1.2.0] — 2026-09-21 — the core boundary, cut where the requirement is

`peclet-geom` 1.0.0 (new) · `peclet-halo` 1.1.0 (new) · `peclet-core` 1.1.0 (now a compatibility
shell) · metapackages `peclet` and `peclet-cu13` 1.2.0. **Every other member is unchanged and not
re-released** — `peclet-flow` 1.1.0, `peclet-pnm` / `peclet-dem` / `peclet-voro` 1.0.2,
`peclet-morton` / `peclet-coupling` 1.0.1, `peclet-amr` 0.1.1.

### Fixed

- **A pure-geometry API no longer needs an MPI toolchain to install.** `peclet.core.geom` is
  host-only SDF scene authoring with no MPI anywhere in it, but it shared the `peclet-core`
  distribution with the Lagrangian halo bindings — and that distribution's sdist builds
  `core/python/CMakeLists.txt`, whose `find_package(MPI REQUIRED COMPONENTS CXX)` covered both
  targets. So `pip install` of a CSG scene builder failed on a machine without MPI headers.

  It is now `peclet.geom`, its own package with **wheels**, and it is in the base
  `pip install peclet`. Measured on a clean venv: `pip install --only-binary=:all: peclet-geom`
  resolves `numpy` alone and gives a working `SceneBuilder` — no compiler, no MPI, no `peclet-core`.

  What this cost before the fix: eleven gallery pages were unrunnable from PyPI (their Colab badges
  raised `ModuleNotFoundError`), and `peclet.dem`'s shipped `scene_particle.build()` — a feature
  inside the dem *wheel* — was unusable without an MPI toolchain.

### Changed

- **`peclet.core` splits by install-time requirement**, which is also what makes the names honest
  ([docs/CORE_BOUNDARY.md](docs/CORE_BOUNDARY.md)):

  | was | is | ships as |
  |---|---|---|
  | `peclet.core.geom` | **`peclet.geom`** (`peclet-geom`) | wheels; in `pip install peclet` |
  | `peclet.core.mpi` | **`peclet.halo`** (`peclet-halo`) | sdist; `pip install peclet[mpi]` |

  `halo` names the thing rather than what it links against — it is already the name on the C++ side
  (`peclet::halo`, `GridHalo`, `ParticleHalo`). `peclet.mpi` was considered and rejected: it would
  have been the only package in the family named for a dependency.

- **The C++ identity does not move.** `peclet::core`, the `peclet/core/...` header paths, the
  `peclet-core` repository, its tags and its Zenodo lineage are all unchanged. The split is a
  *packaging* change: six repos pin those headers by tag and see nothing different.

### Deprecated

- `peclet.core.geom` and `peclet.core.mpi` keep working **unchanged** in this release, provided by a
  pure-Python `peclet-core` 1.1.0 shell that re-exports the new modules. They are the *same objects*
  — `peclet.core.geom.SceneBuilder is peclet.geom.SceneBuilder` is `True` — so `isinstance`,
  pickling and docs behave exactly as before. No warning fires in 1.2.0, by the rule in
  [docs/NAMING.md](docs/NAMING.md) §0; a `DeprecationWarning` arrives in 1.3.0 and `peclet.core` is
  removed in 2.0.0. The shell pins `<2`, so a 2.x install of `peclet-core` fails loudly at
  resolution rather than resolving and then importing nothing.

### Tested

The move is proved rather than asserted. `state_hash.py` runs every public entry path with a fixed
seed and hashes the final arrays; against references recorded from the **released** `peclet-core`
1.0.2 on the same toolchain, both halves report `IDENTICAL`:

- `peclet.geom` — all five geom paths (`bake`, `body_properties`, `eval`, `eval_root`,
  `eval_root_grad`);
- `peclet.halo` — all ten halo paths, at np=1 **and** np=2.

`peclet-geom`'s CI builds and imports on a runner with **no MPI and no Kokkos installed**, and fails
loudly if that runner ever acquires them — a no-MPI gate on an MPI-equipped machine would prove
nothing.

## [1.1.1] — 2026-09-19 — the metapackage page, refreshed

**Metapackage only.** `peclet` and `peclet-cu13` are republished; every member package is
unchanged and the `==` pins are identical to 1.1.0 — `peclet-flow` 1.1.0, `peclet-core` /
`peclet-dem` / `peclet-pnm` / `peclet-voro` 1.0.2, `peclet-morton` / `peclet-coupling` 1.0.1,
`peclet-amr` 0.1.1. Installing 1.1.1 gets you exactly the code 1.1.0 did.

### Why a release for metadata

A published distribution carries a **frozen copy** of the README, and PyPI does not allow a
version to be re-uploaded. The 1.1.0 sdist went up on 2026-09-16, two days before the 1.1.0
release film replaced the 1.0.0 one — so <https://pypi.org/project/peclet/>, the page
`pip install peclet` sends people to, still advertised the old film, and once that film was
retired it was serving a 404 thumbnail and a sign-in wall. No repository edit can reach a page
like that; only the next upload can.

### Changed

- **The project page now shows the 1.1.0 release film** (<https://www.youtube.com/watch?v=7D5Em5zvZRI>)
  and the current README.
- **Package metadata a reader actually uses.** Keywords, which no package had: the words people
  search — "cut cell", "volume of fluid", "discrete element method", "pore network", "CFD-DEM".
  Classifiers 6 → 14: the Python versions the wheels build for (3.10–3.14), Chemistry and
  Mathematics beside Physics, and `Environment :: GPU :: NVIDIA CUDA` on `peclet-cu13` only, where
  it is true. Every string validated against PyPI's live classifier list before tagging, because
  an invalid one fails the upload rather than the build.
- **Links.** `Examples gallery`, `Issues` and `Changelog` added; `Documentation` pointed at the
  documentation site rather than back at the GitHub repository.
- **One citable author identity** across the suite: `E.A.J.F. Peters`, ORCID
  `0000-0001-6099-3583`, `e.a.j.f.peters@tue.nl` — matching the publication record and the Zenodo
  deposits, so software citations accrue to the same author as the papers. The member packages
  carry the same change and will ship it at their own next release.

### Note for anyone comparing pages

The member packages' PyPI pages still show 1.1.0-era metadata for the same frozen-README reason.
That is expected and self-corrects at their next upload; the code is identical either way.

## [1.1.0] — 2026-09-16 — the momentum solve, twice as fast

`peclet-flow` 1.1.0 · `peclet-core` / `peclet-dem` / `peclet-pnm` / `peclet-voro` 1.0.2 ·
`peclet-morton` 1.0.1 and `peclet-coupling` 1.0.1 unchanged (no commits since their tag) ·
`peclet-amr` 0.1.1 (still 0.x while under development).

### Changed

- **The implicit momentum solve now takes the velocity multigrid V-cycle wherever the operator
  warrants it, and there it is roughly 2x faster.** Solver selection is `'auto'` by default and keys
  on the operator's condition number (next bullet): at `kappa >= 13` — the diffusion-dominated
  regime dense beds and large timesteps live in — it takes the V-cycle. Before, it took red-black
  Gauss–Seidel unless the block was *below* 65536 cells per rank **and** `np > 1`, a rule whose
  premise had the sign of the effect backwards. At low `kappa` red-black is still the right tool and
  is still what you get, so this is not "multigrid everywhere". Measured on the 1.0.0 scaling
  benchmark (384³ cut-cell bed, Snellius, `D = 6` i.e. `kappa = 73`), the V-cycle is faster at every
  rung of both ladders and its margin is **largest at the biggest blocks**:

  | configuration | cells/rank | red-black | V-cycle | speed-up |
  |---|---|---|---|---|
  | Genoa, 24 cores | 2.36 M | 70890 ms | 36176 ms | 1.96x |
  | Genoa, 384 cores | 147 k | 8130 ms | 3646 ms | 2.23x |
  | Genoa, 768 cores | 74 k | 2904 ms | 1745 ms | 1.66x |
  | H100, 1 GPU | 56.6 M | 4025 ms | 1840 ms | 2.19x |
  | H100, 4 GPUs | 14.1 M | 1203 ms | 664 ms | 1.81x |

  Red-black was not merely slower: it ran at its sweep cap (200 per component) on every rung of
  both ladders, so it was **not converging**. The V-cycle takes 9.7 cycles, rank-independent.
  Accuracy is unchanged — that was checked rather than assumed.

  *If you benchmarked 1.0.x, note that the momentum default moved underneath you:* published
  1.0.0 scaling figures were taken at the 1.0.0 default, not this one.

- **The momentum solver is chosen by the operator's condition number, not by whether geometry is
  present.** The previous rule keyed on "a solid is present", so an IBM-sculpted body and a plain
  domain-BC box at the same `dt` got different solvers. The criterion is now
  `kappa = 1 + 4 dt mu (w_x + w_y + w_z) / rho` (`= 1 + 12 D` isotropic): V-cycle at `kappa >= 13`
  (`D >~ 1`), red-black below. The crossover was measured on a 64³/96³ channel with domain BCs and
  **no solid** — the case that had no evidence behind it before.

- The Chebyshev momentum solvers are bound on `solver.diagnostics`, not on the public `Solver`.
  Under [docs/RELEASE.md](docs/RELEASE.md) §4.1 and [docs/NAMING.md](docs/NAMING.md)'s alias ladder,
  removing public API later costs a major bump; ablation knobs belong on the diagnostics tier
  (QUALITY_PLAN D2), beside `set_velocity_multigrid_auto` and dem's existing
  `diagnostics.set_velocity_solver`.

### Added

- **One string selector per choice instead of a boolean per solver**, extensible without breaking
  the API:

  ```python
  solver.diagnostics.set_velocity_solver('auto' | 'gauss_seidel' | 'multigrid' | 'chebyshev')
  solver.diagnostics.set_velocity_mg_smoother('gauss_seidel' | 'chebyshev')
  solver.diagnostics.velocity_solver()          # readbacks
  solver.diagnostics.velocity_mg_smoother()
  ```

  Two axes, kept apart because they are orthogonal: which solver runs the momentum equation, and —
  only when that is `'multigrid'` — which smoother runs inside the V-cycle. `'auto'` is reachable as
  a value for the first time: it clears an explicit choice and re-decides at the next `step()`,
  where `dt` and `mu` are final. Spelled as `peclet.dem` already spells it (NAMING.md's whole
  point).

- **Chebyshev semi-iteration as an alternative momentum solver**
  (`diagnostics.set_velocity_chebyshev`). The implicit momentum solve is a screened Helmholtz whose
  condition number is a property of the diffusion number `D = mu dt / (rho h²)` and not of the mesh,
  so red-black needs `O(kappa)` sweeps where Chebyshev needs `O(sqrt(kappa))` — and one Chebyshev
  step costs one residual and one halo exchange against a red-black sweep's two of each, with every
  lane active instead of half. The spectral interval is Gershgorin arithmetic on the stored stencil,
  reduced over the communicator so every rank iterates with the same polynomial; a degenerate
  interval falls back to red-black rather than diverging. It delivers the predicted `sqrt(kappa)`
  factor (107 iterations/component against 147, predicted 111) but **loses to the V-cycle except at
  the smallest per-rank blocks**, and its docstring says so.

- **Chebyshev as the velocity multigrid's smoother**
  (`diagnostics.set_velocity_mg_chebyshev`), independent of the above. **Measured slower**, and the
  docstring says that too: at degree 4 / ratio 6 it is the stronger smoother per cycle (8.0 V-cycles
  against 9.3) and still loses on wall clock. Shipped because the measurement is worth keeping, not
  because it wins.

- **CPython 3.14 CUDA wheels.** `peclet-flow-cu13`, `peclet-pnm-cu13`, `peclet-dem-cu13` and
  `peclet-voro-cu13` now build one job per interpreter across cp310–cp314, matching the CPU wheels;
  cp314 users were falling through to a source build.

### Fixed

- **A solid cutting an inflow or outflow face no longer produces an unsolvable pressure system.**
  Three defects hid in the same gap — nothing anywhere had put an immersed solid *on* an open
  domain face — and none could be fixed alone, because each masked the next.

  The SDF ghost band outside a non-periodic face was filled by **periodic wrap**, so the geometry an
  inlet or outlet face saw was teleported from the opposite side of the domain. That decides the
  boundary-face aperture: a solid cell against the inlet (`sdf = -0.73`) was handed the far side's
  fluid and its inflow face came out fully **open**, so prescribed inflow was counted into a cell
  whose pressure row is entirely closed. `0*p = U` is an inconsistent row, and no Krylov driver and
  no multigrid depth solves an inconsistent system — which is precisely why the field evidence
  showed FCG capping, Chebyshev NaN-ing and divergence at `MGLEVELS <= 2`, and why the agglomerated
  bottom was (correctly) exonerated. The Dirichlet outlet row separately carried the literal
  openness `1.0` instead of the face aperture, i.e. mass leaving through solid.

  This closes [docs/SCALING_ISSUES.md](docs/SCALING_ISSUES.md) #3, and the **MPI-only** defect it
  surfaced as #8 — the halo wrapped a non-periodic face's *high* boundary plane. Both halves
  (openness and the outflow velocity plane) had to land together, since fixing either alone breaks
  `vof_bc_mpi`'s composed conservation budget.

  Gated by `test_openbc_solid{,_mpi}` — the first tests anywhere to combine `set_domain_bc` with
  `set_solid` — now run on **both** the staggered and collocated grids, plus a `colo-jet` case
  giving `SolverColocated` its first open-boundary conservation gate of any kind. The collocated
  path needed no code change: every part of the fix is in the geometry, and geometry is
  grid-independent. What was missing there was the gate, not the fix.

- **flow's height-function curvature is selected as often as it was before 1.0.0 again, and the
  droplet damping with it.** The cascade and the advector disagreed about what a PURE cell is.
  `enable_vof` runs Weymouth–Yue at `wispEps = 1e-8` (a cell that close to 0 or 1 is treated as a
  pure phase and fluxed algebraically, which is what stops a DRAINED open domain from taking the
  MYC normal of round-off residue and going to NaN in three steps). Such a cell is never
  reconstructed back onto exactly 1.0, so the colour field legitimately carries bulk liquid at
  `1 - O(1e-9)` — while the height-function column walk judged purity at its own hard-coded
  `1e-10`, two orders tighter, found no pure end to the column, and rejected it.

  The result degraded *progressively and silently*: a fallback is a valid answer, so nothing
  failed and no test went red — the curvature just got worse the longer a run went on. On the
  capillary-oscillations mode-2 droplet the HF tier fell from 790 interface cells to 134
  (37 % → 89 % PLIC fallback) over 2.5 periods, tracking 425 bulk cells drifting into the band
  between the two tolerances, and the fitted damping rate came out 1.029e-3 against 1.460e-3.

  Every VoF consumer is now TOLD what a pure cell is instead of deciding for itself — the same
  contract phase change was given in `633a144` when it hit this mechanism first. `core`'s
  `hfColumnHeight` takes a `pureEps`; `Solver::computeVofCurvature` sets it from the advector's
  `wispEps` at the point of use. With the fix the same run reads 784 HF cells / 37.0 % fallback
  and a damping rate of 1.407e-3, against 790 / 37.2 % / 1.460e-3 for the pre-regression
  configuration. `test_vof_curvature` gate H pins the contract: a bulk deficit inside the
  advector's tolerance must not cost the HF tier (it cost all of it — 1968 cells → 0 — before).

  Runs at `wispEps = 0` (the standalone advector's default, and `enable_phase_change`) are
  bit-identical. The drained-domain guard is untouched.

  *This entry was briefly filed under 1.0.1 by mistake.* Both halves of the fix (core `e6a612d`,
  flow `28d3224`) landed the day **after** the 1.0.1 tag, so 1.0.1 never carried them; it ships
  here.

### Tested

Measured on the release host (48-core Genoa + RTX 5080, sm120) on 2026-09-16, `OMP_NUM_THREADS`
bounded, every suite built fresh against `extern/install/{host-openmp,nvidia-cuda}`:

| suite | result |
|---|---|
| `core` plain (serial + MPI halo, migration, load balancing) | **54/54**, np 1–8 |
| `core` Kokkos (halo + AMR + solver layer), host and **CUDA** | **69/69** each |
| `core` Python bindings | **6/6**, np 1–8 |
| `flow` kernel units, host and **CUDA** | **46/46** each |
| `flow` distributed `tests/kokkos_mpi` | **109/109**, np 1, 2, 4 |
| `flow` accuracy/efficiency regression | **PASS** — `K_inf`, convergence order, pressure-iteration counts and step counts all `+0.00 %` against baseline on all three cases |
| `flow` analytic verifications | **5/5 PASS** — Poiseuille, periodic spheres, lid cavity, channel, backward-facing step |
| `dem` single-rank + MPI | **green on CI** at the release commit |

Two notes on what these numbers do and do not cover. `flow`'s 109 distributed tests are 106 plus the
three new `openbc_solid_mpi_np{1,2,4}` gates this release adds. And the **~2x momentum speed-up quoted
above was measured on Snellius** (Genoa and H100 ladders, recorded in flow `8acab7c`) — it was *not*
re-measured on the release host, whose timings were taken under deliberate contention and are not
comparable. What the release host establishes is that the change is **numerically inert**: same
answer, same iteration count, to every digit the regression prints.

### Known limitations in 1.1.0

Carried over from 1.0.0 except the first bullet of that list — *an immersed solid cutting an inflow
or outflow face* — which is **fixed** above.

- **Multigrid depth is capped by the factors of two in the grid.** An axis coarsens only while it
  stays even, so an odd dimension never coarsens at all, and under MPI only if every rank's block is
  even on it. Telescoping ships and is the default; the underlying requirement that intermediate
  levels coarsen in place is routed around, not solved, and it remains the top open item at scale
  ([docs/SCALING_ISSUES.md](docs/SCALING_ISSUES.md) #2).
- **Collocated solver:** the `(matrix_order=1, rhs_order=2)` ghost mode is march-unstable above about
  2000 spheres and is documented do-not-use. Collocated MPI is validated at np = 1, 2, 4; np >= 16 is
  unresolved. (New in 1.1.0: the collocated grid now has open-boundary gates — `test_openbc_solid`
  runs on both grids and `colo-jet` gives `SolverColocated` its first open-boundary conservation
  budget — but the np >= 16 question is untouched.)
- **VoF:** the staggered grid is the reference. The collocated path is all-fluid and rated to density
  ratio about 100 with motion; the per-bubble block container is all-fluid and staggered-only for its
  surface tension. **Colliding markers are outside the rating** — a contacting pair drives through the
  two-cell film at roughly 1.5 eddy turnovers, independent of the timestep.
- **voro on CUDA:** `clipCellAgainstSdf` is wrong by up to 22 % on device at 128 and 256 grids, while
  correct on the OpenMP backend. Unchanged in 1.0.2, which is a packaging-only release for `voro`.
- **peclet-amr's octree V-cycle is a preconditioner, not a solver, on anisotropic (box) cells** — it
  diverges at aspect ratio 2 and 4 even though the operators themselves are exact. See
  `amr/docs/amr_anisotropic.md`.
- **morton's AVX-512 batch kernels were not re-validated for this release either.** They need Intel
  SDE or AVX-512 hardware and the release host has neither. `peclet-morton` is unchanged at 1.0.1.
- **`core` has no automated test covering `vof/curvature.hpp`.** The height-function fix shipping
  here was verified inert at its default by inspection and a standalone compile, and the behaviour it
  restores is gated in `flow` (`test_vof_curvature` gate H) — but nothing in `core`'s own 198-test
  suite reaches that header. Recorded so the next change to it is not made on the assumption that
  core's gate would catch a mistake.
- **Unresolved and recorded:** whether the reported permeability `K` is interstitial or superficial.
  [docs/DECISIONS.md](docs/DECISIONS.md) carries the contradiction; it decides a (1−φ) factor. **No
  permeability number is published in these release notes for that reason.**

## [1.0.1] — 2026-09-14 — it installs, and it uses your cores

A patch release with no API change and no numerics change, prompted entirely by what two users hit on
their own machines the day after 1.0.0.

### Fixed

- **A container no longer collapses the first run.** Kokkos sized its host thread pool from the CPUs
  it could *see*; Colab, Binder, Docker and a Slurm cgroup show you the whole host while granting a
  fraction of it through a cgroup quota, which OpenMP cannot see, so the pool spin-waited itself to a
  standstill — measured, a 2.5-second quick start did not finish in **15 minutes** on 2 CPUs of quota
  with 48 visible. `peclet-core` now resolves the process's own cgroup, walks up the chain for the
  tightest quota, caps by the affinity mask, and passes the result to `Kokkos::initialize`. Inert on
  an unconstrained machine: same thread count, same schedule, same numbers.
- **`pip install peclet` on Windows no longer ends inside CMake.** There was no Windows wheel, so pip
  fell back to the sdist and the build died with "No CMAKE_CXX_COMPILER could be found" — a message
  about a compiler when the answer was "not this operating system". There are wheels now (below), and
  a platform that still has none gets a message that says so.

### Added

- **Wheels for four platforms, not one.** `manylinux x86-64` (unchanged), **`manylinux aarch64`**
  (Graviton, Raspberry Pi, an ARM Chromebook's Linux container), **`win_amd64`** and
  **`macosx_11_0_arm64`** — every one multi-threaded, and every one built and import-tested in CI.
  Linux uses the OpenMP host backend; Windows and macOS use Kokkos' C++ threads backend, because
  MSVC reports OpenMP 2.0 whatever runtime you select and AppleClang ships none. The backend changes
  nothing numerical — the quick start returns k = 1.2407e-01 in 14 steps on all three — and
  `execution_space` reports which you have.
- **CPython 3.14.** It was missing on every platform, Linux included: a user on a current Python was
  falling through to a source build exactly like the Windows user above.
- `OMP_NUM_THREADS` now works on every backend. Kokkos itself reads only `KOKKOS_NUM_THREADS`, so on
  a Threads or Serial build nothing had been reading it.

### Changed

- Five build-system assumptions that were invisible on Linux and fatal elsewhere: `/bigobj` for
  MSVC's COFF section limit, `--config Release` when installing vendored deps under a multi-config
  generator, GNU warning flags no longer handed to MSVC, `M_PI` (a POSIX extension) replaced by the
  same double, and the vendored Kokkos host backend chosen by `find_package(OpenMP 3.0)` rather than
  hard-coded.
- PyPI classifiers on every package, including `Operating System :: POSIX :: Linux` where that is
  still the truth, and `docs/DEPLOYMENT.md` gained an "Operating systems and wheels" section.
- **The quick start is 2.5 s instead of 25.6 s** (N = 48 → 32, and a three-step convergence window
  instead of a single-step one that the iteration could dip through). Both values sit within 0.2 % of
  what their own grid gives when iterated to convergence, and the page now prints its own wall clock.

## [1.0.0] — 2026-09-12 — the clean break

**Every package goes to 1.0.0.** This release removes every non-canonical Python name instead of
aliasing it (the suite had no external users; [docs/QUALITY_PLAN.md](docs/QUALITY_PLAN.md) D1/D9 and
[docs/NAMING.md](docs/NAMING.md) §0). From 1.0.0 on a rename is additive and deprecated for two
releases before removal, and a break costs a major. The full old→new table is NAMING.md §2; in short:

- **peclet.flow**: `get_spacing()`→`spacing`, `get_resolution()`→`cells`, `global_resolution()`→
  `global_cells`, `cell_centres()`→`cell_centers()`, `scene_instance_count()`→`num_scene_instances()`,
  `vof_block_colour`/`vof_filled_colour`/`enable_vof_blocks_from_colours(colours=)`→`…color…`;
  `set_velocity_streams()` (a no-op) and the ignored `set_solid(pressure_coarse=)` keyword are gone.
  `get_ox/oy/oz` stay (they are the openness fields). **API tiering (F, 2026-09-10):** 125 developer
  members move to `solver.diagnostics` (instruments, timers, census/budget/ledger calls, solver tuning
  beyond driver selection, ablation switches, the zero-copy `field_view`/`exchange_field*`/
  `rebalance_by_weights`); ONE collocated scheme setter, `set_collocated_scheme('ghost'|'gauge-exact'|
  'plain'|'embed')` — `set_face_interp` modes 1, 2, 3, 4, 10, 11, 12, 13, `'gauge-2a'`, `set_fv_relax`
  and `set_aperture_floor` are deleted with their kernels (the two intermediate embed rungs survive as
  `diagnostics.set_face_interp(5|6)`); every integer code is a string (`set_domain_bc('-x', 'inflow',
  …)`, `set_advection_scheme('sou'|'koren')`, `add_scalar(scheme='koren')`, `set_scalar_bc(name, face,
  'dirichlet', v)`, `set_csf_mode('face'|'cell')`, …); the `_off` pairs and `disable_vof_blocks` collapse
  into their setters; and the "call BEFORE" docstrings became checks that raise (`set_domain_bc` after
  geometry, `set_decomposition` after `init_mpi`, …) — a late `set_rho`/`set_mu` used to leave a stale
  stencil silently and now rebuilds it; a VALUE update of a domain BC or inflow profile after geometry
  (a ramped jet or lid) stays allowed and now refreshes the tangential fold it used to leave stale.
  `set_body_force((fx, fy, fz))` and `set_domain_bc(face, type, velocity=(vx, vy, vz))` take one
  3-sequence like dem and voro. **Structure (G.1, partial):** `project()` and `setSolidDevice` are
  stage dispatchers (5 + 9 stage members), `fillVelGhostsKeepOutflow` folded into `fillVelGhostsTo`;
  the domain-header split of `flow_ibm.hpp` follows. **Precision (G.6):** `option(PECLET_FLOW_OPERATOR_DOUBLE)`
  replaces the raw `-DPECLET_FLOW_MREAL_DOUBLE` flag and now covers the cut-cell IBM overlay too (it was
  hard float even in a double build); the ctest `no_float_operator_casts` refuses a bare `(float)` on an
  operator view; the shared cut-cell closure polynomials live once in core (`scheme/cut_cell_closure.hpp`,
  templated on the scalar; flow float, amr double — byte-identical formulas).
- **peclet.dem**: `initialize()`→`initialize_shape(shape_type, radius, …)` (radius mandatory),
  `enable_periodicity()`→`set_periodic()`, `get_domain_min/max()`→`origin`/`extent`, positional
  `set_domain(lx,ly,lz,px,py,pz)`→`set_domain(extent=, origin=, periodic=)`, `get_num_contacts()`/
  `get_num_manifolds()`/`get_max_overlap()`→`num_contacts()`/`num_manifolds()`/`max_overlap()`,
  `add_plane(6 scalars)`→`add_plane(point, normal)`, `export_lammps(pbc_enabled=)`→`periodic=`.
  **API tiering (F):** `step(dt)`→`set_dt(dt)`+`step(n)` (a stepper before `set_dt` raises; the silent
  `dt = 1e-3` default is gone), `step(0.0)`→`relax(n)`, `step_hertz(dt, …)`→`step_hertz(substeps,
  skin_frac)`, `step_mpi(nsteps=)`→`step_mpi(n=)`; shape codes→`'sphere'|'hollow_cylinder'|'box'`,
  `set_sphere_shape(r)`→`initialize_shape('sphere', r)`; `set_gravity(gx,gy,gz)`→one triple + `gravity`;
  SDF grids→one 3-D array; `set_stabilization(bool)`+`set_stabilization_mode`→`set_stabilization(str)`;
  counts (`num_particles`, `num_contacts`, `num_manifolds`, `max_overlap`, `num_asleep`, `rank`,
  `num_ghost`, …), `growth_factor`, `growth_rate`→properties; `init_mpi(size=, gsize=)`→`(origin, extent,
  cells, periodic)`; developer members→`sim.diagnostics` (`set_velocity_solver`, `set_cuda_graphs`,
  `set_fused_sweeps`, `coloring_conflicts`, `rest_orphan_stats`, `rest_bank_stats`, `wall_sdf_at`,
  `profiling_info`, `mpi_rebuilds`, `mpi_gathers`, the `'escalate'`/`'ordered'` stabilization modes).
  New checks raise where the old code was silent: `set_positions` beyond `capacity`, per-particle
  setters with a wrong row count (`set_velocities` used to mis-index `(N,4)` input), `set_dt(≤0)`, bad
  mode/shape names. `get_sdf_grid` now returns a Fortran-ordered `(rx,ry,rz)` array (it returned
  x-fastest data with C strides, transposed on non-cubic grids).
- **peclet.voro**: `set_box(L)`→`set_domain(extent=)`, `step(n, dt)`→`set_dt(dt)`+`step(n)`,
  `sphere_centres=`/`centres=`→`sphere_centers=`/`centers=`; getters made uniform — arrays copied out
  carry `get_` (`get_volumes()`, `get_neighbor_counts()`, `get_wall_counts()`, `get_velocities()`),
  stored scalars are properties (`time`, `num_cells`, `num_faces`, `num_wall_faces`, `layout`,
  `pressure_iterations`), computed scalars are bare methods (`kinetic_energy()`, `internal_energy()`).
  **API tiering (F):** developer members move to `<object>.diagnostics` (`build_report`,
  `set_local_certificate`, `set_gate`, `set_skew_corrected`, `set_wall_gradient_quadratic`, `set_repair`);
  `set_wall_mode('exact'|'skin')`; `set_body_force((fx, fy, fz))`; the mesh optimizers take `extent`
  and keyword-only options and return `OptimizeResult` / `InterfaceResult` / `RedistributeResult`
  objects instead of dicts (`minimize_interface` no longer reports its energy through `maxVolErr`);
  the pore-mesh algorithms live in `peclet.voro.pore_mesh` and the scene helpers in
  `peclet.voro.scenes` (`_union_sdf` → `scenes.sphere_union_sdf`); `FlowSolver(amg=)` (an unreached
  plain-CG ablation) is gone; `VoronoiHalo(cells, *, extent, origin, periodic)` with `rank`/`num_ranks`
  properties; **new** `DistributedTessellation` binds the distributed moving tessellation (global
  skin-trip reduction included) so the MPI story no longer needs hand-driven halo gathers.
  **Structure (G.7):** `pore_mesh.sdf_voronoi_cells` / `sdf_voronoi_section` run on the device
  (`search_window=` keyword, `num_overflow`/`num_incomplete` in the result) — and their VALUES changed:
  the old host reconstruction's fixed 80-nearest gather missed planes on ~1 % of cells (volumes off by
  up to 2.5e-3); the new path is gated against a certified shell-walk oracle. `PECLET_VORO_PROFILE` is
  gone → `<object>.diagnostics.set_profile(on)`, and `build_report()` reports `over_buffer_rebuilds`.
  Engine defaults have one home, `include/peclet/voro/params.hpp` (`ConvexCell`'s template default
  is 64/112 like every consumer; it was 64/96).
- **peclet.pnm**: `extract_topology_gpu(shape=)`→`extract_topology(shape_zyx=)`; **API tiering (F):**
  the segmentation, the connections and the network-flow arrays are ndarrays in and out
  (`segment_volume` → `int32 (Nz,Ny,Nx)`, `extract_topology`/`connections`/`throats` → `(M,2) int32`,
  the five network-flow scalars → float64; they were Python lists of boxed ints/floats/tuples — same
  values, same order), `extract_topology` reads the 3-D array in place, `mpi_block` returns
  `(offset_zyx, shape_zyx)` (the integer voxel offset was spelled `origin_zyx`, colliding with the
  physical origin every other call takes), `mpi_rank()`/`mpi_size()` are gone (mpi4py has them);
  `Pore` gained
  constructors and `__repr__`; malformed VTI files and non-convergence now raise instead of printing.
- **peclet.amr — NEW eighth package (G.2, D6), released as 0.1.0 and staying 0.x (under development;
  its API may break in a minor until it graduates on its own merits — QUALITY_PLAN D9 exception):** the whole `core/amr/` tree — the block-octree AMR
  infrastructure AND the collocated cut-cell Navier–Stokes solver on it — is relocated with its git
  history into `peclet-amr` (`import peclet.amr`; `peclet.core.amr.{Octree, DistributedOctree, Poisson,
  Flow}` → `peclet.amr.{…}`; C++ `peclet::core::amr` → `peclet::amr`, `peclet/core/amr/` → `peclet/amr/`,
  `PECLET_CORE_AMR_*` → `PECLET_AMR_*`). It depends on peclet-core and peclet-morton only, requires MPI and a
  Kokkos backend, and is sdist-only (`pip install peclet[amr]`). The face-CSR operator, the BiCGStab
  solver, the greedy graph colouring and the vector primitives it shared with voro were lifted into
  `peclet::core::solver` (`core/include/peclet/core/solver/{face_csr,csr_operator,csr_bicgstab,coloring,
  vector_ops}.hpp`, bodies verbatim; voro includes those now). **API tiering (F):** `Flow.diagnostics`
  holds the instruments (`last_mom_iters`, `last_pres_iters`, `last_outer_iters`, `divergence_norm_face`,
  `set_momentum_mg`, `set_momentum_gs`, `set_velocity_mg_staircase`, `set_momentum_mg_solver`,
  `set_ghost_gradient`, `set_aperture_order`). **Environment variables removed (E):** `PECLET_CORE_GPS_RHO` /
  `PECLET_CORE_GPS_MAXN` → `Flow.set_ghost_sampled(on, rho=2.2, max_samples=0)` (defaults bit-exact);
  `PECLET_CORE_PROFILE_*` (prints) → `PECLET_AMR_PROFILE_*`. `Octree` and `DistributedOctree` bind their 16
  shared members once (G.5). Byte gate across the relocation: `python/state_hash.py` in both repos.
- **peclet.core**: the AMR tree is gone (above); core is decomposition, halo, geometry, load balancing,
  the VoF kernel layer and the shared `solver/` layer. `mpi.Migrator`/`Halo`→`ParticleMigrator`/`ParticleHalo` with `(origin, extent,
  cells, periodic)`; `num_ghost`/`num_owned` are properties; `amr.Octree(brick, lmax, …)`→
  `Octree(cells, *, lmax=0, origin=, spacing=None, extent=None)` (`cells` is the finest grid),
  `.h0`→`.spacing`; `.pyi` stubs for `amr`/`mpi`/`geom` ship in the wheel; `find_package(peclet-core
  CONFIG)` works.
- **peclet.coupling**: `CfdDem(smooth_width=, h=)`→`smooth_length=` (spacing from the flow solver);
  `ResolvedCfdDem(rho_f=, periodic=bool, move=)`→`rho=`, `periodic=(…)`, `move_particles=`;
  drag names `bvk`/`bvk2`→`beetstra`/`tang`; one `eps_min` default.
- **peclet.morton**: C library `libmortonarith_c`→`libpeclet_morton_c` with a shipped `morton_c.h`;
  the `legacy/` tree removed (tag `pre-legacy-removal`).

- **peclet.dem — numerics fix (G.4, `93eec07`):** single-rank periodic wrap contacts are now resolved
  symmetrically. A wrap pair whose farther partner sat more than one maximum radius beyond the periodic
  face had no image on that side, so only the un-imaged partner moved, and by half the de-penetration;
  the ghost band is now `2·maxRad + margin` (ghost capacity follows). Results change only for periodic
  single-rank runs with such pairs; the MPI step was already symmetric and is unchanged. Structural:
  `src/sim.hpp` split into `step_solve.hpp` / `step_solve_mpi.hpp` / `shape_registry.hpp` (bit-exact,
  gated by the committed `tests/regression/state_hash.py`).

**Environment variables removed** (QUALITY_PLAN D3: no env var may change numerics; every knob is a
setter with a documented default, defaults bit-exact to the old unset behaviour):

- **peclet.flow**: all 25 `PECLET_FLOW_*` (and `PECLET_PC_DEPOSIT_FALLBACK`) reads that changed a
  result are gone. The process-global `CutcellMG::setDecompositionLevels` static and its siblings
  become per-solver state: `decomposition(levels=, max_imbalance=)`, `set_decomposition(...)`,
  `mpi_block(..., levels=, max_imbalance=)`; `PECLET_FLOW_CA`'s four states become
  `set_comm_avoiding('both'|'off'|'momentum'|'pressure')`; the rest became individual setters whose
  defaults reproduce the old unset behaviour bit-exactly. This closes a cross-solver leak: the
  exact-residual flag was process-wide, so enabling VoF on one solver silently changed a later
  single-phase solver's pressure solve. Only `*_DEBUG` variables remain, and a test enforces it.
- **peclet.dem**: `PECLET_DEM_REST_MODEL`→`set_restitution_model('newton'|'poisson')`;
  `PECLET_DEM_SLEEP`/`_SLEEP_SCALE`/`_SLEEP_K`/`_WAKE_SCALE`/`_SLEEP_WAKELOST`/`_SLEEP_INVMASS_FRAC`→
  `set_sleeping(enabled=True, threshold_scale=2.0, consecutive=64, wake_scale=40.0,
  wake_on_lost_contact=False, immovable_frac=0.01)`; `PECLET_DEM_VERLET_SKIN`→`set_verlet_skin(0.0)`;
  `PECLET_DEM_NO_GRAPH`→`set_cuda_graphs(True)`; `PECLET_DEM_FUSED`/`_NO_FUSED`→
  `set_fused_sweeps('auto'|'on'|'off')`; `PECLET_DEM_NO_INCR_COLOR`→`set_incremental_coloring(True)`;
  deleted with their code paths: `PECLET_DEM_FUSED_GRID` (tuning cap), `PECLET_DEM_ML_GATES`,
  `PECLET_DEM_REST_NEWTON_OFF`, `PECLET_DEM_REST_ONESIDED` (ablations). Read-only properties
  `sleeping`, `verlet_skin`, `cuda_graphs`, `fused_sweeps`, `incremental_coloring`; a test greps
  `src/` for `getenv`. Kept: `PECLET_DEM_HERTZ_PROFILE`. (`PECLET_DEM_SYMMETRIC_PGS`, used by the
  gallery's production scripts, was never read by any version — those runs were no-ops on it.)

Also: every repo's CMake `project(VERSION)` now reads `pyproject.toml`; the `transport_core`/`tpx_*`
CMake names became `peclet_core`/`peclet::core`, `PECLET_TPX_TAG`→`PECLET_CORE_TAG`, flow's target
`sdflow`→`peclet_flow`, voro's `vorflow` remnants gone; tracked artefacts removed (a third-party PDF,
logs, PNGs, dem's 2.5 MB run log, voro's retired-engine zip); dead test harnesses deleted; new
`dem/CLAUDE.md`, `voro/CLAUDE.md`; pnm and coupling gained CI/quality workflows.

**One deliberate numerics change — flow's operator storage is now DOUBLE by default.**
`PECLET_FLOW_OPERATOR_DOUBLE` flips from OFF to ON (`SCALING_ISSUES.md` #1). Float storage of the
pressure hierarchy, the momentum stencil and the cut-cell overlay breaks the singular row-sum
identity `A·1 = 0` at high multigrid contrast, and it breaks it *silently*: on a dense bed the
residual floors and then rebounds, so the run is invalid rather than merely less accurate, and
nothing says so. The measured cost of being wrong (RCP bed, rtol 1e-8): float 24/33/CAPPED
iterations at `max|div|` 4.51e-06 against 14/14/28 and 9.51e-12 in double. A float build is still one
flag away and now emits a CMake warning naming what it costs. Documenting the limitation instead was
rejected, because documentation protects only a reader who already knows to look. The
double-*diagonal* fallback is a different mechanism and stays retired.
**What this means for your numbers:** results from the default build change in the last digits
wherever the operator is involved — nine of the ten fixed-seed entry paths in
`flow/tests/regression/state_hash.py` move, and the tenth (pure scalar transport, no cut cells and
no multigrid contrast) is byte-identical. The accuracy and efficiency baselines do **not** move:
`sdflow_regression.py` passes against its existing baseline with every gated metric at +0.00 % and
every pressure-iteration count identical, while `max|div|` improves by about two orders of
magnitude. Any dense-bed permeability produced by a float build should be re-checked.

**Build (no API or numerical effect).** `flow` compiles `Solver<Grid>` **once per grid** instead of
once per consumer: two explicit-instantiation translation units in a static library that the module
and all 45 test executables link, with `extern template` declarations in `flow_ibm.hpp` and the
twelve definition headers included only in those two units. A full flow rebuild fell from 44 to 12
CPU-minutes on the host backend and from 90 to 50 on CUDA; editing one of the twelve domain headers
now rebuilds **4** objects instead of 45, 41 CPU-minutes to 4. Proved bit-exact by the committed
state-hash gate, with step time unchanged. `ccache` is supported as an opt-in compiler launcher on
the host backends (`-DCMAKE_CXX_COMPILER_LAUNCHER=ccache`); it cannot work on a CUDA or HIP prefix,
where Kokkos already owns the compile rule's launcher, and the CMake now says so at configure time
instead of failing incomprehensibly ten minutes later. `peclet-coupling` gains the `CITATION.cff` it
was the only package to lack.

### Tested

Every package was re-verified on this release's own commits, on the host (Kokkos OpenMP) and, where
it has a GPU path, on CUDA 13.2 / RTX 5080. Counts are what the batteries actually reported, with
skips separated from passes.

| package | host | CUDA |
|---|---|---|
| core | 53 plain / 68 Kokkos / 6 Python, np 1–8, 0 skips | same, 0 skips |
| morton | default 1/1, non-BMI2 2/2 (incl. the PDEP/PEXT-free binary check), Kokkos 2/2, pytest 9/9 | Kokkos 2/2, device output bit-identical to the scalar reference on all four layouts |
| flow | **155/155** (49 single-rank + 106 distributed at np 1, 2, 4) + the accuracy/efficiency regression | 49/49 single-rank |
| pnm | 9/9, np 1/2/4 bit-exact to a single-rank oracle | 9/9; 7199 pores / 53020 connections on the 256³ ring packing, identical to host |
| dem | 47/47, np 1/2/4 | 47/47 |
| voro | 42/42 (24 single-rank + 18 distributed) | 42/42 |
| amr | 100/100, np 1–8 | 99/100, 1 self-diagnosing skip |
| coupling | 3/3 | — |

The Python API is fully documented: **955 public callables, 0 undocumented, 0 with a retired name.**

Not exercised: morton's AVX-512 batch kernels (the release host has no AVX-512F and Intel SDE could
not be obtained), and the LUMI/HIP path (no AMD hardware).

### Known limitations in 1.0.0

- **An immersed solid cutting an inflow or outflow face breaks the pressure solve** (iteration cap,
  `max|div|` ~4e-3). A bed clear of the open faces is fine. `flow/doc/cutcell_openbc_convergence.md`.
- **Multigrid depth is capped by the factors of two in the grid.** An axis coarsens only while it
  stays even, so an odd dimension never coarsens at all, and under MPI only if every rank's block is
  even on it. Telescoping ships and is the default; the underlying requirement that intermediate
  levels coarsen in place is routed around, not solved, and it is the top open item at scale.
- **Collocated solver:** the `(matrix_order=1, rhs_order=2)` ghost mode is march-unstable above about
  2000 spheres and is documented do-not-use. Collocated MPI is validated at np = 1, 2, 4; np >= 16 is
  unresolved.
- **VoF:** the staggered grid is the reference. The collocated path is all-fluid and rated to density
  ratio about 100 with motion; the per-bubble block container is all-fluid and staggered-only for its
  surface tension. **Colliding markers are outside the rating** — a contacting pair drives through the
  two-cell film at roughly 1.5 eddy turnovers, independent of the timestep.
- **voro on CUDA:** `clipCellAgainstSdf` is wrong by up to 22 % on device at 128 and 256 grids, while
  correct on the OpenMP backend.
- **peclet-amr's octree V-cycle is a preconditioner, not a solver, on anisotropic (box) cells** — it
  diverges at aspect ratio 2 and 4 even though the operators themselves are exact. See
  `amr/docs/amr_anisotropic.md`.
- **morton's AVX-512 batch kernels were not re-validated for this release.** They need Intel SDE or
  AVX-512 hardware, and the release host has neither. Every other morton configuration, including the
  contractual PDEP/PEXT-free non-BMI2 build, passed.
- **Unresolved and recorded:** whether the reported permeability `K` is interstitial or superficial.
  `DECISIONS.md` carries the contradiction; it decides a (1−φ) factor. **No permeability number is
  published in these release notes for that reason.**

## [0.7.2] — 2026-09-06

CUDA wheels only. `peclet-flow-cu13` 0.5.1, `peclet-pnm-cu13` 0.1.2, `peclet-dem-cu13` 0.5.1,
`peclet-voro-cu13` 0.5.1 (their CPU twins re-released at the same numbers with no code change) now embed
native machine code for Turing (sm_75), Ampere (sm_80), Hopper (sm_90) and Blackwell (sm_100, sm_120) plus
the Turing PTX, and are built with the oldest CUDA 13 toolkit so that PTX JIT-compiles on every 13.x
driver. The 0.4.0–0.5.0 wheels carried sm_75 code + PTX from CUDA 13.2 only: on a non-Turing GPU with a
driver older than 13.2 every import aborted with Kokkos "likely mismatch of architecture" (the driver
cannot JIT PTX newer than itself, and under minor-version compatibility the launch silently no-ops).
`peclet-cu13` / `peclet` 0.7.2 pin the new numbers; `peclet[mpi]` still pins peclet-core 0.6.1.

## [0.7.1] — 2026-09-06

Metapackage-only follow-up: `peclet[mpi]` / `peclet-cu13[mpi]` pin **peclet-core 0.6.1**, whose
standalone sdist builds again. `pip install peclet-core` (and therefore the `[mpi]` extra) had failed
since the nanobind port (0.1.0 through 0.6.0): the build included `SuiteNanobind.cmake` from the
umbrella checkout, which an sdist does not contain. The file is now vendored under `core/cmake/`
(searched after the umbrella's copy). Found by the 0.7.0 fresh-venv smoke test; no other member
changes. The docs site carries no version literals any more (PyPI badge + this file + the moving
container tags are the version surface); `CITATION.cff` carries the concept DOI only.

## [0.7.0] — 2026-09-05

Family: peclet-core 0.6.0, peclet-flow 0.5.0 (+ peclet-flow-cu13), **new** peclet-pnm-cu13 /
peclet-dem-cu13 / peclet-voro-cu13 and the `peclet-cu13` CUDA metapackage, peclet-pnm 0.1.1 (core
header repin), peclet-dem 0.5.0, peclet-voro 0.5.0, peclet-coupling 0.4.0, peclet-morton 0.2.1 (unchanged).

### Added
- **flow**: geometric VoF two-phase flow (Weymouth–Yue advection, CSF surface tension with curvature
  branches, contact angle, phase change), analytic-SDF **scenes with moving instances** (`set_scene`,
  `set_solid_from_scene`, `set_instance_motion/transform`, `hydro_force_torque_reaction`), momentum
  residual stop + velocity multigrid, telescoping pressure hierarchy, `rebalance_by_weights`, ghost MASK exchange.
- **core**: `peclet.core.geom.SceneBuilder` (analytic CSG scene authoring, mass properties), weighted
  rebalancing hooks, GPU-aware halo option; NBX inter-round tag-race fix.
- **dem**: analytic SDF walls with `set_wall_transform` / `wall_sdf_at`, `set_external_torques`, scene
  particles (`peclet.dem.scene_particle`), `set_shape_ids`; two out-of-bounds writes fixed.
- **voro**: `FlowSolver` (covolume + collocated Navier–Stokes on a Voronoi mesh), `redistribute_pore_mesh`,
  covolume MPI hooks, device-packed ghost exchange.
- **coupling**: `ResolvedCfdDem` (resolved cut-cell CFD-DEM), reaction torque opt-in.
- **flow**: free-slip / symmetry domain boundary (`set_domain_bc(face, 4)`, both grids, MPI; a half domain
  closed by a symmetry plane reproduces the full one pointwise) and the outflow-reversal census
  (`outflow_backflow()`, a one-time warning when an outlet reverses with the backflow stabilization off).
- **Packaging**: CUDA wheels for the whole family (`pip install peclet-cu13`); containers now include pnm
  and coupling; `__version__` derived from the installed metadata; release workflow documented in
  `docs/RELEASE.md` with pre-flight and audit tools under `tools/release/`; Snellius family install +
  smoke scripts under `tools/hpc/`; LUMI recipe (`docs/LUMI.md`, untested).

### Changed / Fixed

- **flow: operator storage is now DOUBLE by default** (`PECLET_FLOW_OPERATOR_DOUBLE=ON`). This is a
  numerics-affecting default change, taken deliberately: float operator storage silently breaks
  `A·1 = 0` at high multigrid contrast, and the porous path's default MG-PCG was reporting a
  non-finite preconditioner on 2 of 5 steps, deterministically. Measured cost of being wrong (P1,
  RCP bed at rtol 1e-8): float 24/33/CAPPED iterations with `max|div|` 4.51e-06, versus 14/14/28 and
  9.51e-12 in double. The price is ~12% step time; a float build is still available with
  `-DPECLET_FLOW_OPERATOR_DOUBLE=OFF` and now emits a CMake warning. Dense-bed results from a float
  build should be regarded as untrustworthy. Regression state hashes and `perf_baseline.json` must be
  re-blessed for this change before the tag ([archive/RELEASE_PREP_1.0-1.1.md](docs/archive/RELEASE_PREP_1.0-1.1.md) §1.2). The double-*diagonal* fallback is a different mechanism and remains
  retired (it converges to the float-face operator, 65× worse on divergence).
- **Clean interpreter teardown in every module** (was a `Kokkos::abort`, exit 134, whenever a solver or a
  zero-copy view outlived the atexit finalize — scripts, `python -c`, notebooks): shared
  `kokkos_teardown.hpp` registry, release-then-finalize; explicit `finalize()` per module.
- `__version__` reports the installed distribution's version (was a stale literal in every package).
- HIP (LUMI) link: default symbol visibility on the HIP path + AMR wrappers in a named namespace.
- **core.amr**: `Flow.step()`/`project()` before `set_solid` raise a named `RuntimeError` (was a segfault);
  `set_solid`/`finish_adapt`/`rebalance_mpi` with a Python callable no longer hang under the OpenMP host
  backend (the bindings release the GIL around the multithreaded operator build).
- **core**: NBX round tags live in a reserved range (fixes the np=8 particle-halo hang and the
  intermittent distributed-AMR ghost errors).
- **dem**: `add_scene_shape` sizes the contact buffers and every capacity-sized array follows the
  particle capacity (was a silent contact drop, then heap corruption); root-level scratch scripts are
  excluded from the sdist.
- (more at release time from the per-package logs — see [archive/RELEASE_PREP_0.7.x.md](docs/archive/RELEASE_PREP_0.7.x.md) §1.4 for the gallery-found defects)

### Known limitations
- LUMI / HIP: the `peclet-hip` image builds and is published for the first time, but has not run on AMD
  hardware (no LUMI allocation yet) — see docs/LUMI.md.

## [0.6.0] — 2026-07-25

Family release: peclet-flow 0.4.0 (**BREAKING**: pore-network extraction split out of `peclet.flow.pnm`),
**new** peclet-pnm 0.1.0 (`peclet.pnm`: extraction + distributed MPI extraction + DNS network flow with
per-patch throats), peclet-dem 0.4.0, peclet-voro 0.4.0, peclet-morton 0.2.1 (cp38 wheels dropped),
peclet-core 0.5.0, peclet-coupling 0.3.0; peclet-flow-cu13 0.4.0. Zenodo DOIs minted per repo.

## [0.5.0] — 2026-07-06

peclet-coupling 0.2.0 joins the family as the `[cfd-dem]` extra (unresolved point-particle CFD-DEM
`CfdDem`: void fraction, drag laws, semi-implicit feedback); dem event-level restitution + multilevel
contact stabiliser; flow porous (ε-weighted) momentum for coupled runs.

## [0.4.4] / [0.4.3] / [0.4.2] / [0.4.1] — 2026-07-04

voro 0.3.1 → 0.3.3: SDF pore-mesh optimiser in the Python API (`optimize_pore_mesh`), O(N)
`sdf_voronoi_cells`, `ConvexCell::sectionPolygon` / `sdf_voronoi_section`; dem 0.3.1 `to_stl` mesh export.

## [0.4.0] — 2026-07-04

peclet-flow 0.3.0 (verify_bfs shear-layer stability, inflow/outflow + immersed solid fixed, deferred
correction), peclet-flow-cu13 first published (single-GPU CUDA wheel on `nvidia-cuda-runtime`),
dem 0.3.0, voro 0.3.0, core 0.3.0.

## [0.3.0] — 2026-07-03

voro graph-AMG mesh-optimiser preconditioner (host + device).

## [0.2.2] — 2026-07-03

peclet-flow 0.2.1: inflow/outflow domain BCs with immersed solids, `set_backflow_stabilization`,
`set_deferred_correction`.

## [0.2.1] — 2026-07-03

peclet-dem 0.2.1: periodic collision detection fix (unfilled ghost halo layers in the Kokkos port;
found through the gallery's random-packed-bed g(r)).

## [0.2.0] — 2026-07-02

Feature release: multi-rank Python API + HPC MPI containers.

### Added
- **Multi-rank (MPI) `flow` and `voro` exposed to Python**: `peclet.flow.Solver.init_mpi(gnx,gny,gnz)` +
  `peclet.flow.mpi_block(...)` for the distributed Navier–Stokes solve; `peclet.voro.VoronoiHalo` for the
  distributed tessellation (both validated bit-exact / Σvol-exact at np=1/2/4). Gated on
  `PECLET_FLOW_MPI` / `PECLET_VORO_MPI` (on in the containers).
- **MPI-enabled Apptainer containers** on GHCR (public): `peclet-cpu` and `peclet-cuda` (`-sm80`/`-sm90`),
  with `mpi4py` + distributed flow/dem/voro; the CUDA image bundles a from-source **CUDA-aware OpenMPI**.
- **Per-site launch**: MPI bind wrappers `snellius-run.sh` / `tue-run.sh` / `lumi-run.sh` + SLURM submit
  scripts for Snellius, TU/e SMM (`chem.smm03.q`), and LUMI.
- **Weak-scaling communication-overhead benchmark** `benchmarks/profile_mpi_flow.py`.
- Open-source hygiene: status badges, `CITATION.cff`, `CONTRIBUTING`/`CODE_OF_CONDUCT`/`SECURITY`,
  issue/PR templates, Dependabot, repo descriptions + topics.

### Fixed
- nvcc: an extended `__host__ __device__` lambda in a private dem method (`maxOwnedDisplacement`).
- Container builds on the Ubuntu-22.04 GPU bases: conditional `pip` upgrade for `--config-settings` /
  `--break-system-packages`.

### Changed
- Project display name capitalized to **Peclet** in the documentation (package/import/CLI names remain
  lowercase `peclet`).

### Known limitations
- The **LUMI / HIP** container still does not build (hipcc/lld undefined-vtable link error); needs on-GPU debugging.

## [0.1.0] — 2026-07-02

First public release.

### Added
- **`peclet.*` PEP-420 namespace family** on PyPI: `peclet-core`, `peclet-flow`, `peclet-dem`,
  `peclet-voro`, `peclet-morton`, and the `peclet` metapackage (`pip install peclet` for the CPU family).
- **Self-contained multicore-CPU (OpenMP) wheels** for the compute codes (vendored Kokkos/ArborX); GPU
  and MPI builds via source + containers.
- **`peclet.flow`** — incompressible cut-cell IBM Navier–Stokes on a staggered MAC grid with geometric
  multigrid pressure solve; `pnm` pore-network extraction. Multi-rank (MPI) solver exposed to Python
  (`Solver.init_mpi`, `mpi_block`).
- **`peclet.dem`** — XPBD discrete-element packing with SDF collision + distributed step.
- **`peclet.voro`** — dynamic Voronoi tessellation + distributed `VoronoiHalo`.
- **`peclet.core`** — shared ORB block decomposition, asynchronous grid/particle halo, SDF geometry,
  dynamic load balancing, AMR octree (MPI + Kokkos).
- **`peclet.morton`** — Morton/Z-order codes with arithmetic in Morton space.
- **Documentation site** (MkDocs Material, GitHub Pages) with a Python-forward API reference and per-code
  Doxygen; **HPC container** guide.
- **Apptainer containers** on GHCR: `peclet-cpu` and `peclet-cuda` (`-sm80`/`-sm90`), MPI-enabled
  (mpi4py + distributed flow/dem/voro), with per-site MPI bind wrappers (`snellius-run.sh`, `tue-run.sh`,
  `lumi-run.sh`) + SLURM submit scripts and a weak-scaling communication-overhead benchmark
  (`benchmarks/profile_mpi_flow.py`).
- MIT license across the suite; `CITATION.cff`, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `SECURITY.md`.

### Known limitations
- The **LUMI / HIP** container does not yet build (an `hipcc`/`lld` undefined-vtable link error involving
  nanobind hidden-visibility and the static Kokkos libraries); it needs on-GPU debugging. The CUDA image
  demonstrates the multi-GPU flow/voro code is correct.
- Multi-node / multi-GPU container runs on Snellius/LUMI/TU-e have not been validated on-cluster (match
  your site's exact OpenMPI module for the bind model).

[0.6.0]: https://github.com/computational-chemical-engineering/peclet/releases/tag/v0.6.0
[0.5.0]: https://github.com/computational-chemical-engineering/peclet/releases/tag/v0.5.0
[0.2.0]: https://github.com/computational-chemical-engineering/peclet/releases/tag/v0.2.0
[0.1.0]: https://github.com/computational-chemical-engineering/peclet/releases/tag/v0.1.0
