"""첫 실행 영상 프레임: 공 클로즈업 > 타격 > 뒤로 물러나 골프장 (해 질 녘)

실행: python tool/intro_drive_scene.py 파노라마.hdr flight.json 출력폴더 2.0 0:181
- 파노라마: Poly Haven sunset_fairway 8K (CC0) 를 tool/intro_drive_panorama.py 로 손질한 것
- flight.json: dart run tool/intro_flight_samples.dart 출력에서 첫 '[[' 부터
- python 은 bpy 4.5 · numpy · pillow 가 있는 3.11
다음 단계: tool/intro_drive_export.py
"""
import json
import math
import os
import sys

import bpy
import numpy as np
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import update_ball_scene as ball_scene  # noqa: E402
from intro_drive_course import (CAPTURE, add_blades, blend_to_photo, course_shade, dusk_sky,  # noqa: E402
                                near_grass, principled, projected, world_setup)

PANORAMA_PATH, FLIGHT_PATH, OUT, SCALE, SPEC = sys.argv[1], sys.argv[2], sys.argv[3], float(sys.argv[4]), sys.argv[5]
# 공 반지름 (m), 공 중심: 티 위 (잔디 위로 공 지름 남짓)
U = 0.021335
BALL = Vector((0, 0, 3 * U))
SIZE = (int(540 * SCALE) // 2 * 2, int(1170 * SCALE) // 2 * 2)
SAMPLES = 24


def load_flight(path):
    text = open(path, encoding="utf-8").read()
    return json.loads(text[text.index("[["):])


FPS, IMPACT, SLOW_SPAN, SLOW, SPEEDUP = 60, 1.5, 0.1, 0.06, 2.2
PULL_SECONDS, SETTLED = 1.5, 180
END_CAMERA = Vector((0.0, -6.0, 2.6))
START_CAMERA = Vector((0.0, -0.42, 0.155))
FLIGHT = np.array(load_flight(FLIGHT_PATH))
FT = FLIGHT[:, 0]
FP = np.stack([FLIGHT[:, 1], FLIGHT[:, 3], FLIGHT[:, 2]], 1)

def smooth(x):
    x = min(max(x, 0), 1)
    return x * x * x * (x * (x * 6 - 15) + 10)

CLOCK = None  # (영상 시각, 비행 시각): 마지막 구도의 화면 속도로 정함

def flight_time(v):
    return 0.0 if v <= 0 else float(np.interp(v, *CLOCK))

def flight_point(rt):
    return BALL + Vector([float(np.interp(rt, FT, FP[:, i])) for i in range(3)])

LANDING = flight_point(FT[-1])
FLAG_SPOT = END_CAMERA + (LANDING - END_CAMERA) * (END_CAMERA.z / (END_CAMERA.z - LANDING.z))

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
    # 실제 비율: 머리 지름 = 공 지름의 0.31배(13mm), 기둥 4mm, 잔디 위 길이는 공 지름 안팎
    profile = [(0.001, -1.06), (0.14, -1.035), (0.24, -0.99), (0.30, -0.962), (0.312, -0.975), (0.305, -1.0),
               (0.22, -1.07), (0.13, -1.2), (0.10, -1.42), (0.095, -2.2), (0.09, -2.6), (0.001, -3.1)]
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


def driver():
    """상표 없는 드라이버 헤드 (단위: 공 반지름)"""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=96, ring_count=64)
    head = bpy.context.object; me = head.data
    face = 1.5
    for v in me.vertices:
        x, y, z = v.co
        nx, ny, nz = x * 2.7, y * 2.5, z * 1.45
        nz = max(nz, -0.75 - 0.05 * (x * x))
        if ny > face: ny = face
        if ny < 0: nz *= 1 - 0.28 * min(-ny / 2.5, 1)
        v.co = (nx, ny, nz)
    me.materials.append(principled("crown", (0.006, 0.006, 0.007), 0.14, 0.7))
    me.materials.append(principled("steel", (0.55, 0.56, 0.58), 0.2, 1.0))
    me.materials.append(principled("face", (0.045, 0.047, 0.05), 0.34, 0.9))
    for p in me.polygons:
        p.use_smooth = True
        if p.center.y > face - 0.03: p.material_index = 2
        elif p.center.y > face - 0.32: p.material_index = 1
    bpy.ops.mesh.primitive_cylinder_add(radius=0.2, depth=40, vertices=24)
    shaft = bpy.context.object; shaft.data.materials.append(principled("shaft", (0.03, 0.03, 0.035), 0.3, 0.9))
    direction = Vector((-0.62, -0.22, 0.75)).normalized()
    shaft.rotation_euler = direction.to_track_quat('Z', 'Y').to_euler()
    shaft.location = Vector((-2.3, 0.2, 0.5)) + direction * 20
    shaft.parent = head
    head.scale = (U, U, U)
    return head


