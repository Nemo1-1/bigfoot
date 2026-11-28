# Bigfoot locomotion -> .rbxmx files for upload (Open Cloud, asset type Animation).
# Python port of locomotion_gen.luau (same math), runs in Blender's Python:
#   blender --background --factory-startup --python locomotion_export.py
# Input: skeleton.json (bone rest CFrames exported from ServerStorage.Characters.Bigfoot).
# Output: export/<Name>.rbxmx
import json
import math
import os

from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "export")


class CF:
    __slots__ = ("R", "p")

    def __init__(self, R=None, p=None):
        self.R = R if R is not None else Matrix.Identity(3)
        self.p = p if p is not None else Vector((0.0, 0.0, 0.0))

    def __mul__(self, o):
        if isinstance(o, CF):
            return CF(self.R @ o.R, self.R @ o.p + self.p)
        return self.R @ o + self.p

    def inv(self):
        Rt = self.R.transposed()
        return CF(Rt, -(Rt @ self.p))

    def rot(self):
        return CF(self.R.copy(), Vector((0.0, 0.0, 0.0)))


def V(x, y, z):
    return Vector((float(x), float(y), float(z)))


def angles(rx, ry, rz):
    cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
    Rx = Matrix(((1, 0, 0), (0, cx, -sx), (0, sx, cx)))
    Ry = Matrix(((cy, 0, sy), (0, 1, 0), (-sy, 0, cy)))
    Rz = Matrix(((cz, -sz, 0), (sz, cz, 0), (0, 0, 1)))
    return CF(Rx @ Ry @ Rz)


def translate(v):
    return CF(None, v.copy())


def from_matrix(vx, vy, vz):
    return CF(Matrix((vx, vy, vz)).transposed())


def rotY(a):
    return angles(0, a, 0)


def lerp(a, b, t):
    return a + (b - a) * t


r = math.radians
TAU = math.pi * 2
XAXIS = V(1, 0, 0)


def ss(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3 - 2 * t)


def basis(d, n):
    nn = (n - d * n.dot(d)).normalized()
    return from_matrix(nn, d, nn.cross(d))


# ---------- skeleton ----------
data = json.load(open(os.path.join(HERE, "skeleton.json")))
ROOT_NAME = data["root"]
SCALE = data["scale"]
HIP = data["hip"]
parent_of, local_cf = {}, {}
for b in data["bones"]:
    parent_of[b["n"]] = b["p"]
    c = b["c"]
    local_cf[b["n"]] = CF(Matrix(((c[3], c[4], c[5]), (c[6], c[7], c[8]), (c[9], c[10], c[11]))), V(c[0], c[1], c[2]))
rel = {ROOT_NAME: CF()}


def rel_of(n):
    if n not in rel:
        rel[n] = rel_of(parent_of[n]) * local_cf[n]
    return rel[n]


rest, pos = {}, {}
for n in local_cf:
    w = rel_of(n)
    rest[n] = w.rot()
    pos[n] = w.p.copy()


def to_local(n, R):
    W = rest[n]
    return W.inv() * R * W


HEEL = V(0, -0.95, 0.35)
legs = {}
for side in ("Right", "Left"):
    H, K, A, T = pos[side + "UpLeg"], pos[side + "Leg"], pos[side + "Foot"], pos[side + "Toe"]
    toe = (T - A) + V(0, -0.25, 0)
    legs[side] = dict(
        H=H, A=A, L1=(K - H).length, L2=(A - K).length,
        B1=basis((K - H).normalized(), XAXIS), B2=basis((A - K).normalized(), XAXIS),
        toe=toe, ground=A.y + min(HEEL.y, toe.y), outX=1 if side == "Right" else -1,
    )
hips_pivot = pos["Hips"]
stats = {"maxReach": 0.0}


def foot_pose(L, P, yaw, pitch, pivot=None, lift=0.0):
    Ry = rotY(yaw)
    R = Ry * angles(pitch, 0, 0)
    h, t = R * HEEL, R * L["toe"]
    y = L["ground"] - min(h.y, t.y) + lift
    xz = P.copy()
    if pivot == "heel":
        d = (Ry * HEEL) - h
        xz = P + V(d.x, 0, d.z)
    elif pivot == "toe":
        d = (Ry * L["toe"]) - t
        xz = P + V(d.x, 0, d.z)
    return V(xz.x, y, xz.z), R


