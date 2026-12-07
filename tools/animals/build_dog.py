"""Builds the gang's guard dog in Blender from code: models/animals/dog.glb.

An original mixed-breed guard dog (shepherd x mastiff build): about 0.62 m at
the withers, short black-and-tan coat, cropped-free natural ears half up, a
heavy leather collar. Low-poly PS1-style rigid parts, one object per body
part parented at its joint, so the animations are plain node rotations (the
way late-90s quadrupeds were done) and Godot plays them as they are.

Animations are made here from real dog gait data (references: Hildebrand's
gait diagrams; typical medium/large dog values):
  walk    4-beat lateral sequence, duty 0.62, 1.3 m/s, 1.7 strides/s
  trot    diagonal pairs, duty 0.42, 3.2 m/s, 2.6 strides/s
  gallop  rotary gallop, duty 0.30, 8.0 m/s, 2.9 strides/s, spine flexes
  idle (breathing, weight shifts), sniff (nose to the ground, walking slow),
  bark (front braced, head pumps), lunge (attack), sit, lie
The feet are placed by IK on the ground (no foot slide: stride length =
speed / stride frequency), the paws flex in the swing.

Run with Blender's Python:
    python3 tools/animals/build_dog.py <repo_root>
The atlas is painted by tools/animals/paint_dog.py first.
"""
import json
import math
import os
import sys

import bpy
from mathutils import Euler, Vector

ROOT = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else ".")
OUT = os.path.join(ROOT, "models", "animals", "dog.glb")
ATLAS = os.path.join(ROOT, "models", "animals", "dog_atlas.png")
FPS = 30

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dog_atlas import TILES, SIZE  # noqa: E402

# ------------------------------------------------------------------ proportions
# Dog faces -Y, up +Z. Heights in metres.
SHOULDER = Vector((0, -0.24, 0.50))      # front leg joint (point of shoulder / elbow region)
HIP = Vector((0, 0.27, 0.50))            # hind leg joint
HALF_W = 0.085                           # legs at +-x
FRONT = (0.22, 0.21, 0.07)               # upper arm, forearm, pastern (+ paw)
HIND = (0.21, 0.23, 0.13)                # thigh, shank, hock-to-paw
PAW_H = 0.035


# ------------------------------------------------------------------ mesh kit
class Part:
    def __init__(self, name):
        self.name = name
        self.verts, self.faces, self.uvs = [], [], []

    def tile_uv(self, tile, a, b):
        x, y, w, h = TILES[tile]
        u0, u1 = (x + 0.5) / SIZE, (x + w - 0.5) / SIZE
        v0, v1 = 1 - (y + 0.5) / SIZE, 1 - (y + h - 0.5) / SIZE
        return u0 + (u1 - u0) * a, v0 + (v1 - v0) * b

    def loft(self, p0, p1, rings, sides=6, tiles=None, cap0=None, cap1=None, phase=0.0, up=None):
        """Rings (t, rx, ry[, cx, cy]) along p0 -> p1. rx/cx run along the
        'up' vector, ry/cy across it. tiles: tile per band, or a function (phi, ri)
        where cos(phi) = 1 faces the 'up' vector."""
        p0, p1 = Vector(p0), Vector(p1)
        d = (p1 - p0)
        length = d.length
        d.normalize()
        ref = Vector(up) if up else (Vector((1, 0, 0)) if abs(d.x) < 0.9 else Vector((0, 0, 1)))
        ex = (ref - d * ref.dot(d)).normalized()
        ey = d.cross(ex)
        base = len(self.verts)
        for t, rx, ry, *c in rings:
            cx, cy = (c[0], c[1]) if c else (0.0, 0.0)
            for s in range(sides):
                phi = 2 * math.pi * s / sides + phase
                self.verts.append(p0 + d * (t * length) + ex * (cx + rx * math.sin(phi)) + ey * (cy + ry * math.cos(phi)))
        n = len(rings)
        for ri in range(n - 1):
            for s in range(sides):
                a, b = base + ri * sides + s, base + ri * sides + (s + 1) % sides
                c_, d_ = base + (ri + 1) * sides + (s + 1) % sides, base + (ri + 1) * sides + s
                tile = tiles(2 * math.pi * (s + 0.5) / sides + phase - math.pi / 2, ri) if callable(tiles) else tiles[min(ri, len(tiles) - 1)]
                self.faces.append([a, d_, c_, b])
                v0, v1 = ri / (n - 1), (ri + 1) / (n - 1)
                u0, u1 = s / sides, (s + 1) / sides
                self.uvs.append([self.tile_uv(tile, u0, v0), self.tile_uv(tile, u0, v1),
                                 self.tile_uv(tile, u1, v1), self.tile_uv(tile, u1, v0)])
        for cap, ri, rev in ((cap0, 0, True), (cap1, n - 1, False)):
            if cap:
                idx = [base + ri * sides + s for s in range(sides)]
                self.faces.append(list(reversed(idx)) if rev else idx)
                self.uvs.append([self.tile_uv(cap, 0.5 + 0.4 * math.sin(2 * math.pi * s / sides),
                                              0.5 + 0.4 * math.cos(2 * math.pi * s / sides)) for s in range(sides)])

    def build(self, pivot, parent=None, mat=None):
        me = bpy.data.meshes.new(self.name + "_mesh")
        me.from_pydata([tuple(v - pivot) for v in self.verts], [], self.faces)
        me.update()
        uvl = me.uv_layers.new(name="UVMap")
        for poly, uvs in zip(me.polygons, self.uvs):
            for li, uv in zip(poly.loop_indices, uvs):
                uvl.data[li].uv = uv
        me.materials.append(mat)
        obj = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(obj)
        obj.rotation_mode = "XYZ"
        if parent:
            obj.parent = parent
            obj.location = pivot - Vector(parent["pivot_world"])
        else:
            obj.location = pivot
        obj["pivot_world"] = pivot
        return obj


