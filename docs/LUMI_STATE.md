# LUMI port and scaling: state

The position of the work to run peclet on LUMI-G (AMD MI250X). Rewritten in place; not a diary. Last rewrite: 2026-12-31.
The recipe is [LUMI.md](LUMI.md). **This repository is public:** no allocation details, account or project numbers, user
names or correspondence here. Those are kept in a private file.
Marks: [LUMI] read on LUMI's pages on 2026-12-22; [inf] inference, not tested.

## 1. Position and next action

- **LUMI is open again since 30 December, and release 1.5.0 built from source runs on it** (`LUMI/25.09`, ROCm 6.4.4, Cray MPICH 9.0.1): G1 and
  G2 pass on 1 and 8 GCDs of one node ([LUMI.md](LUMI.md) section 5). First run of peclet on AMD hardware.
- **The container works:** `peclet-hip:1.5.0-rocm6.4-gfx90a` (published 31 December, branch `hip-image-1.5.0`; the moving tag `gfx90a` points
  to it), with the MPI in the image. **Cray MPICH 9.0.1 with direct GPU copies is not reliable:** crashes at 512^3 on 8 GCDs, wrong results on one
  node, in the container and from source ([LUMI.md](LUMI.md) section 3). Found 31 December after the first tests had passed; cause open. The image fits LUMI until the upgrade. The image `1.5.0-gfx90a` cannot
  be loaded and stays online with a warning.
- LUMI is down from 11 to 29 January for its upgrade.
- **The packed bed at 384^3 passes G3, G4 (with `main`) and G5 on 1 to 8 GCDs, and Zick and Homsy is reproduced** (30 December; numbers in
  [LUMI.md](LUMI.md) section 5). Release 1.5.0 and `main` 50cdc02 were both run; each number there names its version.
- **Release 1.5.0 needs too much memory for 384^3 cells on one GCD** (fact 6). Solved after the release: `flow` b1443ea (23 Dec) stores
  the cut-cell data for the cut cells only. The runs at 384^3 need a build of `main` or the next release; with 1.5.0, 320^3 per GCD.
- Next, after the upgrade: package B, source build and an image on ROCm 7.2 of the newest release. No job without the user's go.
- `Containers` and `Site` are pinned to `ubuntu-24.04` (`3ec1361`): Apptainer 1.3.6 does not install on 26.04.

**Packages, in order.** Each waits for the gates of the one before.

| | Content | Gates |
|---|---|---|
| A Port, before the January 2027 upgrade | Release 1.5.0, two routes: source build on `LUMI/25.09`; published 1.5.0 image (ROCm 6.2.4) in mode `cray` | G1 to G6 as far as time allows |
| B Port again, after the upgrade | Source build on `LUMI/26.03`, new image on ROCm 7.2.4; compare with A | G0 to G6 |
| C One node | Halo benchmark first: every rank layout, device buffers against host staging. Then profile and compare with H100, 1 to 8 GCDs | G7 |
| D Weak scaling | Packed bed and Taylor-Green, 384^3 cells per GCD, 1 to 128 nodes, then 256; in steps 1-4, 8-32, 64-128, 256 | G8 to G10 |
| E Strong scaling | 1.81 Gcells on 4 to 128 nodes, 7.2 Gcells on 16 to 128 nodes | iterations and velocity as in G3 |
| F Communication | Coarse-grid gather on the device, fewer halo exchanges, rank and network-card placement | results unchanged |
| G Coupled CFD-DEM | Fluidized bed, 965k to about 10^7 particles | to be written |

Expected step time on a GCD, from memory bandwidth and the H100 record of release 1.1.0 [inf]: 3.7 s on one GCD, 5.7 s at 32. Measured on one GCD:
3.56 s (`main` 50cdc02).
Scaling runs write no fields. Nothing on LUMI is backed up.

## 1a. End goal (user, 2026-12-23): a LUMI package that other researchers can use

Someone with a LUMI project takes the package from GitHub and runs peclet with very easy instructions. Source in one folder `lumi/` of the
suite; every release publishes package and image under the same version. Published after package D, not before the January upgrade.

