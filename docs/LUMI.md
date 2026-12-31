# Running peclet on LUMI (CSC / EuroHPC)

> **Status, 31 December 2026, evening. WARNING: Cray MPICH 9.0.1 with its direct GPU copies (the default) can crash or give wrong results
> on several GPUs of a node**, in the container and in a build from source (§3). Use the container with its own MPI, which is now the default of
> `containers/lumi-run.sh` and `lumi.slurm`; copies of these scripts from before this change must be replaced. Runs on one GPU are not affected.
>
> Release 1.5.0 runs on LUMI-G from source and from the container `peclet-hip:1.5.0-rocm6.4-gfx90a`, on one and two nodes. Not tested: more than two
> nodes, particles under gravity, the software after the January 2027 upgrade. **Do not use the image `1.5.0-gfx90a`:** its flow, dem, voro
> and pnm modules cannot be loaded.

## Coordinates

| | |
|---|---|
| host | `lumi.csc.fi` |
| account | `project_46XXXXXXX` (every `#SBATCH --account`) |
| `/project/<account>` | 50 GB and 100k files (more on request): images, archives, logs |
| `/scratch/<account>` | 50 TB: runs. **No LUMI file system is backed up.** Home is 20 GB |
| GPU partitions | MI250X, **8 GCDs per node** (one MI250X module = 2 GCDs), one MPI rank per GCD. `standard-g`: whole nodes, 2 days, 1024 nodes. `small-g`: 3 days, 4 nodes. `dev-g`: 2 h on up to 8 nodes, 30 min on up to 32, one running job |
| CPU partitions | `standard` / `small` — 2× AMD EPYC 7763, 128 cores per node |