def coat(phi, ri, back="black", belly="tan"):
    """Black saddle on top, tan underneath (phi 0 = up for the body lofts)."""
    return back if math.cos(phi) > -0.25 else belly


# ------------------------------------------------------------------ the dog
def build(mat):
    objs = {}
    # hindquarters: rump to mid-back (pivot at the hip joint height, mid spine)
    rear = Part("hind")
    rear.loft((0, 0.40, 0.52), (0, 0.02, 0.56), [
        (0.0, 0.050, 0.050, 0, 0.0), (0.08, 0.105, 0.095), (0.30, 0.125, 0.115, 0, 0.0),
        (0.65, 0.120, 0.115, 0, 0.0), (1.0, 0.118, 0.120, 0, 0.0),
    ], sides=8, tiles=lambda phi, ri: coat(phi, ri, "black", "tan" if ri >= 1 else "black"), cap0="black",
        up=(0, 0, 1))
    # haunches: the thigh muscles over the hip joints
    for s in (1, -1):
        rear.loft((s * 0.075, 0.38, 0.55), (s * 0.085, 0.20, 0.40), [
            (0.0, 0.045, 0.040), (0.35, 0.085, 0.055), (0.75, 0.070, 0.048), (1.0, 0.035, 0.030)], sides=6,
            tiles=lambda phi, ri: coat(phi, ri, "black", "tan"), up=(0, 0, 1))
    objs["hind"] = rear.build(Vector((0, 0.06, 0.53)), None, mat)

    front = Part("chest")
    front.loft((0, 0.06, 0.56), (0, -0.36, 0.56), [
        (0.0, 0.122, 0.118, -0.005, 0), (0.35, 0.160, 0.124, -0.040, 0), (0.70, 0.180, 0.120, -0.065, 0),
        (0.92, 0.165, 0.105, -0.055, 0), (1.0, 0.115, 0.078, -0.030, 0),
    ], sides=8, tiles=lambda phi, ri: coat(phi, ri), cap1="tan", up=(0, 0, 1))
    # shoulder blades/upper arm mass
    for s in (1, -1):
        front.loft((s * 0.09, -0.20, 0.64), (s * 0.09, -0.26, 0.46), [
            (0.0, 0.050, 0.030), (0.5, 0.068, 0.040), (1.0, 0.050, 0.032)], sides=6, tiles=["black", "tan"],
            up=(0, 1, 0))
    objs["chest"] = front.build(Vector((0, 0.06, 0.53)), objs["hind"], mat)

    # neck: thick, rising forward from the withers, collar near the head
    neck = Part("neck")
    neck.loft((0, -0.28, 0.62), (0, -0.43, 0.77), [
        (0.0, 0.115, 0.095), (0.45, 0.092, 0.078), (0.62, 0.094, 0.080), (0.70, 0.094, 0.080), (1.0, 0.070, 0.062),
    ], sides=8, tiles=lambda phi, ri: "collar" if ri == 2 else coat(phi, ri), up=(0, 0, 1))
    objs["neck"] = neck.build(Vector((0, -0.30, 0.64)), objs["chest"], mat)

    head = Part("head")
    # skull: broad, stop, then the muzzle
    head.loft((0, -0.38, 0.84), (0, -0.56, 0.83), [
        (0.0, 0.050, 0.060), (0.25, 0.082, 0.078), (0.65, 0.078, 0.068), (1.0, 0.055, 0.054, 0, -0.01),
    ], sides=8, tiles=lambda phi, ri: "black" if math.cos(phi) > 0.2 else "tan", up=(0, 0, 1))
    head.loft((0, -0.54, 0.81), (0, -0.665, 0.785), [
        (0.0, 0.050, 0.048), (0.6, 0.044, 0.040), (1.0, 0.036, 0.032),
    ], sides=8, tiles=lambda phi, ri: "muzzle_top" if math.cos(phi) > 0.3 else "tan", cap1="nose", up=(0, 0, 1))
    # nose leather and eyes (small tan "eyebrow" pips above them)
    head.loft((0, -0.66, 0.797), (0, -0.678, 0.795), [(0, 0.022, 0.016), (1, 0.019, 0.014)], sides=6,
              tiles=["nose"], cap1="nose", up=(0, 0, 1))
    for s in (1, -1):
        head.loft((s * 0.054, -0.530, 0.862), (s * 0.062, -0.542, 0.858), [(0, 0.012, 0.010), (1, 0.010, 0.008)],
                  sides=6, tiles=["eye"], cap1="eye", up=(0, 0, 1))
        head.loft((s * 0.048, -0.518, 0.892), (s * 0.054, -0.528, 0.890), [(0, 0.008, 0.006), (1, 0.006, 0.004)],
                  sides=4, tiles=["tan"], cap1="tan", up=(0, 0, 1))
    objs["head"] = head.build(Vector((0, -0.42, 0.80)), objs["neck"], mat)

    jaw = Part("jaw")
    jaw.loft((0, -0.52, 0.772), (0, -0.65, 0.760), [(0.0, 0.018, 0.044), (1.0, 0.014, 0.030)], sides=6,
             tiles=lambda phi, ri: "mouth" if math.cos(phi) > 0.4 else "tan", cap1="tan", up=(0, 0, 1))
    objs["jaw"] = jaw.build(Vector((0, -0.52, 0.78)), objs["head"], mat)

    for s, nm in ((1, "ear.L"), (-1, "ear.R")):
        ear = Part(nm)
        # half-pricked: the base stands, the tip folds forward
        ear.loft((s * 0.052, -0.44, 0.885), (s * 0.080, -0.47, 0.975), [(0, 0.030, 0.009), (0.55, 0.026, 0.008), (1.0, 0.004, 0.004)],
                 sides=4, tiles=["black", "black"], up=(0, -1, 0), phase=math.pi / 4)
        objs[nm] = ear.build(Vector((s * 0.050, -0.44, 0.88)), objs["head"], mat)

    tail = Part("tail")
    tail.loft((0, 0.40, 0.53), (0, 0.50, 0.40), [(0, 0.030, 0.030), (1, 0.024, 0.024)], sides=6, tiles=["black"],
              up=(1, 0, 0))
    objs["tail"] = tail.build(Vector((0, 0.40, 0.53)), objs["hind"], mat)
    tail2 = Part("tail2")
    tail2.loft((0, 0.50, 0.40), (0, 0.54, 0.22), [(0, 0.024, 0.024), (0.7, 0.020, 0.020), (1, 0.006, 0.006)],
               sides=6, tiles=["black", "black"], up=(1, 0, 0))
    objs["tail2"] = tail2.build(Vector((0, 0.50, 0.40)), objs["tail"], mat)

    # legs: built straight down from the joint; poses come from the animation
    for side, s in (("L", 1), ("R", -1)):
        for end, joint, lens, parent, thick in (
                ("front", SHOULDER, FRONT, objs["chest"], (0.050, 0.034, 0.025)),
                ("hind", HIP, HIND, objs["hind"], (0.062, 0.034, 0.026))):
            top = Vector((s * HALF_W, joint.y, joint.z))
            names = [f"{end}_{k}.{side}" for k in ("upper", "lower", "paw")]
            p = top
            par = parent
            for k, (nm, ln, th) in enumerate(zip(names, lens, thick)):
                part = Part(nm)
                q = p + Vector((0, 0, -ln))
                tile = "tan"
                if k < 2:
                    part.loft(p + Vector((0, 0, 0.02)), q, [(0, th * 1.15, th * 1.25), (0.5, th, th * 1.1), (1, th * 0.75, th * 0.85)],
                              sides=6, tiles=[tile, tile], up=(1, 0, 0))
                else:
                    # pastern/hock + the paw: a rounded pad pointing forward
                    part.loft(p + Vector((0, 0, 0.01)), q + Vector((0, 0, PAW_H)), [(0, th, th), (1, th * 0.9, th * 0.9)],
                              sides=6, tiles=["tan"], up=(1, 0, 0))
                    part.loft(q + Vector((0, 0.020, PAW_H * 0.5)), q + Vector((0, -0.060, PAW_H * 0.4)),
                              [(0, 0.024, 0.016), (0.5, 0.030, 0.019), (1, 0.020, 0.012)], sides=6,
                              tiles=lambda phi, ri: "pad" if math.cos(phi) < -0.5 else "tan", cap0="tan", cap1="claw",
                              up=(0, 0, 1))
                objs[nm] = part.build(p, par, mat)
                par = objs[nm]
                p = q
    return objs


