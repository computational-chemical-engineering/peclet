# Design decisions — flow

Harvested verbatim from the project's working notes. Each entry records a decision, the
alternative it rejected, and the stated reason. **This file is evidence, not a summary** —
quotes are unedited. Read `docs/DECISIONS.md` first; come here for depth.

Bootstrapped by a one-time harvest of the working notes (2026-09-10); **maintained by hand
from here on** — add an entry when you make a decision a future session could undo. Regenerate
the index with `docs/decisions/build_index.py` after editing.

Do not reverse an entry here without recording a new decision that supersedes it.

### Collocated momentum advection uses the PROJECTED divergence-free face field, not the cell→face average
- area: flow
- source: flow/doc/uf_advection.md; amr/docs/amr_flow_uniform_parity.md §3/§7 (P1)
- decided: 2026-09-21
- status: settled
- quote: |
    On the collocated grid the advecting velocity is the projected, discretely divergence-free MAC
    face field `uf_/vf_/wf_` produced by the previous step's approximate (ABC) projection — read
    verbatim at the control volume's faces — NOT the un-projected cell→face average ½(u_i+u_j).
    The average survives only as the developer-tier ablation
    `diagnostics.set_uf_advection(False)`, which reproduces the pre-change binary BIT FOR BIT
    (state_hash `colocated_advect` e7e376f79469, `colocated_advect_bc` 93bde5cd6f16).

    Three pre-existing statements all prescribed it: flow's own design note
    (`doc/flow_colocated_plan.md` §1 step 3, "these u_f become the advecting velocities for the
    next step's advection"), the Almgren–Bell–Colella convention (the field the projection just
    made solenoidal IS the conservative advective flux), and the FOU operator's conservative
    row-sum identity, which `docs/decisions/flow.md` already recorded "holds only for
    uniform/div-free advecting field". `colocated_advection.hpp` had said "this header's adv_vel
    is where that swap happens" since phase 2 and the swap had never been made.

    Measured: max|div_h(advecting field)| 7.5e-06 → 4.6e-15 at N=32 (1.7e-07 → 2.1e-16 at N=64);
    Taylor–Green L2 vs the exact solution ~1 % BETTER at the same observed order at N=32/64/128;
    the amr↔flow uniform-grid NS parity gap 2.49e-04 → 1.90e-11 over 20 steps. The ten
    pre-existing state_hash cases (staggered bed, all four collocated Stokes schemes, channel, VoF
    droplet, scalar, porous, moving scene) are bit-identical: the staggered grid and every
    advection-off collocated baseline are untouched.
- rejected: the un-projected cell→face average ½(u_i+u_j) as the collocated advecting velocity
    (the phase-2 form, flow's behaviour from phase 2 until 2026-09-21); also rejected: leaving the
    difference in place as amr_flow_uniform_parity.md P1's "not taken" default, now superseded by
    this decision.
- why: "the field the projection just made solenoidal IS the conservative advective flux"; the FOU
    row-sum identity needs a divergence-free advecting field; it was the last uniform-grid
    difference between peclet.flow and peclet.amr. Accuracy is NOT the reason — on smooth flow the
    two are within 1 %; consistency is.
- note: |
    Does NOT reverse `docs/decisions/amr.md:13` (amr already advects with uf); it aligns flow to
    it. Does NOT touch the suite-wide ABC-not-Rhie–Chow prohibition: the residual CELL divergence
    is intrinsic to cell-centred placement and no advecting-velocity choice removes it.
    Consequence for amr: its `tg_advect_matched.json` parity case ablates amr to flow's OLD
    choice, so it now measures the difference rather than the agreement — that case wants updating
    on the amr side.

### "Hand the stopping level to GraphAMG" telescoping idea is retired
- area: flow
- source: mg-decomposition-alignment.md:75
- decided: 2026-09-01
- status: settled
- quote: |
    The "hand the stopping level to GraphAMG" idea is retired — it gathers the operator to every rank
    and solves serially, scaling the wrong quantity.
- rejected: handing the MG-telescoping stopping level to GraphAMG
- why: "it gathers the operator to every rank and solves serially, scaling the wrong quantity"

### "Intrinsic ~1% gap, don't chase it" corrected: collocated IBM is first-order at curved walls, staggered is second-order
- area: flow
- source: sdflow-collocated-solver.md:46-56
- decided: 2026-07-04
- status: superseded
- quote: |
    **KEY FINDING — CORRECTED 2026-07-04 (supersedes the old "intrinsic ~1% gap, don't chase it").** The
    collocated solver is **first-order accurate at curved immersed boundaries; the staggered solver is
    second-order**. Both converge to the SAME Z&H limit. The "~1% gap" seen at N≈32 is *first-order boundary
    error*, NOT a resolution-independent floor — it roughly halves each time N doubles.
- rejected: "the old 'intrinsic ~1% gap, don't chase it'" conclusion
- why: "PROVEN by a staggered-vs-collocated Z&H sphere-drag convergence to N=128... collocated +0.60→+0.40→+0.30% at N=64/96/128 (clean local p≈1.0)"

### "No portable GPU wheel" was a policy choice, not a hard limit — single-GPU CUDA wheels are feasible
- area: flow
- source: peclet-cuda-wheel-feasible.md:10-13
- decided: 2026-07-03
- status: superseded
- quote: |
    DEPLOYMENT.md / the umbrella pyproject say GPU peclet is not pip-installable. That's a **policy choice,
    not a hard limit** — the cited blocker (arch × CUDA × MPI-ABI) really only applies to *multi-GPU MPI*.
    For **single-GPU** the Python module links no MPI, so a pip wheel is just a packaging exercise (like
    `cupy-cuda12x` / PyTorch).
- rejected: the DEPLOYMENT.md / umbrella pyproject claim that GPU peclet cannot be pip-installable
- why: the arch x CUDA x MPI-ABI blocker only applies to multi-GPU MPI builds; a single-GPU module links no MPI

### (1,2) mixed closure order is the recommended default going forward
- area: flow
- source: flow-ghost-projection.md:50
- decided: undated
- status: settled
- quote: |
    **(1,2) MIXED is the recommended default going forward**: quadratic RHS = 2nd-order steady
    constraint on the 7-point near-symmetric linear matrix; operator mismatch converges through time
    stepping (measured ρ(I−A_lin⁻¹A_quad)=0.40; vs binary-M lagging 1.087 = divergent). Z&H: all
    three modes identical drag to 3 decimals, order ~1.9; 7-point variants hold FLAT 7 BiCGStab
    iters N=32..128 (13-point grew 11→16).
- rejected: binary-M lagging (divergent, ρ=1.087) and linear-everywhere (1,1) (worse pointwise near the IB)
- why: "operator mismatch converges through time stepping (measured ρ(I−A_lin⁻¹A_quad)=0.40; vs binary-M lagging 1.087 = divergent)"

### (superseded) fp32-floor-explains-everything hypothesis
- area: flow
- source: vof-campaign.md:366-381
- decided: 2026-08-31
- status: superseded
- quote: |
    - **(superseded) fp32 rival hypothesis, first raised (2026-08-31).**
      `mac_cutcell_mg.hpp:51` `using MReal = float;` — **the MG operator storage is fp32** [...]
      **Consequence: do NOT start S3 coefficient-coarsening work before ruling out the
      fp32 floor — a coarsening fix that ignores a precision floor is a wasted campaign.**
- rejected: superseded by "WO-M FINAL... TWO mechanisms" (float floor is depth-independent; S3 indefiniteness deepens with depth — both real, separated)
- why: none stated at time of the original hypothesis; refuted later by the depth-independence discriminator

### (superseded) precision-vs-indefiniteness verdict corrected — S3 indefiniteness is real and separate from the float-storage floor
- area: flow
- source: vof-campaign.md:346-347
- decided: 2026-08-31
- status: superseded
- quote: |
    - (superseded) earlier verdict: "it is precision, not indefiniteness; S3's evidence is
      contaminated" — half right (the float defect is real) but the S3 conclusion did not survive.
- rejected: "it is precision, not indefiniteness; S3's evidence is contaminated"
- why: "WO-M FINAL 2026-08-31: S3 STANDS — the pivot SURVIVES in double" (from the surrounding ★★★ note)

### 1/2-1/2 constraint truncation exonerated as the plateau cause — a previously-published claim was wrong
- area: flow
- source: collocated-second-order-verdict.md:29-34
- decided: undated
- status: superseded
- quote: |
    - The ½/½ CONSTRAINT truncation (and the embed port's "defect (a)" as the cause): a-priori vs
      exact quadrature, signed net defect 1e-5→1e-6 of through-flux, 3 decades under the bias
      (`flow/tests/study/collocated_constraint_consistency.py`). This claim was in CLAUDE.md/the
      example page and is WRONG as an explanation of the plateau.
- rejected: the ½/½ constraint truncation (embed port's "defect (a)") as the cause of the collocated accuracy plateau
- why: measured signed net defect is 3 decades under the observed bias; the claim had been published in CLAUDE.md/the example page and is wrong

### 2nd order finally resolved by ghost-cell projection FD family, not the full Basilisk embed rewrite
- area: flow
- source: sdflow-collocated-solver.md:10-27
- decided: 2026-07-17
- status: superseded
- quote: |
    **✅ 2ND-ORDER PROBLEM RESOLVED (2026-07-17): the collocated GHOST projection** [...] Fix = `set_ghost_projection(True,1,2)` on SolverColocated:
    staggered ghost closures/matrix verbatim on the face-averaged field + NEW `gpCenterGrad`
    directional cell gradient (central / one-sided 2nd-order, never reads decoupled cells) for the
    predictor AND cell correction. [...] The Basilisk-embed conclusion below
    ("needs one shared FV geometry") is thereby SUPERSEDED — a consistent point-based FD family
    works; embed modes 4–7 remain ablations.
- rejected: the earlier conclusion that a full Basilisk-embed FV rewrite was required
- why: "a consistent point-based FD family works" — defaults stay byte-identical, Z&H order restored

### A masked solid cell is not a fluid sample
- area: flow
- source: sdf-scene-campaign.md:44
- decided: undated
- status: settled
- quote: |
    **a masked solid cell is not a fluid sample** (cost a sign-flipped moving-wall force, §7 item 2).
- rejected: none stated
- why: treating a masked solid cell as a fluid sample "cost a sign-flipped moving-wall force"

---

### API/ordering: x-fastest is fixed; PyVista/VTK [x,y,z] + F-contiguous convention
- area: flow
- source: suite-distributed-status.md:177-184
- decided: undated (commits de16af5, c272046)
- status: settled
- quote: |
    **API/ordering decision** (commits de16af5, c272046): dcfd uses the **PyVista/VTK convention** (the leading
    package): get_u/v/w return 3-D arrays indexed **u[x,y,z]**, shape (nx,ny,nz), **F-contiguous → x fastest in
    memory** (ParaView/VTI-compatible, bytes unchanged). set_* accept 3-D [x,y,z] arrays of any order (read via
    strides). To avoid the ravel('F') footgun for VTI export, added **get_u/v/w_flat()** returning the x-fastest
    1-D buffer directly. (The numpy C-vs-F tension is unavoidable: no convention is both [x,y,z]-indexed AND
    default-ravels-to-x-fastest; PyVista resolves it with [x,y,z]+order='F', which dcfd matches.) User: x-fastest
    is FIXED (non-negotiable, ParaView); dislikes order='F' and [z,y,x].
- rejected: order='F' as the user-facing default and [z,y,x] indexing
- why: x-fastest memory layout is required for ParaView/VTI compatibility (non-negotiable per user)

### Agglomerated redundant coarse solve deferred pending multi-rank hardware
- area: flow
- source: suite-distributed-status.md:296-299
- decided: undated (MG Phase 3)
- status: uncertain
- quote: |
    The agglomerated redundant coarse solve (for large-np scaling) is DEFERRED — its benefit needs
    many-rank/multi-GPU hardware (dev box has 1 GPU; the threshold wouldn't even trigger at np≤4, so it'd
    ship untested).
- rejected: shipping the agglomerated coarse solve untested at np<=4
- why: dev box has 1 GPU; the feature's threshold wouldn't trigger at low np

### Agglomerated/"auto" bottom solve default is gated to the singular (mean-removed) path only, not enabled universally
- area: flow
- source: agglomerated-bottom-ibm-fix.md:45
- decided: 2026-08-14
- status: settled
- quote: |
    **DEFAULT FLIPPED 2026-08-14** (flow 3493a89, umbrella 72c29c2): `set_pressure_bottom` default =
    auto, **gated to the SINGULAR path** (`removeMean_`) — the sweep caught a real regression on the
    Dirichlet-anchored/outflow path (div floor 8e-8 → 2e-5 on a 128×32×32 inflow/outflow channel...).
    Anchored operators keep the smoothed bottom byte-identical...
- rejected: enabling "auto" bottom solve on Dirichlet-anchored/outflow operators
- why: "the sweep caught a real regression on the Dirichlet-anchored/outflow path (div floor 8e-8 → 2e-5 ...); inner solve exact AND CSR consistent ... so NOT the fixed bugs; suspected float round-off"

---

### Agreed IBM velocity-MG coarse-op scheme: volume-fraction Helmholtz, coarse-only solid masking, masked volume-weighted transfers
- area: flow
- source: velocity-mg-design.md:37-52
- decided: undated
- status: superseded
- quote: |
    **The agreed scheme (correction scheme, true residual, NO un-scale):**
    1. **Coarse op = clean volume-fraction Helmholtz `A_θ`** (smoothed momentum balance): θ = fluid volume
       fraction from the SDF (smoothed Heaviside, the volumetric analogue of the pressure path's
       `mg_coarsen_open_avg_k` area openness), coarsened 2:1; face β_f = νΔt·min(θ_i,θ_nbr)/h²; **volume-weighted
       diagonal** AC = θ_i + Σβ_f. Symmetric M-matrix. (Plain Galerkin/rediscretized of A_f is wrong — momentum
       is non-conservative across the IBM boundary.)
    2. **Small cells → solid ONLY on the coarse op** (θ<ε ⇒ identity row). Safe because a misclassified coarse
       cell costs convergence RATE only, never accuracy (the fine A_f smoother + true residual fix it). Do NOT
       ε-mask the fine grid — that's exactly the small-cell job D_rescale already does accurately.
    3. **Masked, volume-weighted transfers** (the diagnosed real bias: unmasked transfers move corrections
       ACROSS the wall, polluting the cut-cell skin). Restrict `Σθ_f r_f / Σθ_f` (fluid-side weighted; an
       extensive boundary FORCE coarsens by fluid volume — this is the "apply the clean stencil to the IBM field
       ⇒ residual = wall force" view); prolong masked (no correction into θ<ε cells).
- rejected: plain Galerkin/rediscretized coarse operator of A_f (non-conservative across the IBM boundary); ε-masking the fine grid; unmasked transfers
- why: "momentum is non-conservative across the IBM boundary" for plain Galerkin; unmasked transfers "move corrections ACROSS the wall, polluting the cut-cell skin"
- conflict: this volume-fraction-weighted coarse op design was later replaced by the STAIRCASE (binary θ≥0.5 classification, no volume-fraction coefficients) as the consolidated default — see "STAIRCASE coarse operator is now the ONLY IBM coarse op" entry below

### Agreement across configurations sharing a floor is not proof of convergence
- area: flow
- source: defect-correction-campaign.md:65-70
- decided: 2026-09-01
- status: settled
- quote: |
    **Cold-start floor (collocated session, 2026-09-01) — CAN INVALIDATE P1:** [...] (b) **agreement across
    configs is NOT convergence when they share a floor** — three R=48 runs agreed to 9 digits while all
    starved. P1's four columns agreeing would have read as GO. Gate 3 now needs cold AND warm legs.
- rejected: treating cross-config agreement alone as sufficient evidence of convergence
- why: "three R=48 runs agreed to 9 digits while all starved"

---

### All level-0 partitioning must go through one shared factory; never hand-build a BlockDecomposer for the solver
- area: flow
- source: mg-decomposition-alignment.md:56
- decided: undated
- status: settled
- quote: |
    - The three level-0 partition call sites (`mpi_block`, `IbmSolver::initMpi`, `CutcellMG::initMpi`)
      now share ONE factory `CutcellMG::decomposition()`. Never hand-build a `BlockDecomposer` for the
      solver; they must agree or the block layout diverges silently.
- rejected: hand-building a separate BlockDecomposer at any of the three call sites
- why: "they must agree or the block layout diverges silently"

### Allreduce diet: fuse mean-removal sum+count; 'fine' mean-removal scope as bench/pack default, 'all' stays solver default pending Snellius validation
- area: flow
- source: parallel-scaling-study.md:81-86
- decided: 2026-08-08
- status: settled
- quote: |
    (3) ALLREDUCE DIET:
    mean-removal {sum,count} fused to ONE allreduce (bit-identical, always on) +
    set_pressure_mean_removal('fine') drops interior-level/post-matvec projections → 17.6→5.4
    allreduces/Krylov-iter, iters EXACTLY unchanged (7.5==7.5), KE digit-identical; 'all' stays solver
    default until Snellius validates; bench driver + snellius pack default MEANSCOPE=fine.
- rejected: none stated (interim state, not yet finalized)
- why: fusing sum+count is bit-identical; 'fine' scope needs Snellius validation before becoming the solver default

### Anisotropic MG coarsening order: coarsen axis a iff H_a < 2·min H over coarsenable axes, engaged only under `aniso`
- area: flow
- source: physical-units-phase2-aniso.md:47-51
- decided: 2026-09-06/07
- status: settled
- quote: |
    **Decisions taken (do not reopen):**
    - ⚑A coarsening order (both MGs, one helper `mgChooseRatio`): coarsen axis a iff coarsenable and
      `H_a < 2 * min H` over the coarsenable axes, `H_a = h_a' cfac_a`; ENGAGED ONLY WHEN `aniso` (the
      isotropic table, incl. after telescoping, stays today's — a lagging unblocked axis would otherwise
      change bits at extent=None).
- rejected: applying the anisotropic coarsening rule to the isotropic path (would change isotropic bits)
- why: "a lagging unblocked axis would otherwise change bits at extent=None"

### Anisotropic wall-gradient normal/foot-point convention (⚑B)
- area: flow
- source: physical-units-phase2-aniso.md:52-54
- decided: 2026-09-06/07
- status: settled
- quote: |
    - ⚑B normal: `n_a = (g_a/h_a')/|g/h'|` (physical), `m_a = n_a/h_a'` (index direction); foot point
      `xi - d' m`; image distances physical; dominant axis by |m|; fragment area `sqrt(sum W_a^2 w_a)`;
      slip `s*lambda'/(h_a'|n_a|)`; `ibmVolfrac` = `0.5 + d'|m|` under aniso only.
- rejected: none stated
- why: none stated

### Aperture weighting (A1) is not indicated as a fix for the confined finite-Re deficit
- area: flow
- source: advective-cutwall-flux-plan.md:26
- decided: 2026-08-31
- status: superseded
- quote: |
    **ten-cate did NOT recover** (E1 `0.781/0.777/0.749 → 0.803/0.797/0.766` vs 0.947; E3/E4 still
    above u∞) ⇒ the confined finite-Re deficit is NOT the advective cut-wall flux, and **A1 (aperture
    weighting / D2) is NOT indicated** — nothing in the remaining symptoms implicates it.
- rejected: A1 (aperture weighting / D2) as the fix for the ten-cate deficit
- why: "nothing in the remaining symptoms implicates it"
- conflict: this conclusion is itself later reframed as moot once advective-cutwall-flux-plan.md:49 finds the true (geometric) cause — A1 remains correctly not-indicated, but for a different final reason.

### Area fractions (proper face α, not min(θ)) extend the stable dt ceiling for the (now-removed) area-fraction coarse op
- area: flow
- source: velocity-mg-design.md:118-124
- decided: 2026-06-17
- status: superseded
- quote: |
    Replaced the `min(θ)` face coefficient with proper **AREA fractions** (`ibm_areafrac_k`: α=clamp(0.5+ψ_face,0,1)
    at each control-volume −face; coarsened by averaging via the pressure path's `mg_coarsen_open_avg_k`;
    `mg_build_velocity_op_areafrac_k`: diagonal 1+Σβ_f, β_f=νΔt·α_f/h², θ for the ε-solid test). Mirrors the proven
    rediscretized PRESSURE MG. **Result: extends the stable dt ceiling** — area-frac+exclude is exact & stable to
    **dt=400 at φ=0.216** (was dt=200 with min(θ)); φ=0.5236 stays dt=200. Kept (genuine improvement).
- rejected: min(θ) as the coarse-op face coefficient
- why: measured to extend stable dt ceiling to 400 (from 200)
- conflict: this area-fraction operator was itself removed in the later "staircase is the ONLY IBM coarse op" consolidation

### Body-force ghost policy: Neumann copy, pinned to ρ's policy
- area: flow
- source: vof-campaign.md:145-154
- decided: 2026-08-30
- status: settled
- quote: |
    Ghost policy chosen = Neumann copy, same
      as ρ, because `buildRhsVar` face-averages force and ρ with the SAME mean and the physical
      content is f_f/ρ_f — pin the force's policy to ρ's or the ratio breaks at the boundary.
- rejected: none stated (implicitly, any policy not matching ρ's)
- why: "buildRhsVar face-averages force and ρ with the SAME mean and the physical content is f_f/ρ_f — pin the force's policy to ρ's or the ratio breaks at the boundary"

### Boiling scope addition did not resurrect transported-φ CLSVOF
- area: flow
- source: vof-campaign.md:101-106
- decided: 2026-08-30
- status: settled
- quote: |
    Phase change = Part II of the plan (interfacial ṁ, velocity
      jump/divergence source in the projection, T_sat interface condition); strengthens the band-RDF
      investment (normal-probe gradients). Boiling did NOT resurrect transported-φ CLSVOF pending
      the Part II literature check.
- rejected: transported-φ CLSVOF
- why: none stated (pending Part II literature check)

### Byte-identical gating is unmeasurable for atomic-add paths — gate against the path's own run-to-run spread instead
- area: flow
- source: defect-correction-campaign.md:55-57
- decided: 2026-09-02
- status: settled
- quote: |
    **TRAP — mode B is not bit-reproducible against itself:** `starApplyDelta` uses Kokkos::atomic_add
    (star_elimination.hpp:155,163), so 3 runs of one CUDA binary give 3 states (spread 1.1e-16). A
    "byte-identical" gate is UNMEASURABLE there; gate against the path's own run-to-run spread.
- rejected: a byte-identical regression gate for atomic-add code paths
- why: "3 runs of one CUDA binary give 3 states"

### CA (event-halving) smoothing ships default ON with an env kill switch
- area: flow
- source: comm-scaling-plan.md:23
- decided: undated
- status: settled
- quote: |
    3. **CA smoothing (2.3)** — DONE, flow **b96dd74**: one 2-deep exchange per RB pair, first colour
       redundantly re-smooths the 1-deep ghost ring, second colour needs NO exchange. Env
       `PECLET_FLOW_CA` (default ON, =0 kill switch); engages only where every rank's block extent ≥ 4
       AND the operator is periodic/IBM.
- rejected: none stated
- why: measured 35%→62% weak efficiency gain, "almost entirely 2.3's event halving"

### CSF force is exact; curvature error is the real budget — improve κ, never the force
- area: flow
- source: vof-campaign.md:430-444
- decided: 2026-08-30
- status: settled
- quote: |
    `F_c = σ·κ_f·(C(i)−C(i−s_c))/h` added by a sibling `addCsfRhs` using **the projection's own
      face difference**. **Loud gate: stationary droplet max|u| = 1.93e-17, spurious Ca 1.9e-18**;
      the ablation `set_csf_mode(1)` (arithmetic cell-force interpolation) gives 5.76e-02 /
      Ca 5.8e-03 = **3.0e+15× worse**. [...] **★ Ca ≲ 1e-7 IS NOT REACHABLE, structurally**: with
      EXACT κ the force gives 1.9e-18, so the force is exact [...] **Ca ≈ δκ·h ⇒ the budget is a
      CURVATURE requirement** [...] Improve κ (V5 RDF, ELVIRA/LVIRA on 5³), never the force.
- rejected: arithmetic cell-force interpolation (set_csf_mode(1)); improving the force term to chase lower Ca
- why: "the force is exact" once κ is exact; "the budget is a CURVATURE requirement"

### CUDA wheel dependency name: nvidia-cuda-runtime, not the deprecated -cu13 suffix
- area: flow
- source: peclet-cuda-wheel-feasible.md:28-30
- decided: 2026-07-04
- status: settled
- quote: |
    - `flow/packaging/pyproject-cuda.toml`: name `peclet-flow-cu13`, dep **`nvidia-cuda-runtime`** (NOT
      `-cu13` — NVIDIA dropped the `-cuXX` suffix at CUDA 13; the `-cu13` pkg is a deprecated placeholder;
      real one is 13.3.29, lays libcudart.so.13 at site-packages/nvidia/cu13/lib).
- rejected: depending on the `nvidia-cuda-runtime-cu13` package name
- why: NVIDIA dropped the -cuXX suffix at CUDA 13; that package name is now a deprecated placeholder

---

### Cell-average IBM scheme, not point-value, for Poiseuille validation
- area: flow
- source: cuda-kokkos-migration.md:285-287
- decided: undated
- status: settled
- quote: |
    CRITICAL: use the CELL-AVERAGE scheme
    (ibmFillEntry<1>); point-value <0> is ~10% off at this resolution.
- rejected: point-value scheme (ibmFillEntry<0>)
- why: "point-value <0> is ~10% off at this resolution"

### Channel DNS IC must seed streamwise rolls/streaks in wall units, not cold random noise
- area: flow
- source: channel-dns-isotropic-grid.md:46
- decided: 2026-08-05
- status: settled
- quote: |
    **PRODUCTION LAMINARIZED → TRANSITION FIX (2026-08-05, peclet-examples 9b1c86b):** ... the cold random-noise
    IC failed to trigger the self-sustaining cycle at low Re_tau=180 ... FIX (channel_dns_mpi.py): IC now seeds
    streamwise ROLLS+STREAKS at spanwise wavelength ~110 wall units, perturbation scales in WALL UNITS
    (resolution-independent; old lp() cutoff was cycles/CELL → shrank into viscous range at fine dx).
- rejected: cold random-noise initial condition; perturbation cutoff specified in cycles/cell
- why: "the cold random-noise IC failed to trigger the self-sustaining cycle at low Re_tau=180"; cycles/cell cutoff "shrank into viscous range at fine dx"

### Chebyshev pressure driver's apparent win was a placement artifact, not a real gain
- area: flow
- source: momentum-solve-residual-stop.md:39
- decided: undated
- status: settled
- quote: |
    at 1536 ranks node placement moves the SAME config by 1.5x (single 0.391 vs
    0.256 s) — every top-rung A/B needs a same-allocation control; the Chebyshev pressure driver
    looked like a 36 % win until the control showed parity (and 5x LOSS on the cut-cell bed, 238 vs
    40 iterations).
- rejected: adopting the Chebyshev pressure driver based on the uncontrolled 36% win
- why: "the control showed parity (and 5x LOSS on the cut-cell bed, 238 vs 40 iterations)"

---

### Clean-fluid-interior mask required on both restriction and prolongation for IBM velocity-MG correctness
- area: flow
- source: velocity-mg-design.md:54-64
- decided: 2026-06-16
- status: settled
- quote: |
    ## SOLVED (2026-06-16) — clean-fluid-interior coarse coupling makes the IBM velocity-MG exact + stiff-stable
    Volume-fraction coarse op (`mg_build_velocity_volfrac_op_k`, diagonal **1+Σβ_f**, NOT θ-weighted — θ-weighting
    the I term shrinks the diagonal vs the fine As_[c] O(1) diagonal → overshoot; the backward-Euler op is a POINT
    eq, only the diffusion flux sees θ: β_f=νΔt·min(θ_i,θ_nbr)/h²). The KEY FIX (Frank's diagnosis of the logical
    error): the coarse grid must couple ONLY where its clean operator matches the fine one. So a
    **clean-fluid-interior mask** (`ibm_clean_fluid_mask_k`: 1 only at fluid cells with no solid neighbour; 0 at
    IBM cut cells AND solid cells) is applied to BOTH the restriction (zero the residual there: `mg_mul_mask_k`
    on `lv.res_mask` before restrict) AND the prolongation (`mg_prolong_masked_k`, no correction INTO those cells).
    The fine IBM RB-GS smoother owns the cut-cell band + the stiff 1+6β solid interior; the coarse grid solves the
    clean interior.
- rejected: θ-weighting the diagonal's identity (I) term; coupling the coarse grid at cut/solid cells (masking cut cells only, not solid cells, was tried and still failed — see below)
- why: "θ-weighting the I term shrinks the diagonal vs the fine As_[c] O(1) diagonal → overshoot"; "the coarse grid must couple ONLY where its clean operator matches the fine one"

### Coarse-first decomposition ships opt-in, legacy remains the default
- area: flow
- source: mg-decomposition-alignment.md:22
- decided: 2026-08-11
- status: superseded in part 2026-10-22 by "The default level-0 decomposition is the AUTO policy" (explicit levels >= 2 unchanged)
- quote: |
    **Shipped 2026-08-11 (core c98964a, flow 7e0a3b1, umbrella 8ec5f39, all pushed):** coarse-first
    decomposition, OPT-IN (`flow.set_decomposition_levels(L)` / `PECLET_FLOW_DECOMP_LEVELS`, 0 =
    legacy default).
- rejected: making coarse-first decomposition the default
- why: none stated beyond shipping it opt-in

### Coarse-level solve policy default stays "smoother", not "auto", because auto regresses the cut-cell IBM path
- area: flow
- source: mg-decomposition-alignment.md:28
- decided: 2026-08-11
- status: superseded (2026-08-14) by "Agglomerated/"auto" bottom solve default is gated to the singular (mean-removed) path only, not enabled universally"
- quote: |
    coarse-level solve policy `set_pressure_bottom("smoother"|"auto"|"agglomerated")` + `BOTTOM` env
    in the channel driver. **DEFAULT STAYS "smoother"** — `auto` makes the cut-cell `random_spheres`
    N=48 regression WORSE (442→622 iters, +41 %, accuracy bit-identical). An exact coarse solve cannot
    legitimately do that ⇒ the assembled coarse operator is inconsistent with the V-cycle's on the IBM
    path. **That is now open problem #3 and it BLOCKS making auto the default.**
- rejected: making "auto" the default coarse-level solve policy
- why: "auto makes the cut-cell random_spheres N=48 regression WORSE (442→622 iters, +41%, accuracy bit-identical)"

### Collocated pressure coupling is the ABC (MAC) approximate projection, NOT Rhie–Chow
- area: flow
- source: sdflow-collocated-solver.md:37-39
- decided: undated (2026-06-22 build)
- status: settled
- quote: |
    The collocated pressure coupling is the **Almgren–Bell–Colella
    approximate (MAC) projection** (NOT Rhie–Chow): average cell→face (`centerToFace`), make the *face* field
    divergence-free with the SAME `CutcellMG`, then correct cell velocities with a (now openness-aware)
    cell-pressure gradient (`projectCorrectCenter`).
- rejected: Rhie–Chow interpolation as the collocated coupling
- why: none stated (states what it is, not why it isn't R-C)

### Container slab half-extent must equal L/2 + wall thickness, never more (periodic-image rule)
- area: flow
- source: advective-cutwall-flux-plan.md:57
- decided: 2026-09-02
- status: settled
- quote: |
    RULE: container slab half-extent = L/2 + wall thickness, never more.
- rejected: an oversized slab half-extent
- why: an oversized slab lets its periodic images refill the cavity (see the ten-cate root cause above)

### Correction/supersession: plan §9.3 U5 was wrong about VoF spacing
- area: flow
- source: physical-units-plan.md:32
- decided: 2026-09-06
- status: superseded
- quote: |
    2. **The plan's §9.3 U5 is wrong about the VoF spacing.** Under representation (B) the advector runs on
       the unit lattice and `v*dt'` IS `u*dt/h`; passing hRef converts twice. The `1.0`s stay; sigma, kappa
       and every TIME convert at the boundary instead.
- rejected: superseded claim = "§9.3 U5" (passing hRef to convert v*dt' under representation B)
- why: "the advector runs on the unit lattice and v*dt' IS u*dt/h; passing hRef converts twice"

### Correction: the raw field registry hands out internal (unconverted) arrays
- area: flow
- source: physical-units-plan.md:28
- decided: 2026-09-06
- status: settled
- quote: |
    1. **The RAW field registry (`field_view`/`get_field`/`set_field`) hands out INTERNAL arrays**, while
       `get_u`/`get_p` convert. Any driver writing `force_x`/`drag_beta` directly must scale — that is what
       `s.unit_scales` (a dict, `identity` True in cell units) exists for
- rejected: none stated
- why: none stated (documents an internal-vs-converted API split that must be respected)

### Correction: §9.3 U3's setter list was incomplete, causing silent physical errors
- area: flow
- source: physical-units-plan.md:35
- decided: 2026-09-06
- status: superseded
- quote: |
    3. **§9.3 U3's setter list was short by four** — `set_property_model` on rho/mu (the documented
       two-phase spelling), `enable_vof_momentum`, `set_vof_kappa_constant`,
       `set_phase_change_fit_curvature`. Missing them made a two-phase physical run silently wrong by
       `lam^3` in density and `lam^1.5` in the capillary dt.
- rejected: superseded claim = the original (short) §9.3 U3 setter list
- why: "Missing them made a two-phase physical run silently wrong by lam^3 in density and lam^1.5 in the capillary dt"

### Coupling partial/cut+solid cells to the coarse grid fails regardless of coarsening depth — capping depth cannot fix it
- area: flow
- source: velocity-mg-design.md:118-135
- decided: 2026-06-17
- status: settled
- quote: |
    **Couple-partial-cells (drop the exclude mask) — FAILS, and the cap does NOT rescue it (measured):** coupling
    the partial/cut+solid cells to the coarse grid **diverges at dt=200 even with a SINGLE coarsening level (L=2)**.
    So the overshoot is at the very first coarse correction into the row-scaled IBM cut/solid cells, **independent of
    coarsening depth ⇒ a pore-scale cap cannot enable coupling** (capping depth is at best a minor compute saving
    when the exclude mask is already on). The clean-fluid **exclude mask stays REQUIRED + default** (`res_mask=true`).
    **Corrected lever for coupling = Brinkman/Darcy, NOT capping:** coupling overshoots because the clean coarse op
    (even with area fractions) lacks the WALL DRAG the fine IBM imposes on partial cells → no resistance → overshoot.
    A Brinkman drag `−μ/k·u` on partial coarse cells (k from the local geometry) is the physically-motivated way to
    make the coarse op resist like the fine one — the only remaining route to coupling, but speculative (needs a
    permeability model) and unproven.
- rejected: capping coarsening depth as a fix for partial-cell coupling divergence
- why: "the overshoot is at the very first coarse correction into the row-scaled IBM cut/solid cells, independent of coarsening depth"

### Crank-Nicolson ported then reverted; backward-Euler is the right default
- area: flow
- source: suite-distributed-status.md:320-324
- decided: undated
- status: settled
- quote: |
    **Crank-Nicolson: ported then REVERTED** — the
    simple explicit Laplacian is inconsistent with the Robust-Scaled cut-cell IBM (θ=0.5 gave 4% θ-dependent
    *steady* error, a bug); correct CN needs the cut-cell operator in the explicit half (research); no
    steady benefit anyway → backward-Euler is the right default.
- rejected: Crank-Nicolson (θ=0.5) time integration with the plain explicit Laplacian
- why: inconsistent with the Robust-Scaled cut-cell IBM, causing a 4% θ-dependent steady-state error

### Cut-cell C convention: liquid fraction of fluid volume, openness-weighted
- area: flow
- source: vof-campaign.md:98-100
- decided: 2026-08-30
- status: settled
- quote: |
    Cut-cell C convention APPROVED: C = liquid fraction of the *fluid* volume, openness-weighted
      fluxes.
- rejected: none stated
- why: none stated

### Defect-correction proposal: float hierarchy demoted to pure preconditioner, evaluate before double-diagonal
- area: flow
- source: vof-campaign.md:293-306
- decided: 2026-09-01
- status: superseded
- quote: |
    **★★ USER PROPOSAL 2026-09-01 — DEFECT CORRECTION, evaluate BEFORE the double-diagonal.**
      `r = b − A_exact·x` in double, **matrix-free as `r(x)`**; float operator only solves the
      correction `A_float·dx = −(float)r`, `x ← x + (double)dx`. This demotes the float hierarchy
      to a **pure preconditioner** — its errors then affect only the convergence RATE, never the
      fixed point — so `A·1 = 0` breaking inside it becomes IRRELEVANT and the double-diagonal
      becomes unnecessary rather than merely cheaper.
- rejected: shipping the double-diagonal as the fix
- why: "its errors then affect only the convergence RATE, never the fixed point"
- conflict: defect-correction-campaign.md (P1 result formally retires the double-diagonal fallback, confirming this proposal's direction won)

### Deferred correction is not viable as an undamped fallback
- area: flow
- source: flow-ghost-projection.md:29
- decided: undated
- status: settled
- quote: |
    Deferred correction is NOT a viable fallback undamped: measured iteration rate max|1−λ| = 1.087.
- rejected: undamped deferred correction as the C/F / ghost solve fallback
- why: "measured iteration rate max|1−λ| = 1.087" (divergent)

### Design constraints for any collocated-plateau fix
- area: flow
- source: collocated-second-order-verdict.md:51-55
- decided: undated
- status: settled
- quote: |
    **Design constraints for any fix (Frank)**: C1 cells=conserved quantities, faces=volume flux,
    flux = volume-flux × face-interpolated quantity; C2 dt-INDEPENDENT steady states (bars
    Basilisk's dt·a face event AND both embed-note salvages); C3 AMR 2:1 faces; C4 no fragmenting
    graphs, keep CG.
- rejected: Basilisk's dt·a face event and both embed-note salvage approaches (ruled out by C2); any fix that fragments the CG graph (ruled out by C4)
- why: C2 requires dt-independent steady states; C4 requires keeping a non-fragmenting graph compatible with CG

### Distributed cut-cell MG coarse levels must be nested, not independently re-decomposed
- area: flow
- source: channel-dns-isotropic-grid.md:52 (line ~740 in original combined read; per-file line 52 of the "ROOT CAUSE FOUND" bullet)
- decided: 2026-07-31
- status: settled
- quote: |
    **ROOT CAUSE FOUND (2026-07-31): distributed cut-cell MG coarse levels are NOT nested.** `CutcellMG::initMpi`
    (flow/src/mac_cutcell_mg.hpp:228) decomposes EACH MG level with an INDEPENDENT `BlockDecomposer` ORB of
    that level's coarsened global grid (:246) — vs single-rank `init` (:170) which halves in place (nested).
    Independent ORBs don't align across levels ... so `restrictAvg`/`prolongAdd` — which assume coarse-local i
    ↔ fine-local ratio·i — read across the misaligned block boundary → OOB. ... FIX DESIGN: nested coarse
    decomposition — (1) core BlockDecomposer: add split-alignment ... + `coarsened(ratio)` (copy tree w/
    splitValue,origins,sizes scaled by 1/ratio; preserves leaf/rank order); (2) mac_cutcell_mg initMpi: level
    L+1 decomp = level L `.coarsened(ratio)` not independent ORB.
- rejected: independent per-level BlockDecomposer ORB for MG coarse levels
- why: "Independent ORBs don't align across levels ... read across the misaligned block boundary → OOB"

### DistributedNS declared canonical; clean API; periodic BCs only; MPI a true build option
- area: flow
- source: suite-distributed-status.md:247-251
- decided: 2026-06-09
- status: settled
- quote: |
    cfd-gpu shipped TWO implementations of the same
    cut-cell IBM NS physics: production `pnm_backend` (`cfd_solver*.cu`, in-kernel `get_idx` wrap, rich
    `CFDSolver` API) and the extended-block `DistributedNS`/`dcfd`. User wants ONE best code + ONE API + MPI
    optional. **Decided (user): `DistributedNS` is canonical; clean new API (no pnm_backend compat); periodic
    BCs only (future BCs via the cut-cell IBM `u_bc`, not a halo-BC system); MPI a true build option.**
- rejected: keeping pnm_backend API compatibility; a halo-BC system for future boundary conditions
- why: user wants one best code, one API, MPI optional

### DistributedNS solves in physical units (ρ, dynamic μ, force/volume), not kinematic ν
- area: flow
- source: sdflow-dt-divided-convention.md:46-59
- decided: 2026-06
- status: settled
- quote: |
    (2) **DistributedNS now solves in PHYSICAL units** (was kinematic, rho≡1). `init` signature changed to
    `init(res, rank, size, rho, mu, dt, comm)` — density + DYNAMIC viscosity (was a single `nu`). [...] The
    stored variable `p_` is the **physical pressure p** (not a potential, not kinematic) [...] It's an exact
    rescaling (×rho) of the kinematic system -> velocity invariant, physical pressure unchanged
- rejected: the kinematic (ρ≡1, single-ν) formulation as the solved system
- why: none stated beyond the unit-system change itself; validated as an exact rescaling

### DistributedStokes renamed to DistributedNS
- area: flow
- source: suite-distributed-status.md:14-18
- decided: 2026-06-08
- status: settled
- quote: |
    **RENAME (2026-06-08):** cfd-gpu's `DistributedStokes` is now **`DistributedNS`** (it's a full NS
    solver). Everywhere below `DistributedStokes`→`DistributedNS`, `dstokes`→`dns`,
    `src/distributed_stokes.cuh`→`src/distributed_ns.cuh`, `tests/test_distributed_stokes.cu`→
    `test_distributed_ns.cu`.
- rejected: none stated
- why: it's a full NS solver, not just Stokes

### Divergence in mixed-order ghost projection (GPORDER 1,2) is caused by the incremental-rotational pressure accumulation, not the linear solve
- area: flow
- source: ghost-hardening-plan.md:50-59
- decided: 2026-08-17
- status: settled
- quote: |
    **LOCAL FAILING CASE (the phase-B/C testbed)**: `GPORDER=1,2` (matrix_order=1, rhs_order=2 —
    the mixed mode the plan wanted to build C on) DIVERGES on s116, k → 4.5e77, ×1.62/step,
    threshold between 1956 and 7823 spheres and RESOLUTION-INDEPENDENT... Mechanism nailed: trajectory
    identical to 5 digits at PRTOL 1e-4 vs 1e-12 (not the linear solve), growth monotone in
    `set_pressure_underrelax(ω_p)` (stabilises R=3 outright; at R=5 only slows it — a damper, not
    a cure), and 10× smaller dt makes it WORSE ⇒ amplifier = the incremental-rotational
    accumulation `P += (ρ/dt)φ`.
- rejected: attributing the (1,2) divergence to the linear solve tolerance or resolution
- why: trajectory is identical across PRTOL settings (rules out the linear solve); divergence worsens with smaller dt, pointing to the incremental-rotational accumulation as the amplifier

### Divergence uses flux openness (beta); MG uses operator openness (alpha)
- area: flow
- source: cuda-kokkos-migration.md:325-327
- decided: undated (channel WIP session)
- status: settled
- quote: |
    THREE open-BC
    bugs found: (1) FIXED flux-vs-operator openness -- divergence uses FLUX beta (inflow-with-nonzero-normal-vel +
    outflow OPEN; walls + tangential-Dirichlet/lid CLOSED), MG uses OPERATOR alpha (inflow Neumann via setBC); (2)
- rejected: using the same openness definition for both divergence and MG operator
- why: none stated beyond the bug description; the fix separated the two openness definitions

### Do not make the preconditioner rho-aware — harmful, and no compatibility floor exists in practice
- area: flow
- source: ghost-hardening-plan.md:26-37
- decided: 2026-08-17
- status: settled
- quote: |
    - **H1 refuted 3×**: GP_THETA_MIN (1e-4) NEVER fires on any bed (min rho 1e-3); max|w| ≤ 971
      and rho*w is O(1); the worst rows sit at grid/surface INCIDENCE coincidences...
    - **Preconditioner is fine**: spec(M⁻¹A) |λ|min 0.32, λmax 2.15, spread 6.7 on a real bed.
      Making the preconditioner rho-aware is HARMFUL (split radius 1.15 → 15.4). Don't.
    - **No compatibility floor in practice**: rtol sweep 1e-4→1e-10 gives 56→137 iters (linear in
      log rtol) — the solve converges, nothing burns on the stagnation guard.
- rejected: making the preconditioner rho-aware; the H1 hypothesis that GP_THETA_MIN fires and causes the trouble
- why: rho-aware preconditioning measured to worsen the split radius (1.15→15.4); GP_THETA_MIN never fires on any tested bed

### Domain-BC all-fluid velocity must use double diffSmoothColor, not float IBM stencil
- area: flow
- source: cuda-kokkos-migration.md:318-320
- decided: undated (Session-2, 2026-06-19)
- status: settled
- quote: |
    (b) domain-BC all-fluid velocity MUST use the DOUBLE
    diffSmoothColor(+dcorr) (= CUDA diff_k), NOT the float IBM stencil (float gave only 1.5e-7);
- rejected: float IBM stencil for domain-BC all-fluid velocity
- why: "float gave only 1.5e-7" (double needed for accuracy)

### Domain-BC paths stay blocking, following the VelocityMG precedent
- area: flow
- source: comm-scaling-plan.md:22
- decided: undated
- status: settled
- quote: |
    Domain-BC paths stay blocking (VelocityMG precedent).
- rejected: applying halo-compute overlap to domain-BC paths
- why: "VelocityMG precedent" (no further reason stated)

### Drag must be included in bcStencilPath() whenever advection is off
- area: flow
- source: porous-cfddem-cuda-two-bugs.md:14
- decided: undated
- status: settled
- quote: |
    **Drag never in the momentum operator on the all-fluid domain-BC path**: with `advect_=false` (default; the fluidized-bed example never enables advection) and no immersed solid, `bcStencilPath()` was false → `smoothComp` used the CONST-COEFFICIENT fold smoother (`Ac=ρ/dt+6μ` inline) → the drag-loaded band from `rebuildStencils`+`addDragDiagonal` was built every step and never read. [...] Fixed: `bcStencilPath()` includes `hasDrag_`.
- rejected: none stated
- why: "pressure-loop gain = β·dt/ρ (measured 3.84 vs predicted 3.85 — diverges whenever β > ρ/dt)"

### E2 resolved: the aspect coarsening rule alone fixes MG-PCG stall on stretched grids — no auto-FCG/symmetric-V-cycle decision needed
- area: flow
- source: physical-units-phase2-aniso.md:28-31
- decided: 2026-09-07
- status: partly superseded 2026-10-30 — the clause "no symmetric-V-cycle decision needed" is replaced by "The pressure
  V-cycle is symmetric" below; the aspect-rule finding stands
- quote: |
    C3 LANDED (flow 6cf870b, umbrella cd50c56): E2 RESOLVED by the rule alone — stretched MG-PCG 500-cap
    → 10 (cubic 9-10), pr 0.356 → 0.068 (isotropic ~0.06), level table (1,2,1)(2,2,1)(2,2,2)…; new
    ctest cutcellmg_aniso_mpi (106 MPI tests).
- rejected: needing a separate symmetric-V-cycle-under-aniso or auto-FCG-on-aniso decision
- why: the aspect coarsening rule alone resolved the stall (measured pr 0.356→0.068)

### E3 decided: v3 wall-torque uses the area factor V'/h_b', not h_a'V', correcting the design note's §4.4
- area: flow
- source: physical-units-phase2-aniso.md:34-37
- decided: 2026-09-07
- status: superseded
- quote: |
    E3 DECIDED: the v3 wall-torque traction takes the AREA factor V'/h_b' on the area component
    (F' = mu' A'×Omega'), NOT h_a'V' on the force component — the note's §4.4 sentence was wrong;
    C4b implements it, C5 = docs (flow/CLAUDE.md + umbrella CONVENTIONS §7, PLAN §9.4/§9.8).
- rejected: h_a'V' on the force component (the design note's §4.4 as originally written)
- why: "the note's §4.4 sentence was wrong"

### Earlier "+13-83% above 2024" deviation was a normalization error, not a real discrepancy
- area: flow
- source: ibm-accuracy-sphere-validation.md:79-81
- decided: undated
- status: superseded
- quote: |
    **The "+13–83% above 2024" I reported earlier this session was a NORMALIZATION ERROR**
    (equated raw K with superficial F̄_D, dropped the (1−φ)); raw-K/F̄_D
    tracks 1/(1−φ) exactly (1.26/1.54/1.83 vs 1.25/1.67/2.0). `resconv_vs2024.py` reinterpreted: raw K=5.48 →
    (1−φ)K=4.38 vs 4.67 = −6% (consistent).
- rejected: the earlier "+13-83% above 2024" claim
- why: raw K was equated with superficial F_D, dropping the (1-phi) factor

### Earlier "slow convergence / non-converged" worry was a multiplied-dt float-precision artifact, fixed by the divided-dt engine convention
- area: flow
- source: ringbed-cfd-surrogate.md:63
- decided: 2026-06-18
- status: settled
- quote: |
    The earlier "slow convergence/+19%/non-converged" worry was the OLD multiplied-`dt` float-precision
    artifact at large dt — the divided-`dt` engine ([[sdflow-dt-divided-convention]],
    [[ibm-accuracy-sphere-validation]]) fixed it: grid-convergence is now monotone, order 1.25,
    k_inf=1.195e-3, only **1.4% residual at 14.8 cells/wall**...
- rejected: the multiplied-dt momentum-operator convention
- why: divided-dt fixes the float-precision artifact and restores monotone grid convergence

### Embed momentum + mode-3 projection (mode 5) does not converge — over-drags
- area: flow
- source: embed-port-progress.md:23
- decided: undated
- status: settled
- quote: |
    - mode 5 (embed + mode-3 projection): plateaus ~+0.7%, does NOT converge — mode-3 projection over-drags.
- rejected: mode 5 (embed momentum + mode-3 projection) as a viable configuration
- why: "does NOT converge — mode-3 projection over-drags"

### Escalation rule: a twice-failed gate stops the work order, never gets its numerics tweaked to pass
- area: flow
- source: vof-campaign.md:495-496
- decided: 2026-08-30
- status: settled
- quote: |
    Escalation rule: twice-failed gate = stop + findings log, never tweak
      numerics to pass.
- rejected: tweaking numerics to force a failing gate to pass
- why: none stated

### Exact-crossing openness overrides must be masked to 0 at solid velocity points
- area: flow
- source: flow-ghost-projection.md:61
- decided: undated
- status: settled
- quote: |
    `set_openness_override` (exact apertures,
    MUST be masked to 0 where the face velocity point is solid — the flux DOF is pinned there;
    unmasked exact apertures broke the projected divergence at 1.9e-3).
- rejected: unmasked exact apertures at solid-velocity-point faces
- why: "unmasked exact apertures broke the projected divergence at 1.9e-3"

### FV viscous operator confirmed 2nd-order-consistent — "face-flux placement" hypothesis refuted; barrier is the pressure coupling
- area: flow
- source: sdflow-collocated-solver.md:152-166
- decided: 2026-07-05
- status: settled
- quote: |
    A-priori truncation test [...] proves the FV VISCOUS OPERATOR is clean
    O(h²) (order 1.98-2.00, N=32→128). So the face-centre two-point flux IS 2nd-order-consistent (Basilisk
    right); the "face-flux placement" hypothesis is REFUTED. [...] Tried the spec's wall pressure term
    −p_i·W_c on the momentum force [...] dissipative sign is stable but WORSE (N32 +0.81→+1.04%), opposite
    sign diverges — NOT the fix.
- rejected: the "face-flux placement" hypothesis; the wall-pressure-term-on-momentum-force fix (both signs)
- why: "the FV VISCOUS OPERATOR is clean O(h²)"

### Face-primary uf reconstruction (mode 8) attempted and reverted — incompatible with flow's divided time convention
- area: flow
- source: embed-port-progress.md:33
- decided: undated
- status: settled
- quote: |
    **Face-primary uf attempted (mode 8) and FAILED — reverted.** Basilisk centered.h fix = acceleration event uf=fs*(face_avg(u)+dt*a) so the cut-cell body-force flux o*dt*a enters div(o*uf) as a source. But Basilisk's explicit u+=dt*(a-grad p) correction needs its (I-dt*mu*Lap) convention; flow uses the DIVIDED convention (rho/dt*cs - mu*Lap_embed), whose implicit viscous barely dissipates at large dt → explicit dt*a body force runs away → -75% drag at N=32. **Closing p=2 needs switching the momentum step to the undivided time convention (solver-wide) OR an implicit face-flux body-force source.** NOT clean p=2; mode 0 / Solver remain production.
- rejected: mode 8 (face-primary uf via Basilisk's acceleration-event reconstruction) under flow's current divided momentum-operator convention
- why: flow's divided convention's implicit viscous "barely dissipates at large dt", so the explicit dt*a body force term "runs away → -75% drag at N=32"; production stays mode 0 / Solver

### Falling-drop gate: WO-K's under-resolved-momentum-solve suspicion is refuted
- area: flow
- source: vof-campaign.md:459-464
- decided: 2026-08-31
- status: superseded
- quote: |
    **Falling drop (WO-K's deferred gate): the GATE measured the wrong quantity.** [...]
      **WO-K's suspected under-resolved momentum solve is REFUTED** (60→2649 sweeps swings
      lab-frame 5.7× but relative velocity stays 0.826/0.828/0.828).
- rejected: "WO-K's suspected under-resolved momentum solve"
- why: "A periodic zero-mean body force conserves MOMENTUM, not volume flux"

---

### Final default: momentum residual tolerance follows the pressure solver's rtol, not a fixed constant
- area: flow
- source: momentum-solve-residual-stop.md:53
- decided: 2026-09-02
- status: settled
- quote: |
    **Final default (user decision 2026-09-02, later the same day):** the momentum residual
    tolerance FOLLOWS THE PRESSURE SOLVER'S rtol (`velResTol_ < 0`; the projection consumes u* and
    resolves the divergence the momentum residual leaves to its own tolerance — no free constant).
    Guards: >= 1 sweep/V-cycle always (else the hydrostatic acid test drifts 1e-8), round-off floor
    (r <= 1e-14*scale or no decrease between checks).
- rejected: a fixed residual-stop constant (1e-5), decided earlier the same day
- why: "the projection consumes u* and resolves the divergence the momentum residual leaves to its own tolerance — no free constant"
- conflict: supersedes the same file's earlier same-day decision (see next entry)

### Fine-scope MG-PCG promoted to default after lever ablation
- area: flow
- source: parallel-scaling-study.md:162-164
- decided: 2026-08-09
- status: settled
- quote: |
    LEVER ABLATION @8/16 GPU: fine-scope MG-PCG WINS (default PROMOTED in flow: meanRemovalAll_=false, gates rerun); meanall +5.5%, hoststage +12%
    (GPU-aware halo worth it), Chebyshev 2.6x WORSE (38 vs 12.2 iters — reduction-free loses to
    PCG's convergence), GraphAMG bottom 3-8x worse on GPU.
- rejected: 'all'-scope mean removal as the default; Chebyshev smoother; GraphAMG bottom solve (on GPU)
- why: fine-scope MG-PCG measured fastest; Chebyshev's reduction-free approach loses to PCG's convergence rate; GraphAMG bottom is 3-8x worse on GPU

### Fix: refresh the MG halo before computing the residual, not only before each colour sweep
- area: flow
- source: cpu-fat-rank-optimization.md:14-22
- decided: undated (flow 5d77deb)
- status: settled
- quote: |
    **ROOT CAUSE (lever 1), found by instrumenting, not guessing — flow 5d77deb.** The pressure
    V-cycle's smoother exchanges the halo BEFORE each colour sweep, so on return from the pre-smooth
    the ghosts are ONE COLOUR-UPDATE STALE. The residual (→ restricted coarse rhs) was therefore wrong
    on the whole block-boundary shell... The perturbation scales with
    block SURFACE ⇒ **the V-cycle's convergence rate depended on the decomposition**. Fix = refresh the
    halo before the residual (distributed: exchange overlapped with the interior residual via the new
    `residualCutcellBox`, same interior/shell split the smoother uses; single-rank: periodic wrap copy).
    `PECLET_FLOW_MG_RESFILL=0` restores the old behaviour as an ablation.
- rejected: computing the MG residual from ghosts left stale by the pre-smooth's own halo exchange
- why: "boundary-adjacent cells reported their Gauss–Seidel residual (≈0) instead of the true one, so the coarse grid never saw that error"

### Float MReal operator storage silently breaks A*1=0 at high MG contrast; peer's FCG/S3-indefiniteness fix is refuted for this case
- area: flow
- source: collocated-attractor-campaign.md:56
- decided: 2026-08-31
- status: settled
- quote: |
    **FLOAT-STORAGE ROOT CAUSE 2026-08-31 ...:** the R>=24 order-2-aperture ladder blocker ("high-
    contrast MG degradation", row 55) is ROOT-CAUSED = float MReal operator storage breaks A*1=0 at
    eps_f32; at 3-decade MS contrast the defect ~1e-4 relative on mixed rows shifts the near-null
    vector off the deflated constant -> PCG rebound / FCG floor 2e-6 / Chebyshev cap-burn, ALL drivers
    ... PROOF: -DPECLET_FLOW_MREAL_DOUBLE A/B at 192^3 = clean 1e-8 ...; float path bit-reproduced
    post-refactor. Cross-session: VoF peer (suite-c8) supplied FCG (...) + the indefinite-pivot S3
    model — REFUTED on this case, their dense-probe evidence self-declared contaminated (float-backed
    V-cycle); their VoF rho-ratio-1000 case may independently reproduce (contrast per se).
- rejected: the VoF peer's indefinite-pivot S3 model as the explanation for this case's MG degradation
- why: "their dense-probe evidence self-declared contaminated (float-backed V-cycle)"; float MReal storage A/B (double build clean) is the proven cause

### Fragmentation guard: BFS-isolated pockets are treated as solid for the projection only
- area: flow
- source: flow-ghost-projection.md:81
- decided: 2026-07-16
- status: settled
- quote: |
    the binary
    COUPLED-face graph FRAGMENTS (25/50/83 components at Ng=32/44/56) → per-pocket null vectors →
    BiCGStab breakdown → fields to 1e152. FIXED: host-BFS fragmentation guard in setSolid (pockets
    outside the main component become solid for the projection only).
- rejected: none stated (the unguarded fragmentation caused breakdown)
- why: "per-pocket null vectors → BiCGStab breakdown → fields to 1e152"

### Free-variable fix: pin phi=0 at decoupled cells after the solve
- area: flow
- source: flow-ghost-projection-mpi-plan.md:19
- decided: 2026-07-23
- status: settled
- quote: |
    **KEY BUG found by the np=2 gate (fixed; affects single-rank too):** solid-centered cells + fully-BC_ONLY rows are FREE variables of the binary-openness operator (zero row + zero rhs). The Krylov path left arbitrary decomposition-dependent phi there [...] Fix: pin phi=0 at decoupled cells after the solve (`gp_pin_decoupled` in flow_ibm project()), per the ghost_projection.hpp doc contract. Side effect: staggered gp residual floor 4.3e-8 → 1.4e-13 on separated spheres — the old "compatibility floor" was this pollution leaking through EXPLICIT sliver faces.
- rejected: leaving free variables (solid-centered / BC_ONLY rows) unpinned after the Krylov solve
- why: "the Krylov path left arbitrary decomposition-dependent phi there — invisible to every gp diagnostic, but injected into near-wall fluid u"

### Fresh (newly-uncovered) cells must be seeded with the local wall velocity, not inherit the solid value
- area: flow
- source: sdf-scene-campaign.md:97
- decided: 2026-08-31
- status: settled
- quote: |
    **§7 item 4 (FRESH CELLS) RESOLVED 2026-08-31** flow `1a01769` ... inheriting the solid's value in a
    cell a moving body uncovers costs a **RESOLUTION-INDEPENDENT +2.6..2.9% drag bias** ... Seeding with
    the local wall velocity (`uBc_`, already computed) is now the DEFAULT: bias → −0.04..+0.38%, spurious
    force oscillation 20–50× down ... DECISIVE DIAGNOSTIC: without seeding the oscillation gets WORSE as
    dt is refined — the literature's signature that the source is SPATIAL; with seeding it converges.
- rejected: inheriting the solid's prior value in a freshly-uncovered cell
- why: "a RESOLUTION-INDEPENDENT +2.6..2.9% drag bias"; "without seeding the oscillation gets WORSE as dt is refined"

### GPU binding must let SLURM cgroup-isolate; manual CUDA_VISIBLE_DEVICES remap fights SLURM
- area: flow
- source: channel-dns-isotropic-grid.md:45
- decided: 2026-07-29
- status: settled
- quote: |
    GPU-BINDING GOTCHA: manual CUDA_VISIBLE_DEVICES remap (PECLET_BIND_GPU=1) FOUGHT SLURM → oversubscription
    (N=4 put 3 ranks on GPU0, 4× SLOWER). FIX: `srun --gpus-per-task=1 --gpu-bind=per_task:1` +
    PECLET_BIND_GPU=0 (SLURM cgroup-isolates; driver must NOT remap).
- rejected: PECLET_BIND_GPU=1 manual remap
- why: "manual CUDA_VISIBLE_DEVICES remap ... FOUGHT SLURM → oversubscription ... 4× SLOWER"

### GPU-aware MPI is not the shipped default on Snellius 2024a due to a toolchain conflict
- area: flow
- source: channel-dns-isotropic-grid.md:44
- decided: undated
- status: settled
- quote: |
    **GPU-aware MPI KNOT: Snellius 2023 stack UCX-CUDA is built only for CUDA 12.1.1, but Kokkos 5.1.1 requires
    NVCC≥12.2.0 — mutually exclusive.** GPU-aware DID validate at 12.1.1 ... but you can't build the solver
    there. ... Default shipped = CUDA/12.4.0 + host-staging.
- rejected: building the solver against the GPU-aware-validated CUDA 12.1.1 stack
- why: "you can't build the solver there" (NVCC≥12.2.0 required by Kokkos 5.1.1)

---

### Galilean identity (A−idiag·I)·1=0 is false in general — corrects the plan's inventory
- area: flow
- source: defect-correction-campaign.md:27-28
- decided: 2026-09-01
- status: superseded
- quote: |
    (3) **Galilean
    identity (A-idiag*I)*1=0 is FALSE in general** — fou_operator is conservative, row sum = rho_f*div_h(u^k)
    (per axis dt*(velp-velm), since max(v,0)+min(v,0)=v); holds only for uniform/div-free advecting field
- rejected: the plan's assumption that (A−idiag·I)·1=0 holds generally
- why: "fou_operator is conservative, row sum = rho_f*div_h(u^k)... holds only for uniform/div-free advecting field"

### Geometric const-coeff + masking are the validated defaults; Galerkin/CG is opt-in
- area: flow
- source: suite-distributed-status.md:98-100
- decided: undated (Step 19)
- status: settled
- quote: |
    Geometric const-coeff path + masking remain validated DEFAULTS (galerkin_=false);
    cut-cell+Galerkin+CG+flux-div+no-mask is a self-consistent opt-in.
- rejected: making Galerkin/CG the default
- why: none stated beyond "validated"

### Ghost's rho scalar is not a partial cut-cell transplant — premise correction
- area: flow
- source: ghost-hardening-plan.md:21-25
- decided: 2026-08-17
- status: superseded
- quote: |
    Premise corrections (all measured, don't re-derive):
    - Ghost's one-scalar `rho = min(1, min_f D_f)` is **NOT** a partial transplant of cut-cell's
      D_rescale — for a single-sided closure it is algebraically IDENTICAL to `R = D_rescale/D_axis`
      (ghost divides each face's weights by its own D then scales the row by min D; cut-cell folds
      both into `K = poly_Nc*R`). Frank's and the plan's premise here was wrong.
- rejected: the premise that ghost's rho is only a partial transplant of cut-cell's D_rescale
- why: algebraically it is identical to R = D_rescale/D_axis for a single-sided closure — "Frank's and the plan's premise here was wrong"

### Ghost-plane MASK must be exchanged under motion, not just velocity fields
- area: flow
- source: advective-cutwall-flux-plan.md:75
- decided: 2026-09-02
- status: settled
- quote: |
    **Gate 7 CLOSED 2026-09-02:** np=2 1.45e-7 → 4.1e-16. Mechanism = ghost-plane MASK (ibmSolidMask
    uses the clamping ccSampleExt) deciding which ghost rows get the A0 fill; uBc_ exchange alone
    changed nothing. Fix: exchangeExtRaw(C[c].mask) under hasMotion_ (+ uBc_/uwCell_ exchange).
    Ablation: inner-only or ghost-only fill → 1.4e-3 (both rows classes needed).
- rejected: exchanging only uBc_/velocity without exchanging the mask ("uBc_ exchange alone changed nothing"); inner-only or ghost-only mask fill (both insufficient, 1.4e-3 residual)
- why: the ghost-plane mask, not the velocity field, decides which rows get the A0 wall-velocity fill

---

### Ghost-projection MPI design: gp-row ownership = inner-block cell; BiCGStab stages the iterate on a g=2 block rather than doing a second exchange
- area: flow
- source: flow-ghost-projection-mpi-plan.md:13-16
- decided: 2026-07-23
- status: settled
- quote: |
    gp-row ownership = inner-block cell (buildGpOverlay already iterates exactly the rank's inner cells); all ±2 closure couplings are reads into the exchanged g=2 halo. [...] BiCGStab distributed matvec: the MG block only has g=1 ghosts but the overlay reaches ±2 → stage the iterate on the solver's g=2 block (`gpX2_`), one 2-deep exchange, read the g=1 halo back from the staged copy (no second exchange), `gpApplyDelta` in ghost mode.
- rejected: a second separate exchange to satisfy the ±2 overlay reach
- why: none stated beyond the design itself (avoids a second exchange)

### Gibou-style NS scheme identified as a trap (adopted MAC/staggered for stability, not a collocated precedent)
- area: flow
- source: sdflow-collocated-solver.md:169-174
- decided: 2026-07-05
- status: settled
- quote: |
    keeping ABC does
    NOT block 2nd order — the whole COLLELA SCHOOL (Basilisk embed.h [V-verified collocated approx
    projection], Trebotich-Graves/EBChombo, Johansen-Colella 1998 foundation) reaches 2nd-order curved-wall
    drag WITH an approximate projection. **PRIMARY REC = copy Basilisk embed.h** [...] Gibou path = TRAP
    (a Gibou NS scheme adopted MAC/staggered for stability).
- rejected: the Gibou-path literature precedent for a collocated 2nd-order scheme
- why: "a Gibou NS scheme adopted MAC/staggered for stability"

### GraphAMG re-enabled as porous+drag default after two BC-blind defects fixed
- area: flow
- source: porous-cfddem-cuda-two-bugs.md:27
- decided: 2026-07-06
- status: settled
- quote: |
    **GraphAMG∧domain-BC FIXED** (was gated off): two BC-blind defects in `flow/src/mac_cutcell_mg.hpp` — (a) buildAmg wrapped off-diagonals periodically across ALL boundaries (open Dirichlet outflow face coupled top↔bottom; now boundary-crossing faces on non-periodic axes keep the coefficient diagonal-only); (b) pcgAmg unconditionally mean-projected rhs/z (now gated on removeMean_ = !hasOutflow_). GraphAMG re-enabled as porous+drag default; validated resid 3.9e-11; regression +0.00%.
- rejected: leaving GraphAMG gated off for domain-BC problems
- why: none stated beyond the fix description

### Grid-convergence studies must report dimensionless permeability k* = k/N², not dimensional k
- area: flow
- source: sdflow-regression-suite.md:20-22
- decided: undated
- status: settled
- quote: |
    **Key gotcha:** geometry is self-similar in N (R = r_frac·N), so dimensional permeability k_cells ∝ N²
    (NOT convergence) — must report the dimensionless k* (k/N²) for a real grid-convergence study. Z&H's K is
    already dimensionless. Order is fit as f(N)=f_inf + C·N^-p (grid-search p + linear LS, dependency-free).
- rejected: reporting dimensional k_cells directly as a convergence metric
- why: "geometry is self-similar in N ... so dimensional permeability k_cells ∝ N² (NOT convergence)"

### Grid-dimension convention: MG per-axis coarsening depends on factors of two; always check halvings before proposing a grid
- area: flow
- source: channel-scaling-rebenchmark.md:182-200
- decided: 2026-08-10
- status: settled
- quote: |
    **★★★ THE REAL ROOT CAUSE 2026-08-10 (peclet-examples 9371067): GRID DIMENSIONS' FACTORS OF TWO.**
    MG coarsening rule, read from `flow/src/mac_cutcell_mg.hpp` (NOT guessed):
    - `can(d) = (d%2==0) && (d/2>=2)`, applied **PER AXIS INDEPENDENTLY** → **semi-coarsening is already
      automatic**: the long axis keeps halving after the short ones stop (level dump shows
      `ratio(2,1,1)`). Depth is NOT set by the smallest direction — it is set by **factors of two**.
      **An ODD dimension never coarsens even once.**
    - Hierarchy stops when NO axis can coarsen, or at `nLevels` (MGLEVELS).
    - **MPI ONLY: `evenBlocks(ax)`** — an axis coarsens only if EVERY rank's block origin AND size are
      even on it. So distributed depth is set by the **PER-RANK BLOCK**, not the global grid...
    - **MEASURED, single GPU, 384×128×GNZ, all else identical: GNZ=256 (8 halvings) 5.0 iters/120 ms;
      GNZ=250 (1) 9.8/195 ms; GNZ=255 (0) 16.2/329 ms → ONE ODD NUMBER = 3.2×, no MPI involved.**
    ...
    **ALWAYS check halvings before proposing a grid.**
- rejected: choosing benchmark grid dimensions without checking per-axis halving depth (led to a "WORSE" refine ladder caught before burning GPU hours)
- why: "An ODD dimension never coarsens even once" — measured 3.2x iteration/time penalty from one odd dimension

### Guidance: ghost for resolved/smooth IBM geometry, cutcell aperture for tight-throat porous media
- area: flow
- source: flow-ghost-projection.md:86
- decided: 2026-07-16
- status: settled
- quote: |
    VERDICT: ghost equally
    good on resolved/smooth IBM geometries with fewer iterations; **cutcell remains preferable for
    under-resolved tight-throat porous media**; ghost iterations also rise there (33–42 vs 14).
- rejected: using ghost projection for under-resolved tight-throat porous media
- why: "point-based faces can't throttle sub-cell throats the way apertures do"

### Host-serial-kernel threshold lever kept despite measuring as marginal at the fat-rank size
- area: flow
- source: cpu-fat-rank-optimization.md:43-49
- decided: undated (flow 56bc731)
- status: settled
- quote: |
    **LEVER 2 (serial-below-threshold host kernels) = MARGINAL, kept anyway (flow 56bc731).** ccFor3 +
    the cut-cell RB-GS line sweeps run sequentially below `hostSerialCellCutoff()` (8192 cells,
    `PECLET_FLOW_HOST_SERIAL_CELLS` overrides). Bit-identical; reductions deliberately NOT cut over (FP
    order vs the multi-rank contract). Per-level timer says the win is almost entirely the MG BOTTOM
    level (~24 trivial launches/V-cycle): 64³/rank 0.018→0.007 s per 50 V-cycles ≈ 8% of the V-cycle;
    128³/rank ~1.5%; **256³/rank (the fat-rank size) ~0.2% = noise.** The plan's 15–20% estimate did
    NOT survive measurement. A bigger cutoff back-fires (131072: 64³ projection 16.6→20.6 ms).
- rejected: cutting reductions over to serial-below-threshold execution; a larger serial-cutoff (131072)
- why: reductions kept parallel to preserve "FP order vs the multi-rank contract"; a bigger cutoff measured worse (16.6→20.6 ms)

### How to apply: staggered recommended for accuracy-critical drag/permeability; collocated for structural wins, at the cost of first order at curved walls
- area: flow
- source: sdflow-collocated-solver.md:202-207
- decided: undated
- status: settled
- quote: |
    **How to apply:** recommend staggered when permeability/drag accuracy is the goal (2nd order, lands on Z&H
    at modest N); recommend collocated for its structural wins (cell-centered storage, easy coupling to
    cell-centered scalars/physics) — but it is FIRST-ORDER at curved immersed walls, so it needs finer grids
    there (or the embed-style fix).
- rejected: none stated
- why: none stated beyond the accuracy/structure tradeoff

---

### IBM overlay needs no separate scaling change — linear in the base stencil
- area: flow
- source: sdflow-dt-divided-convention.md:24-26
- decided: 2026-06
- status: settled
- quote: |
    The IBM overlay
    (`ibm_modify_stencil_k`) is LINEAR in the base stencil, so scaling the base by 1/dt scales the whole
    modified row + inhom automatically — no IBM-side change.
- rejected: none stated
- why: linearity of the overlay in the base stencil

---

### IBM velocity-MG must NEVER un-scale the residual by 1/D_rescale
- area: flow
- source: velocity-mg-design.md:24-35
- decided: undated
- status: settled
- quote: |
    ## IBM-path correctness fix — the DECISION (so the wrong fix never resurfaces)
    The IBM (packed-object) **diffusion** vmg with the geometry-blind `setDiffusionCoarse` const-coeff coarse
    has a +2–4% Z&H drag bias at a fixed cycle count. The fix is NOT, and must never become, "un-scale the
    residual by 1/D_rescale". **D_rescale** (`mac_ibm.cuh:105`) is a `min|D|` cut-face factor that →0 for thin
    slivers; it's a pure left row-scale of A and b → exactly RB-GS-invariant. Dividing the restricted residual
    by it AMPLIFIES the near-solid rows where D→0. `mac_ibm.cuh:18` itself says the IBM op is row-based,
    non-conservative across the wall, "NEVER multigridded; D_rescale is GS-invariant but not MG-invariant."

    **Why un-scaling is unnecessary, not just dangerous:** the correction-scheme V-cycle already restricts the
    TRUE residual `b' − A_f x` (level-0 op = the IBM `As_[c]` via `setDiffusionFine`), so the fixed point is the
    exact sharp solution regardless of the coarse op — `r=0 ⇒ correction=0`. The coarse op only sets the RATE.
    So leave the residual scaled; fix the coarse op and the transfers instead.
- rejected: un-scaling the restricted residual by 1/D_rescale to fix the +2-4% Z&H drag bias
- why: "Dividing the restricted residual by it AMPLIFIES the near-solid rows where D→0"; D_rescale is "GS-invariant but not MG-invariant"; the correction-scheme V-cycle already uses the true residual so the coarse op only affects convergence rate, not correctness

### If a pressure method clearly wins at scale, make it the default
- area: flow
- source: parallel-scaling-study.md:11-17
- decided: 2026-08-07
- status: settled
- quote: |
    **The study (user-approved plan 2026-08-07):** ... User decisions: BOTH CaNS and OpenFOAM as references
    ("close to SOTA, much better parallel than OpenFOAM"); 32 GPUs max; keep runs short (budget);
    if a pressure method clearly wins at scale, MAKE IT THE DEFAULT; workstation study FIRST and its
    results reported (workstation-vs-Snellius for small systems).
- rejected: none stated
- why: none stated (user directive)

### Incremental (rotational) pressure now default ON in C++ DistributedNS, matching the Python binding
- area: flow
- source: sdflow-dt-divided-convention.md:40-44
- decided: 2026-06
- status: settled
- quote: |
    (1) `incremental_` rotational pressure is now **default ON** in
    C++ `DistributedNS` (matches the sdflow Python binding, which already defaulted on); the cell-for-cell
    classical-Chorin ctests + the `n_pois=0` (no-projection) ctests opt out with
    `set_incremental_pressure(false)`
- rejected: classical (non-rotational) pressure as the C++ default
- why: to match the existing Python binding default

### Incremental-rotational pressure default ON in sdflow, OFF in DistributedNS
- area: flow
- source: suite-distributed-status.md:325-332
- decided: undated
- status: settled
- quote: |
    **Default OFF in DistributedNS**
    (69 Chorin cell-for-cell tests byte-unchanged), **default ON in the sdflow module**. Validated: steady
    velocity unchanged; **pressure vs pnm_backend 2.36%→0.42% (5.6× closer)**; and **28.6% FASTER**
    (smaller correction → fewer pressure-PCG iters).
- rejected: none stated
- why: keeps DistributedNS's existing cell-for-cell tests byte-unchanged while giving sdflow closer parity to pnm_backend and faster convergence

### Instability fix: a wall-banded rotational-term blend, not the full rotational update everywhere
- area: flow
- source: collocated-attractor-campaign.md:14
- decided: 2026-08-21
- status: settled
- quote: |
    Fixed by Frank's **wall-banded blend** `set_rotational_wall_weight(0.5)`: P += (ρ/dt + w·μ)φ −
    (1−w)μ·div(u*) at solid-adjacent cells only — stable + 11-digit convergence at dt=60/600/**1e20**.
- rejected: the unblended full rotational update on the cell-centered approximate projection (unstable, PM-II instability)
- why: "stable + 11-digit convergence at dt=60/600/1e20"

### Interstitial vs superficial drag normalization: our K is interstitial (Zick-Homsy); literature (vdH/Tenneti/van Wachem) reports superficial F_D=(1-phi)K, not "friction"
- area: flow
- source: ibm-accuracy-sphere-validation.md:45-50
- decided: undated
- status: superseded
- quote: |
    **Convention (DEFINITIVE — see RECENT PAPERS block below):** our `K` (=Zick&Homsy) is **INTERSTITIAL**-
    referenced; the literature (vdH/Tenneti/**van Wachem**) reports the **SUPERFICIAL total drag F̄_D=(1−φ)·K**
    (NOT friction — earlier "friction" label was wrong; the number (1−φ)K was right). Both →1 dilute so the
    dilute limit can't tell them apart — the trap.
- rejected: the earlier "friction" label for (1-phi)K
- why: the dilute limit (both -> 1) hides the convention difference; the earlier label was simply wrong even though the number was right

### Invariant: the ORB must never split the wall-normal axis (y) in wall-bounded flow
- area: flow
- source: channel-scaling-rebenchmark.md:85-88
- decided: undated
- status: settled
- quote: |
    - **The ORB must never split wall-normal y** (an internal y-boundary decouples the halves at the
      centreline — validated bug; the driver hard-aborts). Weak scaling grows GNX only, so the box
      gets more elongated and ORB carves x/z first; y stayed whole to np≈32 on the production grid.
      **32 GPUs is therefore the natural ceiling for this case.**
- rejected: allowing the ORB to split the wall-normal axis
- why: "an internal y-boundary decouples the halves at the centreline — validated bug"

### Keep the staircase velocity-MG despite modest current efficiency win — it is the right operator for future AMR near contact points
- area: flow
- source: velocity-mg-design.md:113-116
- decided: undated
- status: settled
- quote: |
    **Why conserved despite a modest current efficiency win** (RB-GS converges in O(pore-cells) sweeps; pressure
    solve dominates the step at high res): it is the natural coarse operator for a future **AMR with extreme
    refinement near contact points**, where the velocity solve becomes genuinely stiff/multiscale and an
    O(1)-V-cycle exact, unconditionally-stable solver pays off. Keep intact.
- rejected: removing the staircase velocity-MG for lack of current efficiency win
- why: "the natural coarse operator for a future AMR with extreme refinement near contact points"

### Lattice-plane trap: an SDF exactly 0 at a staggered point is invisible to both the fluid mask and the ghost detector
- area: flow
- source: sdf-scene-campaign.md:150
- decided: 2026-09-02
- status: settled
- quote: |
    **Lattice-plane trap ROOT-CAUSED (2026-09-02, §7 item 12):** sdf EXACTLY 0 at a staggered point is fluid
    to `ibmSolidMask` (strict <0) and not a ghost in `ibmFillEntry` (strict <0) → the wall has no row →
    inert. Detector `moving_instance_degenerate_points()` ... First detector version used face apertures —
    WRONG signal (plane cutting parallel faces leaves apertures 0/1); the gate caught it.
- rejected: face-aperture-based detector for the degenerate lattice-plane condition
- why: "plane cutting parallel faces leaves apertures 0/1" — the wrong signal

### Level-0 BC hook must use fold=0 (reflection) for the unfolded stencil
- area: flow
- source: momentum-solve-residual-stop.md:24
- decided: undated
- status: settled
- quote: |
    (2) Level-0 BC hook must use fold=0 (reflection) for the unfolded stencil; fold=1
    diverges.
- rejected: fold=1
- why: "fold=1 diverges"

### M2 chosen as plain Richardson, not BiCGStab
- area: flow
- source: defect-correction-campaign.md:31
- decided: 2026-09-01
- status: settled
- quote: |
    M2 = plain Richardson (not BiCGStab): 16 vs 48 B/cell, no breakdown mode.
- rejected: BiCGStab for M2
- why: "16 vs 48 B/cell, no breakdown mode"

### MG telescoping ships off by default, byte-identical when off
- area: flow
- source: mg-decomposition-alignment.md:79
- decided: 2026-09-02
- status: settled
- quote: |
    **2026-09-02 — telescoping IMPLEMENTED and merged to main** ... `set_pressure_telescope(True)` /
    `PECLET_FLOW_TELESCOPE=1`, off by default, byte-identical off.
- rejected: none stated
- why: none stated

---

### MG-PCG stalls on ρ- and eps/drag-scaled coefficient operators; Chebyshev is the default driver for those paths
- area: flow
- source: multiphysics-framework-plan.md:391
- decided: undated (P5 section)
- status: settled
- quote: |
    **CRITICAL FINDING: MG-PCG STALLS on ρ-scaled coefficient operators (5000 its stuck; openness-tuned
    transfer pair loses CG's SPD structure) — Chebyshev converges in ~20 and is the varRho DEFAULT
    driver** (bounds re-estimated per rebuild); MG-transfer-symmetry fix = follow-up.
- rejected: MG-PCG as the default driver for variable-density (and, per line 379/382, porous+drag) coefficient operators
- why: "5000 its stuck; openness-tuned transfer pair loses CG's SPD structure"

### MG-PCG's relative stopping test never fires on a near-quiescent field; a fixed-iteration cap is the workaround, not a proper fix
- area: flow
- source: flow-thermal-convection-validated.md:20
- decided: undated
- status: settled
- quote: |
    **Two flow pressure-driver pitfalls** (logged in peclet-examples ISSUES.md, open in flow):
    1. MG-PCG's relative stopping test never fires on a near-quiescent field (velocities ~1e-5, e.g.
       near RB onset): runs to max_iter at ANY rtol. Workaround: cap it —
       `set_pressure_pcg(True, 12, 1e-6)` acts as a fixed-work MG solve (div ~1e-12). Proper fix would
       be an absolute/RHS-scaled floor in the criterion.
- rejected: relying on the relative (rtol) stopping criterion alone near a quiescent field
- why: "runs to max_iter at ANY rtol" — the relative test cannot fire when velocities are ~1e-5

### MPI-optional single-source build: default is single-rank with no MPI linked
- area: flow
- source: suite-distributed-status.md:332-345
- decided: undated (Phase 2)
- status: settled
- quote: |
    cfd builds `sdflow` in BOTH modes from one block — **default = single-rank, NO MPI linked**
    (ldd: no libmpi), `-DCFD_BUILD_MPI=ON` = MPI multi-rank + `*_mpi` tests.
- rejected: none stated
- why: none stated

### Marching-squares (order-2) apertures are now the shipped default in both flow and AMR
- area: flow
- source: collocated-attractor-campaign.md:56
- decided: 2026-08-26
- status: settled
- quote: |
    **APERTURE ORDER-2 DEFAULT SHIPPED 2026-08-26 (flow 2b3a6ce, core + umbrella pushed):**
    marching-squares apertures are the DEFAULT in flow (trilinear samples) AND AMR (analytic samples);
    PECLET_FLOW_APERTURE_ORDER=1 reverts. TWO hardening lessons baked in: CENTER GATE (ungated MS opens
    masked-DOF staggered faces -> uncorrectable ~1.6e-4 div floor under plain RB-GS...) and floor 1e-3.
- rejected: order-1 (single-sample) apertures as default; an ungated marching-squares aperture (opens masked-DOF staggered faces)
- why: order-2 "recovers 90%/~100% of the exact-aperture bias at R=8/12"; ungated MS causes "uncorrectable ~1.6e-4 div floor under plain RB-GS"

---

### Masking must exclude BOTH cut cells and solid cells, not cut cells alone
- area: flow
- source: velocity-mg-design.md:64-75
- decided: 2026-06-16
- status: settled
- quote: |
    **Why each exclusion matters (measured, SC sphere, `verify_velocity_mg_volfrac_zh_sdflow.py`):**
    - residual scaled-but-not-unscaled + plain transfers + const coarse: +bias, NaN at dt≥200.
    - volfrac op alone: converges to RB-GS but SLOWER than const, still NaN at dt≥200.
    - zero residual at CUT cells only: helps rate, still NaN at dt≥200.
    - zero residual + mask prolong at CUT cells: better rate, still NaN at dt≥200 (the **solid** rows: fine 1+6β
      live during the cycle vs coarse identity θ<ε → factor-(1+6β) mismatch → overshoot at large β).
    - **zero residual + mask prolong at CUT *and* SOLID cells (clean-fluid mask):** dt=60 **0.000%** (beats const
      0.06%), **dt=200 0.000% and STABLE where const NaNs** (2× the stable steady-state dt), converged not
      under-resolved. dt≥400 (β≥40) still diverges — the practical ceiling.
- rejected: masking cut cells only (without also masking solid cells)
- why: "the solid rows: fine 1+6β live during the cycle vs coarse identity θ<ε → factor-(1+6β) mismatch → overshoot at large β"

### Method verdict: WY-split PLIC (B) chosen; CICSAM (A) rejected; CLSVOF (D) dropped
- area: flow
- source: vof-campaign.md:89-92
- decided: 2026-08-30
- status: settled
- quote: |
    - Method verdict: **B builds** (WY split PLIC + MYC + SZ/Lehmann-Gekle inversion + HF cascade
      + PV paraboloid fallback + balanced-force CSF, momentum-consistent from day one); **C = band
      RDF folded into B** for SDF contact angle (ghost-fraction fill, n_wall=∇sdf, θ rotation);
      **A (CICSAM) rejected** (MTHINC optional fast mode later); **D (CLSVOF) dropped**.
- rejected: CICSAM (A); CLSVOF (D)
- why: none stated beyond the verdict itself

### Mixed ghost widths require CutcellMG::parityOg to correct red-black colour parity
- area: flow
- source: comm-scaling-plan.md:33
- decided: undated
- status: settled
- quote: |
    **KEY TRAP (cost a bug-catch): mixed ghost widths swap red-black colours** — parity uses og+local
    index, so a g=2 level's colours flip vs the g=1 reference (3 axes → parity flips). Fix =
    `CutcellMG::parityOg` (og − g + 1 per axis); `Level::og` itself stays the true global origin
    (buildAmg needs it).
- rejected: none stated
- why: "a g=2 level's colours flip vs the g=1 reference"

---

### Mode 10 (open-centroid quadrature) is dead — worse on Z&H and diverges on RCP slivers
- area: flow
- source: flow-ghost-projection.md:119
- decided: 2026-07-18
- status: settled
- quote: |
    Mode 10 (open-centroid quadrature + good force) = DEAD:
    worse on Z&H, DIVERGES on RCP slivers (mode-3a non-telescoping row-sum runaway; telescoping
    force does NOT cure it) — constraint quadrature is definitively not the lever.
- rejected: mode 10 open-centroid quadrature constraint
- why: "worse on Z&H, DIVERGES on RCP slivers ... telescoping force does NOT cure it"

### Mode 4 (fully-FV via defect correction) implemented and is a negative milestone — not 2nd order
- area: flow
- source: sdflow-collocated-solver.md:133-150
- decided: 2026-07-05
- status: settled
- quote: |
    **RESULT: stable, converges to an ω-independent fixed point, but NOT 2nd-order** — Z&H +0.81/+0.99/
    +0.93% at N=32/48/64 (non-convergent) vs mode0 +1.00/+0.68/+0.60. **ROOT CAUSE (documented in doc
    §"Implementation of the fully-FV route"): only the WALL flux got centroid placement; the o_f open-FACE
    fluxes in L_FV still use the face-CENTRE two-point gradient = the SAME O(h) sub-cell placement error**
- rejected: mode 4 as shipped (face-centre flux placement retained on the 6 axis faces)
- why: "only the WALL flux got centroid placement; the o_f open-FACE fluxes... still use the SAME O(h) sub-cell placement error"

### Mode-10 quadrature, Seo-Mittal pressure-only split, and ghost-as-production are all dead ends (ghost part superseded 2026-08-25: AUTO collocated default = ghost)
- area: flow
- source: collocated-second-order-verdict.md:40-41
- decided: undated
- status: settled
- quote: |
    Also dead: mode 10 quadrature (breaks D/G adjointness — conservation is the binding
    constraint), Seo–Mittal pressure-only split, ghost as production.
- rejected: mode 10 quadrature; Seo-Mittal pressure-only split; ghost scheme as the production path
- why: mode 10 quadrature breaks D/G adjointness (conservation is the binding constraint)
- conflict: scope annotation 2026-10-08 — the "ghost as production" verdict rests on the 2026-08-18 A/B that made gauge-exact the collocated default; five days later the collocated-attractor campaign made ghost the AUTO default in both flow and AMR (flow `c672014`, core `7472306`). See "Collocated AUTO default = ghost projection (2026-08-25), superseding 'ghost as production is a dead end'". Mode 10 and the Seo–Mittal split stay dead.

---

### Momentum solve uses the divided (1/dt-scaled) convention, replacing the dt-multiplied form
- area: flow
- source: sdflow-dt-divided-convention.md:10-16
- decided: 2026-06 (June 2026)
- status: settled
- quote: |
    In cfd-gpu's **sdflow** (`dns::DistributedNS`), the implicit momentum/diffusion equation is scaled by
    **1/dt** ("divided convention"): the operator is `idt*I - nu*Lap (+ FOU advection)` with diagonal
    `Ac = idt + 6*beta`, `beta = nu`, `idt = 1/dt`; the RHS time term carries `idt` [...] This replaced the
    old dt-multiplied form `I - nu*dt*Lap`, `b = u^n + dt*f`. Same converged solution [...] but well-conditioned
    as **dt→∞ / steady state** — the change the user asked for (June 2026)
- rejected: the dt-multiplied form `I - nu*dt*Lap`
- why: "at large dt the multiplied form's I and u^n terms become negligible vs the huge dt-scaled terms (float precision loss)"

### Momentum tolerance-stop: adaptive tolerance instead of a fixed sweep cap
- area: flow
- source: parallel-scaling-study.md:74-77
- decided: 2026-08-08
- status: settled
- quote: |
    (1) momentum TOLERANCE STOP `set_velocity_solver_params(iters, rtol, min_iters)` — fused max-increment
    reduce on the black sweep, rank-uniform MPI stop; rtol=0 default = legacy byte-identical; TGV exits at
    4 sweeps/component vs 20 (user floated "cap 5" — rejected: silently under-converges stiff regimes,
    tolerance adapts instead).
- rejected: a fixed sweep cap of 5 (user's own suggestion)
- why: a fixed low cap silently under-converges stiff regimes; an adaptive tolerance is used instead

### Momentum-advection kernels must use the actual wall velocity field, not maskVelocity's solid zeros
- area: flow
- source: advective-cutwall-flux-plan.md:15
- decided: 2026-09-02 (A0)
- status: settled
- quote: |
    **What A0 was:** the momentum-advection kernels (`sadv::`, geometry-blind) read `maskVelocity`'s
    solid ZEROS; zero is the wall velocity only for a STATIC wall. A0 feeds them scratch views holding
    the rigid-body `u_wall` (reuses `uBc_`), explicit + implicit paths both.
- rejected: reading maskVelocity's solid-zero convention as the wall velocity for a moving wall
- why: "zero is the wall velocity only for a STATIC wall"

### Multiphysics assembly is runtime-dispatched flags on existing kernels, not a Solver<Grid,Props> template
- area: flow
- source: multiphysics-framework-plan.md:403
- decided: undated
- status: settled
- quote: |
    Core design verdicts (argued in the doc):
    - **Runtime-dispatched assembly, NO `Solver<Grid,Props>` template**: hot loops (RB-GS, CutcellMG)
      already run on stored coefficient fields; rho/mu enter only assembly kernels (`ibmBuildDiffusion`
      cut_cell_ibm.hpp:215, buildRhs, pressure update). `varProps_` flag selects sibling `*Var` kernels;
      **existing validated kernels never edited** (bit-exactness is structural). Pressure Poisson is
      already variable-coefficient in openness => variable density = `openness/rho_face` on the same
      CutcellMG rails.
- rejected: a templated Solver<Grid,Props> design
- why: "existing validated kernels never edited (bit-exactness is structural)"

### Must re-mask solid velocity after grad(phi) correction
- area: flow
- source: cuda-kokkos-migration.md:354-355
- decided: undated
- status: settled
- quote: |
    (b) MUST re-mask solid velocity after the grad(phi) correction
    (CUDA apply_mask/mask_k) or decoupled solid velocity accumulates -> blow-up.
- rejected: skipping the re-mask
- why: "decoupled solid velocity accumulates -> blow-up"

### Non-incremental Chorin projection gives wrong steady Z&H drag — incremental-rotational required
- area: flow
- source: embed-port-progress.md:21-22
- decided: undated
- status: settled
- quote: |
    - Z&H drag steady state is dt-independent BUT slow to converge (incremental-rotational pressure accumulation, ~1000-3000 steps; NOT accelerated by larger dt). Non-incremental Chorin gives WRONG steady drag (−40%, splitting-error). Robust protocol: dt=400 + warmstart, run past min_steps floor until |dK| over 200 steps < 5e-5. The warm-detector protocol fires on false plateaus — don't use.
- rejected: non-incremental Chorin projection (−40% error, splitting-error); the warm-detector convergence protocol
- why: Chorin gives "WRONG steady drag (−40%, splitting-error)"; the warm-detector "fires on false plateaus"

### Old "inter-node reduction tax" diagnosis for the channel 8-GPU scaling drop is superseded
- area: flow
- source: channel-scaling-rebenchmark.md:59-61, 137-139
- decided: 2026-08-10/11
- status: superseded
- quote: |
    The published page (2026-08-02) reports 46 M cells/GPU, 1/2/4/8 GPUs =
    **1369/1300/1713/2942 ms/step = 100/105/80/47 % weak efficiency** (33/70/106/124 Mcell/s) and
    attributes the 8-GPU drop to "the inter-node pressure-solve reduction tax". **That diagnosis is
    now believed wrong/stale** — see below.
    ...
    **COMMUNICATION IS NOT THE BOTTLENECK — the old page's "inter-node reduction tax" is dead.**
    Pressure allreduce = 0/1/3/9/14/16 ms of a 2.6–2.8 s step (0.3–0.6 %); 2.3–2.4 % with CFR. Step is
    89–95 % `projection`, and projection tracks the iteration count exactly.
- rejected: "the inter-node pressure-solve reduction tax" as the explanation for weak-scaling loss
- why: measured pressure allreduce time is only 0.3-0.6% of the step; the loss tracks iteration count instead

### Old grid-convergence table retired; Galerkin=True / set_pressure_pcg not for production
- area: flow
- source: suite-distributed-status.md:311-316
- decided: undated (MG Phase 4)
- status: superseded
- quote: |
    **This re-frames my earlier "Galerkin pressure buggy" saga** (the old
    `grid_convergence_sdflow_vs_pnm.py` k/N² 5.700→5.603→5.586→5.33 table): sdflow side used the buggy
    `galerkin=True`; pnm side was MIS-CONFIGURED (time-marched w/ default outer-iters, not pnm's SIMPLE
    800-outer steady solve). BOTH halves broken → retired; Z&H single-sphere supersedes it. (NOT Brinkman —
    that correction still stands, never active.) **OPEN bug → backlog item 7: fix or remove sdflow's
    Galerkin-MG pressure path; until then don't use `galerkin=True`/`set_pressure_pcg` for production.**
- rejected: the old grid_convergence_sdflow_vs_pnm.py comparison table/methodology
- why: both sides of that comparison were misconfigured; Galerkin-MG pressure path has an open bug

### Old single-GPU CFDSolver reference retired; pnm_backend is pore-network extraction only
- area: flow
- source: sdflow-dt-divided-convention.md:29-38
- decided: 2026-06
- status: settled
- quote: |
    **RETIREMENT (June 2026):** the old single-GPU `CFDSolver` reference (cfd_solver*.cu/.cuh) is **deleted**
    (restore tag `pnm_backend-reference`); sdflow was validated bit-identical to it + Zick–Homsy first. [...]
    The **`pnm_backend` Python module is now pore-network extraction ONLY** (SDFReader / extract_pores /
    segment_volume / extract_topology_gpu, in bindings.cpp + pore_extraction.cu) — it no longer has a CFD solver.
- rejected: keeping the CFDSolver single-GPU reference implementation; pnm_backend carrying a CFD solver
- why: "sdflow was validated bit-identical to it + Zick–Homsy first"

### Only upwind/dissipative advection schemes exist — no central/energy-conserving option
- area: flow
- source: channel-dns-isotropic-grid.md:15
- decided: undated
- status: settled
- quote: |
    Only advection schemes are **SOU (scheme 0) and Koren-TVD (1) — both upwind/dissipative. NO
    central/energy-conserving option** (`staggered_advection.hpp`). This is THE scientific risk:
    over-dissipation may relaminarize Re_tau=180 or flatten spectra. Must be measured empirically, not assumed.
- rejected: central/energy-conserving advection scheme (does not exist)
- why: "none stated" (a limitation, not a chosen rejection)

### Owner-boundary attribution fix: remove shared-cell pressure from both sides of cross-owner faces
- area: flow
- source: sdf-scene-campaign.md:82
- decided: 2026-08-31
- status: superseded in part 2026-12-24 by "Per-body reaction force: the pressure is handed over at every change of owner, wall points included" (wall faces are no longer skipped)
- quote: |
    **§7 item 10 (OWNER-BOUNDARY ATTRIBUTION) RESOLVED 2026-08-31** flow `1d95260` (v4): per-body
    reaction attribution carried the pressure flux through the owner partition's mid-surfaces — ZERO in
    the total (pairwise), zero for one instance, cancelling for symmetric arrays, and worth a FACTOR
    2.2 on the drag of a sphere in a closed tank ... Fix: remove the shared-cell π from both sides of
    every cross-owner fluid-fluid staggered face (+s convention = visited once = MPI-clean); wall faces
    skipped (their remainder IS the wall pressure force).
- rejected: leaving the shared-cell pressure flux attributed through owner mid-surfaces
- why: "worth a FACTOR 2.2 on the drag of a sphere in a closed tank ... and −44% on a Jeffery orbit period"

### P1 passed: double-diagonal fallback retired as measurably worse, not merely unnecessary
- area: flow
- source: defect-correction-campaign.md:33-38
- decided: 2026-09-01
- status: settled
- quote: |
    **P1 RESULT:** RCP bed rtol 1e-8 cap 300: float 24/33/CAPPED vs exact 14/14/28 == full double, div
    9.51e-12 vs float 4.51e-06. [...] **KEY: exact vs DIAGRESUM agree on iters but separate 65x on
    divergence** -> the double-diagonal converges to the FLOAT-FACE operator, exact to the true one
    => fallback RETIRED as measurably worse, not merely unnecessary.
- rejected: the double-diagonal fallback (converges to the float-face operator, not the true one)
- why: "the double-diagonal converges to the FLOAT-FACE operator, exact to the true one"
- conflict: vof-campaign.md's "USER PROPOSAL 2026-09-01 — DEFECT CORRECTION" (which this note explicitly supersedes)

### PCG selector fixed; Chebyshev stays varRho/porous default (S0/S1 outcome)
- area: flow
- source: vof-campaign.md:172-201
- decided: 2026-08-30
- status: settled
- quote: |
    Working spelling: `set_pressure_chebyshev(False,…)`.
      With PCG genuinely selected the stall reproduces at **CONSTANT density on 3-D wall-bounded
      grids** (200/200, div 1.2e-5 at nz≥8; Chebyshev 13-14) and NEVER on periodic+IBM at any ratio
      — present since the 2026-07-06 build [...] **So S3/S4 are PARKED** (no measurement shows a
      coefficient-coarsening failure: periodic handles 1e4 at parity with ρ≡1). [...]
      Two modes FCG does NOT cure (for WO-H): (a) gravity-driven hydrostatic column [...]
      (b) small ρ₀/ρ_f next to a prescribed-velocity face at ratio ≥1e2. **So Chebyshev stays the
      varRho default** (only driver healthy in all four regimes) and S2's 3× keeps its value.
- rejected: PCG as the varRho/porous default driver
- why: "only driver healthy in all four regimes"

### Pairing lesson: stability needs (G,D) structural match, accuracy needs closure-value consistency — only the ghost architecture has both
- area: flow
- source: collocated-attractor-campaign.md:35
- decided: 2026-08-23
- status: settled
- quote: |
    Adjoint family O(h) (3 rungs); Design A order 1.3; Design B (star) SPD-but-scheme-unstable
    => PAIRING LESSON (stability = (G,D) structural match; accuracy = closure-value consistency; ghost
    architecture = only scheme with both; doc/fluid_only_constraint_plan.md). B+ gates: sym(A_ghost)
    INDEFINITE (dead); star base λmax == binary surrogate (no quick precond win).
- rejected: Design B (star) — "SPD-but-scheme-unstable"; B+ gates ("dead")
- why: "stability = (G,D) structural match; accuracy = closure-value consistency; ghost architecture = only scheme with both"

### Part II phase-change architecture: Robin IHTR, PLIC plane-shift regression, transported-φ CLSVOF stays dead
- area: flow
- source: vof-campaign.md:115-125
- decided: 2026-08-30
- status: settled
- quote: |
    ṁ from pure-cell weighted 5³ one-sided gradients on band-RDF normals; IHTR Robin (not
      hard T_sat — spurious-wave trap, Bureš-Sato); WY advects with band-extended div-free
      liquid velocity; interface regression by PLIC plane shift + clip-and-redistribute (NEVER
      volume-source-in-C — Hardt-Wondra wisp trap); div source shifted into pure GAS cells in
      the Poisson RHS; ρcpT advected with the same geometric fluxes; conjugate solid heat via
      cut-cell SDF diffusion. [...] Confirmed: transported-φ CLSVOF stays dead;
      band RDF sufficient (whole Basilisk/PARIS/NGA phase-change ecosystem is geometric VoF).
- rejected: hard T_sat interface condition; volume-source-in-C interface regression; transported-φ CLSVOF
- why: "spurious-wave trap, Bureš-Sato" (hard T_sat); "Hardt-Wondra wisp trap" (volume-source-in-C)

### Part III bubbly-flow container reuses V0–V4 kernels; Dodd–Ferrante FFT not needed
- area: flow
- source: vof-campaign.md:107-114
- decided: 2026-08-30
- status: settled
- quote: |
    In peclet: blocks = third
      container over the SAME V0–V4 kernels; rungs W0–W5 in plan §10 (W2 gate: TBFsolver's own
      `channel_18` case as cross-code validation; W5 = resolved↔unresolved switching with
      dem/coupling — flagship). TBFsolver's Dodd–Ferrante constant-coeff FFT NOT needed (varRho
      MG projection is stronger).
- rejected: Dodd–Ferrante constant-coefficient FFT pressure solve
- why: "varRho MG projection is stronger"

### Per-kernel space.fence() removed — default-exec-space kernels are stream-ordered
- area: flow
- source: cuda-kokkos-migration.md:534-539
- decided: 2026-06-20
- status: settled
- quote: |
    - FENCE OPTIMISATION (commit 6f6ec32): dropped all 64 redundant per-kernel space.fence() from the cfd Kokkos
      operator headers (default-exec-space kernels are stream-ordered; only host reads -- deep_copy(host)/
      parallel_reduce -- need sync, and those are inherently blocking). BIT-IDENTICAL (full verify suite + RingBed
      + OpenMP + 15 MPI tests all unchanged). HUGE perf win: the velocity RB-GS alone fired ~1e4 host-blocking
      fences/step. => Kokkos sdflow is now FASTER than the hand-tuned CUDA at production res.
- rejected: per-kernel fence() calls
- why: "default-exec-space kernels are stream-ordered; only host reads ... need sync"

### Phase B/C explicitly must not touch GP_THETA_MIN, the sliver branch, or the preconditioner scaling
- area: flow
- source: ghost-hardening-plan.md:60-64
- decided: 2026-08-17
- status: settled
- quote: |
    Phase B re-scoped: B0 = compatibility projector (project on the measured left null vector, not
    the constants) — the only genuine structural gap left; B1 conditioning-driven order reduction
    (τ≈1e-2 on D_f, counter-gated); B2 store ρ·w not w; B3 optional two-sided sandwich flux
    closure. DO NOT touch GP_THETA_MIN, the sliver branch, or the preconditioner scaling.
- rejected: touching GP_THETA_MIN, the sliver branch, or the preconditioner scaling in phases B/C
- why: these were already investigated and ruled out/confirmed fine (see H1-refuted and preconditioner findings above)

### Plain incompressible continuity with ε only in drag is the WRONG constraint for a porous bed; volume-averaged (Model-A) continuity is required
- area: flow
- source: multiphysics-framework-plan.md:379
- decided: 2026-07-05
- status: superseded
- quote: |
    VOLUME-AVERAGED (POROUS) CONTINUITY IMPLEMENTED (2026-07-05, ...) — was the plan's explicitly-
    DEFERRED "Model-A continuity". User (CFD-DEM expert) correctly caught that the coupling solved
    PLAIN incompressible NS (div(open*u)=0, open = cut-cell WALL openness from the SDF, NOT the
    particle porosity) with eps only in the drag — so reporting div(u)->0 as "converged" enforced the
    WRONG constraint (for a bed div(eps u) = -d(eps)/dt != 0). FIX in flow: `set_porous_continuity(True)`
    — divergOpenEps (eps-weighted divergence div(open*eps_f*u)) ...
- rejected: treating div(open*u)=0 (plain incompressible NS with eps only in drag) as the converged/correct constraint for a porous bed
- why: "for a bed div(eps u) = -d(eps)/dt != 0" — the plain constraint is physically wrong for a porous medium
- conflict: this is itself later refined/superseded by the semi-implicit-drag pressure correction (multiphysics-framework-plan.md:381, below).

### Porous pressure correction must use drag-consistent relaxation (SIMPLE/PISO-with-implicit-drag), not a drag-free coefficient
- area: flow
- source: multiphysics-framework-plan.md:381
- decided: 2026-07-05
- status: settled
- quote: |
    SEMI-IMPLICIT-DRAG PRESSURE CORRECTION (2026-07-05, flow `07ea855`, umbrella `1e219c8`): USER
    (expert) identified the ROOT of the high-Re porous divergence: the pressure-correction coefficient
    was open*eps (drag-free), INCONSISTENT with the drag-loaded momentum diagonal A_P=idt+beta ->
    corrector over-shoots predictor -> diverges where drag is stiff. FIX = the standard SIMPLE/PISO-
    with-implicit-drag (OpenFOAM rAU=1/A_p, MFIX): drag-relaxation w_f=idt/(idt+beta_f)...
- rejected: the drag-free pressure-correction coefficient (open*eps) used against a drag-loaded momentum diagonal
- why: "corrector over-shoots predictor -> diverges where drag is stiff"
- conflict: refines/partially supersedes multiphysics-framework-plan.md:379 (the earlier porous-continuity fix) for the high-Re stiff-drag regime.

### Porous projection must run even with no immersed solid — flow now throws, CfdDem auto-installs set_pressure_geometry
- area: flow
- source: porous-cfddem-cuda-two-bugs.md:62
- decided: 2026-07-10
- status: settled
- quote: |
    **THE REAL BUG — FOUND & FIXED (flow `0e19de4`, coupling `78353b3`)**: the porous projection lives ENTIRELY inside `project()`, and step() has `if (cutcellPressure_) project();` — a porous **domain-BC-only box** (no set_solid/set_pressure_geometry — exactly the bidisperse example) ran with **NO projection at all** [...] FIX: (a) flow step() **throws** when porous_&&!cutcellPressure_; (b) new binding `has_cutcell_pressure()`; (c) CfdDem auto-installs `set_pressure_geometry(all-fluid)` when missing.
- rejected: silently running porous mode without any pressure-geometry / projection
- why: "no continuity constraint, gas never accelerated to interstitial U/ε in the bed"

---

### Port production physics onto the distributed solver rather than retrofit MPI into production kernels
- area: flow
- source: suite-distributed-status.md:101-104
- decided: undated (Step 20)
- status: settled
- quote: |
    closes the last capability gap vs production `cfd_solver.cu`. **Decided** (with user): rather than
    retrofit MPI into the production kernels (every one wraps get_idx — unvalidatable on 1 GPU), port the
    production physics onto the already-distributed solver, then eventually replace.
- rejected: retrofit MPI into the production kernels
- why: every production kernel wraps get_idx, which is unvalidatable on 1 GPU

### Pre-fix porous coefficient pair kept for A/B only, never for publishable results
- area: flow
- source: porous-eps-conservative-momentum.md:38-39
- decided: undated
- status: settled
- quote: |
    **Gotchas:** (1) the pre-fix pair (buildPorousCoeffDrag etc.) kept for A/B only — never publish with
    it;
- rejected: publishing results computed with the pre-fix (buildPorousCoeffDrag) pair
- why: it is the known-buggy energy-pumping formulation, retained only for A/B comparison

### Precision policy rule: identity-bearing quantities stored in the precision the identity is asserted; ship double-diagonal, not fp64 default
- area: flow
- source: vof-campaign.md:307-312
- decided: 2026-08-31
- status: settled
- quote: |
    **PRECISION POLICY (as a rule, not a patch)**: *a quantity an algorithm requires to satisfy an
      exact discrete identity must be stored in the precision in which that identity is asserted;
      one carrying only an approximation may stay float.* Identity-bearing = the operator DIAGONAL
      in both operators. `PECLET_FLOW_MG_DIAGRESUM=1` ablation recovers full-double behaviour 48³–160³.
      **Recommend shipping double-diagonal (+17 B/cell) — NOT fp64 default (+120 B/cell, +12% time,
      zero gain on Z&H/permeability/regression).**
- rejected: full fp64 default operator storage
- why: "+120 B/cell, +12% time, zero gain on Z&H/permeability/regression"

### Pressure solve must be PCG (Krylov), not RB-GS, for cut-cell IBM
- area: flow
- source: cuda-kokkos-migration.md:352-358
- decided: undated
- status: settled
- quote: |
    CRITICAL FINDINGS: (a) pressure solve MUST be PCG (Krylov), NOT RB-GS — RB-GS leaves smooth modes
    unresolved -> unstable at N>=32 (stable only small N); CUDA single-rank auto-runs MG-PCG
    (last_pressure_iterations=12 not 20). (b) MUST re-mask solid velocity after the grad(phi) correction
    (CUDA apply_mask/mask_k) or decoupled solid velocity accumulates -> blow-up. (c) use standard incremental
    (Goda) pressure P+=（rho/dt)phi; the rotational variant -mu*div(u*) is UNSTABLE in this cut-cell port
    (descale amplification at thin cut cells) and unneeded (PCG -> div~1e-12).
- rejected: RB-GS for pressure; rotational pressure-update variant
- why: "RB-GS leaves smooth modes unresolved -> unstable at N>=32"; rotational variant "UNSTABLE in this cut-cell port (descale amplification at thin cut cells) and unneeded"

### Public API renames: pressure_potential() → pressure() (returns physical pressure)
- area: flow
- source: sdflow-dt-divided-convention.md:36-38
- decided: 2026-06
- status: settled
- quote: |
    **sdflow renames:** `pot_update_k`→`press_update_k`, `sub_gradpot_k`→`sub_gradp_k`,
    `pscale_k`→`press_from_phi_k`, and the public accessor `pressure_potential()`→**`pressure()`** (returns the
    physical pressure p). `phi()`/`phi_` (projection potential) unchanged.
- rejected: the name pressure_potential() for the physical-pressure accessor
- why: none stated beyond disambiguating potential vs physical pressure

### Random-array drag deviation is a genuine method difference, not finite-size or arrangement effects
- area: flow
- source: ibm-accuracy-sphere-validation.md:57-64
- decided: undated
- status: settled
- quote: |
    **DEVIATION INVESTIGATED (commit `8ee8bab`):** the ~+8–13% (vs vdH) / +16% (vs Tenneti) random-array drag
    deviation is **a systematic METHOD difference**, not finite-size or arrangement: (1) ... mean F_d FLAT across N_p=16→256 ... → NOT finite-size;
    (2) ... MD-equilibrated config (g(σ)=1.78 = Carnahan–Starling 1.758, a proper
    equilibrium ensemble) still F_d=4.54, +8% vs vdH → NOT arrangement.
- rejected: finite-size effects and arrangement/crystallization as explanations for the deviation
- why: mean drag is flat across N_p and unchanged under a proper equilibrium (MD) ensemble

---

### Reaction torque leak fix is a closed-form cut-cell moment; adding the pressure moment term makes it worse
- area: flow
- source: sdf-scene-campaign.md:70
- decided: 2026-08-31
- status: settled
- quote: |
    Fix: mu*r×(n dA×Omega) over cut cells with the
    EXACT apertures — closed form, no reconstruction, zero when nothing rotates, force untouched. Gates
    (`rotation_gate.py`): static −31% → **+3.5/+2.4/+2.2% CONVERGING** ... TRAP: a failed repair is recorded —
    adding the pressure moment Σ r×grad(pi) makes it WORSE (−84%); do not re-try.
- rejected: adding the pressure moment Σ r×grad(pi) to close the torque gap
- why: "makes it WORSE (−84%); do not re-try"

### Repair attempts (modes 1–3b) inside the unidirectional IBM all fail to reach 2nd order
- area: flow
- source: sdflow-collocated-solver.md:79-108
- decided: 2026-07-04
- status: settled
- quote: |
    **STRUCTURAL CONCLUSION (the real lesson):** the unidirectional IBM momentum row is FINITE-DIFFERENCE
    (pressure force wants the point ∇p at the cell center) while the cut-cell constraint is FINITE-VOLUME
    (adjointness wants an o-weighted scatter); at cut cells these conflict and NO axis-only (T, force) pair
    satisfies both. Mode 0's wrong-geometry pair is self-consistent + error-compensating → best of the
    axis-only family. 2nd-order collocated requires momentum + constraint to share ONE finite-volume cut-cell
    geometry = the Basilisk embed route — now justified by an exhaustive ablation, not conjecture.
- rejected: mode 1 (wall-anchored weighted-LSQ), mode 2 (transpose pairing), mode 3a (open-centroid, unstable), mode 3b (o-weighted adjoint, stable but worse constant)
- why: "at cut cells these conflict and NO axis-only (T, force) pair satisfies both"

### Report K normalized by superficial velocity (Zick-Homsy convention), not interstitial
- area: flow
- source: ibm-accuracy-sphere-validation.md:110-112
- decided: undated
- status: settled
- quote: |
    **Normalization is the main pitfall** — report K normalized by SUPERFICIAL velocity (=Z&H, →1 dilute); vdH/Beetstra F is INTERSTITIAL so
    K_vdH=F/(1−φ).
- rejected: reporting an interstitial-normalized K without conversion
- why: none stated beyond avoiding the normalization pitfall

### Resolved: the cell-average velocity scheme was a porting bug, not a real discrepancy — point-value is correct
- area: flow
- source: migration-faithful-port.md:31
- decided: 2026-06-19
- status: settled
- quote: |
    **RESOLVED (2026-06-19):** the task-1 ~1% discrepancy was the cell-average velocity scheme (`buildIbmOverlay<1>`)
    vs CUDA's POINT-VALUE (`ibm_geometry_ext_k<0>`, hardcoded in distributed_ns.cuh:999). The `poly_*` matched;
    the deviation was purely the SCHEME selector. Switching to `<0>` + restoring the rotational pressure update
    -> Kokkos matches CUDA to **~1e-13**
- rejected: the cell-average velocity scheme (buildIbmOverlay<1>) as used in the Kokkos port
- why: "the deviation was purely the SCHEME selector"; switching to point-value matches CUDA to ~1e-13

### Richardson extrapolation is ill-conditioned for this dense-bed data; do not rely on a free-parameter fit
- area: flow
- source: ringbed-cfd-surrogate.md:31
- decided: 2026-06-15
- status: settled
- quote: |
    ... order UNCHANGED (per-grid drop ~0.68×, ~+19% at 12.7 cells/wall, k_inf~1.12e-3 geom;
    **Richardson ILL-CONDITIONED** — free-fit→nonsense 4e-4).
- rejected: relying on an unconstrained Richardson-extrapolation fit for k_inf on this data
- why: "free-fit→nonsense 4e-4"

---

### Ring convergence failure was a solver-tolerance artifact, not a cut-cell/geometry limitation
- area: flow
- source: ibm-accuracy-sphere-validation.md:14-30
- decided: undated
- status: superseded
- quote: |
    **The apparent "IBM breaks for rings" was a SOLVER-TOLERANCE ARTIFACT, not the cut-cell.**
    The convergence study stopped the steady-state TIME-MARCH on a loose `Δ⟨u⟩<3e-4·⟨u⟩` criterion (in
    `ibm_shape_diagnostic.solve_k` AND `run_ring_cfd_sdflow.stokes_permeability`), halting before steady state by
    a shortfall that GROWS with resolution ... **Fix = tight tol 1e-6:** Z&H −0.03% at N=192 (clean 2nd order),
    single sphere flat to 0.5% (was spurious 23% drop); ALL single shapes then converge order 1.3–1.85 ...
    **Ring report "first-order +14%" was substantially this artifact — tight-tol ring bed is order ≈1.5.**
- rejected: the earlier conclusion that ring geometry/thin walls caused first-order (+14%) convergence
- why: the loose 3e-4 steady-state stopping criterion halted the march before steady state, a shortfall that grows with resolution and mimics degraded convergence order

### Ring-bed k convergence slowness is intrinsic dense-packing near-contact Stokes stiffness, not a thin-wall/cut-cell IBM defect
- area: flow
- source: ringbed-cfd-surrogate.md:33
- decided: 2026-06-15
- status: superseded
- quote: |
    **(1) k convergence is SLOW (sub-2nd-order) — but it's NEAR-CONTACTS, not the wall or the cut-cell**
    (CORRECTED 2026-06-15 via [[ibm-accuracy-sphere-validation]] IBM diagnostic). ... **A SINGLE hollow
    cylinder converges FINE (order 1.70, 0.2% at 11.5 cells/wall, volume exact ~1e-4) ⇒ ring-bed
    slowness = dense packing near-contact fluid gaps (intrinsic Stokes stiffness, cf RCP φ0.62), NOT
    thin wall/IBM defect.**
- rejected: the initial hypothesis that slow k convergence was caused by the thin wall or the cut-cell IBM discretization
- why: "A SINGLE hollow cylinder converges FINE ... ⇒ ring-bed slowness = dense packing near-contact fluid gaps"
- conflict: this note's own earlier framing (implicit prior suspicion of wall/IBM defect) is what's being corrected here.

### Root cause of the RB-GS stall: update-criterion (max|du| <= rtol*first-sweep-update) chases noise on a warm-started step
- area: flow
- source: momentum-solve-residual-stop.md:8
- decided: undated
- status: settled
- quote: |
    On the FoxBerry packed bed (domain BCs + IBM, nu dt/dx^2 ~ 4e4) the momentum RB-GS hit its
    600-sweep cap every step = 63 % of the step at 384 ranks. Cause: the stop is max|du| <= rtol *
    FIRST sweep's update, and a warm-started near-steady step's first update is already noise.
    Fix (flow telescope branch d6b3eb5 + 3987e08): `set_velocity_residual_tolerance(rtol)`
    (max|b-Au| <= rtol*max(|b|,|Au|); the inflow forcing enters via the ghost, held face excluded):
    96^3: 468 -> 24 sweeps/step.
- rejected: the update-criterion stop (max|du| <= rtol * first sweep's update)
- why: "a warm-started near-steady step's first update is already noise"

### Rung 3 fix: openness-weighted centered gradient replaces plain ½(g⁻+g⁺) projection correction for embed mode
- area: flow
- source: embed-port-progress.md:24-25
- decided: undated
- status: settled
- quote: |
    - mode 6 pre-Rung-3 (embed + plain projection): converges from below but asymptotically O(h) (−2.27→−1.09→−0.48→−0.37→−0.27 at N=32..128) — plain `projectCorrectCenter` uses ½(g⁻+g⁺) with closed faces zeroed = O(h) under-correction at cut cells (analysis defect b).
    - **Rung 3 fix**: Basilisk `centered_gradient` = openness-WEIGHTED cell gradient `(o⁻g⁻+o⁺g⁺)/(o⁻+o⁺)` — at a cut cell with one closed face it uses the OPEN face gradient at FULL weight (not ½). Added `centerGradOpen`/`projectCorrectCenterOpen`; wired into mode 6 for BOTH the incremental −grad(P^n) predictor AND the correction (adjoint pair).
- rejected: plain projectCorrectCenter's ½(g⁻+g⁺) correction (with closed faces zeroed) for the embed-momentum mode
- why: plain ½/½ correction is "O(h) under-correction at cut cells" (defect b); the open-face-only weighting matches Basilisk's centered_gradient

### S-ladder plan; Dodd–Ferrante splitting rejected for the pressure driver
- area: flow
- source: vof-campaign.md:473-479
- decided: 2026-08-30
- status: settled
- quote: |
    Key risk owned: PCG stalls on ρ-scaled coefficients → **S-ladder in plan §5 (2026-08-30,
      user's main concern)**: S0 measure on static manufactured ρ fields (no VoF needed) → S1
      flexible CG → S2 Chebyshev-bound amortization at capillary dt → S3 series-harmonic
      resistor-network coarsening → S4 Galerkin/BoxMG symmetric transfers. [...] Dodd–Ferrante
      splitting rejected (error ~ σκ = the dominant field at pore scale).
- rejected: Dodd–Ferrante splitting for the pressure driver
- why: "error ~ σκ = the dominant field at pore scale"

### S3 coarsening indefiniteness is real, but coarsenOpenAvg must NOT switch to harmonic
- area: flow
- source: vof-campaign.md:253-260
- decided: 2026-08-31
- status: settled
- quote: |
    Cause: `coarsenOpenAvg`'s **arithmetic** face-coefficient
      average (across a 1000:1 jump the coarse coefficient is ~0.5 where ~2e-3 is right). **TRAP: do
      NOT just switch `coarsenOpenAvg` to harmonic** — that same field is the geometric openness on
      the periodic/IBM path. This is the honest reason Chebyshev stays the varRho/porous default.
- rejected: switching coarsenOpenAvg's face-coefficient averaging to harmonic
- why: "that same field is the geometric openness on the periodic/IBM path"

### SdflowIbm MPI requires constructing each rank with local ORB block dims (ctor refactor, not a gated add-on)
- area: flow
- source: cuda-kokkos-migration.md:558-570
- decided: undated
- status: settled
- quote: |
    SdflowIbm MPI = ARCHITECTURAL REFACTOR (not a clean gated add-on, unlike CutcellMG/VelocityMG): SdflowIbm is
    CONSTRUCTED for the grid it operates on -- e_=nx+2G block, the IBM overlay/openness/masks, and the g2<->g1
    pressure bridge are all sized + built at construction/setSolid from (nx,ny,nz). MPI needs decompose-THEN-
    allocate-local (each rank's block dims come FROM the GridHalo decomposition, chicken-and-egg with the ctor).
    ...
    SdflowIbm MPI DONE (commit 47e52c3) = CFD MPI PORT COMPLETE. The refactor was clean after all: each rank
    CONSTRUCTS SdflowIbm with its LOCAL ORB block dims; initMpi(gnx,gny,gnz,comm) builds the g=2 velocity-block
    halo + records og_=block inner origin (global RB parity) + sets distributed_.
- rejected: none stated (this is the resolved architecture, not a rejected alternative)
- why: "CUDA DistributedNS was MPI-first (ctor takes global, decomposes internally) -- the Kokkos SdflowIbm was single-GPU-first, hence the mismatch."

### Sequencing: "VoF vs multiphysics first" dissolves — VoF is the next multiphysics phase
- area: flow
- source: vof-campaign.md:480-484
- decided: 2026-08-30
- status: settled
- quote: |
    **Sequencing answered 2026-08-30**: multiphysics phases 1–8 are DONE (host-openmp); "VoF
      vs multiphysics first" dissolves — VoF IS the next multiphysics phase. [...] NOT on the path:
      VelocityMG varProps, porous ρε inertia, AMR unification.
- rejected: none stated (a false dichotomy dissolved)
- why: none stated

### Sign convention: closed divergence of the corrected field equals Aφ − b = −residual
- area: flow
- source: flow-ghost-projection.md:43
- decided: undated
- status: settled
- quote: |
    Identity: closed div of the corrected field = **Aφ − b = −residual** (sign!).
- rejected: none stated
- why: none stated (sign convention)

---

### Sliver mask must pin only cells with cs<1e-6, not every cell with sdf(center)<0
- area: flow
- source: embed-port-progress.md:27
- decided: undated
- status: settled
- quote: |
    **SLIVER-MASK breakthrough (Rung 4 core)**: `ibmSolidMask`+`maskVelocity` zero every cell with sdf(center)<0 — INCLUDING solid-centred cut cells (cs>0). Correct for mode 0's IBM (no-slip on fluid rows) but WRONG for embed: a partial-fluid cut cell must hold its reconstructed near-wall velocity (e.g. the below-wall extrapolation U9=-0.152). Masking it to 0 leaves the adjacent fluid cell under-constrained → a UNIFORM +0.15 velocity shift on the flat channel (+7% at N=32). Fix (flow_ibm.hpp setSolid, gated faceInterp_>=5): re-mask from cs — pin ONLY cs<1e-6. Flat-wall N=32 went +7% -> ~0 (profile matches analytic to 0.04%). BUT it flips Z&H mode 6 from under-drag (converging) to over-drag increasing (-0.05,+0.29,+0.42 at N=32/48/64) — the live cut cells expose that the plain 1/2-1/2 constraint over-counts curved-wall flux.
- rejected: the mode-0-style mask (zero every cell with sdf(center)<0, including solid-centred cut cells) for embed mode
- why: masking solid-centred cut cells to 0 leaves the adjacent fluid cell under-constrained, producing a uniform +7% velocity shift on a flat channel at N=32

### SolverColocated is the ABC approximate projection, NOT Rhie–Chow — user correction
- area: flow
- source: vof-campaign.md:485-489
- decided: 2026-08-30
- status: settled
- quote: |
    **USER CORRECTION 2026-08-30**: SolverColocated = **ABC approximate projection** (they
      worked hard on it — [[collocated-attractor-campaign]]), NOT Rhie–Chow; never say R-C for
      it.
- rejected: describing SolverColocated's coupling as Rhie–Chow
- why: none stated beyond the correction itself (user built it as ABC)

### Staggered converges onto Zick & Homsy; collocated is bias-dominated (irreducible ~0.9%)
- area: flow
- source: peclet-examples-gallery.md:165-171
- decided: 2026-07-04
- status: settled
- quote: |
    HEADLINE RESULT (frozen, N=16/24/32/40, ~5min CPU
    render): **staggered converges monotonically ONTO Z&H** (−1.74%→−0.18%, fit K∞+C·N^−p gives
    order p≈1.92, K∞=4.299, +0.16% bias); **collocated is BIAS-DOMINATED** — sits ~+0.9% high
    (+0.78/+1.06/+0.99/+0.73%), non-monotone, NO clean power law, K∞≈4.332 (+0.93%), irreducible
    by refinement — confirms [[sdflow-collocated-solver]]'s intrinsic velocity-placement gap.
- rejected: none stated (measurement result)
- why: confirms an intrinsic velocity-placement gap in the collocated scheme
- conflict: collocated-second-order-verdict.md (later campaign shows the plateau is NOT simply "bias-dominated collocated vs exact staggered" — it is a real non-vanishing wall-sourced plateau present with more nuance and multiple exonerated causes)

### Staircase coarse operator (binary classification, no volume-fraction coefficients) is the DEFAULT for the IBM volfrac path, removing the dt ceiling
- area: flow
- source: velocity-mg-design.md:77-98
- decided: 2026-06-17
- status: settled
- quote: |
    ## STAIRCASE coarse operator (2026-06-17, Frank's idea) — DEFAULT; removes the dt restriction
    Frank's variant, now the DEFAULT for the IBM volfrac path (`set_velocity_mg_volfrac(on, eps, res_mask=True,
    staircase=True)`): keep the fine-level IBM residual exclude (clean-fluid `res_mask`) AND **on the coarse levels
    use the volume fraction ONLY to CLASSIFY** cells — θ≥0.5 fluid, θ<0.5 solid — then build a **plain
    constant-coefficient Helmholtz** (per-axis β, `mg_build_velocity_op_staircase_k`) at fluid cells with the solid
    cells **pinned to 0** (a first-order staircase no-slip). **The volume/area fractions are NOT used as
    coefficients** (that was the area-fraction op; weak partial-cell coupling limited it). ... **Result (SC sphere): exact (== RB-GS, 0.000%) and stable to dt=6400
    (β=640) at φ=0.216 AND φ=0.5236** — vs area-fraction dt≤400, const-coarse dt≤200. Essentially no practical dt
    restriction; V-cycle ρ≈0.23. The const-coarse failure (coupling fluid pockets through thin walls) is fixed by
    the binary classification disconnecting pockets across resolved walls.
- rejected: the volume-fraction-weighted (area-fraction) coarse operator as coefficients; the plain const-coeff coarse op without staircase classification
- why: "weak partial-cell coupling limited" the area-fraction op; binary classification "disconnect[s] pockets across resolved walls" whereas const-coarse coupled fluid pockets through thin walls

### Staircase is consolidated as the ONLY IBM velocity-MG coarse op — const and area-fraction paths removed from the code
- area: flow
- source: velocity-mg-design.md:100-116
- decided: 2026-06-17
- status: settled
- quote: |
    ## CONSOLIDATED (2026-06-17) — staircase is the ONLY IBM coarse op; const + area-fraction REMOVED
    Cleanup commit: the staircase is now the IBM velocity-MG coarse operator, reached directly via
    `set_velocity_multigrid(on, levels, vcycles)` + `set_ibm_solid` (the `set_velocity_mg_volfrac` toggle and the
    `vmg_volfrac_`/`vmg_staircase_`/`vmg_eps_` flags are GONE). Removed: `setDiffusionCoarse` +
    `mg_const_diffusion_op_k` (geometry-blind const-coarse for IBM), `setVelocityVolfracCoarse` +
    `mg_build_velocity_op_areafrac_k` + `ibm_areafrac_k` + the fine area-fraction fields, `mg_restrict_volwt_k` +
    the `vel_mask_xfer_` experiment. KEPT: `setVelocityStaircaseCoarse`, `mg_build_velocity_op_staircase_k`,
    `mg_threshold_mask_k`, `MGLevel::pin` + the smoother/residual `pin` arg, the clean-fluid exclude
    (`ibm_clean_fluid_mask_k`/`mg_mul_mask_k`/`mg_prolong_masked_k`), `vfine_`/`vresmask_`/`vtheta_lvl_`/`vpin_lvl_`.
    Domain-BC const-coeff (cavity/BFS, `setDiffusionConstAllLevels` + `mg_const_diffusion_op_aniso_k`) and the
    upwind-convective (`build_vmg_adv_stencil`) paths are SEPARATE and untouched.
- rejected: geometry-blind const-coarse (setDiffusionCoarse) and area-fraction (setVelocityVolfracCoarse) IBM coarse operators — both deleted from the code
- why: staircase superseded both in accuracy and dt-stability (see prior entries)

### Stale-ghost pressure V-cycle bug invalidated the entire published parallel-scaling page's peclet numbers
- area: flow
- source: parallel-scaling-study.md:206-213
- decided: 2026-08-09
- status: superseded
- quote: |
    **⚠ ALL PECLET NUMBERS ON THE PUBLISHED PAGE ARE NOW STALE (2026-08-09, flow 5d77deb).** The
    pressure V-cycle restricted a residual computed with one-colour-stale ghosts; fixing it made
    pressure iteration counts decomposition-independent AND ~2× lower.
- rejected: the pre-fix pressure iteration counts and all derived peclet-vs-reference ratios on the published page
- why: the V-cycle was restricting a residual computed with stale (one-colour-old) ghost values

---

### Star half fix: phibar mean was not bitwise-annihilating even in double — replaced by flux form
- area: flow
- source: defect-correction-campaign.md:52-54
- decided: 2026-09-02
- status: settled
- quote: |
    Star half LANDED (flow 7fb80e0):
    **`phibar = Sum(a*x)/Sum(a)` was NOT bitwise-annihilating even in double** — the two sums round
    independently — so the star delta leaked into A*1 regardless of aperture precision, INDEPENDENT of P1;
    fixed by the flux form `(a_k/D)*Sum_j a_j (x_k - x_j)`.
- rejected: the phibar=Sum(a*x)/Sum(a) formulation
- why: "the two sums round independently — so the star delta leaked into A*1"

### Strict staggered bit-identical guard must be held through every change; AMR must work for both velocity placements or be explicitly scoped
- area: flow
- source: sdflow-octree-amr-next.md:19-20
- decided: undated
- status: settled
- quote: |
    Two velocity placements via the `GridLayout` policy (`src/grid_layout.hpp`): staggered MAC vs collocated —
    see [[sdflow-collocated-solver]]. Any AMR must work for both (or be scoped to one and keep the other
    bit-identical — the project has held a strict staggered bit-identical guard through every change).
- rejected: none stated
- why: the project has held a strict staggered bit-identical guard through every change; a design that can't work for both must not break it

---

### Success criterion for any A·1=0 repair: match the full-double floor, never demand rtol 1e-8
- area: flow
- source: vof-campaign.md:413-427
- decided: 2026-08-31
- status: superseded
- quote: |
    **Consequences: (1)** the honest success criterion for double-diagonal/any A·1=0 repair is
      "floor ≤ the full-double floor at MATCHED config", never "reaches rtol 1e-8" — evaluating
      against 1e-8 would REJECT A CORRECT FIX (I had written exactly that wrong criterion into
      WO-M and corrected it mid-flight).
- rejected: judging a precision fix by whether it reaches rtol 1e-8
- why: "a full-double hierarchy still floors at r/r0 ≈ 3–4e-8... the classical CG attainable-accuracy limit"

### Superseded same-day decision: residual stop default was fixed at 1e-5
- area: flow
- source: momentum-solve-residual-stop.md:32
- decided: 2026-09-02
- status: superseded
- quote: |
    **Decided 2026-09-02 (user):** residual stop is the DEFAULT (1e-5; regression suite passes,
    metrics +0.00 %, steady-state runs need 5-20 % more steps); the const-coeff domain-BC smoother
    got its residual (`diffResidual`); AUTO velocity MG under MPI below
    PECLET_FLOW_VMG_AUTO_CELLS=65536 cells/rank and np>1 (flow telescope branch c600d79/500a9d8).
- rejected: none stated (this decision was itself superseded later the same day by the rtol-following default)
- why: "regression suite passes, metrics +0.00 %, steady-state runs need 5-20 % more steps"

### TRAP: -DPECLET_FLOW_MREAL_DOUBLE=ON on the cmake command line silently builds float
- area: flow
- source: defect-correction-campaign.md:45-46
- decided: 2026-09-01
- status: settled
- quote: |
    **TRAP:** `-DPECLET_FLOW_MREAL_DOUBLE=ON` on the cmake line SILENTLY BUILDS FLOAT (symbol is in no
    CMakeLists/preset -> uninitialized cache var). Correct form: `-DCMAKE_CXX_FLAGS=-DPECLET_FLOW_MREAL_DOUBLE`.
- rejected: passing -DPECLET_FLOW_MREAL_DOUBLE=ON as a normal cmake cache variable
- why: "symbol is in no CMakeLists/preset -> uninitialized cache var"

### Telescoping is default on for the pressure MG since 2026-09-02; the velocity solve does not need it
- area: flow
- source: momentum-solve-residual-stop.md:18
- decided: 2026-09-02
- status: settled
- quote: |
    **Why:** the user asked to "improve the velocity solve" and whether it needs telescoping. It
    does NOT: 2/3/5 levels identical (pore-confined problem). Telescoping is DEFAULT ON for the
    pressure MG since 2026-09-02.
- rejected: telescoping the velocity solve
- why: "2/3/5 levels identical (pore-confined problem)"

### Ten-Cate periodic-image bug: periodic images are a union, not independent slabs
- area: flow
- source: sdf-scene-campaign.md:131
- decided: 2026-09-02
- status: settled
- quote: |
    **2026-09-02 — ten-cate CLOSED, §7 item 11 (periodic images are a UNION):** the whole "creeping-valued
    confined drag / sharpest open defect" story was a CSG slab wider than the periodic box refilling its own
    cavity (tank 30% narrow). Corrected: E1 −2.6%, E4 +1.8% at d/h=8.
- rejected: the earlier CSG-slab-per-image geometry construction (implicitly non-union)
- why: "a CSG slab wider than the periodic box refilling its own cavity (tank 30% narrow)"

### The 47%-at-8-GPU "reduction tax" diagnosis is stale, superseded by 2026-08 solver fixes
- area: flow
- source: snellius-parallel-benchmark-campaign.md:25-27
- decided: 2026-08-10
- status: superseded
- quote: |
    **SUPERSEDED IN PART (2026-08-10):** the measured baseline below predates the 2026-08 solver fixes
    (esp. the stale-ghost MG residual, which made V-cycle convergence decomposition-dependent) — the
    47%@8-GPU "reduction tax" diagnosis is stale. Re-benchmark planned: see [[channel-scaling-rebenchmark]].
- rejected: the "inter-node pressure-solve reduction tax" explanation for the 47% weak efficiency at 8 GPU
- why: the baseline predates the stale-ghost MG residual fix, which made V-cycle convergence decomposition-dependent

### The agglomerated-bottom MG anomaly required a per-fluid-component null-space projector, a double row-sum, and a looser inner tolerance
- area: flow
- source: agglomerated-bottom-ibm-fix.md:15
- decided: 2026-08-13
- status: settled
- quote: |
    **Root causes, in order of severity (all measured, not guessed):**
    1. `pcgAmg::meanZero` projected the ALL-cell mean; the true null space is one constant per connected
       FLUID component (solid cells are identity rows)... Fix: [per-component projector].
    2. MG level coefficients are float (`MReal`) → assembled double CSR had fluid row sums ~5e-8
       relative instead of 0 → near-null vector off the assumed constant... Fix: on the singular path
       (removeMean_) resum each fluid diagonal in double = −Σ off-diags (exact by construction...).
    3. Inner tol 1e-10 is at/below the double floor of the projected solve; parity already held at
       1e-5. Now 1e-8, cap 100 (~7 median iters).
- rejected: projecting the all-cell mean (rather than per-connected-fluid-component); leaving MG coefficients in single-precision row sums uncorrected; an inner tolerance of 1e-10
- why: all three measured directly (per-iteration trace signature, row-sum defect measurement, floor comparison)

### The defect-correction rule: Krylov matvec/residual must be the exact double operator in flux form; preconditioners below may stay float
- area: flow
- source: defect-correction-campaign.md:14-17
- decided: 2026-09-01
- status: settled
- quote: |
    **The rule:** Krylov matvec + residual = exact double operator in FLUX form (A·1=0 bitwise); V-cycles/
    smoothers/AMG below are preconditioners and may stay float. User's proposal; the architect's evaluation found
    no outer loop is needed — PCG already separates `matvec`/`precond` lambdas, only `matvecOverlap`
    (`mac_cutcell_mg.hpp:1715`) reads the float bands
- rejected: none stated (this is the adopted rule)
- why: "PCG already separates matvec/precond lambdas"

### The earlier "staircase not suited for packed materials" caveat is retracted
- area: flow
- source: velocity-mg-design.md:90-98
- decided: undated
- status: superseded
- quote: |
    **PACKED-BED VALIDATED** (`scripts/verify_velocity_mg_staircase_packing_sdflow.py`, random periodic sphere
    packings): on a moderate bed (21 sph, φ=0.245, N=64) staircase is exact (0.000%) and stable at dt=800 where
    const (0.19% biased→NaN) and area-fraction (NaN) both fail; on a DENSE thin-neck bed (53 sph, φ=0.29, ~1-cell
    necks, N=128) staircase is exact (0.000–0.010% vs RB-GS) and stable to **dt=3200 (β=320)** with 16 V-cycles
    (the ceiling rises with V-cycle count; thin necks lower it vs the SC sphere's dt=6400). Exact across coarsening
    levels 2–6 (the answer is correct regardless of depth — fine smoother + exclude mask own the boundary; deep
    coarsening only affects rate, so the `levels` cap is a tuning knob, not a correctness requirement). **⇒ the
    earlier "not for packed materials" caveat is RETRACTED: the staircase velocity-MG handles packed beds, exact
    and stable to very large dt.**
- rejected: the earlier belief that staircase velocity-MG doesn't suit packed materials
- why: measured exact + stable results on moderate and dense thin-neck packed beds

### The rotational (Timmermans) pressure update must be restored, not the non-rotational Goda form substituted
- area: flow
- source: migration-faithful-port.md:61
- decided: undated
- status: settled
- quote: |
    **Concrete violation to undo (task 1, cut-cell pressure, commit 290f8a4):** I changed the incremental
    pressure update from CUDA's ROTATIONAL form (`P += (rho/dt)*phi - mu*div(u*)`, Timmermans) to the
    non-rotational Goda form (`P += (rho/dt)*phi`), and substituted a diagonal-preconditioned CG for CUDA's
    geometric MULTIGRID / MG-PCG pressure solve, and stored the pressure operator in double instead of CUDA's
    float `mreal`. Result: k_Kokkos=5.798 vs k_CUDA=5.836 (~0.65%, stable under heavy convergence -> a genuine
    method difference). MUST re-port faithfully: CUDA's mac_multigrid.cuh MGPoisson ... + the rotational
    pressure update.
- rejected: non-rotational Goda pressure update form; diagonal-preconditioned CG in place of geometric MG/MG-PCG; double-precision pressure operator storage
- why: "Result: k_Kokkos=5.798 vs k_CUDA=5.836 (~0.65%, stable under heavy convergence -> a genuine method difference)"

---

### The standalone V-cycle pressure driver does not honor set_pressure_solver_params(n) and is ~30x slower at small grids
- area: flow
- source: flow-thermal-convection-validated.md:25
- decided: undated
- status: settled
- quote: |
    2. The standalone V-cycle driver (no PCG/Chebyshev) is ~30× slower than capped PCG at small grids
       and `set_pressure_solver_params(n)` doesn't change its work — n_pois appears not honoured on
       that path.
- rejected: none (this documents a bug/limitation, not a chosen alternative)
- why: none stated beyond the observed behavior (n_pois not honoured on that driver path)

---

### The ten-cate confined-flow deficit was a geometry (oversized periodic slab) bug, not a solver/advection defect
- area: flow
- source: advective-cutwall-flux-plan.md:49
- decided: 2026-09-02
- status: superseded
- quote: |
    **CLOSED 2026-09-02 — the deficit was GEOMETRY:** the ten-cate tank slab (`NX*0.7`) was wider than
    the periodic box; the scene query takes the MIN OVER 27 IMAGES (union), so the slab's images
    refilled the cavity: 38-cell duct instead of 53 (d/W 0.21 vs 0.15 → Faxén K≈1.67 = exactly the
    measured effective K). Corrected tank at d/h=8: E1 0.922 vs 0.947, E4 0.972 vs 0.955, physical
    falls.
- rejected: the hypothesis that the deficit was caused by the advective cut-wall flux / aperture weighting (A1), or by precision/momentum-convergence issues
- why: "the slab's images refilled the cavity ... d/W 0.21 vs 0.15 → Faxén K≈1.67 = exactly the measured effective K"
- conflict: supersedes the earlier framing in this same note ("ten-cate did NOT recover", advective-cutwall-flux-plan.md:26) that treated it as an open solver-physics deficit.

### The ~0.3% collocated accuracy "plateau" is not a truncation ceiling — it is an instability + an invisible pressure-subspace attractor family
- area: flow
- source: collocated-attractor-campaign.md:11
- decided: 2026-08-21
- status: superseded
- quote: |
    **State 2026-08-21** (supersedes [[collocated-second-order-verdict]] — the ~0.3% "plateau" is NOT
    a truncation ceiling): two-layer mechanism found and measured. (1) Guy–Fogelson PM-II instability
    of the rotational update on the cell-centered approximate projection ... (2) ROOT CAUSE of the
    residual bias: **invisible pressure subspace** — gpCenterGrad never reads solid-centered P but the
    aperture operator couples those DOFs (α>0 faces), so u-stationarity only needs the P-increment ∈
    ker(G) ⇒ an affine FAMILY of steady states...
- rejected: the earlier "collocated-second-order-verdict" conclusion that ~0.3% was a truncation-order ceiling
- why: measured two-layer mechanism (PM-II instability + invisible pressure subspace / attractor family) fully explains the residual bias
- conflict: collocated-second-order-verdict.md (explicitly named as superseded; not in this slice)

### UCX_RNDV_THRESH tuning is falsified as an explanation for the np8 anomaly — leave UCX defaults
- area: flow
- source: comm-scaling-plan.md:57
- decided: 2026-08-18
- status: settled
- quote: |
    UCX_RNDV_THRESH=256k = 2x WORSE (36.1)
    -> threshold hypothesis FALSIFIED, leave UCX defaults.
- rejected: tuning UCX_RNDV_THRESH=256k
- why: "2x WORSE (36.1)"

### User decision: port Basilisk embed.h, not Trebotich–Graves, for 2nd-order collocated walls
- area: flow
- source: sdflow-collocated-solver.md:186-191
- decided: 2026-07-05
- status: settled
- quote: |
    USER DECISION 2026-07-05: copy Basilisk (not Trebotich–Graves — same core reconstruction, far more
    extractable, its flux-redistribution rigor targets an explicit small-cell-CFL problem we don't have in
    the Stokes regime; T–G kept only as a pore-scale-validation reference + a later add-on if we need strict
    discrete conservation through pores).
- rejected: Trebotich–Graves/EBChombo as the primary port target
- why: "far more extractable, its flux-redistribution rigor targets an explicit small-cell-CFL problem we don't have in the Stokes regime"

### User directive: ghost-cell IBM must become production-grade (it generalizes to AMR better than cut-cell)
- area: flow
- source: ghost-hardening-plan.md:11-14
- decided: 2026-08-17
- status: settled
- quote: |
    Frank's directive (2026-08-17): ghost-cell IBM must become production-grade — it generalizes
    to AMR better than cut-cell (its closure cascade is ALREADY lifted into
    `peclet::core::scheme::ghost_closure`, shared verbatim with core's octree AMR band). Plan:
    `flow/doc/ghost_hardening_plan.md` (flow 31a4675).
- rejected: none stated (cut-cell is the implicit alternative, not rejected outright, but ghost is directed to be hardened)
- why: ghost-cell IBM "generalizes to AMR better than cut-cell"

### V-cycle stale-ghost bug made MG convergence decomposition-dependent; fixed, now iteration count is decomposition-independent
- area: flow
- source: channel-scaling-rebenchmark.md:67-73
- decided: undated (commit 5d77deb)
- status: settled
- quote: |
    **`5d77deb` the decisive one: the V-cycle residual read STALE ghosts, so the coarse-grid rhs was
    wrong on the whole block-boundary shell → the V-cycle's convergence rate DEPENDED ON THE
    DECOMPOSITION.** Post-fix, iteration counts are decomposition-independent and ~2× lower. Any
    weak-scaling curve measured before this is contaminated: what looked like a communication tax
    was partly the iteration count creeping up with rank count.
- rejected: reading stale ghosts in the V-cycle residual
- why: caused convergence rate to depend on decomposition, contaminating prior weak-scaling measurements

### Variable-viscosity rotational correction stays incremental (constant-μ) under varProps, not full pointwise
- area: flow
- source: multiphysics-framework-plan.md:397
- decided: undated (P4)
- status: settled
- quote: |
    **Incremental-rotational KEPT under varProps** (user requirement: large-dt/steady-Stokes; dt=100
    conv@200): Timmermans −μ∇·u* is homogeneous-μ-only (Deteix & Yakoubi AML 2018 / arXiv:1902.05643) →
    rotational coeff defaults to constant χ·μ_min (stable by domination, exact uniform-μ fallback);
    `set_variable_rotational('min'|'full'|'off',chi)`; 'full' pointwise diverges at 10× contrast; full
    shear-rate projection ... = deferred upgrade.
- rejected: 'full' pointwise variable-μ rotational correction
- why: "'full' pointwise diverges at 10× contrast"; user requirement for large-dt/steady-Stokes stability

---

### Velocity domain BCs must be applied before divergence in project()
- area: flow
- source: cuda-kokkos-migration.md:332-335
- decided: undated (channel WIP session)
- status: settled
- quote: |
    CHANNEL DONE (2370f27, verify_channel.py: max|du|/maxu=8.9e-16 vs CUDA, outlet u_max/U_mean=1.4948): the 3rd
    open-BC bug was that the velocity domain BCs (outflow zero-gradient) must be applied BEFORE the divergence in
    project()/maxOpenDivergence() (CUDA apply_velocity_bc before diverg_open_k) -- else div(u*) mis-counts the
    outflow and the rotational -mu*div pumps the outflow-wall corner. Fixed via fillVelGhosts(c,0) before divOpen.
- rejected: applying divergence before the velocity domain BCs
- why: "else div(u*) mis-counts the outflow and the rotational -mu*div pumps the outflow-wall corner"

### Velocity masking must be OFF with the cut-cell pressure operator
- area: flow
- source: suite-distributed-status.md:94-95
- decided: undated (Step 19, commit 30df260)
- status: settled
- quote: |
    **velocity masking must be OFF** with the cut-cell operator
    (masking zeros partially-open solid faces post-projection → reintroduces divergence).
- rejected: masking velocity with the cut-cell operator active
- why: masking zeros partially-open solid faces post-projection, reintroducing divergence

### Velocity-diffusion MG rediscretization diverges; velocity RB-GS is the exact default
- area: flow
- source: suite-distributed-status.md:291-296
- decided: undated (MG Phase 2)
- status: settled
- quote: |
    **MG Phase 2 (commit d0e6928):** ... Velocity-diffusion MG rediscretization ATTEMPTED and DIVERGES (the
    Robust-Scaled fine stencil is row-scaled by D_rescale → inconsistent with a clean I-βL coarse op under
    geometric transfers; staggered velocity geom ≠ cell-face openness) → reverted to const-coeff coarse;
    **velocity RB-GS is exact and the default** (velocity is the easy non-singular operator; proper velocity
    MG = deferred research).
- rejected: rediscretized velocity-diffusion multigrid coarse operator
- why: the Robust-Scaled fine stencil's row scaling is inconsistent with a clean coarse operator under geometric transfers

### Viscous term left plain (not epsilon-weighted) — a deliberate, documented scope choice
- area: flow
- source: porous-eps-conservative-momentum.md:31
- decided: 2026-07-12/13
- status: settled
- quote: |
    - Viscous term left plain μ∇²u (ε-weighting is next-order for a thin gas; documented).
- rejected: epsilon-weighting the viscous term
- why: it is next-order for a thin gas

### VoF execution model: no new submodule, kernels live in flow/src/vof/
- area: flow
- source: vof-campaign.md:491-496
- decided: 2026-08-30
- status: settled
- quote: |
    **Execution model (2026-08-30, plan §11)**: NO new submodule — VoF in `flow/src/vof/`
      (extraction trigger: kernels → core if AMR/others consume). [...] Escalation rule: twice-failed
      gate = stop + findings log, never tweak numerics to pass.
- rejected: a new submodule for VoF
- why: none stated (extraction to core is conditional on future multi-consumer need)

### WO-H fix: CutcellMG::applyNeumannGhost; PCG selector now throws (MG-PCG is the terminal fallback)
- area: flow
- source: vof-campaign.md:236-251
- decided: 2026-08-31
- status: settled
- quote: |
    Fix
      `CutcellMG::applyNeumannGhost` (:601), ablation `PECLET_FLOW_MG_BCGHOST=0`. [...] Selector fixed too; `set_pressure_pcg(False)`
      now throws (MG-PCG is the terminal fallback).
- rejected: none stated
- why: "Proof of intent: **`VelocityMG` always did both halves**... the pressure MG only ever got the Dirichlet half"

### WY advection CFL default corrected to Weymouth's proven 3D bound 0.25
- area: flow
- source: vof-campaign.md:128-130
- decided: 2026-08-30
- status: settled (the default 0.25); the statement that it is the proven 3-D bound is corrected by the next entry (2026-12-27)
- quote: |
    Architect corrections on top: WY CFL default → Weymouth's PROVEN 3D bound 0.25 (the famous
      "CFL<0.5" is his 2D value, thesis eq. A.33), inclusive comparison (flow af8d6f1).
- rejected: CFL<0.5 (Weymouth's 2D value, mistakenly applied to 3D)
- why: "the famous 'CFL<0.5' is his 2D value, thesis eq. A.33"

### VoF colour advection: the axis sum of the interface Courant numbers is limited to 1/2
- area: flow
- source: USER DECISION 2026-12-27 (Desk vof-cfl3d A); flow `7eddbcf`; `src/vof/advect_wy.hpp` (`kWyCourantSumMax`); the proof and its independent check:
  bubble_column_perf/organize/evidence/cfl3d/VERDICT_SUM.md
- decided: 2026-12-27
- status: settled
- decision: S(cell) = sum over the axes of max(|a_lo|, |a_hi|), a the Courant number of a face. A step with S > 1/2 in a cell of the interface band is refused, as the face cap
  refuses one. The limit is a constant, with no setter: raising `set_vof_cfl_limit` lifts only the face cap (default 0.25, unchanged). `vof_step_limits()` reports 'courant_sum'
  and 'cfl_sum_dt'; `step_adaptive` takes min(its former dt, 0.95 cfl_sum_dt), which changes nothing at the defaults (S <= 0.3).
- rejected: the face cap 0.25 alone (S up to 0.75 in 3-D; C = 1.25 / -0.25 after a sweep and -0.124 after a step were constructed); a limit max(1/2, 2 cflLimit) that follows the
  face cap (at 0.5 it admits S = 1 and C = 1.5 / -0.5, in 2-D as well); a face cap of 1/6 in 3-D (sufficient, but it refuses steps along one axis that are safe); a limit
  S <= 1 outside the band (not on the card).
- why: S <= 1/2 keeps 0 <= C <= 1 after every sweep, in 2-D and 3-D, for a divergence-free velocity and uncut cells. Each cell gains at most the total inflow of the step, which is at
  most S, and the frozen flag gives it room for 1/2.
- corrects: the statement of the entry "WY advection CFL default corrected to Weymouth's proven 3D bound 0.25" (2026-08-30) that 0.25 per face is the proven 3-D bound and 0.5 the
  2-D value. The bounds per face are 1/4 in 2-D and 1/6 in 3-D. What stays of that entry: the default 0.25 of the face cap and the inclusive comparison. We did not read the thesis
  for this, so the entry says nothing about what eq. A.33 states.
- limit: not proved are (i) in 3-D, a pure cell outside the band with S > 1 (constructed with free fluxes; no case with PLIC fluxes known; in 2-D the band is enough);
  (ii) cut cells, the shifted momentum volumes and phase change, where the same limit is applied. A residual divergence eps adds at most |eps|/2 per step.

### Wall-band "1/h amplitude growth" was a unit artifact, not a real localization signal
- area: flow
- source: collocated-second-order-verdict.md:36-39
- decided: undated
- status: superseded
- quote: |
    - Wall-band localisation: test failed 3 ways — the "1/h amplitude growth" was a UNIT ARTIFACT
      (cell-unit runs have ⟨u⟩∝R²; normalised, near-wall diff DECAYS ~h^0.5–1; Frank caught it);
      band share crosses a zero of ⟨ΔFlux⟩ at R≈16; elliptic smearing means response-localisation
      ≠ cause-localisation anyway.
- rejected: the "1/h amplitude growth" reading as evidence of wall-band localization
- why: it was a unit artifact of cell-unit runs (⟨u⟩∝R²); properly normalised, the near-wall difference decays

### Weak efficiency must be computed from per-GPU throughput, not raw step time
- area: flow
- source: channel-scaling-rebenchmark.md:208-209
- decided: undated
- status: settled
- quote: |
    - cells/GPU can't be constant (3-D power-of-2 refinement moves cells in 8× steps) → ±8 % →
      **weak efficiency computed from PER-GPU THROUGHPUT**, which corrects it exactly.
- rejected: computing weak efficiency directly from step time when cells/GPU varies ±8%
- why: 3-D power-of-2 refinement can't hold cells/GPU exactly constant

### Weak-scaling ladder must refine a fixed physical box, not grow box length at fixed cross-section (methodology correction)
- area: flow
- source: channel-scaling-rebenchmark.md:156-168
- decided: 2026-08-10
- status: superseded
- quote: |
    **★★ ROOT CAUSE FOUND 2026-08-10 (user's question: "how do the settings compare to the example?") —
    MY WEAK LADDER WAS THE WRONG ONE. `refine` mode is the fix (peclet-examples 70a0704).**
    - The production script `examples/wall-bounded-turbulence/snellius_gpu.slurm` scales the DNS by
      **REFINING A FIXED PHYSICAL BOX** 4πH×2H×(4/3)πH: `GNX=round(2π·GNY)`, `GNZ=round(2π/3·GNY)`,
      Δ+=360/GNY. Its presets: GNY=240 (Δ+1.5, 182 M) 1 node, 288 (314 M) 2 nodes, 360 (614 M) 3 nodes.
      **More GPUs buy a FINER DNS of the same channel — never a longer one.**
    - My sweep froze the cross-section and grew GNX only → aspect x/y went **1.6 → 51** vs the physical
      **6.3**; at np1 the box was a QUARTER of the MKM length, at np32 EIGHT TIMES it (Lx+ 18432).
      Pressure iters track the elongation, not the rank count...
- rejected: growing GNX only at a fixed cross-section to weak-scale the channel (my original sweep)
- why: elongation (aspect 1.6→51 vs physical 6.3) made pressure iterations track box elongation, not rank count — an invalid weak-scaling measurement

### What was disproved in the agglomerated-bottom investigation
- area: flow
- source: agglomerated-bottom-ibm-fix.md:29
- decided: 2026-08-13
- status: settled
- quote: |
    **What was disproved:** solid-rhs deposits from restriction (measured exactly 0 — fine solid
    residuals are identically 0 and every child of the bottom's solid cells was solid); sliver rows
    from the `dc != 0.0` vs `ac < 1e-30` threshold mismatch (no tiny diags in practice — but the
    mismatch still exists in code); multi-component pockets on random_spheres (1 component; the
    per-component projector matters for other geometries/coarser bottoms).
- rejected: solid-rhs deposit contamination, sliver-row threshold mismatch, and multi-component pockets as causes for THIS case
- why: each measured directly and found not to be the (or a significant) contributor on random_spheres

### bcStencilPath() and implicitAdv() must agree with the actual solver in use
- area: flow
- source: momentum-solve-residual-stop.md:21
- decided: undated
- status: settled
- quote: |
    (1) `bcStencilPath()` and `implicitAdv()` decide RHS treatment AND
    the advection scheme — they must agree with the solver used; turning the MG on used to flip
    advection to explicit (two 1e-11-converged solves 3e-4 apart = different equation, not a
    solver bug).
- rejected: none stated
- why: "two 1e-11-converged solves 3e-4 apart = different equation, not a solver bug"

### cylinder-vortex-street dropped from the gallery; confirmed flow bug pins the fix location
- area: flow
- source: peclet-examples-gallery.md:106-118
- decided: undated
- status: settled
- quote: |
    `cylinder-vortex-street`
    DROPPED — CONFIRMED peclet.flow bug: immersed solid + inflow/outflow broken 3 ways:
    (a) `set_pressure_geometry()` after `set_solid()` SILENTLY WIPES the solid (order-
    dependent, →uniform flow no wake); (b) `cutcell_pressure=False` leaks no-slip (|u|~0.6
    inside solid); (c) `cutcell_pressure=True`+inflow/outflow → NaN. ... **NEXT session: (a) fix inflow/outflow+solid in peclet.flow (localized
    to setSolid openness composition, flow_ibm.hpp ~340-377); (b) ship cylinder wake via
    periodic body-force on GPU (D~30-40, probe wake FFT for St); (c) render BFS on GPU.**
- rejected: shipping a sub-resolution "steady" wake result (would misrepresent physics)
- why: three concrete bugs in immersed-solid + inflow/outflow composition; a low-res wake would misrepresent physics (real cylinder sheds by Re47)

### fillPorousEpsGhosts: mirror-around-1 at inflow/outflow, zero-gradient at walls — one policy for RHS/coeffs/residual
- area: flow
- source: porous-cfddem-cuda-two-bugs.md:36
- decided: 2026-07-09
- status: settled
- quote: |
    FIX: `fillPorousEpsGhosts()` = ONE policy for RHS/coeffs/residual: mirror-around-1 at inflow/outflow (face-mean eps == 1: prescribed inflow velocity IS the superficial velocity — Kuipers/MFIX distributor contract), zero-gradient at walls; called BEFORE divergOpenEps in project() + in maxPorousResidual.
- rejected: reading eps ghosts in three different states across RHS/coeffs/residual
- why: "prescribed inflow velocity IS the superficial velocity — Kuipers/MFIX distributor contract"

### flow's grid is isotropic unit spacing with no wall-normal stretching
- area: flow
- source: channel-dns-isotropic-grid.md:14
- decided: undated
- status: settled
- quote: |
    `flow` uses **isotropic unit spacing dx=dy=dz=1**, NO stretching (`flow_bindings.cpp:472` `get_spacing`
    "always unit on this grid"; RB example line 117 "Grid units: dx=1"). Physical scale enters only via ν,
    f, dt and cell counts. So you CANNOT coarsen wall-parallel independently of wall-normal → channel grid
    is isotropic in wall units.
- rejected: wall-normal grid stretching
- why: "none stated" (stated as a hard solver constraint)

### get_ox/oy/oz are openness fields, not origin aliases — NAMING.md correction
- area: flow
- source: suite-quality-plan-1-0-0.md:101-102
- decided: 2026-09-08
- status: superseded
- quote: |
    **Traps found:** flow `get_ox/oy/oz` are OPENNESS FIELDS, not origin aliases (NAMING had it
    wrong; gallery uses them as arrays).
- rejected: NAMING.md's earlier classification of get_ox/oy/oz as origin aliases
- why: "gallery uses them as arrays"

### poiseuille-ibm reframed: flat-wall cut-cell IBM is pointwise exact, not a 2.8% error case
- area: flow
- source: peclet-examples-gallery.md:48-50
- decided: undated
- status: superseded
- quote: |
    1. `poiseuille-ibm` — flat-wall cut-cell IBM is POINTWISE EXACT (~1e-7, both meshes);
       the old "2.8% error" was a metric artifact (u.max vs continuum peak; walls at
       half-integer put the centre between nodes). Reframed as an exactness demo.
- rejected: the old "2.8% error" framing of flat-wall cut-cell IBM accuracy
- why: it was a metric artifact (comparing u.max vs continuum peak, with walls at half-integer nodes)

### rtol rule: max(1e-8, C·eps·0.18N²·Δρ/ρ) — later re-stated as a lower bound, not an achievability guarantee
- area: flow
- source: vof-campaign.md:289-292, 319-327
- decided: 2026-08-31 / 2026-09-01
- status: superseded
- quote: |
    **κ(A) ≈ 0.18·N²·contrast** (×4 wall-bounded), exactly linear in contrast, quadratic in N.
      ⇒ ratio 1000 @256³: κ≈1.2e7, fp64 limit ~1e-9, so **a fixed rtol 1e-8 is already near the
      arithmetic limit and impossible at 512³ or ratio 1e4**. Use
      `rtol = max(1e-8, C·eps·0.18N²·Δρ/ρ)`.
    ---
    **⚠ κ CLOSURE HAS A VALIDITY BOUNDARY (2026-09-01): holds 192³–384³, BREAKS BY 768³.** [...]
      **CONSEQUENCE FOR US: our `rtol = max(1e-8, C·eps·0.18N²·Δρ/ρ)` rule inherits this — it is a
      lower bound on what to DEMAND, not a prediction of what is ACHIEVABLE. Above ~384³ measure
      the attainable residual; never use the law to dismiss a measured floor.**
- rejected: treating the κ formula as a prediction of achievable residual at all N
- why: "their 768³ probe floored at 3e-4 = 3 orders above the eps·κ prediction"

### sdflow accuracy resolved; default cut-cell RB-GS path matches Zick & Homsy; velocity-MG (not pressure) was the drift source
- area: flow
- source: suite-distributed-status.md:268-283
- decided: 2026-06-11
- status: superseded
- quote: |
    **(c) Accuracy: RESOLVED (2026-06-11) — both codes are CORRECT.** ... **sdflow's DEFAULT path (`galerkin=False`, direct cut-cell RB-GS pressure) matches Z&H
    to <0.05% at N=128 across φ=0.064–0.343, clean grid convergence, agreeing with pnm to 4 digits.**
    sdflow's cut-cell IBM is correct & grid-convergent. **CORRECTION (2026-06-11, later same day): the
    "+4% drift at N=128" is the VELOCITY-diffusion multigrid, NOT the pressure.** I first blamed the
    Galerkin *pressure* path, but it was a confound — every drifting run also had `set_velocity_multigrid`
    on. Isolating one solver at a time on the SC sphere at N=128 (Z&H K=4.292): velocity RB-GS +
    pressure-{RB-GS, const-MG, Galerkin-MG, rediscretized-MG} **ALL give 4.292** ... but
    **velocity-MG + pressure-RB-GS gives 4.4415 (+3.5%)**.
- rejected: the earlier attribution of the +4% drift to the Galerkin pressure path
- why: isolating solvers showed the pressure coarse operator only changes iteration count; the defect was in `setDiffusionCoarse`'s geometry-blind const-coeff velocity coarse operator

### sdflow-vs-pnm_backend "efficiency gains" correction — internal only, not a real speed gap
- area: flow
- source: suite-distributed-status.md:264-269
- decided: 2026-06-11
- status: superseded
- quote: |
    **sdflow vs pnm_backend reality-check (2026-06-11, doc `cfd-gpu/doc/sdflow_pnm_parity.md`).** IMPORTANT
    corrections: (a) the big "efficiency gains" reported during sdflow development (reductions ~96×, etc.)
    were **sdflow-internal**, NEVER vs pnm_backend — don't imply sdflow beats production from those. (b)
    **Speed is NOT a real gap:** with the SAME numerics (simple RB-GS, no MG/PCG) sdflow ≈ pnm_backend
    (16.1 vs 15.4 ms/step); the 1.5–3× "slowdown" I'd shown was sdflow's over-engineered defaults
    (Galerkin MG + PCG to rtol=1e-9 *every* step — absurd for a steady march).
- rejected: implying sdflow's internal speedups meant it beat production pnm_backend
- why: the 1.5-3x apparent slowdown was sdflow's own over-engineered defaults, not a real numerics gap
- conflict: none

### set_exact_crossings and set_openness_override remain single-rank-guarded (v1 scope exclusions unchanged)
- area: flow
- source: flow-ghost-projection-mpi-plan.md:17
- decided: 2026-07-23
- status: settled
- quote: |
    Still single-rank-guarded (inner-sized wrap-access study inputs): `set_exact_crossings`, `set_openness_override`. v1 exclusions unchanged (porous/varRho/domain-BC/Chebyshev).
- rejected: extending this MPI landing to cover set_exact_crossings/set_openness_override or the v1-excluded modes
- why: none stated

---

### set_face_interp(9) hybrid (aperture projection + gpCenterGrad) is the throat-safe collocated scheme
- area: flow
- source: flow-ghost-projection.md:115
- decided: 2026-07-18
- status: settled
- quote: |
    THE throat-safe collocated scheme =
    **set_face_interp(9)** "cutcell-ghost hybrid": mode-0 aperture projection verbatim (throttles,
    symmetric MG-PCG, no guard) + gpCenterGrad for predictor/cell-correction only. RCP monotone
    −13.0/−8.6/−6.2% at Ng=32/44/56 toward the stag-cutcell reference; Z&H −0.04..−0.10% band (NOT
    clean 2nd order ...) but 7-20× below mode-0.
- rejected: pure collocated ghost projection (mode-0 with gpCenterGrad only) for tight-throat porous media — it inherits the throat defect
- why: "collocated ghost DOES inherit the throat defect ... its raw RCP numbers look deceptively good ... CANCELLATION of throat inflation against the collocated under-shoot, don't trust it on tight throats"

### set_ghost_projection(True) must be called before set_solid
- area: flow
- source: flow-ghost-projection.md:33
- decided: undated
- status: settled
- quote: |
    API: `set_ghost_projection(True)` BEFORE `set_solid`; guards throw for porous/varRho/domain-BC/
    Chebyshev/collocated-nonzero-face-interp
- rejected: none stated
- why: none stated (API contract)

### set_pressure_warmstart(True) diverges on the steady Stokes march; bench default is WARMSTART=0
- area: flow
- source: porous-scaling-benchmark.md:106-109
- decided: undated
- status: settled
- quote: |
    **OPEN BUG found**: `set_pressure_warmstart(True)` DIVERGES on the steady Stokes march (192³ bed,
    k → -1.7e+120 by step 400; warmstart=0 converges in 115 steps). Bench defaults WARMSTART=0.
    Not investigated — flagged to Frank.
- rejected: set_pressure_warmstart(True) as a benchmark default
- why: it diverges on the steady Stokes march

---

### ⚠️ UNRESOLVED — interstitial vs superficial drag normalisation
- area: flow
- source: ibm-accuracy-sphere-validation.md:45-50 and :110-112
- decided: undated
- status: uncertain
- quote: |
    l.45  "our `K` (=Zick&Homsy) is **INTERSTITIAL**-referenced; the literature (vdH/Tenneti/van
          Wachem) reports the **SUPERFICIAL total drag F̄_D=(1−φ)·K**"
    l.110 "report K normalized by SUPERFICIAL velocity (=Z&H, →1 dilute); vdH/Beetstra F is
          INTERSTITIAL so K_vdH=F/(1−φ)"
- rejected: nothing — these two statements in the SAME note assign Zick-Homsy and vdH to OPPOSITE
  conventions. Both observe that the dilute limit hides the difference ("the trap").
- why: unresolved. Decides a (1−φ) factor on published permeabilities (porous-scaling study,
  RingBed, gallery pages). Found during the 2026-09-10 harvest. **Do not rely on either reading
  until settled.**

### Published parallel-scaling iteration count is 4.0, not the earlier 12.2
- area: flow
- source: parallel-scaling-study.md:119 vs :158 — resolved against peclet-examples d359a00
- decided: 2026-08-10
- status: settled
- quote: |
    The note carries TWO blocks each marked "FINAL PAGE PUBLISHED": e861010 (2026-08-09) reporting
    "iters pinned 12.2", and d359a00 (2026-08-10) reporting "decomp iters FLAT 4.0 at every rank".
    Resolved 2026-09-10 against the published page itself: peclet-examples commit d359a00
    ("final page — all results re-measured on the current solver") reports 4.0 at every rank count
    in the results table and in the prose.
- rejected: the e861010 figures (12.2), which predate the stale-ghost V-cycle residual fix
  (flow 5d77deb) that lowered iteration counts and made them decomposition-independent
- why: the later block was re-measured after the decisive fix and matches the published page

### Double operator storage is the DEFAULT (SCALING_ISSUES #1 closed by decision)
- area: flow
- source: flow/CMakeLists.txt:48-72 — maintainer decision 2026-09-11
- decided: 2026-09-11
- status: settled
- quote: |
    `PECLET_FLOW_OPERATOR_DOUBLE` defaults to ON. Float operator storage silently breaks A*1 = 0 at
    high multigrid contrast — it fails with no error, and the porous path's default MG-PCG was
    reporting a non-finite preconditioner on 2 of 5 steps, deterministically (QUALITY_PLAN.md:371).
    P1 (2026-09-01) measured the cost of being wrong: RCP bed at rtol 1e-8 — float 24/33/CAPPED
    iterations, div 4.51e-06; double 14/14/28, div 9.51e-12. ~12% step time is the price of a
    default that cannot silently invalidate a dense-bed run. Opt out with
    -DPECLET_FLOW_OPERATOR_DOUBLE=OFF, which now emits a CMake WARNING.
- rejected: (a) leaving float as the default and documenting the limitation — rejected because the
  failure is SILENT, so documentation does not protect a user who never sees it; (b) the
  double-DIAGONAL fallback, which remains retired — it converges to the float-face operator rather
  than the true one and separated 65x on divergence (P1, DIAGRESUM vs exact)
- why: a clean-break 1.0.0 must not ship a default configuration that can silently produce wrong
  dense-bed results
- consequence: this changes numerics in the default build. Regression state hashes and
  `perf_baseline.json` must be re-blessed, per the standing rule that changing a numerics-affecting
  default re-blesses bed references and is itself a decision.

### The np>1 VoF colour parity gates gate conservation, not the pointwise field
- area: flow
- source: tests/kokkos_mpi/test_vof_bc_mpi.cpp, tests/kokkos_mpi/test_vof_collocated_mpi.cpp —
  work order docs/wo_vof_mpi_parity_gates.md, carried out 2026-09-14
- decided: 2026-09-14
- status: settled
- quote: |
    `vof_bc_mpi_np2` asked the VoF colour field to match a single-rank reference to 1e-11 after 40
    coupled steps. It cannot: the colour is NOT a Lipschitz function of the velocity. `mycNormal`
    (core/vof/plic.hpp) selects between the centred and the Youngs candidate with a strict
    comparison, `if (fabs(mm[cn][cn]) > t0) cn = 3;`, and at a near-axis-aligned interface the two
    candidates carry the same dominant component, so that comparison is an exact tie.

    Traced on the failing face (packing case, cell (15,0,0), x-face, step 1): the two runs' 3x3x3
    colour stencils agree to 1.4e-17 (1-2 ulp); the centred candidate scores 0.99986893026188128
    against Youngs' 0.99986893026188106 at np=2 (one ulp apart, Youngs wins) and
    0.99986893026188106 against 0.99986893026188106 single-rank (equal, so `>` is false and the
    centred one wins). The two winners differ by 2.9e-06 in their transverse components; the slab
    volume of that face moves by 4.795e-09, and two adjacent cells part by +/-4.795e-09, equal and
    opposite. ONE ULP in, 4.8e-09 out.

    It was therefore a coin toss, not a measurement. Over 24 (ranks, threads) pairs: np=1 bitwise
    at 1..16 threads; np=2 flips at 2..16 threads and not at 1; np=4 flips at 2, 3, 4, 6 and 12
    threads but NOT at 1, 8 and 16 — which is the only reason `vof_bc_mpi_np4` passed on the
    48-core box while np2 failed, and why CI (4 CPUs) saw neither.

    The VoF path itself is decomposition-EXACT: the new `packing-kin` case drives the same composed
    cut-cell x open-boundary scene with a prescribed 3-D velocity and is bitwise at np=2 and 4 and
    at 1..16 threads. Under `step()` every field the solver carries agrees at the allreduce floor
    (u,v,w and their ghosts to 1.4e-14; p to 1.4e-13 on |p|=1.9e2).

    So the gates moved: pointwise colour to 1e-6 (a bound on the field going WRONG), the
    reduction-floor content to a new SIGNED-SUM gate at 1e-11 relative (a difference that cancels is
    colour moved, one that does not is colour created), and the exactness to the new bitwise
    kinematic case. Verified by injection: deleting the WO-F owner rule gives 1.000e+00 pointwise
    against 1e-06 and 5.141e+02 signed-sum against 3.886e-08.

    The same reasoning retired `vof_collocated_mpi`'s `d(iters) <= 1` lockstep gate. `hydro-z` is a
    REST STATE (converged |uf| 1.9e-13 on |P| 1.2e+03), so the pressure solve's r0 is the round-off
    of the hydrostatic balance, not a physical residual, and differs between decompositions by an
    O(1) RELATIVE amount: the V-cycle count is a random walk, not a shifted copy. Measured over 20
    steps at np=2 the sequences part at ten steps, by one at nine and by two at step 11 (10 vs 12),
    and whether the worst gap is one or two depends on the OpenMP thread count alone (one at 1, 4,
    8; two at 2, at both np=2 and np=4). The gate became the COST ENVELOPE — worst step within one
    V-cycle of the reference's worst, total within one V-cycle per step — with np=1 keeping its
    exact zero.
- rejected: (a) loosening 1e-11 to a number above today's 3.174e-09 — it would have been fitted to
  one sample of a coin toss and would fail again at a different thread count; (b) `d(iters) <= 2`
  for the collocated gate, same objection — the random walk produces a 3 eventually; (c) adding
  hysteresis to `mycNormal`'s estimator selection so the tie breaks stably — it changes numerics in
  `core` for every VoF consumer to make a test pass, and it only MOVES the discontinuity rather
  than removing it; the selection discontinuity is intrinsic to MYC as published; (d) pinning the
  packing case's pressure rtol to 1e-11 (the work order's leading hypothesis) — measured irrelevant:
  the velocity and pressure fields already agree to 1.4e-14, ten thousand times tighter than the
  gate, and the colour difference is not proportional to any tolerance
- why: a gate must assert something the code can deliver. The pointwise max-norm of a PLIC colour
  field is a discontinuous functional of the data; conservation, cancellation and the kinematic
  transport are not, and they are what a decomposition defect actually breaks
- consequence: no numerics changed — `git diff` touches `tests/kokkos_mpi/` only. The suite-wide
  rule this establishes: **do not gate a max-norm parity across decompositions on a field produced
  by a branch-selecting reconstruction (PLIC/MYC, slope limiters, ENO/WENO stencil choice).** Gate
  the conservative content, and gate exactness on a kinematic case where no reduction enters.

### The velocity V-cycle is the DEFAULT momentum solver, at every rank count and every block size
- area: flow
- source: user decision in session; benchmarks/momentum-solver (peclet-examples)
- decided: 2026-09-15
- status: superseded (same day, by the condition-number rule below — the block-size half
  stands; the 'whenever a solid is present' half does not)
- supersedes: "AUTO velocity MG under MPI below PECLET_FLOW_VMG_AUTO_CELLS=65536 cells/rank and
  np>1" (2026-09-02, momentum-solve-residual-stop.md:32)
- quote: |
    "Make V-cycle default for momentum. I do not care that much if numbers shift, as long as the
    shift is an improvement."
- rejected: (a) KEEPING the 2026-09-02 rule — red-black Gauss-Seidel by default, V-cycle only below
  65536 cells/rank and only at np > 1; (b) merely RETUNING that threshold upward; (c) a global-cell
  floor as the small-problem guard; (d) leaving single-rank and non-MPI builds on red-black.
- why: |
    The 2026-09-02 rule had the SIGN OF THE EFFECT BACKWARDS. It switched the V-cycle on where
    blocks were SMALL, but a pinned-solver re-run of the 1.0.0 scaling ladder (384^3 cut-cell bed,
    Snellius) shows the V-cycle faster at EVERY rung of BOTH ladders with its margin LARGEST at the
    BIGGEST blocks: Genoa 1.96x at 2.36 M cells/rank, 2.23x at 147 k, 1.66x at 74 k; H100 2.19x on
    one GPU at 56.6 M cells/rank, 1.81x on four. Retuning the threshold (b) cannot express "always"
    and would have preserved a rule whose premise is false.

    Red-black was not merely slower: it ran at its iteration cap (velIters_ = 200 sweeps per
    component) on EVERY rung of both ladders, so it was not converging. The V-cycle takes 9.7
    cycles, rank-independent. The 3.7e-07 cross-configuration disagreement in the 1.0.0 deposit's
    gate table is exactly this — a capped solve against a converged one.

    The small-problem guard is stated in per-rank block EXTENT (16 cells on the shortest axis), not
    in global cells (c), because extent is what decides whether a hierarchy can be built at all: a
    block that cannot coarsen makes the V-cycle degenerate to its bottom smoother and add only
    setup. It costs one MPI_Allreduce per geometry build, never per step, so every rank reaches the
    same decision.
- evidence: |
    ACCURACY IS UNCHANGED, verified rather than assumed. This register carried
    "sdflow accuracy resolved; ... velocity-MG (not pressure) was the drift source" (2026-06-11,
    +3.5 % against Zick & Homsy at N=128), marked superseded after the clean-fluid exclude mask
    fixed it. That flag was re-tested before the flip rather than trusted. Z&H SC drag factor,
    old default -> new, N=64:
      phi=0.125  K_ZH 4.292   4.291 (-0.02 %) -> 4.291 (-0.02 %)
      phi=0.343  K_ZH 15.400  15.394 (-0.04 %) -> 15.394 (-0.04 %)
    verify_poiseuille_flow PASS, worst node error 1.7e-08. Gates: tests/kokkos_mpi 106/106,
    tests/kokkos 45/45. The MPI battery also ran FASTER (chunk 1: 109 s -> 66 s).
- consequence: |
    Numbers shift for any IBM run that was on the red-black default — by the momentum tolerance,
    in the direction of the converged answer, and about 2x faster. The 1.0.0 scaling deposit's
    figures are therefore a record of the OLD default and are labelled as such in its 2026-09-15
    addendum. set_velocity_multigrid_auto(65536, 1 << 23) reproduces 1.0.0 exactly; (0) disables
    the V-cycle; an explicit set_velocity_multigrid() still wins over everything.

    NOT CHANGED: the all-fluid domain-BC path, which never reaches this rule (it fires from
    set_solid). No evidence was gathered there, so it keeps red-black.

### Every VoF consumer is TOLD what a pure cell is; none decides on its own
- area: flow
- source: this session (curvature HF collapse), flow `633a144`, core `kHfPureEps`
- decided: 2026-09-15
- status: settled
- quote: |
    `enable_vof` runs the advector at `wispEps = 1e-8` (WO-R2 item 4). A cell the advector calls
    pure is fluxed ALGEBRAICALLY and never reconstructed back onto exactly 1.0, so the colour field
    legitimately carries bulk cells at `1 - O(1e-9)`. Any consumer that judges purity at its OWN,
    tighter tolerance disagrees with the field it was handed — and the disagreement is silent.
- rejected: |
    (a) letting each consumer keep a private purity constant (what the height function did: a
    hard-coded 1e-10, two orders tighter than the advector);
    (b) reverting `enable_vof` to `wispEps = 0` — that restores the HF tier but reinstates the
    drained-open-domain failure WO-R2 exists to stop (`sum C` -> -inf -> NaN in three steps);
    (c) clipping the colour field onto exactly [0, 1] — rung V1 refuses to clip on purpose, so
    that conservation closes to round-off with nothing hiding the error.
- why: |
    Measured twice, the same mechanism both times. Phase change hit it first (`633a144`): the
    Scriven bubble diverged at 48 % R(t) error because phase change judged interfaces at 1e-12
    while the advector used 1e-8; the fix was `pcEffInterfaceEps() = max(own, wispEps)`.
    The height-function cascade was the same class of consumer and was missed. On the mode-2
    droplet (48^3, R = 8, mu = 0.0025, 2.5 periods) the HF tier fell from 790 cells to 134
    (37 % -> 89 % PLIC fallback) as 425 bulk cells drifted into the band between 1e-10 and 1e-8,
    and the fitted damping rate came out 1.029e-3 against 1.460e-3 — 30 % low.

    It degrades SILENTLY and progressively: a fallback is a valid answer, so nothing fails, no
    test goes red, and the curvature simply gets worse the longer the run goes. That is why the
    contract is now pinned by a gate (`test_vof_curvature` gate H) rather than by a comment.

    The drift is BOUNDED by `wispEps` — 425 of the 429 drifted cells were inside 1e-8, because a
    cell that drifts past it becomes mixed again and gets reconstructed. So matching the tolerance
    is a complete fix, not a threshold chase.
- consequence: |
    `core`'s `hfColumnHeight` takes a `pureEps` (floored at `kHfPureEps = 1e-10`, defaulted so
    every existing caller is bit-identical); `VofCurvature::pureEps` and
    `VofInterfaceArea::pureEps` carry it; `Solver::computeVofCurvature` sets it from
    `vofAdv_.wispEps` AT THE POINT OF USE, because `set_vof_wisp_eps` and `enable_phase_change`
    both move `wispEps` after `enable_vof` and a cached copy would go stale.

    Numbers move for any surface-tension run: curvature on the affected cells switches from the
    PLIC-volumetric fallback to the height function, which is the more accurate branch. Runs with
    `wispEps = 0` (the standalone advector's default, and `enable_phase_change`) are bit-identical.

### The momentum solver is chosen by the operator's CONDITION NUMBER, and the rule names no geometry
- area: flow
- source: user directive in session; measured on a domain-BC channel and the 384^3 cut-cell bed
- decided: 2026-09-15
- status: settled
- supersedes: the entry above (V-cycle whenever a solid is present, 2026-09-15, hours earlier)
- quote: |
    "I do not like very much that schemes differ based on no-solid. IBM can also be used to sculp
    the geometry. Try if velocityMG also performs well for case 1. If so, make the solver more
    aligned."
- rejected: (a) selecting on whether an immersed solid is present — the rule as first landed; IBM
  is a way of SCULPTING GEOMETRY, so the same physical problem could get two different momentum
  solvers depending on how its walls were expressed; (b) the V-cycle unconditionally, which is a
  0.86x REGRESSION at D = 0.25 where the smoother already converges in 20 sweeps; (c) keeping
  red-black for the no-solid path on the grounds that it had no evidence — the evidence was
  cheap to get, and getting it found a segfault.
- why: |
    The criterion is now kappa = 1 + 4 dt mu (w_x + w_y + w_z) / rho, the Gershgorin condition
    number of the implicit-diffusion operator (= 1 + 12 D isotropic, metric-correct anisotropic).
    V-cycle at kappa >= 13, red-black below. That is the quantity that decides whether a smoother
    suffices, and it is a property of the TIMESTEP -- not of the mesh, and not of whether the
    walls came from an SDF or a boundary condition.

    THE THRESHOLD IS A CORRECTNESS ONE, NOT A TUNING ONE. Channel with domain BCs, no solid:
      D          0.25   0.50   1.00   2.00   4.00   6.00  12.00
      V-cycle x  0.86   0.87   1.04   1.34   1.88   1.84   1.55
      RB-GS it     20     35     59    107    189    200    200   (velIters_ = 200 is the cap)
      RB-GS res 4e-11  7e-11  1e-10  8e-11  4e-10  7e-08  8e-06   (target 1e-10)
    Below D ~ 1 the hierarchy is pure overhead; above D ~ 4 red-black stops MEETING ITS TOLERANCE.
- evidence: |
    Also fixed a PRE-EXISTING SEGFAULT this investigation surfaced: vmg_.init() was reachable only
    from set_solid, so set_velocity_multigrid(True) on a configuration with no immersed solid built
    a zero-level hierarchy and crashed on the first solve. Reproduced on the pre-change build, so
    it predates the work. The velocity-MG hierarchy needs nothing from the solid.

    The decision also moved to the head of the first step(), where dt/mu/rho are final; taking it
    at set_solid time read a dt the caller need not have set yet, which for a condition-number
    criterion is a live bug rather than a latent one.

    Gates: tests/kokkos_mpi 106/106, tests/kokkos 45/45, Zick & Homsy unchanged to 4 digits
    (4.291 at phi=0.125, 15.394 at phi=0.343), verify_poiseuille_flow PASS at 1.7e-08, and the
    384^3 D=6 bed still selects the V-cycle.
- consequence: |
    Runs at D < 1 that the earlier same-day rule would have put on the V-cycle stay on red-black,
    which is faster there. Runs with no immersed solid now reach the rule at all. The 1.0.0
    scaling deposit is unaffected: its bed runs at D = 6.

### Solid cutting an OPEN domain face is FIXED, not rejected — but a sealed inlet pocket IS rejected
- area: flow
- source: SCALING_ISSUES #3 work order; flow/doc/cutcell_openbc_convergence.md
- decided: 2026-09-16
- status: settled
- quote: |
    "Fix it, or reject the configuration with a clear error — the issue states explicitly that
    rejecting is legitimate, but that 'should be a decision, not the current silent stall.'"
- rejected: (a) rejecting the configuration outright, which the work order allowed; (b) fixing only
  the SDF ghost; (c) extending the SDF ghost by MIRROR, or by LINEAR extrapolation, rather than
  constant; (d) leaving the porous coefficient path on the literal 1.0 behind a runtime rejection.
  In detail:
    (a) REJECTING the configuration outright ("solid may not touch an inflow/outflow face"), which
    the work order allowed. A partially blocked inlet is a physically reasonable thing to want, and
    both defects turned out to be ordinary bugs with local fixes — an aperture computed from a ghost
    that had been teleported from the far side of the domain, and a boundary row that overwrote that
    aperture with 1.0. Neither is a limitation of the discretization, so there was nothing to
    reject.
    (b) Fixing only the SDF ghost. That makes the outlet aperture honest and thereby EXPOSES the
    second defect: the Dirichlet row still says 1.0, the constraint now says 0.59, and the projected
    divergence plateaus at 6.7e-03 instead of falling to 3e-09. The two had to land together — which
    is also why the outlet half looked healthy before: a wrapped ghost made the aperture come out
    ~1 too, so operator and constraint agreed while both were wrong about the geometry.
    (c) Extending the SDF ghost by MIRROR (what a free-slip face does) rather than constant. The
    mirror is what a symmetry plane asserts about the geometry; an inlet or an outlet asserts
    nothing, and the constant normal extension is the reading that makes the boundary face's
    aperture the fluid fraction of the boundary plane itself. LINEAR extrapolation
    (s_ghost = 2 s_0 - s_1) was also rejected, although it is the higher-order estimate of the SDF
    ON the boundary plane where ds/dn != 0: an SDF is not linear along the normal near a curved
    feature (for a sphere centred on the plane ds/dn is exactly 0 there, so constant is EXACT and
    linear is wrong), extrapolation can flip the sign across a thin gap, and the order-1 aperture
    model it feeds is itself first order.
    (d) Leaving the POROUS coefficient path on the literal 1.0 with a runtime rejection for that
    combination. Widening the three porous builders by one index along each axis costs three
    characters each and puts their Dirichlet face on the same formula as every inner face.
- why: |
    Defect 1: `setSolidUploadSdf` fills the extended block by a PERIODIC gather and only free-slip
    faces were repaired afterwards, so the SDF a non-periodic boundary face sees came from the
    opposite side of the domain. `ccFaceOpen` samples AT the face, so that ghost decides the
    boundary-face aperture: a solid cell against the inlet (sdf = -0.73) was handed a fully OPEN
    inflow face, the prescribed inflow was counted into it, and its pressure row is entirely closed
    -- 0*p = U, an inconsistent row. No Krylov driver and no MG depth solves an inconsistent
    system, which is exactly why the field evidence showed FCG capping, Chebyshev NaN-ing and
    divergence at MGLEVELS <= 2 and why the agglomerated bottom was (correctly) exonerated.
    Defect 2: `CutcellMG::applyBoundaryOpennessFrom` wrote the literal 1.0 over the Dirichlet
    outlet face on every level. That is right when the outlet is clear of solid and wrong when it
    is cut -- the operator and the divergence constraint then disagree by (1 - aperture) and the
    projection pushes mass out THROUGH SOLID. Silently wrong, which this project ranks worse than
    visibly broken.
    The fix for defect 2 is not new machinery: WO-R2 item 1 already solved the identical problem
    for the variable-density coefficient (the LOW domain face is an inner index the caller wrote,
    the HIGH one is a ghost index the periodic fill wraps, so save / restore / coarsen it). It is
    generalized here from that coefficient to the openness itself, and
    `set_outflow_operator_coefficient(False)` stays the ablation back to the literal 1.0.
    What IS rejected: a cell whose pressure row is entirely closed but which a prescribed inflow
    still feeds. That is a pocket of fluid the solid seals off from the domain, opening only onto
    the inlet -- a physically impossible thing to ask of an incompressible fluid whatever the
    discretization, so `checkSealedInflowCells` throws at set_solid time naming the face and the
    count. Before defect 1 was fixed this condition fired on ordinary geometry; it now takes a
    deliberately sealed pocket.
- also: |
    A THIRD defect, found while gating the fix distributed and made visible by the second fix. Ghost
    indices along an axis are 0..g-1 and ext-g..ext-1, so the LOW domain face of an axis is an inner
    index and the HIGH one is a ghost index; the halo wraps periodically on EVERY axis (the
    decomposition is periodic by construction and the non-periodic conditions are imposed on top),
    so on a rank owning that global face the openness came back carrying the OPPOSITE boundary's
    aperture -- and divergOpen weights the last cell's outgoing flux by exactly that value, so the
    constraint was wrong too. Measured AT np = 1: outlet-cut bed 1.8e-02 from single-rank, inlet-cut
    bed 6.6e-01; 0.00e+00 on all four beds after buildOpennessHighFace re-derives the plane from the
    SDF. REJECTED alternative: keeping a save/restore buffer across the exchange -- set_solid runs
    per step on moving geometry, and the plane is a pure function of an SDF that is already
    exchanged and already domain-extended, so re-deriving it needs no state.
    The same wrap sits on fillVelGhostsTo(..., doOutflow = false), whose whole point is to preserve
    the mass-conserving outflow face the projection wrote (WO-R, gate F2: it has to reach the VoF
    advection). THE TWO HALVES ARE NOT SEPARABLE and the repo already had the gate that proves it:
    tests/kokkos_mpi/test_vof_bc_mpi drives a packing whose last sphere CUTS THE +z OUTLET PLANE
    ({8.0, 8.0, NZ, 3.6}, with that comment on the line) and gates the composed conservation
    identity d sum(eps_eff C) = boundary ledger absolutely. At np = 1, where there is no
    decomposition at all: 1.25e-14 before any of this, 2.46e-02 with the openness half fixed ALONE,
    2.89e-14 with both. An outlet whose openness is its own aperture does not pair with an outlet
    velocity that is still the inlet's; the two used to wrap together and stay mutually consistent
    while both were wrong about the geometry. I had first deferred this half as "a physics path
    with no distributed outlet gate, do not fix blind" -- the gate existed, and the deferral would
    have shipped a broken conservation identity.
    COLLOCATED (2026-09-16, follow-up): no separate fix was needed, and that is a MEASURED result,
    not an assumption. Every part of the fix is in the geometry, which is grid-independent, and the
    pre-fix collocated inlet-cut bed reads 200 iterations / max|div| 1.000e+00 exactly as the
    staggered one does -- the defect was never grid-specific. What was missing was the GATE:
    test_openbc_solid now runs its cases on both grids, and test_vof_bc_mpi gained a `colo-jet`
    conservation case, SolverColocated having had no open-boundary conservation gate at all. Two
    things that look like collocated gaps and are not: the collocated grid's
    maxOpenDivergenceProjected delegates to the clobbering diagnostic, so its number does not fall
    to solver tolerance at a partly blocked outlet (a property of the grid, so the collocated gate
    is the iteration count plus the rejection); and the collocated VoF bridge DOES re-fill the face
    field's ghosts after the projection corrected the outflow face, which looks like the same
    defect -- but the advector's boundary flux does not read that ghost index and the identity
    closes at 1.1e-16. I had hypothesised the opposite and built the gate first; the gate refuted
    it.
    SCOPE of the velocity half: STAGGERED only, and UNREACHABLE on the collocated grid rather than
    skipped -- all three callers passing doOutflow = false return or throw first. There the index in question IS the outflow face and
    holds exactly what bcCorrectOutflow wrote; on the COLLOCATED grid that correction lives on the
    FACE field while fillVelGhostsTo fills the CELL field, whose doOutflow = false means "leave the
    whole ghost BAND alone", so restoring one layer of two would be a third behaviour on a path no
    test covers (no collocated MPI test carries an outflow face). Left exactly as it was -- the
    lesson of the vof_bc_mpi regression applied to itself.
    REJECTED in the repair: restoring the plane over its FULL transverse extent. Its transverse
    ghost rows are legitimately the NEIGHBOUR's inner values, which the exchange has just delivered
    correctly; putting stale local values back over them trades one wrong plane for another. The
    restore covers the INNER transverse range only.
    The third caller, max_open_divergence_projected(), is covered by the same fix; under MPI with an
    outlet it used to return approximately the inlet velocity on every bed, converged or not.
- evidence: |
    Duct 32x16x16, mu=1, dt=0.5, 3 MG levels, MG-PCG rtol 1e-10 cap 200, 8 steps, sphere R=4.3.
    Projected max|div| (max_open_divergence_projected, the residual of the constraint the
    projection actually solved):
      bed                              after      before
      all-fluid duct                   3.0e-14    3.0e-14
      sphere clear of the open faces   4.4e-09    4.4e-09   (byte-identical)
      sphere cutting the OUTLET        3.1e-09    1.6e-09   CONVERGED, AND WRONG (see below)
      sphere cutting the INLET         6.1e-09    200 iters CAPPED, max|div| = 1.0 = U
    The outlet row before the fix CONVERGED: the wrapped ghost handed the outlet an aperture of ~1
    and the Dirichlet row also said 1, so operator and constraint agreed while both were wrong
    about the geometry -- the mass they conserved was leaving THROUGH SOLID. Isolate defect 2 with
    the honest aperture in place, i.e. ablate it on the fixed build: 6.7e-03, plateaued (4.8e-03
    still at 60 steps against 2.5e-09 fixed). That is the assertion the test carries.
    The new test run against the pre-fix build fails on four checks: the inlet bed's cap, its
    divergence, the ablation assertion (the pre-fix outlet is consistent-but-wrong, not
    inconsistent), and the sealed-pocket rejection, which did not exist.
    Distributed (test_openbc_solid_mpi, 32^3, 4 steps): the distributed run reproduces the
    single-rank one EXACTLY at np=1 (0.00e+00 relative on all four beds -- clear, outlet-cut,
    inlet-cut, wall-cut) and to 1e-15 at np 2/4, with the openness fields bit-identical.
    Gates: tests/kokkos 46/46, tests/kokkos_mpi 109/109 (np 1/2/4) -- vof_bc_mpi's composed budget
    among them, back at 2.89e-14 -- Zick & Homsy 4.291 / 15.394 unchanged, verify_poiseuille_flow
    PASS at 1.716e-08.
    A DIAGNOSTIC TRAP found on the way: max_open_divergence() refills the outflow ghost with the
    zero-gradient extrapolation BEFORE measuring, so at a partly blocked outlet it reports how far
    zero-gradient is from the mass-conserving face -- a property of the boundary condition, not a
    solver residual, and it does not decay (1.7e-02 on the outlet-cut bed). The original field A/B
    read that diagnostic. Read max_open_divergence_projected() instead.
- consequence: |
    A bed clear of the open faces is byte-identical, which is what every existing gate runs. Any bed
    that TOUCHES a non-periodic face changes: the aperture there is now computed from the geometry
    instead of from the far side of the domain. That includes wall faces, where the aperture is
    forced to 0 anyway but the near-boundary IBM stencils read the same ghost.
    POROUS runs with an OUTLET change even without solid at that face, and deliberately: the LOW
    outflow face already carried open_f*eps_f*w_f (it is an inner index buildPorousCoeff* writes)
    while the HIGH one was overwritten with the literal 1.0, so the two ends of the same axis were
    treated differently -- the exact asymmetry WO-R2 item 1 fixed for the density coefficient. The
    two are now consistent. There is no CFD-DEM outlet gate to measure the shift against; it is
    bounded by (1 - eps_f*w_f) on the outlet plane and is zero wherever eps = 1 and the drag is
    slack there, which is the usual case.
    The gap that hid this is closed: flow/tests/kokkos/test_openbc_solid.cpp and
    flow/tests/kokkos_mpi/test_openbc_solid_mpi.cpp (np 1/2/4) are the first tests anywhere to call
    setDomainBc together with setSolid with the solid ON an open face. Four existing tests called
    both, but all of them keep the geometry clear of the non-periodic faces.

### init_mpi precedes the geometry; the order is enforced by a raise, not by a rebuild
- area: flow
- source: flow `1e6f278` (initMpi guard), `f41be8f` (test_cellforce_mpi); coupling `30d1c99`; found 2026-09-24 through coupling's np = 4 moving-suspension test
- decided: 2026-09-24
- status: settled
- quote: |
    `set_pressure_geometry` builds the pressure and velocity multigrids, the SDF ghosts and the
    cut-cell overlays for whatever partition exists when it runs. Called before `init_mpi`, that is
    the single-rank partition, and `initMpi` never rebuilt it: each rank solved its own block as an
    independent periodic pressure problem, every PCG converged, nothing reported an error, and the
    result was wrong (np = 4: max|du| 4.05e-2 at max|u| 0.358; np = 1 correct by accident). `initMpi`
    now raises if a geometry already exists (`geometryBuilt_ && !distributed_`); `redistribute()` /
    `rebalance_by_weights` re-enter with `distributed_` set and are unaffected.
- rejected: `initMpi` rebuilding the geometry itself, as `redistribute()` does (a silent rebuild
    would zero any state set between the two calls, and flow already enforces call order where a
    wrong order gives a wrong answer — `set_decomposition` raises after `init_mpi`)
- why: a wrong call order produced a silently wrong distributed answer; an error at the call is the
    only outcome a user cannot mistake for a result

### Volumetric forces at the velocity location; surface forces as control-volume face integrals
- area: flow
- source: flow `1fdee46` (`Grid::atVelocity`, `tests/python/test_cell_force_placement.py`); user refinement 2026-09-25
- decided: 2026-09-25
- status: settled
- quote: |
    VOLUMETRIC forces go where the velocity is defined: a cell-centred volumetric force (force_x/y/z
    — CFD-DEM drag feedback, Boussinesq, rho*g — and the implicit drag coefficient drag_beta, in the
    RHS target AND the operator diagonal) is interpolated to the velocity location: the face mean
    1/2(f(i)+f(i-s_c)) on the staggered grid, the cell value on the collocated grid. SURFACE forces
    (pressure, viscous stress, surface tension, the eps*grad p / buoyancy part of a fluid-particle
    force) take the finite-volume view: integrated over the surface of the velocity control volume as
    face fluxes of a stress or pressure-like quantity — never a cell-centred divergence that is then
    interpolated. Before 1fdee46 the constant-rho RHS used the cell value (first order on the MAC
    grid: steady Taylor-Green error order 1.01 -> 2.00 after) and the non-porous drag diagonal the
    cell beta while its variable-rho RHS target was face-averaged (max|u-U0|/U0 4.4e-2 -> 2.6e-13).
- rejected: interpolating every force the same way (a surface force is a face integral, not a cell
    value); choosing the placement by the density model or by porous_ (the old buildRhsForced /
    buildRhsVar / addDragDiagonal split)
- why: the placement is a property of where the unknown lives, not of the time term; one rule
    (`Grid::atVelocity`) keeps the RHS target and the drag diagonal consistent and the body force
    second order on both grids

### Block VoF: colliding markers — debris removal with exact return, a block-only curvature clip, a gated gas–gas capillary bound
- area: flow
- source: flow `f4b105e` (branch vof-overlap; `doc/vof_overlap_design.md` §5, §10–§15, `doc/vof_overlap_STATE.md` gates)
- decided: 2026-09-25
- status: settled
- quote: |
    The overlapping-marker blow-up was garbage curvature on sub-cell DEBRIS one marker's WY advection
    leaves inside another (|kappa| 273 and -428 per cell against a true 0.4 on channel_18), not the
    SUM-force / MAX-colour pairing, which is statically balanced for constant kappa. Fix: after every
    block advection, interfacial cells with no C > 1/2 in their 5^3 neighbourhood and sub-wispEps
    residue are cleared and their volume returned to the SAME marker's attached interface, weighted
    C(1-C), with fixed-order sums (every marker's volume to round-off; np 1/2/4 bitwise); a per-cell
    |kappa| <= 1/Delta_min clip on the BLOCK path only; a capillary dt bound with the gas density
    while markers overlap (max S > 1.01, switch diagnostics.set_vof_phantom_capillary_bound). Also
    fixed on the way: the block face-velocity gather copied index 0 into the LOW non-periodic domain
    face, so a marker with colour at a low wall leaked (bubble column: 3 % per marker by t = 84).
- rejected: union-colour force assembly (statically unnecessary; re-creates numerical coalescence
    through the rim crease); raising interfaceEps (moves the failure); TBFsolver's unsized fragment
    deletion (deletes satellites and thin sheets); discarding debris without return (percent-level
    loss over 20 turnovers); the clip on the structured path (fires in single-field gates)
- why: the failure was a local estimator defect on non-interface data, so the fix removes that data
    conservatively instead of changing the force assembly that was already balanced

### VoF curvature: the fallback fit is bounded at 16 per cell on every path, the single field included
- area: flow
- source: USER DECISION 2026-12-27 (Desk vof-curvature-bound A); flow `1303531`; `src/vof/curvature_field.hpp` (`kCurvFallbackMax`)
- decided: 2026-12-27
- status: settled
- decision: a tier-3 (PLIC paraboloid) curvature is stored with |kappa| <= 16/Delta_min. Tiers 1-2 (height functions)
  are not bounded. The bound is off when `set_vof_interface_eps(0)` removes the wisp guard (the ablation of
  `vof_surface_tension` P6). The block-path clip at 1/Delta_min of 2026-09-25 stays and dominates it there.
- rejected: the 1/Delta clip on the single field (2026-09-25, still rejected: it changes under-resolved drops and
  contact-line cells); no bound (the state before: a skirted bubble, Eo 100, Ar 100, blew up after break-up at D 24 and 32).
- why: beside a sub-cell gas remnant the fit has too little area to define a paraboloid; |kappa| of 1.8e5 to 1.4e6 per
  cell was measured, with a velocity spike or blow-up as the result. A looser bound does not have the problem of the
  2026-09-25 clip: 16 lies above every tier-3 value the ctests produce with the guard on (12.3, an arbitrary fit at a
  periodic wrap; 8.7, `vof_wetting_mpi`; 7.6, `vof_curvature`), so those results are bit-identical.
- limit: 16 is a stability bound, not an accuracy statement. A bounded value beside a remnant is still wrong.

### Scoped constant-coefficient (Dodd–Ferrante) pressure driver: opt-in, solid-free boxes, accuracy-gated
- area: flow
- source: USER DECISION 2026-09-25 on `flow/doc/vof_step_performance_design.md` §10 option E2(a); Snellius same-node measurement (TBFsolver 45 ms/step vs peclet 187 ms/step on 24 cores, projection 67 %)
- decided: 2026-09-25
- status: superseded (2026-10-03: parked — see "Constant-coefficient pressure driver PARKED")
- quote: |
    The user's standing directive (on par with or better than SOTA on every case peclet handles)
    makes CPU parity with TBFsolver a goal, and the performance design shows no variable-coefficient
    path reaches it (main line: 187 -> ~80-125 ms vs 45). So peclet gets an OPT-IN constant-
    coefficient pressure driver (Dodd & Ferrante 2014; Cifani 2019): lap(p^{n+1})/rho0 =
    div(u*)/dt + div((1/rho0 - 1/rho) grad p_hat), p_hat = 2p^n - p^{n-1}, rho0 = min rho, for
    solid-free boxes (periodic + wall BCs, uniform grid), solved first by the existing MG-PCG on the
    constant operator (option (a)); the FFT solver (option (b), a new dependency) is a separate,
    later decision. The general variable-coefficient projection stays the DEFAULT. Adoption for a
    case requires its accuracy gates against the exact projection at equal resolution: static drop
    (spurious currents), Hysing 1 and 2, bubble-column statistics (hold-up, rise velocity, wall
    collection). Order: the main-line performance work first.
- rejected: making the splitting the default (its error ~ (1/rho - 1/rho0) grad(p^{n+1} - p_hat)
    sits where the capillary jump moves between cells — the earlier objection stands for the
    general path); accepting a 2x CPU gap to TBFsolver
- why: this SCOPES, not reverses, "Part III ... Dodd–Ferrante FFT not needed" and "S-ladder;
    Dodd–Ferrante splitting rejected": both still hold for the default driver and for pore-scale /
    solid cases; the opt-in driver exists only where the splitting is known to work and its error is
    measured per case

### Staggered variable viscosity on the control volume's own faces; explicit velocity MG refuses variable mu
- area: flow
- source: flow `b273031` (`src/face_props.hpp` VarFaceProps::beta, `fillMuGhosts` edges), `392bf9a` (ctest `mirror_symmetry`), `fe377a5` (ctest `velocity_solver_variable_mu`); `doc/variable_viscosity_projection.md` §2
- decided: 2026-09-25
- status: settled
- quote: |
    The staggered unknown u_c(i) sits on the -c face of cell i, so its viscous control volume is
    centred there: along c, mu is the CELL value (mu_i, mu_{i-e_c}); across c, the EDGE value
    1/2[mu_f(i,j) + mu_f(i-e_c, j-e_c)] (the configured mean across the face, arithmetic along c).
    The old cell-face mean 1/2(mu_i + mu_j) for every component read mu half a cell towards +c:
    first order (manufactured variable-mu Stokes order 1.39/1.05 -> 1.99/2.00) and, in the
    wall-normal direction, a preference for the LOW wall — the bubble column's bubbles collected at
    y = 0 in the case AND its y-mirror (mirror-pair velocity difference 0.44 -> 1.4e-9 after).
    An explicit velocity multigrid (scalar-mu operator) with a variable viscosity RAISES; AUTO
    already falls back to Gauss-Seidel.
- rejected: the cell-face mean for every component (h/2 shift); letting an explicit velocity MG run
    silently on a constant-mu operator (results 50-70 % off Gauss-Seidel under mu(T))
- why: a coefficient must live where its flux does (same rule as volumetric forces at the velocity
    location, 1fdee46); a silent wrong answer is never acceptable

### Collocated variable density (V8): the mass-adjoint ABC pair; the face-acceleration form is retired
- area: flow
- source: flow doc/collocated_varrho_forces.md; flow 26c7717 (WO-V1) .. b416144
- decided: 2026-09-25
- status: settled
- quote: |
    V8 (WO-T) added the pressure gradient and every force as a MAC face acceleration AFTER the
    implicit viscous solve (Basilisk centered.h). The velocity update was therefore non-incremental:
    P^n cancelled exactly in the projection, the steady state was scaled by (1 + dt mu Lambda) (TG
    order -0.1, drag 2.48), and the rotational term became an explicit pressure diffusion,
    -12 kappa dt/(rho h^2) at (pi,pi,pi), measured -12.0000. The step now puts pressure and forces
    inside the implicit predictor. Pressure, CSF and set_body_force act on the cell as
    rho_c * avg_faces[o (F_f - w G_f P)/rho_f]; per-cell forces act at the cell value times the
    reconstruction weight sum W. The projection reads the momentum-weighted face velocity
    (rho_L u_L + rho_R u_R)/(rho_L + rho_R), so M*Gamma = -(D O Pi_rho)^T for any openness. Model:
    spectral radius exactly 1 in ~1200 step operators (ratio to 1e6, dt to 1e4, kappa = mu and 0,
    immersed disk); steady state dt-independent to 1e-10 (model) and <= 1e-12 relative in the
    code (guard G3, every V8 path). The rotational update is unchanged.
- rejected: face acceleration after the viscous solve (non-incremental; unstable with the rotational
    term); kappa = 0 (Chorin); completing centered.h with a lagged g (a Rhie-Chow-type dt-dependent
    constraint); arithmetic centre->face with the rho-weighted force (1.018/step at ratio 1e4); the
    naive g - G_c P/rho_c (245x/step); force-aware reconstruction for volumetric forces (places
    1/4(1,2,1) f)
- why: stability at every dt and ratio, a dt-independent steady state and cell-value placement
    need the incremental predictor with an adjoint pair
- conflict: conforms to suite-wide "Collocated forces stay in the implicit predictor" (entry C) and
    "ABC never Rhie-Chow"; keeps "rotational update must be restored" and "chi*mu_min under varProps"

### The balanced-force projection is an option on both grids, default ON on collocated variable-rho (V8), OFF elsewhere
- area: flow
- source: flow doc/collocated_varrho_forces.md §4.6-4.8, flow 87f2da9/940d190/1b444ea/d5ed74d/e4a8ad7; USER DECISION 2026-09-25 (an option, on both grids); the V8 default ON is an orchestrator decision 2026-09-25 (the user's cost call is open)
- decided: 2026-09-25
- status: settled
- quote: |
    set_balanced_force_projection(enabled) (Solver and SolverColocated; default True on the
    collocated variable-rho/CSF path unless it has inflow/outflow faces, False elsewhere) solves, once
    per step and with the projection's own operator, constraint divergence and driver,
    D(O c w G X) = D(O c beta) (beta = the predictor's own face force: f_const + face mean of the
    cell forces + CSF; c = rho0/rho_f^op), then P += X - P_b, P_b = X. X is solved as the
    INCREMENT on P_b with the stop relative to the full right-hand side, and skipped when P_b
    already meets it: a static interface costs no iterations, a changing force about one extra
    pressure solve with its own persistent Chebyshev bounds (step ON/OFF ~1.2x for a moving
    ratio-1000 drop or a height-function drop at rest, ~1.0x for a static balance). P_b is restart
    state (field "p_balanced"): after an OFF->ON switch or a restart without it the step re-splits
    (P_b := X, P unchanged) and never double-counts (1.25e-2 -> 6e-14, ctest balanced_force_restart). Gradient forces (hydrostatics, constant-kappa CSF)
    are then balanced exactly from step 1 at every mu, dt, density ratio and openness. That
    includes immersed solids on the staggered grid, where it removes WO-P's mu*dt^2 residue
    (code: staggered drop 2.0e-5 / 1.0e-5 at ratio 10 / 1000 -> <= 2e-17; sphere across a
    ratio-1000 column 9.3e-4 -> 8.7e-14; sessile cap 1.0e-4 -> 2.8e-17). It is state-independent,
    so stability and the steady state are identical ON and OFF; OFF leaves a decaying transient
    (code, 3-D: V8 constant-kappa drop face 1.0e-4 at ratio 1 and 6.2e-5 at ratio 1000 after
    30 steps, decaying; ON <= 2e-17). Staggered OFF is byte-identical.
- rejected: always-on (the user asked for an option); default off on V8 (loses the settled
    constant-kappa CSF annihilation); a new staggered predictor (the existing one reads the
    total P); lagged P_b (first-order for moving interfaces)
- why: exact static balance is a physics choice with a cost (one extra solve), so the user makes it;
    one setter, one meaning on both grids

### On the collocated variable-density path set_body_force is a mean pressure gradient (face form)
- area: flow
- source: flow doc/collocated_varrho_forces.md §5; USER DECISION 2026-09-25
- decided: 2026-09-25
- status: settled
- quote: |
    A uniform per-volume drive in a two-phase fluid stands in for a mean pressure gradient, so it
    is a surface force and enters as rho_c * avg_faces(o f_const / rho_f), balanced exactly by a
    linear pressure. Per-cell force fields stay volumetric (cell value), including across density
    jumps (residual O(delta(f/rho)) in interface cells, accepted). On the staggered grid and at
    uniform density the two readings coincide bit for bit.
- rejected: f_const at the cell value (periodic hydrostatic box: cell 20.5 after 30 steps at
    ratio 1000, against 2.4e-13); the force-aware reconstruction for per-cell forces (places
    1/4(1,2,1) f)
- why: exact balance of the only uniform drives two-phase users apply; matches the staggered semantics

### Pressure MG operator stored in face form {AC, AFX, AFY, AFZ} with the band sign
- area: flow
- source: flow `a07d787` (WO-3), `doc/vof_step_performance_design.md` §4.2, §5.3 + the WO-3 note; `doc/vof_step_performance_log.md`
- decided: 2026-09-26
- status: settled
- quote: |
    The cut-cell pressure operator stores the diagonal AC and ONE off-diagonal coefficient per face
    (AFX/AFY/AFZ = the low-face coefficient, i.e. the old AW/AS/AB band values; the high-face one is
    the neighbour's), not seven bands: same bytes per cell as four arrays, ~45 % fewer operator bytes
    per V-cycle. The coefficient is stored WITH THE BAND SIGN (-o*gf): the design's +o*gf with a
    negation in every consumer was 8.8e-15 off on CUDA (nvcc contracts a different product into
    the FMA); the band sign keeps every consumer's expression literally the old one — bitwise on
    host, CUDA and float.
- rejected: seven bands (bytes); AC recomputed on the fly (not provably bitwise under FMA
    contraction); +o*gf storage with negated consumers (not bitwise on CUDA)
- why: a structural change must be bitwise at the old configuration; the storage sign is internal

### Host launch rule: pencils on host, MDRange on device, one cell body; -ffp-contract=off on host, -march opt-in
- area: flow
- source: flow `363ed6e`, `e4fb9b2` (WO-1), `26d1d7a` (WO-2); design §4.5, §5.1, §5.2
- decided: 2026-09-26
- status: settled
- quote: |
    A hot kernel has ONE cell body (a KOKKOS_INLINE_FUNCTION of the cell index) launched as x-row
    pencils (`ccFor3`) on host backends and as an x-fastest MDRange on the device. Host builds
    always compile with -ffp-contract=off (so vectorised and scalar host builds stay bitwise);
    -march is opt-in via PECLET_FLOW_HOST_ARCH (site/dev builds, never the PyPI wheels). Measured:
    host MDRange tile loop 2.4x a flat x loop (7-point stencil, 1 thread); cc_residual 97 -> 44
    ms/step at 1x8.
- rejected: host MDRange in hot paths (2.4x); rebuilding the shared Kokkos prefix with Kokkos_ARCH
    (changes other repos' bits); -march in the wheels (portability)
- why: host performance without a second copy of every stencil, and without giving up bitwise host
    reproducibility

### Fused periodic wrap in smoother / residual / matvec; device-resident Krylov scalars; no copies around the preconditioner
- area: flow
- source: flow `afc3a35` (WO-4), `d6ad233` (WO-5a), `e840912` (WO-5b); design §4.3, §4.4, §5.4-§5.6
- decided: 2026-09-26
- status: settled
- quote: |
    On single-rank, even-dimension MG levels the periodic ghost wrap is folded into the smoother,
    residual and matvec index arithmetic (mg_pfill3 416 -> 19 launches/step); the single-rank MG-PCG
    keeps its scalars on the device and reads the host once per iteration (projection host reads
    15/step at 13 iterations); the preconditioner works in place (device full-field copies 37 -> 11
    per step). All bitwise (CUDA, host, float; state_hash 12 cases + np2; bubble column 50 steps).
    The distributed branches, FCG's scalars and BiCGStab's copies are unchanged.
- rejected: fill-then-sweep with CUDA graph capture; lagged stop checks (not bitwise)
- why: launch- and sync-bound coarse levels dominated the host projection; each change is inert in
    bits and removes launches, copies or host round trips

### Block VoF container stages batched: one launch per stage for all markers, block-ordered force gather
- area: flow
- source: flow `8cfa6e0`..`f6dd038` (WO-8a-d, `035121a` on main); design §4.6, §5.9
- decided: 2026-09-26
- status: settled
- quote: |
    The block container runs each stage (advection sweeps, debris/residue pass, box update, curvature
    cascade, CSF force) as ONE launch over all markers through raw-pointer job tables, with at most
    three host reads per container step; the per-marker CSF force is gathered into the union field in
    block order instead of scattered. Bitwise to the per-block path (VofBlockSet::batched = false
    keeps it verbatim for the A/B ctest) on the state, every marker volume and ledger field, MPI
    np 1/2/4/8.
- rejected: per-block CUDA streams; a pooled atlas of all blocks; atomics in the force scatter (order)
- why: per-block launches and host reads made the container launch- and sync-bound (16 markers)

---

### predict_hierarchy(weights=) returns (rows, align) when weights are given; rows alone otherwise
- area: flow
- source: flow 05ce151; docs/NAMING.md change log 2026-09-27
- decided: 2026-09-27
- status: settled (USER approved 2026-09-27)
- quote: |
    `flow.predict_hierarchy(..., weights=None)` takes the flat x-fastest per-cell list that
    `rebalance_by_weights` takes; with weights it returns `(rows, align)`, align = the 2^a the
    rebalance would return. `weights=None` output is unchanged.
- rejected: a new public function for the alignment (unapproved name); an extra column in every row (breaks the existing output)
- why: the name `weights=` is user-approved (2026-09-25) and matches core/flow/dem; the return shape was the only open choice and changes nothing for existing callers

---

### The porous "non-finite preconditioner" was a 0/0 in the bottom CG, not float storage (evidence correction)
- area: flow
- source: flow f903d27 (CutcellMG::pcgAmg breakdown guard; pcg_breakdown regression case)
- decided: 2026-09-27
- status: settled
- quote: |
    On a uniform periodic bed the coarse RHS is round-off on a constant (the periodic operator's null
    space); the AMG maps it to z = 0, so r·z = p·Ap = 0 and the unguarded CG step was 0/0 = NaN. It
    happens at DOUBLE storage too. Fix: stop when !(p·Ap > 0), as core's GraphAMG PCG does.
- rejected: attributing the porous non-finite preconditioner to float operator storage (the evidence cited in "Double operator storage is the DEFAULT", QUALITY_PLAN.md:371)
- why: that decision still stands on its own P1 evidence (RCP bed: float CAPPED, div 4.51e-06 vs double 9.51e-12); only this one piece of its evidence was misattributed

---

### Steady marches are accelerated by type-II Anderson on the full march state, in a new `march_to_steady` — never inside `step()`
- area: flow
- source: flow `f6b89fe` doc/steady_acceleration.md §1 D1, D2, D4, D7, D8, D11
- decided: 2026-10-02
- status: superseded (2026-10-03) by "Steady marches are accelerated by type-II Anderson in `march_to_steady`, measured on the velocity alone; P and the collocated face field are carried (rev 1)" — the c_P-weighted pressure metric was dropped in revision 1
- quote: |
    Type-II Anderson, window m = 5 (cap 8), no damping, on exactly what step() reads between steps:
    velocity + accumulated pressure P (+ the collocated face field under face advection), metric
    weighted c_P = h/(mu + rho h^2/dt), gauge removed. Data path C++/Kokkos (core AndersonCore + flow
    AndersonAccelerator<Grid>), control path pure Python `peclet.flow.march_to_steady`. step() is
    untouched. History in double; np = 1 bit-identical to serial, np > 1 to tolerance.
- rejected: velocity-only state (measured stall at 1.9e-4 error); an `enable_*` switch that changes `step()`; an environment variable; a pure-Python/CuPy data path (not HIP/OpenMP-portable, cannot see the face field); float history (by default)
- why: the slow mode lives in P (collocated (pi,0,0) checkerboard, 0.996/step); prototype 315 -> 27 steps to 1e-4 error at N = 16, same fixed point to 4e-9

---

### Steady state is certified by the unchanged stop instrument on PLAIN steps after acceleration
- area: flow
- source: flow `f6b89fe` doc/steady_acceleration.md §1 D6, §7
- decided: 2026-10-02
- status: superseded (2026-10-03) by "Steady state after acceleration: velocity-residual handover, a 12-block certification budget with an early slow exit, and a stagnation fallback (rev 1 + review R1)" — the instrument and the plain-step rule stand; the handover residual, the budget, the early exit and the stagnation rule changed
- quote: |
    Accelerate until the residual reaches (1 - 0.997)*rtol, then certify with the unchanged study
    instrument (slow_rate 0.997, check_every 5, num_passes 3) on consecutive plain steps within a
    budget; tighten x0.1 and resume if the budget runs out; fall back to the plain march if the plain
    steps grow. The reported state is a plain-march state.
- rejected: applying the stop instrument to the accelerated sequence
- why: it can stop falsely where Anderson stagnates; certifying plain steps keeps the plain march's guarantee

---

### Steady acceleration scope: staggered and collocated-ghost only; everything else refused with a named error
- area: flow
- source: flow `f6b89fe` doc/steady_acceleration.md §1 D9, D10
- decided: 2026-10-02
- status: partly superseded 2026-12-22 — "cell forces" in the refusal list is replaced by "`march_to_steady` accelerates static cell force fields; only a closure that writes one is refused". Everything else stands (USER approved 2026-10-02)
- quote: |
    Refused: gauge-exact, plain and embed collocated schemes; VoF; phase change; scalars; porous;
    variable properties; drag; cell forces; moving scenes; superficial velocity; pressure warm start;
    balanced-force projection. The Anderson history is not checkpointed.
- rejected: accelerating gauge-exact collocated (a family of fixed points); saving the history in checkpoints (~14x larger)
- why: the accelerated iteration must converge to the unique fixed point of the unaccelerated scheme

---

### `march_to_steady` accelerates static cell force fields; only a closure that writes one is refused
- area: flow
- source: flow 4505d01, 97838fa, 17ebf3e (rebased 68ffffe, fb0e8b7, e1d75c7); doc/steady_acceleration.md D10, §5.3 item 8; Decision Desk a7-flow-route-c-landing
- decided: 2026-12-22 (USER, Decision Desk a7-flow-route-c-landing, A)
- status: settled; supersedes "cell forces" in the refusal list of "Steady acceleration scope: staggered and collocated-ghost only; everything else refused with a named error"
- quote: |
    A static per-cell force field is a constant right-hand side beside the uniform body force, so the
    march map keeps its fixed-point structure. Refused instead, with its own message: a closure
    (set_property_model / set_property_table) whose target is force_x|y|z, which rewrites the field
    every step. A write between accelerator calls is detected by a fingerprint of the fields and
    resets the history, exactly as a new set_body_force does.
- rejected: refusing every cell force field (the 2026-10-02 list, aimed at CFD-DEM coupling forces, which change every step); documenting "do not write the
  fields during a march" without detecting it (a stale history would silently mix two maps)
- why: a uniform force written as cell fields gives the set_body_force result bitwise (np 1 and 2); marches
  without cell forces are bitwise unchanged. Recorded miss: a non-uniform load, accelerated against
  plain, agrees to 1.50e-9, bar 1e-9; the set_body_force march misses the same bar at 9.6e-9, because the march is
  certified on a scalar monitor

---

### Steady Stokes is solved directly by `SteadyStokes`: FGMRES on the step's own residual, block-triangular preconditioner on flow's multigrid
- area: flow
- source: flow 875e3df src/steady_stokes.hpp, src/steady_preconditioner.hpp, src/steady_deflation.hpp, doc/steady_stokes.md; Decision Desk a7-route-c-in-flow, a7-flow-route-c-landing
- decided: 2026-12-13 (USER: a steady Stokes solve in peclet.flow on the device), Schur block 2026-12-17, landing 2026-12-22 (USER)
- status: settled; names: Decision Desk a7-steadystokes-names
- quote: |
    The operator is never re-implemented: K x = r(x) - r(0) through the step's own kernels
    (steadyResidualLive), so the solution is a fixed point of step(). Unknowns = the region's faces and
    cells; everything else is held at the input. FGMRES(40), right preconditioned, stop on the TRUE
    residual of every connected component. Preconditioner: velocity block = one velocity-MG V-cycle
    per component; Schur block = D_s^-1 plus the pressure multigrid on face weights probed from the
    velocity block, inverted by 8 flexible-CG iterations with pocket deflation (theta 0.1). The solver
    object refuses a Solver changed since set_region: every setter that changes the
    operator bumps `operatorStamp_`.
- rejected: MINRES (K is not symmetric at cut rows); plain right-preconditioned GMRES (the preconditioner is not one fixed linear map); BiCGStab / IDR(s); a
  mass-matrix Schur block alone (leaves one slow mode per pore to GMRES); flow's projection Poisson at one dt as the
  Schur model (right for one throat scale only); pure SIMPLE weights without the probe; LSC/BFBt (two Poisson solves
  and an A apply, degrades at no-slip walls); an upper-triangular form (a second full residual per iteration); more FCG
  without deflation (240 iterations where deflation takes 46, prototype); a pore-label coarse space (no gain); a
  series-parallel coarsening rule in CutcellMG (reverted); generalizing the moving-wall data to interior faces (changes the
  step); a second operator implementation on active lists
- why: agrees with a sparse direct solve of the probed operator to 6.1e-13 (u) and 2.3e-13 (p); iterations 46 / 32 / 35 / 39 on
  four regions of packed beds, the same on host and CUDA; one V-cycle instead of 8 deflated FCG
  iterations: 160 / 36 / 160 / 160. 100 steps from the solution move it by 3.3e-14 of u_max

---

### `march_to_steady(accelerate=)` default is set by a pre-registered measurement rule
- area: flow
- source: flow `f6b89fe` doc/steady_acceleration.md §1 D11, §10 Q1
- decided: 2026-10-02
- status: settled (USER approved 2026-10-02; design — implementation pending)
- quote: |
    Measured at gate G2 on the dense random bed (production build, wall time incl. accelerator
    overhead): default True iff the accelerated march is >= 1.5x faster in wall time; otherwise
    False and acceleration is opt-in (symmetric/collocated cases).
- rejected: fixing the default now (True, the architect's proposal; or False)
- why: the large gain is the symmetric-geometry checkerboard, which random beds do not excite; the dense-bed gain (expected 2-4x, possibly ~1.5x) is unmeasured, while the cost is ~4 % per step + ~25 % memory

### PV curvature fallback: one team per target cell, canonical-order accumulation (core pvFitTerm / pvFitAccum)
- area: flow
- source: core `cb4c7ba` (released v1.3.2), flow `f992f4d` (WO-7b), `d7d36bd` (WO-7c); design `doc/vof_step_performance_design.md` §4.7, §5.11
- decided: 2026-10-03
- status: settled
- quote: |
    The tier-3 PV paraboloid fallback runs on the device as one warp-team per target cell: the
    team's lanes compute the 125 neighbour terms (core `pvFitTerm`) in parallel and ONE lane
    accumulates them (`pvFitAccum`) in the canonical offset order, so the result is bitwise the
    one-thread kernel. On the batched block container (WO-8) a fixed number of persistent teams,
    min(concurrency/32, 65536), strides over the device-counted entries — no host read. Bitwise vs
    main (CUDA + host, state_hash + bubble-column dumps, batteries 188/188); tier 3 on the column
    14.8 -> 7.4 ms per call (shared GPU, indicative).
- rejected: a warp reduction of the normal equations (changes the summation order); one team per
  possible cell on the batched path (~2e5 mostly empty teams); reading the fallback counts to the
  host (breaks WO-8's <= 3 host reads)
- why: the fallback was latency-bound (one thread fitting a 5^3 paraboloid per cell); parallel
  terms + serial canonical accumulation removes the latency without moving a bit

---

### Steady marches are accelerated by type-II Anderson in `march_to_steady`, measured on the velocity alone; P and the collocated face field are carried (rev 1)
- area: flow
- source: flow doc/steady_acceleration.md "Revision 1" R1, D3 (rev 1), §1.2, §3.2; log WO-5 §1.3
- decided: 2026-10-02
- status: settled (architect rev 1; implemented flow 5538616 + core 9ff3bd2, released core v1.4.0)
- supersedes: "Steady marches are accelerated by type-II Anderson on the full march state…" — its metric clause ("weighted c_P = h/(mu + rho h^2/dt), gauge removed"); the rest is restated here unchanged
- quote: |
    Type-II Anderson, window m = 5 (cap 8), no damping, in a new march_to_steady; step() is
    untouched. The state stays (u, P [, u_f]); P and u_f are mixed, stored and differenced but not
    measured. The residual is the relative velocity residual ||g_u - x_u|| / ||g_u||. Data path
    C++/Kokkos (core AndersonCore + flow AndersonAccelerator<Grid>), control path pure Python.
- rejected: the c_P-weighted, gauge-centred pressure term (rev 0); per-pocket gauge removal; the unweighted Euclidean norm of (u, P); a metric on the face gradient of P; a velocity-only STATE (the 1.9e-4 stall — P stays in the state, it is only unmeasured); an `enable_*` switch that changes `step()`; an environment variable; a pure-Python/CuPy data path
- why: on the dense bed 99.97 % of the rev-0 residual was pressure in sealed / near-contact pockets that moves no velocity (rev-0 bed gain 1.26x in steps); a pressure error is measured by the velocity it drives. Measured on the C++ build: dense bed 3.49x (staggered) / 2.29x (collocated) in steps, 4.44x on the collocated sphere

---

### Steady state after acceleration: velocity-residual handover, a 12-block certification budget with an early slow exit, and a stagnation fallback (rev 1 + review R1)
- area: flow
- source: flow doc/steady_acceleration.md "Revision 1" R2, R4, D6 (rev 1), §7; review fix R1 (2026-10-03)
- decided: 2026-10-03
- status: settled (architect rev 1, orchestrator review fix R1; implemented flow 5538616, b8a96c8). Q18 — whether converged=True must also promise that a plain march would reach the state — DECIDED by the user 2026-10-03: stationarity only, with the caveats documented in MarchResult (uniqueness is a Stokes result; with advection an unstable steady branch can be certified; slow tails under-read)
- supersedes: "Steady state is certified by the unchanged stop instrument on PLAIN steps after acceleration" — its handover residual (now the velocity residual), its budget (was num_passes + 3, no early exit), and the stagnation rule (was a halving of the best residual)
- quote: |
    Phase A hands over at (1 - slow_rate) rtol on the relative velocity residual; phase B
    certifies with the unchanged instrument on consecutive PLAIN steps within 2 (num_passes + 3)
    = 12 blocks; a block failing on the remainder bound with R in [slow_rate^check_every, 1)
    resumes acceleration at once ("slow"); budget or slow exit: target x 0.1, resume with the
    history. Phase A stagnates after 10·window calls without the residual falling below
    slow_rate^(10·window) times its best; stagnation or growth (> 10x) disables acceleration and
    the plain march finishes. converged=True certifies stationarity at this dt over the
    certification's plain steps — not that a plain march from the initial state arrives there.
- rejected: requiring plain-march reachability as well (Q18: a plain verification tail costs plain steps exactly where acceleration matters — the dense bed at dt 60 does not certify plainly in 20 000 steps); applying the stop instrument to the accelerated sequence; the 6-block budget (staggered N24 m8: 214 steps vs 135 plain; 74 at 12 blocks); no budget; handing over on the monitor's own changes along the accelerated sequence; stagnation as "no halving in 10·window calls" (review R1: a slow but real tail was declared stagnant)
- why: after an Anderson iterate the monitor's block changes start near zero and change sign or grow for up to five blocks before the slow tail emerges; certifying plain steps keeps the plain march's guarantee; in the supported scope the fixed point is unique (§2.3), so a stationarity certificate names the discrete steady solution

---

### The Anderson steady-march accelerator has no instability guard; stability evidence comes only from plain steps (rev 2)
- area: flow, core
- source: flow doc/steady_acceleration.md "Revision 2", D5, §2.4, §4.6, §7; log "Revision 2" R2-1 … R2-6
- decided: 2026-10-02
- status: settled (architect rev 2; implemented core f9956ed, flow 46f94d5; released core v1.4.0)
- supersedes: the rev-0 / rev-1 Ritz guard (D5) and D5's "Rejected: no instability guard" — this entry reverses that rejection
- quote: |
    AndersonCore makes no stability judgement: no Ritz estimate, no status "unstable", no
    MarchResult reason "unstable". An unstable plain map shows only on plain steps — the
    certification's growth exit, R >= 1 never passes, budget/slow resume, stagnation fallback.
- rejected: a Ritz-radius guard with a higher floor, a higher threshold, a longer consecutive count; the fall-back-to-plain consequence; a diagnostic-only radius; a Ritz-pair residual test
- why: the radius is a Rayleigh-Ritz value of a non-normal map in an oblique (velocity-only) metric, bounded by the numerical range, not the spectrum. Exact STABLE synthetic maps (rho = 0.99) tripped the rev-1 guard in 12 calls with radii 1.013-1.035, above U4's true positive 1.0105; the WO-5 tight false alarms reproduce across backends. Without the guard G7a still ends not-converged at m = 3, 5, 8, both false alarms converge (2.5e-10, 6.2e-10 vs plain K), and production is unchanged (42/42 step counts)

---

### An Anderson restart restores the last kept map output; the state never holds a rejected evaluation (review R2)
- area: flow, core
- source: flow doc/steady_acceleration.md §4.3 "Restart (amended 2026-10-03, review R2)"; core unit test U11
- decided: 2026-10-03
- status: settled (orchestrator review fix R2; implemented core 868938f, released core v1.4.0)
- quote: |
    After the broadcast (every rank acts on rank 0's decision) buf := Gprev and step 6 is skipped:
    Rprev/Gprev stay those of the last kept output, the rejected evaluation's rho does not enter
    rho_min, and residual keeps the restored output's value. The next call is a plain step from the
    restored output. Cost: one evaluation per restart; "too many restarts" leaves the last good one.
- rejected: "Restart keeps Rprev/Gprev (step 6 still commits)" — the fifth restart then left the state at the rejected output
- why: WO-8's G3 Δt-60 run reached 2.7e-12 and ended at 9.0e-5 on a rejected output; the K "4e-7 off" was sampled at that iterate

---

### `march_to_steady(accelerate=)` defaults to True — the pre-registered rule, measured
- area: flow
- source: flow doc/steady_acceleration.md D11, §1.3; log WO-5 G2
- decided: 2026-10-02 (by the user's pre-registered rule, Q1 / Q13)
- status: settled
- quote: |
    Staggered dense bed (phi 0.6, N 64), production, window 5, wall time incl. the accelerator:
    plain / accelerated = 3.38-3.45x on host-openmp, 3.55-3.87x on CUDA (>= 1.5) -> True.
    Collocated bed beside it: 2.48-2.53x / 2.38-2.73x. Steps 325 -> 93 (staggered).
- rejected: False (opt-in acceleration)
- why: the rule's threshold is met by more than 2x on both backends

### Device pressure bottom: block-tridiagonal FP32 direct factor preconditioning FP64 FCG ('direct', the GPU default)
- area: flow
- source: flow `9c791f7`..`23a3631` (WO-6/WO-11 B1, §13 WO-D0..D4); design `doc/vof_step_performance_design.md` §4.1, §13; log `doc/vof_step_performance_log.md`
- decided: 2026-10-03
- status: settled (its host clause "Host backends keep GraphAMG, bitwise" superseded 2026-10-08 by "Host backends use the 'direct' pressure bottom where eligible"; the distributed clause stands until WO-H6)
- quote: |
    On GPU backends the pressure multigrid's bottom (bubble column: 16x12x8 = 1536 cells) is solved
    on the device: an FP32 block-tridiagonal factor with explicit Schur-complement inverses, plane by
    plane along the slow axis, preconditions an FP64 FCG to tau = 1e-5; one factor launch per
    operator change, one solve launch per V-cycle. A·1 = 0, the mean projection and the stopping
    residual stay FP64 (a float factor inside an FP64-verified iteration is admissible; an unrefined
    float bottom is not). The singular operator is handled exactly by a rank-1 term per fluid
    component on its last-eliminated plane. Results are bitwise independent of team size. Bubble
    column, quiet RTX 5080: step 42.6 -> 36.1-37.4 ms, projection 23.7 -> 17.2-17.8 ms; 50-step
    difference to the host GraphAMG bottom 2.7e-14 with identical outer iterations; inner iterations
    max 2 (mean 1.02); bulk device<->host transfers in the projection 0. Misses the design target
    (projection <= 12.5 ms): the factor's dependent chains are L2-latency-bound (~4 us per phase vs
    the 1 us assumed). Host backends keep GraphAMG, bitwise; the distributed path keeps GraphAMG.
- rejected: B1's single-team V-cycle preconditioner (measured +5.3 ms/step, ~1250 dependent phases
    per solve; retired, code in 9c791f7/4ce0cfb); a dense 1536^2 Cholesky / inverse (memory traffic,
    a vendor-solver dependency); all-SM Krylov (launch-bound); Chebyshev to tau (~240 applications);
    a deeper / factor-3 bottom (+8.5 outer iterations); an unrefined FP32 bottom; a diagonal shift
    or single-cell pin for the singular operator
- why: USER DIRECTIVE: no GPU<->host transfers in the step; the plane structure makes an exact
    factor cheap, and keeping the convergence check in FP64 keeps the float-storage failure mode out

### Constant-coefficient (Dodd–Ferrante) pressure driver PARKED: fails the static-balance gate
- area: flow
- source: USER DECISION 2026-10-03; flow branches `vof-e2` (ab1f2bc: E2.0–E2.2 structure + log/handoff) and `vof-e2-e23-stopped2` (60655dd: the WO-E2.3 candidate) on origin; design `doc/vof_step_performance_design.md` §12, §12.13 (on vof-e2)
- decided: 2026-10-03
- status: settled
- quote: |
    The opt-in Dodd–Ferrante driver (E2(a): constant-coefficient pressure on the existing MG-PCG)
    is parked, not merged. With the corrected D-E2.8' (rotational term on div(u*)) it is stable
    for any dt and viscosity and the bubble column runs (max|p| 577.7 vs 576.5, max|w| 16.39 vs
    16.43, PCG 8.00 vs 13.32 iterations/step), but it FAILS the static-balance gate: drop at
    mu = 0.1, density ratio 50, 1000 steps — spurious velocity 2.6e-4 vs 5.5e-8 for the exact
    projection (ratio 1/50: 7.9e-6 vs 1.7e-7); the split–exact difference decays 7–20x slower than
    the Dodd–Ferrante model (hypotheses: a non-gradient explicit term at interface faces; feedback
    through the moving interface). The first design (div(u**)) was unstable with viscosity
    (mu_r dt kappa/rho0 > rho0/(rho_max - rho0)). Payoff while stable: ~40 % fewer pressure
    iterations; CPU parity with TBFsolver would still need the FFT solver (E2(b)).
- rejected: merging it as opt-in despite the failed gate; a third design round (uncertain, the
    payoff modest); TBFsolver's non-incremental form (dt-dependent steady state with implicit
    viscosity, a mu·dt·sigma·kappa spurious force)
- why: the user's approval (2026-09-25) was conditional on the accuracy gates; the measured static
    balance is ~5000x worse than the exact projection — exactly the register's original objection
    (error ~ sigma·kappa). Re-opening needs a design that addresses the non-gradient term first.

### FFT pressure solver (Dodd–Ferrante option E2(b)) DROPPED — no FFT driver in flow
- area: flow
- source: USER DECISION 2026-10-08 ("Drop the FFT pressure driver"); `flow/doc/vof_perf_STATE.md` "Open"; design `doc/vof_step_performance_design.md` §10 option E2(b)
- decided: 2026-10-08
- status: settled
- quote: |
    The FFT pressure solver for the constant-coefficient (Dodd–Ferrante) splitting, option E2(b)
    of the VoF step-performance design and left "a separate, later decision" on 2026-09-25, is
    dropped. flow gets no FFT driver and no FFT dependency. CPU parity with TBFsolver on the
    bubble column is pursued on the exact variable-coefficient projection (the §14 host package,
    measured in Snellius S-1).
- rejected: an FFT Poisson solver (new dependency) behind the constant-coefficient driver
- why: an FFT solves only the constant operator, so it is useful only behind the E2(a) splitting,
    which is PARKED for failing the static-balance gate (~5000x the exact projection's spurious
    velocity); it would also be limited to solid-free uniform boxes with periodic/wall BCs. Re-opening
    needs a constant-coefficient driver that first passes the static-balance gate, then a new decision.

---

### Zero-aperture staggered velocity points stay live in the momentum solve (not masked)
- area: flow
- source: flow doc/steady_acceleration_log.md "2026-10-03 — Pocket pressure" + "Coordinator ruling on option (iv)"; probe tests/study/pocket_mask_probe.py + pocket_mask_closed.patch
- decided: 2026-10-03
- status: settled (coordinator; measured)
- quote: |
    A1 bed (phi 0.6, N 64): 41 velocity points are live in the momentum mask (sdf > 0 at the face)
    while their projection aperture is exactly 0. Masking them: |dK/K| 2.0e-8 (tight), Z&H
    bit-identical, per-body reaction -1.8e-3 = exactly the body force f·h^3 on the masked points.
- rejected: masking every velocity point whose projection aperture is 0 (option iv); NaN for sealed-pocket cells in get_p() (poisons np.mean silently)
- why: the points hold real fluid in near-contact gaps; forced fluid that cannot flow passes its body force to the enclosing walls, so counting it keeps sum F = f·V_fluid; K does not move. Side effect kept: pocket pressure leaks into those points' velocity (~3e-4 of max|u| at realistic pocket pressures); reaction forces and K see <= 1e-7

### Bubble-column benchmark case runs at pressure rtol 1e-8; the solver default stays 1e-10
- area: flow
- source: USER DECISION 2026-10-03; flow D1 tolerance study (`doc/vof_step_performance_log.md` WO-13; rerun on main a0afc9b, raw data /home/frankp/Codes/bubble_column_perf/d1_main/); peclet-examples `benchmarks/bubble-column/scripts/run_peclet.py`
- decided: 2026-10-03
- status: settled
- quote: |
    The published bubble-column case solves the pressure to rtol 1e-8 (case script only; the
    solver's default stays 1e-10, per the "tolerance changes in case scripts only" default). On
    current main: pressure iterations 13.93 -> 10.55 per step (-24 %), total gas-volume drift
    5.2e-12 per 2000 steps (2.5e-14 at 1e-10), static drop and Hysing unchanged to <= 2e-11.
- rejected: 1e-6 (iterations 7.49, but a systematic gas-volume drift 1.5e-9 per 2000 steps —
    ~1e-7 over a production window, against the multiple-marker container's round-off
    conservation); keeping 1e-10 (24 % more pressure work for differences far below the
    statistical uncertainty of the swarm)
- why: the swarm statistics are uncertain at the 10-15 % level from near-contact treatment; the
    projection tolerance only has to keep conservation near round-off, which 1e-8 does

---

### cell_centers() vs analytic-scene placement in cell units: documented, the fix deferred to 2.0.0
- area: flow
- source: RELEASE_PREP §12.5 item 3; flow fc4db2c (docstrings); measured 2026-10-03: blocked-face centroid offset (0.5,0.5,0.5) cells at N 24 in cell units, 0 with extent=
- decided: 2026-10-04
- status: settled (coordinator, released with family 1.4.0; the 2.0.0 fix itself is not yet designed)
- quote: |
    Without an extent, cell_centers() returns i + 1/2 while set_scene places cell (i,j,k)'s centre at (i,j,k),
    so the same body given as an SDF sampled on cell_centers() and as a scene lands half a cell apart. With a
    physical domain both use origin + (i + 1/2) h. Through 1.x both conventions stay and are documented
    (docstrings, CHANGELOG known limitation); 2.0.0 unifies on origin + (i + 1/2) h in every entry path.
- rejected: changing either convention in a 1.x release (silently moves every cell-unit scene or SDF script: a numerics change and a semantic break the alias ladder cannot express); a runtime warning on cell-unit set_scene (noise for scripts that are correct under their own convention)
- why: QUALITY_PLAN D9 — a break costs a major; the physical-domain path, the recommended one, is consistent

### Chebyshev pressure bounds re-estimated from a warm start after a coefficient rebuild (D3)
- area: flow
- source: flow `3819fd0`, follow-ups `9498c5d`, `110b560` (WO-12); design `doc/vof_step_performance_design.md` §5.13; log 2026-10-04
- decided: 2026-10-04
- status: settled
- quote: |
    After a variable-density coefficient rebuild the Chebyshev driver re-estimates its spectral
    bounds with 5 + 5 power iterations seeded from the previous NON-DEGENERATE estimate's kept
    v_max / v_min (masked, mean-removed, normalised) instead of a cold 15 + 15 from the right-hand
    side. Guard: if the solve hits the cap, or its residual after 3 iterations exceeds r0, re-estimate
    cold and redo (counted in diagnostics.num_pressure_chebyshev_restarts). redistribute carries the
    kept iterates (cross-step state). Bubble column, Chebyshev at rtol 1e-10: V-cycles/step
    44.15 -> 24.05, projection 172 -> 97 ms (shared GPU); 2000 steps, 0 guard firings; static drop
    and Hysing equal to ~1e-12. Accepted with two literal misses of the note's gates (50-step V-cycle
    total +2.7 % vs ±2 %; 6/50 steps' residual > 2x main's, run maximum below main's).
- rejected: the cold 15 + 15 estimate every step (30 of 44 V-cycles per step); warm-starting from a
    degenerate (zero-RHS) estimate (gave bounds [0,0] and NaN pressure)
- why: the variable-density default driver spent two-thirds of its V-cycles re-estimating bounds
    that barely change between steps

### Block-container statistics in one team-per-block launch, read back deferred (C2); host MG reductions in pencil order (B2)
- area: flow
- source: flow `91bd16c` (WO-9), `1e8ae47` (WO-10); design §5.10, §5.8
- decided: 2026-10-04
- status: settled
- quote: |
    C2: per-block volume, area, centroid, moments and velocity in one launch (team per block); values
    reach the host at the next container step's read or on demand; diagnostics only (feed no state),
    so their summation order is the team reduction's (velocity is a difference quotient: centroid
    round-off ~4e-16 amplified ~5e4). 48 reduction launches + syncs per step -> 1.
    B2: host pressure-MG sum reductions (dot, ccReduce3, removeMean) run over (y, z) rows on
    ccFor3's static partition, x ascending and scalar, partials joined in thread order; never serial
    below the cutoff. Host results move by ~2.5e-14 (11 of 12 host hashes re-baselined); CUDA bitwise.
- rejected: C2 — three fenced per-block reductions per statistic; B2 — host MDRange reductions with
    an implementation-defined order, an omp-simd reduction whose order depends on the ISA
- why: launch and sync count on the container; an ISA- and thread-count-independent host order

### Host backends use the 'direct' pressure bottom where eligible (reverses §13 D-5's host clause and Q-D6's default)
- area: flow
- source: flow `93c92ba` (WO-H1); design `doc/vof_step_performance_design.md` §14.3 H-1, §14.7 Q-H1, §14.8 entry 1; log "§14 WO-H0 … WO-H3" and "Snellius S-1" (jobs 27770798, 27770799; raw /home/frankp/Codes/bubble_column_perf/s1/)
- decided: 2026-10-08 (design 2026-10-04; held on branch cpu14-h4 until S-1; orchestrator decision on the S-1 numbers)
- status: settled
- quote: |
    On host (OpenMP) backends set_pressure_bottom_solver('auto') resolves to the FP32
    block-tridiagonal 'direct' factor + FP64 FCG wherever §13.4.6 admits it (single rank, <= 64
    components, b <= 192, n <= 8192); otherwise GraphAMG runs, unchanged. A recorded numerics
    change: host G-NUM-H replaces host bitwise to GraphAMG (50-step difference 3.3e-14, pressure
    iterations identical, 300-step FCG max 2 / mean 1.02 / restarts 0, static drop and Hysing
    unchanged). Snellius genoa, bubble column, rtol 1e-8, 300 steps, ms/step direct vs algebraic:
    1x24 contiguous 93.10 vs 95.81, OMP_WAIT_POLICY=active 94.86 vs 96.22, spread over 12 CCDs
    83.81 vs 89.38 — faster at every single-rank layout. Revert = restore the kHostMemory line in
    directBottomIneligible().
- rejected: GraphAMG kept for host bitwise; GraphAMG at tau = 1e-5; GraphAMG setup reuse
- why: the host GraphAMG bottom (incl. its per-step buildAmg) cost 1.50 ms per V-cycle, ≈ 20
    ms/step at 13.5 V-cycles — nearly all of the 22.4 ms/step the 2026-10 Snellius profile spent
    outside kernels; the plane-structured factor keeps the FP64 convergence check
- supersedes: the host clause ("Host backends keep GraphAMG, bitwise") of "Device pressure bottom: block-tridiagonal FP32 direct factor preconditioning FP64 FCG ('direct', the GPU default)"; the distributed clause stands until WO-H6

### On host, the 'direct' bottom FCG's reductions are single-lane in index order (bits independent of T_host and of the thread count)
- area: flow
- source: flow `93c92ba` (WO-H1); design §14.3 H-1, §14.8 entry 2
- decided: 2026-10-04
- status: settled
- quote: |
    The host bottom FCG reduces in one lane in index order, so its result is bitwise independent
    of T_host and of OMP_NUM_THREADS (U3 on OpenMP: factor + M and the whole FCG bitwise for
    T in {1, 2, 4, 8}); T_host = 8 lanes affect speed only.
- rejected: team reductions on host (order depends on the team size)
- why: a thread-count-independent host result, matching the register's host reduction-order rule (B2)

### The distributed host 'direct' bottom runs redundantly on every rank, from the allgathered bottom openness (WO-H6, landed 2026-10-18)
- area: flow
- source: design `doc/vof_step_performance_design.md` §14.3 H-6, §14.8 entry 3; flow `36a3ce6` + review fixes `6350a07`..`e3fbede` (ctest `bottom_direct_mpi`), docs `b820652`
- decided: 2026-10-04; landed 2026-10-18
- status: settled (in force; np 1 bitwise to single-rank 'direct', np > 1 G-NUM-H 2.3-3.6e-14 with iterations identical every step — the design's np > 1 bitwise clause was over-strong: np > 1 was already not bitwise on the bubble column, 'algebraic' 5.9e-14; workstation 8x3 61.4 -> 53.6 ms/step)
- quote: |
    Under MPI the host 'direct' bottom is factored and solved redundantly on every rank from the
    allgathered bottom openness; no rank-0 solve and broadcast.
- rejected: a rank-0 solve plus broadcast; GraphAMG
- why: with the single-lane host reductions the redundant solve equals the single-rank 'direct'
    result bitwise at any thread count (given the gathered openness equals single-rank's); the
    gather reuses GraphAMG's global map and gatherv, and the per-V-cycle rhs allgatherv GraphAMG
    already pays

### One-rank benchmarks run without init_mpi; init_mpi at size 1 stays on the distributed path
- area: flow
- source: flow `637ccfe` (WO-H0: `tests/study/vof_perf/run_mpi.py`, `bench_cpu.sh`); design §14.3 H-0, §14.7 Q-H2, §14.8 entry 4
- decided: 2026-10-04
- status: settled
- quote: |
    A one-rank benchmark skips mpi_block / init_mpi and runs the single-rank engines (np 1 kernel
    listing: selfCopy 0, cc_smooth_box 0; dump bitwise to prof.py at the same rtol). init_mpi at
    communicator size 1 keeps the distributed engines, because the np = 1 gate needs them. The old
    published 24-core number (144 ms) used the distributed path at np 1 and rtol 1e-10; under H-0
    and rtol 1e-8 the same 1x24 case measures 93.1 ms (S-1, with the rest of §14).
- rejected: a silent single-rank switch inside init_mpi
- why: the np = 1 distributed run is the serial<->parallel equivalence gate; the benchmark is a
    protocol choice, not a code path

### Host list-driven batch kernels launch over exact counts with a dynamic schedule; host region kernels iterate rows
- area: flow
- source: flow `05332a0`..`7a4ba2d` (WO-H4 (a)-(e)); design §14.3 H-4, §14.8 entry 5
- decided: 2026-10-04
- status: settled
- quote: |
    On host backends the VoF block container's list-driven batch kernels launch over the exact
    work count with a dynamic schedule, and its region kernels (bbox, compaction scans, movePiece
    copies) iterate rows with the x run inside; bitwise to the previous host kernels. Container
    kernels 132.9 -> 23.8 ms/step at 8 threads [workstation]. The device keeps its kernels.
- rejected: upper-bound launches under GCC's contiguous static schedule (idle threads on the
    short tail); per-cell div/mod index maps
- why: GCC compiles Kokkos' static RangePolicy to schedule(static) without a chunk; a block's
    active entries (~10 % of its upper-bound range) sit at its head and land on one thread, so
    with 16 blocks on 24 threads at least 8 idle; the region kernels paid three 64-bit div/mod per
    cell plus a job search

### Benchmark layouts on Zen never straddle an L3 (CCD) with one rank
- area: flow
- source: design §14.2, §14.7 Q-H5/Q-H9, §14.8 entry 6; S-1 placement audit (bubble_column_perf/s1/summary_main.txt)
- decided: 2026-10-04
- status: settled
- quote: |
    On AMD Zen nodes every MPI rank of a benchmark layout is bound inside one L3 (CCD): 6x4, 3x8
    and 8x3 per-CCD masks, audited per run. S-1 (genoa): 8x3 one rank per CCD 90.72 ms, 6x4 106.53,
    3x8 107.87 (algebraic bottom). Single-rank spread placement (24 threads over 12 CCDs) is 10 %
    faster than contiguous (83.81 vs 93.10, memory bandwidth); the published comparison stays on
    contiguous cores and TBFsolver is not rerun at spread — the spread number is recorded alongside.
- rejected: 8x3 on contiguous cores 0-23 (ranks straddling CCDs)
- why: 8x3 on contiguous cores gives two ranks cores that straddle two L3s; measured on Snellius
    they took 122.9 and 124.4 ms kernel time against 98.0-101.7 for the others, which waited in MPI

---

### Cut-cell scalar transport stores κ (the fluid fraction) in storage and sources
- area: flow
- source: flow doc/scalar_ibm_design.md §1.3–§1.4, D1, §12 entry 1; doc/scalar_ibm_log.md round 1, round 6
- decided: 2026-10-02
- status: settled (design + orchestrator rulings, branch scalar-ibm; in force when it lands on main)
- quote: |
    Cut-cell FV with κ (fluid fraction) in storage and sources; every κ > 0 cell with an open face
    is an unknown
    Neumann, aperture FV: 2nd order with κ in storage/source; 1st order without it.
    unit storage (flow today) | stable, but the physical mass Σκc drifts −12 %, −5.5 %, −2.1 %
- rejected: unit storage, i.e. the legacy scalar's (first order; the Neumann eigenvalue 11 % off at 32 cells per diameter; 2–12 % mass loss under advection)
- why: κ in storage is what makes the Neumann limit second order and the advective mass exact (1e-16 in the 2-D annulus); the small cells it creates are handled by the dynamic implicit split, not by giving up κ

---

### Every κ > 0 scalar cell with an open face is its own unknown; slivers are never merged or linked
- area: flow
- source: flow doc/scalar_ibm_design.md §1.3, §2.4, §12 entry 2; doc/scalar_ibm_log.md round 2
- decided: 2026-10-02
- status: settled (design + orchestrator rulings, branch scalar-ibm; in force when it lands on main)
- quote: |
    Merging slivers costs the Neumann limit; every κ > 0 cell must be its own unknown.
- rejected: cell merging or linking of slivers (the H-k / Hf-1 link schemes: Neumann limit −4.2e-3 at order 1.0, against −6.2e-5 at order 2.0 for κ-FV with every cell its own unknown)
- why: one unknown per κ > 0 cell keeps every Robin number second order; the conditioning cost of tiny κ is carried by the probe closure (which never uses a cut cell's own tiny distance) and by the small-cell split

---

### The scalar unknown sets follow the snapped apertures; κ = 0 ⇒ all apertures 0 by the strict-sign rule
- area: flow
- source: flow doc/scalar_ibm_design.md §2.2 ("Fluid" means φ > 0 strictly), §2.4, §2.6; ruling D-WO7-1 (doc/scalar_ibm_log.md, WO-7 rulings; commit bb039d1)
- decided: 2026-10-02 (fluid), 2026-10-03 (solid, D-WO7-1)
- status: settled (design + orchestrator rulings, branch scalar-ibm; in force when it lands on main)
- quote: |
    **Fluid unknown:** κ > 1e-14 **and** Σ_f a^snap_f > 0.
    **"Fluid" means φ > 0 strictly.** A vertex with φ = 0 is solid. This makes a wall lying exactly on
    a face close that face, so κ = 0 never coexists with an open face.
    D-WO7-1 (Q-L): option (b). A solid unknown exists iff κ_s > 0 ∧ (Σ a_s > 0 ∨ the cell has a
    conjugate facet) — the solid mirror of the fluid's sealed rule.
- rejected: unknown sets from a κ that is not the apertures' own volume (plane-cube `plicVolume`: κ = 0 next to an open face, κ > 0 behind all-closed faces, i.e. division by κ and orphan rows; the 4³ `cs_` subsampling: slivers read κ = 0 with open faces); the design's first solid rule "κ_s > 0 and conjugate" (it admitted 95–192 uncoupled solid unknowns per rung whose transient rows m(ψ − ψⁿ) = 0 froze them, so G6's total-mass error stalled at 0.44); the strict mirror "κ_s > 0 ∧ Σ a_s > 0" (it would drop solid cells coupled only through a conjugate facet)
- why: a cell is an unknown exactly when the operator couples it, so there are no orphan or frozen rows; with D-WO7-1, G6 is second order on the total mass (1.91–2.00) and the uncoupled count is 0 on every gate run

---

### Sealed scalar cells (fluid or solid) are not unknowns; they are gated on their VOLUME, not their count
- area: flow
- source: flow doc/scalar_ibm_design.md §2.4, §9; rulings D-WO2-1 and D-WO7-1 (doc/scalar_ibm_log.md WO-2, WO-7 rulings)
- decided: 2026-10-03
- status: settled (design + orchestrator rulings, branch scalar-ibm; in force when it lands on main)
- quote: |
    D-WO2-1 — sealed cells. Gate (e)'s "0 sealed" is restated as: sealed volume Σκ·V over sealed cells
    ≤ 1e-6 of the fluid volume (the §9 threshold; measured ≤ 1.9e-9). The sealed count stays in the
    census. The sealed definition (§2.4) and the snapping rule (§2.3) are NOT changed.
    The excluded volume is in the census (`sealed_solid_volume`, with `solid_volume` = the conjugate
    solid κ_s V, physical) and gated ≤ 1e-6 of the solid volume (as D-WO2-1).
- rejected: a "0 sealed" count gate (impossible: the corner slivers whose faces all snap to 0 at the 1e-3 floor grow like (R/h)², 0–11 / 38–46 / 154–159 at R/h 8 / 16 / 32); making sealed cells unknowns (empty rows); changing the 1e-3 snap floor (it is the pressure's measured conditioning constant, and linear exactness needs both-ends snapping)
- why: the sealed volume is ≤ 1.9e-9 of the fluid volume and ≤ 1.6e-8 of the solid volume on every gate geometry; a fluid one above 1e-6 prints a resolution warning

---

### Scalar faces carry the plain aperture two-point flux
- area: flow
- source: flow doc/scalar_ibm_design.md D2, §1.4, §12 entry 3; doc/scalar_ibm_log.md round 3
- decided: 2026-10-02
- status: settled (design + orchestrator rulings, branch scalar-ibm; in force when it lands on main)
- quote: |
    The face-centroid flux interpolation makes no difference (JC vs JC-nofc agree to 3 digits), so it
    is not needed.
- rejected: Johansen–Colella face-centroid interpolation (no measurable change; costs symmetry and compactness)
- why: the 7-point part stays symmetric and compact, and the surrogate built on it stays SPD

---

### Immersed scalar walls use probe-flux: one probe on the facet normal, the BC eliminated per facet
- area: flow
- source: flow doc/scalar_ibm_design.md D3, §1.4, §3, §12 entry 4; doc/scalar_ibm_log.md rounds 1–3; gates G1–G3, G7 (log WO-3/WO-4)
- decided: 2026-10-02
- status: settled (design + orchestrator rulings, branch scalar-ibm; in force when it lands on main)
- quote: |
    **Conclusion.** The decisive ingredient is a wall gradient over a probe distance ≥ ~0.7 h,
    interpolated from neighbours. It never uses the cut cell's own value over its (possibly tiny)
    distance. One unknown set and one formula cover Neumann → Robin → Dirichlet at 2nd order, and the
    3-D stencil is compact: 27-point plus a reach of 2.
- rejected: flow's per-cell Dirichlet mask (order 0.7–1); the Gibou linear ghost alone; Papac/Gibou symmetric Robin (order 1.4–1.7, its Dirichlet limit a mask); the aperture + link hybrid (no symmetric compact scheme is second order at all Bi); the centroid two-point / series-resistance wall flux (order 1; its own entry); the quadratic normal probe (smallest error but erratic: signs and orders jump)
- why: second order at every Bi from 0 to ∞ in 2-D and in 3-D: G1 Nu 1.93/1.97, G3a Da 0.1–100 1.93–2.00, G7 Graetz 2.01–2.02, G2 1.89/1.94

---

### The scalar probe distance is s = 1.1·½Σ|n_a|h_a (0.55–0.95 h), the shortest that never needs the fallback
- area: flow
- source: flow doc/scalar_ibm_design.md D6, §3.1–§3.3, §12 entry 4; doc/scalar_ibm_log.md "probe-distance sweep" (2026-10-02); `jc.py probeN1.1`
- decided: 2026-10-02
- status: settled (design + orchestrator rulings, branch scalar-ibm; in force when it lands on main)
- quote: |
    The fallback (renormalization = local constant extrapolation) is what degrades short probes.
    Choose the probe so that the stencil never needs it.
    | AMReX κ rule | 762 | 7.3e-5 | 9.3e-5 | 0.7–1.2, erratic |
    | 0.3 h | 762 | 1.1e-4 | 1.5e-4 | 0.4–0.9, erratic |
    | 0.7 h | 0 | 8.4e-6 | 3.5e-5 | 2.0, reach 2 |
- rejected: AMReX's κ-dependent short probe dx_eb = max(0.3, (κ² − ¼)/(2κ)) h with renormalized fallback (762 fallbacks, order 0.7–1.2, erratic); a 0.3 h probe (order 0.4–0.9, erratic); a constant √3/2·h probe (the worst case of S(n), needlessly long: error grows with the distance, 0.7 h 3.5e-5, 1.0 h 1.5e-4, 1.5 h 4.5e-4)
- why: s ≥ S(n) guarantees every trilinear stencil cell of a planar wall is at least cut, so R0 holds on every smooth geometry (100 % on the isotropic sphere and pipe sets) and the reach stays within the G = 2 halo; the normal-dependent distance matches the constant 0.7 h at order 2.0 (probeN1.1)

---

### The immersed scalar wall flux is never a two-point / series-resistance flux over the cut cell's centroid distance
- area: flow
- source: flow doc/scalar_ibm_design.md §12 entry 4; doc/scalar_ibm_log.md round 1, round 5, round 7
- decided: 2026-10-02
- status: settled (design + orchestrator rulings, branch scalar-ibm; in force when it lands on main)
- quote: |
    Dirichlet: Gibou linear ghost 2nd order; mask 0.7–1; cut-cell FV with a centroid wall flux 1st.
    Robin, series-resistance FV: 1st order.
    | GFM series (= Liu–Fedkiw–Kang) | 1.2e-3 / 2.4e-2 | 7.5e-5 / 5.1e-3 | 4.5e-5 / 2.6e-3 | 2.0e-5 / 2.6e-4 |
- rejected: the centroid two-point wall flux and the series-resistance (GFM, Liu–Fedkiw–Kang) wall and interface flux (first order; at the Maxwell disc, d/h = 128, k₂ = 0.01, GFM L∞ 2.4e-2 against probe-flux 1.3e-4); a surrogate built on the centroid distance (ρ(I − S⁻¹A) = 0.995, BiCGStab 59–87 iterations against 8–9 with the probe distance)
- why: a distance that shrinks with the cut makes the flux depend on the cell's own (possibly tiny) value; the probe distance keeps both the accuracy and the conditioning

---

### Conjugate scalar transport is two fields on one grid in ψ = c/K, with the series-resistance 2×2 elimination at the fluid and solid probes (P2F)
- area: flow
- source: flow doc/scalar_ibm_design.md D8, §1.1, §1.3–§1.4, §12 entry 5; doc/scalar_ibm_log.md round 4, round 7 (`conj_peters.py`), WO-7 (G4, G6)
- decided: 2026-10-02
- status: settled (design + orchestrator rulings, branch scalar-ibm; in force when it lands on main)
- quote: |
    The one-field directional scheme imposes the jump of k ∂T/∂x along grid lines, not along the
    interface normal. On tilted interfaces its L∞ stays first order. P2F, with the true normal,
    probes and per-facet elimination, is 2–50× better in L∞ at every contrast and 3–10× better in
    L1, except at k₂ = 100, where DIR (tex reading) equals it.
    **Decision.** P2F remains the conjugate method. Peters' directional scheme is recorded as a measured
    alternative.
- rejected: Peters' directional one-field scheme (min-curvature T_ξ; Maxwell disc at d/h = 128, L1/L∞: DIRc 6.7e-5/6.0e-3, 5.7e-6/4.0e-4, 7.9e-6/4.3e-4, 1.9e-4/8.4e-3 against P2F 9.6e-6/1.3e-4, 4.1e-6/6.4e-5, 5.5e-6/9.2e-5, 2.0e-5/2.3e-4 at k₂ = 0.01 / 0.5 / 2 / 100; L∞ order ~1; no contact-resistance path; first-order Neumann limit); one field plus a side array; a mixture one-field surrogate (arithmetic coarsening across the jump); Das-style lagged partitioned coupling
- why: 3-D G4 orders 1.84–1.94 at Λ_s/Λ_f = 1e-2 … 1e3, exact (≤ 3e-11) at ratio 1, K exact, and G6 1.91–2.00 for all six (Λ_s, C_sK, K, R_c) cases; ψ = c/K keeps the coupling symmetric and the surrogate SPD; the two fields are full because the solid is 50–60 % of a packed bed

---

### Scalar cut-cell geometry is the fan-tetrahedron PL model on the marching-squares samples; the scalar apertures are ungated and snapped at both ends
- area: flow
- source: flow doc/scalar_ibm_design.md D4, D5, §2.2–§2.3, §2.6, §12 entry 6; log WO-1, WO-2
- decided: 2026-10-02
- status: settled (design + orchestrator rulings, branch scalar-ibm; in force when it lands on main)
- quote: |
    The fan-tet κ is the divergence-theorem volume of the same PL surface that defines the apertures.
    It is exactly consistent, bounded in [0, 1], and κ > 0 whenever any aperture is.
    So the scalar keeps its own fields `sax/say/saz`, and `ox_` is never touched.
- rejected: plane-cube `plicVolume(n, φ_c)` for SDF sources (inconsistent with the apertures on curved walls, edges and gaps); 4³ subsampling (`cs_`, quantized to 1/64); the cell-centre projection as facet centroid (O(h) off the facet in corner-cut cells, hence first order); reusing the gated pressure openness `ox_` (up to ~0.5 wrong at every centre-solid face, an O(1) flux error on a surface set)
- why: κ, apertures, facet area vector and centroid come from one polyhedron, so the PL divergence identity holds to round-off (5.6e-16) and a_f + a_s = 1 after snapping gives linear exactness; volume and area converge at order 2.00 (G-geom e, g)

---

### A scalar geometry sample within 1e-9 h of the wall is solid
- area: flow
- source: flow doc/scalar_ibm_design.md §2.2, Amendment A4; tests scalar_cutcell_face_walls{,_np2,_np4}; flow a8912ca
- decided: 2026-12-23 (USER, Desk card flow-scalar-fixes-land, option A)
- status: settled
- amends: "The scalar unknown sets follow the snapped apertures; κ = 0 ⇒ all apertures 0 by the strict-sign rule" (the strict-sign rule
  stays for every sample farther from the wall)
- decision: every corner, face-centre and cell-centre sample of the SCALAR geometry with |φ| < 1e-9 h (h = smallest spacing) enters as
  −1e-9 h. Momentum and pressure geometry are not touched. Solids one cell thick are not supported for scalars with flow.
- rejected: the snap to the fluid side (a one-cell plate would hold gas on both sides in one unknown and leak by diffusion); coupling the
  facet to the solid neighbour's row (writes to another cell or rank, and does not cure Dirichlet walls); shifting the wall (changes every
  result)
- why: a wall on, or within about 1e-14 h of, a plane of cell faces was dropped without a warning: on 29 nominally aligned grids the
  conjugate wall was lost 29 times, Dirichlet and Robin 15 times each; now 0. All values printed by the 24 scalar gates are unchanged.

---

### ScalarMG coarsens the surrogate with rediscretized coarse FACES and variational coarse WALL terms: the plain average of the level-0 terms at the FINE probe distance (Amendment A1)
- area: flow
- source: flow doc/scalar_ibm_design.md §5.2 Amendment A1, §5.3, §12 entry 7; doc/scalar_ibm_log.md WO-4, WO-4 completion; commits c1e312e (RAP evidence), 03435df, 35e183d; `tests/study/scalar_ibm/mg_coarse_wall.py`
- decided: 2026-10-03
- status: settled (design + orchestrator rulings, branch scalar-ibm; in force when it lands on main)
- quote: |
    Every lumped wall or interface term on a coarse level is the **plain average of its level-0
    value**, evaluated at the **fine** probe distance
    Rescaling s by the level size divides that energy by ~2^L. The coarse problem becomes softer than
    any prolongated function, by 2^L, exactly where the coarse cell cannot resolve the near-wall dip.
    The correction then overshoots by that factor.
- rejected: wall terms at the level's own probe distance s_L, the original design (stand-alone contraction 0.79 at the finest G1 and 3.1, divergent, on a periodic box with a Dirichlet sphere; 2-D 1.5–2.7; its rationale "keep the wall-to-face ratio level-independent" is refuted); Galerkin RAP (27-point coarse operators and an 8-colour sweep, no better overall: 0.28–0.36 in 3-D, 0.33–0.42 without a solid); extending CutcellMG; VelocityMG's staircase coarse operator (Dirichlet-like coarse walls, wrong for Neumann and singular closures)
- why: after A1 every gate geometry contracts at 0.17–0.32 (box, Neumann, no solid) and 0.50–0.52 (periodic isolated sink), G1 iterations 12/14/15 → 10/10/11, MPI parity at the default rtol (np 4) 7.3e-8 → 1.5e-13; this CONFIRMS for the wall term the amr entry "Rediscretized coarse momentum operators fail" — the face part stays rediscretized because the surrogate is in the rediscretizable family

---

### The scalar linear solve is BiCGStab + one ScalarMG V-cycle on the lumped-probe surrogate, with a max-norm relative stop (default 1e-10)
- area: flow
- source: flow doc/scalar_ibm_design.md D9, D11, §4.3, §5.1, §12 entry 8; doc/scalar_ibm_log.md round 5
- decided: 2026-10-02
- status: settled (design + orchestrator rulings, branch scalar-ibm; in force when it lands on main)
- quote: |
    **Conclusion.** Use BiCGStab (or GMRES/FGMRES), preconditioned by an MG V-cycle on the SPD
    lumped-probe surrogate.
    The cycle is a fixed linear operator, so plain BiCGStab is correct (no FGMRES).
- rejected: fixed RB-GS sweeps (the legacy 50-sweep path); (F)GMRES (restart storage and k reductions per iteration; FGMRES unnecessary for a fixed cycle); the centroid-distance surrogate (ρ = 0.995)
- why: 8–9 BiCGStab iterations for Dirichlet and 2–5 for Robin with an exact surrogate solve, mesh-independent; in 3-D G1 10/10/11 and G-iter met on every row

---

### Scalar small cells under advection: a dynamic implicit-FOU split relative to the bulk Courant number
- area: flow
- source: flow doc/scalar_ibm_design.md D12, §6.3–§6.6, §12 entry 9; doc/scalar_ibm_log.md round 6, WO-5 (G9)
- decided: 2026-10-02
- status: settled (design + orchestrator rulings, branch scalar-ibm; in force when it lands on main)
- quote: |
    small_i  ⟺  κ_i < 1  ∧  Δt·Out_i > max(½, C_bulk) · κ_i V
    A cut cell stays explicit exactly when its own Courant number is no worse than the bulk's.
- rejected (for now): weighted state redistribution (needs a ~3-cell halo; its gain sits where no-slip velocities make the flux O(h); recorded for VoF and slip walls, §13 Q8); explicit κ storage (blows up at min κ 4e-5); fully implicit FOU (more diffusive, L1 1.63 against 1.50)
- why: stable at full-cell CFL, mass to 1e-16, positive; in 3-D (G9) the cut band carries ≤ 4.5 % of the FOU L1 error at R_o/h 64, so Q8 is not triggered

---

### Scalar advection uses the projection's own constrained face flux; the scalar apertures weight diffusion only
- area: flow
- source: flow doc/scalar_ibm_design.md §6.1, §12 entry 10; doc/scalar_ibm_log.md WO-5 (G9b)
- decided: 2026-10-02
- status: settled (design + orchestrator rulings, branch scalar-ibm; in force when it lands on main)
- quote: |
    **One predicate** `Solver::scalarFaceFlux(a)` returns it. It must read the same openness as the
    divergence kernel of the projection in force.
- rejected: the scalar apertures for advection (not the projection's constraint, so Σ F ≠ 0 per cell and constants are not preserved)
- why: G9b: a constant stays exactly 1 (max|c − 1| = 0) under staggered, 'gauge-exact', 'plain' and 'embed'; wrong openness gives ~1e-2

---

### Cut-cell scalars refuse the ghost projection (collocated 'ghost', staggered set_ghost_projection) and, for now, collocated open faces
- area: flow
- source: rulings D-WO5-4 (§13 Q13) and D-WO5b-1 (doc/scalar_ibm_log.md WO-5, WO-5b); `Solver::scalarCutRefusals` (src/flow_ibm_scalars_cutcell.hpp)
- decided: 2026-10-03
- status: settled (design + orchestrator rulings, branch scalar-ibm; in force when it lands on main); the open-face refusal is reversible once the collocated `uf_` outlet issue is settled
- quote: |
    **D-WO5-4.** The collocated 'ghost' scheme is refused for cut-cell scalars (Q13): its face field
    is not divergence-free under any openness (2–4.5e-2). Collocated users select gauge-exact, plain
    or embed.
    **D-WO5b-1 (Q-I).** Collocated open faces stay REFUSED for cut-cell scalars (option c).
- rejected: advecting with the ghost projection's face field under its binary openness `oxb_` (divergence 4.3e-2 of max|F|) or the geometric `ox_` (2.0e-2): a constant drifts 4.1e-2 / 0.80 / 1.28 at bulk Courant 0.016 / 0.47 / 0.86; capturing the collocated high-side boundary flux after `project()` (the plane holds the opposite face's values: a constant drops 0.48 in the outlet column in one step)
- why: the ghost constraint is the binary divergence PLUS the closure delta (`gpDivergDelta`), so no openness-weighted flux of it is divergence-free; this is design revisit item (iii) for 'ghost', the AUTO default of SolverColocated, so a cut-cell scalar there needs an explicit `set_collocated_scheme('gauge-exact' | 'plain' | 'embed')`

---

### Scalar conservation is exact in the discretization; the solver residual is reported as a defect, never fixed up
- area: flow
- source: flow doc/scalar_ibm_design.md D13, §6.4, §9, §12 entry 11; gates G3b, G9, G9c, G-adv (v) (log WO-3 … WO-5c)
- decided: 2026-10-02
- status: settled (design + orchestrator rulings, branch scalar-ibm; in force when it lands on main)
- quote: |
    Conservation is exact for the discretization; the budget reports the linear-solver defect; **no
    mass fix-up**
- rejected: a post-solve uniform mass correction
- why: the budget identity closes to round-off (≤ 2.8e-14 of d_mass per step, ≤ 1e-11 of the gross budget for steady solves, D-WO5c-1); a large defect means a loose tolerance and must stay visible

---

### Steady scalar advection is preconditioned by a V-cycle on the ADVECTIVE surrogate (Amendment A2)
- area: flow
- source: flow doc/scalar_ibm_design.md §6.7 Amendment A2, §12 entry 13; doc/scalar_ibm_log.md WO-5 (Q-H), WO-5c; `tests/study/scalar_ibm/mg_advection.py`; commits a61f88e, e1127ed, 7a3e5fb
- decided: 2026-10-03
- status: settled (design + orchestrator rulings, branch scalar-ibm; in force when it lands on main)
- quote: |
    In **steady mode with advection** the V-cycle runs on the **advective surrogate**
    S_adv = S + the implicit-FOU couplings, on every level.
    **Coarse advection: the summed positive parts of the sub-face fluxes.** This is the
    piecewise-constant Galerkin value.
    **Transient mode, and steady mode at rest, are unchanged and stay bitwise.**
- rejected: the symmetric lumped surrogate for steady advection (preconditioned spread β ≈ Pe_h N/2π; 3-D 13 → 40 → 89 iterations at Pe_h 0 / 0.1 / 0.3 and no convergence at 1); advection at level 0 only (2-D 35 / 119 / 222 at Pe_h 0.1 / 1 / 10 — the failing modes are the low ones); a symmetric surrogate with the upwind diffusion sym(A) (β → N/π); pseudo-transient continuation (the same spread on every step, or O(N²) steps); GraphAMG on the assembled FOU operator (SPD design with a Chebyshev smoother, no MPI path); defect correction around the same preconditioner; VelocityMG's restricted-velocity coarse upwinding (not divergence-free on the coarse grid); downstream or line smoothers (no order on a periodic torus; not parallel on a GPU block or across MPI blocks); the net (signed-sum) coarse flux (measured identical, but drops the coarse exchange diffusion); F- or W-cycles as the default (they halve the count but change the cycle; recorded escalation §13 Q18)
- why: 3-D G-adv converges everywhere to Pe_h 10: (a) 8/13/23 and 10/17/33 iterations, closures 5/8/12 and 7/10/17, growth ≤ 1.43× per doubling, C4 contraction ≤ 0.764, the solution unchanged (9.8e-12); the transient and at-rest paths are bitwise unchanged (170/170 arrays)

---

### The transient ScalarMG level rule switches to the full table at κ_A = 1 + 4 dt'D'Σw_a ≥ 25 (Amendment A3, ruling D-WO9-3)
- area: flow
- source: flow doc/scalar_ibm_design.md §5.2 Amendment A3 + its D-WO9-3 paragraph; doc/scalar_ibm_log.md D-WO9-2 and the WO-10 entry; `ScalarMG::kFullTableKappa` (src/scalar_mg.hpp); commits bdc957c (13, named), b9c8ca0 (25)
- decided: 2026-10-04
- status: settled (design + orchestrator rulings, branch scalar-ibm; in force when it lands on main)
- quote: |
    *D-WO9-3 (2026-10-04) — the switch moves to κ_A = 25.* The orchestrator relaxed G-iter's bound on
    the **cold first step** to ≤ 12; warm steps stay ≤ 10.
    κ_A = 25 is the largest measured value at which level 0 is measurably cheaper (table above); at
    49 the two tie.
- rejected: κ_A = 13, the design's value, kept by D-WO9-2 only because level 0 there took 11 iterations on one cold first step against G-iter's ≤ 10; κ_A ≈ 49 (cost alone: a tie, 15 against 10 iterations, not measurably cheaper)
- why: per advance on the 128³ bed level 0 is 1.05–1.24 vs 1.93 s at κ_A 7, 1.23 vs 1.69 s at 13, 1.35–1.55 vs 1.86–2.04 s at 25; host advance ÷ projection at G-perf's condition 1.50 → 1.05; bitwise unchanged outside 13 ≤ κ_A < 25

---

### The scalar-transport and phase-change energy API is physical under an armed extent, converted at the boundary
- area: flow
- source: flow `db28d0c` `3e24920` `1c80540` `c978aeb` `5efd9fa` (branch scalar-units); `src/flow_ibm.hpp` UnitScales comment "Scalar transport and the phase-change energy path"
- decided: 2026-10-02
- status: settled (USER DIRECTIVE 2026-10-02: "Do not leave it, but fix it.")
- quote: |
    A transported scalar (temperature, concentration) is never rescaled; every other scalar/energy
    quantity converts by its M-L-T dimension in the internal system (length hRef, time tRef, mass
    rhoRef*hRef^3): diffusivity x tRef/hRef^2, mass flux x tRef/(rhoRef hRef), latent heat
    x tRef^2/hRef^2, conductivity x tRef^3/(rhoRef hRef^4), rho c_p x tRef^2/(rhoRef hRef^2),
    R_int x rhoRef hRef/tRef, divergence source x tRef. Constants are kept verbatim and re-derived
    when a scale is pinned (order-independent); the two FIELD setters (set_mass_flux*,
    set_divergence_source) raise under an extent until set_rho/set_dt have run. Closures on
    rho/mu/force_* take physical parameters (inputs are unscaled fields). Getters
    (vof_interface_area, phase_change_diagnostics, the budget and carry ledger) report physical.
    The operator-flux mdot without set_phase_change_energy RAISES under an extent: its constant-D
    flux carries an implicit rho c_p of one internal unit.
- rejected: documenting the scalar/energy surface as internal (cell) units — "silently wrong" is the failure class U3's four missed setters already showed; converting fields set before the scales are pinned with whatever scale was current (silently wrong if set_rho/set_dt come later); interpreting the constant-D operator mdot's implicit rho c_p as "1 in the caller's units" (unit-system dependent physics)
- why: the plan's contract is one consistent physical system in and out; gates units_scalar_scale_invariance (9.6e-16), units_scalar_sine_decay (exact BE amplitude to 8e-14, order 1.98 on cubic and box cells), units_phase_change_scale_invariance (<= 1.7e-13 incl. 12 full sucking-interface steps); cell units bit-identical (12/12 state hashes)

---

### Collocated AUTO default = ghost projection (2026-08-25), superseding "ghost as production is a dead end"
- area: flow
- source: flow `c672014`, core `7472306` (commit messages); memory `archive/collocated-attractor-campaign.md:53`
- decided: 2026-08-25 (user decision; recorded in the register 2026-10-08)
- status: settled
- quote: |
    [flow c672014:] DEFAULT SWITCH: collocated scheme AUTO = ghost (user decision 2026-08-25)
    SolverColocated resolves its scheme at set_solid: AUTO (the new default) selects the GHOST
    fluid-only projection -- family-free, unconditionally stable, protocol-independent
    (doc/collocated_invisible_subspace.md; clean ladders both beds, Z&H anchor) -- and falls back
    to gauge-exact with a stderr notice on the configurations ghost v1 does not support (porous /
    variable-rho / domain-BC / Chebyshev / analytic overrides / fluid-only instruments). Any explicit
    set_collocated_scheme / set_face_interp / set_ghost_projection / set_fluid_only_constraint call
    disables AUTO, so every existing explicit configuration is unchanged.
    [core 7472306:] AmrFlow AUTO = ghost projection [...] with an aperture fallback + stderr notice
    when the finest band is too thin for the overlay.
- rejected: gauge-exact (ex mode 9) as the unconditional collocated default, chosen by the 2026-08-18 A/B; the 2026-08-20 verdict's "ghost as production" dead end
- why: the collocated-attractor campaign (flow `doc/collocated_invisible_subspace.md`) found ghost family-free, unconditionally stable and protocol-independent, with clean convergence ladders on both beds and the Z&H anchor; validation: AUTO == archived ghost trajectory digit-for-digit, explicit gauge-exact == its record, regression ×3 green, 33/33 MPI ctests, AMR ctests CUDA + OpenMP
- supersedes: the "ghost-as-production" part of "Mode-10 quadrature, Seo-Mittal pressure-only split, and ghost-as-production are all dead ends" (mode 10 and Seo–Mittal stand)

---

### The host pressure-bottom factor runs a bitwise host-only schedule, with its own team constant (2)
- area: flow
- source: flow `62f91ef` `591bde4` `d8cd5ca` (commit messages); `src/mg_bottom_direct.hpp` (hostAssemble / hostInvert / hostBorder), `src/mac_cutcell_mg.hpp` kBottomHostFactorTeam; `doc/vof_step_performance_log.md` "A(b)"
- decided: 2026-10-08 (A(b) USER DECISION: faster factor, bitwise, before factor reuse; team constant = implementer DECISION, genoa sweep pending)
- status: superseded (2026-10-09) by "The host pressure-bottom factor runs a bitwise host-only schedule, with its own team constant (6)" — the schedule and the own-constant rule stand; the value 2 -> 6 (genoa sweep)
- quote: |
    On a host backend the factor runs a second schedule of the same arithmetic: every stored scalar
    is the team algorithm's expression with its operands in the same order, but the work is cut into
    a few barrier-free phases per tile and each phase computes many independent outputs in a
    vectorizable lane loop instead of one serial dot product per thread. Its factor storage (Q, Y,
    e, s, stat) is bitwise identical to the team algorithm's on the same backend (ctest
    bottom_direct U8). [kBottomHostFactorTeam = 2:] two is the fastest size that is also stable
    under load. Device code untouched (if constexpr on CCMem == HostSpace).
- rejected: running the device team algorithm on the host (≈170 team barriers per plane, every scalar a serial latency-bound dot: 5.6-6.5 ms per factor at its best T 4-8, 11 ms at T 1); sharing kBottomHostTeam = 8 with the FCG solve kernel (the host schedule at T 8: 1.43-1.88 ms vs 1.05-1.09 at T 2); reordering any accumulation for speed (would change bits; A(a) factor reuse is a separate, numerics-changing decision)
- why: bench_bottom_factor (walls-y 16x12x8, P 12, b 128 = the bubble column's bottom), workstation 5965WX under load ~20, ms per factor: old team T 1/2/4/8/16/24 = 11.0/7.9/5.7/5.6/6.4/6.5; host schedule T 1/2/3/4/6/8 = 1.44-1.51/1.05-1.09/0.93-1.79/0.86-1.70/1.43-1.69/1.43-1.88; production kprof 1x24 mg_bottom_factor 6.6 -> 1.5-1.8 ms/step (genoa S-1 base 16.9). Gates: factor bytes identical to main (host and CUDA, walls-y + periodic/border), U8 incl. the restart path with a negative control, host G-BIT (state_hash + np2 + 50-step 'direct' dump at OMP 1/8/24), CUDA G-BIT, host battery 231/231

---

### Tier-3 PV fit: each interfacial cell's PLIC polygon is built once per curvature pass (per-cell cache), never once per target
- area: flow
- source: flow `bb95f97` (WO-2a), core `4806f87` (v1.5.0); `doc/vof_curvature_cost_design.md` §2.3, §5; `doc/vof_step_performance_log.md` 2026-10-09
- decided: 2026-10-08 (design G); landed 2026-10-09
- status: settled
- quote: |
    The tier-3 PV fit takes each interfacial cell's PLIC polygon from a per-cell cache filled in the
    planes pass (indexed by a slot map), not rebuilt for every target that uses it. Bitwise.
- rejected: rebuilding the polygon per target (15.6 builds per cell per pass, plicPolygon 50.0 of 81.2 ms of tier 3); a dense per-cell cache over the extended block
- why: harness tier 3 78.8 -> 22.2 ms with WO-2c; G-BIT host znver3 + generic + CUDA (state_hash 12 + np2, 50-step dump, census). Note: `VofCurvature::cache_` is sized to listG_'s capacity, which on the structured path equals a dense cache (224 B·(n+4)³, lazy)

---

### Tier-3 PV terms come from per-cell polygon area moments, accumulated entry-parallel on the device (recorded round-off change)
- area: flow
- source: flow `17ba0f9` (WO-3; commit message has the state_hash table), `1ee216d` (WO-2b compaction); `doc/vof_curvature_cost_design.md` §5.4; log 2026-10-09
- decided: 2026-10-09 (USER accepted G-Q1, the round-off change; C1 amendment = coordinator ruling)
- status: settled
- quote: |
    Per-cell 3-D polygon area moments (PvMoments), transformed into each target's frame, replace
    the cached polygons; the device team body compacts the neighbours (canonical offset order kept)
    and sums each of the 27 lower/b entries serially in canonical order on its own lane. The moment
    build (curvMomentsBuild) and the team body (curvFallbackTeam) are __noinline__ in the DEVICE
    pass only, so the batched and per-block kernels run one compiled body. Do NOT re-inline them
    on the device: inlined, nvcc contracts them differently per kernel and batched != per-block.
- rejected: per-target Green's-theorem moments (2.6× slower, FP64-heavy); a centroid point fit; a smaller support; one lane accumulating all 42 entries (FP64-issue-bound); thread per target; a warp reduction; a CUDA tolerance on the batched == per-block gate C1
- why: vs WO-2b, 50-step max rel host 2.71e-14 / CUDA 2.47e-14 (N50 2.52e-9), iterations identical, κ 3.6e-15 / 4.4e-15, census identical; only vof_droplet's hash changes. RTX 5080 tier 3 3.55 -> 0.575 ms, curvature stage 6.19 -> ~3.3 ms (shared GPU). The single-lane vs entry-parallel difference is FMA contraction (bitwise with --fmad=false), not order
- supersedes: the one-lane accumulation of "PV curvature fallback: one team per target cell, canonical-order accumulation" (team shape and canonical order stand)

---

### Height-function columns stay 7 cells; longer (Popinet/TBFsolver-style) column walks are rejected
- area: flow
- source: `doc/vof_curvature_cost_design.md` §2.6 (gate B sphere, harness replay)
- decided: 2026-10-08 (design G)
- status: settled
- quote: |
    The cells only a long column closes are the steep-slope cells where height functions are
    inaccurate; fewer tier-3 cells via longer columns is not a saving worth its error.
- rejected: 9- and 11-cell columns to cut tier-3 work
- why: gate B sphere max-error order 1.86 -> 1.50 (9) / 0.92 (11); max error at 64³ 3.8e-3 -> 6.3e-3 / 1.4e-2

---

### The PV normal equations accumulate only their lower triangle and diagonal
- area: flow
- source: flow `bb95f97`; core `4806f87` (T3)
- decided: 2026-10-08 (design G)
- status: settled
- quote: |
    curvSolveSym reads nothing above the diagonal, so only the lower triangle and diagonal are
    accumulated. Bitwise.
- rejected: the full 6×6 accumulation (dead work)
- why: core T3 0 mismatches over 1e5 cases; flow G-BIT host + CUDA

---

### USER: the FP32 V-cycle and the projected initial guess stay opt-in; the pressure-solve defaults do not change
- area: flow
- source: USER ruling 2026-10-15 (`bubble_column_perf/gate_proj/DECISIONS_PROJ.log`); flow `23a9c8c` (revert of the D default `37f8f5f`), `2a59131` ('auto' restored as an opt-in value); `doc/vof_projection_cost_design.md` Outcome
- decided: 2026-10-15 (USER: "yes, I take the recommendation")
- status: superseded for the V-cycle precision by the USER ruling of 2026-10-19 (below); the initial-guess half stands
- quote: |
    The FP32 V-cycle preconditioner stays opt-in ('fp64' default) and the projected guess stays
    opt-in ('zero' default, E1 not promoted). Both setters take 'auto' as an OPT-IN value meaning the
    fast path where eligible, else the default path, on every backend; the forced value
    ('fp32' / 'projected') raises where ineligible. Revisit the defaults only with an FP64 restart on a
    cap or breakdown and a distributed FP32 V-cycle / E: serial <-> np=1 bit-exactness is flow's contract.
- rejected: 'auto' as the default on device backends (37f8f5f, reverted): single-rank-only fast paths as defaults break serial <-> np=1 bit-exactness, and under 'auto' a GPU solve can cap where FP64 converged with nothing but the iteration count to show it; promoting E (E1) on its 0.83-0.87 iterations/step; dropping D's 'auto' while E keeps one (asymmetric API, 23a9c8c, restored in 2a59131)
- why: CUDA battery at 37f8f5f: 223/232 — eight np1 tests that compare a distributed np=1 run bitwise with a single-rank run (sdflow_colocated, varmu, cellforce, cutcellmg_aniso, vof_wetting, vof_wetting_dynamic, movingscene_advect, wall_slip; e.g. varmu du 5.6e-16) and units_scale_invariance (p 2.0e-11 / 1.05e-10 vs TOL 1e-13: FP32 weight rounding is not scale-invariant). Review finding 3 (`gate_proj/REVIEW_C0_D_G.md`): walled hydro slab 1e3/1e4, FP32 capped where FP64 took 123-135 iterations; `pressure_solve_failed()` is set only on breakdown

---

### The FP32 V-cycle preconditioner (D) runs below the exact FP64 PCG/FCG; opt-in ('fp64' default, 'fp32' forced, 'auto' where eligible)
- area: flow
- source: flow `d4888f6` (D0), `fcc3c0e` (D1), `4037569` (D2), `8b2e30b` (D3 commit 1), `6d24627` (review findings 4, 5), `2a59131` ('auto'); `37f8f5f` (D default) reverted by `23a9c8c`; `doc/vof_projection_cost_design.md` §4, §13 G-D1..G-D4, §15 Q-P1/R-4; `doc/vof_step_performance_log.md` "WO-D1".."Landing"
- decided: 2026-10-09 (design, USER "yes, to all"); default ruling 2026-10-15 (USER: opt-in)
- status: settled
- quote: |
    Per non-bottom level FP32 face weights WX, WY, WZ (diagonal derived, never stored), FP32 iterates
    and flux-form arithmetic, the input scaled by an exact power of two; the Krylov matvec, dots, mean
    projection and stop test stay FP64 and the bottom is FP64. Eligible: single rank, no outflow face,
    no overlay solve, even inner dimensions on every non-bottom level, a double outer operator, face
    weights in [1e-30, 1e30], mean-removal scope 'fine', a PCG / FCG driver. FP32 data are built only
    where the configuration can be eligible (fp32Carriable), so 'fp64' builds nothing.
- rejected: float band storage with a stored or independently rounded diagonal (u*kappa on near-null modes, §4.2 P4); FP32 faces with FP64 arithmetic ('D-lite': device stays FP64-issue-bound); a stored FP64 diagonal (8 B/cell for a derivable value); FP32 on the coarse levels only (14 % of the bytes); BF16/FP16 faces (not now); D under Chebyshev / standalone V-cycle / BiCGStab (out of v1)
- why: projection A/B (prof.py 30 steps, rtol 1e-8, 3 interleaved rounds, D5 build): CUDA 12.28 -> 9.96 ms (0.811), host 1x8 0.892, 1x24 0.884; iterations 10.0 = 10.0. G-D4 ('fp32' vs FP64): rel 2.4e-14..5.0e-14, iterations 500/653 identical, d1cmp PASS (column 21103 = 21103). G-D3 on the 53 probe configurations where FP64 converges: 12664 -> 12666 iterations, none capped. Limit (R-4): walled hydro slab 1e3/1e4 caps (see the USER opt-in entry)

---

### G-D3 rulings: the health criterion is relative, the gates are scoped to where FP64 converges, no contrast bound in eligibility
- area: flow
- source: `bubble_column_perf/gate_proj/DECISIONS_PROJ.log` 2026-10-15; flow `doc/vof_projection_cost_design.md` §4.4.1, §13 G-D3, §15 R-4 (amended), Outcome (premise correction); log "Phase 3b"
- decided: 2026-10-15 (coordinator, no architect pass; premise corrected by the reviewer the same day)
- status: settled (the rulings); the reason given for "no contrast bound" was FALSE — see why
- quote: |
    (e) FP32's per-solve median health ratio <= 1.1x FP64's on the same case (not an absolute 1e-2);
    (a), (d), (e) scoped to configurations where FP64 converges in every solve; no contrast bound in
    eligibility; !meanRemovalAll_ is eligibility item 6 (FP32 implements the fine-scope mean removal only).
- rejected: the absolute health median <= 1e-2 (unattainable by the FP64 V-cycle itself); a looser factor than 1.1; WO-D4c, the resident FCG (the host-loop FCG fails the same items with FP32)
- why: FP64 health medians: bubble column PCG 0.32-0.47, FCG 0.064-0.084, FP32 identical (R != cP^T, §4.2 P7); on G-D1's cyl/pack at 1e4 FP64 breaks down or caps, so the medians cover different iteration counts. PREMISE CORRECTED: "a contrast bound would exclude the bubble column" is false — the column's density ratio is 50 (rho_g/rho_l = 0.02), so a bound in (50, 1e3) keeps it eligible. Moot while FP32 is opt-in; for a default flip the review prefers an FP64 restart on a cap to a contrast metric (which would penalise IBM cut faces)

---

### Reduced-precision operators are stored as face weights; the diagonal is derived, never stored; FP32 arithmetic uses the flux form
- area: flow
- source: flow `fcc3c0e` (D1), `4037569` (D2); `doc/vof_projection_cost_design.md` §4.2-§4.4; log "WO-D1", "WO-D2"
- decided: 2026-10-09 (design D, the precision-policy rule's corollary)
- status: settled
- quote: |
    Each face weight is stored once and read by both cells, so the FP32 operator keeps A*1 = 0 and
    symmetry exactly and is spectrally equivalent to the FP64 one within (1 +- 2^-24), independent of
    the contrast. Evaluating AC*x_i - sum w x_j in FP32 adds an error ~u*AC_i|x_i| per application:
    the AC form is barred from FP32 arithmetic.
- rejected: the AC (stored-diagonal) form in FP32 — the retired float storage's failure mode, a non-Laplacian diagonal perturbation of relative size u*kappa(A) on near-null modes (24 on a 256^3 bed at 1e4)
- why: G-D1: symmetry <= 3e-19, max|w/t - 1| <= 5.93e-8 (2^-24 = 5.96e-8), FP32 decoupled set = FP64 AC < 1e-30 set on every level (pack L0 46541 = 46541); residual of c*1 exactly 0; dense tool: lambda_min of sym(M32) equals FP64's to 6 digits in 16/16

---

### The FP32 V-cycle's input is scaled by an exact power of two (2^-e, e = ilogb max|r|)
- area: flow
- source: flow `4037569`, `8b2e30b`, `191bba3` (the E entry exponent, review E0/X1 finding 8); `doc/vof_projection_cost_design.md` §4.4.4; log "WO-D2"
- decided: 2026-10-09 (design D)
- status: settled
- quote: |
    The FP64 input r is scaled by 2^-e, e = ilogb(max|r|) of the vector being preconditioned, rounded
    once to FP32, and the output scaled back by 2^e; both scalings are exact. As built: on entry e =
    ilogb(r0), which under E is the stop reference max|P b| (the only value the host holds), not
    max|r| of the guess residual -- inert by scale covariance away from the FP32 denormal range.
- why: G-D2(a): B(2^k r) = 2^k B(r) bitwise for k = -40, 0, 37 on host and CUDA — the FP32 V-cycle is scale-covariant, so the residual's magnitude never reaches the FP32 range edges

---

### The velocity MG stays FP64
- area: flow
- source: `doc/vof_projection_cost_design.md` §4.3, §14 item 4
- decided: 2026-10-09 (design D)
- status: settled
- quote: |
    The VMG solve is a stationary V-cycle iteration: its level-0 smoother defines the fixed point, so
    FP32 there would solve the FP32 operator (the double-diagonal lesson).
- rejected: an FP32 velocity V-cycle (levels >= 1 only would save <= 0.4 ms)
- why: no code change; recorded with D so the precision split is not "completed" later by mistake

---

### The float-operator guard also flags float template arguments and defaults
- area: flow
- source: flow `d4888f6` (D0); log "WO-D0"
- decided: 2026-10-09
- status: settled
- quote: |
    `no_float_operator_casts` flags X<float>, X<float, ...>, X<..., float> and class|typename R = float
    outside `// PRECISION-EXEMPT: <reason>`; `using VReal = float;` carries the marker.
- why: the extended guard found 8 lines (the note named 2), all marked with their reason (the §13 FP32 bottom factor; four pre-G.6 float defaults whose production instantiations name mreal/MReal); a planted unmarked `BottomDirect<float>` fails the guard (rc 1)

---

### Host Krylov sum reductions in CutcellMG use 4 x-lanes per row (C0, recorded, host only)
- area: flow
- source: flow `8d8e5fd` (commit message: the 13 host state_hash re-baselines); `doc/vof_projection_cost_design.md` §6; log "WO-C0", "Phase 2 end"
- decided: 2026-10-09 (design C, Q-H4 triggered by Snellius S-1)
- status: settled
- quote: |
    ccReduce3Lanes: dot / dotTo / copyDotTo and every removeMean sum on a host backend (single rank
    and distributed) sum 4 x-lanes per row; max reductions and the fluid count keep ccReduce3; the
    device branch is ccReduce3. Bitwise per thread count.
- rejected: keeping the 1-lane add chain (3.4 cycles/cell at OMP 1, latency-bound)
- why: G-NUM-P vs the phase-1 reference: max rel 2.5e-14..6.5e-14 (N50 1.48e-8 / 2.52e-9), iterations identical (500 / 653 over 50 steps), d1cmp PASS (21103 = 21103, drift 5.2e-12); CUDA bitwise. Microbench: 0.27x per launch at OMP 1

---

### C0's gain is unproven on the workstation; the genoa S-3 run decides it
- area: flow
- source: `bubble_column_perf/gate_proj/DECISIONS_PROJ.log` (C0), `s3/DECISIONS_coord.log` 2026-10-09; flow log "Phase 2 end"
- decided: 2026-10-09 (coordinator)
- status: in force — settled 2026-10-16 by genoa S-3 (job 28122155): C0 KEPT
- quote: |
    C0 stays although its per-launch gate (<= 0.5x) was not met on the workstation; the genoa S-3 run
    decides it. If C0 is no gain there, reconsider it through a new entry (revert C0, redo C1-C4 on
    the 1-lane order).
- rejected: reverting C0 on the workstation timing (C1-C4 are built and gated on its order)
- why: workstation 1x24, low load: mgdot per launch 1.11 / 1.00, mgmeanr 0.74 / 0.85 (two re-measures). A level-0 dot moves 12.6 MB in 53-64 us = 200-240 GB/s: bandwidth-bound at 24 threads, so the lanes buy nothing there; the §3.2 premise (175 us/launch, add-chain-bound) was measured on genoa
- outcome 2026-10-16: genoa S-3 (job 28122155, flow log "S-3 on genoa"): reduction family 8.82 -> 2.16 ms/step; per launch mgdot+mgmeans 174+79 us -> mgmeans_dot 103 us, mgmeanr 174 -> mgmeans_max 72 us (0.41x, gate met). Package total 1x24 82 -> 62.6 ms/step

---

### Host Krylov reduction fusion (C1-C4) is host single-rank only, bitwise vs C0
- area: flow
- source: flow `ee29538` (C1), `165b9b8` (C2), `619e13a` (C3), `07595cd` (C4); `doc/vof_projection_cost_design.md` §6; log "WO-C1..C4"
- decided: 2026-10-09 (design C, perf §14.3 H-5 confirmed with amendments)
- status: settled
- quote: |
    Under hostKrylovFusion() (host memory, single rank with the fluid count, fusedWrapReads(),
    singular operator, level 0 at width G): p.Ap in the level-0 matvec (C1), the fluid sum of r in the
    x/r update (C2), max|r| in the mean subtract (C3), r.z in the V-cycle exit mean subtract (C4).
    Elsewhere the separate kernels; the device is unchanged.
- rejected: device fusion of the Krylov reductions (Q-P12: ~ -0.5 ms on the GPU for a device re-baseline)
- why: launches/step 1159.2 -> 1107.0 = -4.0 per PCG iteration (13.05 iterations/step, 1x8 kp); G-BIT host vs C0 and CUDA PASS for each

---

### Host wrap kernels peel the row ends (S), bitwise
- area: flow
- source: flow `7bc4012` (WO-P0 go), `1d8743c` (S); `doc/vof_projection_cost_design.md` §9; log "WO-S", "Phase 2 end"
- decided: 2026-10-09 (go rule: peeled pass >= 1.2x)
- status: settled
- quote: |
    ccWrapRowPeeled / ccWrapForPeeled in the host branches of cutcellSmoothColorFaceWrap,
    residualCutcellFaceWrap and applyCutcellOpExactWrap: per row the y/z offsets once, the first and
    last cell with ccWrapNbrs, the interior with i +- 1. Same cells, body and operands: bitwise.
- why: WO-P0 1.28-1.40 (GO); production pass 0.263-0.308 -> 0.180 ms at OMP 24, 3.17 -> 1.16 ms at OMP 1; `cc_smooth` per launch 1.35x at 1x24, low load. Not applied (open): applyCutcellOpFaceWrap and C1's fused matvecDotTo

---

### All-fluid level flag, precomputed fluid count and no staging copies in the pressure and velocity MG (H), bitwise
- area: flow
- source: flow `e2b2238` (H-1), `63603e8` (H-2a), `9231daf` (H-2b), `ca5306c` (H-2c), `01162f8` (H-2d); `doc/vof_projection_cost_design.md` §8; log "WO-P0"
- decided: 2026-10-09 (design H; the 4-copy end state accepted by the coordinator)
- status: settled
- quote: |
    Host single rank: an all-fluid flag and a precomputed fluid count per level; the pressure face
    coefficients built straight into MG level 0; no level-0 staging in the resident PCG (p = z fused
    into r.z); the zero-guess matvec skipped; the VMG solve on the caller's Views.
- rejected: WO-H4 (ibm_build_diff_var) and WO-E0b, dropped by the coordinator for token economy
- why: host deep copies/step 11 -> 4 (the remaining r <- rhs1 and 3x uOld <- u are outside §8); every item G-BIT host + CUDA

---

### The host pressure-bottom factor runs a bitwise host-only schedule, with its own team constant (6)
- area: flow
- source: flow `1090b21` (team 2 -> 6), `62f91ef` `591bde4` `d8cd5ca` (the schedule); `src/mac_cutcell_mg.hpp` kBottomHostFactorTeam; log "A(b) genoa confirmation", "WO-P0"
- decided: 2026-10-08 (schedule, USER A(b)); 2026-10-09 (value 6, genoa sweep)
- status: settled
- quote: |
    On a host backend the factor runs a second, barrier-light schedule of the same arithmetic (factor
    storage bitwise identical to the team algorithm's, ctest bottom_direct U8), with its own team
    constant kBottomHostFactorTeam = 6, independent of the FCG solve kernel's kBottomHostTeam = 8.
- rejected: running the device team algorithm on the host; sharing kBottomHostTeam = 8; the provisional value 2 (workstation-chosen)
- why: genoa walls-y P12 b128 sweep: T = 6 1.08 ms per factor vs 1.51 at T = 2, 1.20 at T = 8; G-BIT host PASS (10.00 it/step), bitwise by construction
- supersedes: "The host pressure-bottom factor runs a bitwise host-only schedule, with its own team constant (2)" (the schedule and the own-constant rule stand; the value 2 -> 6)

---

### The momentum stop residual is one max-reduction at the live site, the RB-GS sweep loop (F-1)
- area: flow
- source: flow `fdbcd2f`; `doc/vof_projection_cost_design.md` §7; log "WO-F1 / WO-F2"; ruling F-1 (`gate_proj/DECISIONS_PROJ.log`)
- decided: 2026-10-09 (coordinator: apply at the live site)
- status: settled
- quote: |
    residualVarPinMax / diffResidualMax form each cell's residual with the verbatim body, take r = 0
    on the held plane, and return max|r|, max|b - r|, max|b| with no write of velRes_. Bitwise.
- rejected: applying it in VelocityMG::solve, as the design named (the bubble column's momentum never reaches it)
- why: 1x8 kp: vmg_maxabs 14.25 -> 0, vmg_maxabsdiff 11.25 -> 0, vmg_zero_plane -> 0; launches/step 1107.0 -> 1078.2; G-BIT host + CUDA

---

### Momentum ghost fills: skip a fill identical to the previous one; the <= 25 bc_vel target is not taken (F-2, F-2b)
- area: flow
- source: flow `af4aca7` (F-2), `fc1a712` (F-2b); `doc/vof_projection_cost_design.md` §7; log "WO-F1 / WO-F2", "WO-F2b"
- decided: 2026-10-09 (coordinator: dedupe only provably identical fills)
- status: settled
- quote: |
    A ghost fill is skipped when the same functor ran on the same field with no field write between
    (after a non-stopping residual check; the pair before the sweep loop). Bitwise.
- rejected: merging dependent fills to reach the design's <= 25 bc_vel launches (unreachable under H-3(e): the remaining fills sit between dependent passes)
- why: 1x8 kp: bc_vel 67.25 -> 62.0 -> 59.0; launches/step 1078.2 -> 1067.7 -> 1061.7; G-BIT host + CUDA

---

### F4 (a persistent host team for the coarse tail) is deferred, with the §10 re-evaluation rule
- area: flow
- source: `doc/vof_projection_cost_design.md` §10, §14 item 11; log "WO-P0"
- decided: 2026-10-09 (design)
- status: provisional (genoa t_L still not isolated; S-3 2026-10-16: 853 launches/step x ~4 us = 3.4 ms < 5 ms -> stays deferred)
- quote: |
    F4 is not in the projection package; it is re-evaluated by the §10 rule from the measured
    per-launch cost of the coarse tail.
- rejected: F4 in this package
- why: WO-P0 workstation: 840 launches x 4 us ~ 3.4 ms (< 5 ms), not triggered

---

### The projected initial guess (E): A-norm projection onto the last one or two solutions, stop relative to the zero-guess residual, Krylov drivers only, opt-in
- area: flow
- source: flow `9cff2a0` (E0), `2a59131` (docstrings), `191bba3` (review E0/X1 findings 1-3: the guess matvec builds deferred FP64 data, the c2 = 0 fallback never reads v2, ctest `projected_guess`); `doc/vof_projection_cost_design.md` §5; log "WO-E0", "Landing"
- decided: 2026-10-09 (design E); opt-in by USER ruling 2026-10-15 (E1 not promoted)
- status: settled
- quote: |
    set_pressure_initial_guess('zero' default | 'projected' | 'auto', history = 2): x0 = c1 phi^n +
    c2 phi^(n-1) from the 2x2 Galerkin system of the current operator (never worse than x0 = 0 in the
    A-norm; 0 on non-fluid cells); the stop stays relative to the ZERO-guess residual max|P b|. The
    history restarts on the setter, a geometry change, a state write, a driver change and a failed or
    capped solve; no history is checkpointed. Eligible: PCG / FCG, no ghost projection, no legacy warm
    start, single rank.
- rejected: x0 = phi^n with an r0-relative stop; unprojected 2 phi^n - phi^(n-1); Fischer L > 2 under per-step operator rebuilds; warm starts under Chebyshev, the standalone V-cycle or BiCGStab; E as the default (USER ruling)
- why: bubble column, rtol 1e-8, host 1x8 (CUDA identical), --flux device: 300 steps 3056 -> 2796 (history 1, -0.867/step) / 2806 (history 2, -0.833/step); d1 column 2000 steps 21103 -> 19765. G-E1..G-E4, G-E6 PASS; G-NUM-P 3 (per-step div <= 2x) FAILS: max 4.08 over 300 steps (median 1.09), mechanism: both stops land anywhere in (rtol/6, rtol) rref; E's max over the run 0.80x the reference's

---

### Q11 bounded: under PCG/FCG with a double operator a warm start cannot amplify the error
- area: flow
- source: `doc/vof_projection_cost_design.md` §5.1 (T1, T2), §14 item 6
- decided: 2026-10-09 (design E)
- status: settled
- quote: |
    Under PCG/FCG with a double outer operator a warm start cannot amplify (T1: each step is the exact
    A-norm line search for any preconditioner output) and an r0-relative stop only under-solves
    boundedly (T2); the registered warm-start divergence needs a non-Krylov driver or a float outer
    operator.
- why: first-principles bound; WO-E0b (the reproduction table) was dropped, so the entry records the bound alone. E's stop is relative to the zero-guess residual, so T2 does not apply to it

---

### The resident PCG honours the stop reference stopRef_ (X1, recorded)
- area: flow
- source: flow `3be8c2c`, `191bba3` (state_hash case `colocated_bfp`, review E0/X1 finding 3); `doc/vof_projection_cost_design.md` §11 (i), §15 Q-P7; log "WO-X1"
- decided: 2026-10-09 (USER: Q-P7 fixed, own commit)
- status: settled
- quote: |
    solvePCGResident stops on rn < rtol * rref, rref = stopRef_ > 0 ? stopRef_ : r0 — the test of
    the distributed loop, FCG and Chebyshev. Unset (every caller but solveBalancedForceSystem): bitwise.
- why: G-BIT host + CUDA, no state_hash moved (no case runs the balanced-force projection single-rank under PCG); d1cmp all differences 0. Balanced-force iterations, host 1x8, BFP on, run totals staggered / collocated: static-k 1006 -> 655 / 997 -> 680, static 1583 -> 1541 / 1813 -> 1704, moving 913 -> 961 / 982 -> 1036 (its warm r0 exceeds max|b|). The first balanced-force solve of every case caps at 500 before and after (pre-existing). Hash gate: state_hash `colocated_bfp` (collocated ratio-1000 drop, BFP on, MG-PCG 1e-10; BFP iterations per step 500/24/9/12/10 before X1 -> 500/16/4/5/4)

---

### Under the FP32 V-cycle the non-bottom FP64 V-cycle data are built on demand (D5), bitwise
- area: flow
- source: flow `fd5166d`; `doc/vof_projection_cost_design.md` §4.4.7; log "WO-D5"
- decided: 2026-10-09 (design D5)
- status: settled
- quote: |
    With the FP32 V-cycle data built and the exact outer operator, setOpenness leaves the non-bottom
    levels' FP64 V-cycle data unallocated; ensureFp64 builds them (same kernel, same operands: bitwise
    the eager build) for every reader — an FP64 V-cycle, a non-exact level-0 apply, BiCGStab.
- why: MG level arrays per fine cell, 256^3 box, 6 levels: 'fp64' 91.8, 'fp32' with FP64 data 119.3 -> 71.1 B/cell; bubble column CUDA device peak 2144.9 -> 2093.0 B/cell; run-time switches fp32 -> fp64 -> fp32 bitwise (ctest mg_fp32_vcycle)

---

### Under 'auto' a non-converged FP32 PCG/FCG attempt is re-solved cold with the FP64 V-cycle, and FP64 is latched for the run
- area: flow
- source: flow `99dd50b`, `e4f75df`; `doc/vof_projection_distributed_design.md` §3.1, §4; review `bubble_column_perf/gate_dist/REVIEW.md`; log `gate_dist/DECISIONS_DIST.log`
- decided: 2026-10-16 (design WO-R; USER 2026-10-16 "implement the distributed version and restart")
- status: settled
- quote: |
    Trigger: an FP32 attempt that misses its stop test (cap, non-finite, pAp <= 1e-300). Restart from x = 0 with a fresh
    maxit and the caller's stop reference: bitwise the 'fp64' cold solve. Latched until set_pressure_vcycle_precision is
    called again; forced 'fp32' never restarts; one warning line on rank 0. Rejected: restart from the current iterate;
    per-solve retry without latch; a stagnation trigger; a density-ratio bound in eligibility; restart under forced 'fp32'.
- why: review finding 3 (gate_proj/REVIEW_C0_D_G.md): FP32 capped where FP64 converged on the walled slab (box 1e4 PCG 124 -> cap, pack 1e3/1e4 FCG 123/135 -> cap), unflagged. After WO-R, F-4 (66 CUDA probe configs): 0 solves where 'fp64' converged and 'auto' did not; 13 restarts, p after each bitwise 'fp64'. A cap persisting under FP64 does not set pressure_solve_failed() (design Q-6 default)

---

### 'auto' V-cycle precision means FP32 where eligible on device backends only; host 'auto' is 'fp64'
- area: flow
- source: flow `85b66fb`; `doc/vof_projection_distributed_design.md` §0; parent `doc/vof_projection_cost_design.md` Q-P1
- decided: 2026-10-16 (design WO-A)
- status: settled
- quote: |
    effectiveVprec() has a hostOnly term: on HostSpace 'auto' -> 'fp64'. Rejected: host 'auto' = FP32.
- why: host projection gain 0.92-0.95 misses the 0.88 rule (Q-P1); CUDA 0.808 single rank. Host 'auto' memcmp-equal to 'fp64'

---

### The distributed FP32 V-cycle runs in the host-scalar PCG/FCG with one GridHalo<float> per FP32 level, FP64 from the first telescope point down
- area: flow
- source: flow `acf495a`, `87cdd62`, `5baf24b`, `afa062b`; `doc/vof_projection_distributed_design.md` §3.2, §5
- decided: 2026-10-16 (design WO-D1/D2)
- status: settled
- quote: |
    Mirror rule: op for op the distributed FP64 V-cycle incl. the CA ring (g = 2), sharing the single-rank FP32 cell bodies
    (np = 1 memcmp-equal to single rank). FP32 down to fp32Last_ (first telescope point); below it and at the bottom the
    FP64 code unchanged. No collective added per V-cycle; one Allreduce of the range flags per build. Rejected: a
    distributed device-resident PCG; float telescope stages; reusing the double halo buffers.
- why: G-DD1 np 1 memcmp 5 problems PCG+FCG; np 2-8 vs np 1 x within 2e-14 (column) .. 2.1e-9 (box64, |x| 5.5e4), iterations equal; G-DD3 rel <= 9.9e-14 vs 'fp64'. Cost: 'auto' at np > 1 keeps FP64 + FP32 level data (~ +30 % MG memory). np > 1 speed with one rank per GPU: S-4 (pending)

---

### The distributed projected guess allreduces its Gram packet; its history resets on init_mpi and every redistribute
- area: flow
- source: flow `a7d3e9e`; `doc/vof_projection_distributed_design.md` §3.3, §6
- decided: 2026-10-16 (design WO-E)
- status: settled
- quote: |
    One SUM over the five Gram sums, one MAX for rref on l0.comm; guard unchanged (d > 1e-10 G22). History reset on init_mpi
    and on every redistribute, size-preserving included. Rejected: carrying phi^(n-1) through redistribute.
- why: G-ED1 np 1 memcmp-equal to single rank (VoF var-rho, iterations 87/84/81); G-ED2 du <= 6.9e-17, dp <= 1.1e-16; G-ED3 max residual 9.83e-11 (gate 1.5e-10). E's default stays 'zero' (E1 failed G-NUM-P 3)

---

### Distributed host 'auto' bottom = 'direct' at any thread count; no thread-count cost term
- area: flow
- source: flow `b820652` (CLAUDE.md bottom paragraph, design header); evidence `bubble_column_perf/dist_cpu/FIX_REPORT.md` (F3)
- decided: 2026-10-18 (coordinator)
- status: settled (revisit with the genoa S-2 layouts incl. 1 thread/rank)
- quote: |
    'auto' keeps 'direct' on distributed host whenever it is eligible (size caps 8192 cells / 192-cell plane). At 1 thread
    per rank with a bottom near the cap 'algebraic' is faster (workstation 24x1, 7680-cell bottom: 113 vs 161 ms/step);
    users of pure-MPI layouts set the bottom explicitly. Rejected: a thread-count term in 'auto'.
- rejected: choosing 'algebraic' when threads per rank are few and the bottom is large
- why: 'direct' and 'algebraic' differ at ~1e-14, so a thread rule would make results depend on OMP_NUM_THREADS (QUALITY_PLAN D3 spirit; H-1 made 'direct' thread-count independent on purpose). 'direct' wins at >= 2 threads/rank (12x2 near-cap 90 vs 109) and everywhere on the bubble column (24x1 72 vs 79).

### Device VoF block statistics reduce over fixed 512-cell tiles in fixed tile order (recorded diagnostics-order change); no lazy evaluation
- area: flow
- source: flow `44a4f76` (bbox, bitwise), `11593fb` (stats + compacted interface area); evidence `bubble_column_perf/gpu_diag/STATS_REPORT.md`
- decided: 2026-10-18 (coordinator)
- status: settled
- quote: |
    Each job's inner box is cut into 512-cell tiles, one team each; partials combine in fixed tile order, so results do not
    depend on the team count. Device kernel time 2.21 -> 0.27 ms/step on the bubble column. The stats packet feeds
    diagnostics only (vof_block_stats, the previous centroid for the velocity diagnostic); solver state is bitwise (G-BIT).
- rejected: (b) lazy statistics computed only when read; one team per job (the old device schedule); tile sizes 256/1024/4096
- why: lazy saves at most ~0.25 ms/step more and relies on the block colour (ghosts included) staying unchanged between measure and read, which no gate checks. The reorder moves the CUDA diagnostics by <= 1.2e-15 rel (velocity 3.8e-11 of |v|, = a 1.3e-15 centroid difference); host keeps one team per job and stays bitwise.

### Single-rank device mean removal uses a per-level device fluid count; no per-iteration reduction has two results
- area: flow
- source: flow `6c3dc1b` (WO-S1), design `doc/vof_gpu_coarse_tail_design.md` §9 R-3; evidence `bubble_column_perf/gpu_diag/IMPL_GPU_REPORT.md`
- decided: 2026-10-19 (coordinator; landed flow ddd753a)
- status: settled
- quote: |
    Kokkos 5.1 combined (two-result) reducers fence twice per call; the fluid count per level is fixed per hierarchy, so it
    lives in a device scalar and the mean is a single-result reduction.
- rejected: `{sum, count}` reductions into device Views every iteration
- why: two global fences per mean removal per iteration; bitwise on CUDA because the MDRange reduce tree does not depend on the value size (unproven on HIP: LUMI bits may move, still deterministic).

### On device, step() holds no global synchronization; guarded by the ctest device_sync_budget
- area: flow
- source: flow `6f0dbd2` (S2), `9ea674d` (S4), `2ef7396` + `fcaa772` (S4b), `c4aa7c4`, `7f7c017`; design §9 R-4; review `bubble_column_perf/gpu_diag/REVIEW_GPU.md`
- decided: 2026-10-19 (coordinator; landed flow ddd753a)
- status: settled
- quote: |
    Instance-scoped copies, fills and fences (CCExec().fence()), pinned host packets. Global CUDA fences per step 38 -> 0 on
    the bubble column; device_sync_budget pins global 0, View allocations 0, and combined-reducer fences only on an
    allowlist (vmg_resid_max, rho_minmax, overlap_census: a separate package).
- rejected: bare Kokkos::fence() or exec-less deep_copy inside step(); an exact pinned count of combined fences (iteration-dependent)
- why: each global fence drains the device and blocks the side-instance overlap. External consequence: step() no longer syncs at entry, so a Python driver writing field_view from its own non-blocking stream must sync it first (documented on field_view).

### Variable-rho single-rank device: bottom 'direct' factor on a side execution instance right after updateProperties()
- area: flow
- source: flow `0a78b0a` (WO-X), `4abd575` (join before lv_.clear()); design §9 R-5; gate ctest `prefactor_hoist_bitwise`
- decided: 2026-10-19 (coordinator; landed flow ddd753a)
- status: settled (confirmed quiet 2026-10-19, RTX 5080: overlap 0.89 (fp64) / 0.885 (auto), 0 global syncs in the window; step fp64 19.95 -> 16.59, auto 16.98 -> 13.53 ms vs flow 11593fb; gpu_diag/gate/runs/quiet4)
- quote: |
    The coefficients are built right after updateProperties(); the factor runs on a partition_space side instance and is
    joined at the start of the first bottom solve. Hoist on vs off is memcmp-identical (u, v, w, p, C over 10 steps).
- rejected: lazy factor at the first bottom solve (serial, ~3 ms on the critical path); CUDA graphs in this package; native CUDA events
- why: density changes the operator every step, so the factor cannot be lagged (not bitwise); overlapping it with the velocity/VoF work is the only bitwise way to take it off the critical path. Host and distributed builds never take the side path.

### The device bottom factor stays in the global-memory schedule; the team-shared-memory schedule (F1) is rejected on measurement
- area: flow
- source: design `doc/vof_gpu_coarse_tail_design.md` R-2 (NOT landed); evidence `bubble_column_perf/gpu_diag/P2_ANALYSIS.md`, IMPL_GPU2_REPORT.md; WIP `gpu_diag/gate/f1wip_tree.patch`
- decided: 2026-10-19 (coordinator)
- status: settled (revisit only with a design that breaks the dependent-phase chain)
- quote: |
    Quiet H/W, walls-y b = 128: global schedule 3.100/3.105 ms, forced shared-memory 3.020/3.020 ms (bitwise): saves
    0.03-0.08 ms, below the 0.5 ms acceptance rule. The factor is ~2000 dependent phases at ~1.5 us, bound by single-
    accumulator FMA chains and barriers, not by L2 latency. Bottom FCG v2 (B2, design R-1) was conditional on F1 and is not done.
- rejected: shared-memory Σ -> L -> W factor (R-2); B2 bottom FCG v2 (R-1) in this package
- why: the premise (L2 latency bound) was false on measurement; the remaining cost is to be hidden by the side instance (above), not shortened.

### USER: the pressure V-cycle precision defaults to 'auto' (FP32 on device where eligible, FP64 restart); the initial guess stays 'zero'
- area: flow
- source: USER ruling 2026-10-19 ("Yes, make the GPU V-cycle default 'auto'"); flow `a942251` (flip, isolated), `eb6f737` (gate numbers); design `doc/vof_projection_distributed_design.md` §9; evidence `bubble_column_perf/gate_dist/WOF_REPORT.md`, Snellius S-4 `s4/summary_s4a.txt`
- decided: 2026-10-19 (USER)
- status: settled; supersedes the V-cycle half of "USER: the FP32 V-cycle and the projected initial guess stay opt-in" (2026-10-15)
- quote: |
    Default vprec_ = 'auto': FP32 V-cycle where eligible on device backends, at every np, with the FP64 restart on a cap or
    breakdown (latched); host 'auto' = FP64, so host results are bitwise unchanged. The 2026-10-15 revisit conditions were met
    (FP64 restart + distributed FP32 landed 2026-10-17). F-1..F-7 on the flip commit: CUDA single rank 0.723 x 'fp64'
    projection, np2 1.010; 66 probe configs 0 violations; 2000 steps 0 restarts. units_scale_invariance pins 'fp64'.
    CUDA state hashes re-baselined (table in a942251's message).
- rejected: keeping 'fp64' as the device default; a single-rank-only flip (S-4: auto/fp64 <= 1 at np 1/2/4/8); flipping E (initial guess) as well (E1 failed its own gate)
- why: ~5 % per step on one H100 (16.9 -> 16.1 ms), -28 % projection on the RTX 5080, never slower at np > 1; correctness guarded by the FP64 restart; the change is confined to device last digits (~1e-13 rel).

### The distributed host PCG runs C2-C4 with unchanged MPI calls (design §12 entry 4)
- area: flow
- source: doc/vof_distributed_host_comm_design.md §4 row "Krylov", §5.4, §12 item 4; doc/vof_projection_cost_design.md §6
- decided: 2026-10-19
- status: settled (landed core v1.6.0 fcb3b06, flow be35841)
- quote: |
    The distributed host-scalar PCG (and FCG) fuse the update with the fluid {sum, count} of r (C2), the mean
    subtract with max|r| (C3) and the level-0 V-cycle exit subtract with r.z (C4), host memory only, in the
    ccReduce3Lanes order, then the SAME allreduceSum2 / MAX / SUM calls: every global scalar bitwise at every np.
- rejected: C1 (p.Ap in the matvec: the box matvec splits rows interior/shell, the lane order cannot be kept);
  merging max|r| into the {sum, count} Allreduce (needs a user op or a rank-ordered Allgather, changes the np > 1
  sum order: class b for ~0.4 ms); pipelined CG (class b, less stable)
- why: -4 Krylov launches per PCG iteration at np 1 (11 -> 7; single rank 8) with every gate bitwise (G-BIT-D 1-4,
  FCG / FP32 V-cycle / projected-guess variants np 1/2/4); the ghost entries of x and r are no longer updated
  (no reader before the next exchange: listed in flow commit distcomm-k4).

### Pressure-MG stencil exchanges use a faces-only halo with rank-local periodic axes read in-kernel
- area: flow (+ core GridHaloTopology Neighborhood::Faces)
- source: doc/vof_distributed_host_comm_design.md §5.2
- decided: 2026-10-19
- status: settled (landed core v1.6.0 fcb3b06, flow be35841)
- quote: |
    Smoother, residual and matvec exchange on Level::sdev/sdevf (Neighborhood::Faces, periodicity cleared on the
    wrap axes M_L: one block on the axis, no outflow face, even extent, no overlay); masked axes read the wrap in the
    box kernels (wrapMask). np 1 has no stencil exchange and one smoother launch per colour pass. `dev` (full) stays
    for prolong, operator/openness fills and CA smoothing.
- rejected: 26-neighbour fills for 7-point stencils; routing np 1 to the single-rank engines (§14 Q-H2)
- why: partners per stencil exchange 8x3 5 -> 3, 24x1 17 -> 5; np 1 cc_smooth_box launches 3200 -> 1920 per 3 steps;
  bitwise (G-BIT-D, mg_stencil_halo_np{1,2,4}, mutation-checked).

### Communication-avoiding coarse smoothing with walls (WO-K2) is NOT adopted; measured neutral to harmful on genoa
- area: flow
- source: flow branch `distcomm-k2` 7ab3f22 (kept, unmerged); genoa job 28302113 (`bubble_column_perf/dist_cpu/s2c/comm-5cb356e/summary.txt`); design `doc/vof_distributed_host_comm_design.md` §5.3
- decided: 2026-10-19 (coordinator)
- status: settled (revisit only with a CA ring that exchanges faces/edges only and a recount of the §9 exchange bound)
- quote: |
    Bitwise (CA on vs off identical), but cores 0-23, N = 200, 2 reps: k2/new 0.997 (8x3), 1.055 (24x1), 0.995 (6x4),
    1.009 (4x1x2), 1.013 (np 1). Exchanges 323/step against the design bound <= 262 (the bound omitted the per-build
    ring-openness refill); CA levels exchange the full 26-neighbour halo, wait per exchange 63 -> 410 us at 24x1.
- rejected: merging K2; narrowing "Domain-BC paths stay blocking" for it (the entry stays as it was)
- why: no layout gains more than 0.5 %, 24x1 loses 5.5 %; the remaining multi-rank gap is load imbalance (per-rank kernel time 46-81 ms at 24x1; CCD-straddling ranks 85 vs 66 ms at 8x3), which CA does not address.

### Host 'direct' bottom solve: one thread, lane-scheduled M (rows as SIMD lanes), bitwise; H-6 replication kept
- area: flow
- source: flow `91964b7` (WO-1/B1), design `doc/vof_distributed_partition_design.md` §5.3, §11 item 3; evidence `bubble_column_perf/dist_cpu/IMBAL_REPORT.md`, `PART_REPORT.md`
- decided: 2026-10-19 (coordinator; architect design)
- status: settled (amended 2026-10-22: genoa 0.25-0.40 ms per solve against <= 0.08 designed; helps only at 1 thread per rank, -3.0 ms at 24x1; M is vectorized, 3.3 us/plane; the cold Q between V-cycles is the open difference — design §13.2, WO-M)
- quote: |
    7.0 of the 9.6 ms/step replicated bottom at genoa 24x1 was the preconditioner application M: each row a 128-long chain
    of dependent FP32 multiply-adds. The host solve now runs on one thread with rows as SIMD lanes in the same summation
    order (-ffp-contract=off), bitwise to the team schedule, which stays the device path and the host oracle (ctest
    bottom_direct U9). It removes the 1-thread-per-rank cost edge of the 2026-10-18 entry.
- rejected: subset agglomeration or a rank-0 solve plus broadcast (no critical-path gain at equal T); a cooperative on-node factor (complexity for ~2 ms; deferred); a thread-count 'algebraic' rule in 'auto'
- why: the cost was latency of dependent FMAs, not bandwidth; lanes hide it without changing a bit (G-BIT host + CUDA, 35 distributed dumps incl. 3x8/6x4/12x2/24x1, batteries).

### The default level-0 decomposition is the AUTO policy (legacy when exact, else balance-aware coarse-first); levels=1 = legacy, levels>=2 unchanged
- area: flow
- source: flow `bd7b6ce`..`353baa8` (WO-3, review fixes), core v1.7.0 `8bfd73c` (WO-2); design `doc/vof_distributed_partition_design.md` §11; evidence `bubble_column_perf/dist_cpu/{IMBAL_REPORT,PART_REPORT,PART2_REPORT,PART3_REPORT,REVIEW_PART}.md`
- decided: 2026-10-22 (coordinator, architect design; USER OK for the core tag and landing 2026-10-22)
- status: settled (amended 2026-10-22 by the partition guard below); supersedes in part "Coarse-first decomposition ships opt-in, legacy remains the default" (2026-08-11)
- quote: |
    set_decomposition(0) (default) = AUTO: the legacy aligned ORB when exactly balanced (bit-identical there), else
    coarse-first at depth 5 then 4 with core SplitAxis::Balanced within max_imbalance, else the better of legacy and the
    balance-aware aligned ORB. A coarse-first candidate must nest at least as deep as legacy (blocks >= 4 cells); the
    aligned candidate >= min(3, legacy). Never cuts an axis the legacy ORB leaves whole (wall-normal status quo).
    levels = 1 is the legacy ORB; explicit levels >= 2 keep SplitAxis::Longest (published partitions byte-identical,
    2394/2394). initMpi(dec) throws on every rank if a block size or the decomposition fingerprint disagrees.
- rejected: legacy as is (24x1 imbalance 2.000, ~-15 ms genoa); plain coarse-first default (12x2 +3.4 ms local); Balanced for explicit levels >= 2 (moved published partitions, split wall-normal y); a Cartesian process grid; a core axis mask; depth >= min(3, legacy) for coarse-first (no measured need)
- why: bubble column 24x1 cells 2:1 imbalanced under legacy; changed partitions np 3/12/24 within G-NUM-H (<= 5.9e-14 vs 1.5e-11, iterations identical); unchanged ones bitwise; census 351 configs, mutation-checked.

### No VoF weights in the default partition; CCD/L3 placement is documentation plus an init-time warning
- area: flow
- source: flow `bd7b6ce`..`353baa8` (WO-3, review fixes), core v1.7.0 `8bfd73c` (WO-2); design `doc/vof_distributed_partition_design.md` §11; evidence `bubble_column_perf/dist_cpu/{IMBAL_REPORT,PART_REPORT,PART2_REPORT,PART3_REPORT,REVIEW_PART}.md`
- decided: 2026-10-22 (coordinator)
- status: settled (dynamic VoF rebalancing deferred; trigger: a genoa VoF spread >= 3 ms at a recommended layout)
- quote: |
    The default partition carries no VoF or static initial-state weights. Threads per rank must divide the cores per L3
    (CCD) domain, one rank per L3 domain preferred; with np > 1 init_mpi prints one stderr line on rank 0 naming ranks
    whose pinned threads straddle L3 domains (no API, no result effect). 8x3-type layouts on 8-core CCDs are unsupported
    for speed.
- rejected: static VoF weights (~4 ms at 24x1, lowest payoff); a placement-weighted partition (results would depend on the scheduler's placement); warning at np 1 (no better layout exists)
- why: genoa 8x3 straddling ranks +17.6 ms kernel time (sync/cache-line latency, not bandwidth); no partition fixes it.

### Host box shells run serially only if cells + 8 x-runs < 8192 (WO-A, bitwise)
- area: flow
- source: flow `70d9594` (WO-A), design `doc/vof_distributed_partition_design.md` §13.3-§13.4(1); evidence `bubble_column_perf/dist_cpu/part2/summary.txt`, `PART4_REPORT.md`
- decided: 2026-10-22 (coordinator, architect design)
- status: settled
- quote: |
    The host serial cutoff (kHostSerialCellCutoff = 8192) counted cells only; a 32x32x64 column block with z a wrap axis has
    a 7936-cell level-0 shell made of 3840 one-cell x-runs, which then ran on one thread: 6.2 ms/step on 8 of 12 ranks at
    12x2. The shell test now counts runs too. Both branches call the same per-cell run, so results are bitwise.
- rejected: lowering the cutoff globally (moves every small level); restructuring ccBoxShellRuns (P-shell, only if WO-T shows > 15 %)
- why: 12x2 auto 51.8 -> 48.5 ms/step locally (quiet), G-BIT 32/32 host + CUDA, batteries green.

### Partition guard: an AUTO candidate must cut the same axes as legacy unless legacy max/mean >= 5/4 (WO-D)
- area: flow
- source: flow `76c9ec0`, `931906e` (census asserts the 14 reverts by name; mutation-checked); design §13.4(2); review `bubble_column_perf/dist_cpu/REVIEW_PART4.md`
- decided: 2026-10-22 (coordinator; pre-registered landing rule R = 12x2 auto/legacy after WO-A = 1.0115 > 1.01)
- status: settled
- quote: |
    The guard reverts 14 census configurations to the legacy partition: 128x96x64 np 12 and three others of the design's set,
    ten small test grids (30^3 np 3/5/6/7, 36^3 np 3/5/6, 48x32x40 np 3, 48x40x30 np 3) and 480x80x160 np 30. 24x1, 3x8 and
    48^3 np 3/5/7 keep the AUTO partition. Every revert returns to the pre-2026-10 partition.
- rejected: an imbalance threshold alone (np 3 and np 12 share legacy max/mean 1.125 but gain 6.3 % vs lose 8.3 %); a depth/telescope rule (hierarchies identical); restricting the guard to a list of cases (tuning to cases); smooth cost terms; thread-count-aware rules
- why: genoa 12x2 regressed +8.3 % under AUTO; after WO-A it was still 1.15 % slower than legacy locally.

### USER DIRECTIVE — momentum advection is ON by default; never reintroduce a default off
- area: flow
- source: user, session 2026-10-23 (case-A diagnosis, `bubble_column_perf/validation/G5_DIAG.md`); flow `09d80db` (flip), `a594295` (VoF momentum), `38b0eef` + `0e161f3` (explicit pins); coupling `21d7a04`
- decided: 2026-10-23
- status: settled
- quote: |
    [user:] Of course momentum convection needs to be on by default!! Do this and rerun the bubble benchmark.
- rejected: `advect_ = false` as the default (Stokes unless the script opts in) — it silently ran case A and the bubble-column gallery benchmark as unsteady Stokes, while flow's own reference solver (`flow_reference.hpp`) already defaulted to advection on
- why: an NS solver whose default drops the inertia term produces plausible but wrong dynamics with no warning; the caller who wants Stokes knows it and says `set_advection(False)`. The scheme is unchanged (SOU; implicit FOU + deferred correction on the domain-BC path). Under `enable_vof_momentum` the VoF fluxes own the momentum advection, so `set_advection` is inert there (`advectsMomentum() = !vofMomEnabled_ && advect_`) — before, advection-on was bit-inert on a periodic box and threw on a domain-BC box. Every check was kept bit-identical by explicit pins; NS-physics tests that had run as Stokes are pinned off and listed in the flip commits, not flipped. amr's `AmrFlow` followed 2026-10-24 (amr `9205762`; amr.md "USER DIRECTIVE — AmrFlow momentum advection is ON by default"): its AUTO ghost selection no longer depended on advection.

### Cut-cell scalar transport ships opt-in as `add_scalar(..., cutcell=True)`; its three pre-release names follow the canon
- area: flow
- source: flow branch `release-fixes` (7ade940, 6f29ad7, aed416c, e369ad6); design `doc/scalar_ibm_design.md` §13 Q5, Q7; `docs/NAMING.md` §2
- decided: 2026-10-22 (USER, on the coordinator's recommendations)
- status: settled for 1.4.0 (making cut-cell the default is a new decision after 1.4.0 has shipped; the conjugate contact row, Q4, is still OPEN)
- quote: |
    Keep `cutcell=` (Q5); opt-in this release (Q7). Rename `set_scalar_tolerance` -> `set_scalar_residual_tolerance`,
    `diagnostics.set_scalar_max_iterations(maxit)` -> `max_iter`, census key `mg_levels` -> `num_mg_levels`; no alias (unreleased).
- rejected: another opt-in spelling (e.g. `discretization='cutcell'`; `cutcell=` already matches `set_solid(..., cutcell_pressure=)`); cut-cell as the default in 1.4.0; keeping the three names; aliases (nothing released carries the old names)
- why: one spelling per concept before the first release, when a rename is free (NAMING §0, §0.1).

### A MAC face field's HIGH-side domain face is kept across every ghost fill
- area: flow
- source: flow branch `release-fixes` (c06b10a..36ea5b9 = rebased `uf-outlet-diag`; review fixes 12ae2ad, 5c335de, d46ace7, 8c94e69); `doc/uf_outlet_fix.md`; review `bubble_column_perf/release_prep/relfix/REVIEW_UF.md`
- decided: 2026-10-22 (USER OK to merge with a review; reviewer MERGE-WITH-FIXES, fixes applied)
- status: settled
- quote: |
    Every ghost fill of a face field whose consumer reads the boundary face (the collocated projection before
    bcCorrectOutflow, advanceScalars on both grids, the collocated VoF bridge, the steady cut-cell scalar solve) goes
    through fillFaceGhostsKeepBoundary: save/restore the high-side face plane over the INNER transverse range on every
    non-periodic axis whose high global face the rank owns.
- rejected: reordering the fill and bcCorrectOutflow (the fill overwrites the plane whatever ran first); restoring outflow faces only (a high-side INFLOW face is wrapped the same way); restoring the full transverse extent (SCALING_ISSUES #8)
- why: the plain fill wrapped the low boundary's plane onto the high face: c overshoot to 1.35 in [0,1], blinded collocated backflow census, staggered max_open_divergence_projected 0.785, inlet-cell u 3.8 % off at a high-side collocated inlet. Gates: ctests open_face_plane (incl. collocated VoF variant), open_face_plane_mpi_np3 (np 1..6 vs serial <= 1.8e-14 in review). Momentum at an outflow face unchanged by construction; state_hash: only `scalar` moves.

### A scalar's advective inflow state is the prescribed value, and cOld's ghosts are filled first
- area: flow
- source: flow branch `release-fixes` (9fd2f38, 4ea9731; doc 3eca158); `doc/uf_outlet_fix.md` §B
- decided: 2026-10-22 (coordinator; trade accepted for 1.4.0 after review)
- status: settled for 1.4.0; follow-up open: impose F = u_n v at the Dirichlet inflow face and keep the reflection ghost
- quote: |
    advanceScalars fills c's ghosts BEFORE freezing c^n into cOld, and at a scalar-Dirichlet face that is a velocity
    inflow face sets cOld's ghosts to the prescribed value v.
- rejected: upwinding the Dirichlet reflection 2v - c_inner (right for diffusion, wrong as an upwind state); changing c's own ghost (breaks the diffusion row); the constant ghost at Dirichlet WALLS (no flux there)
- why: stale ghosts gave zero influx on the first step after set_field (c = 1 -> 0.5); the reflection gave +0.5 U dt spurious inventory. Trade: exact, conservative flux at a front (was O(1) error); on a smooth inflow profile the first interior face loses exactness (gh/6 coded limiter, gh/4 SOU). Gate: ctest scalar_inflow.

### Variable viscosity uses the full deviatoric stress (staggered): explicit conservative MAC transpose term on uⁿ
- area: flow
- source: flow `doc/full_viscous_stress.md` (design 425f169, amendments f56224b, A4 3d9c672); `src/full_stress.hpp`
  (f9f318a), wiring + `set_viscous_stress` (09ac4da); ctests `full_stress_operator` (f9f318a),
  `full_stress_operator_np{2,4}` (9507d2f), `ghost_edges_mpi_np{1,2,4}` (ca5e303, outflow case 88e156a),
  `full_stress_large_dt_outflow` (9cb691a), `mirror_symmetry` full-stress variants (09ac4da); study
  `tests/study/full_stress_{gates,large_dt}.py`; default AUTO = full (WO-7, 21b25eb); review fixes B1 3d9c672,
  S1 9b75144, S2 9cb691a; landed flow 9cb691a (2026-10-25). Evidence: `bubble_column_perf/validation/`
  `FULLSTRESS_REPORT.md`, `REVIEW_FULLSTRESS.md`, `FULLSTRESS_FIXES_HANDOFF.md`, `wo7/`, `fsfix/`
- decided: 2026-10-22 (design); default 2026-10-23, USER: "yes: full stress becomes default." (Q1); solids
  excluded from AUTO 2026-10-25 (coordinator, on reviewer finding B1 and its decisive check)
  (superseded 2026-12-13 by the excess-rule entry).
  status: settled. Default `set_viscous_stress("auto")` = full on the staggered Solver when μ is variable,
  the face mean arithmetic, momentum not porous and no scene moving (cut-cell solids included since 2026-12-22, entry "Full stress next to
  immersed solids"); else laplacian with a
  one-time stderr notice. Explicit `"full"` stays allowed with solids. `"laplacian"` reproduces earlier
  numbers. WO-5 G5 MISSED its pre-registered band (d/h 40 Re 21.888 > 21.7; 2026-10-23); the user set the
  default regardless. CLOSED 2026-12-13: the cut-cell repair of the transpose flux is the
  near-wall excess rule (entry "Full stress next to immersed solids").
- quote: |
    The Laplacian form ∇·(μ∇u) imposes [μ∂ₙu]=0 instead of [μ(∇u+∇uᵀ)n]=0: an h-independent interface
    force. Hadamard–Rybczynski at κ=0.1: drag 3.5 vs 4.18 πμUR → +19.5 % rise velocity; case A measured
    +20.1 % vs Basilisk at d/h 40. Transpose term = divergence of stress elements (normal at cell centres,
    shear on edges) with the SAME β as the Laplacian bands; explicit on uⁿ (unconditionally stable
    predictor: λ=(m+⟨T⟩)/(m+⟨K⟩)∈(−1,1]); skipped exactly iff μ globally uniform.
    Measured: rigid rotation cancels to 3e-13 of max|L|; smooth-μ order 1.99 (Laplacian alone −0.03);
    kinked rotating core order 0.85; state_hash 14 cases identical host + CUDA; T bitwise np 1 = 2 = 4;
    dt 20 vs 100 same steady K to 6e-9. Case A with advection, full stress (GPU) d/h 10/20/40/80:
    21.82 / 22.09 / 22.12 / 22.08; local Basilisk 21.553 / 21.838 / 21.897 / 21.984; extrapolated
    ΔRe at h → 0 = 0.09 ± 0.10, consistent. G5 band [20.6, 21.7] MISSED (on record).
    Review B1: with a staircase solid, full and laplacian differ at μ = μ0(1 + 1e-9 cos) by
    K_full/K_lap − 1 = −4.74e-2 (independent of the perturbation; 0 at ε = 0): the staircase drops the
    transpose flux, an O(γh) near-wall error → AUTO excludes solids; vof_cutcell(_mpi) byte-equal to pre-WO-7.
    S1: the MPI outflow face's transverse ghost ring was wrapped (w edge mismatches 56/144 np1), fixed (0).
    S2: outflow at large dt steady (2.3e-9); phase change at μ ratio 0.1 order 3.97, 0.159 %.
    Final gates: battery 261/261 host + CUDA; state_hash 14/14 unchanged; case A d/h 20 bitwise.
- rejected: product form (∇μ)·(∇u)ᵀ; excess-viscosity form with global μ_ref; transpose on the Picard
  iterate u*; implicit normal-stress diagonal; coupled implicit 3-component solve; harmonic edge μ with
  full stress (v1); collocated now; full stress under AUTO with staircase/cut-cell solids (until repaired)
- why: product form leaves an O(1) interface error at oblique kinked interfaces (direction-dependent μ
  averages × δ-like second differences); excess form needs the same reduction and breaks T≤K for
  compressive modes; u* is not solenoidal (λ→−1, perturbs the rotational term) and gains no rate;
  implicit/coupled variants change the validated operator without speeding the physically slow
  rotation-dominated modes (that needs a variable-coefficient VMG, deferred); harmonic makes the edge μ
  component-dependent (asymmetric T); collocated breaks the cell-Laplacian/face-transpose energy pairing;
  with solids the staircase drops the transpose flux at the wall, a defect larger than the term it adds.

### The pressure MG depth is derived: the shallowest D >= 4 whose global coarsest grid the bottom engine admits
- area: flow
- source: flow `doc/mg_depth_policy.md` (design 246541f, §3.1, §4.1-4.4), WO-0 measurements `doc/mg_depth_policy_log.md` (05c43f6), WO-1 plumbing 882bd55, the flip d2558a2; Amendment A2 (blocked axes) + WO-A2a/b; landed flow ebe8881 (2026-10-26)
- decided: 2026-10-25 (design note; coordinator Q1/Q2 answers 2026-10-24); landing route 2026-10-26, USER: "I agree with P1"
  (U-A2: hierarchies with a triggered smoothed level are judged on G-ASP for WO-2; G-ITER, unchanged, is WO-7's gate)
- status: settled
- quote: |
    D_auto = min( D_nat , min{ D >= 4 : A(g_{D-1}) } ), where D_nat is where coarsening ends by itself and A is
    the direct engine's own size test (n <= 8192 cells and a plane of <= 192 cells), or "every axis <= the bottom
    extent (4)" for a smoothed bottom. Decided on global dims only, so the global hierarchy is independent of np and
    backend. set_pressure_multigrid(on, levels) with levels >= 1 stays an exact override; levels=0 is the default.
    A blocked axis enters neither the depth rule nor the aspect rule (A2): an axis that stops coarsening (odd extent,
    e.g. 128x128x25) is not a reason to stop or to deepen; its anisotropy is the smoother's job (zebra line
    relaxation, WO-7), not the depth's.
- rejected: fixed depth 4 (the bottom grows as N: host GraphAMG 84 % of the step at 192^3, 155.6 vs 81.1 ms/step quiet RTX 5080); a per-rank coarsest extent (the global bottom still grows with np and the preconditioner would depend on the rank count); the deepest coarsening (E1: +65 % iterations one level past 16x12x8 on the bubble column; swarm 192^3 L7 = L6 time); a cost model choosing D by predicted time (needs an iteration predictor; the penalty is problem-dependent); backend-specific depths (host and device would run different preconditioners)
- why: the shallowest admitted level keeps the exact bottom as fine as the engine takes cheaply; one level too shallow costs <= ~5 %, one too deep up to +65 % (the arithmetic coarse coefficients turn the V-cycle indefinite deeper down; S3 is the real fix). Floor 4 keeps every grid whose depth-4 bottom was admissible bit-identical (all 14 state_hash cases, the bubble column 128x96x64, isotropic <= 96^3). Anchored (outflow) operators keep depth 4: WO-5 deferred, M6 128x32x32 at depth 6 took 3x the iterations of depth 4 (90.4 vs 29.5). WO-0: M1 192^3 L5 81.1 ms vs L4 155.6 / L6 79.4; M2 256x192x128 L5 91.3 vs L4 203.3; G-PERF-WS (b) t(L5) <= 0.20 t(L4) MISS on record (0.52; the threshold came from a loaded-host pilot), not re-thresholded. WO-2 gate numbers: the flip commit message. Blocked-axis class (A2, M10 128x128x25 and its 512 variants): G-ASP PASS on all rows (M10 AUTO 16.40 vs L4 47.70 ms, quiet); G-ITER MISS on record (AUTO 15.967 vs bound 11.923 iterations) -- the smoother, not the depth (no admissible depth passes it), hence U-A2 P1. Rejected for that class: aspect-capped depth (bottoms 102400/25600/6400 cells, all inadmissible -> host GraphAMG); P2 (hold AUTO for WO-7).

### No numeric-only GraphAMG refresh; the per-step rebuild leaves the production path with the depth rule
- area: flow
- source: flow `doc/mg_depth_policy.md` §3.3 (246541f); the flip d2558a2
- decided: 2026-10-25
- status: settled
- quote: |
    The direct engine refactors once per operator change (per step under variable rho / porous), as now. GraphAMG
    keeps amg_.reset() in setOpenness and its lazy rebuild -- correct for the fallback, and now reached only on
    fallback configurations.
- rejected: a numeric-only GraphAMG refresh (fixed aggregates, new Galerkin values)
- why: complexity paid forever for a path the depth rule removes; under moving interfaces the strength graph changes, so it would need its own re-setup trigger; the H-1 entry already rejected "GraphAMG setup reuse" in favour of the direct engine. Remaining GraphAMG cases: inadmissible natural-end bottoms (badly factored grids, telescoping off), > 64 fluid components, forced 'algebraic', and the distributed GPU until WO-3.

### A pressure-solver change is judged on the divergence contract, not on a per-step divergence ratio
- area: flow
- source: flow `doc/mg_depth_policy.md` gates G-CONV (c) and G-IBM (amended 2026-10-25); WO-2 gate log
  `doc/mg_depth_policy_log.md` (25929ec); diagnosis `bubble_column_perf/gpu_diag/mgd/WO2_DIAG.md`
- decided: 2026-10-25, USER ("I go with your recommendation"; corrected version: "Yes, that is fine")
- status: settled; supersedes the pre-registered G-CONV (c) "max_open_divergence_projected() new/old <= 2 on every step"
  and G-IBM's "flux divergence <= 2 x L4's". The WO-2 MISSes against the old wording stay on record.
- quote: |
    (1) At the production tolerance, every step's post-projection max|div u| <= rtol * r0 of that step (the stop
    test of the PCG and Chebyshev drivers, mac_cutcell_mg.hpp:3204 / :6240), for both configurations.
    (2) At a fixed tight tolerance (rtol 1e-13), the worst divergence over the run, new / old, <= 2.
    The post-projection max divergence IS the final max-norm residual; a solve stops anywhere in (rho*rtol, rtol]*r0,
    so two correct configurations differ per step by up to 1/rho (5-15x): L6/L5 and L6/L4 fail "<= 2 per step" as
    often as L5/L4 (M3z 9.98, M7a 30/30 steps). At rtol 1e-13 the worst-over-run ratio is 0.76-1.24 (M7a 1.19),
    M3z 1.00 per step. At the matrix rtols M7a's worst-over-run is 6.95 (one step, both 11 iterations: 1.9e-11 vs
    6.2e-13) -- a stopping-point draw, on record.
- rejected: the per-step max-norm ratio <= 2 (measures where the last iteration landed, not the projection); a
  worst-over-run ratio at the production tolerance (still a stopping-point draw); solving every gate case to 1e-13
  in production (costs the speed the change is for)
- why: a gate a correct change cannot pass is no gate; the contract (1) is what the projection promises, and (2) at a
  tolerance where the iteration no longer dominates compares the operators themselves.

### Comm-avoiding red-black smoothing is off across a periodic axis of ODD global extent
- area: flow
- source: flow `doc/vof_distributed_host_comm_design.md` §5.3; fix 97c366c, gate ctest `ca_odd_periodic_mpi` (67d307c,
  eddb790); diagnosis `bubble_column_perf/gpu_diag/mgd/WO7_DIAG.md` D1; landed flow eddb790
- decided: 2026-10-27 (coordinator)
- status: settled
- quote: |
    CA red-black smoothing is off on any MG level, and on the velocity decomposition, with a periodic axis of odd
    global extent; those use the per-colour exchange.
- rejected: fixing the ring parity inside the CA kernels
- why: across an odd wrap the ghost-ring slot has the opposite parity of its image, so the ring was swept in the wrong
  colour (np 1 != single rank: M10 7.37e-7 in p; np 2/4 MG x 3.6e-4). A kernel fix adds hot-kernel code for a class
  with no production case; the per-colour path is the validated reference. Even extents stay bitwise (state_hash
  host 460e6fd14885673e, CUDA 20f528f0c295ca15 = main); M10 CUDA np 1 cost nil (29.24 vs 29.13 ms/step).

### Pressure-MG levels with a blocked strong axis get zebra line relaxation along it
- area: flow
- source: flow `doc/mg_depth_policy.md` Amendment A2 (A2.4, A2.5 G-LR, A2.7 text N5), WO-7; gate log
  `doc/mg_depth_policy_log.md`; landed flow 2732e51
- decided: 2026-10-29 (design A2 accepted 2026-10-26; landing gates incl. A1 (2′), USER U-Q2 2026-10-27)
- status: settled
- quote: |
    Pressure-MG levels whose unique strong axis is blocked with A' > θ get zebra line relaxation along it.
- rejected: aspect cap on the depth, plane cap as remedy, depth 4 for the class, more sweeps, lagged periodic wraps,
  Galerkin coarse operators, odd-grid coarsening/padding
- why: on 128×128×25 (M10) the point smoother stalls on the blocked axis; with LR AUTO gives 8.1 iterations/step vs
  10.1 at depth 4 (G-LR (1) bound 12.1), time 16.61 ≤ 17.00 ms/step, divergence floor ratio 1.13 (A1 (2′)); np 1
  memcmp-equal to single rank. Grids where no smoothed level triggers are bitwise unchanged; `scalar` moves.

### The pressure V-cycle is symmetric: piecewise-constant prolongation P = c·Rᵀ, palindromic smoothed bottom
- area: flow
- source: flow `doc/mg_depth_policy.md` Amendment A3 (A3.3–A3.7); gates `doc/mg_depth_policy_log.md` (WO-S1..S3, mgsym4,
  mgsym5); landed flow 4b59f52 (2026-10-31)
- decided: 2026-10-30 (design A3 2026-10-26; USER U-A3 2026-10-27: default on within each case's gate tolerances)
- status: settled; partly supersedes E2's clause "no symmetric-V-cycle decision needed"
- quote: |
    The pressure V-cycle is symmetric: piecewise-constant prolongation P = c·Rᵀ of the cell-average restriction,
    palindromic smoothed bottom. NEVER reintroduce a prolongation that is not c·Rᵀ under a CG driver because
    "trilinear is more accurate".
- rejected: FCG default / AUTO-FCG (symptom; FCG(trilinear) ≥ PCG(constant) everywhere: 12 vs 10, 143 vs 10, 247 vs 80);
  trilinear P + full-weighting R (symmetric but over-corrects: stationary |E| 1.3–26); constant P on thin-axis transfers
  only; a symmetric bottom only; Galerkin operators for this purpose
- why: CG needs an SPD preconditioner; trilinear P ≠ c·Rᵀ broke it (64³ blob ×100 PCG 30 vs 10; ×10⁴ cap vs 10; 128³
  swarm cap vs 80); with P = c·Rᵀ the V-cycle is SPD for any coarse coefficients. Gate mgsym4: host + CUDA 274/274,
  G-NP 20/20, physics (Hysing 1/2, static drop) on vs off ≤ 1.7e-12 rel. Final gate mgsym5 (after the Chebyshev
  review fixes below): host 275/275, CUDA 273/275 (scalar_cutcell_g3a/_g4 GPU OOM, 2/2 serial rerun); state_hash
  host 51fec031a160c88b → 805e3e99a93333c7, CUDA 8337752781faf71b → e7edbb471ea7a742. Guard: ctest `mg_vcycle_symmetry`;
  `diagnostics.set_pressure_vcycle_symmetric(False)` restores trilinear bit for bit.

### Chebyshev bounds under the symmetric V-cycle: cold λmax by Lanczos, broadband seed, margin on the lmin shift, ratchet
- area: flow
- source: flow `doc/mg_depth_policy_log.md` entries cb63826, 8dd2b95, 2026-10-30 (A3 review), 2026-10-31 (A3 finish);
  commits c54a828, 88d196f, cf3a2d3; decisions `bubble_column_perf/gpu_diag/DECISIONS_GPU.log` 2026-10-29/30
- decided: 2026-10-29 (coordinator), amended 2026-10-30 by the A3 review fixes (b)(c)
- status: settled
- quote: |
    Symmetric mode: cold power-iteration seed = rhs + max|rhs|·h(global cell) (np-independent hash); the cold λmax is
    the top Ritz value of a short PCG run (≤ 10 steps, stop at relative change < 1e-3), the warm path seeded with its
    Ritz vector; λmin by the iteration shifted by 1.15 × the λmax estimate; 1.05 upper margin as before. A growth
    trip's bracketed λmax persists as a floor (ratchet) for later warm estimates. Trilinear path bitwise.
- rejected: bracketing λmax with a larger upper margin on the power estimate (needs ≥ 1.13: +9.6 % Chebyshev
  V-cycles over 53 ctests; 1.10 still an unconverged estimate); rhs-only seed (sees a 1-D subspace); the
  A-norm Rayleigh quotient of the power iteration alone (safety min 0.9997 at collocated_stability_guard)
- why: with P = c·Rᵀ, λmax(M⁻¹A) = 1.05–1.13 exceeds the 15-iteration estimate; the shifted lmin iteration then converged
  to the wrong end (0.02 vs true 0.90) and pressure_wallbounded B diverged (4e84). With the Ritz estimate the safety
  ratio (0.95·λmin + 1.05·λmax)/λ_true is ≥ 1.0864 cold, 1.0867 warm (was 0.9997 / 1.0035); 0 growth and 0 guard3 trips
  over 18 131 symmetric solves (the collocated_stability_guard re-estimate loop of 421 + 420 trips is gone); Chebyshev
  V-cycles 240 206 vs 232 854 (+3.2 %, vof_collocated +13.5 % on the now bracketing bounds). Without the ratchet the
  warm estimate fell back below the bracket (ctest `pressure_chebyshev_bounds` case 3, negative control FAIL).

### The Chebyshev cold-solve growth guard tests r·z (the M⁻¹-norm), in symmetric AND trilinear mode
- area: flow
- source: flow commit 60fac53; `doc/mg_depth_policy_log.md` 2026-10-30 (STOP 2), 2026-10-31 (A3 finish);
  `bubble_column_perf/gpu_diag/DECISIONS_GPU.log` 2026-10-30 (a), 2026-10-31 (trilinear)
- decided: 2026-10-30 (coordinator, (a)); trilinear mode 2026-10-31 (coordinator)
- status: settled
- quote: |
    The growth guard trips on ρ_k = r·z rising, lagged one iteration (one Allreduce of {max, sum}, no new
    synchronisation), in all V-cycle modes. In trilinear mode M is not symmetric and the test is a heuristic,
    not the symmetric-mode monotonicity proof. NEVER test the max norm of the Chebyshev residual for growth.
- rejected: max|r| growth test (false positives on healthy bracketed solves: ×5.7 at iteration 1 in multiphysics,
  ×1.55 in vof_blocks_ns); r·z only when the V-cycle is symmetric, max norm in trilinear (more code, more trips)
- why: with bracketing bounds only the M⁻¹-norm of the Chebyshev residual is non-increasing. Symmetric: 0 trips.
  Trilinear (53/53 ctests pass either way): r·z 420 growth + 439 guard3 = 859 trips over 19 022 solves vs max norm
  541 + 436 = 977 over 19 160; the trilinear trips predate the change.

### Comm-avoiding red-black smoothing defaults off on a device backend, on on a host backend
- area: flow
- source: flow commit c6c0494; H100 weak scaling `docs/SNELLIUS.md` "Measured: VoF bubble-swarm weak scaling"
- decided: 2026-10-29 (USER: "On the comm-avoiding part: yes set it to off for GPU")
- status: settled
- quote: |
    Communication-avoiding smoothing defaults to on for a host backend and off for a device backend;
    `set_comm_avoiding` overrides on any backend.
- rejected: on everywhere
- why: on H100 CA off measured 21–39 ms/step faster and CA is bit-identical, so on a device it only adds cost
  (CUDA state_hash with/without the commit equal, 81ed80eebb3c905a)


### The VoF momentum flux defaults to 'muscl_phase'; never a slope of the mixed CV velocity without the cap
- area: flow
- source: flow commit eeb77d0 (flip), a196a36 (note); flow `doc/vof_momentum_second_order.md` §9, §11, §12; `bubble_column_perf/validation/highratio/DECISIONS.log`
- decided: 2026-10-29 (USER: the default becomes muscl_phase only if ALL of its gates pass), flipped 2026-10-31
- status: settled
- quote: |
    The VoF momentum flux defaults to 'muscl_phase': per-phase interface-biased MC slopes of the one
    control-volume velocity plus a mass-aware cap. NEVER a slope of the mixed control-volume velocity
    without the cap. `diagnostics.set_vof_momentum_scheme('upwind')` restores the former default.
- rejected: 'upwind' as the default (first order: P1 Re 35.33 at d/h 16, 36.41 at d/h 24 vs 38.60);
  'muscl_mixed', MinMod of the mixed velocity (wrong limit, P1 +3.0/+3.1 % at d/h 16/24; mechanism OPEN —
  the cap-only ablation G-D, Re 39.659 at d/h 16, refuted the emptying-CV explanation); MC of the mixed
  velocity without the cap (1D: diverges); Basilisk-faithful two momenta + unlimited slopes (no maximum
  principle in 3D, +9 exchanges/step); Zalesak FCT on u; exact donor mass from widened PLIC ghosts
- why: all pre-registered gates G-M2-1..10 PASS — bitwise uniform identity at ratios 1..1e4, P1 from rest
  at t60 d/h 16/24/32/48 = 37.443/38.001/38.289/38.523 (pairwise orders 1.62/2.28/3.44 toward 38.60),
  P2 d/h 48 within 0.03 % of upwind with dt_min >= 0.92x upwind's, np 1/2/4 bitwise, device
  fences/allocations equal to upwind's

### The VoF interface viscous stress is SHARP by default on the staggered grid (reverses the interim "default averaged"; register 272's symmetric-T premise does not hold in the VoF band)
- area: flow
- source: flow `doc/vof_sharp_viscous_stress.md` (§3–§7, §9, §13; architect passes 1–6);
  `src/vof/sharp_viscous.hpp`, core `vof/plic_regions.hpp` (1.8.0); AUTO + setter flow 7d90c52;
  review `bubble_column_perf/validation/highratio/sv_impl/REVIEW_SHARPVISC.md` (fixes F1 b5ef043,
  F3/F6/F9 + note F4/F5/F7: see the sharpvisc-land log); evidence `validation/highratio/DECISIONS.log`,
  `sv_impl/INTERIM_VERDICT.md`, `sv_impl/default_checks/`
- decided: 2026-10-31 (design, 'averaged' default pending gates); default 2026-11-04, USER: "sharp
  should be the default" (setter on the public tier, coordinator, unopposed)
- status: settled. `set_vof_viscous_interface("auto")` = sharp on the staggered Solver when VoF is on,
  μ = LinearMix(C) varies, the full stress is active and no porous momentum / moving scene /
  phase change is present (static cut-cell solids: sharp with a 2-cell clearance, entry "Sharp VoF viscous stress with
  immersed solids"); else averaged with a one-time notice; SolverColocated averaged; explicit
  "sharp" raises out of scope. Edge owner (§5.8/§5.9, architect passes 7/7b, 2026-11-04): the
  weighted mean over the owner set {d ≤ d_min + 1e-5}, weight 1 to 1e-6 then a C¹ ramp to 0; the
  closest candidate always in the set (a NaN distance must not empty it). OPEN: the §6.8 D steady along mode, G-SV1cP NOT JUDGED (sharp N32→64
  1.68 / 1.55, local orders rising; averaged 1.27 / 0.45; term split = study follow-up); predictor +
  projection composite stability unproven for BOTH modes (§6.5, Q23); collocated and solids (next).
- quote: |
    Band edges take μ̄ from the PLIC area fraction of the row's own face; a per-link interface-traction
    correction n_a τ̂_c(1 − μ̄R̄_ac); the midsection correction 2(μ_A−μ_B)(C̄⁽ᶜ⁾−C)(∂_cu_c − D̂_nn).
    τ̂, D̂_nn from one 9-unknown kinked LS fit per interfacial cell on the low-μ side. 2-D a-priori:
    Couette and extension exact to round-off, Poiseuille L∞ order 1.93–1.95, ρ(G) ≤ 0.99.
    3-D gates: G-SV2 Hadamard–Rybczynski k = 1e2 order 2.14 (averaged 1.08); G-SV1W N24/N32 5.8e-3 vs
    3.2e-2; G-SV9(e) spectral 39 PASS (max ρ 0.999730); G-SV8 5/5; G-SV9(c) 13/13; G-SV10 fallbacks 0;
    G-SV1P/1dP prelim order 1.91–2.04; P1 d/h 24 Re 38.0075 vs 38.0006 (neutral on P1/P2).
    G-SV3/G-SV4 MISS shared with 'averaged' (VoF momentum order, not the viscous operator).
    Host cost 1.11–1.15× (band worklists); np 1 vs 4 at the reduction-order floor (1.1e-13, flat).
    'averaged' = origin/main f9eb1e0 bitwise (three VoF + variable-μ runs, field SHA-256; state_hash
    14/14 unchanged). Owner set + ramp: mirror_symmetry ≤ 2e-15 host + CUDA (single owner 3.1e-5 /
    7.9e-5); reflection 7.2e-15; np 1/2/4 bitwise; study gates move ≤ 4e-5 relative, no verdict flips
    (G-SV12); GPU kernel time 1.014× the single-owner code, 1.08× 'averaged'.
- rejected: every single average (arithmetic, harmonic, geometric, 4-cell, PLIC sub-cell: first order,
  L∞ 0.73–0.96); per-link harmonic / GFM series (Liu–Fedkiw–Kang: first order on stretching);
  non-conservative own-side ghost fluid (Poiseuille order 0.74); tensorial laminate viscosity; a GFM
  pressure jump in the projection; a single edge owner by argmin with a fixed tie order (round-off
  picks the owner at exact and near ties: mirror defect 3e-5–8e-5, its dependence on h not known); a hard
  tolerance owner set without the ramp (set membership flips at gap = τ, where gaps are measured); the midsection term with a face-fraction cell β (ρ(G) 19.7); the
  4-cell edge β with the new target (ρ(G) 1.007); 'averaged' as the default (USER 2026-11-04)
- why: the averaged face viscosity is first order at any oblique interface; sharp is second order
  where measured and beats 'averaged' on every gated quantity; register 272's choices (full stress,
  explicit conservative transpose on uⁿ, no product form, no Picard placement) stand — only its
  premise that T is symmetric (component-independent β) fails inside the VoF band, so stability is
  established by the measured G-SV9 gates there, not by the energy proof.

### The distributed MG np-equality gate G-DD2 (a) is scale-aware: max|x_np − x_1| ≤ max(1e-8, 1e-12·max|x_1|)
- area: flow
- source: flow `tests/kokkos_mpi/test_mg_fp32_vcycle_mpi.cpp` (`gdd2aBound`), `doc/vof_projection_distributed_design.md` G-DD2 (a) amendment; Decision Desk card vof-gdd2-tolerance; evidence `bubble_column_perf/validation/highratio/gdd2/`
- decided: 2026-11-15, USER (Decision Desk sign-off, option A)
- status: settled
- quote: |
    mg_fp32_vcycle_mpi_np2 failed at OMP_NUM_THREADS=1 (pre-existing, also at f9eb1e0): box64, PCG and FCG,
    max|x_np2 − x_1| 1.360e-8 at max|x| 5.49e4 = 2.5e-13 relative, against an absolute 1e-8. Reduction order
    changes with the thread count. The bound max(1e-8, 1e-12·max|x_1|) is never tighter than before.
- rejected: (B) keep the absolute bound and document an OMP_NUM_THREADS ≥ 2 floor for the MPI ctests; (C) leave the
  failure as a known issue
- why: an absolute bound on a field of size 5e4 measures the field's scale, not the solver; 1e-12 relative still
  catches any real parallel defect. Applies to the three G-DD2 (a)-bound checks in that test ((a), (f)(a), the G-LR lineChecks).

### vof_blocks G1 production-path bound is a round-off bound (1e-13), not 1e-15: libm-dispatch dependent
- area: flow
- source: flow `tests/kokkos/test_vof_blocks.cpp` (prodWorst check), flow ab08e4f; Decision Desk card vof-blocks-prodworst; evidence `bubble_column_perf/validation/highratio/ci26/`
- decided: 2026-11-16, USER (Decision Desk sign-off, option A)
- status: settled
- quote: |
    flow CI red since 2026-10-29 (ubuntu-latest 24.04 -> 26.04): vof_blocks prodWorst 7.883e-15 vs 1e-15, deterministic.
    Not GCC 15 (ubuntu:26.04 container, GCC 15.2 on TRS2: 4.337e-19). glibc picks FMA / non-FMA libm variants of
    acos/cos/cbrt (PLIC inversion) by CPU: GLIBC_TUNABLES=glibc.cpu.hwcaps=-FMA on TRS2 gives 7.438e-15.
- rejected: (C) leave CI red and list it as an open item; pinning glibc's libm variant in CI (hides the environment
  dependence and does not pass alone: 7.4e-15 > 1e-15)
- why: 1e-15 is ~4 ulp of a colour in [0, 1], below what a libm last-bit difference moves; 1e-13 stays 10x below the
  eps = 1e-12 scale at which a real block-container defect shows.

### Phase change: the interfacial Dirichlet condition is plane-anchored (per face), ON by default
- area: flow (VoF phase change)
- source: src/flow_bindings_phase_change.hpp `set_phase_change_plane_dirichlet` docstring; commits 58be303
  (feat, rungs P2+P3), 48612c1 (WO-P23 findings: the P1 four-way ablation)
- decided: 2026-09-02 (WO-P23)
- status: settled (default ON; `diagnostics.set_phase_change_plane_dirichlet(False)` = rungs P0/P1)
- decision: for a pure cell next to an interfacial cell, the face row carries k*open*(T_i - T_G)/theta with
  theta the distance to the neighbour's PLIC plane along the face axis; the interfacial cell's own value is
  never read.
- rejected: (a) pinning the whole interfacial CELL at T_G (P0/P1: a half-cell, sign-changing mismatch with the
  plane the mdot gradient is fitted from — the first-order part of the P1 Stefan error); (b) a per-CELL value
  from the one-sided profile (the literal work-order reading): +6.20/+5.62/+5.42 % mdot at N = 64/128/256,
  order 0.10, against +1.31/+0.59/+0.20 %, order 1.37 for cell pinning.
- provenance: agent-reconstructed from code; CONFIRMED by the USER 2026-12-13 (Decision Desk card vof-register-7, choice A)

### Phase change: quadratic one-sided gradient fit, ON by default
- area: flow (VoF phase change)
- source: `set_phase_change_quadratic_fit` docstring; commits 58be303, 48612c1
- decided: 2026-09-02 (WO-P23)
- status: settled (default ON; `diagnostics.set_phase_change_quadratic_fit(False)` is the ablation)
- decision: T - T_G = G phi + Q phi^2 in least squares over the same 5^3 pure-cell samples with the Malan
  collinearity weights (the Aslam quadratic extrapolation without PDE sweeps).
- rejected: the linear fit (its O(T'' h) curvature bias is the leading error once the plane-anchored
  Dirichlet is on). Evidence: P1 Stefan interface position +0.195 % -> +0.003 % at N = 256; mdot kernel order
  1.1 -> 2.0.
- provenance: agent-reconstructed from code; CONFIRMED by the USER 2026-12-13 (Decision Desk card vof-register-7, choice A)

### Phase change: the interfacial area A_Gamma is the PLIC polygon area ('plic'), the default
- area: flow (VoF phase change)
- source: `diagnostics.set_phase_change_area` docstring; commits d4439a1, fad83ca (WO-P3c), b5ad955 (K5 gate)
- decided: 2026-09-03 (WO-P3c)
- status: settled (default 'plic'; the cascade-* and sheet-* modes are study instruments)
- decision: A_Gamma = plicArea = |m|_2 dV/dalpha on the MYC normal.
- rejected: the curvature-cascade geometries ('cascade-metric', 'cascade-normal', 'cascade-footprint') and the
  joined marching-tetrahedra sheets (WO-P3d). Evidence: on a resolved sphere (16^3 sub-sampling) summed
  plicArea is within 0.5 % of 4 pi R^2 and the cascade does not improve it; WO-P3b's 5.5-9.3 % "PLIC area
  deficit" was its probe's 4^3 sub-sampling (drops a quarter of the interfacial cells). All per-cell modes are
  exact on a plane.
- provenance: agent-reconstructed from code; CONFIRMED by the USER 2026-12-13 (Decision Desk card vof-register-7, choice A)

### Contact line: Cox–Voinov apparent angle at the cell scale with an EXPLICIT slip length
- area: flow (VoF wetting)
- source: `set_contact_angle_dynamic` docstring (src/flow_bindings_vof.hpp); commits da81278 (WO-V6), c479f45
  (WO-V6 findings)
- decided: 2026-09-02 (WO-V6)
- status: settled; opt-in (no call = the static V5b angle, byte-identical)
- decision: theta_Delta^3 = theta_e^3 + 9 Ca_cl ln(Delta/lambda), outer cut-off at the cell size, lambda/Delta
  given by the caller in (0, 1) (Afkhami, Zaleski & Bussmann 2009); theta clamped to [1, 179] deg; U_cl
  smoothed by a 3-point in-wall mean (ON, `set_contact_angle_smoothing` is the ablation).
- rejected: relying on the scheme's numerical slip (proportional to the cell size, so the imposed angle is
  silently grid-dependent; VOF_PLAN §6). "ALWAYS state lambda alongside a dynamic-wetting result."
- provenance: agent-reconstructed from code; CONFIRMED by the USER 2026-12-13 (Decision Desk card vof-register-7, choice A)

### Contact line: Navier wall slip shares ONE lambda with the dynamic angle; 0 is bitwise no-slip
- area: flow (VoF wetting / cut-cell IBM)
- source: `set_wall_slip_length` docstring; commits 9ad0646 (doc), fa1e346 (feat), ef6c58e (gates, MPI ctest
  wall_slip_mpi)
- decided: 2026-09-03 (WO-V6b)
- status: settled; opt-in (default 0)
- decision: u_t(wall) - u_body = lambda du_t/dn in the Robust-Scaled cut-cell closure, wall-normal untouched;
  one lambda shared with set_contact_angle_dynamic (last call wins) so the Cox–Voinov cut-off and the wall
  closure cannot disagree; lambda = 0 never enters the slip branch (bitwise no-slip).
- rejected: no-slip under a moving contact line — the line then advances only at the numerical slip, ~1/180 of
  Lucas–Washburn (WO-V6 finding 6), and WO-V7 found every imbibition verdict inverted below the crossing
  capillary number.
- open (from the code survey, not decided): the name `lambda_cells` reads "the caller's own units" — a
  cell-unit name on a physical-unit argument (PLAN.md bindings row; PHYSICAL_UNITS Phase 4, a USER decision).
- provenance: agent-reconstructed from code; CONFIRMED by the USER 2026-12-13 (Decision Desk card vof-register-7, choice A)

### Contact line: the theta-plane is anchored by the anchor cell's VOLUME (pivot 'volume')
- area: flow (VoF wetting)
- source: `diagnostics.set_contact_angle_pivot` docstring; commits 58fabcd (rung V5b, WO-S), db73565 (V5b
  findings: G0 idempotence)
- decided: 2026-09-02 (V5b)
- status: settled (default 'volume'; the others are ablations)
- decision: match the anchor fluid cell's liquid volume with plicAlpha.
- rejected: 'projected-centroid' (the work order's c = p_f - sdf(p_f) n_w): not idempotent, shifts the plane by
  -sdf(p_f) cos(theta), measured 0.26 cell fraction at theta = 60 with the WRONG sign. 'centroid' (the
  Afkhami–Bussmann / Basilisk contact.h rule) and 'contact-line' are idempotent (1e-15 on G0a) and kept as
  ablations; why 'volume' over them is not stated in the sources read.
- provenance: agent-reconstructed from code; CONFIRMED by the USER 2026-12-13 (Decision Desk card vof-register-7, choice A)

### Open boundaries: the colour rules of rung V-BC (inflow flux colour, inletOutlet backflow, outflow 1/rho_f)
- area: flow (VoF open boundaries)
- source: `set_vof_inflow`, `set_vof_backflow`, `diagnostics.set_outflow_rho_correction` docstrings
  (src/flow_bindings_vof_blocks.hpp); commits 86192ad (rung V-BC), ab4be5d (WO-R2: outflow operator row and
  the two VoF defaults)
- decided: 2026-09-02 (V-BC, WO-R2)
- status: settled
- decision: (1) the inflow colour is boundary DATA and a flux statement: on a face whose donor is outside the
  domain the geometric flux is replaced by the algebraic C_donor * a (wyFaceFluxBc); a fractional value means
  "this fraction of the incoming flux is liquid". (2) Outflow faces are zero-gradient where fluid leaves and
  carry the inletOutlet value (default 0 = gas) where it re-enters (OpenFOAM inletOutletFvPatchField, Rusche
  2002 §4). (3) The high-side outflow projection correction carries the 1/rho_f mobility factor (default True
  since WO-R2), consistent with the fixed outflow operator row.
- rejected: (1) a geometric PLIC flux from a prescribed ghost band (no usable MYC normal); (2) zero-gradient on
  a reversing face (re-injects whatever sits at the outlet, e.g. feeds a draining film back); (3) the plain
  phi difference after the operator fix: stratified duct, ratio 10, max|div| 9.97e-05 without vs 8.31e-10
  with the factor (test_vof_bc.cpp gate F2).
- provenance: agent-reconstructed from code; CONFIRMED by the USER 2026-12-13 (Decision Desk card vof-register-7, choice A)

### Full stress next to immersed solids: the near-wall excess rule on incomplete rows (closes FVS Amendment A4)
- area: flow (viscous stress)
- source: `doc/vof_viscous_stress_solids.md` §3, Amendments S1.3 and S2; `src/full_stress.hpp`; gates G-A0 to G-A4;
  commits 58c2465 (A1: the rule), 726171e (A2: AUTO includes static solids)
- decided: 2026-12-12 (architect design); gates 2026-12-13..17; AUTO flip with WO-A2
- status: settled
- decision: on a regular row that lost a transpose element to the regular-node rule, every included element is taken as
  (beta_e - mu*) d_e with mu* = 1/2 (mu(i - s_c) + mu(i)). Complete rows are unchanged. Exactness for uniform mu is
  algebraic (equal doubles average exactly), not the transpose-flux identity (S1.3); the result is O(h^2) for smooth mu
  and first order only where a mu jump meets the wall. G-A2 is judged on e_diff = max|u_full - u_lap| / max u_ex, the
  pure artifact of the rule, not on the error against the analytic solution, because the staircase makes 'laplacian'
  itself first order (S2). AUTO = full with static CUT-CELL solids (cutcell_pressure=True). A staircase solid
  (cutcell_pressure=False) keeps main's operator exactly: AUTO = laplacian there and an explicit 'full' uses the drop rule
  (muRef = 0), bitwise main (4a5c53f; the staircase path was never gated, and the rule worsened its explicit-'full' K error
  from -7.9 % to -16.6 %; the pre-existing -7.9 % is an open item).
- rejected: wall-aware ghost completion (mu delta_c D(v_ext) differs from the projection's divergence: the same
  O(mu gamma/h) residue); global excess mu_ref = mu_min (the defect scales with mu - mu_min); per-phase element
  reference (product-form R1 error at every interface); skipping incomplete rows (same order, loses wall-parallel
  films); excluded-element mu* (reads solid-cell mu). The rule on staircase solids (ungated; measured worse, N1 of REVIEW-AB).
- provenance: architect design note + coordinator amendments S1-S2; gates in organize/LOG.md

### Sharp VoF viscous stress with immersed solids: a static clearance of 2 cells, per-cell fallback to averaged
- area: flow (VoF viscous stress)
- source: `doc/vof_viscous_stress_solids.md` §4, Amendment S1.1; gates G-B0 to G-B8; commits fcb3b7c + fd34e1e (B1),
  bb2651f (B2: the refusal deleted)
- decided: 2026-12-12 (design); gates 2026-12-13..17; cost gate G-B7 amended by the user (Desk vof-gb7-gate A, 12-17; Amendment S5) to the solid-path overhead <= 1.05: GPU
  1.006 PASS, host MISS at 1.45 under the first protocol (12-19: run order, unequal sweeps in the control), then under the
  like-for-like protocol of Amendment S6 (Desk vof-gb7-host A, 12-22) PASS at 0.970 (quiet run 12-23 03:00 CET; forward 0.954, reversed 0.987); the original bar (sharp/averaged <= 1.15) is recorded as a MISS at 1.59 (GPU), a cost of
  the landed sharp stress at a 4.85 % band, not of the solids design (perf package R1/R2 opened)
- status: settled
- decision: a cell is eligible iff every cell within Chebyshev distance R_s = 2 is a full fluid cell with regular face
  nodes. Non-eligible interfacial cells are not in the band: they get the averaged operator, counted in the census key
  `num_solid_excluded_cells`. Fits never touch a non-regular node; no-owner fit edges that are not uniformly pure are
  dropped. R_s = 2 is the minimal radius (single-defect sweep: R_s = 2 gives 0/0/0 violations, R_s = 1 gives
  12/144/90; S1.1). Invariants: halo depth >= 2 with edge AND corner exchange; every block >= 2 cells thick per axis;
  at non-periodic domain faces the fsReg_ ghosts are the Neumann copy of the in-domain layer. AUTO = sharp with static
  solids; an explicit 'sharp' with solids is allowed.
- rejected: sharp inside cut cells (WO-W2, parked); a clearance of 1 with per-link dropping; masking only the fits.
- provenance: architect design note + derivation-checker verdict (VERDICT_SOLIDS.md) folded in as S1.1

### Contact lines on immersed solids: no contact-line-specific viscous stress
- area: flow (VoF viscous stress, wetting)
- source: `doc/vof_viscous_stress_solids.md` §4, Amendment S4.2 (G-B4)
- decided: 2026-12-12 (design); gates 2026-12-13..17
- status: settled
- decision: contact lines lie in the clearance strip and get the averaged full stress. Their physics stays with the
  angle, Cox-Voinov and slip models. The flat-start theta = 30 Jurin failure (-86.96 % AUTO, -86.98 % averaged) is
  identical in both modes and averaged == main (G-B8), so it predates this package (S4.2); it is an open item outside
  it, not evidence about the stress.
- rejected: a contact-line-aware sharp stress. The continuum is singular there, so no viscous operator is consistent.
- revisit: on a G-B4 miss or a user request for sub-3-cell film accuracy.
- provenance: architect design note; S4.2

### Per-body reaction force: the pressure is handed over at every change of owner, wall points included
- area: flow
- source: flow `b84f7af` (transfer), `89a101b` (owner of a point), `522acfe` (limits); ctests `hydro_force_touching{,_np1,_np2,_np4}`
- decided: 2026-12-24 (USER, Desk card flow-touching-force-land, option A)
- status: settled
- supersedes: "Owner-boundary attribution fix: remove shared-cell pressure from both sides of cross-owner faces", in the point
  "wall faces skipped"
- decision: `hydro_force_torque_reaction` moves the pressure from the one owner to the other at EVERY change of owner along a grid
  line, also where one or both momentum points are wall points. A gap cell whose pressure no momentum point reads takes the mean of
  its neighbours that have one, layer by layer from the rim of the gap. The owner of a point is found by the same expression as in
  the momentum budget.
- rejected: skipping faces with a wall point (the region of a body stays open next to a neighbour closer than two cells, and the
  force depends on the constant in the pressure); one reference pressure per contact (needs a pair list and leaves the part that is
  odd in the flow direction); transferring only faces with one fluid point (two thirds of the error at contact stays)
- why: a constant p0 changed the force by (3 pi / 4) p0 D h per contact of two spheres: 7 % of the mean drag (rms) in a random bed
  at 20 cells per diameter, 3.5 % at 40; a sphere on the floor of a tank read 12 to 50 % of its buoyancy, now 98.8 to 99.4 %
- limits: walls at least three cells thick. A momentum point equally far from two bodies counts for one of them (lowest index): in a
  packing aligned with the grid equal drags read 0.89 to 1.11 of their mean at 16 cells per diameter; a shift by 1e-4 of a cell
  avoids it. core's owner rule stays; a cure is to share such points between the bodies inside flow.

### The implicit drag carries the cut-cell row scale
- area: flow (porous / drag, cut-cell IBM)
- source: flow `6ba6d3c`; `doc/porous_drag_scheme.md` §2
- decided: 2026-12-29 (USER, Desk card flow-silent-land, option A)
- status: settled
- decision: the drag coefficient added to a cut cell's momentum diagonal is multiplied by `rscale` (D), like
  every other term of the row and the whole right-hand side. The projection's `w_f = idt/(idt + beta_f)` then
  holds in cut cells without a factor of its own.
- rejected: adding beta to the unscaled row (the state until 2026-12: beta/D); a cut-cell factor in `w_f`
  (it would only compensate the fault in the pressure loop, not in the drag).
- known: between fixed walls on a coarse grid the flow-rate error is larger than with beta/D, whose second-order
  error cancelled part of the wall closure's; not a reason to go back.
- size: dp/dx 1 to 3 % in channels of 12 cells and wider; in a round vessel 5 cells wide the drag on a bed changes by -17 % at half the
  minimum fluidization velocity and by +10 % at that velocity (one run each, 2026-12-29).
- guard: ctests `drag_cut_cells` (weight), `drag_pressure_loop` (porous pressure loop, np 1 and 2)

### The velocity multigrid's coarse operators carry the drag
- area: flow (velocity multigrid)
- source: flow `e36fa6a`
- decided: 2026-12-29 (USER, Desk card flow-silent-land, option A)
- status: settled
- decision: coarse diagonal += the plain mean of beta over the children, restricted like the residual.
- rejected: replacing 'multigrid' by 'gauss_seidel' under a drag in a periodic box too, as domain BCs do: at a
  large time step and weak drag the sweeps reach their cap at a residual of 6e-3 where the multigrid converges.
- guard: ctest `drag_velocity_solver`

### flow has no default time step
- area: flow (API)
- source: flow `9f6fc6b`
- decided: 2026-12-29 (USER, Desk card flow-silent-land, option A)
- status: settled
- decision: every entry point that advances or solves with dt raises until `set_dt` (or `step_adaptive`); `dt`
  reads None until then. `set_velocity` / `set_state` under an extent raise before the first `set_dt`.
- rejected: keeping dt = 50 with a warning; rescaling a stored field when the time scale is pinned (stored state
  is never rescaled, see UnitScales).
- `vof_max_courant` raises too. `vof_step_limits` answers without a time step, because it is what a driver asks for
  its first one: `courant` reads None, the other keys do not depend on dt and are computed from the velocity itself,
  not with a stand-in dt.
- guard: ctest `time_step_required`

### A stalled momentum solve is reported, the stop rule stays
- area: flow (momentum solvers)
- source: flow `b83cb41`
- decided: 2026-12-29 (USER, Desk card flow-silent-land, option A)
- status: settled
- decision: the stagnation guard is unchanged; an exit above the tolerance and above the round-off of the
  residual's own terms (2400 u max(|b| + sum |a||x|), u = 2^-53) is counted and warned about once per solver.
- rejected: measuring round-off against max(|b|, |A x|) (hydrostatic balance would warn); counting solves that
  used up their sweeps (visible in `last_momentum_residual()`, common on red-black sweeps at large dt).
- every rank raises the warning at the same point; ranks other than 0 use a subclass of RuntimeWarning that the
  last filter ignores. Rejected: raising on rank 0 only (a filter "error" then hangs the other ranks).
- guard: ctests `momentum_stall_warning`, `momentum_stall_warning_np2`

### The outflow backflow term carries the cut-cell row scale
- area: flow (domain BC, cut-cell IBM)
- source: flow `4b0cef7`
- decided: 2026-12-29 (USER, Desk card flow-silent-land, option A)
- status: settled
- decision: beta rho |min(u.n, 0)| on the diagonal of a cut cell is multiplied by `rscale`, like the drag.
- rejected: the unscaled term (beta/D).
- guard: ctest `backflow_cut_cells` (equal to an implicit drag with the same coefficient)

### Cut-cell coarse rows and recombined cycles in the velocity multigrid, as an option that is off by default
- area: flow
- source: flow `37a2b36`, `doc/velocity_mg_sw_design.md` (sections 3 to 5, 7); peclet-papers `work/M3/vmg_sw/WO4_REPORT.md`
- decided: 2026-12-28 (the full form, Desk card `m3-multigrid-version`); landing: Desk card `m3-multigrid-landing`, 2026-12-29
- status: settled for the option; the default stays the staircase with three levels
- decision: `set_velocity_mg_coarse("cut_cell")` puts the Shortley-Weller stencil on the coarse levels and recombines the V-cycles (window 4, one restart). For beta = nu dt/h^2 <= 16 the released path runs bit for bit.
- rejected: the staircase with recombination as the only form (about 145 lines less code, but in the comparison of WO-4 the full form takes 13 % less time per step; section "Outcome" there); cut-cell rows without recombination (diverge in 30 of 104 other cases of the model); a rule that drops levels (does harm in dilute geometries); minimising the residual instead of the correction (stalls from rest with fewer than five stored directions, in the model); a sliding window without restart (9 of 117 runs with bad coarse operators fail)
- why: the release needs many cycles, or does not converge, at large beta. The two earlier rejections stand: level 0 keeps its row scaling (never un-scale by 1/D) and its fluid mask
- guard: ctests `velocitymg_cutcell`, `cycle_recombination`, `velocitymg_mpi`; `tests/python/test_velocity_mg_coarse.py`
- not claimed: the recombination is a published method (Brandt and Mikulinsky 1995; Trottenberg et al. 2001, Section 7.8). For many solids it has no support in the literature, only our own cycle counts

### Implicit advection stays refused with the cut-cell coarse velocity rows
- area: flow
- source: peclet-papers `work/M3/vmg_sw/WO5_REPORT.md`; code of the trial on branch `vmg-sw-wip`, `420de17`
- decided: 2026-12-29 (session; named on the landing card)
- status: open for a later attempt
- rejected: making the coarse rows dominant (diagonal = rho/dt + sum of the off-diagonals): 10 of 24 cases miss instead of 5
- why: sphere 0.216 misses the limit of 20 cycles in 5 of 12 cases; the cause is not known. With a solid and domain boundaries advection is always implicit, so such flows with advection keep the existing solver

### A closed domain face is not body surface
- area: flow (moving geometry, cut-cell projection)
- source: flow `e55310d`; `src/body_wall_area.hpp`; bubble_column_perf/organize/evidence/movwall
- decided: 2026-12-30 (Desk card `vof-moving-walls-land`)
- status: settled
- decision: the wall area of the bodies in a cell uses the openness the geometry gives a domain face; `closeDomainFaces()` keeps that value when it closes the face for the pressure system.
  The wall flux of the projection, the traction and the two area diagnostics take the area from `BodyWallArea`.
- rejected: refusing the traction between domain walls (the flow itself was wrong, the force only showed it); differencing the closed openness (a closed box then has a flux of 1.0 U A).
- limit: a closed wall that cuts a body moving into it: the fluid volume changes, a uniform divergence stays; the cut area measured 1.8 times too large.
- scope, 2027-01-01: on the collocated grid this removed only the flux through the walls; a moving body is refused there (entry "A moving body on the collocated grid is refused").
- guard: ctests `moving_body_domain_walls`, `moving_body_domain_walls_np2`

### Outer iterations: what each one reads again, and what stays of the start of the step
- area: flow (time step)
- source: flow `5385d7f`; reviews of 31 Dec 2026
- decided: 2027-01-01 (USER, Desk card flow-outer-land)
- status: settled
- decision: each iteration reads the latest velocity, face field, pressure (ghost cells included), implicit advection and backflow
  operator. Frozen at the start of the step: the time base, rho, mu, body forces, drag, VoF, curvature, phase change, the balanced split
  of the pressure, and the full viscous stress beyond the Laplacian part (explicit at u^n by its own entry). Porosity: eps^n is replaced
  after the last iteration.
- limit: fully implicit only with the incremental pressure. Without it the decay rate still depends on dt (staggered 0.03885 at dt 5, 0.03804 at dt 20).
  Explicit advection with many iterations can grow without bound (sphere, dt 2: NaN in iteration 39). The tolerance bounds the last change, not the error.
- a change that is not finite ends the iterations with a warning; it is not convergence.
- evidence: converged, the decay rate of a vortex between walls is the same at dt 5, 20 and 80 (0.0395467 staggered, 0.0399553 collocated);
  before, 0.03953, 0.03915, and growth at dt 80.
- guard: ctests `outer_iterations`, `outer_iterations_np2`

### Closed faces of the collocated face field take no pressure correction
- area: flow (collocated grid)
- source: flow `5385d7f`; reviews of 31 Dec 2026
- decided: 2027-01-01 (USER, Desk card flow-outer-land)
- status: settled
- decision: the projection corrects the faces its operator holds (openness > 0; binary openness under the ghost scheme). A closed face keeps
  the average of the two cell velocities, which momentum advection reads.
- rejected: pinning the increment of decoupled cells to 0 (as the ghost scheme does): the difference with the fluid cell is then still not a
  pressure gradient, and depends on the constant of the pressure. OPEN, not chosen: zero velocity on closed faces; see the numbers below.
- the outflow plane at a high face has its own kernel (`bcCorrectOutflow`), which takes the same openness.
- effect: steady gauge-exact results move by up to 2.6e-4 in velocity and 7e-5 in pressure drop; ghost steady results do not. A `cutcell=False` scalar under the ghost
  scheme moves by up to 7e-2.
- evidence: variation along a cylinder 1e-13 (was 1e-4 to 0.3). Random bed, ghost scheme: divergence after the first step 2.1e-7 (was 3.5e-3).
- guard: ctests `colocated_advection_symmetry`, `colocated_advection_symmetry_np2`

### A moving body on the collocated grid is refused
- area: flow (collocated grid, moving geometry)
- source: flow `5385d7f`; reviews of 31 Dec 2026
- decided: 2027-01-01 (USER, Desk card flow-outer-land)
- status: settled
- decision: `SolverColocated` raises `ValueError` in `set_instance_motion` and `set_scene` for a nonzero velocity, with every scheme, before any state changes; zero velocities are accepted.
- why: a body that moves with a periodic Stokes flow must give the body at rest plus U. Staggered 1e-11; default scheme 0.7 to more than 1e4 U off, gauge-exact 0.4 to 0.6 U, plain
  1.1 U, embed 5 U, on 1, 2 and 4 ranks, no convergence at 16, 32, 48 cells. The collocated operators have no wall velocity.
- rejected: keeping the sliding flat wall (right to 1e-15) or the spinning sphere (0.3 to 0.4 of the surface speed off): a user cannot see where the line is.
- open: the wall velocity in the collocated face field, flow `doc/collocated_multiphase_solids_plan.md` P3.
- guard: ctests `moving_body_domain_walls`, `moving_body_domain_walls_np2`
- also refused: `Solver` with `diagnostics.set_ghost_projection(True)` and a moving body, in either order (3.4 to 9 U off): the closures of that projection hold a wall at rest.

### The face velocities of the ghost projection carry nothing after a change of scheme
- area: flow (scalars, VoF, ghost projection)
- source: flow `5385d7f`; reviews of 31 Dec 2026
- decided: 2027-01-01 (USER, Desk card flow-outer-land)
- status: settled
- decision: `project()` marks the face velocities it leaves as those of the ghost projection (beside a solid). Once that projection is off, every transport that starts from the stored
  face velocities raises `ValueError` on every rank before it changes a field (`refuseGhostFaceField`: `advance_scalars`, `solve_scalar_steady`, `advect_vof`, `advect_vof_blocks`, a step with VoF
  momentum), until the next projection or a `set_solid`, which sets the velocity to zero. `rebuild_geometry` and a rebalance keep the mark with the velocity.
- `set_velocity` and `set_state` do not clear it: the face field they average from the cells is not free of divergence either (own velocity written back: 1 becomes 0.69 to 1.26 after the
  change, and 0.89 to 1.05 in a `'gauge-exact'` flow).
- not refused: momentum advection of the first step after the change, which reads the old face velocities once, as it reads those of a `set_state`.
- rejected: a projection inside `set_collocated_scheme` (a setter would change the flow); a test on the measured divergence (its bar depends on the size of the velocity).
- guard: ctests `ghost_face_field_stale`, `ghost_face_field_stale_np2`

### A scalar without `cutcell=True` next to a solid is refused under the ghost projection
- area: flow (scalars, ghost projection)
- source: flow `5385d7f`; reviews of 31 Dec 2026
- decided: 2027-01-01 (USER, Desk card flow-outer-land)
- status: settled
- decision: `ghostScalarPrecheck` raises `ValueError` in `step()`, and `advance_scalars()` does, if the ghost projection acts, a solid is present, the
  pressure is cut-cell and the fluid moves or is driven (velocity, pressure, body or cell force, superficial velocity not zero).
- why: the ghost face field is divergence-free only with its closure terms; the scalar's flux has the geometric openness.
- rejected: allowing flat walls (off by 5e-4 as soon as the flow is not parallel to the wall); the binary openness in the flux (the closure terms stay missing).
- guard: ctests `ghost_scalar_refused`, `ghost_scalar_refused_np2`

### A transport that cannot be right is refused at the head of the step
- area: flow, scalars and VoF
- source: flow `bf6b9e6`; review of 1 Jan 2027
- decided: 2027-01-01 (USER, Desk card flow-silent3-land, option A)
- status: settled
- decision: VoF beside a solid under the ghost projection, and a scalar without `cutcell=True` without openness or without projected face velocities, raise before a
  field changes, on every rank. At rest and without a solid VoF is right and allowed.
- rejected: building the openness for `cutcell_pressure=False`: no projection runs there, so its velocity is not free of divergence and a uniform scalar would not
  stay uniform; naming `set_state` / `set_velocity` as a way out (averaged face velocities); weighting the liquid flux with the binary openness (it lacks the
  closure terms).
- reason: a uniform field must stay uniform, and a wrong result without a message is worse than an error.
- guard: ctests `ghost_vof_refused`, `scalar_not_transported` (np 1 and 2)

### The max norm of a residual is infinite if one value is not a number
- area: flow, momentum and pressure solves
- source: flow `bf6b9e6`; review of 1 Jan 2027
- decided: 2027-01-01 (USER, Desk card flow-silent3-land, option A)
- status: settled
- decision: every reduction of max|r| goes through `raiseMax` (`src/max_norm.hpp`); a start residual that is not finite fails the solve at once, with no correction.
  One warning per solver, an exception under `set_pressure_strict(True)` with the cut-cell pressure. The norm of the right-hand side that scales the stop keeps dropping NaN: it also covers
  the cells inside a solid, where a NaN is no fault.
- rejected: only max|b| made infinite: with an infinite scale every residual meets the tolerance, and the solve is converged again, silently; a separate test for
  NaN (a second pass over the field).
- guard: ctest `not_finite` (np 1 and 2)

### One cell along a periodic axis: the self-coupling goes on the diagonal of the red-black sweeps only
- area: flow (momentum solvers)
- source: flow `0df8a64`
- decided: 2026-12-30 (USER, Desk card flow-momentum-land, option A)
- status: settled
- decision: the red-black sweeps solve the same equation with the two self-couplings summed into the diagonal; the stencil is
  rebuilt before the next step, so no other solver reads the changed one.
- rejected: the same for the Chebyshev solve and the velocity multigrid. They were right without it, and their results stay
  bit-identical. (A first trial seemed to make Chebyshev worse. It did not: that solve ends at its cap of 400 at
  mu dt/(rho h^2) = 500 either way, and only without the change are 1 and 4 cells equally far from the solution.)
- guard: ctests `thin_periodic_box`, `thin_periodic_box_np2`

### Thin blocks at a non-periodic domain face are refused between ranks
- area: flow (MPI; momentum, scalars, VoF)
- source: flow `0df8a64`
- decided: 2026-12-30 (USER, Desk card flow-momentum-land, option A)
- status: settled
- decision: `step()`, `advance_scalars()` and `advect_vof()` raise on every rank, before a field changes, when a rank holds ONE cell
  at a domain face that is not periodic (either end, both grids, whatever the options), or TWO cells at the LOW end on the
  staggered grid with momentum advection. Accepted: periodic axes, two cells elsewhere, three cells.
- evidence: one rank against two, 2 and 3 cells, both ends, 34 geometries with a sphere of radius 1.4 to 2.4 and other options, five
  pairs of faces. Without VoF everything accepted agrees within 1e-9. Refused cases were off by 2e-6 to 0.5 (one cell) and 7e-5 to 1e-2 (two cells).
- why two cells fail at the low end only: the normal velocity ON a low face is a row of the block and its face condition is set after the
  exchange; the neighbour reads it as the projection left it. At the high end both cells are solved rows.
- not this: VoF with an open face differs between ranks by up to 2e-5 for every cut once the interface is near the outflow (a ghost of the sharp viscous
  stress beyond the outflow face is not set); repaired separately.
- how often (partitioner alone, axis taken as non-periodic): sizes 4 to 256 with factors of two, 32240
  partitions: one cell at an end in 770 (at most 48 cells per rank), two at a low end in 3101 (at most 144). Sizes 3 to 200, mostly not
  powers of two, 38725 partitions: 5140 (at most 375) and 7453 (at most 562, at 3 x 30 x 200 on 32 ranks). None above 1000 cells per rank.
  Weighted rebalancing can make such blocks at any size.
- rejected: filling the ghosts from two ranks away, or setting the face before the exchange too (one more pass in every run on
  several ranks, for blocks that occur only on small grids); refusing at `init_mpi` (faces and advection are not known there);
  exceptions for the cases that were right (one cell at a high face, Stokes: right for some geometries, wrong for others).
- guard: ctest `one_cell_block_np2`

### One cell along a periodic axis has no coupling along it in the pressure operator
- area: flow (pressure solve)
- source: flow `0df8a64`
- decided: 2026-12-30 (USER, Desk card flow-momentum-land, option A)
- status: settled
- decision: `CutcellMG::setOpenness` gives that axis the weight 0 on every level, for constant and variable density and porous gas.
  The openness, the divergence and the velocity correction keep it: they are zero along the axis by themselves.
- rejected: keeping it lagged in the ghosts of the smoother (no preconditioner: Chebyshev diverges, PCG 192 iterations for 10);
  refusing the combination.
- guard: ctests `thin_periodic_box`, `thin_periodic_box_np2`

### The Chebyshev momentum solve never runs with implicit advection
- area: flow (momentum solvers)
- source: flow `0df8a64`
- decided: 2026-12-30 (USER, Desk card flow-momentum-land, option A)
- status: settled
- decision: `set_velocity_solver("chebyshev")` stays accepted; with implicit advection the red-black sweeps run, always.
- rejected: running it where its interval is not empty. The interval is that of real eigenvalues; those of upwind rows are complex,
  and the iteration diverged with a valid interval.
- guard: ctest `momentum_capped_solves`

### A momentum solve that ends at its cap is counted, and warns once per solver above max|r|/max|b| = 1e-2
- area: flow (momentum solvers)
- source: flow `0df8a64` (the count), `def4be1` (the warning)
- decided: 2026-12-30 (USER, Desk card flow-momentum-land, option A)
- status: settled
- decision: read-out `diagnostics.num_momentum_capped_solves` for all of them; one RuntimeWarning per solver for the first one above 1e-2, on every
  rank. The stop rule stays, and so does the entry "A stalled momentum solve is reported, the stop rule stays".
- measured: a steady drag is right within 6e-7; the first step from rest at mu dt/(rho h^2) of 80 and 800 is 11 and 24 % too slow with red-black sweeps.
- rejected: a warning at every such solve (64 of 223 test programs, 3 of 15 gallery cases; above 1e-2: 11 and 0); a threshold on the factor above
  the tolerance (depends on the tolerance asked).
- guard: ctests `momentum_capped_solves`, `momentum_stall_warning`

### Collocated variable density: the implicit advection uses the density of the cell
- area: flow (collocated grid, variable density, momentum)
- source: flow `bc399f6`; `buildAdvStencilVar` in `src/flow_ibm_core.hpp`; bubble_column_perf/organize/evidence/embedref
- decided: 2026-12-31 (Desk card `vof-small3-land`)
- status: settled
- decision: the upwind part of the matrix is weighted with the density at the velocity unknown, as the time term and the right-hand side are: the face mean on the staggered grid, the cell's own value on the
  collocated grid.
- rejected: the mean of the cell and its lower neighbor on the collocated grid (the matrix and the deferred correction then do not cancel, and the result depends on the axis direction).
- guard: ctest `density_mirror`

### The collocated 'embed' scheme refuses momentum advection
- area: flow (collocated grid)
- source: flow `12c77a7`; `embedStokesPrecheck` in `src/flow_ibm_project.hpp`
- decided: 2026-12-31 (Desk card `vof-small3-land`)
- status: settled
- decision: `step()` raises while advection is on; the scheme stays available for Stokes flow.
- rejected: solving Stokes flow without a message (as before); switching advection off silently.
- guard: ctest `embed_stokes_only`

### The sharp interface's fit reads a zero-gradient tangential velocity beyond an outflow face
- area: flow (VoF, sharp viscous stress, open boundaries)
- source: flow `dc79bec`; `fillOutflowTangentialGhosts` in `src/flow_ibm_closures.hpp`; bubble_column_perf/organize/evidence/openface
- decided: 2026-12-31 (Desk card `vof-small3-land`)
- status: settled
- decision: before the fit, the tangential components of the old velocity get the outflow condition beyond each outflow face; the normal component keeps the plane the projection wrote.
- rejected: leaving the ghost as the fill left it (an old value undivided, the image of the inflow side through `init_mpi`).
- guard: ctests `sharp_stress_outflow_np1`, `sharp_stress_outflow_np2`

### The contact-angle fill reads only cells within 3 of the solid cell, and an unfilled cell carries -1 through the exchange
- area: flow (VoF wetting, MPI)
- source: flow `f81dd2b`; `src/vof/advect_wy.hpp`, `src/vof/wetting_dynamic.hpp`; bubble_column_perf/organize/evidence/band_reach (REVIEW.md)
- decided: 2027-01-02 (Desk card `vof-parallel-land`)
- status: settled
- decision: pass 1 of the fill walks along the wall normal and uses a fluid cell only if it lies within 3 cells (the ghost width) of the solid cell on every axis, tested per neighbor; then the
  colour is exchanged once. Whether pass 1 filled a cell travels in the colour itself: -1 = not filled. A colour field is therefore not in [0, 1] between pass 1 and pass 2.
- consequence: one-rank results with a contact angle change locally beside curved solids (velocity 9 to 70 % rms in beds of 4 to 12 cells radius), 0.1 % with flat walls (1 % with the dynamic angle).
  Accuracy: a periodic bed of spheres with a liquid slab (radius 6 and 12 cells against 24 cells, 6 quantities at 3 times): no difference in accuracy in 33 of 36 comparisons, the old code
  nearer in 2 (radius 6), the new one in 1 (radius 12). The repair makes the fill independent of the block edges; it does not make the results more accurate. Curvature and largest velocity
  do not converge with the grid in either code (`b4_bed_table.md`).
- rejected: the state "filled" from the geometry (it also depends on the colour: a mixed cell without a normal leaves the cell to pass 2).
- guard: ctests `vof_band_reach_mpi_np1`, `_np2`, `_np4`

### Ghost cells outside the domain come from the rank whose block touches the face
- area: flow (VoF, MPI, domain faces)
- source: flow `80e63fe`, `74a9468`; `src/vof/outside_halo.hpp`
- decided: 2027-01-02 (Desk card `vof-parallel-land`)
- status: settled; to move into core when core is next tagged (owner by the clamped index)
- decision: the halo of the colour block wraps periodic axes only; values outside the domain that a rank cannot compute itself (the fill behind a wall, the colour at an open face next to a block
  thinner than 3 cells) are exchanged from the rank at the face.
- rejected: a halo that wraps every axis followed by the rule of the face (it overwrites the fill: 60 degree became 86); asking for blocks of 3 cells at open faces.
- guard: ctests `vof_band_reach_mpi_np1`, `_np2`, `_np4`

### Dynamic angle and hysteresis on a domain wall, and a contact angle on a domain wall with VoF blocks, are refused
- area: flow (VoF wetting)
- source: flow `3377c1f`, `92aac50`; `refuseDynamicAngleOnDomainWall`, `refuseBlocksOnWettingWall` in `src/flow_ibm_vof_wetting.hpp`
- decided: 2027-01-02 (Desk card `vof-parallel-land`)
- status: settled until the physics is built there
- decision: both had no effect and gave no message. The setter raises ValueError before it changes anything. If the wall or enable_vof() came after the dynamic angle,
  the next step, advection, curvature or contact-angle diagnostic raises it; with blocks the later one of set_contact_angle* and enable_vof_blocks* does (a wall after both was refused already). Also for a wall far from every contact line, and for a wall beside an immersed solid.
- rejected: the static angle without a message (as before); repairing the dynamic angle on domain walls in the same landing.
- guard: ctests `dynamic_angle_domain_wall`, `blocks_wetting_wall`, each also `_np2`

### VoF curvature force: a continuous contact-angle band with a weighted face curvature is not landed
- area: flow (VoF surface tension and wetting)
- source: bubble_column_perf/organize: briefs/DESIGN_KAPPA_FACE.md (sections 6 and 7), LOG.md 1 Jan 2027 05:55; evidence/kappa_face, evidence/trickle. No commit in flow
- decided: 2027-01-01 by the stop rule written before the runs; register entry 2027-01-02 (Desk card `vof-parallel-land`)
- status: closed; no further constant, weight or variant
- decision: the shipped face curvature stays. Two prototypes, equal but for the weight of the two cell curvatures at a face: variant 8 with C(1-C), variant 9 with 2 sqrt(C(1-C)).
- why: each misses a criterion. Variant 8: the drop at 30 degree and density ratio 100 is off by 0.442 degree (limit 0.325; the other 12 of 13 cases pass), and the half-grid trickle bed (density 400)
  has 78 steps with a largest velocity above 2 (limit 20). Variant 9: 2 of 7 runs of the trickle bed at density ratio 1000 burst (limit 0; the shipped code: as many); all 13 angles pass.
- limit: both variants passed the one-step force test (F1) and the short flow test (F2); the full-grid run (F5) was not made.
