"""새 버전 안내 영상(#1045): 어둠 속 골프공을 빛 한 줄기가 훑고, 공에 "Ball Pin Shot" 인쇄

만드는 법 (Blender 파이썬 모듈 + ffmpeg, Apple GPU):
  uv venv --python 3.11 venv && VIRTUAL_ENV=venv uv pip install bpy==4.5.18 pillow==11.3.0 numpy==1.26.4
  글꼴: Cormorant Garamond (SIL OFL 1.1) > 같은 폴더에 Cormorant.ttf 로 저장
    github.com/google/fonts/ofl/cormorantgaramond/CormorantGaramond[wght].ttf
  venv/bin/python update_ball_scene.py frames 0:84
  ffmpeg -framerate 30 -i frames/%03d.png -an -c:v libx264 -preset veryslow -crf 17 \\
    -profile:v high -level 3.1 -pix_fmt yuv420p -movflags +faststart assets/illustrations/update_ball.mp4
  frames/000.png·083.png > assets/illustrations/update_ball_first.webp·update_ball_last.webp (품질 92)

실행: python update_ball_scene.py <저장 폴더> <시작:끝 프레임 | 진행값 0..1 쉼표 목록> [폭] [높이] [표본 수]
"""
import math
import os
import sys
import tempfile

import bpy
import numpy as np
from mathutils import Euler, Vector
from PIL import Image, ImageDraw, ImageFont

FRAME_COUNT = 84
RELAX_STEPS = 400  # 2.8초 @30fps
BALL_RADIUS = 1.0
# 공에 찍는 글씨 (Cormorant Garamond, SIL OFL 1.1)
PRINT_TEXT = "Ball Pin Shot"
PRINT_FONT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "Cormorant.ttf")
PRINT_WEIGHT = 700  # 이 글꼴의 가장 굵은 값
PRINT_STROKE = 4  # 더 두껍게: 글자 테두리에 덧칠 (글자 크기 260 기준 픽셀)
PRINT_TRACKING = 0.03  # 글자 간격 (글자 크기 대비)
PRINT_WIDTH = 0.50  # 공 지름 대비 글씨 폭
PRINT_OFFSET = (-0.14, -0.06)  # 화면에서 글씨 중심: 공 중심 기준, 반지름 배수 (오른쪽 +, 위 +)
PRINT_BOW = 0.07  # 글줄이 휘는 정도 (공 반지름 대비)
BALL_ZOOM = 1.25  # 화면에서 공 크기
AIM_HEIGHT = 0.08  # 클수록 공이 아래로
FRAME_COUNT = 84  # 2.8초 @30fps
RELAX_STEPS = 400  # 딤플 간격을 고르게 하는 반복 수
DIMPLE_FREQUENCY = 6  # 정이십면체 분할 > 딤플 362개
DIMPLE_DEPTH = 0.017  # 반지름 대비
DIMPLE_FILL = 0.478  # 이웃 간격 대비 딤플 반지름
FINAL_ROTATION = (math.radians(14), 0.0, 0.0)
APP_ACCENT = (0.456, 0.887, 0.038)  # #B4F237 (선형 색공간)


def dimple_centers():
    """정이십면체 면을 잘게 나눈 꼭짓점 > 고르게 퍼진 딤플 중심"""
    golden = (1 + 5 ** 0.5) / 2
    corners = []
    for first in (-1, 1):
        for second in (-golden, golden):
            corners += [(0, first, second), (first, second, 0), (second, 0, first)]
    corners = np.array(corners, float)
    corners /= np.linalg.norm(corners, axis=1)[:, None]
    edge = np.sort(np.linalg.norm(corners[:, None] - corners[None], axis=2)[0])[1]
    near = lambda a, b: abs(np.linalg.norm(corners[a] - corners[b]) - edge) < 1e-3
    faces = [(a, b, c) for a in range(12) for b in range(a + 1, 12) for c in range(b + 1, 12)
             if near(a, b) and near(b, c) and near(a, c)]
    points = {}
    for a, b, c in faces:
        for i in range(DIMPLE_FREQUENCY + 1):
            for j in range(DIMPLE_FREQUENCY + 1 - i):
                k = DIMPLE_FREQUENCY - i - j
                point = corners[a] * i + corners[b] * j + corners[c] * k
                point /= np.linalg.norm(point)
                points[tuple(np.round(point, 4))] = point
    return relax(np.array(list(points.values())))


