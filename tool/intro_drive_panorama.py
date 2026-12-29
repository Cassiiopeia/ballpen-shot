"""Poly Haven sunset_fairway 8K(CC0)에서 동물·전조등·붉은 흙 지움

실행: python tool/intro_drive_panorama.py sunset_fairway_8k.hdr 결과.hdr
좌표는 (4200, 1800)에서 잘라 본 그림 기준
"""
import sys
import bpy, numpy as np
from PIL import Image, ImageFilter
source_image = bpy.data.images.load(sys.argv[1])
W, H = source_image.size
pixels = np.empty(W * H * 4, np.float32)
source_image.pixels.foreach_get(pixels)
a = pixels.reshape(H, W, 4)[::-1, :, :3].copy()
def patch(box, offset, feather):
    x0, y0, x1, y1 = box; x0 += 4200; x1 += 4200; y0 += 1800; y1 += 1800
    dx, dy = offset
    mask = Image.new('L', (x1 - x0 + 4 * feather, y1 - y0 + 4 * feather), 0)
    mask.paste(255, (feather * 2 - feather // 2, feather * 2 - feather // 2, mask.width - feather * 2 + feather // 2, mask.height - feather * 2 + feather // 2))
    m = np.array(mask.filter(ImageFilter.GaussianBlur(feather / 2)), np.float32)[:, :, None] / 255
    X, Y = x0 - 2 * feather, y0 - 2 * feather
    target = a[Y:Y + m.shape[0], X:X + m.shape[1]]
    source = a[Y + dy:Y + dy + m.shape[0], X + dx:X + dx + m.shape[1]].copy()
    target[:] = target * (1 - m) + source * m
patch((682, 346, 768, 380), (0, 40), 8)
patch((776, 360, 805, 392), (-45, 16), 6)
patch((855, 368, 894, 402), (-55, 26), 6)
patch((822, 260, 896, 284), (-82, 0), 7)
# 붉은 흙: 지평선 아래에서 초록보다 붉은 곳을 잔디 색으로
region = a[2200:2900, 4200:6400]
clean = a[2500:2700, 4600:5000].reshape(-1, 3).mean(0); chroma = clean / clean.mean()
ratio = region[:, :, 0] / np.maximum(region[:, :, 1], 1e-6)
amount = np.clip((ratio - 0.72) / 0.16, 0, 1) * (region.mean(2) < 0.12)
amount = np.array(Image.fromarray((amount * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(3)), np.float32)[:, :, None] / 255
# 길(밝은 회색)은 남김
luminance = region.mean(2, keepdims=True)
amount *= (luminance < clean.mean() * 2.2)
region[:] = region * (1 - amount) + luminance * chroma * 0.94 * amount
# RGBE 직접 기록: Blender 저장은 밝기를 바꾸거나 비움
top = a.max(2)
mantissa, exponent = np.frexp(top)
scale = np.where(top > 1e-32, mantissa * 256 / np.maximum(top, 1e-32), 0)
rgbe = np.zeros((H, W, 4), np.uint8)
rgbe[:, :, :3] = np.clip(a * scale[:, :, None], 0, 255).astype(np.uint8)
rgbe[:, :, 3] = np.where(top > 1e-32, exponent + 128, 0).astype(np.uint8)
with open(sys.argv[2], 'wb') as f:
    f.write(b"#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y %d +X %d\n" % (H, W))
    f.write(rgbe.tobytes())