def head_pose(v):
    """왼쪽 뒤에서 낮게 들어와 앞으로 빠짐: 한 프레임에 공 서너 개 거리라 흐린 자국으로만 보임"""
    impact = Vector((-2.6, -1.6, -0.9))
    velocity = Vector((110.0, 170.0, 0.0)) if v < 0 else Vector((-60.0, 210.0, 90.0))
    return BALL + (impact + velocity * v) * U, (0.0, -0.12, 0.2)


def flag():
    x, y = FLAG_SPOT.x, FLAG_SPOT.y
    bpy.ops.mesh.primitive_cylinder_add(radius=0.009, depth=0.62, location=(x, y, 0.31))
    bpy.context.object.data.materials.append(principled("pole", (0.8, 0.78, 0.7), 0.5))
    mesh = bpy.data.meshes.new("cloth")
    mesh.from_pydata([(x, y, 0.62), (x + 0.24, y, 0.56), (x, y, 0.50)], [], [(0, 1, 2)])
    mesh.materials.append(principled("cloth", (0.8, 0.6, 0.08), 0.6))
    bpy.context.collection.objects.link(bpy.data.objects.new("cloth", mesh))


def camera_at(t):
    """시각 > 위치, 방향, 렌즈, 시프트, 조리개, 물러남 비율"""
    v = t - IMPACT
    p = smooth(max(v, 0) / PULL_SECONDS) if v < 0 else smooth((v / PULL_SECONDS) ** 0.85)
    near = (START_CAMERA - BALL) * (1.55 - 0.55 * smooth(t / IMPACT))
    far = END_CAMERA - BALL
    length = math.exp(math.log(near.length) * (1 - p) + math.log(far.length) * p)
    offset = near.normalized().slerp(far.normalized(), p) * length
    location = BALL + offset
    yaw = 0.0
    pitch = math.radians(-6.5) * (1 - p)
    direction = Vector((-math.sin(yaw), math.cos(yaw), math.tan(pitch)))
    if v > PULL_SECONDS * 0.6:
        direction += Vector((0.0009 * math.sin(t * 2.3), 0, 0.0007 * math.sin(t * 3.1 + 1)))
    return location, direction, 62 + (30 - 62) * p, -0.10 * p, math.exp(math.log(2.0) * (1 - p) + math.log(11) * p), p