| Part | What it does |
|---|---|
| `setup <project>` | checks project and space, fetches the ready image of this version. For most users |
| `build [version or main]` | builds the newest or a chosen version on LUMI from source, as a batch job, with the settings we measured to be fastest |
| `submit <script or check> [--nodes N --time T --use image/build]` | same command for both; sets partition, GPUs, cores and MPI; shows the maximum GPU-hours before submitting |
| `check` | known answers on 1 and 8 GCDs: PASS or FAIL; prints the step time next to our reference, so a slow installation is noticed |
| examples, one page of instructions | packed bed, packing, fluidized bed, restart of a long run; number of GPUs to choose, common errors, how to cite |

**The container may not limit performance** (user): G11 decides. The build recipe is public and supported, not only for developers.
`build` starts from `tools/hpc/install_lumi.sh`: in `/tmp`, kept as one packed file, so no Python files on the shared file systems.

## 2. Facts that shape the plan

1. **Benchmark:** `scaling_bench.py` in `peclet-examples/benchmarks/release-1.1.0-scaling`, with the bed file `bed_phi0.45_r18_s0.npz` (fact 6).
   Not `profile_mpi_flow.py`: it fixes the multigrid depth at 4, which cost 81 times more per step at 8 H100s (179 s against 2.2 s).
2. **The H100 record has 3 + 10 steps.** Its check on the mean velocity only holds between runs with the same number of steps.
3. **GPU-aware MPI is off unless asked for:** the detection knows only OpenMPI. The scripts set `PECLET_CORE_GPU_AWARE_MPI=1`.
4. **A reference must state its transport.** On Snellius the 2x2 layout is slow with device buffers ([SNELLIUS.md](SNELLIUS.md), rows G1
   and G5): 2,559 against 112 ms per step with host staging on 4 A100s, same result.
5. **The largest grid in our scaling records is 1.81 Gcells, below 2^31 = 2.15 Gcells.** 64 GCDs is the first rung above it (G9).
6. **Memory, measured 2026-12-22** on an RTX 5080 (release 1.5.0, `scaling_bench.py`, 1 rank, bed at 96^3 to 192^3, peak from NVML),
   extrapolated to larger grids; a GCD has 64 GiB:

   | Cells per GPU | release 1.5.0 | with the change (prototype) |
   |---|---|---|
   | 320^3 | 49 to 52 GiB | 27 GiB |
   | 352^3 | 65 to 69 GiB | 36 GiB |
   | 384^3 | 84 to 89 GiB | 46 GiB |

   Half of the memory (840 of 1,682 bytes per cell at 160^3) is the cut-cell overlay of the momentum equation, allocated for every cell
   (`maxCut = nx*ny*nz`, `flow_ibm_core.hpp`), also without solids. The bed uses 13 % of it at 192^3. Since `flow` b1443ea it holds the
   number of cut cells plus 10 %, and grows when a solid moves. Bed on the RTX 5080: 6,446 to 3,542 MiB at 160^3, 10,754 to 5,714 MiB at
   192^3. Fields bit for bit the same on 1 to 8 ranks, host and CUDA, with moving solids and load balancing. Measured on LUMI on 30 December:
   46.2 GiB at 384^3 with `main` 50cdc02, 51.0 GiB at 320^3 with 1.5.0, both as extrapolated. Not tested:
   the coupled CFD-DEM drivers (before package G: one coupled case against the previous `flow`, 6e0aa07).
   The bed file is not under version control: sha256 `4a230704462ec7b4...`, copies in `peclet-examples/benchmarks/momentum-solver/`.
7. `main` is compiled for HIP only on a version tag or by a manual run of `Containers`.
8. The DEM has CUDA-only fast paths for one GPU. HIP takes the general path, about 3,300 kernel launches per step at 25k particles
   (11 ms on NVIDIA); its cost on AMD is unknown.

## 3. What the January upgrade changes [LUMI]

After it: system ROCm 7.2.4 with matching driver, default programming environment 26.03, cray-mpich 9.1.0, GCC 14 only, SUSE 15 SP7,
newer Slurm. Removed: programming environments 23.09 and 24.03, GCC 12 and 13, the old containers in `/appl/local/containers`.