**Billing.** The unit is the GPU-hour of one MI250X module, that is two GCDs. `standard-g` bills the whole
node: 4 GPU-hours per node-hour. `small-g` and `dev-g` bill 0.5 GPU-hour per GCD-hour, and count a GCD for
every 8 cores or 64 GB of memory if that gives more. Storage: LUMI-P 1×, flash 3×, LUMI-O 0.25× its TB-hours.
([LUMI billing page](https://docs.lumi-supercomputer.eu/runjobs/lumi_env/billing/))

## 1. Software stack: the January 2027 upgrade

LUMI is upgraded in January 2027
([update page](https://lumi-supercomputer.github.io/LUMI-training-materials/User-Updates/Update-202701/)).
The programming environments 23.09 and 24.03 are removed, so `LUMI/24.03` recipes stop working.

| Stack | ROCm module | Note |
|---|---|---|
| `LUMI/25.09` | `rocm/6.4.4` | before the upgrade |
| `LUMI/26.03` | `rocm/7.0.3` | default afterwards |
| `LUMI/26.04` | `rocm/7.2.4` (system) | GPU codes with MPI need `HSA_ENABLE_IPC_MODE_LEGACY=1` |

A ROCm driver supports only a range of user-space ROCm versions, which matters for containers: the image
`1.5.0-rocm6.4-gfx90a` fits the driver before the upgrade. After it an image on ROCm 7.2 is needed (§3).

**GPU-aware MPI must be asked for.** `peclet.core` detects it only for OpenMPI. On LUMI the halo exchange is
staged through the host, without a message, unless `PECLET_CORE_GPU_AWARE_MPI=1` is set; the scripts below set
it. `PECLET_CORE_HALO_VERBOSE=1` prints which path is used. Always state it next to a timing.

## 2. Building from source (`tools/hpc/install_lumi.sh`)

```bash
sbatch --account=project_46XXXXXXX tools/hpc/install_lumi.sh v<family>                        # LUMI/26.03
LUMI_STACK=LUMI/25.09 sbatch --account=project_46XXXXXXX tools/hpc/install_lumi.sh v<family>
```

LUMI asks users
[not to install Python packages directly on its file systems](https://docs.lumi-supercomputer.eu/software/installing/python/).
The script therefore builds under `/tmp` on the node and keeps three files in `/project/<account>/peclet`: the
packed environment, its wheels, and an `.env` file with the modules and variables. A job unpacks it once per node:

```bash
source /project/project_46XXXXXXX/peclet/peclet-v<family>-LUMI-26.03.env
srun --ntasks-per-node=1 --ntasks=$SLURM_NNODES tar -xf $PECLET_TAR -C /tmp
srun ... $PECLET_VENV/bin/python driver.py
```

Differences from Snellius that the script encodes:

- **hipcc, not nvcc**: Kokkos is configured with `-DCMAKE_CXX_COMPILER=hipcc` and
  `-DKokkos_ARCH_AMD_GFX90A=ON`; there is no `Kokkos_ENABLE_*_CONSTEXPR` analogue to remember.
- **MPI is Cray-MPICH**. `hipcc` is not a Cray wrapper, so it gets the MPI and GTL flags through
  `HIPCC_COMPILE_FLAGS_APPEND` / `HIPCC_LINK_FLAGS_APPEND`. Without the GTL library GPU-aware MPI aborts in
  `MPI_Init`. There is no `mpirun`; the launcher is `srun`.
- Under `Kokkos_ENABLE_HIP` every module sets `CXX_VISIBILITY_PRESET default` (the fix of §4). Virtual
  wrapper classes in binding TUs must live in named namespaces.

- **The GTL library must be loaded when Python starts.** `mpi4py` calls `MPI_Init` before a peclet module brings that library
  in, and Cray MPICH then aborts ("GTL library is not linked"). The script puts a `.pth` file in the environment that loads it.
- **`LD_LIBRARY_PATH` must start with `$CRAY_LD_LIBRARY_PATH`**, else the system's older Cray MPICH (8.1.32) is used at
  run time instead of the 9.0.1 of the build. The `.env` file sets it.

The build needs no GPU: `GPU_CHECK=0 LUMI_STACK=LUMI/25.09 sbatch --account=... -p small --gpus-per-node=0 -c 64 --mem=112G
-t 1:00:00 tools/hpc/install_lumi.sh v1.5.0` took 9 minutes, about 10 core-hours.

## 3. Running with the container

```bash
cd /project/project_46XXXXXXX/$USER                       # not in the home directory: the image is 5.4 GB
git clone --depth 1 https://github.com/computational-chemical-engineering/peclet.git && cd peclet
export SINGULARITY_CACHEDIR=/tmp/$USER
singularity pull peclet-hip.sif oras://ghcr.io/computational-chemical-engineering/peclet-hip:1.5.0-rocm6.4-gfx90a
SIF=$PWD/peclet-hip.sif sbatch --account=project_46XXXXXXX containers/submit/lumi.slurm                     # smoke test, one dev-g node
SIF=$PWD/peclet-hip.sif SCRIPT=my_run.py sbatch --account=project_46XXXXXXX containers/submit/lumi.slurm    # your own script
```

[`containers/submit/lumi.slurm`](https://github.com/computational-chemical-engineering/peclet/blob/main/containers/submit/lumi.slurm)
sets one GCD per rank and LUMI's documented GCD-to-core masks, stops when the ranks do not form one MPI job,
and then runs `SCRIPT`. `containers/lumi-run.sh` starts one container per rank and needs no modules. It has two MPI modes:

| `PECLET_LUMI_MPI` | MPI | Bed of §5, 8 / 16 GCDs |
|---|---|---|
| `container` (default, with `srun --mpi=pmi2`) | the MPICH 4.3.2 in the image | 0.79 s / 0.67 s per step |
| `cray` | LUMI's Cray MPICH (its MPICH-compatible build, newest installed version) in place of the image's `libmpi.so.12` | with direct GPU copies 0.70 s / 0.50 s, **but not reliable**; without them (as the script sets it) more than twice as slow on 8 GCDs |

**Why not Cray MPICH** (31 December 2026, version 9.0.1, runs of 3 steps on 8 GCDs of one node, bed of spheres):

| Variant | 512³ cells, normal nodes | 384³ cells, normal node | 384³ cells, node nid005019 |
|---|---|---|---|
| Cray MPICH, default, container | 8 of 8 crashed | 8 of 8 right | 10 of 11 wrong |
| Cray MPICH, default, source build | 7 of 8 crashed | | |
| Cray MPICH, `MPICH_GPU_IPC_CACHE_MAX_SIZE=1000` | 8 of 8 right | 10 of 10 right | 2 of 5 wrong |
| MPICH of the image | 12 of 12 right | 10 of 10 right | 5 of 5 right |

- A crash is a "Memory access fault by GPU" in the first steps. A wrong run ends normally: its mean velocity is off by anything from the tenth digit to 1 %, and the pressure
  iterations of a step jump from 22 to 0 or 500. "Right" means the same mean velocity in all 13 digits.
- On nid005019 each GPU alone gives the right result (24 of 24), so the calculation is not at fault but the exchange between GPUs.
- The cause is not known. A larger store for handles of GPU memory of other processes (default 50) helps, so the replacement of handles is
  probably a part of it. `MPICH_GPU_NO_ASYNC_COPY=1` is no cure either (3 of 3 runs with 640³ cells wrong on nid005019).
- With `MPICH_GPU_IPC_ENABLED=0` the 3 runs made are right, at 2.4 times the step time (384³) with the direct copies. A build from source needs this setting;
  `tools/hpc/install_lumi.sh` writes it into the `.env` file.
- The results in §5 with Cray MPICH stand: they agree in all digits with each other, and with the CPU where that was run.

The MPICH in the image is slow for small messages between GPUs: 13 to 15 µs for up to 64 kB on one node, against 0.4 to 0.8 µs (up to 512 bytes) with Cray
MPICH.

**This image is release 1.5.0 and has the known faults of that release:** in `dem`, deep beds under gravity are compressed too much; in `flow`,
an axis of 1 or 2 periodic cells gives wrong results on one process.

**What changes after the January 2027 upgrade.** Only the base image: the `From:` line of `containers/hip.def` (both lines are given
there). ROCm 7.2.4 fits the new driver. To be tested then: the new Cray MPICH with that image (its GPU transport library must have
the same major ROCm version), and whether `HSA_ENABLE_IPC_MODE_LEGACY=1` is needed.

**The image `1.5.0-gfx90a` does not work** (tested 30 December 2026). Its flow, dem, voro and pnm modules lack vtable symbols, so
they cannot be imported on any machine; the image build did not notice, because it never loaded them. LUMI's Cray MPICH 9.0.1, `libcxi`
and `libfabric` also need glibc 2.38 and that image has 2.35. `containers/hip.def` now runs `tools/release/check_modules_load.py`,
which fails the build in such a case. Older images have not been checked.

**Scaling numbers** come from `scaling_bench.py` in `peclet-examples/benchmarks/release-1.1.0-scaling`, the driver
of the published Snellius record; the header of `lumi.slurm` has the command. `benchmarks/profile_mpi_flow.py` is a
quick test of the communication cost. It fixes the multigrid depth at 4, which cost 81 times more per step than
the full depth at 384³ cells per GPU on 8 H100s.

## 4. The former blocker: HIP link error in the nanobind modules (FIXED 2026-09-04)

Every HIP container build from 0.3.0 to 0.6.0 died linking `_flow`/`_voro` with

```
ld.lld: error: undefined hidden symbol: vtable for Kokkos::Impl::SharedAllocationRecord<Kokkos::HIPSpace, Kokkos::Impl::ViewValueFunctor<Kokkos::Device<Kokkos::HIP, Kokkos::HIPSpace>, double>>
ld.lld: error: undefined hidden symbol: vtable for std::_Sp_counted_ptr_inplace<peclet::core::halo::GridHaloTopology<3>, ...>
>>> the vtable symbol may be undefined because the class is missing its key function
```

**Update 2026-09-04:** overriding nanobind's visibility preset to `default` on the HIP path (now in
every module's CMakeLists under `if(Kokkos_ENABLE_HIP)`) makes flow, dem and voro link and install in
the container build (CI run 33868865327). The same error class then surfaced for core's `amr`
module and then voro, whose virtual wrapper classes sat in anonymous namespaces (moved to named
ones). Run 33874788583 then built `peclet-hip.sif` with the family except `amr`, and images are
published since 0.7.0. The on-hardware validation of §5 is what remains.

Original diagnosis: nanobind marks the module target `CXX_VISIBILITY_PRESET hidden`; under hipcc the host-side objects
reference these template vtables as hidden while no object defines them. The same link happens in a
source build, so this blocks the pip route too. Experiments are ordered in
[RELEASE.md §8](RELEASE.md#8-phase-g-lumi-package).

## 5. What "validated on LUMI" will mean

1. `install_lumi.sh` completes; `peclet.flow` reports `HIP`, `has_mpi True`, and device MPI buffers.
2. The smoke test: the periodic-sphere permeability prints the same digits at 1 and 8 ranks; dem `step_mpi`
   conserves the particle count; the 1-rank number agrees with the Snellius/CUDA number to the float tolerance.
3. One gallery page (`zick-homsy`) reproduced.
4. The same smoke test through a published `peclet-hip` image.

**Result, 30 December 2026**, release 1.5.0 from source, `LUMI/25.09`, ROCm 6.4.4, Cray MPICH 9.0.1, one `dev-g` node:

| Test | 1 GCD | 8 GCDs, device buffers | 8 GCDs, host staging |
|---|---|---|---|
| Point 1: all modules load, `HIP`, MPI | pass | pass | |
| Permeability, 32³ sphere array (reference 5.845422163491) | 5.845422163491 | 5.845422163491 | 5.845422163491 |
| 4,096 colliding spheres, no gravity, 1,000 steps | none lost | none lost | |

The permeability differs from the reference by 1.8e-14 relative. Points 1 to 3 are met (3: see below); 4 failed for the image `1.5.0-gfx90a` and is met by `1.5.0-rocm6.4-gfx90a`. These
cases are far too small for timings.

**Packed bed, 30 December 2026.** 1,043 spheres, 384³ = 56.6 million cells, periodic, 3 + 10 time steps with `scaling_bench.py`, device MPI
buffers, one `dev-g` node, `LUMI/25.09`. Two versions: release 1.5.0 (flow 1.4.0) and `main` at suite commit `50cdc02` (flow `e55310d`),
both built from source. Median time of 10 steps, one run each:

| GCDs | 1.5.0: time per step | 1.5.0: memory per GCD | `main` 50cdc02: time per step | `main` 50cdc02: memory per GCD |
|---|---|---|---|---|
| 1 | does not fit | | 3.56 s | 46.2 GiB |
| 2 | 2.05 s | 44.4 GiB | 2.04 s | 23.7 GiB |
| 4 | 1.11 s | 22.7 GiB | 1.10 s | 12.4 GiB |
| 8 | 0.71 s | 11.6 GiB | 0.66 s | 6.5 GiB |

- With 1.5.0 the largest bed run on one GCD was 320³ cells: 2.20 s per step, 51.0 GiB.
- **Mean velocity after 13 steps:** 1.638890208586e-4 with 1.5.0, 1.638890190535e-4 with `main`. Within each version the value is the same on every
  number of GCDs and in a CPU run with 8 ranks, to 2e-15 relative. The two versions differ by 1.1e-8 relative, on the CPU as on
  LUMI, so this comes from the code and not from the machine. Pressure iterations per step: 29.7 with 1.5.0, 28.6 with `main`.
- **Steady state,** 1.5.0 on 8 GCDs: k/R² = 0.01712242 after 40 steps, as in the published record.
- The published H100 step times (1.84 s on one GPU, 0.57 s on eight) are of release 1.1.0. The versions differ, so these numbers do not give the
  speed of a GCD relative to an H100; that needs the same version on both machines.
- **Zick and Homsy sphere arrays** (gallery page `zick-homsy`), one GCD: all nine printed drag factors reproduced to their three decimals,
  with both versions.
- A first steady-state run was cancelled after 6 minutes: its stopping tolerance had been set to 1e-8 instead of the 1e-5 of the record. A first attempt
  on 2 and 4 GCDs did not start, because of a wrong CPU mask in the job script. Both were repeated.

**Container against source build, 31 December 2026.** The published file `1.5.0-rocm6.4-gfx90a` (mode `cray`) and the source build of
release 1.5.0, in one job on two `dev-g` nodes. Same bed, 384³, median of three runs each:

| GCDs | Container | Source build |
|---|---|---|
| 8 (one node) | 0.699 s per step | 0.701 s per step |
| 16 (two nodes) | 0.502 s per step | 0.502 s per step |

- The mean velocity is 1.638890208586e-4 in all twelve runs.
- The other tests in the container pass: all modules load and use the GPU on 1, 8 and 16 GCDs; 4,096 spheres kept on 1 and 8; the nine drag factors of
  `zick-homsy`.
- **Permeability of the 32³ sphere array with strict solver tolerances** (momentum 1e-12, pressure 1e-13): 5.845422163083 on 1 and 8 GCDs,
  5.845422163072 on 16; the CPU gives 5.845422163072, so the largest difference is 1.9e-12. With the loose settings of the first test (80
  momentum sweeps) 16 ranks differed by 3.0e-8 from 1 and 8, on the CPU as on LUMI. That is where the momentum solver stops, not an error, but a
  test that compares rank counts needs strict tolerances.