def solve_leg(T, side, L, Rh, root_off, ankle, foot_r, yaw_local):
    Hp = root_off + hips_pivot + (Rh * (L["H"] - hips_pivot))
    v = ankle - Hp
    L1, L2 = L["L1"], L["L2"]
    stats["maxReach"] = max(stats["maxReach"], v.length / (L1 + L2))
    d = min(max(v.length, abs(L1 - L2) + 1e-3), (L1 + L2) * 0.999)
    u = v.normalized()
    pole = rotY(yaw_local) * V(0, 0, -1)
    pd = (pole - u * pole.dot(u)).normalized()
    along = (L1 ** 2 - L2 ** 2 + d ** 2) / (2 * d)
    hh = math.sqrt(max(L1 ** 2 - along ** 2, 0.0))
    K = Hp + u * along + pd * hh
    A2 = Hp + u * d
    n = u.cross(pd).normalized()
    R1 = basis((K - Hp).normalized(), n) * L["B1"].inv()
    R2 = basis((A2 - K).normalized(), n) * L["B2"].inv()
    T[side + "UpLeg"] = Rh.inv() * R1
    T[side + "Leg"] = R1.inv() * R2
    T[side + "Foot"] = R2.inv() * foot_r


def arms(T, sw, swl, jl, amp):
    T["RightShoulder"] = angles(0, r(4 * sw * amp / 16), r(-1.5 * jl))
    T["LeftShoulder"] = angles(0, r(4 * sw * amp / 16), r(1.5 * jl))
    T["RightArm"] = angles(r(6 + amp * sw), 0, 0) * angles(0, 0, r(-24))
    T["LeftArm"] = angles(r(6 - amp * sw), 0, 0) * angles(0, 0, r(24))
    T["RightForeArm"] = angles(r(38 + amp * 0.6 * swl + 6 * jl), 0, 0)
    T["LeftForeArm"] = angles(r(38 - amp * 0.6 * swl + 6 * jl), 0, 0)
    T["RightHand"] = angles(r(amp * 0.5 * swl), 0, 0)
    T["LeftHand"] = angles(r(-amp * 0.5 * swl), 0, 0)


def jolt(u, lag):
    x = (u - lag) % 0.5
    return math.exp(-(((x - 0.06) / 0.05) ** 2))


def gait(direction, S, D, LIFT, BOB, SPREAD):
    f, sd = -direction.z, direction.x
    cP, cPiv, pP, pPiv = 0.0, None, 0.0, None
    if f > 0.3:
        cP, cPiv, pP, pPiv = r(12 * f), "heel", r(-32 * f), "toe"
    elif f < -0.3:
        cP, cPiv, pP, pPiv = r(10 * f), "toe", r(-24 * f), "heel"
    flat = V(direction.x, 0, direction.z)

    def sample(u):
        T = {}
        c = math.cos(TAU * u)
        dy = -0.3 - BOB * (0.5 + 0.5 * math.cos(TAU * 2 * (u - 0.1)))
        root_off = V(0.05 * math.sin(TAU * u), dy, 0)
        T["Root"] = translate(root_off)
        Rh = angles(0, r(4 * c * f), 0) * angles(0, 0, r(2.5 * math.sin(TAU * u)))
        T["Hips"] = Rh
        for side, L in legs.items():
            lu = u if side == "Right" else (u + 0.5) % 1
            A0 = V(L["A"].x + L["outX"] * SPREAD, 0, L["A"].z)
            if lu < D:
                s = lu / D
                P = A0 + flat * (S / 2) * (1 - 2 * s)
                p, piv = 0.0, None
                if s < 0.12 and cP != 0:
                    p, piv = cP * (1 - s / 0.12), cPiv
                elif s > 0.75 and pP != 0:
                    p, piv = pP * ((s - 0.75) / 0.25) ** 1.3, pPiv
                ankle, foot_r = foot_pose(L, P, 0, p, piv)
            else:
                s = (lu - D) / (1 - D)
                e = ss(s)
                a0, _ = foot_pose(L, A0 - flat * (S / 2), 0, pP, pPiv)
                a1, _ = foot_pose(L, A0 + flat * (S / 2), 0, cP, cPiv)
                p = pP + (cP - pP) * e - r(10) * math.sin(math.pi * s) * max(f, 0)
                _, foot_r = foot_pose(L, A0, 0, p, None)
                ankle = lerp(a0, a1, e) + V(0, LIFT * math.sin(math.pi * s ** 0.8), 0)
            solve_leg(T, side, L, Rh, root_off, ankle, foot_r, 0)
        j, jl = jolt(u, 0), jolt(u, 0.05)
        T["Spine"] = Rh.inv() * angles(r(-8 * max(f, 0.4) - 2.5 * j), r(-2 * c * f), r(-3 * sd))
        T["Spine1"] = angles(r(-3), r(-1.5 * c * f), 0)
        T["Spine2"] = angles(r(-2 - 1.5 * jl), r(-1.5 * c * f), 0)
        T["Neck"] = angles(r(12 + 1.5 * j), r(5 * c * f), 0)
        T["Head"] = angles(r(1 - 3 * jl), 0, r(2 * sd))
        sgn = 1 if f >= -0.3 else -1
        arms(T, -math.cos(TAU * (u - 0.06)) * sgn, -math.cos(TAU * (u - 0.14)) * sgn, jl, 16 * abs(f) + 5 * abs(sd))
        return T

    return sample