# ------------------------------------------------------------------ animation
def ik2(a, b, dx, dz, bend):
    """Planar 2-bone IK in the sagittal plane: from the joint, reach the
    point (dx forward, dz up). Returns the world angles of both segments
    measured from straight down, positive = swung forward. bend +1 puts the
    middle joint forward (hind knee), -1 back (front elbow)."""
    dist = max(1e-4, min(a + b - 1e-4, math.hypot(dx, dz)))
    base = math.atan2(dx, -dz)
    cos_a = (a * a + dist * dist - b * b) / (2 * a * dist)
    alpha = math.acos(max(-1.0, min(1.0, cos_a)))
    th1 = base + bend * alpha
    # second segment points from the middle joint to the target
    mx, mz = a * math.sin(th1), -a * math.cos(th1)
    th2 = math.atan2(dx - mx, -(dz - mz))
    return th1, th2


class Gait:
    def __init__(self, speed, freq, duty, phases, lift, stride_scale=1.0):
        self.speed, self.freq, self.duty, self.phases, self.lift = speed, freq, duty, phases, lift
        self.stride = speed / freq * stride_scale
        # ground covered while a foot is down: the foot must move back exactly
        # at body speed, or it slides
        self.reach = speed * duty / freq * stride_scale

    def foot(self, leg, t):
        """Foot position relative to its rest spot under the joint:
        (forward, up), plus swing progress (0 in stance)."""
        ph = (t * self.freq + self.phases[leg]) % 1.0
        L = self.reach
        if ph < self.duty:                          # stance: the ground slides back under the dog
            k = ph / self.duty
            return L * (0.5 - k), 0.0, 0.0
        k = (ph - self.duty) / (1 - self.duty)      # swing: lift, carry forward
        s = 0.5 - 0.5 * math.cos(math.pi * k)
        return L * (-0.5 + s), self.lift * math.sin(math.pi * k) ** 1.2, math.sin(math.pi * k)


