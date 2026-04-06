"""
CNN Hardware Accelerator - PYNQ Control Code
Board: PYNQ-Z2 (Zynq-7020)
Description: Loads CNN overlay, sends test image through FPGA accelerator,
             compares results with CPU implementation.
"""

from pynq import Overlay, allocate
import numpy as np
import time

# =============================================
# Step 1: Load the overlay (bitstream + hwh)
# =============================================
ol = Overlay("/home/xilinx/jupyter_notebooks/cnn_overlay.bit")
print("Overlay loaded successfully!")

# =============================================
# Step 2: Get handles to DMA and CNN IP
# =============================================
dma = ol.axi_dma_0
cnn_ip = ol.v2_cnn_top_0

# =============================================
# Step 3: Define kernel weights (3x3 all-ones for testing)
# =============================================
weights = [1, 1, 1,
           1, 1, 1,
           1, 1, 1]

# Write weights to CNN IP registers
weight_offsets = [0x10, 0x14, 0x18, 0x1C, 0x20, 0x24, 0x28, 0x2C, 0x30]
for i in range(9):
    cnn_ip.write(weight_offsets[i], weights[i])

print("Kernel weights loaded!")

# Verify weights
for i in range(9):
    val = cnn_ip.read(weight_offsets[i])
    print(f"  Weight[{i}] = {val}")

# =============================================
# Step 4: Create a test image (28x28)
# =============================================
IMG_WIDTH = 28
IMG_HEIGHT = 28
TOTAL_PIXELS = IMG_WIDTH * IMG_HEIGHT

# Simple test image: gradient from 0 to 255
test_image = np.zeros(TOTAL_PIXELS, dtype=np.uint32)
for i in range(TOTAL_PIXELS):
    test_image[i] = i % 256

print(f"Test image created: {IMG_WIDTH}x{IMG_HEIGHT}, {TOTAL_PIXELS} pixels")

# =============================================
# Step 5: Allocate DMA buffers
# =============================================
input_buffer = allocate(shape=(TOTAL_PIXELS,), dtype=np.uint32)

OUTPUT_SIZE = 200
output_buffer = allocate(shape=(OUTPUT_SIZE,), dtype=np.uint32)

for i in range(TOTAL_PIXELS):
    input_buffer[i] = test_image[i]

print("DMA buffers allocated!")

# =============================================
# Step 6: Start CNN accelerator
# =============================================
cnn_ip.write(0x00, 1)
print("Accelerator started!")

# =============================================
# Step 7: Run DMA transfers
# =============================================
start_time = time.time()

dma.sendchannel.transfer(input_buffer)
dma.recvchannel.transfer(output_buffer)

dma.sendchannel.wait()
dma.recvchannel.wait()

fpga_time = time.time() - start_time

print(f"DMA transfer complete!")
print(f"FPGA processing time: {fpga_time*1000:.2f} ms")

# =============================================
# Step 8: Check status and read results
# =============================================
status = cnn_ip.read(0x04)
print(f"Status register: {status} (1 = done)")

print("\nFirst 10 outputs from FPGA:")
for i in range(min(10, OUTPUT_SIZE)):
    val = output_buffer[i]
    if val >= 2**31:
        val = val - 2**32
    print(f"  output[{i}] = {val}")

# =============================================
# Step 9: Compare with CPU (NumPy)
# =============================================
img_2d = np.array(test_image[:TOTAL_PIXELS], dtype=np.float32).reshape(IMG_HEIGHT, IMG_WIDTH)
kernel = np.ones((3, 3), dtype=np.float32)

start_time = time.time()
conv_out = np.zeros((IMG_HEIGHT-2, IMG_WIDTH-2))
for r in range(IMG_HEIGHT-2):
    for c in range(IMG_WIDTH-2):
        conv_out[r, c] = np.sum(img_2d[r:r+3, c:c+3] * kernel)

relu_out = np.maximum(conv_out, 0)

pool_h = (IMG_HEIGHT-2) // 2
pool_w = (IMG_WIDTH-2) // 2
pool_out = np.zeros((pool_h, pool_w))
for r in range(pool_h):
    for c in range(pool_w):
        pool_out[r, c] = np.max(relu_out[r*2:r*2+2, c*2:c*2+2])

cpu_time = time.time() - start_time

print(f"\nCPU processing time: {cpu_time*1000:.2f} ms")
print(f"Speedup: {cpu_time/fpga_time:.1f}x faster on FPGA")

print("\nFirst 10 CPU pooled outputs:")
cpu_flat = pool_out.flatten()
for i in range(min(10, len(cpu_flat))):
    print(f"  cpu_output[{i}] = {int(cpu_flat[i])}")

# =============================================
# Step 10: Clean up
# =============================================
input_buffer.close()
output_buffer.close()
print("\nDone!")