| Stack | ROCm | Extra setting |
|---|---|---|
| `LUMI/26.03` | 7.0.3 (installed by LUMI) | none |
| `LUMI/26.04` | 7.2.4 (system) | `HSA_ENABLE_IPC_MODE_LEGACY=1` for GPU codes with MPI |

Before 11 January: 25.03 or 25.09 is LUMI's advice; the preview containers `ccpe/26.03-noRocm-SP7-LUMI` and
`ccpe/26.03-rocm-7.2.4-SP7-LUMI` give the new environment.

## 4. Scripts and image (repaired 2026-12-22, `05c1a28`, `3639e19`)

| File | Now |
|---|---|
| `containers/hip.def` | AI Factory `mpich` layer (pinned tag): ROCm 7.2.4 on `main`, ROCm 6.4.4 for the image of 31 December; MPI with GPU and Slingshot support inside the image; `amr` added |
| `containers/lumi-run.sh` | Mode `container` (default) uses the image's MPICH; mode `cray` the host's, with its direct GPU copies switched off |
| `containers/submit/lumi.slurm` | GPU and core binding, check that the ranks form one MPI job, device buffers on and printed, any script; header has the `scaling_bench.py` command |
| `tools/hpc/install_lumi.sh` | Stack as a parameter (default `LUMI/26.03`; `LUMI/25.09` for January; 25.03 needs `LUMI_ROCM`), build in `/tmp`, three files kept on `/project` |
| `docs/LUMI.md`, `docs/containers.md`, `containers/README.md`, `docs/RELEASE.md` section 8 | Billing, partitions, stacks; results of 30 December; container instructions, warning about `1.5.0-gfx90a` |

Checked on the workstation: all nine modules of current `main` compile and link for gfx90a on ROCm 7.2.4; launcher and the head of the install
script with stand-ins for the LUMI modules. Settled on LUMI on 30 December:
the Cray link flags for `hipcc` work; `mpi4py` needs the GTL library loaded at Python's start, and `LD_LIBRARY_PATH` must name the Cray MPICH of the
build (both now in `install_lumi.sh`). **Open:** the image on ROCm 7.2.4 with the Cray MPICH of the
upgraded system.

LUMI AI Factory images: Ubuntu 24.04, ROCm 7.2.4, their own MPICH 5.0.2 and network library, built in layers (rocm, libfabric, mpich,
then PyTorch). They lie on LUMI under `/appl/local/laifs/containers/` and, all layers, on Docker Hub (`lumiaifactory/lumi-multitorch`). Whether the HSA setting matters with their MPICH is unknown.

## 5. Gates (written before any run; a miss is recorded as a miss)

