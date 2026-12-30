"""Load every compiled peclet module of an installation with all symbols resolved. Needs no GPU.

    python tools/release/check_modules_load.py [site-packages]      (default: the running Python's)

A shared library links even when symbols are missing, so a successful build proves nothing. The peclet-hip image
of release 1.5.0 was published with flow, dem, voro and pnm lacking vtables: none of them could be imported.
"""
import ctypes
import glob
import sys
import sysconfig

roots = sys.argv[1:] or sorted({sysconfig.get_path("platlib"), sysconfig.get_path("purelib"), *filter(None, sys.path)})
files = sorted({f for root in roots for f in glob.glob(root + "/peclet/*/_*.so")})
bad = 0
for f in files:
    try:
        ctypes.CDLL(f, mode=2)  # RTLD_NOW
        print("loads  ", f)
    except OSError as error:
        bad += 1
        print("BROKEN ", error)
print(f"{len(files) - bad} of {len(files)} modules load")
sys.exit(bad > 0 or not files)
