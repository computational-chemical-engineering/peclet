# Running peclet on LUMI (CSC / EuroHPC) — UNTESTED

> **Status: no peclet build has ever RUN on LUMI or on any AMD GPU.** The HIP container images build
> in CI and are published since 0.7.0. This page is the recipe we intend to validate; it follows the
> LUMI documentation as read on 2026-12-22, not a run. Treat versions and paths as hypotheses until
> §5 is filled in.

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

To check on the first day: that Python's `mpi4py` starts with GPU support on. It calls `MPI_Init` before a
peclet module brings in the GTL library; if it aborts, preload `libmpi_gtl_hsa.so` as `lumi-run.sh` does.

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
| `cray` (with `STACK=LUMI/<yy.mm>`) | host Cray-MPICH injected over the image's `libmpi.so.12` | images up to 1.5.0 (ROCm 6.2.4, Ubuntu MPICH without Slingshot support) |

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

Until then, release notes say: *LUMI/HIP — recipe and container image provided, untested on AMD hardware.*
