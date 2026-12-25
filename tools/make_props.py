"""Construções e árvores originais de PRIMÓRDIA (Blender 4.2). Texturas CC0 do Poly Haven.
Uso: blender -b -P tools/make_props.py -- <dir_downloads> <dir_saida>
"""
import bpy, bmesh, sys, math, random
from mathutils import Vector, Matrix
from mathutils import noise

DL, OUT = sys.argv[sys.argv.index("--") + 1:]
TEX = f"{DL}/ph/tex"
MATS = {}


def mat(name, tex=None, tint=None, rough=0.9, emit=None, alpha_png=None):
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = rough
    def img(path, data=False):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(path, check_existing=True)
        if n.image.size[0] > 512 and "leaf" not in path:
            n.image.scale(512, 512)
            n.image.pack()
        if data:
            n.image.colorspace_settings.name = "Non-Color"
        return n
    if tex:
        t = img(f"{TEX}/{tex}_diff.jpg")
        nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(img(f"{TEX}/{tex}_nor.jpg", True).outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    elif alpha_png:
        t = img(alpha_png)
        nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
        nt.links.new(t.outputs["Alpha"], b.inputs["Alpha"])
        m.surface_render_method = "DITHERED"
    elif tint:
        b.inputs["Base Color"].default_value = (*tint, 1)
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = 1.0
    MATS[name] = m
    return m


class Mesh:
    def __init__(self):
        self.v, self.f, self.uv, self.m, self.mats = [], [], [], [], []

    def face(self, pts, material, uvs=None, scale=0.5):
        if material not in self.mats:
            self.mats.append(material)
        base = len(self.v)
        self.v += [Vector(p) for p in pts]
        self.f.append(list(range(base, len(self.v))))
        if uvs is None:
            p = [Vector(q) for q in pts]
            n = (p[1] - p[0]).cross(p[2] - p[0])
            ax = max(range(3), key=lambda i: abs(n[i]))
            a, b = [i for i in range(3) if i != ax]
            uvs = [(q[a] * scale, q[b] * scale) for q in p]
        self.uv.append(uvs)
        self.m.append(self.mats.index(material))

    def beam(self, a, b, r, material, r2=None, sides=8, scale=1.0):
        a, b = Vector(a), Vector(b)
        d = (b - a).normalized()
        u = d.orthogonal().normalized()
        w = d.cross(u)
        r2 = r if r2 is None else r2
        ring = lambda c, rad: [c + (u * math.cos(t) + w * math.sin(t)) * rad for t in [math.tau * i / sides for i in range(sides + 1)]]
        A, B = ring(a, r), ring(b, r2)
        L = (b - a).length * scale
        for i in range(sides):
            u0, u1 = i / sides * 2, (i + 1) / sides * 2
            self.face([A[i], A[i + 1], B[i + 1], B[i]], material, [(u0, 0), (u1, 0), (u1, L), (u0, L)])
        self.face(list(reversed(A[:-1])), material)
        self.face(B[:-1], material)

    def block(self, c, size, material, bevel=0.03, jitter=0.0, scale=0.5):
        """Bloco chanfrado (pedra/viga), com leve irregularidade."""
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1)
        bmesh.ops.scale(bm, vec=size, verts=bm.verts)
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(bevel, min(size) * 0.3), segments=1, affect="EDGES", profile=0.5)
        for v in bm.verts:
            v.co += Vector(c) + Vector((random.uniform(-1, 1), random.uniform(-1, 1), random.uniform(-1, 1))) * jitter
        bm.normal_update()
        for f in bm.faces:
            self.face([v.co.copy() for v in f.verts], material, scale=scale)
        bm.free()

    def build(self, name, smooth=False):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        uv = me.uv_layers.new()
        for p, poly in enumerate(me.polygons):
            poly.material_index = self.m[p]
            poly.use_smooth = smooth
            for k, li in enumerate(poly.loop_indices):
                uv.data[li].uv = self.uv[p][k]
        for m in self.mats:
            me.materials.append(m)
        o = bpy.data.objects.new(name, me)
        bpy.context.collection.objects.link(o)
        return o


def export(name, *objs):
    for o in bpy.data.objects:
        o.select_set(o in objs)
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", export_format="GLB", use_selection=True, export_image_format="JPEG" if not name.startswith("tree") else "AUTO", export_image_quality=82)
    for o in objs:
        bpy.data.objects.remove(o)
    print("OK", name)


