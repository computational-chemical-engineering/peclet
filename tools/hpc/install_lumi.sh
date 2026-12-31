#!/bin/bash
# ==========================================================================================
# Site build of a peclet RELEASE on LUMI-G from source (docs/LUMI.md). Mirrors install_snellius.sh.
# Release 1.5.0 on LUMI/25.09 was built and tested this way on 30 December 2026; LUMI/26.x is untested.
#
#   sbatch --account=project_46XXXXXXX tools/hpc/install_lumi.sh v1.5.0
#   LUMI_STACK=LUMI/25.09 sbatch --account=... tools/hpc/install_lumi.sh v1.5.0   # before Jan 2027
#
# LUMI asks users not to keep Python environments on Lustre (many small files; /project allows 100k).
# So everything is built under /tmp on the node, and only three files are kept in $OUT:
#   peclet-<tag>-<stack>.tar       the venv, packed; it unpacks to the SAME /tmp path it was built at
#   peclet-<tag>-<stack>.env       modules + variables to source in a job (it unpacks nothing itself)
#   peclet-<tag>-<stack>-wheels.tar
# Use in a job:
#   source $OUT/peclet-<tag>-<stack>.env
#   srun --ntasks-per-node=1 --ntasks=$SLURM_NNODES tar -xf $PECLET_TAR -C /tmp
#   srun ... $PECLET_VENV/bin/python driver.py
#
# Env: LUMI_STACK  software stack (default LUMI/26.03, the default stack after January 2027)
#      LUMI_ROCM   rocm module; has a default for the stacks listed below, required for any other
#      OUT         output directory (default /project/<account>/peclet)
#      GPU_CHECK   0 = build on a CPU node (no GPU-hours): sbatch -p small --gpus-per-node=0 -c 64 --mem=112G -t 1:00:00
#                  The import check then needs a GPU job of its own.
# ==========================================================================================
#SBATCH --job-name=peclet-install-lumi
#SBATCH --partition=dev-g
#SBATCH --nodes=1
#SBATCH --gpus-per-node=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=16
#SBATCH --mem=120G
#SBATCH --time=02:00:00
#SBATCH --output=peclet-install-%j.out
set -euo pipefail
TAG="${1:?usage: install_lumi.sh <tag>}"
STACK="${LUMI_STACK:-LUMI/26.03}"
IPC_LEGACY=""
case "$STACK" in
  LUMI/25.09) ROCM="${LUMI_ROCM:-rocm/6.4.4}" ;;
  LUMI/26.03) ROCM="${LUMI_ROCM:-rocm/7.0.3}" ;;
  # The GTL library of Cray MPICH needs the legacy IPC mode with ROCm 7.2 (LUMI update page, January 2027).
  LUMI/26.04) ROCM="${LUMI_ROCM:-rocm/7.2.4}"; IPC_LEGACY=1 ;;
  *) ROCM="${LUMI_ROCM:?set LUMI_ROCM to the rocm module of $STACK (module spider rocm)}" ;;
esac
ACCOUNT="${SLURM_JOB_ACCOUNT:-project_46XXXXXXX}"
OUT="${OUT:-/project/$ACCOUNT/peclet}"
NAME="peclet-$TAG-${STACK//\//-}"
WORK="/tmp/$NAME-build"; VENV="/tmp/$NAME"; SUITE="$WORK/suite"; WHEELS="$WORK/wheels"
mkdir -p "$OUT" "$WHEELS"

