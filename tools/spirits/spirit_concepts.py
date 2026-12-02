"""Rough concept models for three Japanese-spirit enemy options (Blender bpy).
Built from flat-shaded primitives so Antonio can pick a direction before the
real low-poly model and atlas are made."""
import math
import os
import random
import sys


import bpy
import bmesh
from mathutils import Matrix, Vector

OUT = sys.argv[-1]
random.seed(4)
bpy.ops.wm.read_factory_settings(use_empty=True)
SC = bpy.context.scene
MATS = {}


def mat(name, rgb, emit=0.0):
    key = (name, rgb, emit)
    if key in MATS:
        return MATS[key]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*rgb, 1)
    p.inputs["Roughness"].default_value = 0.9
    if emit:
        p.inputs["Emission Color"].default_value = (*rgb, 1)
        p.inputs["Emission Strength"].default_value = emit
    MATS[key] = m
    return m


def obj_from_bm(bm, m, name="part", loc=(0, 0, 0), rot=(0, 0, 0), group=None):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = False
    me.materials.append(m)
    o = bpy.data.objects.new(name, me)
    o.location = loc
    o.rotation_euler = [math.radians(a) for a in rot]
    SC.collection.objects.link(o)
    if group is not None:
        o.parent = group
    return o


def box(size, loc, m, rot=(0, 0, 0), group=None, taper=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= size[0]
        v.co.y *= size[1]
        v.co.z *= size[2]
        if taper and v.co.z < 0:
            v.co.x *= taper
            v.co.y *= taper
    return obj_from_bm(bm, m, "box", loc, rot, group)


def cyl(r_top, r_bot, h, loc, m, segs=8, rot=(0, 0, 0), group=None, ragged=0.0, cap=True):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=cap, cap_tris=False, segments=segs,
                          radius1=r_bot, radius2=r_top, depth=h)
    if ragged:
        for v in bm.verts:
            if v.co.z < 0:
                v.co.z -= random.random() * ragged
    return obj_from_bm(bm, m, "cyl", loc, rot, group)


def ball(r, loc, m, scale=(1, 1, 1), segs=8, rings=5, group=None, rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=r)
    for v in bm.verts:
        v.co.x *= scale[0]
        v.co.y *= scale[1]
        v.co.z *= scale[2]
    return obj_from_bm(bm, m, "ball", loc, rot, group)


def cone(r, h, loc, m, rot=(0, 0, 0), segs=5, group=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r, radius2=0.0, depth=h)
    return obj_from_bm(bm, m, "cone", loc, rot, group)


def flame(loc, group, scale=1.0, col=(0.45, 0.75, 1.0)):
    """Hitodama: a soul flame, teardrop with a trailing tail."""
    g = mat("hitodama", col, 1.6)
    ball(0.09 * scale, loc, g, segs=6, rings=4, group=group)
    cone(0.07 * scale, 0.28 * scale, (loc[0], loc[1] + 0.02, loc[2] + 0.16 * scale), g,
         rot=(-15, 0, 0), group=group)


def empty(name, x):
    e = bpy.data.objects.new(name, None)
    e.location = (x, 0, 0)
    SC.collection.objects.link(e)
    return e


