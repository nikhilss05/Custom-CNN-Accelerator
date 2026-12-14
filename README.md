# INT8 CNN Accelerator for Pneumonia Detection on PYNQ-Z2

A hand-written Verilog accelerator for an INT8-quantized CNN that classifies chest X-rays from
[PneumoniaMNIST](https://medmnist.com/) (28×28 grayscale, normal vs. pneumonia). The convolution,
requantization/ReLU and max-pooling run in the FPGA fabric of a Zynq-7020 (PYNQ-Z2); the ARM
Cortex-A9 drives the accelerator over AXI-Lite and AXI DMA and runs the final fully-connected layer.

> **Status (Dec 2026)**
> - `board/` holds the RTL and bitstream that were **built and measured on the PYNQ-Z2**. All board numbers below come from this version.
> - `rtl/` holds a **fixed** version (Oct 2026) that removes a multi-pass state bug (see [Known issue](#known-issue-multi-pass-state-bug-fixed-in-rtl)). It is verified bit-exact in simulation, but **has not been synthesized or run on the board yet**.

---

## Architecture

```
 ARM Cortex-A9 (PYNQ / Python)
  │  AXI-Lite (GP0): 9 weights, BIAS, M_INT, SHIFT, CTRL/STATUS, CYCLES
  │  AXI DMA (HP0, simple mode)
  ▼
 ┌───────────────────────────────── v2_cnn_top ─────────────────────────────────┐
 │ AXI-Stream in        v2_conv2d            v2_requant             v2_pooling   │ AXI-Stream out
 │ 784 px/pass ──► 84-entry shift reg ──► (acc × M_INT) >>> SHIFT ──► store 26×26 ──► 169 values/pass
 │ (int8, 1/cycle)  9 parallel int8 mults   clamp to [0,127]          2×2 max       (TLAST on #169)
 │                  + int32 bias → 20-bit   = ReLU + saturate                       │
 └──────────────────────────────────────────────────────────────────────────────┘
 One filter per pass; the host runs 8 passes (8 filters) → 8×13×13 = 1352 features → FC (1352→2) on the ARM
```

**Network** (trained in PyTorch, see `model/train_pneumonia.py`):
Conv 3×3, 1→8 channels, no padding (28→26) → ReLU → MaxPool 2×2 (26→13) → FC 1352→2.

**Quantization:** symmetric, per-tensor INT8, zero-point 0.
- Conv accumulator: `acc = Σ x_q·w_q + b_q`, with `b_q = b / (s_x·s_w)` (int32, added inside the 20-bit sum).
- Requantization to the next layer's scale: `a_q = clamp((acc × M_INT) >>> SHIFT, 0, 127)`, with
  `M_INT = round(s_x·s_w/s_a · 2^SHIFT) = 42883` and `SHIFT = 24` (`model/quant_meta.json`).
  The shift floors (no round-to-nearest); the golden model does the same, so RTL and model match bit for bit.

## Repository layout

```
rtl/                fixed RTL (sim-verified, not yet synthesized)
  v2_cnn_top.v        AXI-Lite slave, AXI-Stream in/out, start pulse, cycle counter
  v2_cnn_core.v       conv2d → requant → pooling
  v2_conv2d.v         84-entry shift register, 3×3 window taps, 9 multipliers, bias, valid logic
  v2_requant.v        (acc × M_INT) >>> SHIFT, ReLU + saturate to [0,127]
  v2_pooling.v        2×2 max pool (buffers the 26×26 map, emits 13×13)
board/
  rtl/                RTL the board bitstream was built from (has the multi-pass bug)
  overlay/            pneumonia_int8.bit + .hwh (PYNQ overlay built from board/rtl)
sim/                testbenches, test vectors, Makefile (Icarus Verilog)
model/              PyTorch training + INT8 export, golden-model scripts
vivado/             block design Tcl (Vivado 2018.1)
reports/            Vivado utilization / timing / power reports for the board build
docs/               notes on the RTL fix
```

## Register map (AXI-Lite)

| Offset | Name | Access | Description |
|---|---|---|---|
| 0x00 | CTRL | R/W | bit 0: a 0→1 transition starts a pass (write 1, then 0) |
| 0x04 | STATUS | R | bit 0: set when the 169th pooled output is produced; cleared on start |
| 0x10–0x30 | WEIGHT0–8 | R/W | 3×3 kernel, row-major, int8 in bits [7:0] (step 0x04) |
| 0x34 | M_INT | R/W | requant multiplier (int32), 42883 for this model |
| 0x38 | SHIFT | R/W | requant right shift, bits [5:0], 24 for this model |
| 0x3C | CYCLES | R | clock cycles from the start pulse to the last output handshake |
| 0x40 | BIAS | R/W | conv bias for the current filter (int32, uses bits [19:0]) |

**Per filter pass:** write the 9 weights, M_INT, SHIFT and BIAS → write CTRL = 1 then 0 → arm DMA S2MM
for 169 words → DMA MM2S 784 words (one int8 pixel per 32-bit word in bits [7:0], TLAST on the last) →
wait for the DMA → read 169 pooled values (bits [7:0]). With the `board/` bitstream the fabric must be
reset between passes (see below). The FC layer then runs on the ARM over the 8×13×13 features
(filter-major, raster order within each filter) using the weights exported by `model/train_pneumonia.py`.

## Results

Every number below is labelled with where it comes from.

### Classification (INT8 model, PneumoniaMNIST test split, 624 images)

| Metric | Value |
|---|---|
| Accuracy (FP32 → INT8) | 83.97% → 84.13% (the 0.16 pp difference is 1 image) |
| Sensitivity / Specificity | 96.92% / 62.82% |
| Confusion matrix | TN 147, FP 87, FN 12, TP 378 |
| AUC-ROC | 0.9218 |

### FPGA resources (Vivado 2018.1, xc7z020clg400-1, board build; see `reports/`)

| | LUTs | FFs | DSP48E1 | BRAM36 |
|---|---|---|---|---|
| Accelerator IP only (`v2_cnn_top`, synthesis) | 8,221 | 5,987 | 3 | 0 |
| Full system incl. DMA + interconnect (placed) | 10,996 (20.7%) | 9,501 (8.9%) | 3 (1.4%) | 2 (1.4%) |

- Fabric clock: **25 MHz** (`clk_fpga_0`); timing met with WNS = +15.6 ns.
- Vivado power estimate: 1.676 W on-chip, of which 1.526 W is the PS7 (ARM side).
- The pooling buffer was built from flip-flops and F7/F8 mux trees, not block RAM: its array reset in `board/rtl` prevents RAM inference. That's why the accelerator uses 0 BRAM and so many muxes.

### Latency

| Measurement | RTL | Value | Notes |
|---|---|---|---|
| Simulation: start pulse → last output, one filter pass | `rtl/` | **967 cycles = 38.7 µs** at 25 MHz | Input streamed at 1 pixel/cycle immediately after start; 8 passes ≈ 0.31 ms of fabric time |
| Board: compute-only, 8 filter passes | `board/` | 3.23 ms | ~10× above the simulated figure; the gap is not explained yet (the measured window likely includes host/DMA setup time) |
| Board: wall-clock per image | `board/` | ~56 ms | Dominated by the fabric resets between filter passes (multi-pass bug) and Python overhead |
| Board: speedup over a Python/NumPy implementation on the Cortex-A9 | `board/` | 306.9× (compute-only) | The baseline is unoptimized Python/NumPy, not C/NEON |

## Known issue: multi-pass state bug (fixed in `rtl/`)

In `board/rtl/v2_conv2d.v` the pixel counter that decides which 3×3 windows are valid is cleared only
by `aresetn`. On the second filter pass it starts at 784 instead of 0, so the "skip the first two rows"
check is always true and the conv engine emits 729 windows instead of 676, including garbage windows
that mix rows from the previous pass. On the board this was worked around by resetting the fabric
between passes, which is where most of the ~56 ms wall-clock time goes.

`rtl/` adds a synchronous `clear` (driven by the start pulse) to the conv and pooling state, decides
window validity with a wrapping column counter instead of `% 28`, and removes a `valid_in || valid_in_d`
trick that produced a duplicate window on any gap in the input stream. Details: `docs/rtl_fix_notes.md`.

Reproduce it (8 back-to-back passes, no reset, compared against the NumPy model):

```
cd sim
make check   # rtl/ (fixed):   ALL 8 FILTERS BIT-EXACT
make bug     # board/ (orig):  filters 1-7 produce 729 conv outputs; 6 filters mismatch
             #                 (filter 4 only "matches" because every output is 0)
```

## Other known limitations

- **One filter per pass.** The 784-pixel image is streamed 8 times. With 3 of 220 DSPs used, computing all 8 filters in one pass would fit easily.
- **AXI-Lite writes don't latch `WDATA` at the W handshake.** The register is written when both the address and data phases are done, using whatever is on `WDATA` at that moment. This works in practice on Zynq GP0, where address and data arrive together, but isn't fully AXI-compliant. `WSTRB` is ignored.
- **No backpressure into the pipeline.** If `m_axis_tready` is low while results are being produced, results are dropped. This works as long as the DMA S2MM channel is armed before streaming.
- **Floor requantization** (truncation toward −∞) has a −0.5 LSB bias relative to round-to-nearest.
- **Pooling buffers the whole 26×26 map** and reads 4 entries per cycle, which is more than a block RAM's 2 ports, so it will probably still map to LUTs/FFs in the fixed version. A streaming pool with a one-row buffer would be far smaller.

## How to reproduce

**Simulation** (Icarus Verilog ≥ 11, Python 3 + NumPy):
```
cd sim
make single   # one pass vs golden (169/169, sum 2341)
make multi    # 8 passes back-to-back, no reset
make gaps     # same, with bubbles in the input stream
make check    # all 8 passes vs model/golden_numpy.py
```
The testbenches also run in the Vivado simulator; put the `.hex` files in the simulation run directory.

**Training and INT8 export** (PyTorch, `medmnist`): `cd model && python train_pneumonia.py` writes the
weights, biases, test vectors and `quant_meta.json` to `model/exports/`. `gen_golden.py` then writes
the expected pooled output for test image 0 / filter 0.

**Vivado** (2018.1, PYNQ-Z2 board files): create an RTL project for `xc7z020clg400-1`, add `rtl/*.v`
(or `board/rtl/*.v`), run `source vivado/cnn_system_v2_bd.tcl` in the Tcl console, create the HDL
wrapper and generate the bitstream. Copy the `.bit` and `.hwh` to the board under the same base name.

**PYNQ:** `board/overlay/pneumonia_int8.bit/.hwh` is the prebuilt overlay. The host notebook isn't in
this repo yet; the register sequence above is what it has to do.

## History

The tag [`mnist-v2`](../../tree/mnist-v2) holds the earlier MNIST prototype of this accelerator (no
quantization or requant stage), which this INT8 pneumonia design grew out of.

## License

MIT. See `LICENSE`.