def idle(u):
    T = {}
    b = math.sin(TAU * u)
    root_off = V(0.05 * math.sin(TAU * u + 1), -0.3 - 0.05 * b, 0)
    T["Root"] = translate(root_off)
    Rh = angles(0, 0, r(1.2 * math.sin(TAU * u + 1)))
    T["Hips"] = Rh
    for side, L in legs.items():
        ankle, R = foot_pose(L, V(L["A"].x, 0, L["A"].z), 0, 0, None)
        solve_leg(T, side, L, Rh, root_off, ankle, R, 0)
    T["Spine"] = Rh.inv() * angles(r(-8), 0, 0)
    T["Spine1"] = angles(r(-3 + 0.8 * b), 0, 0)
    T["Spine2"] = angles(r(-2 + 1.6 * b), 0, 0)
    T["Neck"] = angles(r(12 - 1.2 * b), r(3 * math.sin(TAU * u * 2 + 0.4)), 0)
    T["Head"] = angles(r(1), r(2 * math.sin(TAU * u * 2 + 0.9)), 0)
    arms(T, 0.12 * math.sin(TAU * u + 0.5), 0.12 * math.sin(TAU * u + 1.0), 0, 16)
    T["RightShoulder"] = T["RightShoulder"] * angles(0, 0, r(1.5 * b))
    T["LeftShoulder"] = T["LeftShoulder"] * angles(0, 0, r(-1.5 * b))
    return T


TURN_TIME = 1.0


def turn(sign):
    def sample(u):
        t = u * TURN_TIME
        T = {}
        theta = sign * r(90) * ss(t / TURN_TIME)
        lead = "Left" if sign > 0 else "Right"
        st, yl = {}, {}
        for side in legs:
            w0, w1 = (0.05, 0.5) if side == lead else (0.47, 0.93)
            s = min(max((t / TURN_TIME - w0) / (w1 - w0), 0.0), 1.0)
            st[side] = s
            yl[side] = sign * r(90) * ss(s) - theta
        bump = sum(math.sin(math.pi * s) for s in st.values())
        root_off = V(0, -0.3 - 0.25 * bump, 0)
        T["Root"] = translate(root_off)
        Rh = angles(0, (yl["Right"] + yl["Left"]) * 0.5, 0)
        T["Hips"] = Rh
        for side, L in legs.items():
            s, y = st[side], yl[side]
            P = rotY(y) * V(L["A"].x, 0, L["A"].z + 0.6 * math.sin(math.pi * s))
            ankle, R = foot_pose(L, P, y, 0, None, 1.0 * math.sin(math.pi * s))
            solve_leg(T, side, L, Rh, root_off, ankle, R, y)
        k = math.sin(math.pi * min(max(t / TURN_TIME, 0.0), 1.0))
        T["Spine"] = Rh.inv() * angles(r(-8), sign * r(8) * k, 0)
        T["Spine1"] = angles(r(-3), sign * r(4) * k, 0)
        T["Spine2"] = angles(r(-2), sign * r(4) * k, 0)
        T["Neck"] = angles(r(12), sign * r(6) * k, 0)
        T["Head"] = angles(r(1), sign * r(6) * k, 0)
        arms(T, 0.3 * k * sign, 0.3 * k * sign, 0, 16)
        return T

    return sample


# ---------- rbxmx writer ----------
_ref = [0]


