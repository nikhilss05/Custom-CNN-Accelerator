# Custom CNN Hardware Accelerator on FPGA (PYNQ-Z2)

A CNN (Convolutional Neural Network) hardware accelerator implemented on the PYNQ-Z2 FPGA board (Zynq-7020), designed to offload convolution operations from CPU to FPGA fabric for low-latency edge AI inference.

## Architecture

```
ARM Processor (Python/PYNQ)
    │
    │ AXI-Lite (control + weights)
    │
    ▼
┌─────────────────────────────────────────────┐
│                v2_cnn_top                    │
│                                             │
│  ┌──────────┐   ┌────────┐   ┌──────────┐  │
│  │ v2_conv2d │──▶│v2_relu │──▶│v2_pooling│  │
│  │          │   │        │   │          │  │
│  │ 3×3 Conv │   │ ReLU   │   │ 2×2 Max  │  │
│  │ 9 MACs   │   │ Clamp  │   │ Pool     │  │
│  └──────────┘   └────────┘   └──────────┘  │
│                                             │
│  AXI-Stream IN ──────────▶ AXI-Stream OUT   │
└─────────────────────────────────────────────┘
    │                              │
    │ AXI-Stream (pixels)          │ AXI-Stream (results)
    │                              │
    ▼                              ▼
┌─────────────────────────────────────────────┐
│              AXI DMA                        │
│         (DDR ◄──► FPGA)                     │
└─────────────────────────────────────────────┘
```

## Performance

| Platform | Time per 28×28 Image | Notes |
|----------|---------------------|-------|
| CPU (Python on ARM) | ~120 ms | Sequential processing |
| FPGA (Pipelined) | ~8–15 ms | 9 parallel multipliers |
| **Speedup** | **~8–10×** | |

## Project Structure

```
Custom-CNN-Hardware-Accelerator/
├── rtl/                        # Verilog RTL source files
│   ├── v2_mac_unit.v           # Multiply-Accumulate unit
│   ├── v2_line_buffer.v        # 3-row shift register line buffer
│   ├── v2_conv2d.v             # 2D Convolution engine (3×3)
│   ├── v2_relu.v               # ReLU activation function
│   ├── v2_pooling.v            # 2×2 Max Pooling
│   ├── v2_cnn_core.v           # CNN pipeline (conv→relu→pool)
│   └── v2_cnn_top.v            # Top module with AXI interfaces
├── testbench/                  # Simulation testbenches
│   ├── v2_mac_unit_tb.v
│   ├── v2_line_buffer_tb.v
│   ├── v2_conv2d_tb.v
│   └── v2_cnn_top_tb.v
├── python/                     # PYNQ Python control code
│   └── cnn_accelerator_test.py
├── vivado_tcl/                 # Vivado block design automation
│   └── create_block_design.tcl
├── docs/                       # Documentation
│   └── project_journal.md
└── README.md
```

## Module Descriptions

### v2_mac_unit.v
Multiply-Accumulate unit — the fundamental arithmetic block. Computes `result = result + (pixel × weight)` each clock cycle. Supports 8-bit unsigned pixels, 8-bit signed weights, and 20-bit signed accumulator.

### v2_line_buffer.v
Single continuous shift register (3 × IMG_WIDTH deep) that stores three rows of image pixels. Tap points at positions 0, IMG_WIDTH, and 2×IMG_WIDTH provide the three rows needed for 3×3 convolution.

### v2_conv2d.v
Complete 2D convolution engine with built-in line buffer. Taps 9 positions from the shift register to form a 3×3 window. All 9 multiplications happen in parallel (combinational). Includes pixel counter for valid output generation.

### v2_relu.v
ReLU activation function. Checks MSB (bit 19): if negative, output is clamped to zero; otherwise, value passes through. Single clock cycle latency.

### v2_pooling.v
2×2 Max Pooling module. Uses a line buffer to store one row of convolution outputs. Compares four values from a 2×2 block and outputs the maximum. Reduces feature map dimensions by half.

### v2_cnn_core.v
Pipeline wrapper that connects conv2d → relu → pooling. Parameterized by IMG_WIDTH and DATA_WIDTH.

### v2_cnn_top.v
Top-level module with AXI interfaces for Zynq integration:
- **AXI-Lite Slave**: Register-based control (start/done signals, 9 kernel weights)
- **AXI-Stream Slave**: Receives pixel data from DMA
- **AXI-Stream Master**: Sends processed results back to DMA

## AXI Register Map

