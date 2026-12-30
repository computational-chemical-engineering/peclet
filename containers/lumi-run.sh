#!/usr/bin/env bash
# Per-rank launcher for the peclet HIP container on LUMI-G. Launch it WITH srun, one container per rank:
#
#   srun --mpi=pmi2 -n8 --gpus-per-node=8 containers/lumi-run.sh peclet-hip.sif my_run.py [args...]
#
# PECLET_LUMI_MPI selects where MPI comes from (UNTESTED on LUMI, docs/LUMI.md):
#   container (default)  the MPICH + libfabric/cxi inside the image (images built after 1.5.0).
#   cray                 the host Cray-MPICH, injected over the image's libmpi.so.12 (MPICH ABI). Needed
#                        for images up to 1.5.0, whose own MPICH cannot use the Slingshot network. First:
#                          module load LUMI/<yy.mm> partition/G rocm
#                          module swap cray-mpich cray-mpich-abi     # provides libmpi.so.12
#
# PECLET_LUMI_BIND  replaces the list of bound host paths.
# PECLET_CORE_GPU_AWARE_MPI=0  stages the halo exchange through the host (default 1: device buffers).
set -euo pipefail

SIF="${1:?usage: lumi-run.sh <image.sif> <python-script> [args...]}"; shift
MODE="${PECLET_LUMI_MPI:-container}"
RUN="$(command -v apptainer || command -v singularity)" || { echo "lumi-run.sh: no apptainer/singularity" >&2; exit 1; }

# peclet.core detects GPU-aware MPI only for OpenMPI; without this the halo is host-staged silently.
export PECLET_CORE_GPU_AWARE_MPI="${PECLET_CORE_GPU_AWARE_MPI:-1}"

# The job's file systems (LUMI needs full project paths; binding /scratch alone does not work).
BIND="/var/spool/slurmd"
for d in "/scratch/${SLURM_JOB_ACCOUNT:-}" "/project/${SLURM_JOB_ACCOUNT:-}" "/flash/${SLURM_JOB_ACCOUNT:-}"; do
  if [[ -n "${SLURM_JOB_ACCOUNT:-}" && -d "$d" ]]; then BIND+=",$d"; fi
done

ROCM=()
case "$MODE" in
  container) ;;
  cray)
    LIBMPI=""; GTL=""
    IFS=: read -ra dirs <<< "${CRAY_LD_LIBRARY_PATH:-}"
    for d in "${dirs[@]}"; do
      if [[ -z "$LIBMPI" && -e "$d/libmpi.so.12" ]]; then LIBMPI="$d/libmpi.so.12"; fi
      if [[ -z "$GTL" && -e "$d/libmpi_gtl_hsa.so" ]]; then GTL="$d/libmpi_gtl_hsa.so"; fi
    done
    if [[ -z "$GTL" ]]; then
      for f in "${CRAY_MPICH_ROOTDIR:-/opt/cray/pe/mpich/default}"/gtl/lib/libmpi_gtl_hsa.so; do
        if [[ -e "$f" ]]; then GTL="$f"; fi
      done
    fi
    # Without a host libmpi.so.12 every rank would start the image's own MPICH as a run of size 1.
    if [[ -z "$LIBMPI" ]]; then
      echo "lumi-run.sh: no libmpi.so.12 in CRAY_LD_LIBRARY_PATH; 'module swap cray-mpich cray-mpich-abi' first" >&2; exit 1
    fi
    if [[ -z "$GTL" ]]; then echo "lumi-run.sh: libmpi_gtl_hsa.so (GTL) not found" >&2; exit 1; fi
    export MPICH_GPU_SUPPORT_ENABLED=1
    ROCM=(--rocm)
    BIND+=",/opt/cray,/usr/lib64/libcxi.so.1,/usr/lib64/libjansson.so.4"
    INJECT="${CRAY_LD_LIBRARY_PATH}:/opt/rocm/lib"
    export APPTAINERENV_LD_LIBRARY_PATH="$INJECT" SINGULARITYENV_LD_LIBRARY_PATH="$INJECT"
    # mpi4py calls MPI_Init before a peclet module is loaded, and Cray-MPICH aborts there when GPU
    # support is on but the GTL library is not in the process.
    export APPTAINERENV_LD_PRELOAD="$GTL" SINGULARITYENV_LD_PRELOAD="$GTL"
    ;;
  *) echo "lumi-run.sh: PECLET_LUMI_MPI must be 'container' or 'cray', not '$MODE'" >&2; exit 1 ;;
esac

BIND="${PECLET_LUMI_BIND:-$BIND}"
export APPTAINER_BIND="${BIND}${APPTAINER_BIND:+,$APPTAINER_BIND}"
export SINGULARITY_BIND="$APPTAINER_BIND"

# LUMI shows the GPU devices in every container. --rocm would also put a part of the host's ROCm libraries
# before those of the image; in container mode the image brings a complete ROCm of its own.
exec "$RUN" exec "${ROCM[@]}" "$SIF" python3 "$@"
