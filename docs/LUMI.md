# Running peclet on LUMI (CSC / EuroHPC)

> **Status, 30 December 2026.** Release 1.5.0 built from source on `LUMI/25.09` runs on LUMI-G: small flow and particle
> tests pass on 1 and 8 GCDs of one node, and a packed bed of 57 million cells gives the published velocity and permeability (§5).
> Not tested: more than one node, particles under gravity, the software after the January 2027
> upgrade. **Do not use the `peclet-hip` image of release 1.5.0:** its flow, dem, voro and pnm modules cannot be loaded
> (§3).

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

A ROCm driver supports only a range of user-space ROCm versions, which matters for containers: an image on
ROCm 7.2.4 fits the driver after the upgrade, one on ROCm 6.2.4 (peclet images up to 1.5.0) the one before it.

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
sbatch --account=project_46XXXXXXX containers/submit/lumi.slurm      # smoke test, one dev-g node
```

[`containers/submit/lumi.slurm`](https://github.com/computational-chemical-engineering/peclet/blob/main/containers/submit/lumi.slurm)
sets one GCD per rank and LUMI's documented GCD-to-core masks, stops when the ranks do not form one MPI job,
and then runs `SCRIPT`. `containers/lumi-run.sh` starts one container per rank. It has two MPI modes:

| `PECLET_LUMI_MPI` | MPI | For |
|---|---|---|
| `container` (default) | MPICH 5 with HIP support and the Slingshot library, inside the image | images built from the present `containers/hip.def` (ROCm 7.2.4, based on the LUMI AI Factory `mpich` layer) |
| `cray` (with `STACK=LUMI/<yy.mm>`) | host Cray-MPICH injected over the image's `libmpi.so.12` | no published image: see below |

**The 1.5.0 image does not work on LUMI** (tested 30 December 2026). Its flow, dem, voro and pnm modules lack vtable symbols, so
they cannot be imported on any machine; the image build did not notice, because it never loaded them. The published 1.5.0 source
built with ROCm 6.4.4 has no such fault. In addition LUMI's Cray MPICH 9.0.1, `libcxi` and `libfabric` need glibc 2.38 and the image has
2.35. `containers/hip.def` now runs `tools/release/check_modules_load.py`, which fails the build in such a case. Older
images have not been checked.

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
[RELEASE.md §8](RELEASE.md#8-phase-g-lumi-package-untested).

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

The permeability differs from the reference by 1.8e-14 relative. Points 1 to 3 are met (3: see below); 4 failed for the 1.5.0 image (§3). These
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