# leg phase offsets (fraction of a stride): LH, LF, RH, RF order of footfalls
GAITS = {
    "walk": Gait(1.3, 1.7, 0.62, {"hind.L": 0.0, "front.L": 0.25, "hind.R": 0.5, "front.R": 0.75}, 0.07),
    "trot": Gait(3.2, 2.6, 0.42, {"hind.L": 0.0, "front.R": 0.0, "hind.R": 0.5, "front.L": 0.5}, 0.10),
    "gallop": Gait(8.0, 2.9, 0.30, {"hind.L": 0.0, "hind.R": 0.10, "front.R": 0.42, "front.L": 0.52}, 0.16),
    "sniff": Gait(0.6, 1.1, 0.70, {"hind.L": 0.0, "front.L": 0.25, "hind.R": 0.5, "front.R": 0.75}, 0.05),
}


# keyframes recorded here and written as JSON; tools/animals/dog_anims.gd
# turns them into a Godot AnimationLibrary (the glTF NLA export of many
# per-object actions mixed the clips up)
REC = {}
CUR = [None]


def key(obj, frame, rot=None, loc=None):
    tr = REC[CUR[0]]["tracks"].setdefault(obj.name, {"rot": {}, "loc": {}})
    if rot is not None:
        q = Euler(rot, "XYZ").to_quaternion()
        tr["rot"][frame] = (q.w, q.x, q.y, q.z)
    if loc is not None:
        tr["loc"][frame] = tuple(loc)


