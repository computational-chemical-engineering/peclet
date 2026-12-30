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
apptainer pull oras://ghcr.io/computational-chemical-engineering/peclet-hip:gfx90a  # LUMI MI250X: 1.5.0 does not work, see docs/LUMI.md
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
srun --mpi=pmi2 -n8 --gpus-per-node=8 containers/lumi-run.sh peclet-hip.sif your_script.py
```

## LUMI (the `hip.def` MPI model)

`hip.def` starts from the `mpich` layer of the LUMI AI Factory images: Ubuntu 24.04, ROCm 7.2.4, libfabric with
the Slingshot `cxi` provider, and MPICH 5 with HIP support. MPI therefore comes from inside the image, and
[`lumi-run.sh`](lumi-run.sh) only binds the GPU and the project file systems. [`submit/lumi.slurm`](submit/lumi.slurm)
adds the GPU and core binding and checks that the ranks form one MPI job.

Images up to 1.5.0 are different: ROCm 6.2.4 and Ubuntu's MPICH 4.0, which cannot use Slingshot. For those the
host Cray-MPICH is injected over the image's `libmpi.so.12` (the MPICH ABI):

```bash
module load LUMI/25.09 partition/G rocm
module swap cray-mpich cray-mpich-abi                 # the variant that provides libmpi.so.12
PECLET_LUMI_MPI=cray srun -n8 --gpus-per-node=8 containers/lumi-run.sh peclet-hip.sif my_run.py
```

Notes / gotchas:
- **ROCm version.** A ROCm driver supports only a range of container ROCm versions. 7.2.4 fits LUMI after its
  January 2027 upgrade, 6.2.4 before it. For another version change the `From:` line of `hip.def`.
- **GPU-aware MPI** must be asked for on LUMI (`PECLET_CORE_GPU_AWARE_MPI=1`, set by the image and by
  `lumi-run.sh`); `peclet.core` detects it only for OpenMPI. `0` stages the halo through the host.
- **GTL (mode `cray`).** The GPU transport library is built against the host ROCm. `lumi-run.sh` preloads it,
  because `mpi4py` starts MPI before a peclet module could bring it in. With the ROCm 7.2 of `LUMI/26.04` it also
  needs `HSA_ENABLE_IPC_MODE_LEGACY=1` (set by `lumi.slurm`).
- **Not usable off LUMI.** The MPI in the image has only the Slingshot network provider: elsewhere `MPI_Init` fails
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
The CPU and CUDA images are exercised on Snellius; the HIP image links and installs the whole family
but has not yet run on AMD hardware — see `../docs/LUMI.md`. Assumptions are
noted in `../docs/DEPLOYMENT.md`.
