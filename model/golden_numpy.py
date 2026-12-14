"""Bit-exact NumPy model of the accelerator datapath (conv + bias -> requant/ReLU -> 2x2 max-pool)
for all 8 filters of test image 0, compared against the RTL output written by sim/tb_multi2.v.
No PyTorch needed.  Usage:  python3 golden_numpy.py <sim_dir>
"""
import sys, numpy as np

d = sys.argv[1]
def hexs(path, bits):
    v = np.array([int(l, 16) for l in open(path) if l.strip()], dtype=np.int64)
    return np.where(v >= 1 << (bits - 1), v - (1 << bits), v)   # two's complement -> signed

img = hexs(f"{d}/test_image_0.hex", 8).reshape(28, 28)
W   = hexs(f"{d}/w_all.hex", 8).reshape(8, 3, 3)
B   = hexs(f"{d}/b_all.hex", 32)
M, SH = 42883, 24

def one_pass(k):
    acc = np.zeros((26, 26), dtype=np.int64)
    for r in range(26):
        for c in range(26):
            acc[r, c] = (img[r:r+3, c:c+3] * W[k]).sum() + B[k]   # valid 3x3 conv
    act = np.clip((acc * M) >> SH, 0, 127)                         # requant + ReLU + saturate (floor shift)
    pool = act.reshape(13, 2, 13, 2).max(axis=(1, 3))              # 2x2 max pool
    return acc, act, pool

rtl = {}
import os
if not os.path.exists(f"{d}/out_multi.txt"):
    sys.exit("run `make multi` in sim/ first")
for line in open(f"{d}/out_multi.txt"):
    f, v = map(int, line.split()); rtl.setdefault(f, []).append(v)

bad = 0
for k in range(8):
    acc, act, pool = one_pass(k)
    ok = np.array_equal(pool.flatten(), np.array(rtl[k]))
    print(f"filter {k}: acc range [{acc.min():6d},{acc.max():6d}]  "
          f"pooled sum {pool.sum():5d}  RTL match: {ok}")
    bad += not ok
print("ALL 8 FILTERS BIT-EXACT" if bad == 0 else f"{bad} FILTER(S) MISMATCH")
sys.exit(1 if bad else 0)
