"""
PneumoniaMNIST INT8 training + export for Zynq-7020 CNN accelerator.
Matches the existing v2_cnn_top hardware: 28x28 input, 3x3 conv, ReLU, 2x2 maxpool.
"""
import os, json, numpy as np, torch, torch.nn as nn, torch.nn.functional as F
from torch.utils.data import DataLoader, TensorDataset
from medmnist import PneumoniaMNIST

OUT = "exports"
os.makedirs(OUT, exist_ok=True)
DEVICE = "cpu"   # CPU is fine for this tiny model

# ---- 1. Load PneumoniaMNIST (28x28 grayscale, binary classification)
print("Downloading PneumoniaMNIST...")
train_ds = PneumoniaMNIST(split="train", download=True, size=28)
val_ds   = PneumoniaMNIST(split="val",   download=True, size=28)
test_ds  = PneumoniaMNIST(split="test",  download=True, size=28)

def to_tensors(ds):
    X = np.stack([np.array(img, dtype=np.float32)/255.0 for img,_ in ds])
    y = np.array([int(lbl[0]) for _,lbl in ds], dtype=np.int64)
    return torch.from_numpy(X).unsqueeze(1), torch.from_numpy(y)

Xtr,ytr = to_tensors(train_ds)
Xva,yva = to_tensors(val_ds)
Xte,yte = to_tensors(test_ds)
print(f"Train {Xtr.shape}  Val {Xva.shape}  Test {Xte.shape}")

# ---- 2. Tiny CNN matching your hardware exactly
# Conv 3x3 (1->8 channels, no padding) -> ReLU -> MaxPool 2x2 -> FC -> 2 classes
class TinyCNN(nn.Module):
    def __init__(self):
        super().__init__()
        self.conv = nn.Conv2d(1, 8, kernel_size=3, padding=0, bias=True)
        self.pool = nn.MaxPool2d(2, 2)
        self.fc   = nn.Linear(8*13*13, 2, bias=True)
    def forward(self, x):
        x = F.relu(self.conv(x))
        x = self.pool(x)
        return self.fc(x.flatten(1))

model = TinyCNN().to(DEVICE)
opt = torch.optim.Adam(model.parameters(), lr=1e-3)
loader = DataLoader(TensorDataset(Xtr,ytr), batch_size=128, shuffle=True)

# ---- 3. Train
print("\nTraining...")
for ep in range(15):
    model.train(); tot=0; correct=0; loss_sum=0
    for xb,yb in loader:
        logits = model(xb)
        loss = F.cross_entropy(logits, yb)
        opt.zero_grad(); loss.backward(); opt.step()
        loss_sum += loss.item()*xb.size(0)
        correct += (logits.argmax(1)==yb).sum().item()
        tot += xb.size(0)
    model.eval()
    with torch.no_grad():
        va = (model(Xva).argmax(1)==yva).float().mean().item()
    print(f"  ep{ep+1:02d}  loss={loss_sum/tot:.4f}  train_acc={correct/tot:.4f}  val_acc={va:.4f}")

# FP32 test accuracy
model.eval()
with torch.no_grad():
    fp32_acc = (model(Xte).argmax(1)==yte).float().mean().item()
print(f"\nFP32 test accuracy: {fp32_acc:.4f}")

# ---- 4. INT8 symmetric per-tensor quantization
def sym_scale(t):
    m = t.detach().abs().max().item()
    return m/127.0 if m>0 else 1.0

# Get activation ranges from 256 calibration images
calib = Xtr[:256]
acts = {}
def hook(name):
    def f(m, i, o): acts[name] = o.detach()
    return f
h = model.conv.register_forward_hook(hook("conv_out"))
with torch.no_grad():
    _ = model(calib)
h.remove()

s_x  = sym_scale(calib)
s_w1 = sym_scale(model.conv.weight)
s_a1 = sym_scale(F.relu(acts["conv_out"]))
s_w2 = sym_scale(model.fc.weight)

def qsym(t,s): return torch.clamp(torch.round(t/s), -127, 127).to(torch.int8)

Wq1 = qsym(model.conv.weight.detach(), s_w1)
Bq1 = torch.clamp(torch.round(model.conv.bias.detach()/(s_x*s_w1)), -2**31, 2**31-1).to(torch.int32)
Wq2 = qsym(model.fc.weight.detach(), s_w2)
Bq2 = torch.clamp(torch.round(model.fc.bias.detach()/(s_a1*s_w2)), -2**31, 2**31-1).to(torch.int32)

