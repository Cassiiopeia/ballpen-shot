"""빈 홈 장면과 즐겨찾기 빈 티 그림(#1049): 어두운 잔디에 꽂힌 티와 공, 오른쪽 뒤 테두리 빛

만드는 법 (Blender 파이썬 모듈, Apple GPU): 준비는 update_ball_scene.py 와 같음 (글꼴 불필요)
  venv/bin/python tool/home_tee_scene.py assets/illustrations
출력: home_tee_ground.webp(티·잔디) · home_tee_ball.webp(공, 투명) · empty_tee.webp(빈 티, 투명)
공 자리(장면 대비 비율)는 실행 끝에 출력: home_tee_scene.dart 의 상수와 같아야 함
"""
import math
import os
import sys
import tempfile

import bpy
import numpy as np
from mathutils import Vector
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import update_ball_scene as ball_scene  # noqa: E402

SCENE_SIZE = (780, 1200)
# 바닥 그림은 옆으로 더 넓게: 장면보다 넓은 화면에서도 잔디가 끊기지 않음
GROUND_SIZE = (1248, 1200)
GROUND_HEIGHT = -2.55
SAMPLES = 192
# 낮은 시점: 카메라가 공보다 아래, 시선은 위로 (선이 그려질 하늘을 남김)
CAMERA_POSITION, CAMERA_TARGET, CAMERA_LENS = (0, -16, -0.9), (0, 0, 1.35), 70
# 배경 가장자리를 검게 (화면 비율이 달라 여백이 생겨도 잔디 끝이 보이지 않게)
SIDE_FADE_FRACTION = 0.14
BOTTOM_FADE_FRACTION = 0.07


def set_up_scene(size, camera_position, target, lens, is_transparent):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    world = bpy.data.worlds.new("world")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0, 0, 0, 1)
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    bpy.context.collection.objects.link(camera)
    camera.data.lens = lens
    # 폭을 바꿔도 크기가 같게 세로 기준
    camera.data.sensor_fit = "VERTICAL"
    camera.data.sensor_height = 36
    ball_scene.aim(camera, camera_position, Vector(target))
    scene.camera = camera
    scene.render.engine = "CYCLES"
    preferences = bpy.context.preferences.addons["cycles"].preferences
    preferences.compute_device_type = "METAL"
    preferences.get_devices()
    for device in preferences.devices:
        device.use = True
    scene.cycles.device = "GPU"
    scene.cycles.samples = SAMPLES
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.view_settings.view_transform = "Standard"
    scene.render.film_transparent = is_transparent
    if is_transparent:
        scene.render.image_settings.color_mode = "RGBA"