def build():
    # 사진 속 그린(파노라마 가로 0.6897)이 착지 방향에 오게
    fraction = 0.6897 - math.atan2(FLAG_SPOT.x, FLAG_SPOT.y - CAPTURE.y) / (2 * math.pi)
    set_up_scene(SIZE, END_CAMERA, (0, 100, END_CAMERA.z), 30, False)
    scene = bpy.context.scene
    camera = scene.camera
    camera.data.clip_start, camera.data.clip_end = 0.01, 5000
    camera.data.dof.use_dof = True
    yaw = (0.5 - fraction) * 2 * math.pi - math.pi / 2
    image = world_setup(PANORAMA_PATH, yaw)
    dusk_sky()
    bpy.ops.mesh.primitive_plane_add(size=900, location=(0, 0, 0))
    ground = projected("ground", image, yaw); course_shade(ground, FLAG_SPOT, END_CAMERA)
    bpy.context.object.data.materials.append(ground)
    bpy.context.object.visible_shadow = False
    add_blades(projected("blade", image, yaw, True)); course_shade(bpy.data.materials["blade"], FLAG_SPOT, END_CAMERA)
    near_grass()
    blends = [blend_to_photo(bpy.data.materials[n], ground) for n in ("leaf", "leaf2")]
    ball = add_ball(); ball.location = BALL; ball.scale = (U, U, U)
    add_tee(); tee = bpy.data.objects["tee"]; tee.scale = (U, U, U); tee.location = BALL
    flag()
    head = driver()
    # 공을 살리는 빛: 노을 쪽 뒤 테두리 + 부드러운 주광 + 훑는 빛
    add_light("rim", 0.12, 0.3, 1.6, (0.32, 0.3, 0.22), tuple(BALL), color=(1.0, 0.72, 0.5))
    add_light("key", 0.5, 0.5, 0.9, (-0.5, -0.45, 0.45), tuple(BALL), color=(0.82, 0.88, 1.0))
    add_light("sweep", 0.03, 0.4, 0.55, (0.25, -0.2, 0.25), tuple(BALL))
    sweep = bpy.data.objects["sweep"]
    scene.view_settings.exposure = 0.45
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.render.use_persistent_data = True
    scene.render.use_motion_blur = True; scene.render.motion_blur_shutter = 0.9
    random = np.random.default_rng(3); flecks = []
    fleck_material = principled("fleck", (0.07, 0.1, 0.03), 0.7)
    for i in range(90):
        size = (0.05 + 0.07 * random.random()) * U
        mesh = bpy.data.meshes.new("f"); mesh.from_pydata([(-size, 0, 0), (size, 0, 0), (0, 0, size * 2.6)], [], [(0, 1, 2)])
        mesh.materials.append(fleck_material)
        o = bpy.data.objects.new("fleck%d" % i, mesh); bpy.context.collection.objects.link(o)
        start = BALL + Vector(((random.random() - 0.5) * 0.9, random.random() - 0.3, -2.4)) * U
        velocity = Vector(((random.random() - 0.5) * 16, 4 + 16 * random.random(), 3 + 14 * random.random())) * U
        flecks.append((o, start, velocity, random.random() * 6))
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1)
    drop = bpy.context.object
    drop.data.materials.append(bpy.data.materials["dew"])
    for i in range(70):
        o = bpy.data.objects.new("spray%d" % i, drop.data); bpy.context.collection.objects.link(o)
        o.scale = ((0.02 + 0.035 * random.random()) * U,) * 3
        start = BALL + Vector(((random.random() - 0.5) * 2.4, random.random() - 0.3, -2.3)) * U
        velocity = Vector(((random.random() - 0.5) * 26, 2 + 14 * random.random(), 5 + 20 * random.random())) * U
        flecks.append((o, start, velocity, 0))
    bpy.data.objects.remove(drop)
    return scene, camera, ball, head, sweep, flecks, blends


