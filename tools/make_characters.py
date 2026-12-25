"""Gera os personagens de PRIMÓRDIA (Blender 4.2 + MPFB, assets CC0).
Uso: blender -b -P tools/make_characters.py -- <dir_downloads> <dir_saida>
"""
import bpy, bmesh, sys, os, math, shutil
import numpy as np
from mathutils import Vector, Quaternion, Matrix

DL, OUT = sys.argv[sys.argv.index("--") + 1:]
os.makedirs(OUT, exist_ok=True)
bpy.ops.preferences.addon_enable(module="bl_ext.user_default.mpfb")
from bl_ext.user_default.mpfb.services.humanservice import HumanService
from bl_ext.user_default.mpfb.services.targetservice import TargetService
from bl_ext.user_default.mpfb.services.locationservice import LocationService

DATA = LocationService.get_user_data()
shutil.copytree(f"{DL}/sys", DATA, dirs_exist_ok=True)
UAL = f"{DL}/ual/Animation Library[Standard]/Godot/AnimationLibrary_Godot_Standard.glb"

CHARS = {
    "kael": dict(gender=1.0, age=0.52, muscle=0.72, weight=0.52, height=0.62, race=(0.6, 0.1, 0.3),
                 skin="young_asian_male", hair="short02", brow="eyebrow001", eye="brown",
                 tunic=(0.42, 0.07, 0.04), trim=(0.85, 0.55, 0.16), pants=(0.09, 0.075, 0.07), skirt=0.34, sleeve=False),
    "naia": dict(gender=0.0, age=0.5, muscle=0.62, weight=0.47, height=0.58, race=(0.4, 0.25, 0.35),
                 skin="young_african_female", hair="ponytail01", brow="eyebrow006", eye="brownlight",
                 tunic=(0.45, 0.10, 0.035), trim=(0.9, 0.62, 0.2), pants=(0.10, 0.065, 0.055), skirt=0.38, sleeve=False),
    "mestre": dict(gender=1.0, age=0.92, muscle=0.55, weight=0.56, height=0.52, race=(0.85, 0.0, 0.15),
                   skin="old_asian_male", hair="braid01", brow="eyebrow003", eye="brown",
                   tunic=(0.13, 0.16, 0.10), trim=(0.55, 0.45, 0.25), pants=(0.14, 0.11, 0.08), skirt=0.72, sleeve=True),
    "aldea": dict(gender=0.0, age=0.6, muscle=0.45, weight=0.55, height=0.46, race=(0.5, 0.1, 0.4),
                  skin="middleage_asian_female", hair="bob02", brow="eyebrow002", eye="brown",
                  tunic=(0.12, 0.24, 0.22), trim=(0.7, 0.6, 0.4), pants=(0.16, 0.12, 0.09), skirt=0.66, sleeve=True),
}


def find(sub, ext):
    for root, _, files in os.walk(DATA):
        for f in sorted(files):
            if f.endswith(ext) and f[:-len(ext)] == sub:
                return os.path.join(root, f)
    raise FileNotFoundError(sub + ext)


def image_from(path, tint, name, size=512):
    src = bpy.data.images.load(path)
    src.scale(size, size)
    px = np.array(src.pixels[:], dtype=np.float32).reshape(-1, 4)
    lum = px[:, :3].mean(axis=1, keepdims=True)
    lum = np.clip(0.55 + (lum - lum.mean()) * 1.5 + 0.45 * lum / max(lum.mean(), 0.01), 0.3, 1.45)
    px[:, :3] = np.clip(lum * np.array(tint) ** (1 / 1.5), 0, 1)
    img = bpy.data.images.new(name, size, size)
    img.pixels = px.ravel()
    img.pack()
    return img