def relax(points):
    """이웃끼리 밀어내 간격을 고르게 (붙어서 찌그러지는 딤플 방지)"""
    reach = 1.35 * math.sqrt(4 * math.pi / len(points))
    for step in range(RELAX_STEPS):
        offsets = points[:, None] - points[None]
        distances = np.linalg.norm(offsets, axis=2)
        np.fill_diagonal(distances, np.inf)
        push = np.clip(reach - distances, 0, None) / distances
        points = points + (offsets * push[..., None]).sum(axis=1) * 0.08 * (1 - step / RELAX_STEPS)
        points /= np.linalg.norm(points, axis=1)[:, None]
    return points


def build_ball():
    """촘촘한 구의 꼭짓점을 딤플 모양으로 눌러 넣음 (실제 기하)"""
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=9, radius=BALL_RADIUS)
    ball = bpy.context.object
    mesh = ball.data
    coordinates = np.empty(len(mesh.vertices) * 3, np.float32)
    mesh.vertices.foreach_get("co", coordinates)
    coordinates = coordinates.reshape(-1, 3)
    directions = coordinates / np.linalg.norm(coordinates, axis=1)[:, None]
    centers = dimple_centers().astype(np.float32)
    angles = np.arccos(np.clip(centers @ centers.T, -1, 1))
    np.fill_diagonal(angles, np.inf)
    spacing = angles.min()
    nearest = np.empty(len(directions), np.float32)
    for start in range(0, len(directions), 40000):
        chunk = directions[start:start + 40000]
        nearest[start:start + 40000] = np.max(chunk @ centers.T, axis=1)
    ratio = np.arccos(np.clip(nearest, -1, 1)) / (spacing * DIMPLE_FILL)
    inside = np.clip(1 - ratio ** 2, 0, 1)
    # 바닥은 평평하고 테두리는 또렷하되 둥글게
    depth = DIMPLE_DEPTH * inside ** 1.15
    mesh.vertices.foreach_set("co", (directions * (BALL_RADIUS - depth)[:, None]).ravel())
    mesh.update()
    bpy.ops.object.shade_smooth()
    return ball


def make_material(name, color, roughness, coat=0.0):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    shader = material.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Coat Weight"].default_value = coat
    shader.inputs["Coat Roughness"].default_value = 0.06
    return material


def add_micro_grain(material):
    """우레탄 겉면의 아주 잔 결"""
    tree = material.node_tree
    noise = tree.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 90
    coordinate = tree.nodes.new("ShaderNodeTexCoord")
    tree.links.new(coordinate.outputs["Object"], noise.inputs["Vector"])
    bump = tree.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.06
    bump.inputs["Distance"].default_value = 0.02
    tree.links.new(noise.outputs["Fac"], bump.inputs["Height"])
    tree.links.new(bump.outputs["Normal"], tree.nodes["Principled BSDF"].inputs["Normal"])


def draw_print_image(path):
    """글씨 모양 (흰 글자 = 잉크)"""
    size = 260
    font = ImageFont.truetype(PRINT_FONT, size)
    font.set_variation_by_axes([PRINT_WEIGHT])
    tracking = size * PRINT_TRACKING
    width = sum(font.getlength(letter) for letter in PRINT_TEXT) + tracking * (len(PRINT_TEXT) - 1)
    image = Image.new("L", (int(width) + 40, int(size * 1.5)), 0)
    pen = ImageDraw.Draw(image)
    position = 20.0
    for index, letter in enumerate(PRINT_TEXT):
        pen.text((position, size), letter, font=font, fill=255, anchor="ls", stroke_width=PRINT_STROKE, stroke_fill=255)
        # 글자 쌍 간격 보정(커닝) + 고른 자간
        following = PRINT_TEXT[index + 1:index + 2]
        position += font.getlength(letter + following) - font.getlength(following) + tracking
    # 글자 테두리에 맞춰 자름
    image = image.crop(image.getbbox())
    padded = Image.new("L", (image.width + 16, image.height + 16), 0)
    padded.paste(image, (8, 8))
    padded.save(path)
    return padded.size


