"""렌더한 프레임 > 앱 에셋: 선 좌표(JSON), 영상, 첫·끝 장면

실행: python tool/intro_drive_export.py 프레임폴더 assets/illustrations  (ffmpeg 필요)
"""
import json, os, subprocess, sys
import numpy as np
from PIL import Image
folder, assets = sys.argv[1], sys.argv[2]
FPS, IMPACT, SETTLED, U = 60, 1.5, 180, 0.021335
MOVING_POINTS, SETTLED_POINTS = 32, 64
info = json.load(open(os.path.join(folder, 'info.json')))
W, H = Image.open(os.path.join(folder, 'a000.png')).size
end = info[-1]['rt']

def resample(path, count):
    p = np.array(path); at = np.linspace(0, len(p) - 1, count)
    return [round(float(v), 4) for x, y in zip(np.interp(at, range(len(p)), p[:, 0]) / W, np.interp(at, range(len(p)), p[:, 1]) / H) for v in (x, y)]

impact = int(IMPACT * FPS)
flying = info[impact + 1:]
data = {
    'framesPerSecond': FPS, 'firstLineFrame': impact + 1,
    'landingFrame': next(i for i, f in enumerate(info) if f['rt'] >= end - 1e-6),
    'flownShares': [round(f['rt'] / end, 4) for f in flying],
    'ballRadii': [round(float(np.clip(f['focal'] * U / f['head'][2], 7, 16)) / W, 5) for f in flying],
    'movingPaths': [resample(f['path'], MOVING_POINTS) for f in info[impact + 1:SETTLED]],
    'settledPath': resample(info[-1]['path'][:-1], SETTLED_POINTS),
}
json.dump(data, open(os.path.join(assets, 'intro_drive_path.json'), 'w'), separators=(',', ':'))

# 영상: 색 손질 > 타격 섬광 > 물러난 만큼 아래를 어둡게 (글자·선은 앱이 그림)
def ease(x):
    x = min(max(x, 0), 1); return x * x * (3 - 2 * x)

def graded(n):
    a = np.array(Image.open(os.path.join(folder, 'a%03d.png' % min(n, SETTLED))).convert('RGB'), np.float32) * np.array((1.05, 0.99, 0.94), np.float32)
    v = n / FPS - IMPACT
    down = np.clip((np.arange(H) / H - 0.68) / 0.27, 0, 1)
    a *= (1 - 0.86 * ease((v - 0.4) / 1.2) * down * down * (3 - 2 * down))[:, None, None]
    if 0 <= v < 0.14: a += 16 * (1 - v / 0.14)
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))

video = os.path.join(assets, 'intro_drive.mp4')
process = subprocess.Popen(['ffmpeg', '-y', '-loglevel', 'error', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{W}x{H}', '-r', str(FPS), '-i', '-',
    '-c:v', 'libx264', '-profile:v', 'high', '-preset', 'slower', '-crf', '24', '-maxrate', '5M', '-bufsize', '10M', '-pix_fmt', 'yuv420p',
    '-color_primaries', 'bt709', '-color_trc', 'bt709', '-colorspace', 'bt709', '-vf', 'scale=out_color_matrix=bt709', '-movflags', '+faststart', '-an', video], stdin=subprocess.PIPE)
settled = None
for n in range(len(info)):
    if n >= SETTLED:
        settled = settled or graded(SETTLED); frame = settled
    else:
        frame = graded(n)
    process.stdin.write(frame.tobytes())
process.stdin.close(); process.wait()
graded(0).save(os.path.join(assets, 'intro_drive_first.webp'), quality=86)
graded(SETTLED).save(os.path.join(assets, 'intro_drive_last.webp'), quality=86)
for name in ('intro_drive.mp4', 'intro_drive_path.json', 'intro_drive_first.webp', 'intro_drive_last.webp'):
    print(name, os.path.getsize(os.path.join(assets, name)))