# ---------------------------------------------------------------- A: Yurei
def build_yurei(x):
    g = empty("A", x)
    robe = mat("shroud", (0.82, 0.84, 0.80))
    robe_sh = mat("shroud_shadow", (0.55, 0.60, 0.62))
    skin = mat("dead_skin", (0.62, 0.70, 0.70))
    hair = mat("hair", (0.03, 0.03, 0.04))
    eye = mat("eye", (1.0, 0.15, 0.1), 8.0)
    # burial kimono: narrow shoulders, wide trailing hem that frays into
    # nothing (no feet), floating ~25 cm off the ground
    cyl(0.17, 0.42, 1.15, (0, 0, 0.95), robe, segs=9, group=g, ragged=0.35, cap=False)
    cyl(0.12, 0.19, 0.28, (0, 0, 1.55), robe, segs=8, group=g)
    # left-over-right collar (dead are dressed right-over-left: inverted V)
    box((0.03, 0.02, 0.36), (0.05, -0.17, 1.45), robe_sh, rot=(0, 18, 0), group=g)
    box((0.03, 0.02, 0.36), (-0.05, -0.17, 1.45), robe_sh, rot=(0, -18, 0), group=g)
    # sash
    cyl(0.215, 0.235, 0.12, (0, 0, 1.22), robe_sh, segs=9, group=g)
    # arms held out in front, wrists limp; long sleeves droop under them
    for s in (-1, 1):
        box((0.09, 0.42, 0.09), (0.2 * s, -0.3, 1.42), robe, rot=(-8, 0, 0), group=g)
        box((0.06, 0.32, 0.36), (0.2 * s, -0.25, 1.24), robe, rot=(-4, 0, 0), group=g, taper=0.6)
        box((0.06, 0.05, 0.16), (0.2 * s, -0.54, 1.33), skin, rot=(-20, 0, 0), group=g)
        for f in (-1, 0, 1):
            box((0.012, 0.012, 0.11), (0.2 * s + f * 0.02, -0.56, 1.21), skin, group=g)
    # head, slightly bowed
    ball(0.13, (0, -0.02, 1.80), skin, scale=(0.9, 1.0, 1.15), group=g)
    # triangular paper headband (hitaikakushi)
    bm = bmesh.new()
    a = bm.verts.new((-0.06, 0, 0))
    b = bm.verts.new((0.06, 0, 0))
    c = bm.verts.new((0, 0, 0.09))
    bm.faces.new((a, b, c))
    obj_from_bm(bm, mat("paper", (0.95, 0.95, 0.9)), "tri", (0, -0.15, 1.88), group=g)
    # long black hair: crown shell, a curtain down the back and strands that
    # hang in front of the face, parted just enough to show one eye
    ball(0.145, (0, 0.0, 1.84), hair, scale=(1.0, 1.05, 0.95), group=g)
    box((0.30, 0.06, 0.95), (0, 0.12, 1.38), hair, rot=(4, 0, 0), group=g, taper=1.4)
    for i, sx in enumerate((-0.11, -0.08, -0.05, -0.02, 0.05, 0.08, 0.11)):
        ln = 0.62 + (i % 2) * 0.12
        box((0.035, 0.03, ln), (sx, -0.145, 1.83 - ln / 2), hair, rot=(-5, 0, 0), group=g)
    box((0.03, 0.02, 0.018), (0.015, -0.17, 1.78), eye, group=g)
    # soul flames
    flame((0.55, -0.1, 1.5), g)
    flame((-0.5, 0.15, 1.15), g, 0.8)
    g.location.z = 0.25
    return g


