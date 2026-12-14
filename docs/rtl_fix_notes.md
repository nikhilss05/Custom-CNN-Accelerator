# RTL fix notes (2026-10-21): `board/rtl` → `rtl`

## What changed

| File | Change |
|---|---|
| `v2_conv2d.v` | New `clear` input (start of each filter pass) resets `pix_count`, the column counter and the valid pipeline. Window validity is decided for the pixel being shifted in (`pix_count` plus a column counter that wraps at `IMG_WIDTH-1`, no `% 28`), and the sum is registered one cycle later. Removes the `valid_in \|\| valid_in_d` trick, which emitted a duplicate window on any gap in the input stream. The shift register has no reset, so it can map to SRLs. |
| `v2_pooling.v` | New `clear` input. The 676-entry buffer is no longer reset; the reset loop forced 5,408 flip-flops onto one reset net and was the worst timing path. |
| `v2_cnn_core.v` | Passes `clear` to conv and pooling. |
| `v2_cnn_top.v` | Drives `clear` with `start_pulse`; also clears `out_last_reg` on start. |
| `v2_requant.v` | Unchanged. |

## Root cause of the multi-pass bug

`board/rtl/v2_conv2d.v` gates outputs with `pix_count >= 2*IMG_WIDTH + 1` and `(pix_count-1) % IMG_WIDTH >= 2`.
`pix_count` is only reset by `rst_n`, so on pass 2 it starts at 784: the row condition is already true
for the first pixel, and windows that straddle the old and new image get emitted. Measured in
simulation (`sim/`, `make bug`): pass 0 is correct with 676 conv outputs; passes 1–7 each emit 729 and the
pooled results are wrong.

## Verification (Icarus Verilog vs NumPy model)

- `tb_int8_pneumonia.v`: one pass, 169/169 bit-exact, sum 2341.
- `tb_multi2.v`: 8 filter passes back-to-back with no reset, with and without input-stream gaps:
  676 conv outputs and 169/169 bit-exact pooled values on every pass; 967 cycles per pass (983 with gaps).

## Still to do

Synthesize and implement in Vivado, check timing/utilization, then measure on the board. With this RTL the
fabric reset between filter passes should no longer be needed.
