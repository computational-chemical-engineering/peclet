#!/usr/bin/env bash
# Per-rank launcher for the peclet HIP container on LUMI-G. Launch it WITH srun, one container per rank:
#
#   srun --mpi=pmi2 -n8 --gpus-per-node=8 containers/lumi-run.sh peclet-hip.sif my_run.py [args...]
#
# PECLET_LUMI_MPI selects where MPI comes from:
#   container (default)  the MPICH inside the image; start with `srun --mpi=pmi2`. Use this one.
#   cray                 LUMI's Cray MPICH, in its MPICH-compatible build, in place of the image's libmpi.so.12. Faster, but
#                        its direct GPU copies gave crashes and WRONG RESULTS on several GPUs of a node (Cray MPICH 9.0.1,
#                        31 December 2026; a build from source with the same library crashed too).
#                        So they are switched off here, which makes it slower than `container`. Not for images up to 1.5.0-gfx90a.
#
# PECLET_LUMI_CRAY_MPICH  version of Cray MPICH (default: the newest installed one).
# PECLET_LUMI_BIND        replaces the list of bound host paths.
# PECLET_CORE_GPU_AWARE_MPI=0  stages the halo exchange through the host (default 1: device buffers).
set -euo pipefail

SIF="${1:?usage: lumi-run.sh <image.sif> <python-script> [args...]}"; shift
MODE="${PECLET_LUMI_MPI:-container}"
RUN="$(command -v apptainer || command -v singularity)" || { echo "lumi-run.sh: no apptainer/singularity" >&2; exit 1; }

# peclet.core detects GPU-aware MPI only for OpenMPI; without this the halo is host-staged silently.
export PECLET_CORE_GPU_AWARE_MPI="${PECLET_CORE_GPU_AWARE_MPI:-1}"
# The libraries of the loaded modules are not for the image.
unset LD_LIBRARY_PATH

# The job's file systems (LUMI needs full project paths; binding /scratch alone does not work).
BIND="/var/spool/slurmd"
for d in "/scratch/${SLURM_JOB_ACCOUNT:-}" "/project/${SLURM_JOB_ACCOUNT:-}" "/flash/${SLURM_JOB_ACCOUNT:-}"; do
  if [[ -n "${SLURM_JOB_ACCOUNT:-}" && -d "$d" ]]; then BIND+=",$d"; fi
done

case "$MODE" in
  container) ;;
  cray)
    PE=/opt/cray/pe
    V="${PECLET_LUMI_CRAY_MPICH:-$(cd $PE/mpich 2>/dev/null && ls -d [0-9]* | sort -V | tail -n 1 || true)}"
    ABI="$(ls -d "$PE/mpich/$V"/ofi/gnu/*/lib-abi-mpich 2>/dev/null | sort -V | tail -n 1 || true)"
    GTL="$PE/mpich/$V/gtl/lib/libmpi_gtl_hsa.so"
    FABRIC="$(ls -d /opt/cray/libfabric/*/lib64 2>/dev/null | sort -V | tail -n 1 || true)"
    # Without the host library every rank would start the image's own MPICH as a run of size 1.
    if [[ ! -e "$ABI/libmpi.so.12" || ! -e "$GTL" || -z "$FABRIC" ]]; then
      echo "lumi-run.sh: Cray MPICH ${V:-?} (lib-abi-mpich, libmpi_gtl_hsa.so) or libfabric not found; set PECLET_LUMI_CRAY_MPICH" >&2; exit 1
    fi
    export MPICH_GPU_SUPPORT_ENABLED="$PECLET_CORE_GPU_AWARE_MPI"
    export MPICH_GPU_IPC_ENABLED="${MPICH_GPU_IPC_ENABLED:-0}"   # 1: crashes and wrong results, see above
    BIND+=",/opt/cray"
    INJECT="$ABI:${GTL%/*}:$FABRIC:$PE/pmi/default/lib:$PE/pals/default/lib:/opt/rocm/lib"
    export APPTAINERENV_LD_LIBRARY_PATH="$INJECT" SINGULARITYENV_LD_LIBRARY_PATH="$INJECT"
    # mpi4py calls MPI_Init before a peclet module is loaded, and Cray MPICH aborts there when GPU
    # support is on but the GTL library is not in the process.
    export APPTAINERENV_LD_PRELOAD="$GTL" SINGULARITYENV_LD_PRELOAD="$GTL"
    ;;
  *) echo "lumi-run.sh: PECLET_LUMI_MPI must be 'cray' or 'container', not '$MODE'" >&2; exit 1 ;;
esac

BIND="${PECLET_LUMI_BIND:-$BIND}"
export APPTAINER_BIND="${BIND}${APPTAINER_BIND:+,$APPTAINER_BIND}"
export SINGULARITY_BIND="$APPTAINER_BIND"

# LUMI shows the GPU devices in every container. --rocm would also put a part of the host's ROCm libraries
# before those of the image, which brings a complete ROCm of its own.
exec "$RUN" exec "$SIF" python3 "$@"