# One list of modules and variables: used here, and written to the .env file the jobs source.
ENVFILE="$OUT/$NAME.env"
cat > "$ENVFILE" <<ENV
module load $STACK partition/G
module load PrgEnv-gnu craype-accel-amd-gfx90a $ROCM cray-python
export MPICH_GPU_SUPPORT_ENABLED=1
# The direct GPU copies of Cray MPICH 9.0.1 gave crashes and wrong results (docs/LUMI.md, section 3).
export MPICH_GPU_IPC_ENABLED=\${MPICH_GPU_IPC_ENABLED:-0}
# peclet.core detects GPU-aware MPI only for OpenMPI; with Cray MPICH it must be asked for. 0 = host staging.
export PECLET_CORE_GPU_AWARE_MPI=\${PECLET_CORE_GPU_AWARE_MPI:-1}
${IPC_LEGACY:+export HSA_ENABLE_IPC_MODE_LEGACY=1}
# Run with the MPI of the build: the loader's default is the system's older Cray MPICH.
export LD_LIBRARY_PATH="\$CRAY_LD_LIBRARY_PATH:\${LD_LIBRARY_PATH:-}"
export PECLET_TAR=$OUT/$NAME.tar PECLET_VENV=$VENV
ENV
set +u; source "$ENVFILE"; set -u
echo "[lumi_env] $(module -t list 2>&1 | grep -iE 'LUMI|rocm|cray-mpich|cray-python|PrgEnv' | tr '\n' ' ')"

# hipcc is no Cray wrapper: hand it the PE's MPI and GTL flags (LUMI docs, "Compile HIP code").
export CXX=hipcc
export HIPCC_COMPILE_FLAGS_APPEND="$(CC --cray-print-opts=cflags)"
export HIPCC_LINK_FLAGS_APPEND="$(CC --cray-print-opts=libs)"
case "$HIPCC_LINK_FLAGS_APPEND" in
  *mpi_gtl_hsa*) ;;
  *) echo "FATAL: no GTL library in the Cray link flags; GPU-aware MPI would abort in MPI_Init" >&2; exit 1 ;;
esac

# .gitmodules has ssh URLs; fetch over https (the option reaches the submodule clones too).
git -c url."https://github.com/".insteadOf="git@github.com:" clone --quiet --branch "$TAG" --recurse-submodules --shallow-submodules --depth 1 \
  https://github.com/computational-chemical-engineering/peclet.git "$SUITE"
cd "$SUITE"
for _s in morton geom core flow pnm dem voro amr coupling; do
  [ -f "$_s/pyproject.toml" ] || { echo "FATAL: submodule $_s not checked out at $TAG" >&2; exit 1; }
done

# venv inherits cray-python's mpi4py (built against Cray-MPICH) via --system-site-packages
python3 -m venv --clear --system-site-packages "$VENV"
source "$VENV/bin/activate"
pip install --no-cache-dir -U pip wheel nanobind numpy scipy matplotlib scikit-build-core hatchling

# rocthrust (a Kokkos dependency) finds rocprim only through the prefix path.
export CMAKE_PREFIX_PATH="${ROCM_PATH:?the rocm module sets no ROCM_PATH}"
KOKKOS_ARCH=AMD_GFX90A tools/bootstrap_deps.sh lumi-hip
PREFIX="$SUITE/extern/install/lumi-hip"

# Distributions since family 1.2.0 (docs/CORE_BOUNDARY.md): core -> peclet-halo (host-only MPI);
# peclet-core = pure-Python shell over peclet.geom + peclet.halo (warns since 1.3.1, gone in 2.0.0);
# geom needs neither Kokkos nor MPI; amr always links MPI + Kokkos (no define). See install_snellius.sh.
PYINC=$(python3 -c 'import sysconfig; print(sysconfig.get_config_var("INCLUDEPY"))')
export CMAKE_PREFIX_PATH="$PREFIX:$ROCM_PATH"
export CMAKE_ARGS="-DPython_EXECUTABLE=$VENV/bin/python -DPython_INCLUDE_DIR=$PYINC -DMPIEXEC_EXECUTABLE=$(which srun) -DCMAKE_CXX_COMPILER=hipcc"
export CMAKE_BUILD_PARALLEL_LEVEL="${SLURM_CPUS_PER_TASK:-16}"
# The packages do not depend on each other at build time: build them side by side, one log each.
declare -A PIDS
wheel() { local d="$1" n; shift; n=$(basename "$d"); [ "$d" = "${CORE_SHELL:-}" ] && n=core-shell
  pip wheel --no-deps --no-build-isolation -w "$WHEELS" "$@" "$d" > "$WORK/$n.log" 2>&1 & PIDS[$n]=$!; }