def pose_legs(objs, frame, feet, body_pitch, chest_pitch, hip_drop, chest_drop):
    """feet: {leg: (fwd, up, swing)} relative to the rest spot under the
    joint. Solves each leg and keys it. The body pitch tilts the joints."""
    for leg, (fwd, up, sw) in feet.items():
        end, side = leg.split(".")
        lens = FRONT if end == "front" else HIND
        joint_drop = chest_drop if end == "front" else hip_drop
        pitch = (chest_pitch + body_pitch) if end == "front" else body_pitch
        # distal segment: front pastern near upright, hind hock sloping back;
        # it flexes in the swing (paw folds back)
        if end == "front":
            th3 = math.radians(8) - math.radians(70) * sw
            bend = -1
        else:
            th3 = math.radians(-12) - math.radians(35) * sw
            bend = 1
        ground = Vector((fwd, -(SHOULDER.z if end == "front" else HIP.z) + joint_drop + up))
        # ankle point = paw contact minus the distal segment
        ax = ground.x - lens[2] * math.sin(th3)
        az = ground.y + lens[2] * math.cos(th3) + PAW_H
        th1, th2 = ik2(lens[0], lens[1], ax, az, bend)
        # objects rotate about X: positive X rotation swings the part toward
        # +Y (backward), so forward = negative
        o1, o2, o3 = (objs[f"{end}_{k}.{side}"] for k in ("upper", "lower", "paw"))
        key(o1, frame, rot=(-(th1) - pitch, 0, 0))
        key(o2, frame, rot=(-(th2 - th1), 0, 0))
        key(o3, frame, rot=(-(th3 - th2), 0, 0))


def act_begin(objs, name):
    CUR[0] = name
    REC[name] = {"tracks": {}}
    return name


def act_end(objs, name, frames):
    REC[name]["frames"] = frames
    REC[name]["loop"] = name in GAITS or name == "idle"


def reset(objs):
    for o in objs.values():
        o.rotation_euler = (0, 0, 0)
        o.location = Vector(o["rest_loc"])


def neutral_keys(objs, frame, skip=()):
    for o in objs.values():
        if o.name in skip:
            continue
        key(o, frame, rot=(0, 0, 0), loc=Vector(o["rest_loc"]))