def roof(M, w, d, z, h, over, tile, wood):
    """Telhado de duas águas, côncavo, com beirais erguidos e fileiras de telhas."""
    W, D = w / 2 + over, d / 2 + over
    NX, NY = int(W * 2 / 0.26), 9
    def pt(x, side, t):
        k = abs(x) / W
        y = side * D * (1 - t)
        zz = z + h * (t ** 1.45) + 0.55 * (k ** 4) * (1 - t * 0.6)
        return Vector((x, y, zz))
    for side in (-1, 1):
        for i in range(NX):
            x0, x1 = -W + 2 * W * i / NX, -W + 2 * W * (i + 1) / NX
            for j in range(NY):
                t0, t1 = j / NY, (j + 1) / NY
                q = [pt(x0, side, t0), pt(x1, side, t0), pt(x1, side, t1), pt(x0, side, t1)]
                if side > 0:
                    q = [q[1], q[0], q[3], q[2]]
                M.face(q, tile, scale=0.6)
                under = [p - Vector((0, 0, 0.09)) for p in reversed(q)]
                M.face(under, wood, scale=0.6)
            for j in range(NY):  # canudos de telha
                M.beam(pt(x0, side, j / NY) + Vector((0, 0, .03)), pt(x0, side, (j + 1.08) / NY) + Vector((0, 0, .03)), 0.055, tile, 0.045, 6)
            M.beam(pt(x0, side, 0) - Vector((0, 0, .05)), pt(x1, side, 0) - Vector((0, 0, .05)), 0.075, wood, sides=6)
        for x in (-W, W):
            for j in range(NY):
                M.beam(pt(x, side, j / NY), pt(x, side, (j + 1) / NY), 0.1, wood, sides=6)
    for i in range(NX):
        x0, x1 = -W + 2 * W * i / NX, -W + 2 * W * (i + 1) / NX
        M.beam(pt(x0, 1, 1) + Vector((0, 0, .1)), pt(x1, 1, 1) + Vector((0, 0, .1)), 0.15, tile, sides=8)


def stones(M, x0, x1, y, z0, z1, depth, material, along_x=True):
    z, row = z0, 0
    while z < z1 - 0.05:
        hh = min(random.uniform(0.26, 0.36), z1 - z)
        x = x0
        while x < x1 - 0.02:
            ww = min(random.uniform(0.4, 0.75), x1 - x)
            if x1 - x - ww < 0.2:
                ww = x1 - x
            c = (x + ww / 2, y, z + hh / 2) if along_x else (y, x + ww / 2, z + hh / 2)
            s = (ww - 0.02, depth, hh - 0.02) if along_x else (depth, ww - 0.02, hh - 0.02)
            M.block(c, s, material, 0.045, 0.012)
            x += ww
        z += hh
        row += 1