| Offset | Register | Access | Description |
|--------|----------|--------|-------------|
| 0x00 | ctrl_reg | R/W | Bit 0 = start accelerator |
| 0x04 | status_reg | R | Bit 0 = processing done |
| 0x10 | weight[0] | R/W | Kernel weight (row0, col0) |
| 0x14 | weight[1] | R/W | Kernel weight (row0, col1) |
| 0x18 | weight[2] | R/W | Kernel weight (row0, col2) |
| 0x1C | weight[3] | R/W | Kernel weight (row1, col0) |
| 0x20 | weight[4] | R/W | Kernel weight (row1, col1) |
| 0x24 | weight[5] | R/W | Kernel weight (row1, col2) |
| 0x28 | weight[6] | R/W | Kernel weight (row2, col0) |
| 0x2C | weight[7] | R/W | Kernel weight (row2, col1) |
| 0x30 | weight[8] | R/W | Kernel weight (row2, col2) |

## Design Parameters

| Parameter | Value | Reason |
|-----------|-------|--------|
| Image size | 28×28 | MNIST dataset |
| Kernel size | 3×3 | Standard CNN kernel |
| Pixel width | 8-bit unsigned | Grayscale 0–255 |
| Weight width | 8-bit signed | Weights can be negative |
| Accumulator | 20-bit signed | Prevents overflow for 9 MACs |
| Clock frequency | 100 MHz | PYNQ-Z2 default |

## How to Build

### Prerequisites
- Xilinx Vivado 2018.1 or later
- PYNQ-Z2 board with SD card (PYNQ image v2.5+)
- PYNQ-Z2 board files installed in Vivado

### Step 1: Create Vivado Project
1. Open Vivado → Create Project → RTL Project
2. Select board: **PYNQ-Z2** (or part: `xc7z020clg400-1` with board files)
3. Add all files from `rtl/` as design sources
4. Add files from `testbench/` as simulation sources

### Step 2: Simulate (Optional)
1. Set any testbench as top in Simulation Sources
2. Run Behavioral Simulation
3. Verify outputs in Tcl Console

### Step 3: Package IP
1. Tools → Create and Package New IP → Package current project
2. Vivado auto-detects AXI-Lite and AXI-Stream interfaces
3. Click Package IP

### Step 4: Create Block Design
Use the provided Tcl script:
```tcl
source vivado_tcl/create_block_design.tcl
```
Or create manually following the block design architecture above.

### Step 5: Generate Bitstream
1. Create HDL wrapper for block design
2. Flow Navigator → Generate Bitstream
3. Wait 10–30 minutes

### Step 6: Deploy to PYNQ
1. Copy `.bit` and `.hwh` files to PYNQ board (same base name)
2. Open Jupyter notebook on PYNQ
3. Run `python/cnn_accelerator_test.py`

## Simulation Results

### MAC Unit
```
TEST 1: pixel=10, weight=3,  acc_out = 30  (expected 30)  ✅
TEST 2: accumulate 30+(5×4), acc_out = 50  (expected 50)  ✅
TEST 3: pixel=10, weight=-2, acc_out = -20 (expected -20) ✅
TEST 4: after clear,         acc_out = 0   (expected 0)   ✅
TEST 5: 3×3 all-ones kernel, acc_out = 45  (expected 45)  ✅
```

### Conv2D Engine
```
conv_out = 54 at time 155ns  (3×3 sum of top-left window)  ✅
conv_out = 63, 72, 81, 90   (sliding window outputs)      ✅
```

### Full Pipeline (conv → relu → pooling)
```
pooled_out = 126, 180, 198, 252  (max-pooled outputs)     ✅
```

### AXI Top Module
```
Weights written via AXI-Lite                               ✅
Pixels streamed via AXI-Stream                             ✅
Results received via AXI-Stream with TLAST                 ✅
Status register = 1 (done)                                 ✅
```

## Key Technical Concepts
- Parallel Processing (9 simultaneous multiplications)
- Pipelining (conv → relu → pool stages)
- AXI4-Lite Protocol (register-based control)
- AXI4-Stream Protocol (high-speed data streaming)
- Hardware-Software Co-Design (Verilog + Python)
- DMA (Direct Memory Access) for efficient data transfer

## Target Application
**Smart Traffic Monitoring System** — real-time vehicle detection and counting on edge devices using FPGA acceleration.

## Tools Used
- Xilinx Vivado 2018.1
- PYNQ-Z2 Board (Zynq-7020 FPGA)
- Verilog HDL
- Python (PYNQ framework)

## License
MIT License
