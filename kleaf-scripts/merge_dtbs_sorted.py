# SPDX-License-Identifier: GPL-2.0
"""Run merge_dtbs.py with its directory walks in sorted order.

merge_dtbs.py merges the device trees in os.walk order, which depends
on the file system. The merged trees don't, but the bytes of the images
do.

Usage: merge_dtbs_sorted.py merge_dtbs.py [merge_dtbs.py arguments]
"""

import os
import runpy
import sys

_walk = os.walk


def _sorted_walk(top, *args, **kwargs):
    for root, dirs, files in _walk(top, *args, **kwargs):
        dirs.sort()
        files.sort()
        yield root, dirs, files


os.walk = _sorted_walk
sys.argv = sys.argv[1:]
runpy.run_path(sys.argv[0], run_name="__main__")