def add_print_coordinates(ball, camera, aspect):
    """꼭짓점마다 글씨 그림 좌표: 마지막 장면의 카메라에서 본 평면 투영 (화면에서 글자가 곧고 고름)"""
    bpy.context.view_layer.update()
    to_camera = np.array(camera.matrix_world.inverted(), np.float32)
    rotation = np.array(Euler(FINAL_ROTATION).to_matrix(), np.float32)
    mesh = ball.data
    coordinates = np.empty(len(mesh.vertices) * 3, np.float32)
    mesh.vertices.foreach_get("co", coordinates)
    world = coordinates.reshape(-1, 3) @ rotation.T
    seen = world @ to_camera[:3, :3].T + to_camera[:3, 3]
    screen = seen[:, :2] / -seen[:, 2:3]
    center = to_camera[:3, 3]
    radius = BALL_RADIUS / math.sqrt(float(center @ center) - BALL_RADIUS ** 2)
    middle = center[:2] / -center[2] + np.array(PRINT_OFFSET, np.float32) * radius
    width = 2 * radius * PRINT_WIDTH
    # 곡면의 완만한 휨: 가장자리로 갈수록 살짝 좁아지고, 내려다본 적도처럼 양끝이 조금 올라감
    offset = screen - middle
    ratio = np.clip(offset[:, 0] / radius, -0.98, 0.98)
    offset = np.stack([np.arcsin(ratio) * radius, offset[:, 1] - radius * PRINT_BOW * ratio ** 2], axis=1)
    uv = 0.5 + offset / np.array((width, width * aspect), np.float32)
    toward = np.array(camera.location, np.float32)
    toward /= np.linalg.norm(toward)
    uv[world @ toward < 0.2] = -10  # 옆·뒷면에는 찍지 않음
    attribute = mesh.attributes.new("print_uv", "FLOAT2", "POINT")
    attribute.data.foreach_set("vector", uv.astype(np.float32).ravel())


def add_print(ball, material, camera):
    """무광 검정 잉크를 겉면 재질에 섞음"""
    path = os.path.join(tempfile.mkdtemp(), "print.png")
    width, height = draw_print_image(path)
    add_print_coordinates(ball, camera, height / width)
    tree = material.node_tree
    shader = tree.nodes["Principled BSDF"]
    coordinate = tree.nodes.new("ShaderNodeAttribute")
    coordinate.attribute_name = "print_uv"
    texture = tree.nodes.new("ShaderNodeTexImage")
    texture.image = bpy.data.images.load(path)
    texture.image.colorspace_settings.name = "Non-Color"
    texture.extension = "CLIP"
    texture.interpolation = "Cubic"
    tree.links.new(coordinate.outputs["Vector"], texture.inputs["Vector"])

    def blend(socket_name, plain, inked, kind="FLOAT"):
        mix = tree.nodes.new("ShaderNodeMix")
        mix.data_type = kind
        tree.links.new(texture.outputs["Color"], mix.inputs["Factor"])
        first, second = [item for item in mix.inputs if item.name in ("A", "B") and item.type == ("RGBA" if kind == "RGBA" else "VALUE")]
        first.default_value, second.default_value = plain, inked
        output = next(item for item in mix.outputs if item.type == ("RGBA" if kind == "RGBA" else "VALUE"))
        tree.links.new(output, shader.inputs[socket_name])

    blend("Base Color", tuple(shader.inputs["Base Color"].default_value), (0.0035, 0.0035, 0.004, 1), "RGBA")
    blend("Roughness", shader.inputs["Roughness"].default_value, 0.6)
    blend("Coat Weight", shader.inputs["Coat Weight"].default_value, 0.04)
    blend("Specular IOR Level", 0.5, 0.15)