def make_gait(objs, name, g, cycles=1):
    act_begin(objs, name)
    n = int(round(FPS / g.freq)) * cycles
    for f in range(n + 1):
        t = f / FPS
        ph = (t * g.freq) % 1.0
        feet = {leg: g.foot(leg, t) for leg in g.phases}
        neutral_keys(objs, f + 1, skip=[nm for nm in objs if "_" in nm and nm.split("_")[0] in ("front", "hind")])
        bob = {"walk": 0.012, "trot": 0.022, "gallop": 0.05, "sniff": 0.008}[name]
        # two bounces per stride at walk/trot, one at the gallop
        nb = 1 if name == "gallop" else 2
        hip_drop = bob * (0.5 - 0.5 * math.cos(2 * math.pi * (ph * nb)))
        chest_drop = bob * (0.5 - 0.5 * math.cos(2 * math.pi * (ph * nb + 0.25)))
        body_pitch = 0.0
        flex = 0.0
        if name == "gallop":
            flex = math.radians(9) * math.sin(2 * math.pi * ph)        # spine flexes / extends
            body_pitch = math.radians(4) * math.sin(2 * math.pi * (ph + 0.25))
        hind = objs["hind"]
        key(hind, f + 1, rot=(body_pitch, 0, 0), loc=Vector(hind["rest_loc"]) + Vector((0, 0, -hip_drop)))
        key(objs["chest"], f + 1, rot=(flex - body_pitch * 0.5, 0, 0))
        head_nod = {"walk": 3, "trot": 2, "gallop": 6, "sniff": 0}[name]
        neck_rest = {"walk": 6, "trot": 14, "gallop": 22, "sniff": 62}[name]
        # +X rotation tips the nose down (the dog faces -Y)
        key(objs["neck"], f + 1, rot=(math.radians(neck_rest + head_nod * math.sin(4 * math.pi * ph)), 0, 0))
        key(objs["head"], f + 1, rot=(math.radians({"sniff": 45}.get(name, 0) - neck_rest * 0.4), 0, 0))
        tail_sway = {"walk": 10, "trot": 8, "gallop": 4, "sniff": 14}[name]
        key(objs["tail"], f + 1, rot=(math.radians({"gallop": 25}.get(name, 5)), 0, math.radians(tail_sway) * math.sin(2 * math.pi * ph)))
        pose_legs(objs, f + 1, feet, body_pitch, flex, hip_drop, chest_drop)
    act_end(objs, name, n + 1)


def make_still(objs, name, length, fn):
    """fn(t) -> {obj name: (rot or None, loc offset or None)} plus 'feet'."""
    act_begin(objs, name)
    n = int(length * FPS)
    for f in range(n + 1):
        t = f / FPS
        poses = fn(t)
        for nm, o in objs.items():
            if nm.split("_")[0] in ("front", "hind") and "_" in nm:
                continue
            rot, off = poses.get(nm, (None, None))
            key(o, f + 1, rot=rot or (0, 0, 0), loc=Vector(o["rest_loc"]) + (Vector(off) if off else Vector()))
        feet = poses.get("feet") or {leg: (0.0, 0.0, 0.0) for leg in ("front.L", "front.R", "hind.L", "hind.R")}
        bp = poses.get("pitch", 0.0)
        pose_legs(objs, f + 1, feet, bp, poses.get("chest_pitch", 0.0), poses.get("hip_drop", 0.0), poses.get("chest_drop", 0.0))
    act_end(objs, name, n + 1)


def idle(t):
    br = math.sin(2 * math.pi * t / 1.6)           # breathing, ~37 breaths/min resting-alert
    look = math.sin(2 * math.pi * t / 4.0)
    return {
        "chest": ((math.radians(0.6) * br, 0, 0), None),
        "neck": ((math.radians(-4 + 2 * br), 0, math.radians(14) * look), None),
        "head": ((math.radians(2), 0, 0), None),
        "jaw": ((math.radians(-6 - 4 * max(0.0, br)), 0, 0), None),     # panting a little
        "tail": ((math.radians(8), 0, math.radians(6) * math.sin(2 * math.pi * t / 2.0)), None),
        "hip_drop": 0.004 * br,
    }


def bark(t):
    # one bark every 0.55 s: the head drives forward and up, mouth snaps open
    k = (t % 0.55) / 0.55
    pulse = math.exp(-((k - 0.18) / 0.10) ** 2)
    feet = {"front.L": (0.06, 0.0, 0.0), "front.R": (0.08, 0.0, 0.0), "hind.L": (-0.04, 0.0, 0.0), "hind.R": (-0.02, 0.0, 0.0)}
    return {
        "chest": ((math.radians(-2 - 3 * pulse), 0, 0), None),
        "neck": ((math.radians(4 + 8 * pulse), 0, 0), None),
        "head": ((math.radians(-4 + 6 * pulse), 0, 0), None),
        "jaw": ((math.radians(-4 - 26 * pulse), 0, 0), None),
        "ear.L": ((math.radians(-10), 0, 0), None), "ear.R": ((math.radians(-10), 0, 0), None),
        "tail": ((math.radians(30), 0, 0), None),
        "feet": feet, "chest_drop": 0.03 * pulse, "hip_drop": 0.01,
    }