# Requant multiplier (conv accumulator -> int8 activation)
M1_real = (s_x*s_w1)/s_a1
SHIFT = 24
M1_int = int(round(M1_real * (1<<SHIFT)))
print(f"\nQuant scales: s_x={s_x:.6f} s_w1={s_w1:.6f} s_a1={s_a1:.6f} s_w2={s_w2:.6f}")
print(f"M1_real={M1_real:.6f}  M1_int={M1_int}  SHIFT={SHIFT}")

# ---- 5. Bit-exact INT8 inference (golden reference for RTL sim)
def int8_infer(Xf):
    Xq = torch.clamp(torch.round(Xf/s_x), -127, 127).to(torch.int32)
    W = Wq1.to(torch.int32); B = Bq1.to(torch.int32)
    acc = F.conv2d(Xq.float(), W.float(), bias=B.float(), padding=0).to(torch.int32)
    a = (acc.to(torch.int64) * M1_int) >> SHIFT   # int64: avoid int32 wrap (acc*M1 > 2^31 when acc > 50,077)
    a = torch.clamp(a, 0, 127).to(torch.int32)
    a = F.max_pool2d(a.float(), 2, 2).to(torch.int32)
    flat = a.flatten(1)
    logits = flat @ Wq2.to(torch.int32).T + Bq2.to(torch.int32)
    return logits.argmax(1)

with torch.no_grad():
    int8_acc = (int8_infer(Xte)==yte).float().mean().item()
print(f"INT8 test accuracy: {int8_acc:.4f}  (drop = {(fp32_acc-int8_acc)*100:.2f} pp)")

# ---- 6. Export for Vivado/PYNQ
def hex_i8(v): return f"{(int(v) & 0xff):02x}"
def hex_i32(v): return f"{(int(v) & 0xffffffff):08x}"

# Conv weights: 8 filters * 9 weights = 72 lines, one int8 per line
with open(f"{OUT}/conv_weights.hex","w") as f:
    for k in range(Wq1.shape[0]):
        for r in range(3):
            for c in range(3):
                f.write(hex_i8(Wq1[k,0,r,c].item()) + "\n")

# Conv bias: 8 int32 values
with open(f"{OUT}/conv_bias.hex","w") as f:
    for k in range(Bq1.shape[0]):
        f.write(hex_i32(Bq1[k].item()) + "\n")

# FC weights and bias
with open(f"{OUT}/fc_weights.hex","w") as f:
    for o in range(Wq2.shape[0]):
        for i in range(Wq2.shape[1]):
            f.write(hex_i8(Wq2[o,i].item()) + "\n")
with open(f"{OUT}/fc_bias.hex","w") as f:
    for o in range(Bq2.shape[0]):
        f.write(hex_i32(Bq2[o].item()) + "\n")

# Test images as int8 binary
Xte_q = torch.clamp(torch.round(Xte/s_x), -127, 127).to(torch.int8).numpy()
Xte_q.tofile(f"{OUT}/test_images_int8.bin")
yte.numpy().astype(np.int32).tofile(f"{OUT}/test_labels.bin")

# First test image as Verilog hex file for RTL simulation (784 lines)
with open(f"{OUT}/test_image_0.hex","w") as f:
    for v in Xte_q[0].flatten():
        f.write(hex_i8(v) + "\n")

# Numpy arrays for PYNQ host script
np.save(f"{OUT}/Wq_conv.npy", Wq1.numpy())
np.save(f"{OUT}/Bq_conv.npy", Bq1.numpy())
np.save(f"{OUT}/Wq_fc.npy",   Wq2.numpy())
np.save(f"{OUT}/Bq_fc.npy",   Bq2.numpy())

# Metadata
meta = {
    "s_x": s_x, "s_w1": s_w1, "s_a1": s_a1, "s_w2": s_w2,
    "M1_int": M1_int, "SHIFT": SHIFT,
    "fp32_test_acc": fp32_acc, "int8_test_acc": int8_acc,
    "n_test": int(Xte.shape[0]),
}
with open(f"{OUT}/quant_meta.json","w") as f:
    json.dump(meta, f, indent=2)

print(f"\n✓ All exports in {OUT}\\")
print(f"  conv_weights.hex   ({Wq1.numel()} int8 values)")
print(f"  conv_bias.hex      ({Bq1.numel()} int32 values)")
print(f"  fc_weights.hex     ({Wq2.numel()} int8 values)")
print(f"  fc_bias.hex        ({Bq2.numel()} int32 values)")
print(f"  test_images_int8.bin  test_labels.bin")
print(f"  test_image_0.hex   (for RTL sim)")
print(f"  quant_meta.json    (scales + requant params)")