# ---------------------------------------------------------- B: Oni-mask spirit
def build_oni(x):
    g = empty("B", x)
    robe = mat("indigo", (0.07, 0.07, 0.14))
    robe2 = mat("indigo_light", (0.16, 0.17, 0.30))
    gold = mat("gold", (0.75, 0.55, 0.15))
    mask = mat("mask", (0.85, 0.80, 0.68))
    red = mat("lacquer", (0.6, 0.05, 0.04))
    mane = mat("mane", (0.85, 0.85, 0.82))
    glow = mat("eyes_gold", (1.0, 0.75, 0.2), 8.0)
    smoke = mat("smoke", (0.05, 0.05, 0.08))
    # tall (2.3 m): wide hakama skirt that dissolves into black smoke
    cyl(0.30, 0.55, 1.0, (0, 0, 0.75), robe, segs=8, group=g, ragged=0.3, cap=False)
    for i in range(5):
        a = i / 5 * math.tau
        cone(0.16, 0.5, (math.cos(a) * 0.38, math.sin(a) * 0.38, 0.12), smoke, rot=(180 + 20 * math.sin(a), 20 * math.cos(a), 0), group=g)
    # broad upper body, kimono jacket with stiff winged shoulders (kataginu)
    cyl(0.32, 0.30, 0.75, (0, 0, 1.6), robe2, segs=8, group=g)
    for s in (-1, 1):
        box((0.36, 0.30, 0.05), (0.38 * s, 0, 1.98), robe, rot=(0, 12 * s, 0), group=g)
    box((0.04, 0.02, 0.5), (0.07, -0.31, 1.7), gold, rot=(0, 15, 0), group=g)
    box((0.04, 0.02, 0.5), (-0.07, -0.31, 1.7), gold, rot=(0, -15, 0), group=g)
    # crest on the chest: the green carnation of the spirit-pact crews
    ball(0.05, (0.0, -0.33, 1.47), mat("carnation", (0.2, 0.7, 0.25), 1.5), group=g)
    # long arms, one hand gripping a spectral naginata
    for s in (-1, 1):
        box((0.14, 0.14, 0.75), (0.48 * s, -0.05, 1.55), robe2, rot=(12, 10 * s, 0), group=g, taper=1.5)
        box((0.09, 0.09, 0.18), (0.52 * s, -0.12, 1.12), mask, group=g)
        for f in (-1, 0, 1):
            cone(0.015, 0.14, (0.52 * s + f * 0.03, -0.14, 0.97), red, rot=(180, 0, 0), group=g)
    blade = mat("blade", (0.6, 0.9, 1.0), 4.0)
    box((0.03, 0.03, 2.2), (0.52, -0.15, 1.2), red, group=g)
    box((0.02, 0.10, 0.55), (0.52, -0.18, 2.5), blade, rot=(-6, 0, 0), group=g, taper=0.2)
    # head: wild white mane, carved mask with horns, gold eyes, fanged grin
    ball(0.2, (0, 0.08, 2.2), mane, scale=(1.1, 1.0, 1.0), segs=7, rings=4, group=g)
    for i in range(9):
        a = math.radians(-100 + i * 25)
        cone(0.08, 0.42, (math.sin(a) * 0.2, 0.1 + 0.05 * abs(math.cos(a)), 2.2 + math.cos(a) * 0.2), mane,
             rot=(0, math.degrees(a), 0), segs=4, group=g)
    box((0.5, 0.12, 0.7), (0, 0.16, 1.95), mane, group=g, taper=1.3)
    ball(0.17, (0, -0.12, 2.18), mask, scale=(0.95, 0.6, 1.2), segs=8, rings=5, group=g)
    for s in (-1, 1):
        cone(0.04, 0.24, (0.11 * s, -0.1, 2.42), gold, rot=(-20, 25 * s, 0), group=g)
        box((0.06, 0.02, 0.025), (0.06 * s, -0.225, 2.23), glow, rot=(0, 0, -15 * s), group=g)
        box((0.08, 0.02, 0.02), (0.06 * s, -0.225, 2.27), red, rot=(0, 0, 25 * s), group=g)
    box((0.16, 0.02, 0.04), (0, -0.225, 2.07), red, group=g)
    for f in (-1, 1):
        cone(0.012, 0.05, (0.05 * f, -0.235, 2.04), mask, rot=(180, 0, 0), group=g)
    flame((-0.6, 0.0, 1.9), g, 1.0, (1.0, 0.55, 0.15))
    g.location.z = 0.15
    return g