def lunge(t):
    # 0.9 s: crouch (0-0.3), spring forward with the jaws open (0.3-0.55), recover
    if t < 0.3:
        k = t / 0.3
        crouch, reach = 0.08 * k, 0.0
    elif t < 0.55:
        k = (t - 0.3) / 0.25
        crouch, reach = 0.08 * (1 - k), 0.35 * math.sin(math.pi * k * 0.5)
    else:
        k = (t - 0.55) / 0.35
        crouch, reach = 0.0, 0.35 * (1 - k)
    bite = math.exp(-((t - 0.5) / 0.08) ** 2)
    feet = {"front.L": (-reach * 0.2, 0.06 * bite, 0.3 * bite), "front.R": (-reach * 0.2 + 0.02, 0.06 * bite, 0.3 * bite),
            "hind.L": (-reach * 0.4, 0.0, 0.0), "hind.R": (-reach * 0.4 + 0.03, 0.0, 0.0)}
    return {
        "hind": (None, (0, -reach, -crouch * 0.6)),
        "neck": ((math.radians(10 + 12 * bite), 0, 0), None),
        "head": ((math.radians(6 * bite), 0, 0), None),
        "jaw": ((math.radians(-34 * bite), 0, 0), None),
        "ear.L": ((math.radians(-25), 0, 0), None), "ear.R": ((math.radians(-25), 0, 0), None),
        "tail": ((math.radians(20), 0, 0), None),
        "feet": feet, "chest_drop": crouch, "hip_drop": crouch * 0.6,
    }


def sit(t):
    br = math.sin(2 * math.pi * t / 1.6)
    # rump down on the hocks, front legs straight: the body pitches up
    return {
        "hind": ((math.radians(-32), 0, 0), (0, -0.02, -0.20)),
        "chest": ((math.radians(4 + 0.6 * br), 0, 0), None),
        "neck": ((math.radians(14), 0, 0), None),
        "head": ((math.radians(-16), 0, 0), None),
        "tail": ((math.radians(60), 0, 0), None),
        "pitch": math.radians(-32),
        "feet": {"front.L": (0.04, 0.0, 0.0), "front.R": (0.04, 0.0, 0.0),
                 "hind.L": (0.20, 0.0, 0.0), "hind.R": (0.20, 0.0, 0.0)},
        "hip_drop": 0.20, "chest_drop": -0.02,
    }


def lie(t):
    br = math.sin(2 * math.pi * t / 2.4)
    return {
        "hind": (None, (0, 0, -0.36)),
        "chest": ((math.radians(0.5 * br), 0, 0), None),
        "neck": ((math.radians(-2), 0, 0), None),
        "head": ((math.radians(-6), 0, 0), None),
        "tail": ((math.radians(80), 0, math.radians(30)), None),
        "feet": {"front.L": (0.26, 0.02, 0.6), "front.R": (0.24, 0.02, 0.6),
                 "hind.L": (0.24, 0.0, 0.8), "hind.R": (0.22, 0.0, 0.8)},
        "hip_drop": 0.36, "chest_drop": 0.36,
    }


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = FPS
    mat = bpy.data.materials.new("dog_mat")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(ATLAS)
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 1.0
    objs = build(mat)
    root = bpy.data.objects.new("dog", None)
    bpy.context.scene.collection.objects.link(root)
    objs["hind"].parent = root
    for o in objs.values():
        o["rest_loc"] = tuple(o.location)
    for name, g in GAITS.items():
        make_gait(objs, name, g, 2 if name == "walk" else (2 if name == "trot" else 3))
    make_still(objs, "idle", 4.0, idle)
    make_still(objs, "bark", 1.1, bark)
    make_still(objs, "lunge", 0.9, lunge)
    make_still(objs, "sit", 3.2, sit)
    make_still(objs, "lie", 4.8, lie)
    reset(objs)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_animations=False,
                              export_apply=False, export_yup=True)
    with open(os.path.join(os.path.dirname(OUT), "dog_anims.json"), "w") as fh:
        json.dump({"fps": FPS, "clips": REC}, fh)
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs.values())
    print("exported", OUT, tris, "tris")


if __name__ == "__main__":
    main()
