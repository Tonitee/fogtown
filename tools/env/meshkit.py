"""Tiny mesh-building kit for the city props (Blender Python, bpy).

Geometry is built as plain lists (verts, faces, per-face-corner UVs) so each
prop script reads like a recipe, then turned into one Blender object per prop
and exported together as a .glb. Shading is flat (PS1 style): every face gets
the atlas tile it names, mapped by a simple planar or cylindrical projection.
"""
import math
import os

try:
    import bpy
    from mathutils import Vector
except ImportError:                 # no Blender: plain-Python fallback (glbkit.py)
    bpy = None
    from glbkit import Vector


class Part:
    """Accumulates faces for one exported object."""

    def __init__(self, name, atlas_table, atlas_size):
        self.name = name
        self.table = atlas_table
        self.size = atlas_size
        self.verts = []
        self.faces = []
        self.uvs = []
        self.origin = None   # pivot (Blender coords); verts are then relative to it

    # ---------------------------------------------------------------- basics
    def rect(self, tile, inset=0.5, sub=None):
        """Tile -> (u0, v0, u1, v1), inset by half a pixel to avoid bleeding.
        sub=(a0, b0, a1, b1) picks a 0..1 sub-rectangle of the tile
        (a left->right, b bottom->top)."""
        x, y, w, h = self.table[tile]
        s = self.size
        u0, u1 = (x + inset) / s, (x + w - inset) / s
        v0, v1 = 1 - (y + h - inset) / s, 1 - (y + inset) / s
        if sub:
            a0, b0, a1, b1 = sub
            u0, u1 = u0 + (u1 - u0) * a0, u0 + (u1 - u0) * a1
            v0, v1 = v0 + (v1 - v0) * b0, v0 + (v1 - v0) * b1
        return u0, v0, u1, v1

    def face(self, pts, uvs):
        base = len(self.verts)
        self.verts += [Vector(p) for p in pts]
        self.faces.append(tuple(range(base, base + len(pts))))
        self.uvs.append(list(uvs))

    def quad(self, a, b, c, d, tile, sub=None, flip_u=False):
        """Quad a-b-c-d counter-clockwise seen from the front:
        a = bottom-left, b = bottom-right, c = top-right, d = top-left."""
        u0, v0, u1, v1 = self.rect(tile, sub=sub)
        if flip_u:
            u0, u1 = u1, u0
        self.face([a, b, c, d], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])

    def card(self, center, width, height, yaw, tile, double=True):
        """Upright quad (a cut-out card), facing yaw (radians, 0 = -Y)."""
        c = Vector(center)
        r = Vector((math.cos(yaw), math.sin(yaw), 0)) * (width / 2)
        up = Vector((0, 0, height))
        a, b = c - r, c + r
        self.quad(a, b, b + up, a + up, tile)
        if double:
            self.quad(b, a, a + up, b + up, tile, flip_u=True)

    def box(self, lo, hi, tiles, scale_uv=None):
        """Axis-aligned box. tiles: dict side->tile name, sides are
        '+x','-x','+y','-y','+z','-z' (missing side = no face)."""
        x0, y0, z0 = lo
        x1, y1, z1 = hi
        P = lambda x, y, z: Vector((x, y, z))  # noqa: E731
        sides = {
            "-y": (P(x0, y0, z0), P(x1, y0, z0), P(x1, y0, z1), P(x0, y0, z1)),
            "+y": (P(x1, y1, z0), P(x0, y1, z0), P(x0, y1, z1), P(x1, y1, z1)),
            "+x": (P(x1, y0, z0), P(x1, y1, z0), P(x1, y1, z1), P(x1, y0, z1)),
            "-x": (P(x0, y1, z0), P(x0, y0, z0), P(x0, y0, z1), P(x0, y1, z1)),
            "+z": (P(x0, y0, z1), P(x1, y0, z1), P(x1, y1, z1), P(x0, y1, z1)),
            "-z": (P(x0, y1, z0), P(x1, y1, z0), P(x1, y0, z0), P(x0, y0, z0)),
        }
        for side, tile in tiles.items():
            if tile:
                self.quad(*sides[side], tile)

    def loft(self, rings, tile, closed=True, cap_top=None, cap_bottom=None, u_repeat=1):
        """rings: list of lists of points (same count each), bottom to top.
        Side faces get a cylindrical unwrap of `tile`, u_repeat times around."""
        n = len(rings[0])
        segs = n if closed else n - 1
        u0, v0, u1, v1 = self.rect(tile)
        for ri in range(len(rings) - 1):
            ta, tb = ri / (len(rings) - 1), (ri + 1) / (len(rings) - 1)
            for i in range(segs):
                j = (i + 1) % n
                # segs should be a multiple of u_repeat so tiles wrap cleanly
                fa = round((i * u_repeat / segs) % 1.0, 6)
                fb = min(1.0, fa + u_repeat / segs)
                ua, ub = u0 + (u1 - u0) * fa, u0 + (u1 - u0) * fb
                va, vb = v0 + (v1 - v0) * ta, v0 + (v1 - v0) * tb
                self.face([rings[ri][i], rings[ri][j], rings[ri + 1][j], rings[ri + 1][i]],
                          [(ua, va), (ub, va), (ub, vb), (ua, vb)])
        for ring, tile_c, top in ((rings[-1], cap_top, True), (rings[0], cap_bottom, False)):
            if not tile_c:
                continue
            cu0, cv0, cu1, cv1 = self.rect(tile_c)
            pts = list(ring) if top else list(reversed(ring))
            cx = sum(p.x for p in ring) / n
            cy = sum(p.y for p in ring) / n
            ext = max(max(abs(p.x - cx), abs(p.y - cy)) for p in ring) or 1
            uvs = [(cu0 + (cu1 - cu0) * (0.5 + (p.x - cx) / ext / 2),
                    cv0 + (cv1 - cv0) * (0.5 + (p.y - cy) / ext / 2)) for p in pts]
            self.face(pts, uvs)

    def blob(self, center, radius, tile, seed=0, squash=1.0, segs=7, rows=4, jitter=0.18, u_repeat=1):
        """Lumpy low-poly sphere (UV sphere with random radial jitter)."""
        import random
        rnd = random.Random(seed)
        c = Vector(center)
        rings = []
        for r in range(1, rows):
            th = math.pi * r / rows
            ring = []
            for s in range(segs):
                ph = 2 * math.pi * s / segs + (r % 2) * math.pi / segs
                k = radius * (1 + rnd.uniform(-jitter, jitter))
                ring.append(c + Vector((math.sin(th) * math.cos(ph) * k,
                                        math.sin(th) * math.sin(ph) * k,
                                        -math.cos(th) * k * squash)))
            rings.append(ring)
        self.loft(rings, tile, u_repeat=u_repeat)
        u0, v0, u1, v1 = self.rect(tile)
        top = c + Vector((0, 0, radius * squash * (1 + rnd.uniform(0, jitter))))
        bot = c - Vector((0, 0, radius * squash * 0.85))
        for s in range(segs):
            t = (s + 1) % segs
            f0, f1 = s / segs, (s + 1) / segs
            # caps reuse a strip of the tile so their texels aren't smeared
            vt, vb = v1 - (v1 - v0) * 0.3, v0 + (v1 - v0) * 0.3
            self.face([rings[-1][s], rings[-1][t], top],
                      [(u0 + (u1 - u0) * f0, vt), (u0 + (u1 - u0) * f1, vt), (u0 + (u1 - u0) * (f0 + f1) / 2, v1)])
            self.face([rings[0][t], rings[0][s], bot],
                      [(u0 + (u1 - u0) * f1, vb), (u0 + (u1 - u0) * f0, vb), (u0 + (u1 - u0) * (f0 + f1) / 2, v0)])

    def projected(self, pts, mapping):
        """Face with UVs from a planar projection picked by the face normal.
        mapping: side ('+x','-x','+y','-y','+z','-z') ->
                 (tile, (axis_u, lo, hi), (axis_v, lo, hi)) with axis 0/1/2;
                 lo > hi flips that direction. Missing side -> face skipped."""
        pts = [Vector(p) for p in pts]
        n = Vector((0, 0, 0))
        for i in range(len(pts)):
            n += pts[i].cross(pts[(i + 1) % len(pts)])
        ax = max(range(3), key=lambda k: abs(n[k]))
        side = ("+" if n[ax] > 0 else "-") + "xyz"[ax]
        if side not in mapping:
            return
        tile, (au, ulo, uhi), (av, vlo, vhi) = mapping[side]
        u0, v0, u1, v1 = self.rect(tile)
        uvs = []
        for p in pts:
            fu = min(1, max(0, (p[au] - ulo) / (uhi - ulo)))
            fv = min(1, max(0, (p[av] - vlo) / (vhi - vlo)))
            uvs.append((u0 + (u1 - u0) * fu, v0 + (v1 - v0) * fv))
        self.face(pts, uvs)

    def tri_count(self):
        return sum(len(f) - 2 for f in self.faces)

    # ---------------------------------------------------------------- output
    def to_object(self, material):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata([tuple(v) for v in self.verts], [], self.faces)
        # from_pydata can drop faces it considers invalid; that would shift
        # every UV after it, so insist the face list survived intact.
        assert len(mesh.polygons) == len(self.faces), (self.name, len(mesh.polygons), len(self.faces))
        uv = mesh.uv_layers.new(name="UVMap")
        for poly, fuv in zip(mesh.polygons, self.uvs):
            for li, (u, v) in zip(poly.loop_indices, fuv):
                uv.data[li].uv = (u, v)
        for p in mesh.polygons:
            p.use_smooth = False
        mesh.update()
        mesh.materials.append(material)
        obj = bpy.data.objects.new(self.name, mesh)
        if self.origin is not None:
            obj.location = tuple(self.origin)
        bpy.context.scene.collection.objects.link(obj)
        return obj


def ring(center, rx, ry, n, phase=0.0, z=None, wobble=None):
    c = Vector(center)
    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n + phase
        k = 1 + (wobble[i % len(wobble)] if wobble else 0)
        pts.append(Vector((c.x + math.cos(a) * rx * k, c.y + math.sin(a) * ry * k, c.z if z is None else z)))
    return pts


def reset_scene():
    if bpy is None:
        return
    bpy.ops.wm.read_factory_settings(use_empty=True)


def atlas_material(name, image_path):
    if bpy is None:
        return None
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(image_path)
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 1.0
    return mat


def export(parts, material, out_path):
    """Builds every part as its own object and writes one .glb."""
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    if bpy is None:
        from glbkit import write_glb
        write_glb(parts, out_path)
        for p in parts:
            print(f"  {p.name:14s} {p.tri_count():5d} tris")
        print("wrote", out_path, "(glbkit)")
        return
    objs = [p.to_object(material) for p in parts]
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=out_path, export_format="GLB", use_selection=True,
                              export_apply=False, export_animations=False,
                              export_image_format="NONE", export_materials="PLACEHOLDER")
    for p in parts:
        print(f"  {p.name:14s} {p.tri_count():5d} tris")
    print("wrote", out_path)