def render(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return Image.open(path)


def add_light(name, size_x, size_y, energy, position, target=(0, 0, 0), color=(1.0, 0.98, 0.96)):
    light = ball_scene.add_area_light(name, size_x, size_y, color)
    light.data.energy = energy
    ball_scene.aim(light, position, Vector(target))


def add_ball():
    ball = ball_scene.build_ball()
    material = ball_scene.make_material("ball", (0.72, 0.72, 0.71), 0.34, coat=0.55)
    ball_scene.add_micro_grain(material)
    ball.data.materials.append(material)
    return ball


def add_tee():
    """돌려 깎은 나무 티: 오목한 컵 > 잘록한 목 > 뾰족한 끝"""
    profile = [(0.001, -1.10), (0.20, -1.07), (0.34, -1.01), (0.40, -0.965), (0.43, -0.975), (0.425, -1.02),
               (0.34, -1.11), (0.23, -1.25), (0.175, -1.40), (0.15, -1.62), (0.14, -2.2), (0.13, -2.6), (0.001, -3.1)]
    segments = 128
    vertices = [(radius * math.cos(2 * math.pi * step / segments), radius * math.sin(2 * math.pi * step / segments), height)
                for radius, height in profile for step in range(segments)]
    faces = [(ring * segments + step, (ring + 1) * segments + step,
              (ring + 1) * segments + (step + 1) % segments, ring * segments + (step + 1) % segments)
             for ring in range(len(profile) - 1) for step in range(segments)]
    mesh = bpy.data.meshes.new("tee")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    for polygon in mesh.polygons:
        polygon.use_smooth = True
    tee = bpy.data.objects.new("tee", mesh)
    bpy.context.collection.objects.link(tee)
    material = ball_scene.make_material("tee", (0.36, 0.33, 0.27), 0.52)
    ball_scene.add_micro_grain(material)
    mesh.materials.append(material)


def fading_material(name, color, roughness, reach):
    """티에서 멀수록 검게 사라지는 무광 재질"""
    material = ball_scene.make_material(name, color, roughness)
    tree = material.node_tree
    shader = tree.nodes["Principled BSDF"]
    geometry = tree.nodes.new("ShaderNodeNewGeometry")
    flatten = tree.nodes.new("ShaderNodeVectorMath")
    flatten.operation = "MULTIPLY"
    flatten.inputs[1].default_value = (1, 1, 0)
    distance = tree.nodes.new("ShaderNodeVectorMath")
    distance.operation = "LENGTH"
    fade = tree.nodes.new("ShaderNodeMapRange")
    fade.inputs["From Min"].default_value = 0.6
    fade.inputs["From Max"].default_value = reach
    fade.inputs["To Min"].default_value = 1
    fade.inputs["To Max"].default_value = 0
    fade.clamp = True
    tree.links.new(geometry.outputs["Position"], flatten.inputs[0])
    tree.links.new(flatten.outputs[0], distance.inputs[0])
    tree.links.new(distance.outputs["Value"], fade.inputs["Value"])
    mix = tree.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    black, lit = [item for item in mix.inputs if item.type == "RGBA"]
    black.default_value = (0, 0, 0, 1)
    lit.default_value = (*color, 1)
    tree.links.new(fade.outputs["Result"], mix.inputs["Factor"])
    tree.links.new(next(item for item in mix.outputs if item.type == "RGBA"), shader.inputs["Base Color"])
    specular = tree.nodes.new("ShaderNodeMath")
    specular.operation = "MULTIPLY"
    specular.inputs[1].default_value = 0.25
    tree.links.new(fade.outputs["Result"], specular.inputs[0])
    tree.links.new(specular.outputs[0], shader.inputs["Specular IOR Level"])
    return material


def add_ground():
    """흙 바닥 + 잔디 잎 (고정 난수: 다시 만들어도 같은 그림)"""
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, GROUND_HEIGHT))
    bpy.context.object.data.materials.append(fading_material("soil", (0.012, 0.014, 0.012), 0.9, 6.0))
    random = np.random.default_rng(7)
    count = 26000
    radius = 6.5 * np.sqrt(random.random(count))
    angle = random.random(count) * 2 * math.pi
    x, y = radius * np.cos(angle), radius * np.sin(angle)
    height = 0.12 + 0.3 * random.random(count) ** 2
    half_width = 0.018 + 0.012 * random.random(count)
    lean = random.normal(0, 0.09, (count, 2))
    facing = random.random(count) * math.pi
    dx, dy = np.cos(facing) * half_width, np.sin(facing) * half_width
    ground = np.full(count, GROUND_HEIGHT)
    blades = np.zeros((count, 3, 3))
    blades[:, 0] = np.stack([x - dx, y - dy, ground], 1)
    blades[:, 1] = np.stack([x + dx, y + dy, ground], 1)
    blades[:, 2] = np.stack([x + lean[:, 0], y + lean[:, 1], ground + height], 1)
    mesh = bpy.data.meshes.new("grass")
    mesh.from_pydata(blades.reshape(-1, 3).tolist(), [], np.arange(count * 3).reshape(count, 3).tolist())
    bpy.context.collection.objects.link(bpy.data.objects.new("grass", mesh))
    mesh.materials.append(fading_material("blade", (0.09, 0.14, 0.07), 0.55, 5.5))