def add_area_light(name, size_x, size_y, color):
    data = bpy.data.lights.new(name, "AREA")
    data.shape = "RECTANGLE"
    data.size, data.size_y = size_x, size_y
    data.color = color
    light = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(light)
    return light


def aim(obj, position, target=Vector((0, 0, 0))):
    obj.location = position
    obj.rotation_euler = (target - Vector(position)).to_track_quat("-Z", "Y").to_euler()


def orbit(azimuth_degrees, height, distance):
    """방위각 0 = 카메라 쪽(-Y), 음수 = 왼쪽"""
    angle = math.radians(azimuth_degrees)
    return (distance * math.sin(angle), -distance * math.cos(angle), height)


def ease(value):
    return value * value * (3 - 2 * value)


def build_scene(width, height, samples):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    ball = build_ball()
    material = make_material("ball", (0.72, 0.72, 0.71), 0.34, coat=0.55)
    add_micro_grain(material)
    ball.data.materials.append(material)

    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    bpy.context.collection.objects.link(camera)
    camera.data.lens = 100 * BALL_ZOOM
    aim(camera, (0, -10.4, 2.1), Vector((0, 0, AIM_HEIGHT)))
    scene.camera = camera
    add_print(ball, material, camera)

    world = bpy.data.worlds.new("world")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0, 0, 0, 1)

    lights = {
        "key": add_area_light("key", 1.5, 3.4, (1.0, 0.98, 0.96)),
        "accent": add_area_light("accent", 0.14, 3.2, APP_ACCENT),
        "top": add_area_light("top", 2.6, 2.6, (0.9, 0.93, 1.0)),
    }
    aim(lights["accent"], orbit(148, 0.7, 3.6))

    scene.render.engine = "CYCLES"
    preferences = bpy.context.preferences.addons["cycles"].preferences
    preferences.compute_device_type = "METAL"
    preferences.get_devices()
    for device in preferences.devices:
        device.use = True
    scene.cycles.device = "GPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = width, height
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.render.image_settings.file_format = "PNG"
    scene.render.dither_intensity = 1.0
    return scene, ball, lights


def pose(ball, lights, progress):
    """0 = 가장자리만, 1 = 빛이 앞 왼쪽에 머문 마지막 모습"""
    sweep = ease(progress)
    # 주광 하나가 뒤 왼쪽 > 앞 왼쪽 위로 돎 (광원이 둘이면 그늘 경계가 각져 보임)
    aim(lights["key"], orbit(-172 + 137 * sweep, 0.4 + 1.9 * sweep, 4.2))
    lights["key"].data.energy = 55 + 150 * sweep
    lights["accent"].data.energy = 62 - 26 * sweep
    # 그늘이 완전히 죽지 않을 만큼의 정면 보조광
    aim(lights["top"], (0.6, -5.0, 0.4))
    lights["top"].data.energy = 0.3 + 5.0 * sweep
    ball.rotation_euler = (FINAL_ROTATION[0], 0, math.radians(-16 + 16 * sweep))


def main():
    folder = sys.argv[1]
    width = int(sys.argv[3]) if len(sys.argv) > 3 else 750
    height = int(sys.argv[4]) if len(sys.argv) > 4 else 940
    samples = int(sys.argv[5]) if len(sys.argv) > 5 else 128
    scene, ball, lights = build_scene(width, height, samples)
    if ":" in sys.argv[2]:
        first, last = (int(value) for value in sys.argv[2].split(":"))
        steps = [(index, index / (FRAME_COUNT - 1)) for index in range(first, last)]
    else:
        steps = [(int(float(value) * 100), float(value)) for value in sys.argv[2].split(",")]
    for index, progress in steps:
        pose(ball, lights, progress)
        scene.render.filepath = f"{folder}/{index:03d}.png"
        bpy.ops.render.render(write_still=True)
        print("DONE", index, flush=True)


if __name__ == "__main__":
    main()