| Gate | Pass criterion | Result |
|---|---|---|
| G0 HIP compile of the chosen version on ROCm 7 | all modules link; import works | links: PASS 22 Dec, on the workstation and as a full image in GitHub run 51085178685 (not published); import needs LUMI |
| G1 Install, each route | `execution_space` = HIP, `has_mpi` true, log shows device buffers when asked for | source build 1.5.0 on 25.09: **PASS** 30 Dec. Image `1.5.0-gfx90a`: **MISS**, modules do not load; `1.5.0-rocm6.4-gfx90a`: **PASS** 31 Dec |
| G2 Small sphere array, 1 and 8 GCDs | identical printed permeability (as in the Snellius smoke test); DEM particle count unchanged | source build 1.5.0: **PASS** 30 Dec, k = 5.845422163491 on 1 and 8 GCDs, device buffers and host staging; 4,096 spheres kept (test without gravity). Image `1.5.0-rocm6.4-gfx90a`: **PASS** 31 Dec, also on 16 GCDs, with strict solver tolerances (limit 1e-10, set 31 Dec after a miss of 3.0e-8 on 16 ranks with the loose ones; [LUMI.md](LUMI.md) section 5) |
| G3 Bed of 1,043 spheres, 384^3 | mean velocity within 1e-10 relative of the reference of the same version and step count, for all rank counts; steady k/R^2 = 0.01712242 | **PASS** 30 Dec, 1.5.0 on 2, 4, 8 GCDs and `main` 50cdc02 on 1, 2, 4, 8: 2e-15 from the CPU run of the same `flow`; steady value reproduced (1.5.0, 8 GCDs) |
| G4 Memory, 384^3 on one GCD | peak at most 58 GB of 64 GB; else 320^3 for all runs | 1.5.0: MISS (90 GB or more, extrapolated). `main` 50cdc02: **PASS** 30 Dec, 46.2 GiB = 49.6 GB |
| G5 Step time, one GCD, bed | at most 5.5 s (expected 3.7 s; H100 1.84 s with release 1.1.0). Above it: tune before scaling | **PASS** 30 Dec, 3.56 s with `main` 50cdc02 |
| G6 Zick and Homsy case; same smoke test in the container | gallery reference reproduced to its stated tolerance; container result equal to the source build | Zick and Homsy: **PASS** 30 Dec, nine values, both versions. Container: **PASS** 31 Dec |
| G7 Halo benchmark, all layouts of 2, 4, 8 GCDs and 2 nodes | no layout slower than 2 times host staging; otherwise host staging for that case, stated in every table | open |
| G8 Weak scaling up to 4 nodes (32 GCDs) | weak efficiency at least 50 % (Snellius: 64 % bed, 73 % Taylor-Green); pressure iterations 29.7 +/- 1, at most 33 | open. `main` 50cdc02 already needs 28.6 on one node, 0.1 below this band, which was set for 1.5.0: set the band for the chosen version before the series |
| G9 First rung above 2^31 cells (8 nodes, 64 GCDs) | G3 velocity check and G8 iterations hold | open |
| G10 Before 256 nodes | G3 check holds at 128 nodes; budget left for both runs and one repeat; the user's go | open |
| G11 Image against source build, same version, bed and Taylor-Green, 1 GCD, 1 node, 4 nodes, 3 repetitions | image at most 3 % slower per step, at every size. Otherwise: find the cause (MPI, ROCm, compiler flags), try the host's MPI in the image; if it stays slower, `build` becomes the advised route for large runs and the instructions give the difference | bed on 1 and 2 nodes: **MISS** 31 Dec, 12 % and 34 % slower with the image's own MPICH; within 1 % with Cray MPICH and direct GPU copies, but that is not reliable; one GCD: earlier build of the image, 2 % faster. Taylor-Green and 4 nodes: open |
| G12 Package, tried by someone who does not know peclet, with their own project | `check` passes within 30 minutes of own time, using the instructions page only | open |

Between AMD and other hardware, compare with tolerances, never bit for bit.
Every run records iterations, mean velocity, transport, module versions and GPU-h used.
Reference to beat: the current H100 record is release 1.1.0. A fair comparison needs the same version on both machines (section 6).

## 6. Choices and open questions

- Source build on `LUMI/26.03` (ROCm 7.0.3, no workaround) rather than 26.04; the image on ROCm 7.2.4 from the AI Factory layer rather
  than our own base with injected Cray MPICH. Package B tests both.
- Package A uses release 1.5.0, the last version published for HIP. Decided 30 December: the scaling benchmarks on LUMI and
  Snellius use one version, the next family release (or a later one if it brings more), and the H100 series is repeated with it.
- Unknown: which container ROCm versions the 7.2.4 driver supports; the ROCm of `LUMI/25.03` and the driver before the upgrade; whether
  the 2x2 slowdown of Snellius occurs with Cray MPICH or MPICH 5.

## 7. Sources

[January 2027 update](https://lumi-supercomputer.github.io/LUMI-training-materials/User-Updates/Update-202701/) ·
[AI agent guide](https://docs.lumi-supercomputer.eu/development/ai-tools/ai-agent-guide/) ·
[partitions](https://docs.lumi-supercomputer.eu/runjobs/scheduled-jobs/partitions/) ·
[binding](https://docs.lumi-supercomputer.eu/runjobs/scheduled-jobs/distribution-binding/) ·
[AI Factory images](https://docs.lumi-supercomputer.eu/laif/software/ai-environment/). Read the agent guide before any login.
Related: [DECOMPOSITION_AND_MULTIGRID.md](DECOMPOSITION_AND_MULTIGRID.md), [SCALING_ISSUES.md](SCALING_ISSUES.md).
