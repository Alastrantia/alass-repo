"""3D scenes for the icons and the banner. Blender renders them, without a window:

    blender -b -P scenes.py -- NAME FILE.png [SAMPLES]
"""
import sys

import bpy
import numpy as np

CREAM, TERRACOTTA = "#f3e8d2", "#c4502e"


# ---- shapes: each function returns the distance to an outline, negative on the inside ----

def smooth_noise(x, y, scale, seed, count=24):
    """Soft waves between about -1 and 1."""
    rng = np.random.default_rng(seed)
    total = np.zeros_like(x)
    for _ in range(count):
        angle, phase, size = rng.uniform(0, 2 * np.pi, 2).tolist() + [rng.uniform(.6, 1.6)]
        total += np.sin((x * np.cos(angle) + y * np.sin(angle)) * scale * size + phase)
    return total / np.sqrt(count) * .9


def rounded_box(x, y, width, height, radius):
    dx, dy = np.abs(x) - width / 2 + radius, np.abs(y) - height / 2 + radius
    return np.hypot(np.maximum(dx, 0), np.maximum(dy, 0)) + np.minimum(np.maximum(dx, dy), 0) - radius


def polygon(x, y, points):
    points = np.asarray(points, float)
    distance, inside = np.full(x.shape, np.inf), np.zeros(x.shape, bool)
    for (ax, ay), (bx, by) in zip(points, np.roll(points, -1, 0)):
        ex, ey = bx - ax, by - ay
        t = np.clip(((x - ax) * ex + (y - ay) * ey) / (ex * ex + ey * ey), 0, 1)
        distance = np.minimum(distance, np.hypot(x - ax - t * ex, y - ay - t * ey))
        crosses = ((ay > y) != (by > y)) & (x < (bx - ax) * (y - ay) / (by - ay + 1e-12) + ax)
        inside ^= crosses
    return np.where(inside, -distance, distance)