def house(name, w, d, wall_h, two=False):
    random.seed(name)
    M = Mesh()
    stone, plaster, wood, tile = mat("stone", "stone"), mat("plaster", "plaster"), mat("wood", "wood"), mat("roof", "roof", rough=0.7)
    paper = mat("paper", tint=(0.9, 0.62, 0.3), emit=(0.9, 0.45, 0.12))
    base = 0.55
    for y in (-d / 2 - .12, d / 2 + .12):
        stones(M, -w / 2 - .25, w / 2 + .25, y, 0, base, 0.3, stone)
    for x in (-w / 2 - .12, w / 2 + .12):
        stones(M, -d / 2, d / 2, x, 0, base, 0.3, stone, False)
    M.block((0, 0, base - .06), (w + .4, d + .4, .14), wood)
    levels = [(base, wall_h, w, d)]
    if two:
        levels.append((base + wall_h + 0.75, wall_h * 0.8, w * 0.72, d * 0.72))
    for li, (z, h, W, D) in enumerate(levels):
        M.block((0, 0, z + h / 2), (W - .1, D - .1, h), plaster, 0.01)
        nx = max(2, int(W / 1.7))
        for y, sg in ((-D / 2, -1), (D / 2, 1)):
            for i in range(nx + 1):
                x = -W / 2 + W * i / nx
                M.beam((x, y, z), (x, y, z + h), 0.11, wood)
                M.block((x, y + sg * 0.18, z + h - .06), (.14, .5, .12), wood)
            for zz in (z + .12, z + h * .72, z + h - .05):
                M.block((0, y, zz), (W + .3, .16, .16), wood)
            for i in range(nx):
                x = -W / 2 + W * (i + .5) / nx
                if sg == -1 and li == 0 and i == nx // 2:
                    for k in range(5):
                        M.block((x - .44 + k * .22, y - .03, z + 1.05), (.21, .09, 2.1), wood, .012)
                    M.block((x, y - .06, z + 2.18), (1.45, .2, .18), wood)
                    for k in range(3):
                        M.block((x, y - .5 - k * .32, base - .1 - k * .18), (1.7, .36, .18), stone, .05, .01)
                else:
                    zc = z + h * .47
                    M.face([(x - .45, y + sg * .02, zc - .42), (x + .45, y + sg * .02, zc - .42), (x + .45, y + sg * .02, zc + .42), (x - .45, y + sg * .02, zc + .42)][::(1 if sg < 0 else -1)], paper)
                    for k in range(5):
                        M.block((x - .45 + k * .225, y + sg * .06, zc), (.035, .05, .9), wood, .006)
                    for k in range(4):
                        M.block((x, y + sg * .06, zc - .44 + k * .293), (.98, .05, .04), wood, .006)
        for x in (-W / 2, W / 2):
            for y in (-D / 6, D / 6):
                M.beam((x, y, z), (x, y, z + h), 0.09, wood)
            for zz in (z + .12, z + h - .05):
                M.block((x, 0, zz), (.16, D + .2, .16), wood)
    top = levels[-1]
    if two:
        z = base + wall_h
        roof(M, w, d, z, 1.05, 0.65, tile, wood)
    z, h, W, D = top
    rh = D * 0.34
    roof(M, W, D, z + h, rh, 0.8, tile, wood)
    for x in (-W / 2 + .03, W / 2 - .03):
        tri = [(x, -D / 2, z + h), (x, D / 2, z + h), (x, 0, z + h + rh * 0.9)]
        M.face(tri if x > 0 else tri[::-1], plaster)
        M.beam((x, 0, z + h), (x, 0, z + h + rh * .9), .09, wood)
    export(name, M.build(name))


def gate():
    random.seed(4)
    M = Mesh()
    stone, wood, tile, gold = mat("stone", "stone"), mat("wood", "wood"), mat("roof", "roof", rough=0.7), mat("bronze", tint=(0.45, 0.27, 0.07), rough=0.4)
    for x in (-2.7, 2.7):
        for k in range(3):
            M.block((x, 0, .14 + k * .28), (1.1 - k * .16, 1.1 - k * .16, .28), stone, .07, .01)
        M.beam((x, 0, .8), (x, 0, 4.4), .28, wood, .23, 14)
    M.block((0, 0, 3.75), (6.6, .3, .36), wood, .06)
    M.block((0, 0, 4.4), (7.0, .42, .34), wood, .06)
    for x in (-1.2, 0, 1.2):
        M.block((x, 0, 4.07), (.18, .2, .34), wood)
    roof(M, 6.4, 0.8, 4.6, 0.8, 0.6, tile, wood)
    for i in range(32):  # emblema original: anel com quatro pontas
        a, b = math.tau * i / 32, math.tau * (i + 1) / 32
        M.beam((math.cos(a) * .36, -.24, 4.07 + math.sin(a) * .36), (math.cos(b) * .36, -.24, 4.07 + math.sin(b) * .36), .045, gold, sides=6)
    for i in range(4):
        a = math.tau * i / 4 + math.pi / 4
        M.beam((0, -.26, 4.07), (math.cos(a) * .32, -.26, 4.07 + math.sin(a) * .32), .08, gold, .005, 4)
    export("gate", M.build("gate"))


def wall():
    random.seed(9)
    M = Mesh()
    stones(M, -3, 3, 0, 0, 1.7, .55, mat("stone", "stone"))
    roof(M, 5.7, .1, 1.68, .28, .3, mat("roof", "roof", rough=0.7), mat("wood", "wood"))
    export("wall", M.build("wall"))


def lantern():
    M = Mesh()
    wood, stone = mat("wood", "wood"), mat("stone", "stone")
    paper = mat("paper", tint=(0.7, 0.22, 0.06), emit=(0.55, 0.2, 0.04))
    M.block((0, 0, .12), (.5, .5, .24), stone, .08)
    M.beam((0, 0, .2), (0, 0, 2.3), .07, wood, .055)
    M.beam((0, 0, 2.2), (.55, 0, 2.3), .045, wood)
    M.beam((.55, 0, 2.3), (.55, 0, 2.12), .012, wood)
    prof = [(2.12, .07), (2.06, .15), (1.96, .2), (1.84, .2), (1.74, .15), (1.68, .07)]
    for (z0, r0), (z1, r1) in zip(prof, prof[1:]):
        M.beam((.55, 0, z0), (.55, 0, z1), r0, paper, r1, 12)
    for z in (2.13, 1.67):
        M.beam((.55, 0, z), (.55, 0, z - .03), .09, wood, sides=12)
    export("lantern", M.build("lantern"))


