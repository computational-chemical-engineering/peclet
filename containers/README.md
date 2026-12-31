# Containers

Apptainer (Singularity) definition files that bake the toolchain + a bootstrapped Kokkos/ArborX prefix
and pip-install the full `peclet.*` family (flow, pnm, dem, voro, coupling, core, geom, morton; amr in the CPU and HIP images). Apptainer is the de-facto
container runtime on HPC (both **Snellius** and **LUMI** use it; Docker is not permitted on the compute
nodes).

| File | Backend | Target | Published image |
|------|---------|--------|-----------------|
| `cpu.def` | Kokkos OpenMP + Serial | laptops, CI, CPU HPC partitions | `peclet-cpu` |
| `cuda.def` | Kokkos CUDA | **Snellius** (A100 `sm_80`; H100 `sm_90`) | `peclet-cuda:*-sm80` / `:*-sm90` |
| `hip.def` | Kokkos HIP | **LUMI-G** (MI250X `gfx90a`) | `peclet-hip:*-gfx90a` |

## Pre-built images (GHCR)

The [`.github/workflows/containers.yml`](../.github/workflows/containers.yml) workflow builds these on
version tags and publishes them to the GitHub Container Registry. Pull on a login node without building:

```bash
apptainer pull oras://ghcr.io/computational-chemical-engineering/peclet-cpu:latest
apptainer pull oras://ghcr.io/computational-chemical-engineering/peclet-cuda:sm80   # Snellius A100
apptainer pull oras://ghcr.io/computational-chemical-engineering/peclet-hip:gfx90a  # LUMI MI250X, see docs/LUMI.md
```

Or build them yourself from the `.def` files below.

## Build

Run from the **suite root** so the `%files . /opt/peclet` section copies the full source tree
(check out submodules first):

```bash
git submodule update --init --recursive
apptainer build peclet-cpu.sif  containers/cpu.def
# GPU images compile device code for a chosen arch (no GPU needed at build time):
KOKKOS_ARCH=AMPERE80 CUDA_ARCH=80 apptainer build peclet-cuda.sif containers/cuda.def   # A100
apptainer build peclet-hip.sif  containers/hip.def
```

The GPU images are large and slow to build (they compile Kokkos for the device arch); build them on a
build node, or pull/convert a prebuilt image. The arch is read from the build environment — see the
header comment in each `.def`.

## Run

```bash
# CPU, single process:
apptainer exec peclet-cpu.sif python3 -c "import peclet.flow, peclet.dem, peclet.morton"

# CPU, 4 MPI ranks (host mpirun launches one container per rank):
mpirun -np 4 apptainer exec peclet-cpu.sif python3 your_distributed_script.py

# NVIDIA GPU (Snellius) — --nv binds the host driver:
srun apptainer exec --nv peclet-cuda.sif python3 your_script.py

# AMD GPU (LUMI) — one container per rank, see below:
srun -n8 --gpus-per-node=8 containers/lumi-run.sh peclet-hip.sif your_script.py
```

## LUMI (the `hip.def` MPI model)

`hip.def` starts from the `mpich` layer of the LUMI AI Factory images: Ubuntu 24.04, ROCm, libfabric with the Slingshot
`cxi` provider, and MPICH with HIP support. [`lumi-run.sh`](lumi-run.sh) starts one container per rank, binds the project
file systems and chooses the MPI; [`submit/lumi.slurm`](submit/lumi.slurm) adds the GPU and core binding and checks that the
ranks form one MPI job. No modules are needed.

| `PECLET_LUMI_MPI` | MPI | Start with |
|---|---|---|
| `container` (default) | the MPICH in the image: right in all tests, 12 % slower on one node and 34 % on two than `cray` with direct GPU copies | `srun --mpi=pmi2` |
| `cray` | LUMI's Cray MPICH, in its MPICH-compatible build, in place of the image's `libmpi.so.12`. **Its direct GPU copies crashed or gave wrong results** ([docs/LUMI.md](../docs/LUMI.md) section 3), so the script switches them off, which makes it the slower one | `srun` |

Notes / gotchas:
- **Do not use `1.5.0-gfx90a`.** Its flow, dem, voro and pnm modules cannot be loaded. `1.5.0-rocm6.4-gfx90a` replaces it.
- **ROCm version.** A ROCm driver supports only a range of container ROCm versions. 6.4.4 fits LUMI before its January 2027
  upgrade, 7.2.4 after it. Only the `From:` line of `hip.def` depends on this; both lines are given there.
- **`mpi4py` is compiled for MPI 4.0**, because Cray MPICH 9.0.1 has no MPI 4.1 functions.
- **GPU-aware MPI** must be asked for on LUMI (`PECLET_CORE_GPU_AWARE_MPI=1`, set by the image and by
  `lumi-run.sh`); `peclet.core` detects it only for OpenMPI. `0` stages the halo through the host.
- **GTL (mode `cray`).** The GPU transport library of Cray MPICH needs the same major ROCm version as the image.
  `lumi-run.sh` preloads it, because `mpi4py` starts MPI before a peclet module could bring it in. With ROCm 7.2 it
  also needs `HSA_ENABLE_IPC_MODE_LEGACY=1`, says LUMI; to be tested after the upgrade.
- **Not usable off LUMI.** The MPICH in the image has only the Slingshot network provider: elsewhere `MPI_Init` fails
  with "getinfo failed", and importing a GPU module without an AMD GPU aborts. Both are expected.
- **Bind list.** `PECLET_LUMI_BIND` replaces the list of bound host paths.

## Snellius / other HPC notes

- **MPI ABI.** Same hybrid model: `srun`/`mpirun` on the host, MPI inside the container. `cpu.def` and
  `cuda.def` ship OpenMPI; if your Snellius MPI module is OpenMPI this composes directly, otherwise bind
  the host MPI or rebuild against the matching ABI.
- **GPU-aware MPI (Snellius).** Use the CUDA-aware OpenMPI module + `--nv`. The codes host-stage the
  halo by default and opt into GPU-aware MPI explicitly — see `core/docs/cuda-aware-mpi.md`.
- **Arch.** `cuda.def` defaults to A100 (`sm_80`); pass `KOKKOS_ARCH=HOPPER90 CUDA_ARCH=90` for H100.
  `hip.def` targets MI250X (`gfx90a`).

All three `.def` files are built by the umbrella `Containers` workflow on every family tag (and on a
manual dispatch) and pushed to GHCR under the moving tags above plus a pinned `X.Y.Z` tag per release.
The CPU and CUDA images are exercised on Snellius, the HIP image `1.5.0-rocm6.4-gfx90a` on LUMI (`../docs/LUMI.md`). Assumptions are
noted in `../docs/DEPLOYMENT.md`.