# ----------------------------------------------------- C: Long-neck (rokurokubi)
def build_longneck(x, stretched):
    g = empty("C" + ("s" if stretched else ""), x)
    kimono = mat("plum", (0.32, 0.06, 0.12))
    kimono2 = mat("plum_dark", (0.16, 0.03, 0.07))
    obi = mat("obi", (0.75, 0.62, 0.35))
    skin = mat("powder", (0.92, 0.90, 0.86))
    hair = mat("hair2", (0.04, 0.03, 0.04))
    pin = mat("pin", (0.85, 0.2, 0.2))
    eye = mat("eye_c", (0.9, 1.0, 0.3), 6.0)
    # kimono with a long trailing hem, sleeves to the knee
    cyl(0.20, 0.33, 1.25, (0, 0, 0.68), kimono, segs=9, group=g, ragged=0.15)
    cyl(0.215, 0.215, 0.24, (0, 0, 1.08), obi, segs=9, group=g)
    box((0.3, 0.12, 0.2), (0, 0.24, 1.10), obi, group=g)       # bow at the back
    box((0.05, 0.02, 0.32), (0.05, -0.2, 1.38), skin, rot=(0, 18, 0), group=g)
    box((0.05, 0.02, 0.32), (-0.05, -0.2, 1.38), skin, rot=(0, -18, 0), group=g)
    for s in (-1, 1):
        box((0.1, 0.1, 0.45), (0.25 * s, -0.04, 1.22), kimono, rot=(18, 0, 6 * s), group=g)
        box((0.07, 0.30, 0.55), (0.27 * s, -0.02, 0.98), kimono2, group=g, taper=0.8)
        box((0.05, 0.06, 0.1), (0.25 * s, -0.17, 1.02), skin, group=g)
    # neck: short at rest; when it strikes it unspools in a long S-curve
    if stretched:
        pts = []
        for i in range(19):
            t = i / 18
            pts.append(Vector((math.sin(t * math.pi * 2.0) * 0.3, -t * 2.1, 1.5 + math.sin(t * math.pi) * 0.75 - t * 0.1)))
        for a, b in zip(pts, pts[1:]):
            mid = (a + b) / 2
            d = b - a
            o = cyl(0.055, 0.055, d.length * 1.15, mid, skin, segs=6, group=g)
            o.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
        head_at = pts[-1] + Vector((0, -0.08, 0.05))
    else:
        cyl(0.055, 0.06, 0.16, (0, 0, 1.58), skin, segs=6, group=g)
        head_at = Vector((0, -0.01, 1.76))
    # head: white-powdered face, black lips, glowing slit eyes, tall
    # traditional hair with red pins
    h = head_at
    ball(0.12, h, skin, scale=(0.85, 0.95, 1.1), group=g)
    ball(0.15, h + Vector((0, 0.05, 0.1)), hair, scale=(1.0, 0.9, 0.85), group=g)
    ball(0.13, h + Vector((0, 0.04, 0.27)), hair, scale=(1.4, 0.8, 0.75), group=g)
    for s in (-1, 1):
        box((0.22, 0.012, 0.012), (h.x + 0.06 * s, h.y + 0.04, h.z + 0.27), pin, rot=(0, 0, 20 * s), group=g)
        box((0.035, 0.02, 0.012), (h.x + 0.04 * s, h.y - 0.1, h.z + 0.02), eye, rot=(0, 0, -12 * s), group=g)
    box((0.05, 0.02, 0.015), (h.x, h.y - 0.105, h.z - 0.065), hair, group=g)
    if stretched:
        box((0.09, 0.02, 0.03), (h.x, h.y - 0.105, h.z - 0.075), mat("mouth", (0.5, 0.0, 0.05)), group=g)
    g.location.z = 0.0
    return g


# ------------------------------------------------------------------ render
def setup():
    SC.render.engine = "CYCLES"
    SC.cycles.device = "CPU"
    SC.cycles.samples = 32
    SC.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.16, 0.18, 0.21, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    SC.world = w
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 2.6
    sun.rotation_euler = (math.radians(50), 0, math.radians(-30))
    SC.collection.objects.link(sun)
    floor = bpy.data.meshes.new("floor")
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=30)
    bm.to_mesh(floor)
    fo = bpy.data.objects.new("floor", floor)
    floor.materials.append(mat("floor", (0.2, 0.21, 0.22)))
    SC.collection.objects.link(fo)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    SC.collection.objects.link(cam)
    SC.camera = cam
    return cam


def shoot(cam, root, name, yaw, scale=2.9, tz=1.25, res=(330, 560)):
    for o in bpy.data.objects:
        if o.type in ("MESH",) and o.name != "floor":
            top = o
            while top.parent:
                top = top.parent
            o.hide_render = top != root
    SC.render.resolution_x, SC.render.resolution_y = res
    cam.data.ortho_scale = scale
    a = math.radians(yaw)
    target = Vector((root.location.x, 0, tz))
    off = Vector((-math.sin(a) * 8, -math.cos(a) * 8, 1.2))
    cam.location = target + off
    cam.rotation_euler = (-off).to_track_quat("-Z", "Y").to_euler()
    SC.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)


cam = setup()
A = build_yurei(-8)
B = build_oni(0)
C = build_longneck(8, False)
Cs = build_longneck(16, True)
shoot(cam, A, "A_front", 0)
shoot(cam, A, "A_34", -40)
shoot(cam, A, "A_side", -90)
shoot(cam, B, "B_front", 0, 3.2, 1.45)
shoot(cam, B, "B_34", -40, 3.2, 1.45)
shoot(cam, B, "B_side", -90, 3.2, 1.45)
shoot(cam, C, "C_front", 0)
shoot(cam, C, "C_34", -40)
cam_y = Cs.location.y
Cs.location.y += 1.0
shoot(cam, Cs, "C_strike", -80, 3.6, 1.3, (440, 560))
