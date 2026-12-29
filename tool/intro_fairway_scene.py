"""첫 실행 장면 그림(#1049): 티 위의 공 바로 뒤 낮은 시점, 어두운 페어웨이 > 낮은 안개 속 나무숲·깃발

만드는 법 (Blender 파이썬 모듈, Apple GPU): 준비는 update_ball_scene.py 와 같음 (글꼴 불필요)
  venv/bin/python tool/intro_fairway_scene.py assets/illustrations
출력: intro_fairway.webp(티까지 있는 배경) · intro_ball.webp(공, 투명)
공 자리(화소)는 실행 끝에 출력: bs_fairway_stage.dart 의 상수와 같아야 함
"""
import math
import os
import sys
import tempfile

import bpy
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import home_tee_scene as home  # noqa: E402

SIZE = (1248, 1688)
LENS, DISTANCE, HEIGHT, SHIFT = 35, 13.7, 3.1, -0.14
home.SAMPLES = 128
FLAG = (30.0, 250.0)

def add_grass():
    g = home.GROUND_HEIGHT
    bpy.ops.mesh.primitive_plane_add(size=1200, location=(0, 0, g))
    bpy.context.object.data.materials.append(home.fading_material("soil", (0.016, 0.021, 0.016), 0.95, 150.0))
    rng = np.random.default_rng(11)
    count = 620000
    depth = -12 + 100 * rng.random(count) ** 1.9
    half = 8 + (depth + 13.7) * 0.62
    x = (rng.random(count) * 2 - 1) * half
    y = depth
    h = 0.09 + 0.20 * rng.random(count) ** 2
    w = 0.016 + 0.012 * rng.random(count)
    lean = rng.normal(0, 0.07, (count, 2)); face = rng.random(count) * math.pi
    dx, dy = np.cos(face) * w, np.sin(face) * w
    stripe = (np.floor((x + 1.8) / 3.6) % 2).astype(bool)
    for name, mask, color in (("blade_a", stripe, (0.085, 0.125, 0.070)), ("blade_b", ~stripe, (0.050, 0.078, 0.044))):
        n = int(mask.sum()); v = np.zeros((n, 3, 3))
        v[:, 0] = np.stack([x[mask] - dx[mask], y[mask] - dy[mask], np.full(n, g)], 1)
        v[:, 1] = np.stack([x[mask] + dx[mask], y[mask] + dy[mask], np.full(n, g)], 1)
        v[:, 2] = np.stack([x[mask] + lean[mask, 0], y[mask] + lean[mask, 1], g + h[mask]], 1)
        mesh = bpy.data.meshes.new(name); mesh.from_pydata(v.reshape(-1, 3).tolist(), [], np.arange(n * 3).reshape(n, 3).tolist())
        bpy.context.collection.objects.link(bpy.data.objects.new(name, mesh))
        mesh.materials.append(home.fading_material(name, color, 0.6, 85.0))

def emission(name, value):
    m = bpy.data.materials.new(name); m.use_nodes = True; t = m.node_tree
    t.nodes.remove(t.nodes["Principled BSDF"])
    e = t.nodes.new("ShaderNodeEmission"); e.inputs["Color"].default_value = (value, value, value * 1.05, 1)
    t.links.new(e.outputs[0], t.nodes["Material Output"].inputs["Surface"])
    return m

def add_flag():
    x, y = FLAG; g = home.GROUND_HEIGHT
    bpy.ops.mesh.primitive_cylinder_add(radius=0.13, depth=13, location=(x, y, g + 6.5))
    bpy.context.object.data.materials.append(emission("pole", 0.055))
    n = 16
    top = [(x + 4.4 * i / n, y, g + 13 - 0.9 * i / n + 0.22 * math.sin(i / n * 5.5)) for i in range(n + 1)]
    bottom = [(x + 4.4 * i / n, y, g + 10.2 + 0.5 * i / n + 0.22 * math.sin(i / n * 5.5)) for i in range(n + 1)]
    faces = [(i, i + 1, n + 2 + i, n + 1 + i) for i in range(n)]
    mesh = bpy.data.meshes.new("flag"); mesh.from_pydata(top + bottom, [], faces)
    bpy.context.collection.objects.link(bpy.data.objects.new("flag", mesh)); mesh.materials.append(emission("cloth", 0.075))

