# Bigfoot crouch (sneak) animations, retargeted from the original Sketchfab clips
# (B_Sneak_F/B/L/R_Final, B_Sneak_Idle_Loop) onto the Roblox rig -> export/<Name>.rbxmx.
# Run in Blender with the source file open:
#   blender -b ../../Bigfoot_Sketchfab_src/bigfoot_import.blend --factory-startup --python sneak_export.py
# The rig in Roblox has the same 23 bones as the source armature (skeleton.json). For every bone the
# animated world pose is mapped into Roblox model space (axes A, offset of the Root bone), then
# turned into the bone's Transform: Transform = localRest^-1 * parentWorld^-1 * world.
# Translations are written in Blender metres: skeleton.json is in studs at SCALE (= metres * SCALE),
# and the Animator multiplies pose offsets by Model:GetScale(), as in locomotion_export.py.
import json
import os

import bpy
from mathutils import Matrix, Vector

HERE = r"C:/Users/user/Projects/Bigfoot/assets/models/Bigfoot/anim"  # Blender runs the script from a temp copy
OUT = os.path.join(HERE, "export")
FPS = 24
CURRENT_SCALE = 5.5140380859375 / 1.5  # Model:GetScale() of ServerStorage.Characters.Bigfoot

data = json.load(open(os.path.join(HERE, "skeleton.json")))
SCALE = data["scale"]
HIP = data["hip"]
ROOT_NAME = data["root"]
parent_of, local_rest = {}, {}
for b in data["bones"]:
    c = b["c"]
    parent_of[b["n"]] = b["p"]
    m = Matrix(((c[3], c[4], c[5], c[0] / SCALE), (c[6], c[7], c[8], c[1] / SCALE),
                (c[9], c[10], c[11], c[2] / SCALE), (0, 0, 0, 1)))
    local_rest[b["n"]] = m
BONES = [b["n"] for b in data["bones"]]

rest_world = {ROOT_NAME: Matrix.Identity(4)}


def rw(n):
    if n not in rest_world:
        rest_world[n] = rw(parent_of[n]) @ local_rest[n]
    return rest_world[n]


for n in BONES:
    rw(n)

# Blender (X left-of-forward, -Y forward, Z up) -> Roblox (X right, -Z forward, Y up)
A = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))

arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
scene = bpy.context.scene

def blender_world(name, posed):
    b = arm.pose.bones[name] if posed else arm.data.bones[name]
    m = arm.matrix_world @ (b.matrix if posed else b.matrix_local)
    return m.to_3x3().normalized(), (arm.matrix_world @ (b.head if posed else b.head_local))

# Per-bone constant frame change (Blender bone axes -> Roblox bone axes) and Root offset.
corr, offset = {}, None
arm.animation_data.action = None
for n in arm.pose.bones:
    n.matrix_basis = Matrix.Identity(4)
scene.frame_set(1)
for n in BONES:
    Rb, _ = blender_world(n, False)
    corr[n] = (A @ Rb).transposed() @ rest_world[n].to_3x3()
_, root_head = blender_world("Root", False)
offset = rest_world["Root"].to_translation() - A @ root_head
err = max((A @ blender_world(n, False)[1] + offset - rest_world[n].to_translation()).length for n in BONES)
print("SNK rest fit error (m):", round(err, 4))


def roblox_world(n):
    if n == ROOT_NAME:
        return Matrix.Identity(4)
    Rb, head = blender_world(n, True)
    R = A @ Rb @ corr[n]
    m = R.to_4x4()
    m.translation = A @ head + offset
    return m


def sample_frame():
    W = {n: roblox_world(n) for n in BONES}
    T = {}
    for n in BONES:
        p = parent_of[n]
        T[n] = local_rest[n].inverted() @ W[p].inverted() @ W[n] if p in W else Matrix.Identity(4)
    return T


def find_action(suffix):
    return [a for a in bpy.data.actions if a.name.endswith("|" + suffix)][0]


# ---------- rbxmx writer (same format as locomotion_export.py) ----------
_ref = [0]


def ref():
    _ref[0] += 1
    return "RBX%d" % _ref[0]


def fmt(x):
    return repr(float(x))


def cframe_xml(m):
    vals = [m[0][3], m[1][3], m[2][3], m[0][0], m[0][1], m[0][2], m[1][0], m[1][1], m[1][2], m[2][0], m[2][1], m[2][2]]
    tags = ["X", "Y", "Z", "R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22"]
    return "".join("<%s>%s</%s>" % (t, fmt(v), t) for t, v in zip(tags, vals))


