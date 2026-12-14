"""Generate golden reference matching RTL exactly."""
import json, numpy as np, torch, torch.nn.functional as F

meta = json.load(open("exports/quant_meta.json"))
Xte  = np.fromfile("exports/test_images_int8.bin", dtype=np.int8).reshape(-1,1,28,28)
Wq1  = np.load("exports/Wq_conv.npy")
Bq1  = np.load("exports/Bq_conv.npy")

M1 = int(meta["M1_int"])
SH = int(meta["SHIFT"])

img = torch.from_numpy(Xte[0:1].astype(np.int32))
W   = torch.from_numpy(Wq1[0:1].astype(np.int32))
B   = torch.from_numpy(Bq1[0:1].astype(np.int32))

acc = F.conv2d(img.float(), W.float(), bias=B.float(), padding=0).to(torch.int32)
print("Conv shape:", acc.shape, "Range:", acc.min().item(), acc.max().item())

scaled = (acc.to(torch.int64) * M1) >> SH   # int64: avoid int32 wrap
relu_out = torch.clamp(scaled, 0, 127).to(torch.int32)
print("REQUANT range:", relu_out.min().item(), relu_out.max().item())

# Print first 30 requant values in raster order (matches RTL streaming)
flat_requant = relu_out[0,0].flatten().numpy()
print("Requant first 30 (raster):", flat_requant[:30].tolist())

# Print row 0 and row 1
print("Row 0 (26 cols):", relu_out[0,0,0,:].numpy().tolist())
print("Row 1 (26 cols):", relu_out[0,0,1,:].numpy().tolist())

pooled = F.max_pool2d(relu_out.float(), 2, 2).to(torch.int32)
pool_flat = pooled.flatten().numpy().astype(np.int32)
print("Pool first 13:", pool_flat[:13].tolist())

with open("exports/golden_pool_image0_filter0.hex","w") as f:
    for v in pool_flat:
        f.write(f"{(int(v) & 0xffffffff):08x}\n")

print(f"Sum: {pool_flat.sum()}")