def material(name, color_img, normal_path=None, rough=0.85, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = color_img
    nt.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    if normal_path:
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(normal_path, check_existing=True)
        n.image.colorspace_settings.name = "Non-Color"
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(n.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    m.use_backface_culling = False
    return m


def dominant(obj, bones):
    names = {g.index: g.name for g in obj.vertex_groups if g.name in bones}
    out = []
    for v in obj.data.vertices:
        best = max(((g.weight, names[g.group]) for g in v.groups if g.group in names), default=(0, ""))
        out.append(best[1])
    return out


def shell(body, rig, name, mat, pick, offset, flare=None, uvscale=5.0):
    """Cria uma peça de roupa a partir da malha do corpo (herda os pesos)."""
    o = body.copy()
    o.data = body.data.copy()
    o.name = name
    bpy.context.collection.objects.link(o)
    dom = dominant(o, set(rig.data.bones.keys()))
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.verts.ensure_lookup_table()
    keep = {v.index for v in bm.verts if pick(v.co, dom[v.index])}
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not all(v.index in keep for v in f.verts)], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.normal_update()
    normals = {v: v.normal.copy() for v in bm.verts}
    for v, n in normals.items():
        v.co += n * offset
    for _ in range(3):
        bmesh.ops.smooth_vert(bm, verts=[v for v in bm.verts if not v.is_boundary], factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    for v in bm.verts:
        v.co += normals[v] * offset * 0.25
        if flare:
            flare(v.co)
    uv = bm.loops.layers.uv.verify()
    bm.normal_update()
    for f in bm.faces:
        n = f.normal
        for l in f.loops:
            c = l.vert.co
            if abs(n.z) > 0.7:
                l[uv].uv = (c.x * uvscale, c.y * uvscale)
            else:
                l[uv].uv = ((c.x if abs(n.y) > abs(n.x) else c.y) * uvscale, c.z * uvscale)
    bm.to_mesh(o.data)
    bm.free()
    o.data.materials.clear()
    o.data.materials.append(mat)
    for p in o.data.polygons:
        p.use_smooth = True
        p.material_index = 0
    return o


def skirt(rig, name, mat, waist_z, length, rx, ry, cy):
    """Aba da túnica: 4 painéis com fendas, pesados entre quadril e coxas."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.verify()
    weights = []
    SEG, ROW = 48, 9
    grid = []
    for r in range(ROW):
        t = r / (ROW - 1)
        ring = []
        for s in range(SEG):
            a = math.tau * s / SEG
            fold = 1 + 0.035 * math.sin(a * 14) * t
            k = (1 + 0.42 * t) * fold
            x, y = math.cos(a) * rx * k, cy + math.sin(a) * ry * k * (1 + 0.15 * t)
            v = bm.verts.new((x, y, waist_z - length * t))
            side = max(-1.0, min(1.0, x / (rx * 0.8)))
            wl = max(0.0, side) * min(1, t * 1.25) + (1 - abs(side)) * t * 0.35
            wr = max(0.0, -side) * min(1, t * 1.25) + (1 - abs(side)) * t * 0.35
            weights.append((max(0, 1 - wl - wr), wl, wr))
            ring.append(v)
        grid.append(ring)
    for r in range(ROW - 1):
        for s in range(SEG):
            if r > 1 and s in (6, 18, 30, 42):
                continue
            f = bm.faces.new((grid[r][s], grid[r + 1][s], grid[r + 1][(s + 1) % SEG], grid[r][(s + 1) % SEG]))
            f.smooth = True
            for l, (u, w) in zip(f.loops, [(s, r), (s, r + 1), (s + 1, r + 1), (s + 1, r)]):
                l[uv].uv = (u / SEG * 6, -w / ROW * length * 5)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    for gi, bone in enumerate(["pelvis", "thigh_l", "thigh_r"]):
        g = o.vertex_groups.new(name=bone)
        for i, w in enumerate(weights):
            if w[gi] > 0.001:
                g.add([i], w[gi], "REPLACE")
    o.parent = rig
    o.modifiers.new("Armature", "ARMATURE").object = rig
    return o


def build(cid, c):
    bpy.ops.wm.read_homefile(use_empty=True)
    macro = TargetService.get_default_macro_info_dict()
    for k in ("gender", "age", "muscle", "weight", "height"):
        macro[k] = c[k]
    macro["proportions"] = 0.8
    macro["race"] = dict(zip(("asian", "african", "caucasian"), c["race"]))
    body = HumanService.create_human(macro_detail_dict=macro, scale=0.1)
    rig = HumanService.add_builtin_rig(body, "game_engine")
    HumanService.set_character_skin(find(c["skin"], ".mhmat"), body, skin_type="GAMEENGINE")
    for sub, kind in [("high-poly", "Eyes"), (c["brow"], "Eyebrows"), ("eyelashes01", "Eyelashes"), (c["hair"], "Hair")]:
        HumanService.add_mhclo_asset(find(sub, ".mhclo"), body, asset_type=kind, material_type="GAMEENGINE", subdiv_levels=0)

    # aplica a forma e remove a geometria auxiliar
    bpy.context.view_layer.objects.active = body
    if body.data.shape_keys:
        bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
    gi = body.vertex_groups["body"].index
    bm = bmesh.new()
    bm.from_mesh(body.data)
    dl = bm.verts.layers.deform.verify()
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if gi not in v[dl]], context="VERTS")
    bm.to_mesh(body.data)
    bm.free()
    for m in list(body.modifiers):
        if m.type != "ARMATURE":
            body.modifiers.remove(m)

    B = rig.data.bones
    head = lambda n: rig.matrix_world @ B[n].head_local
    waist = head("spine_01").z + 0.02
    knee, ankle, neck = head("calf_l").z, head("foot_l").z, head("neck_01").z
    elbow_x = abs(head("lowerarm_l").x)
    wrist = head("hand_l")
    fab_n = f"{DL}/ph/tex/fabric_nor.jpg"
    cloth = material("tunic", image_from(f"{DL}/ph/tex/fabric_diff.jpg", c["tunic"], cid + "_tunic"), fab_n)
    trim = material("trim", image_from(f"{DL}/ph/tex/fabric_diff.jpg", c["trim"], cid + "_trim"), fab_n, 0.55, 0.2)
    pants = material("pants", image_from(f"{DL}/ph/tex/fabric_diff.jpg", c["pants"], cid + "_pants"), fab_n)
    leather = material("leather", image_from(f"{DL}/ph/tex/leather_diff.jpg", (0.19, 0.095, 0.045), cid + "_lea"), f"{DL}/ph/tex/leather_nor.jpg", 0.6)

    TORSO = {"pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r", "breast_l", "breast_r"}
    ARM = {"upperarm_l", "upperarm_r"}
    LOW = {"lowerarm_l", "lowerarm_r"}
    LEG = {"pelvis", "thigh_l", "thigh_r", "calf_l", "calf_r", "spine_01"}
    FOOT = {"foot_l", "foot_r", "ball_l", "ball_r"}
    vneck = lambda co: co.z < neck - 0.005 - max(0, 0.11 - abs(co.x) * 1.5) * (1 if co.y < head("neck_01").y else 0)

    def torso(co, b):
        if b in TORSO:
            return waist - 0.1 < co.z and vneck(co)
        if b in ARM:
            return c["sleeve"] or abs(co.x) < abs(head("upperarm_l").x) + 0.045
        return c["sleeve"] and b in LOW
    shell(body, rig, "g_tunic", cloth, torso, 0.012)
    shell(body, rig, "g_pants", pants, lambda co, b: b in LEG and co.z < waist, 0.009)
    shell(body, rig, "g_boots", leather, lambda co, b: (b in FOOT) or (b in ("calf_l", "calf_r") and co.z < knee * 0.72), 0.019)
    shell(body, rig, "g_boottrim", trim, lambda co, b: b.startswith("calf") and knee * 0.66 < co.z < knee * 0.75, 0.025)
    if not c["sleeve"]:
        shell(body, rig, "g_bracers", leather, lambda co, b: b in LOW and elbow_x + 0.03 < abs(co.x), 0.011)
        shell(body, rig, "g_cuffs", trim, lambda co, b: b in LOW and elbow_x + 0.03 < abs(co.x) < elbow_x + 0.075, 0.016)
    shell(body, rig, "g_sash", trim, lambda co, b: b in TORSO | {"thigh_l", "thigh_r"} and waist - 0.055 < co.z < waist + 0.05, 0.025)
    shell(body, rig, "g_collar", trim, lambda co, b: b in TORSO and vneck(co) and not vneck(co + Vector((0, 0, 0.032))), 0.017)
    if c["gender"] > 0.5 or cid == "naia":
        shell(body, rig, "g_guard", leather, lambda co, b: b in ("upperarm_l", "clavicle_l") and abs(co.x) > abs(head("upperarm_l").x) - 0.05 and abs(co.x) < abs(head("upperarm_l").x) + 0.1 and co.z > head("upperarm_l").z - 0.03, 0.032)

    near = [v.co for v in body.data.vertices if abs(v.co.z - waist) < 0.03 and abs(v.co.x) < 0.24]
    rx = max(abs(v.x) for v in near) + 0.026
    ys = [v.y for v in near]
    cy, ry = (min(ys) + max(ys)) / 2, (max(ys) - min(ys)) / 2 + 0.032
    length = (waist - ankle) * c["skirt"]
    skirt(rig, "g_skirt", cloth, waist - 0.03, length, rx, ry, cy)
    skirt(rig, "g_hem", trim, waist - 0.03 - length * 0.965, length * 0.05, rx * 1.43, ry * 1.6, cy)

    # remove a pele escondida sob a roupa
    dom = dominant(body, set(B.keys()))
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.verts.ensure_lookup_table()
    def hidden(v):
        b, co = dom[v.index], v.co
        if b in FOOT or (b.startswith("calf") and co.z < knee * 0.68):
            return True
        if b in ("thigh_l", "thigh_r", "calf_l", "calf_r", "pelvis", "spine_01", "spine_02"):
            return True
        return b == "spine_03" and co.z < neck - 0.16
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(hidden(v) for v in f.verts)], context="FACES")
    bm.to_mesh(body.data)
    bm.free()

    animate(rig)

    for img in bpy.data.images:
        limit = 1024 if "skinned" in img.name or "diffuse3" in img.name or "diffuse2" in img.name else 512
        if img.size[0] > limit:
            img.scale(limit, int(limit * img.size[1] / img.size[0]))
            img.pack()
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{cid}.glb", export_format="GLB", export_animation_mode="ACTIONS",
                              export_image_format="AUTO", export_apply=False, export_force_sampling=True)
    print("OK", cid)


MAP = {"root": "Root", "DEF-hips": "pelvis", "DEF-spine.001": "spine_01", "DEF-spine.002": "spine_02",
       "DEF-spine.003": "spine_03", "DEF-neck": "neck_01", "DEF-head": "head"}
for s, t in [("L", "l"), ("R", "r")]:
    for a, b in [("shoulder", "clavicle"), ("upper_arm", "upperarm"), ("forearm", "lowerarm"), ("hand", "hand"),
                 ("thigh", "thigh"), ("shin", "calf"), ("foot", "foot"), ("toe", "ball")]:
        MAP[f"DEF-{a}.{s}"] = f"{b}_{t}"
    for i in (1, 2, 3):
        MAP[f"DEF-thumb.0{i}.{s}"] = f"thumb_0{i}_{t}"
        for f in ("index", "middle", "ring", "pinky"):
            MAP[f"DEF-f_{f}.0{i}.{s}"] = f"{f}_0{i}_{t}"

CHILD = {}
for s in "lr":
    CHILD.update({f"upperarm_{s}": f"lowerarm_{s}", f"lowerarm_{s}": f"hand_{s}", f"hand_{s}": f"middle_01_{s}",
                  f"thigh_{s}": f"calf_{s}", f"calf_{s}": f"foot_{s}", f"foot_{s}": f"ball_{s}"})
    for f in ("thumb", "index", "middle", "ring", "pinky"):
        CHILD.update({f"{f}_01_{s}": f"{f}_02_{s}", f"{f}_02_{s}": f"{f}_03_{s}"})

CLIPS = {"Idle_Loop": "Idle", "Walk_Loop": "Walk", "Jog_Fwd_Loop": "Run", "Sprint_Loop": "Sprint", "Jump_Start": "JumpStart",
         "Jump_Loop": "JumpAir", "Jump_Land": "Land", "Roll": "Roll", "Punch_Jab": "Jab", "Punch_Cross": "Cross",
         "Idle_Talking_Loop": "Talk", "Hit_Chest": "Hit", "Interact": "Interact", "Crouch_Idle_Loop": "Crouch"}


def ordered(rig):
    out = []
    def rec(b):
        out.append(b)
        for ch in b.children:
            rec(ch)
    for b in rig.data.bones:
        if not b.parent:
            rec(b)
    return out


def apply_pose(rig, world_rot, hips_delta, frame):
    """Aplica rotações em espaço de armadura e grava keyframes."""
    posed = {}
    for b in ordered(rig):
        pb = rig.pose.bones[b.name]
        rest = b.matrix_local.to_quaternion()
        rel = b.parent.matrix_local.to_quaternion().inverted() @ rest if b.parent else rest
        parent = posed[b.parent.name] if b.parent else Quaternion()
        frame_q = parent @ rel
        q = world_rot.get(b.name, frame_q)
        posed[b.name] = q
        basis = frame_q.inverted() @ q
        pb.rotation_mode = "QUATERNION"
        prev = pb.rotation_quaternion.copy()
        if basis.dot(prev) < 0:
            basis.negate()
        pb.rotation_quaternion = basis
        pb.keyframe_insert("rotation_quaternion", frame=frame)
        if b.name == "pelvis":
            pb.location = frame_q.inverted() @ hips_delta
            pb.keyframe_insert("location", frame=frame)


def animate(rig):
    before = set(bpy.data.objects)
    old = set(bpy.data.actions)
    bpy.ops.import_scene.gltf(filepath=UAL)
    new = set(bpy.data.objects) - before
    src = next(o for o in new if o.type == "ARMATURE")
    actions = {a.name.split("_Rig")[0]: a for a in set(bpy.data.actions) - old}
    sw, tw = src.matrix_world, rig.matrix_world
    sname = {v: k for k, v in MAP.items()}
    align, srest = {}, {}
    for s, t in MAP.items():
        if s not in src.data.bones or t not in rig.data.bones:
            continue
        srest[t] = (sw @ src.data.bones[s].matrix_local).to_quaternion()
        q = Quaternion()
        if t in CHILD:
            ch = CHILD[t]
            d_s = sw @ src.data.bones[sname[ch]].head_local - sw @ src.data.bones[s].head_local
            d_t = tw @ rig.data.bones[ch].head_local - tw @ rig.data.bones[t].head_local
            q = d_t.rotation_difference(d_s)
        elif t.endswith(("_03_l", "_03_r")):
            q = align.get(t.replace("_03_", "_02_"), (Quaternion(), None))[0]
        align[t] = (q, q @ (tw @ rig.data.bones[t].matrix_local).to_quaternion())
    hs = (sw @ src.data.bones["DEF-hips"].head_local).z
    ht = (tw @ rig.data.bones["pelvis"].head_local).z
    scene = bpy.context.scene
    src.animation_data_create()
    rig.animation_data_create()
    made = []
    idle_pose = {}
    for sclip, name in CLIPS.items():
        a = actions.get(sclip) or next((v for k, v in actions.items() if k.startswith(sclip)), None)
        if a is None:
            print("FALTA", sclip, list(actions)[:5])
            continue
        src.animation_data.action = a
        if a.slots if hasattr(a, "slots") else False:
            src.animation_data.action_slot = a.slots[0]
        out = bpy.data.actions.new(name)
        rig.animation_data.action = out
        f0, f1 = map(int, a.frame_range)
        for f in range(f0, f1 + 1):
            scene.frame_set(f)
            rots = {}
            for t, (_, aligned) in align.items():
                if t == "Root":
                    continue
                pose = (sw @ src.pose.bones[sname[t]].matrix).to_quaternion()
                rots[t] = pose @ srest[t].inverted() @ aligned
            delta = (sw @ src.pose.bones["DEF-hips"].head) - (sw @ src.data.bones["DEF-hips"].head_local)
            delta *= ht / hs
            apply_pose(rig, rots, delta, f - f0)
            if name == "Idle" and f == f0:
                idle_pose = (dict(rots), delta.copy())
        made.append(out)
    for o in new:
        bpy.data.objects.remove(o)
    for a in set(bpy.data.actions) - old - set(made):
        bpy.data.actions.remove(a)
    custom(rig, idle_pose, made)
    for a in made:
        a.use_fake_user = True
    rig.animation_data.action = None
    for pb in rig.pose.bones:
        pb.matrix_basis = Matrix()


# ---------- golpes autorais, definidos por direção dos membros ----------
def D(fwd, left, up):
    return Vector((left, -fwd, up)).normalized()


def custom(rig, idle, made):
    rest_w = {b.name: b.matrix_local.to_quaternion() for b in rig.data.bones}
    heads = {b.name: b.head_local.copy() for b in rig.data.bones}
    hip_h = heads["pelvis"].z

    def pose(spec):
        rots = dict(idle[0])
        yaw = Quaternion((0, 0, 1), math.radians(spec.get("yaw", 0)))
        twist = Quaternion((0, 0, 1), math.radians(spec.get("twist", 0)))
        lean = Quaternion((1, 0, 0), math.radians(spec.get("lean", 0)))
        for b in rots:
            q = yaw @ rots[b]
            if b.startswith(("spine", "clavicle", "upperarm", "lowerarm", "hand", "neck")):
                q = twist @ lean @ q
            if b == "head":
                q = lean @ q
            if b.startswith(("index", "middle", "ring", "pinky", "thumb")):
                continue
            rots[b] = q
        # os dedos seguem a mão (punho/palma)
        for b in list(rots):
            if b.startswith(("index", "middle", "ring", "pinky", "thumb")):
                del rots[b]
        for bone, d in spec.items():
            if bone in ("yaw", "twist", "lean", "drop"):
                continue
            ch = CHILD[bone]
            cur = rots[bone] @ rest_w[bone].inverted() @ (heads[ch] - heads[bone])
            world = yaw @ d
            rots[bone] = cur.rotation_difference(world) @ rots[bone]
        return rots, idle[1] + Vector((0, 0, -spec.get("drop", 0) * hip_h))

    def both(f, l, u):
        return D(f, l, u), D(f, -l, u)

    stance = {"thigh_l": D(.45, .45, -1), "calf_l": D(-.05, .1, -1), "thigh_r": D(-.3, -.5, -1), "calf_r": D(-.45, -.1, -1),
              "foot_l": D(1, .2, -.35), "foot_r": D(.6, -.7, -.35), "drop": .11}
    guard = dict(stance, twist=-18, lean=6, upperarm_l=D(.6, .25, -.75), lowerarm_l=D(.45, -.45, .78), hand_l=D(.2, -.2, 1),
                 upperarm_r=D(.45, -.35, -.82), lowerarm_r=D(.55, .55, .62), hand_r=D(.2, .1, 1))
    guard2 = dict(guard, drop=.125, lean=8)
    L, R = both(-.35, .55, -.75)
    fl, fr = both(1, -.25, .05)
    horse = {"thigh_l": D(.35, .85, -.75), "calf_l": D(-.1, 0, -1), "thigh_r": D(.35, -.85, -.75), "calf_r": D(-.1, 0, -1),
             "foot_l": D(.8, .5, -.3), "foot_r": D(.8, -.5, -.3), "drop": .2}
    chamber = dict(horse, upperarm_l=L, upperarm_r=R, lowerarm_l=fl, lowerarm_r=fr, hand_l=D(1, 0, .1), hand_r=D(1, 0, .1))
    al, ar = both(1, .08, .02)
    thrust = dict(stance, drop=.17, lean=12, upperarm_l=al, upperarm_r=ar, lowerarm_l=D(1, -.1, .08), lowerarm_r=D(1, .1, .08),
                  hand_l=D(.2, .1, 1), hand_r=D(.2, -.1, 1))
    chamber_kick = dict(guard, yaw=35, twist=-20, lean=-8, drop=.02, thigh_r=D(.7, -.55, -.05), calf_r=D(-.3, -.3, -.9),
                        thigh_l=D(.05, .1, -1), calf_l=D(0, 0, -1))
    kick = dict(guard, yaw=75, twist=-35, lean=-18, drop=0, thigh_r=D(.55, .35, .65), calf_r=D(.55, .4, .68),
                foot_r=D(.4, .55, .65), thigh_l=D(-.05, .12, -1), calf_l=D(0, 0, -1), upperarm_r=D(-.5, -.6, -.55), lowerarm_r=D(-.7, -.4, -.4))
    arc_a = dict(horse, yaw=-55, twist=-40, upperarm_l=D(.1, -.8, .1), lowerarm_l=D(.3, -1, .1), upperarm_r=D(-.7, -.7, .15), lowerarm_r=D(-.8, -.6, .2))
    arc_b = dict(horse, yaw=50, twist=40, upperarm_l=D(-.5, .85, .15), lowerarm_l=D(-.6, .8, .2), upperarm_r=D(.3, .8, .1), lowerarm_r=D(.1, 1, .1))
    idle_s = {}
    clips = {
        "Guard": [(0, guard), (20, guard2), (40, guard)],
        "Charge": [(0, guard), (7, chamber), (18, dict(chamber, drop=.22, lean=5)), (30, chamber)],
        "Blast": [(0, chamber), (4, thrust), (15, dict(thrust, drop=.18)), (26, guard)],
        "Kick": [(0, guard), (6, chamber_kick), (11, kick), (16, kick), (21, chamber_kick), (28, guard)],
        "Arc": [(0, guard), (8, arc_a), (14, dict(horse, upperarm_l=al, lowerarm_l=al, upperarm_r=D(.7, -.7, 0), lowerarm_r=D(1, -.4, 0))), (19, arc_b), (25, arc_b), (34, guard)],
    }
    for name, keys in clips.items():
        a = bpy.data.actions.new(name)
        rig.animation_data.action = a
        poses = [(f, pose(s)) for f, s in keys]
        for i in range(len(poses) - 1):
            f0, p0 = poses[i]
            f1, p1 = poses[i + 1]
            names = set(p0[0]) & set(p1[0])
            for f in range(f0, f1 + 1):
                t = (f - f0) / (f1 - f0)
                t = t * t * (3 - 2 * t)
                rots = {b: p0[0][b].slerp(p1[0][b], t) for b in names}
                apply_pose(rig, rots, p0[1].lerp(p1[1], t), f)
        made.append(a)


only = os.environ.get("ONLY")
for cid, c in CHARS.items():
    if not only or cid in only.split(","):
        build(cid, c)
