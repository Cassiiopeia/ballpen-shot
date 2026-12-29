"""첫 실행 영상의 골프장: 파노라마(HDRI) 하늘과 바닥, 잔디, 이슬, 깎은 결 (intro_drive_scene.py 가 씀)"""
import math

import bpy
import numpy as np
from mathutils import Vector

# 사진을 찍은 자리로 보는 점 (m): 바닥에 사진을 투영하는 기준
CAPTURE = Vector((0, -4.0, 2.6))


def world_setup(path, yaw):
    world = bpy.context.scene.world
    tree = world.node_tree
    coord = tree.nodes.new("ShaderNodeTexCoord")
    mapping = tree.nodes.new("ShaderNodeMapping")
    mapping.inputs["Rotation"].default_value = (0, 0, yaw)
    env = tree.nodes.new("ShaderNodeTexEnvironment")
    env.image = bpy.data.images.load(path)
    tree.links.new(coord.outputs["Generated"], mapping.inputs["Vector"])
    tree.links.new(mapping.outputs[0], env.inputs["Vector"])
    tree.links.new(env.outputs["Color"], tree.nodes["Background"].inputs["Color"])
    tree.nodes["Background"].inputs["Strength"].default_value = 1
    return env.image


def projected(name, image, yaw, gain_attribute=False):
    """촬영점에서 본 방향으로 HDRI를 읽는 발광 재질: 배경 사진과 색이 그대로 이어짐"""
    m = bpy.data.materials.new(name); m.use_nodes = True
    tree = m.node_tree; tree.nodes.clear()
    geometry = tree.nodes.new("ShaderNodeNewGeometry")
    offset = tree.nodes.new("ShaderNodeVectorMath"); offset.operation = "SUBTRACT"
    offset.inputs[1].default_value = CAPTURE
    mapping = tree.nodes.new("ShaderNodeMapping"); mapping.inputs["Rotation"].default_value = (0, 0, yaw)
    env = tree.nodes.new("ShaderNodeTexEnvironment"); env.image = image
    emission = tree.nodes.new("ShaderNodeEmission")
    out = tree.nodes.new("ShaderNodeOutputMaterial")
    tree.links.new(geometry.outputs["Position"], offset.inputs[0])
    tree.links.new(offset.outputs[0], mapping.inputs["Vector"])
    tree.links.new(mapping.outputs[0], env.inputs["Vector"])
    color = env.outputs["Color"]
    if gain_attribute:
        attribute = tree.nodes.new("ShaderNodeAttribute"); attribute.attribute_name = "gain"
        multiply = tree.nodes.new("ShaderNodeVectorMath"); multiply.operation = "MULTIPLY"
        tree.links.new(color, multiply.inputs[0]); tree.links.new(attribute.outputs["Vector"], multiply.inputs[1])
        color = multiply.outputs[0]
    tree.links.new(color, emission.inputs["Color"])
    tree.links.new(emission.outputs[0], out.inputs["Surface"])
    return m