def ref():
    _ref[0] += 1
    return "RBX%d" % _ref[0]


def fmt(x):
    return repr(float(x))


def cframe_xml(cf):
    R = cf.R
    vals = [cf.p.x, cf.p.y, cf.p.z, R[0][0], R[0][1], R[0][2], R[1][0], R[1][1], R[1][2], R[2][0], R[2][1], R[2][2]]
    tags = ["X", "Y", "Z", "R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22"]
    return "".join("<%s>%s</%s>" % (t, fmt(v), t) for t, v in zip(tags, vals))


def build(name, sampler, duration, samples, loop, priority):
    animated = sampler(0)
    need = set()
    for n in animated:
        b = n
        while b in parent_of:
            need.add(b)
            b = parent_of[b]
    children = {}
    for b in need:
        children.setdefault(parent_of[b], []).append(b)
    for k in children:
        children[k].sort()
    out = []
    out.append('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
               'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
               'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">')
    out.append('<Item class="KeyframeSequence" referent="%s"><Properties>' % ref())
    out.append('<string name="Name">%s</string><bool name="Loop">%s</bool>' % (name, "true" if loop else "false"))
    out.append('<token name="Priority">%d</token><float name="AuthoredHipHeight">%s</float></Properties>' % (priority, fmt(HIP)))

    def pose(nm, cf, weight, T):
        out.append('<Item class="Pose" referent="%s"><Properties><string name="Name">%s</string>' % (ref(), nm))
        out.append('<CoordinateFrame name="CFrame">%s</CoordinateFrame>' % cframe_xml(cf))
        out.append('<float name="Weight">%s</float><token name="EasingStyle">0</token>'
                   '<token name="EasingDirection">0</token></Properties>' % fmt(weight))
        for ch in children.get(nm, []):
            c = to_local(ch, T[ch]) if ch in T else CF()
            c = CF(c.R, c.p / SCALE)  # Animator multiplies pose offsets by Model:GetScale()
            pose(ch, c, 1, T)
        out.append("</Item>")

    for i in range(samples + 1):
        u = (i % samples) / samples if loop else i / samples
        T = sampler(u)
        out.append('<Item class="Keyframe" referent="%s"><Properties><string name="Name">Keyframe</string>'
                   '<float name="Time">%s</float></Properties>' % (ref(), fmt(duration * i / samples)))
        pose(ROOT_NAME, CF(), 0, T)
        out.append("</Item>")
    out.append("</Item></roblox>")
    return "".join(out)


CYCLE = 1.0
specs = [
    ("Bigfoot_WalkForward", gait(V(0, 0, -1), 5.2, 0.55, 2.0, 0.5, 0), CYCLE, 40, True, 1),
    ("Bigfoot_WalkBackward", gait(V(0, 0, 1), 3.4, 0.58, 1.5, 0.35, 0), CYCLE, 40, True, 1),
    ("Bigfoot_WalkRight", gait(V(1, 0, 0), 2.0, 0.5, 1.3, 0.3, 0.35), CYCLE, 40, True, 1),
    ("Bigfoot_WalkLeft", gait(V(-1, 0, 0), 2.0, 0.5, 1.3, 0.3, 0.35), CYCLE, 40, True, 1),
    ("Bigfoot_Idle", idle, 3.0, 60, True, 0),
    ("Bigfoot_TurnLeft", turn(1), TURN_TIME, 30, False, 2),
    ("Bigfoot_TurnRight", turn(-1), TURN_TIME, 30, False, 2),
]
os.makedirs(OUT, exist_ok=True)
report = []
for name, sampler, dur, n, loop, prio in specs:
    stats["maxReach"] = 0.0
    xml = build(name, sampler, dur, n, loop, prio)
    with open(os.path.join(OUT, name + ".rbxmx"), "w", encoding="utf-8") as fh:
        fh.write(xml)
    report.append("%s reach=%.3f bytes=%d" % (name, stats["maxReach"], len(xml)))

# Cross-check against Studio: pose of RightUpLeg in WalkForward at u = 5/40.
chk = to_local("RightUpLeg", gait(V(0, 0, -1), 5.2, 0.55, 2.0, 0.5, 0)(5 / 40)["RightUpLeg"])
report.append("CHECK RightUpLeg@5 R00=%.5f R01=%.5f R12=%.5f" % (chk.R[0][0], chk.R[0][1], chk.R[1][2]))
print("RESULT " + " | ".join(report))
