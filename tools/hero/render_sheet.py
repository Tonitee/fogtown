"""Renders turnaround views of the hero for the concept sheet (Cycles, CPU)."""
import math
import os

import bpy
from mathutils import Vector

VIEWS = [  # name, yaw of camera around the character (0 = front), action, frame
    ("front", 0, None, 0),
    ("three_quarter", -40, None, 0),
    ("side", -90, None, 0),
    ("back", 180, None, 0),
    ("walk", -35, "walk", 6),
    ("face", -20, None, 0),
]


def render(rig, body, out_dir):
    os.makedirs(out_dir, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 24
    sc.render.resolution_x, sc.render.resolution_y = 300, 560
    sc.render.film_transparent = False
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.36, 0.38, 0.41, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    sc.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(55), 0, math.radians(-30))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    sc.collection.objects.link(cam)
    sc.camera = cam
    for name, yaw, action, frame in VIEWS:
        rig.animation_data.action = bpy.data.actions[action] if action else None
        for t in rig.animation_data.nla_tracks:
            t.mute = True
        if not action:
            for pb in rig.pose.bones:
                pb.rotation_euler = (0, 0, 0)
                pb.location = (0, 0, 0)
        sc.frame_set(frame)
        a = math.radians(yaw)
        if name == "face":
            cam.data.ortho_scale = 0.42
            target = Vector((0, 0, 1.66))
            sc.render.resolution_x, sc.render.resolution_y = 300, 300
        else:
            cam.data.ortho_scale = 1.95
            target = Vector((0, 0, 0.9))
            sc.render.resolution_x, sc.render.resolution_y = 300, 560
        offset = Vector((-math.sin(a) * 6, -math.cos(a) * 6, 0.25))
        cam.location = target + offset
        cam.rotation_euler = (-offset).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(out_dir, f"{name}.png")
        bpy.ops.render.render(write_still=True)
    rig.animation_data.action = None


def render_anims(rig, out_dir, yaw=-35):
    """Renders every other frame of each action from a three-quarter view."""
    os.makedirs(out_dir, exist_ok=True)
    sc = bpy.context.scene
    sc.cycles.samples = 8
    sc.render.resolution_x, sc.render.resolution_y = 240, 420
    cam = sc.camera
    cam.data.ortho_scale = 2.0
    a = math.radians(yaw)
    target = Vector((0, 0, 0.9))
    offset = Vector((-math.sin(a) * 6, -math.cos(a) * 6, 0.6))
    cam.location = target + offset
    cam.rotation_euler = (-offset).to_track_quat("-Z", "Y").to_euler()
    for t in rig.animation_data.nla_tracks:
        t.mute = True
    for act in bpy.data.actions:
        rig.animation_data.action = act
        start, end = (int(v) for v in act.frame_range)
        for f in range(start, end, 2):
            sc.frame_set(f)
            sc.render.filepath = os.path.join(out_dir, f"{act.name}_{f:03d}.png")
            bpy.ops.render.render(write_still=True)