def add_treeline():
    g = home.GROUND_HEIGHT
    rng = np.random.default_rng(23)
    for layer, (distance, shade, tall) in enumerate(((520.0, 0.0085, 15.0), (390.0, 0.0042, 11.0))):
        points = []
        x = -230.0
        while x < 230.0:
            swell = 0.55 + 0.45 * math.sin(x / 41.0 + layer * 2.1) * math.sin(x / 17.0 + 1.3)
            height = tall * (0.25 + 0.75 * max(swell, 0.1)) * (0.7 + 0.6 * rng.random())
            # 깃발 둘레는 낮게 (깃발이 묻히지 않게)
            height *= 0.45 + 0.55 * min(abs(x - FLAG[0] * (distance + 13.7) / (FLAG[1] + 13.7)) / 45.0, 1.0)
            width = 2.0 + 3.2 * rng.random()
            count = int(260 * height / tall) + 60
            h = rng.random(count) ** 0.8 * height
            spread = width * np.sqrt(np.clip(1 - (h / height) ** 2, 0.04, 1))
            px = x + (rng.random(count) * 2 - 1) * spread
            points.extend(zip(px, np.full(count, distance) + rng.random(count) * 6, g + h))
            x += 1.6 + 2.6 * rng.random()
        v = []
        for px, py, pz in points:
            size = 0.55 + 0.9 * rng.random(); a = rng.random() * math.tau
            v += [(px + size * math.cos(a + k * math.tau / 3), py, pz + size * math.sin(a + k * math.tau / 3)) for k in range(3)]
        mesh = bpy.data.meshes.new("trees%d" % layer)
        mesh.from_pydata(v, [], [(i, i + 1, i + 2) for i in range(0, len(v), 3)])
        bpy.context.collection.objects.link(bpy.data.objects.new("trees%d" % layer, mesh))
        mesh.materials.append(emission("tree%d" % layer, shade))

def horizon_sky():
    t = bpy.context.scene.world.node_tree
    bg = t.nodes["Background"]
    coord = t.nodes.new("ShaderNodeTexCoord"); sep = t.nodes.new("ShaderNodeSeparateXYZ")
    t.links.new(coord.outputs["Generated"], sep.inputs[0])
    ramp = t.nodes.new("ShaderNodeValToRGB")
    els = ramp.color_ramp.elements
    els[0].position = 0.0; els[0].color = (0.014, 0.017, 0.022, 1)
    els[1].position = 0.17; els[1].color = (0, 0, 0, 1)
    mid = els.new(0.045); mid.color = (0.0055, 0.007, 0.010, 1)
    t.links.new(sep.outputs["Z"], ramp.inputs["Fac"])
    t.links.new(ramp.outputs["Color"], bg.inputs["Color"])

def build(is_ball):
    home.set_up_scene(SIZE, (0, -DISTANCE, HEIGHT), (0, 0, HEIGHT), LENS, is_ball)
    camera = bpy.context.scene.camera.data; camera.shift_y = SHIFT; camera.clip_end = 3000
    horizon_sky()
    ball = home.add_ball(); add_grass(); home.add_tee(); add_flag(); add_treeline()
    home.add_light("rim", 0.9, 4.0, 700, (4.4, 2.6, 1.4), color=(0.92, 0.95, 1.0))
    home.add_light("crown", 2.2, 1.0, 110, (0.8, -0.6, 4.2))
    home.add_light("key", 3.0, 3.0, 110, (-5.0, -5.0, 3.4))
    home.add_light("ground", 1.6, 1.6, 55, (2.6, 1.8, 0.2), (0, 0, home.GROUND_HEIGHT))
    return ball

def remove_ball():
    ball = next(o for o in bpy.data.objects if o.type == "MESH" and o.active_material and o.active_material.name.startswith("ball"))
    bpy.data.objects.remove(ball)


def add_fog(path):
    """낮은 안개: 지평선 둘레에 옅은 띠를 얼룩지게 겹침 (나무 밑동과 땅 경계를 섞음)"""
    bg = np.array(Image.open(path).convert("RGB"), np.float32)
    horizon = int(SIZE[1] * (0.5 + SHIFT))
    rows = np.arange(SIZE[1], dtype=np.float32) - (horizon + 14)
    band = np.exp(-(rows / np.where(rows < 0, 26.0, 62.0)) ** 2)
    random = np.random.default_rng(5)
    noise = Image.fromarray((random.random((9, 14)) * 255).astype(np.uint8)).resize(SIZE, Image.BICUBIC)
    alpha = (band[:, None] * (0.45 + 0.55 * np.array(noise, np.float32) / 255))[:, :, None] * 0.62
    bg = bg * (1 - alpha) + np.array((20, 23, 28), np.float32) * alpha
    # 어두운 단계 띠가 생기지 않게 미세 잡음
    bg += random.random(bg.shape[:2])[:, :, None] - 0.5
    return Image.fromarray(np.clip(bg + 0.5, 0, 255).astype(np.uint8))


def main(output_folder):
    work_folder = tempfile.mkdtemp()
    background_path = os.path.join(work_folder, "background.png")
    build(False)
    remove_ball()
    home.render(background_path)
    add_fog(background_path).save(os.path.join(output_folder, "intro_fairway.webp"), quality=86, method=6)
    ball = build(True)
    # 티·잔디에 가린 부분은 비움
    for item in bpy.data.objects:
        if item.type == "MESH" and item != ball:
            item.is_holdout = True
    image = home.render(os.path.join(work_folder, "ball.png")).convert("RGBA")
    box = image.getchannel("A").getbbox()
    image.crop(box).save(os.path.join(output_folder, "intro_ball.webp"), quality=92, method=6)
    print("ball box", box)


if __name__ == "__main__":
    main(sys.argv[1])