def soft_min(a, b, k):
    h = np.clip(.5 + .5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def bubble(x, y, size=1.):
    """A speech bubble with a curved tail at the lower left. Its body is 2 wide and 1.44 high."""
    x, y = x / size, y / size - .12
    body = rounded_box(x, y, 2, 1.44, .68)
    t = np.linspace(0, 1, 16)[:, None]
    start, middle, tip, back, end = map(np.array, ((-.72, -.35), (-.68, -.8), (-.98, -1.02), (-.42, -1.0), (-.1, -.6)))
    left = (1 - t) ** 2 * start + 2 * t * (1 - t) * middle + t ** 2 * tip
    right = (1 - t) ** 2 * tip + 2 * t * (1 - t) * back + t ** 2 * end
    return soft_min(body, polygon(x, y, [*left, *right[1:]]), .06) * size


def dome(distance, width):
    """A round edge: 0 at the outline, 1 at `width` inside it."""
    t = np.clip(-distance / width, 0, 1)
    return np.sqrt(1 - (1 - t) ** 2)


def step(distance, width):
    """A soft step from 0 on the outside to 1 on the inside."""
    t = np.clip(.5 - distance / width, 0, 1)
    return t * t * (3 - 2 * t)


# ---- Blender ----

def linear(code):
    value = np.array([int(code[i:i + 2], 16) for i in (1, 3, 5)]) / 255
    return (*np.where(value <= .04045, value / 12.92, ((value + .055) / 1.055) ** 2.4), 1)


def material(name, color, **inputs):
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    shader = next(node for node in made.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
    shader.inputs["Base Color"].default_value = linear(color)
    for key, value in inputs.items():
        shader.inputs[key.replace("_", " ")].default_value = value
    return made


def add_bump(made, scale, strength, detail=6, stretch=(1, 1, 1)):
    """A fine rough surface, as of paper."""
    nodes, links = made.node_tree.nodes, made.node_tree.links
    shader = next(node for node in nodes if node.type == "BSDF_PRINCIPLED")
    place, noise, bump = (nodes.new(f"ShaderNode{kind}") for kind in ("TexCoord", "TexNoise", "Bump"))
    mapping = nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = stretch
    noise.inputs["Scale"].default_value, noise.inputs["Detail"].default_value = scale, detail
    bump.inputs["Strength"].default_value, bump.inputs["Distance"].default_value = strength, .01
    links.new(place.outputs["Object"], mapping.inputs["Vector"])
    links.new(mapping.outputs["Vector"], noise.inputs["Vector"])
    links.new(noise.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], shader.inputs["Normal"])


def surface(name, x, y, height, made, keep=None):
    """A mesh from a table of heights. `keep` selects the points that exist."""
    rows, columns = x.shape
    index = np.arange(rows * columns).reshape(rows, columns)
    corners = np.stack([index[:-1, :-1], index[:-1, 1:], index[1:, 1:], index[1:, :-1]], -1)
    if keep is not None:
        corners = corners[keep[:-1, :-1] & keep[:-1, 1:] & keep[1:, 1:] & keep[1:, :-1]]
    used, corners = np.unique(corners, return_inverse=True)  # leave out the points without a face
    count = corners.size // 4
    mesh = bpy.data.meshes.new(name)
    mesh.vertices.add(len(used))
    mesh.vertices.foreach_set("co", np.stack([x, y, height], -1).reshape(-1, 3)[used].astype(np.float32).ravel())
    mesh.loops.add(count * 4)
    mesh.loops.foreach_set("vertex_index", corners.astype(np.int32).ravel())
    mesh.polygons.add(count)
    mesh.polygons.foreach_set("loop_start", np.arange(0, count * 4, 4, dtype=np.int32))
    mesh.update(calc_edges=True)
    mesh.polygons.foreach_set("use_smooth", np.ones(count, bool))
    mesh.materials.append(made)
    thing = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(thing)
    return thing


def table(width, height, points):
    """x and y of a grid. y goes up."""
    return np.meshgrid(np.linspace(-width / 2, width / 2, points),
                       np.linspace(-height / 2, height / 2, round(points * height / width)))


def light(place, size, power, color="#ffffff", size_y=None):
    lamp = bpy.data.lights.new("light", "AREA")
    lamp.energy, lamp.size, lamp.color = power, size, linear(color)[:3]
    if size_y:
        lamp.shape, lamp.size_y = "RECTANGLE", size_y
    thing = bpy.data.objects.new("light", lamp)
    bpy.context.collection.objects.link(thing)
    thing.location = place
    direction = -np.array(place, float)
    from mathutils import Vector
    thing.rotation_euler = Vector(direction).to_track_quat("-Z", "Y").to_euler()


def prepare(width, height, world, pixels, samples):
    """An empty scene. The camera looks straight down and sees `width` x `height` units."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = pixels, round(pixels * height / width)
    scene.view_settings.view_transform = "Standard"
    try:
        settings = bpy.context.preferences.addons["cycles"].preferences
        settings.compute_device_type = "HIP"
        settings.get_devices()
        for device in settings.devices:
            device.use = device.type == "HIP"
        scene.cycles.device = "GPU"
    except (KeyError, TypeError) as problem:
        print("no GPU:", problem)
    scene.world = bpy.data.worlds.new("world")
    scene.world.use_nodes = True
    background = next(node for node in scene.world.node_tree.nodes if node.type == "BACKGROUND")
    background.inputs["Color"].default_value = linear(world)
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    camera.data.type, camera.data.ortho_scale = "ORTHO", max(width, height)
    camera.location = (0, 0, 10)
    scene.collection.objects.link(camera)
    scene.camera = camera


def paper_sheet(color=CREAM):
    sheet = material("paper", color, Roughness=.85, Specular_IOR_Level=.2)
    add_bump(sheet, 38, .35)
    x, y = table(3, 3, 60)
    surface("paper", x, y, np.zeros_like(x), sheet)


def wax(name="wax"):
    return material(name, TERRACOTTA, Roughness=.3, Subsurface_Weight=.12, Subsurface_Scale=.06, Coat_Weight=.35,
                    Coat_Roughness=.12)


def letter():
    """The icon of Parley: a letter with a seal of wax. The stamp had a speech bubble."""
    prepare(2, 2, "#8d8a86", 1024, SAMPLES)
    paper_sheet()
    flap = material("flap", "#f8efdc", Roughness=.85, Specular_IOR_Level=.2)
    add_bump(flap, 38, .35)
    x, y = table(3, 3, 900)
    distance = polygon(x, y, [(-1.7, 1.6), (1.7, 1.6), (.1, -.12), (0, -.17), (-.1, -.12)])
    surface("flap", x, y, .03 + .035 * np.clip(1.2 - y, 0, 1.4), flap, distance < 0)

    x, y = table(1.96, 1.96, 1100)
    radius, angle = np.hypot(x, y), np.arctan2(y, x)
    wave = .030 * np.sin(2 * angle + .9) + .026 * np.sin(3 * angle + 3.6) + .018 * np.sin(5 * angle + 2.1) + \
        .016 * np.sin(7 * angle + 5.2) * (.5 + .5 * np.sin(angle + 1)) + .008 * np.sin(11 * angle + 1)
    outline = radius - (.83 + wave)
    edge = radius - .635 - .006 * np.sin(4 * angle + 1)  # where the stamp was
    height = .17 * dome(outline, .15) * (1 + .10 * smooth_noise(x, y, 5, 3))
    height = height * (1 - step(edge, .05)) + (.055 + .004 * smooth_noise(x, y, 9, 5)) * step(edge, .05)
    sign = bubble(x - .01, y, .43)
    height += .085 * dome(sign, .07) * (sign < 0)
    for dot in (-.205, .01, .225):
        height -= .075 * step(np.hypot(x - dot, y - .052) - .068, .035)
    surface("seal", x, y, height + .07, wax(), outline < 0)
    light((-2.2, 3.2, 3.4), 1.6, 190, "#fff6ea")
    light((2.6, 1.2, 2.2), .5, 22, size_y=2.5)
    light((0, -3, 2.5), 2.5, 22, "#ffe3cf")


def rain(width=9.2, height=3.6, pixels=1840):
    """Drops of water on a blue-gray sheet."""
    prepare(width, height, "#aebccb", pixels, SAMPLES)
    sheet = material("sheet", "#5d7389", Roughness=.4, Metallic=.35)
    nodes, links = sheet.node_tree.nodes, sheet.node_tree.links
    shader = next(node for node in nodes if node.type == "BSDF_PRINCIPLED")
    place, split, ramp = (nodes.new(f"ShaderNode{kind}") for kind in ("TexCoord", "SeparateXYZ", "ValToRGB"))
    change = nodes.new("ShaderNodeMapRange")
    change.inputs["From Min"].default_value, change.inputs["From Max"].default_value = -height / 2, height / 2
    ramp.color_ramp.elements[0].color, ramp.color_ramp.elements[1].color = linear("#8fa6ba"), linear("#33465a")
    links.new(place.outputs["Object"], split.inputs["Vector"])
    links.new(split.outputs["Y"], change.inputs["Value"])
    links.new(change.outputs["Result"], ramp.inputs["Fac"])
    links.new(ramp.outputs["Color"], shader.inputs["Base Color"])
    x, y = table(width + .4, height + .4, 60)
    surface("sheet", x, y, np.zeros_like(x), sheet)

    # Large drops first. Each new drop needs a free place, so that no drops touch.
    rng = np.random.default_rng(8)
    drops = []
    for radius, count in ((.20, 14), (.14, 30), (.095, 80), (.06, 220), (.035, 700), (.018, 1800)):
        for _ in range(count):
            for _ in range(30):
                r = radius * rng.uniform(.8, 1.25)
                px, py = rng.uniform(-width / 2, width / 2), rng.uniform(-height / 2, height / 2)
                if all((px - a) ** 2 + (py - b) ** 2 > (1.12 * (r + c)) ** 2 for a, b, c in drops):
                    drops.append((px, py, r))
                    break
    x, y = table(width, height, 2760)
    level = np.full(x.shape, -1.)
    pitch = width / 2759
    for px, py, r in drops:
        reach = int(r * 1.35 / pitch) + 2
        column, row = round((px + width / 2) / pitch), round((py + height / 2) / pitch)
        part = np.s_[max(row - reach, 0):row + reach, max(column - reach, 0):column + reach]
        dx, dy = x[part] - px, y[part] - py
        angle = np.arctan2(dy, dx)
        phase = rng.uniform(0, 6.28, 3)
        size = r * (1 + .05 * np.sin(2 * angle + phase[0]) + .035 * np.sin(3 * angle + phase[1]) + .02 * np.sin(5 * angle + phase[2]))
        t = np.hypot(dx, dy) / size
        cap = r * .62 * np.sqrt(np.clip(1 - t ** 2, 0, None)) ** 1.25
        level[part] = np.where(t < 1, np.maximum(level[part], cap + .0005), level[part])
    water = bpy.data.materials.new("water")
    water.use_nodes = True
    nodes, links = water.node_tree.nodes, water.node_tree.links
    nodes.clear()
    glass, clear, mix, path, out = (nodes.new(f"ShaderNode{kind}") for kind in (
        "BsdfGlass", "BsdfTransparent", "MixShader", "LightPath", "OutputMaterial"))
    glass.inputs["IOR"].default_value, glass.inputs["Roughness"].default_value = 1.33, 0
    clear.inputs["Color"].default_value = (.78, .8, .84, 1)
    links.new(path.outputs["Is Shadow Ray"], mix.inputs[0])
    links.new(glass.outputs[0], mix.inputs[1])
    links.new(clear.outputs[0], mix.inputs[2])
    links.new(mix.outputs[0], out.inputs["Surface"])
    surface("water", x, y, level, water, level > 0)
    light((-3, 5, 4), 2.2, 420, "#ffffff")
    light((2, 5, 2.6), 5, 160, size_y=.5)
    light((3, -5, 3), 4, 60, "#cfe2ff")


def home():
    """The home button of an iPhone 4."""
    prepare(2, 2, "#3c4148", 1024, SAMPLES)
    glass = material("glass", "#07080a", Roughness=.06, Specular_IOR_Level=.6)
    x, y = table(3, 3, 700)
    radius = np.hypot(x, y)
    surface("front", x, y, np.zeros_like(x), glass, radius > .845)
    x, y = table(1.72, 1.72, 1100)
    radius = np.hypot(x, y)
    dish = -.22 * (1 - (radius / .84) ** 2) - .012
    surface("button", x, y, dish, material("button", "#101215", Roughness=.24, Specular_IOR_Level=.6), radius < .838)
    line = np.abs(rounded_box(x, y, .60, .60, .18)) - .034
    surface("sign", x, y, dish + .002, material("sign", "#d5dae2", Roughness=.5), line < 0)
    light((0, 3.4, 2.2), 3.6, 150, size_y=.9)
    light((0, -3.4, 2.4), 3, 26, "#cfdcf0", size_y=.7)


SCENES = {"parley": letter, "repo": home, "rain": rain}

if __name__ == "__main__":
    name, path, *rest = sys.argv[sys.argv.index("--") + 1:]
    SAMPLES = int(rest[0]) if rest else 128
    SCENES[name]()
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