def add_blades(material):
    """티 주변 잔디 잎 (고정 난수): 밑동은 어둡고 끝은 밝게, 멀수록 낮아져 사진 바닥에 섞임"""
    random = np.random.default_rng(11)
    count = 90000
    radius = 2.6 * random.random(count) ** 0.72
    angle = random.random(count) * 2 * math.pi
    x, y = radius * np.cos(angle), radius * np.sin(angle)
    keep = np.clip((2.6 - radius) / 1.4, 0, 1)
    height = (0.012 + 0.016 * random.random(count) ** 2) * keep + 0.001
    half = 0.0016 + 0.0012 * random.random(count)
    lean = random.normal(0, 0.007, (count, 2))
    facing = random.random(count) * math.pi
    dx, dy = np.cos(facing) * half, np.sin(facing) * half
    zero = np.zeros(count)
    blades = np.stack([np.stack([x - dx, y - dy, zero], 1), np.stack([x + dx, y + dy, zero], 1),
                       np.stack([x + lean[:, 0], y + lean[:, 1], height], 1)], 1)
    mesh = bpy.data.meshes.new("grass")
    mesh.from_pydata(blades.reshape(-1, 3).tolist(), [], np.arange(count * 3).reshape(count, 3).tolist())
    tone = random.normal(1.0, 0.16, count)
    gain = np.stack([tone * 0.62, tone * 0.62, tone * 1.38], 1)[:, :, None].repeat(3, 2)
    gain = 1 + (gain.transpose(0, 2, 1) - 1) * np.clip(keep * 1.5, 0, 1)[:, None, None]
    mesh.attributes.new("gain", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", gain.astype(np.float32).ravel())
    bpy.context.collection.objects.link(bpy.data.objects.new("grass", mesh))
    mesh.materials.append(material)


def math_node(tree, operation, a, b=None):
    node = tree.nodes.new("ShaderNodeMath"); node.operation = operation
    for slot, value in enumerate((a, b)):
        if value is None: continue
        if isinstance(value, (int, float)): node.inputs[slot].default_value = value
        else: tree.links.new(value, node.inputs[slot])
    return node.outputs[0]


def clamp01(tree, value):
    node = tree.nodes.new("ShaderNodeClamp"); tree.links.new(value, node.inputs["Value"])
    return node.outputs[0]


def course_shade(material, flag_spot, end_camera):
    """잔디에만: 깎은 결 줄무늬, 가장자리 러프, 깃발 밑 그린"""
    tree = material.node_tree
    env = next(n for n in tree.nodes if n.type == "TEX_ENVIRONMENT")
    emission = next(n for n in tree.nodes if n.type == "EMISSION")
    source = emission.inputs["Color"].links[0].from_socket
    position = tree.nodes.new("ShaderNodeNewGeometry").outputs["Position"]
    xyz = tree.nodes.new("ShaderNodeSeparateXYZ"); tree.links.new(position, xyz.inputs[0])
    x, y = xyz.outputs[0], xyz.outputs[1]
    axis = Vector((flag_spot.x, flag_spot.y - end_camera.y)).normalized()
    ry = math_node(tree, "SUBTRACT", y, end_camera.y)
    lateral = math_node(tree, "SUBTRACT", math_node(tree, "MULTIPLY", x, axis.y), math_node(tree, "MULTIPLY", ry, axis.x))
    wave = math_node(tree, "SINE", math_node(tree, "MULTIPLY", lateral, math.pi / 0.9))
    wave = math_node(tree, "MINIMUM", math_node(tree, "MAXIMUM", math_node(tree, "MULTIPLY", wave, 3), -1), 1)
    stripe = math_node(tree, "ADD", 1.0, math_node(tree, "MULTIPLY", wave, 0.13))
    noise = tree.nodes.new("ShaderNodeTexNoise"); noise.inputs["Scale"].default_value = 3.0
    tree.links.new(position, noise.inputs["Vector"])
    edge = math_node(tree, "ADD", math_node(tree, "ABSOLUTE", lateral), math_node(tree, "MULTIPLY", noise.outputs["Fac"], 1.2))
    rough = clamp01(tree, math_node(tree, "MULTIPLY", math_node(tree, "SUBTRACT", edge, 3.8), 2.0))
    rough_tone = math_node(tree, "ADD", 0.45, math_node(tree, "MULTIPLY", noise.outputs["Fac"], 0.45))
    fairway = math_node(tree, "ADD", math_node(tree, "MULTIPLY", stripe, math_node(tree, "SUBTRACT", 1, rough)),
                        math_node(tree, "MULTIPLY", rough_tone, rough))
    dx = math_node(tree, "DIVIDE", math_node(tree, "SUBTRACT", x, flag_spot.x), 1.9)
    dy = math_node(tree, "DIVIDE", math_node(tree, "SUBTRACT", y, flag_spot.y), 3.2)
    ring = math_node(tree, "SQRT", math_node(tree, "ADD", math_node(tree, "POWER", dx, 2), math_node(tree, "POWER", dy, 2)))
    green = clamp01(tree, math_node(tree, "MULTIPLY", math_node(tree, "SUBTRACT", 1.08, ring), 9))
    factor = math_node(tree, "ADD", math_node(tree, "MULTIPLY", fairway, math_node(tree, "SUBTRACT", 1, green)),
                       math_node(tree, "MULTIPLY", green, 1.55))
    rgb = tree.nodes.new("ShaderNodeSeparateColor"); tree.links.new(env.outputs["Color"], rgb.inputs[0])
    r, g = rgb.outputs[0], rgb.outputs[1]
    grass = math_node(tree, "MULTIPLY", clamp01(tree, math_node(tree, "MULTIPLY", math_node(tree, "SUBTRACT", g, math_node(tree, "MULTIPLY", r, 1.02)), 300)),
                      clamp01(tree, math_node(tree, "MULTIPLY", math_node(tree, "SUBTRACT", 0.2, g), 20)))
    near = clamp01(tree, math_node(tree, "DIVIDE", math_node(tree, "SUBTRACT", 30, y), 8))
    amount = math_node(tree, "MULTIPLY", grass, near)
    total = math_node(tree, "ADD", 1.0, math_node(tree, "MULTIPLY", math_node(tree, "SUBTRACT", factor, 1), amount))
    scaled = tree.nodes.new("ShaderNodeVectorMath"); scaled.operation = "SCALE"
    tree.links.new(source, scaled.inputs[0]); tree.links.new(total, scaled.inputs["Scale"])
    tree.links.new(scaled.outputs[0], emission.inputs["Color"])


def dusk_sky():
    """위는 짙은 남색, 지평선만 따뜻하게"""
    tree = bpy.context.scene.world.node_tree
    background = tree.nodes["Background"]
    source = background.inputs["Color"].links[0].from_socket
    coord = next(n for n in tree.nodes if n.type == "TEX_COORD")
    xyz = tree.nodes.new("ShaderNodeSeparateXYZ"); tree.links.new(coord.outputs["Generated"], xyz.inputs[0])
    # 사진 하늘에 곱함: 위로 갈수록 고르게 어두워져 띠가 생기지 않음
    ramp = tree.nodes.new("ShaderNodeValToRGB")
    stops = ((0.0, (0.90, 0.74, 0.66)), (0.025, (0.55, 0.40, 0.41)), (0.05, (0.29, 0.21, 0.26)), (0.08, (0.13, 0.11, 0.17)),
             (0.12, (0.052, 0.052, 0.098)), (0.17, (0.021, 0.026, 0.058)), (0.25, (0.0085, 0.0125, 0.033)), (0.45, (0.0028, 0.0048, 0.0155)), (1.0, (0.0015, 0.0028, 0.01)))
    elements = ramp.color_ramp.elements
    while len(elements) < len(stops): elements.new(0.5)
    for element, (at, color) in zip(elements, stops):
        element.position = at; element.color = (*color, 1)
    tree.links.new(xyz.outputs[2], ramp.inputs[0])
    multiply = tree.nodes.new("ShaderNodeVectorMath"); multiply.operation = "MULTIPLY"
    tree.links.new(source, multiply.inputs[0]); tree.links.new(ramp.outputs["Color"], multiply.inputs[1])
    tree.links.new(multiply.outputs[0], background.inputs["Color"])


def principled(name, color, roughness, metal=0.0, transmission=0.0, ior=1.45):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    for key, value in (("Base Color", (*color, 1)), ("Roughness", roughness), ("Metallic", metal),
                       ("Transmission Weight", transmission), ("IOR", ior)):
        b.inputs[key].default_value = value
    return m


def near_grass():
    """공 둘레의 휘어진 잔디 잎과 이슬 (클로즈업용, 고정 난수)"""
    random = np.random.default_rng(23)
    count = 14000
    radius = 0.55 * random.random(count) ** 0.6
    angle = random.random(count) * 2 * math.pi
    base = np.stack([radius * np.cos(angle), radius * np.sin(angle), np.zeros(count)], 1)
    height = (0.008 + 0.016 * random.random(count)) * np.where(radius < 0.035, 0.6, 1.0)
    facing = random.random(count) * 2 * math.pi
    side = np.stack([np.cos(facing), np.sin(facing), np.zeros(count)], 1) * (0.0009 + 0.0007 * random.random(count))[:, None]
    lean = np.stack([-np.sin(facing), np.cos(facing), np.zeros(count)], 1) * (random.normal(0, 0.45, count) * height)[:, None]
    rows = []
    for t, width in ((0, 1.0), (0.45, 0.85), (0.8, 0.5), (1.0, 0.06)):
        middle = base + lean * t * t
        middle[:, 2] = height * (t - 0.12 * t * t)
        rows += [middle - side * width, middle + side * width]
    vertices = np.stack(rows, 1)
    faces = [(i * 8 + 2 * k, i * 8 + 2 * k + 1, i * 8 + 2 * k + 3, i * 8 + 2 * k + 2) for i in range(count) for k in range(3)]
    mesh = bpy.data.meshes.new("near"); mesh.from_pydata(vertices.reshape(-1, 3).tolist(), [], faces)
    mesh.materials.append(principled("leaf", (0.028, 0.07, 0.012), 0.34))
    mesh.materials.append(principled("leaf2", (0.05, 0.095, 0.018), 0.42))
    for index, polygon in enumerate(mesh.polygons):
        polygon.material_index = (index // 3) % 3 == 0
    bpy.context.collection.objects.link(bpy.data.objects.new("near", mesh))
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=1)
    drop = bpy.context.object
    for polygon in drop.data.polygons: polygon.use_smooth = True
    drop.data.materials.append(principled("dew", (0.9, 0.95, 1.0), 0.02, transmission=1.0, ior=1.33))
    picked = random.choice(np.where(radius < 0.3)[0], 700, replace=False)
    for n, i in enumerate(picked):
        t = 0.45 + 0.5 * random.random()
        spot = base[i] + lean[i] * t * t
        spot[2] = height[i] * (t - 0.12 * t * t) + 0.0005
        o = bpy.data.objects.new("dew%d" % n, drop.data); bpy.context.collection.objects.link(o)
        o.location = spot; size = 0.0005 + 0.0009 * random.random() ** 2; o.scale = (size,) * 3
    bpy.data.objects.remove(drop)


def blend_to_photo(material, photo):
    """클로즈업은 입체 잎, 멀어지면 사진 바닥색 (섞는 값 노드 반환)"""
    tree = material.node_tree
    out = next(n for n in tree.nodes if n.type == "OUTPUT_MATERIAL")
    lit = out.inputs["Surface"].links[0].from_socket
    env = next(n for n in photo.node_tree.nodes if n.type == "TEX_ENVIRONMENT")
    geometry = tree.nodes.new("ShaderNodeNewGeometry")
    offset = tree.nodes.new("ShaderNodeVectorMath"); offset.operation = "SUBTRACT"
    offset.inputs[1].default_value = CAPTURE
    mapping = tree.nodes.new("ShaderNodeMapping")
    mapping.inputs["Rotation"].default_value = next(n for n in photo.node_tree.nodes if n.type == "MAPPING").inputs["Rotation"].default_value
    texture = tree.nodes.new("ShaderNodeTexEnvironment"); texture.image = env.image
    emission = tree.nodes.new("ShaderNodeEmission")
    mix = tree.nodes.new("ShaderNodeMixShader")
    tree.links.new(geometry.outputs["Position"], offset.inputs[0])
    tree.links.new(offset.outputs[0], mapping.inputs["Vector"])
    tree.links.new(mapping.outputs[0], texture.inputs["Vector"])
    tree.links.new(texture.outputs["Color"], emission.inputs["Color"])
    tree.links.new(lit, mix.inputs[1]); tree.links.new(emission.outputs[0], mix.inputs[2])
    tree.links.new(mix.outputs[0], out.inputs["Surface"])
    mix.inputs["Fac"].default_value = 0
    return mix.inputs["Fac"]