def dummy():
    M = Mesh()
    wood, rope = mat("bark", "bark"), mat("leather", "leather")
    M.beam((0, 0, 0), (0, 0, 1.75), .17, wood, .15, 14)
    M.beam((-.55, 0, 1.3), (.55, 0, 1.3), .06, wood)
    M.beam((0, -.45, 1.0), (0, 0, 1.0), .055, wood)
    for z in (1.42, 1.48, 1.54, .55, .61):
        M.beam((0, 0, z), (0, 0, z + .05), .185, rope, sides=14)
    export("dummy", M.build("dummy"))


def leaf_png():
    src = bpy.data.images.load(f"{DL}/ph/models/jacaranda_tree/textures/jacaranda_tree_leaves_diff_1k.jpg")
    import numpy as np
    W, H = src.size
    px = np.array(src.pixels[:], dtype=np.float32).reshape(H, W, 4)
    px[..., 3] = (px[..., :3].max(axis=2) > 0.09).astype(np.float32)
    mask = px[..., 3] > 0.5
    mean = px[..., :3][mask].mean(axis=0)
    px[..., :3][~mask] = mean
    # recorta o ramo superior (origem da imagem no canto inferior)
    crop = px[int(H * .53):int(H * .98), int(W * .15):int(W * .99)]
    img = bpy.data.images.new("leafcard", crop.shape[1], crop.shape[0], alpha=True)
    img.pixels = np.ascontiguousarray(crop).ravel()
    img.filepath_raw = f"{OUT}/leafcard.png"
    img.file_format = "PNG"
    img.save()
    return f"{OUT}/leafcard.png"


def tree(name, seed, height, leaf):
    random.seed(seed)
    bark = mat("bark", "bark")
    lm = mat("leaf", alpha_png=leaf, rough=0.8)
    T, L = Mesh(), Mesh()
    tips = []
    def branch(p, d, length, r, depth):
        steps = 3
        for s in range(steps):
            d = (d + Vector((random.uniform(-.25, .25), random.uniform(-.25, .25), .12))).normalized()
            q = p + d * (length / steps)
            T.beam(p, q, r, bark, r * .82, 10 if r > .12 else 6)
            p, r = q, r * .82
            if depth < 2 and s > 0:
                a = random.uniform(0, math.tau)
                nd = (d * .5 + Vector((math.cos(a), math.sin(a), .25))).normalized()
                branch(p, nd, length * .68, r * .65, depth + 1)
        if depth >= 1:
            tips.append(p)
        if depth < 2:
            for k in range(2):
                a = random.uniform(0, math.tau)
                branch(p, (d + Vector((math.cos(a), math.sin(a), .1)) * .7).normalized(), length * .65, r * .8, depth + 1)
    T.beam((0, 0, -.3), (0, 0, .5), height * .085, bark, height * .055, 14)
    branch(Vector((0, 0, .45)), Vector((0, 0, 1)), height * .5, height * .055, 0)
    center = sum(tips, Vector()) / len(tips)
    for p in tips:
        for k in range(13):
            c = p + Vector((random.gauss(0, .38), random.gauss(0, .38), random.gauss(.05, .25)))
            a = random.uniform(0, math.tau)
            u = Vector((math.cos(a), math.sin(a), random.uniform(-.45, .15))).normalized()
            out = (c - center).normalized()
            v = u.cross(Vector((0, 0, 1)) + out * .4).normalized()
            l, wdt = random.uniform(.75, 1.15), random.uniform(.42, .6)
            q = [c - v * wdt / 2, c + u * l - v * wdt / 2, c + u * l + v * wdt / 2, c + v * wdt / 2]
            L.face(q, lm, [(0, 0), (1, 0), (1, 1), (0, 1)])
    export(name, T.build(name + "_trunk", True), L.build(name + "_leaves"))


bpy.ops.wm.read_homefile(use_empty=True)
house("house_a", 5.2, 4.2, 2.7)
house("house_b", 6.6, 4.8, 2.8, True)
gate()
wall()
lantern()
dummy()
leaf = leaf_png()
tree("tree_a", 3, 6.5, leaf)
tree("tree_b", 11, 8.0, leaf)
