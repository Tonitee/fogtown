"""Pure-Python stand-ins for the two things the prop builders need from
Blender: a small `Vector` (the subset of mathutils.Vector they use) and a
.glb writer. meshkit.py falls back to these when bpy isn't installed, so the
car (and any other kit) can be rebuilt with plain Python 3:

    python3 tools/env/build_car.py <repo_root>

Coordinates are given Blender-style (Z up, front of a prop toward -Y) and
written glTF-style (Y up), the same conversion Blender's exporter does:
(x, y, z) -> (x, z, -y). Faces are flat shaded (every face gets its own
vertices and normal), like the Blender path with use_smooth = False.
"""
import json
import math
import os
import struct


class Vector:
    __slots__ = ("x", "y", "z")

    def __init__(self, v=(0.0, 0.0, 0.0)):
        self.x, self.y, self.z = float(v[0]), float(v[1]), float(v[2])

    def __iter__(self):
        return iter((self.x, self.y, self.z))

    def __len__(self):
        return 3

    def __getitem__(self, i):
        return (self.x, self.y, self.z)[i]

    def __add__(self, o):
        return Vector((self.x + o[0], self.y + o[1], self.z + o[2]))

    def __sub__(self, o):
        return Vector((self.x - o[0], self.y - o[1], self.z - o[2]))

    def __neg__(self):
        return Vector((-self.x, -self.y, -self.z))

    def __mul__(self, k):
        return Vector((self.x * k, self.y * k, self.z * k))

    __rmul__ = __mul__

    def __truediv__(self, k):
        return Vector((self.x / k, self.y / k, self.z / k))

    def __repr__(self):
        return f"Vector(({self.x:.3f}, {self.y:.3f}, {self.z:.3f}))"

    def dot(self, o):
        return self.x * o[0] + self.y * o[1] + self.z * o[2]

    def cross(self, o):
        return Vector((self.y * o[2] - self.z * o[1], self.z * o[0] - self.x * o[2], self.x * o[1] - self.y * o[0]))

    @property
    def length(self):
        return math.sqrt(self.dot(self))

    def normalized(self):
        n = self.length
        return self / n if n > 1e-12 else Vector()

    def lerp(self, o, t):
        return self + (Vector(o) - self) * t


def _to_gltf(p):
    return (p[0], p[2], -p[1])


def write_glb(parts, out_path):
    """parts: objects with .name, .verts, .faces, .uvs and optional .origin
    (Blender coords; verts are relative to it). One node + mesh per part."""
    blob = bytearray()
    views, accessors, meshes, nodes = [], [], [], []

    def add_view(data, target):
        while len(blob) % 4:
            blob.append(0)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(data), "target": target})
        blob.extend(data)
        return len(views) - 1

    for part in parts:
        pos, nrm, uv = [], [], []
        for face, fuv in zip(part.faces, part.uvs):
            pts = [part.verts[i] for i in face]
            n = Vector()
            for i in range(len(pts)):
                n = n + Vector(pts[i]).cross(pts[(i + 1) % len(pts)])
            n = n.normalized()
            for k in range(1, len(pts) - 1):           # fan (faces are convex)
                for idx in (0, k, k + 1):
                    pos.append(_to_gltf(pts[idx]))
                    nrm.append(_to_gltf(n))
                    u, v = fuv[idx]
                    uv.append((u, 1.0 - v))            # glTF v runs down
        count = len(pos)
        lo = [min(p[i] for p in pos) for i in range(3)]
        hi = [max(p[i] for p in pos) for i in range(3)]
        attrs = {}
        for key, data, fmt, typ in (("POSITION", pos, "3f", "VEC3"), ("NORMAL", nrm, "3f", "VEC3"),
                                    ("TEXCOORD_0", uv, "2f", "VEC2")):
            raw = b"".join(struct.pack("<" + fmt, *d) for d in data)
            acc = {"bufferView": add_view(raw, 34962), "componentType": 5126, "count": count, "type": typ}
            if key == "POSITION":
                acc["min"], acc["max"] = lo, hi
            accessors.append(acc)
            attrs[key] = len(accessors) - 1
        meshes.append({"name": part.name, "primitives": [{"attributes": attrs, "material": 0}]})
        node = {"name": part.name, "mesh": len(meshes) - 1}
        origin = getattr(part, "origin", None)
        if origin is not None and any(abs(c) > 1e-9 for c in origin):
            node["translation"] = list(_to_gltf(origin))
        nodes.append(node)

    doc = {
        "asset": {"version": "2.0", "generator": "fogtown glbkit"},
        "scene": 0,
        "scenes": [{"nodes": list(range(len(nodes)))}],
        "nodes": nodes,
        "meshes": meshes,
        "materials": [{"name": "atlas", "pbrMetallicRoughness": {"metallicFactor": 0.0, "roughnessFactor": 1.0}}],
        "accessors": accessors,
        "bufferViews": views,
        "buffers": [{"byteLength": len(blob)}],
    }
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    while len(blob) % 4:
        blob.append(0)
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(blob)))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        f.write(struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))
