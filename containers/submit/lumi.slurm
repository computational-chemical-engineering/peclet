#!/bin/bash
# LUMI-G (AMD MI250X, gfx90a) — a distributed peclet run with the HIP container. UNTESTED (docs/LUMI.md).
# 8 GCDs per node = 8 MPI ranks per node. standard-g bills whole nodes: 4 GPU-hours per node-hour.
#
#   sbatch --account=project_46XXXXXXX containers/submit/lumi.slurm                  # smoke test
#   SCRIPT=scaling_bench.py CASE=bed MODE=weak GPR=384 PACK=bed_phi0.45_r18_s0.npz OUT=weak_np8.json \
#     sbatch --account=... --partition=standard-g --nodes=1 containers/submit/lumi.slurm
#
# SCRIPT   Python file to run; default: the distributed sphere-array solve shipped in the image, whose
#          printed permeability must be the same at 1 and 8 ranks. For scaling numbers use
#          scaling_bench.py of peclet-examples/benchmarks/release-1.1.0-scaling (the driver of the
#          published Snellius record), not benchmarks/profile_mpi_flow.py: that one is a small tile
#          with a fixed multigrid depth.
# ARGS     arguments for SCRIPT
# SIF      image (default: /project/<account>/peclet/peclet-hip.sif; the home quota is only 20 GB)
# STACK    with PECLET_LUMI_MPI=cray only: the LUMI software stack that provides Cray-MPICH
#SBATCH --job-name=peclet
#SBATCH --partition=dev-g
#SBATCH --nodes=1
#SBATCH --gpus-per-node=8
#SBATCH --ntasks-per-node=8
#SBATCH --cpus-per-task=7
#SBATCH --mem=0
#SBATCH --time=00:20:00
#SBATCH --output=peclet-%j.out
set -euo pipefail
cd "$SLURM_SUBMIT_DIR"
SIF="${SIF:-/project/$SLURM_JOB_ACCOUNT/peclet/peclet-hip.sif}"
SCRIPT="${SCRIPT:-/opt/peclet/flow/scripts/verify_mpi_spheres_sdflow.py}"
RUN="${RUN:-containers/lumi-run.sh}"
export PECLET_LUMI_MPI="${PECLET_LUMI_MPI:-container}" OMP_NUM_THREADS="${OMP_NUM_THREADS:-7}"

MPIOPT="--mpi=pmi2"
if [ "$PECLET_LUMI_MPI" = cray ]; then
  STACK="${STACK:?PECLET_LUMI_MPI=cray needs STACK=LUMI/<yy.mm>}"
  set +u
  module load "$STACK" partition/G rocm
  module swap cray-mpich cray-mpich-abi
  set -u
  MPIOPT=""
  # The GTL library needs this with the ROCm 7.2 of LUMI/26.04 (LUMI update page, January 2027).
  if [ "$STACK" = LUMI/26.04 ]; then export HSA_ENABLE_IPC_MODE_LEGACY=1; fi
fi

# One GCD per rank, and the CPU cores of the L3 region attached to that GCD (LUMI docs, "Distribution
# and binding"; core 0 of each region is reserved by the system).
cat > "select_gpu.$SLURM_JOB_ID" <<'S'
#!/bin/bash
export ROCR_VISIBLE_DEVICES=$SLURM_LOCALID
exec "$@"
S
chmod +x "select_gpu.$SLURM_JOB_ID"; trap 'rm -f "select_gpu.$SLURM_JOB_ID"' EXIT
BINDCPU="mask_cpu:0xfe000000000000,0xfe00000000000000,0xfe0000,0xfe000000,0xfe,0xfe00,0xfe00000000,0xfe0000000000"
launch() { srun $MPIOPT --cpu-bind="$BINDCPU" "./select_gpu.$SLURM_JOB_ID" "$RUN" "$SIF" "$@"; }

# Stop here when the ranks do not see each other: the run would be SLURM_NTASKS separate solves.
launch -c '
import os
from mpi4py import MPI
import peclet.flow as f
c = MPI.COMM_WORLD; n = int(os.environ["SLURM_NTASKS"])
assert c.size == n, f"MPI has {c.size} rank(s), Slurm started {n}"
assert f.execution_space == "HIP" and f.has_mpi, (f.execution_space, f.has_mpi)
if c.rank == 0:
    print(MPI.Get_library_version().splitlines()[0], "| peclet.flow", f.__version__, f.execution_space,
          "| device MPI buffers:", os.environ.get("PECLET_CORE_GPU_AWARE_MPI"), flush=True)
'

# shellcheck disable=SC2086  # ARGS is a word list
PECLET_CORE_HALO_VERBOSE=1 launch "$SCRIPT" ${ARGS:-}