wait_wheels() { local n bad=0
  for n in "${!PIDS[@]}"; do
    if wait "${PIDS[$n]}"; then echo "== wheel $n: ok at $(date +%T)"
    else echo "== wheel $n: FAILED"; tail -40 "$WORK/$n.log"; cp "$WORK/$n.log" "$OUT/$NAME-$n-FAILED.log"; bad=1; fi; done
  [ $bad = 0 ]; }
wheel ./morton
wheel ./geom
wheel ./core                                                  # -> peclet-halo
# peclet-core shell: pyproject-core.toml over pyproject.toml in a STAGING copy, never in the tree.
CORE_SHELL=$(mktemp -d)
cp -r core/packaging core/README.md core/LICENSE "$CORE_SHELL/"
cp core/packaging/pyproject-core.toml "$CORE_SHELL/pyproject.toml"
wheel "$CORE_SHELL"                                           # -> peclet-core (pure Python)
wheel ./flow     --config-settings=cmake.define.PECLET_FLOW_MPI=ON
wheel ./pnm      --config-settings=cmake.define.PECLET_PNM_MPI=ON
wheel ./dem      --config-settings=cmake.define.PECLET_DEM_MPI=ON
wheel ./voro     --config-settings=cmake.define.PECLET_VORO_KOKKOS=ON --config-settings=cmake.define.PECLET_VORO_BUILD_PYTHON=ON --config-settings=cmake.define.PECLET_VORO_MPI=ON
wheel ./amr
wheel ./coupling
wait_wheels
rm -rf "$CORE_SHELL"
pip install --no-index --find-links "$WHEELS" peclet-morton peclet-geom peclet-halo peclet-core \
    peclet-flow peclet-pnm peclet-dem peclet-voro peclet-amr peclet-coupling
# mpi4py calls MPI_Init before a peclet module brings in the GTL library, and Cray MPICH aborts there when GPU support
# is on. Load it when Python starts.
echo 'import os, ctypes; os.environ.get("MPICH_GPU_SUPPORT_ENABLED") == "1" and ctypes.CDLL("libmpi_gtl_hsa.so", mode=ctypes.RTLD_GLOBAL)' \
  > "$(python -c 'import sysconfig; print(sysconfig.get_path("purelib"))')/peclet_gtl.pth"
# Every compiled module must load with all symbols (needs no GPU). Written out here because older tags lack
# tools/release/check_modules_load.py.
python - <<'PY'
import ctypes, glob, sysconfig
files = glob.glob(sysconfig.get_path("platlib") + "/peclet/*/_*.so")
assert files
for f in files:
    ctypes.CDLL(f, mode=2)
print(len(files), "compiled modules load")
PY
# Canonical modules only, never peclet.core.*; DeprecationWarning is an error so a stale caller fails here.
if [ "${GPU_CHECK:-1}" = 1 ]; then
ROCR_VISIBLE_DEVICES=0 python -W "error:peclet.core:DeprecationWarning" - <<'PY'
import sys
import peclet.morton, peclet.geom, peclet.halo, peclet.amr, peclet.coupling
import peclet.flow as f, peclet.dem as d, peclet.voro as v, peclet.pnm as p
shell = sorted(m for m in sys.modules if m == "peclet.core" or m.startswith("peclet.core."))
assert not shell, f"a canonical module imported the retired peclet.core shell: {shell}"
print("flow", f.execution_space, "has_mpi", f.has_mpi, "| dem", d.execution_space, "| voro", v.execution_space, "| pnm", p.execution_space)
assert f.execution_space == "HIP"
PY
else echo "GPU_CHECK=0: the import check was not run"; fi

tar -cf "$OUT/$NAME.tar" -C /tmp "$NAME"
tar -cf "$OUT/$NAME-wheels.tar" -C "$WORK" wheels
rm -rf "$WORK"
echo "-> $OUT/$NAME.tar, $NAME-wheels.tar, $NAME.env"