def pose(frame, camera, ball, head, sweep, flecks, blends):
    """한 프레임의 값을 키프레임으로"""
    t = frame / FPS; v = t - IMPACT
    location, direction, lens, shift, stop, p = camera_at(t)
    for socket in blends:
        socket.default_value = smooth(p * 1.3); socket.keyframe_insert("default_value", frame=frame)
    camera.location = location
    camera.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
    camera.data.lens, camera.data.shift_y = lens, shift
    camera.data.dof.focus_distance = (location - BALL).length - U
    camera.data.dof.aperture_fstop = stop
    for key in ("location", "rotation_euler"): camera.keyframe_insert(key, frame=frame)
    for key in ("lens", "shift_y"): camera.data.keyframe_insert(key, frame=frame)
    for key in ("focus_distance", "aperture_fstop"): camera.data.dof.keyframe_insert(key, frame=frame)
    ball.location = flight_point(flight_time(v))

    squash = 0 < v <= SLOW_SPAN
    ball.scale = (U * (1.09 if squash else 1), U * (0.85 if squash else 1), U * (1.04 if squash else 1))
    ball.hide_render = v > 0.05
    for key in ("location", "scale", "hide_render"): ball.keyframe_insert(key, frame=frame)
    head.location, head.rotation_euler = head_pose(v)
    head.keyframe_insert("location", frame=frame); head.keyframe_insert("rotation_euler", frame=frame)
    for o in [head] + list(head.children):
        o.hide_render = True; o.keyframe_insert("hide_render", frame=frame)
    angle = math.radians(-70 + 140 * smooth(t / 1.25))
    sweep.location = BALL + Vector((0.3 * math.sin(angle), -0.3 * math.cos(angle), 0.18))
    sweep.rotation_euler = (BALL - sweep.location).to_track_quat('-Z', 'Y').to_euler()
    sweep.keyframe_insert("location", frame=frame); sweep.keyframe_insert("rotation_euler", frame=frame)
    shake = math.exp(-v * 11) * math.sin(v * 75) * 0.12 if v > 0 else 0
    tee = bpy.data.objects["tee"]
    tee.rotation_euler = (shake, shake * 0.6, 0); tee.keyframe_insert("rotation_euler", frame=frame)
    hop = 0.014 * math.sin(math.pi * v / 0.16) if 0 < v < 0.16 else 0
    tee.location = BALL + Vector((0, 0, hop)); tee.keyframe_insert("location", frame=frame)
    grass = bpy.data.objects["near"]
    grass.rotation_euler = (shake * 0.05, shake * 0.04, 0); grass.keyframe_insert("rotation_euler", frame=frame)
    for o, start, velocity, spin in flecks:
        age = max(v - 0.01, 0) * 0.8
        o.location = start + velocity * age + Vector((0, 0, -55 * U * age * age))
        o.rotation_euler = (spin * age * 8, spin, spin * age * 5)
        o.hide_render = not (0.01 < v < 0.34)
        for key in ("location", "rotation_euler", "hide_render"): o.keyframe_insert(key, frame=frame)


def screen(scene, camera, point):
    p = world_to_camera_view(scene, camera, point)
    return [p.x * SIZE[0], (1 - p.y) * SIZE[1], p.z]


def main():
    os.makedirs(OUT, exist_ok=True)
    scene, camera, ball, head, sweep, flecks, blends = build()
    frames = list(range(*map(int, SPEC.split(':')))) if ':' in SPEC else [int(n) for n in SPEC.split(',')]
    global CLOCK
    total = int(SECONDS * FPS)
    samples = np.linspace(0, FT[-1], 420)
    CLOCK = (np.array([0, 1.0]), np.array([0, 1.0]))
    pose(total - 1, camera, ball, head, sweep, flecks, blends)
    scene.frame_set(total - 1); bpy.context.view_layer.update()
    seen = np.array([screen(scene, camera, flight_point(r))[:2] for r in samples])
    step = np.linalg.norm(np.diff(seen, axis=0), axis=1)
    arc = np.concatenate([[0], np.cumsum(step)])
    apex = arc[int(np.argmin(seen[:, 1]))] / arc[-1]
    share = (arc[1:] + arc[:-1]) / 2 / arc[-1]
    speed = np.interp(share, [0, apex * 0.55, apex, min(apex + 0.12, 0.99), 1], [3.0, 1.1, 0.42, 0.62, 1.05])
    clock = np.concatenate([[0], np.cumsum(step / speed)])
    CLOCK = (clock * (3.2 / clock[-1]), samples)
    for frame in range(total): pose(frame, camera, ball, head, sweep, flecks, blends)
    info = []
    for frame in range(total):
        scene.frame_set(frame); bpy.context.view_layer.update()
        rt = min(flight_time(frame / FPS - IMPACT), FT[-1])
        info.append({"t": frame / FPS, "rt": rt,
                     "path": [screen(scene, camera, flight_point(r))[:2] for r in samples if r <= rt] + ([screen(scene, camera, flight_point(rt))[:2]] if rt > 0 else []),
                     "head": screen(scene, camera, flight_point(rt)),
                     "focal": camera.data.lens / 36 * SIZE[1]})
    json.dump(info, open(os.path.join(OUT, "info.json"), "w"))
    for frame in frames:
        scene.frame_set(frame)
        scene.cycles.samples = 18 if frame / FPS < IMPACT + 0.3 else 12
        scene.render.filepath = os.path.join(OUT, "a%03d.png" % frame)
        bpy.ops.render.render(write_still=True)
        print("FRAME", frame, flush=True)


if __name__ == "__main__":
    main()