def add_scene_lights():
    # 오른쪽 뒤의 강한 테두리 빛 + 윗면을 살리는 빛, 앞은 약하게 (그림자 유지)
    add_light("rim", 0.9, 4.0, 760, (4.4, 2.6, 1.4), color=(0.92, 0.95, 1.0))
    add_light("crown", 2.2, 1.0, 90, (0.8, -0.6, 4.2))
    add_light("back", 2.0, 0.6, 120, (0.6, 4.5, 2.2), (0, 0, -0.6))
    add_light("key", 3.0, 3.0, 24, (-5.0, -4.0, 2.6))
    add_light("ground", 1.6, 1.6, 55, (2.6, 1.8, 0.2), (0, 0, GROUND_HEIGHT))


def render_scene_layer(work_folder, is_ball_layer):
    size = SCENE_SIZE if is_ball_layer else GROUND_SIZE
    set_up_scene(size, CAMERA_POSITION, CAMERA_TARGET, CAMERA_LENS, is_ball_layer)
    ball = add_ball()
    add_ground()
    add_tee()
    add_scene_lights()
    if is_ball_layer:
        # 티·잔디에 가린 부분은 비움
        for item in bpy.data.objects:
            if item.type == "MESH" and item != ball:
                item.is_holdout = True
    else:
        bpy.data.objects.remove(ball)
    return render(os.path.join(work_folder, f"scene_{int(is_ball_layer)}.png"))


def render_empty_tee(work_folder):
    set_up_scene((600, 600), (0, -12, 0.6), (0, 0, -1.55), 110, True)
    add_tee()
    add_light("rim", 0.35, 3.6, 420, (2.6, 1.0, -0.6), (0, 0, -1.8), color=(0.92, 0.95, 1.0))
    add_light("top", 1.0, 1.0, 45, (1.2, 0.6, 1.8), (0, 0, -1.0))
    add_light("key", 3.0, 3.0, 40, (-4.0, -4.0, 1.6), (0, 0, -1.6))
    return render(os.path.join(work_folder, "empty.png")).convert("RGBA")


def fade_ground_edges(image):
    """왼쪽·오른쪽·아래를 검게, 색은 무채색"""
    pixels = np.array(image.convert("L"), np.float32)
    height, width = pixels.shape
    across = np.clip(np.minimum(np.arange(width), np.arange(width)[::-1]) / (width * SIDE_FADE_FRACTION), 0, 1)
    down = np.clip(np.arange(height)[::-1] / (height * BOTTOM_FADE_FRACTION), 0, 1)
    faded = pixels * across[None, :] * down[:, None]
    return Image.fromarray(faded.astype(np.uint8)).convert("RGB")


def fade_tee_tip(image):
    """뾰족한 아래쪽만 투명하게 사라짐"""
    alpha = np.array(image.getchannel("A"), np.float32)
    rows = np.where(alpha.max(axis=1) > 0)[0]
    top, bottom = rows[0], rows[-1]
    start = top + (bottom - top) * 0.45
    ramp = np.clip((bottom - np.arange(alpha.shape[0])) / (bottom - start), 0, 1)
    image.putalpha(Image.fromarray((alpha * ramp[:, None]).astype(np.uint8)))
    return image


def main(output_folder):
    work_folder = tempfile.mkdtemp()
    fade_ground_edges(render_scene_layer(work_folder, False)).save(
        os.path.join(output_folder, "home_tee_ground.webp"), quality=90)
    ball = render_scene_layer(work_folder, True).convert("RGBA")
    box = ball.getchannel("A").getbbox()
    ball.crop(box).save(os.path.join(output_folder, "home_tee_ball.webp"), quality=92)
    tee = fade_tee_tip(render_empty_tee(work_folder))
    tee.crop(tee.getchannel("A").getbbox()).save(os.path.join(output_folder, "empty_tee.webp"), quality=90)
    width, height = SCENE_SIZE
    print("ball center", (box[0] + box[2]) / 2 / width, (box[1] + box[3]) / 2 / height,
          "size", (box[2] - box[0]) / width, (box[3] - box[1]) / height)


if __name__ == "__main__":
    main(sys.argv[1])