children = {}
for n in BONES:
    children.setdefault(parent_of[n], []).append(n)


def build(name, frames, times, loop, priority):
    out = ['<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
           'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
           'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">',
           '<Item class="KeyframeSequence" referent="%s"><Properties>' % ref(),
           '<string name="Name">%s</string><bool name="Loop">%s</bool>' % (name, "true" if loop else "false"),
           '<token name="Priority">%d</token><float name="AuthoredHipHeight">%s</float></Properties>' % (priority, fmt(HIP))]

    def pose(nm, m, weight, T):
        out.append('<Item class="Pose" referent="%s"><Properties><string name="Name">%s</string>' % (ref(), nm))
        out.append('<CoordinateFrame name="CFrame">%s</CoordinateFrame>' % cframe_xml(m))
        out.append('<float name="Weight">%s</float><token name="EasingStyle">0</token>'
                   '<token name="EasingDirection">0</token></Properties>' % fmt(weight))
        for ch in sorted(children.get(nm, [])):
            pose(ch, T[ch], 1, T)
        out.append("</Item>")

    for T, t in zip(frames, times):
        out.append('<Item class="Keyframe" referent="%s"><Properties><string name="Name">Keyframe</string>'
                   '<float name="Time">%s</float></Properties>' % (ref(), fmt(t)))
        pose(ROOT_NAME, Matrix.Identity(4), 0, T)
        out.append("</Item>")
    out.append("</Item></roblox>")
    return "".join(out)


# name in Roblox, source clip, ground direction in Blender space (unit, where the body travels)
CLIPS = [
    ("Bigfoot_CrouchForward", "B_Sneak_F", Vector((0, -1, 0))),
    ("Bigfoot_CrouchBackward", "B_Sneak_B", Vector((0, 1, 0))),
    ("Bigfoot_CrouchLeft", "B_Sneak_L", Vector((1, 0, 0))),
    ("Bigfoot_CrouchRight", "B_Sneak_R_Final", Vector((-1, 0, 0))),
]
os.makedirs(OUT, exist_ok=True)
report = []
for name, clip, direction in CLIPS:
    act = find_action(clip)
    arm.animation_data.action = act
    first, last = (int(round(x)) for x in act.frame_range)
    period = last - first  # the last frame repeats the first
    frames, times, feet = [], [], []
    for i in range(period + 1):
        scene.frame_set(first + (i % period))
        frames.append(sample_frame())
        times.append(i / FPS)
        feet.append({s: (arm.matrix_world @ arm.pose.bones[s + "Foot"].head) for s in ("Left", "Right")})
    # Ground speed: how fast the planted (lower) foot slides back along the travel direction.
    dist = 0.0
    for i in range(period):
        low = min(("Left", "Right"), key=lambda s: feet[i][s].z)
        d = (feet[i + 1][low] - feet[i][low]).dot(direction)
        dist += max(-d, 0.0)
    duration = period / FPS
    speed = dist / duration * CURRENT_SCALE
    # Foot contacts: the frame each foot comes down (height minimum after a lift).
    contacts = []
    for s in ("Left", "Right"):
        zs = [f[s].z for f in feet[:period]]
        lo = min(zs)
        for i in range(period):
            if zs[i] < lo + 0.02 and zs[i - 1] >= lo + 0.02:
                contacts.append("%s@%.2f" % (s, i / period))
    xml = build(name, frames, times, True, 1)
    with open(os.path.join(OUT, name + ".rbxmx"), "w", encoding="utf-8") as fh:
        fh.write(xml)
    report.append("%s period=%d frames dur=%.3f GroundSpeed=%.3f contacts=%s bytes=%d"
                  % (name, period, duration, speed, ",".join(contacts), len(xml)))

# Idle: the source idle is one pose; hold it (two keys) so the loop is static.
arm.animation_data.action = find_action("B_Sneak_Idle_Loop")
scene.frame_set(1)
T = sample_frame()
xml = build("Bigfoot_CrouchIdle", [T, T], [0.0, 1.0], True, 0)
with open(os.path.join(OUT, "Bigfoot_CrouchIdle.rbxmx"), "w", encoding="utf-8") as fh:
    fh.write(xml)
hips = arm.matrix_world @ arm.pose.bones["Hips"].head
head = arm.matrix_world @ arm.pose.bones["Head"].tail
report.append("idle hips=%.3fm head top=%.3fm (studs now: %.2f / %.2f)"
              % (hips.z, head.z, hips.z * CURRENT_SCALE, head.z * CURRENT_SCALE))
print("SNK " + "\nSNK ".join(report))
