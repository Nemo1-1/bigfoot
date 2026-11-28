# Faceted pine generator for Blender (run inside Blender).
# 1 Blender unit = 1 Roblox stud.
#
#   ns = {}; exec(open(r"<path>/pine_gen.py", encoding="utf-8").read(), ns)
#   ns["build"](name="Pine_Faceted", seed=23)
#
# Every tree is fully determined by its seed, so variations are just other seeds/params.
import bpy, bmesh, math, random
from mathutils import Vector

Z = Vector((0, 0, 1))
X = Vector((1, 0, 0))

# sRGB albedo. Keep it mid-dark, not black: the gloom comes from the night lighting and fog in game.
# (The first version used ~0.05-0.15 for needles and rendered almost black in Roblox.)
BARK = (0.48, 0.43, 0.38)
BARK_RIB = (0.60, 0.54, 0.48)
BARK_GROOVE = (0.25, 0.22, 0.20)
MOSS = (0.33, 0.46, 0.20)
MOSS_DARK = (0.20, 0.29, 0.13)
DRY = (0.52, 0.50, 0.46)
DRY_TIP = (0.66, 0.64, 0.60)
NEEDLE_DEEP = (0.07, 0.16, 0.16)
NEEDLE_BASE = (0.10, 0.24, 0.23)
NEEDLE_TIP = (0.30, 0.52, 0.46)
NEEDLE_OLIVE = (0.27, 0.42, 0.27)


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def mul(a, k):
    return tuple(max(0.0, min(1.0, x * k)) for x in a)


def angdiff(a, b):
    return (a - b + math.pi) % math.tau - math.pi


def frame(T):
    ref = X if abs(T.dot(Z)) > 0.95 else Z
    side = ref.cross(T).normalized()
    up = T.cross(side).normalized()
    return side, up


class Builder:
    def __init__(self, rnd):
        self.bm = bmesh.new()
        self.vcol = []
        self.rnd = rnd

    def V(self, p, c):
        v = self.bm.verts.new(p)
        self.vcol.append(c)
        return v

    def jit(self, c, k=0.08):
        return tuple(max(0.0, min(1.0, x * self.rnd.uniform(1 - k, 1 + k))) for x in c)

    def loft(self, rings, tip=None):
        # Each ring must be ordered counter-clockwise around the path tangent -> outward normals.
        for a, b in zip(rings, rings[1:]):
            n = len(a)
            for i in range(n):
                j = (i + 1) % n
                self.bm.faces.new((a[i], a[j], b[j], b[i]))
        if tip is not None:
            a = rings[-1]
            n = len(a)
            for i in range(n):
                self.bm.faces.new((a[i], a[(i + 1) % n], tip))

    def tube(self, pts, radii, sides, c0, c1):
        rings = []
        for s in range(len(pts) - 1):
            T = (pts[s + 1] - pts[max(s - 1, 0)]).normalized()
            side, up = frame(T)
            ring = []
            for k in range(sides):
                a = k * math.tau / sides + math.pi / sides
                p = pts[s] + side * math.cos(a) * radii[s] + up * math.sin(a) * radii[s]
                ring.append(self.V(p, mix(c0, c1, s / len(pts))))
            rings.append(ring)
        self.loft(rings, self.V(pts[-1], c1))

    def needle_tone(self):
        r = self.rnd
        base = mix(NEEDLE_BASE, NEEDLE_OLIVE, r.uniform(0, 0.35))
        tip = mix(NEEDLE_TIP, NEEDLE_OLIVE, r.uniform(0, 0.4))
        k = r.uniform(0.85, 1.15)
        return mul(base, k), mul(tip, k)

    def lap(self, origin, D, L, W, rise, droop, curl, roll, stations, inner=0.0):
        """Drooping saw-toothed bough: triangular section (ridge on top, edges hanging down)."""
        r = self.rnd
        cb, ct = self.needle_tone()
        sdir = D.cross(Z).normalized() if abs(D.dot(Z)) < 0.95 else X
        pts, widths = [], []
        for s in range(stations):
            t = s / (stations - 1)
            pts.append(origin + D * (L * t) + Z * (L * (rise * t - droop * t * t)) + sdir * (L * curl * t * t))
            env = (0.25 + 0.75 * math.sin(math.pi * min(t * 1.08, 1.0)) ** 0.6) * (1 - t ** 4)
            notch = r.uniform(0.4, 0.62) if s % 2 == 1 else r.uniform(0.9, 1.1)
            widths.append(W * env * notch)
        rings = []
        for s in range(stations - 1):
            t = s / (stations - 1)
            T = (pts[s + 1] - pts[max(s - 1, 0)]).normalized()
            side, up = frame(T)
            side, up = side * math.cos(roll) + up * math.sin(roll), up * math.cos(roll) - side * math.sin(roll)
            e = widths[s]
            th = 0.22 * e + 0.08
            c = mix(mix(NEEDLE_DEEP, cb, 0.4 + 0.6 * inner), ct, t ** 0.75)
            rings.append([
                self.V(pts[s] + side * e - up * e * 0.42, mul(c, 0.85)),
                self.V(pts[s] + up * th, mul(c, 1.2)),
                self.V(pts[s] - side * e - up * e * 0.42, mul(c, 0.85)),
            ])
        self.loft(rings, self.V(pts[-1], mul(ct, 1.08)))

    def pad(self, center, R, n, flat, droop, tilt):
        """Faceted needle clump: jagged star ring, raised top, slightly hanging edges. No spheres."""
        r = self.rnd
        cb, ct = self.needle_tone()
        u = (Z + Vector((r.uniform(-1, 1), r.uniform(-1, 1), 0)) * tilt).normalized()
        a = (X - u * u.dot(X)).normalized()
        b = u.cross(a)
        ring = []
        off = r.uniform(0, math.tau)
        for k in range(n):
            ang = off + (k + r.uniform(-0.25, 0.25)) * math.tau / n
            rad = R * (r.uniform(0.9, 1.15) if k % 2 == 0 else r.uniform(0.5, 0.72))
            p = center + a * math.cos(ang) * rad + b * math.sin(ang) * rad - u * droop * rad
            ring.append(self.V(p, mul(mix(cb, ct, 0.55 + 0.45 * rad / R), 0.9)))
        top = self.V(center + u * flat * R, mul(ct, 1.15))
        bot = self.V(center - u * flat * R * 0.3, mul(NEEDLE_DEEP, 1.1))
        for k in range(n):
            j = (k + 1) % n
            self.bm.faces.new((ring[k], ring[j], top))
            self.bm.faces.new((ring[j], ring[k], bot))


def build(name="Pine_Faceted", seed=23, height=60.0, branches=34, branch_scale=1.15, fillers=20,
          pads_per_branch=(1, 2, 2, 3), pad_scale=1.25, gap_keep=0.35, collection="Collection",
          size_bias=0.06, size_spread=0.12, lean_amount=0.5):
    rnd = random.Random(seed)
    B = Builder(rnd)
    hk = height / 60.0
    wind = rnd.uniform(0, math.tau)
    moss_dir = rnd.uniform(0, math.tau)

    # roots first: they drive the asymmetric flare of the trunk base
    roots = []
    n_roots = rnd.choice((6, 7))
    base_ang = rnd.uniform(0, math.tau)
    for i in range(n_roots):
        big = rnd.random()
        roots.append(dict(ang=base_ang + i * math.tau / n_roots + rnd.uniform(-0.45, 0.45),
                          reach=3.6 + big * 4.6, w=0.85 + big * 1.15, h0=2.2 + big * 2.4,
                          bend=rnd.uniform(-0.5, 0.5)))

    ribs = 10
    heights = [h * hk for h in (-0.8, 0.0, 0.6, 1.4, 2.5, 4.0, 6.0, 9.0, 13.0, 18.0, 24.0, 30.0, 36.0, 42.0, 48.0, 53.0, 57.0)]
    rib_jit = [rnd.uniform(-0.15, 0.15) for _ in range(ribs * 2)]
    groove_depth = [rnd.uniform(0.06, 0.16) for _ in range(ribs)]
    lean = Vector((math.cos(wind), math.sin(wind), 0)) * lean_amount * hk
    kink_h = rnd.uniform(30, 40) * hk
    top_h = 61.0 * hk

    def trunk_r(h):
        hh = max(h, 0.0)
        return max(0.22, 2.0 * (1 - (hh / top_h) ** 1.15) + 0.7 * math.exp(-hh / 1.9))

    def flare(h, a):
        s = sum(r["w"] * 0.9 * math.exp(-(angdiff(a, r["ang"]) / 0.42) ** 2) for r in roots)
        return s * math.exp(-max(h, 0.0) / 2.2)

    def trunk_center(h):
        hh = max(h, 0.0)
        t = hh / (60.0 * hk)
        off = lean * (t ** 1.6) + Vector((0.22 * math.sin(hh * 0.09 + 0.3), 0.18 * math.sin(hh * 0.065 + 1.0), 0))
        if hh > kink_h:
            off += Vector((math.cos(wind + 1.9), math.sin(wind + 1.9), 0)) * (hh - kink_h) * 0.012
        return Vector((off.x, off.y, h))

    # ---- trunk: ribbed, twisted, leaning, flared at the roots ----
    rings = []
    for h in heights:
        r0 = trunk_r(h)
        c = trunk_center(h)
        tw = h * 0.013
        ring = []
        for k in range(ribs * 2):
            a = (k + rib_jit[k]) * math.pi / ribs + tw
            groove = k % 2 == 1
            rr = r0 + flare(h, a)
            rr = rr * (1 - groove_depth[k // 2]) if groove else rr * 1.03
            p = c + Vector((math.cos(a) * rr, math.sin(a) * rr, 0))
            col = B.jit(BARK_GROOVE, 0.15) if groove else mix(BARK, BARK_RIB, rnd.uniform(0.1, 1.0))
            side = math.cos(a - moss_dir)
            moss = 0.8 - h * 0.13 if h < 3.5 else 0.0
            if side > 0.2:
                moss = max(moss, (side - 0.2) / 0.8 * (1 - h / (rnd.uniform(18, 28) * hk)))
            if moss > 0:
                col = mix(col, MOSS_DARK if groove else MOSS, moss * rnd.uniform(0.7, 1.0))
            ring.append(B.V(p, col))
        rings.append(ring)
    B.loft(rings, B.V(trunk_center(top_h - 1.4), BARK))

    # ---- roots: angular wedges, each different ----
    for rd in roots:
        st = 6
        pts, widths = [], []
        for s in range(st):
            t = s / (st - 1)
            a = rd["ang"] + rd["bend"] * t * t
            D = Vector((math.cos(a), math.sin(a), 0))
            d = 1.2 + (rd["reach"] - 1.2) * t
            # the end dives into the ground instead of ending in a thin spike
            z = rd["h0"] * (1 - t) ** 2.1 - 0.15 * t - 1.1 * t ** 6
            pts.append(trunk_center(0) + D * d + Vector((0, 0, z)))
            widths.append(rd["w"] * (1 - 0.6 * t) * rnd.uniform(0.9, 1.1))
        rr = []
        for s in range(st - 1):
            T = (pts[s + 1] - pts[max(s - 1, 0)]).normalized()
            side, up = frame(T)
            w = widths[s]
            ring = []
            for sx, sy in ((1.0, 0.25), (0.15, 1.0), (-1.0, 0.35), (-0.8, -0.9), (0.85, -0.9)):
                q = pts[s] + side * (sx * w * 0.55) + up * (sy * w * 0.45) - up * w * 0.25
                col = mix(MOSS, MOSS_DARK, 0.65) if sy < 0 else mix(MOSS, BARK, 0.15 + 0.6 * s / st + rnd.uniform(-0.1, 0.1))
                ring.append(B.V(q, col))
            rr.append(ring)
        B.loft(rr, B.V(pts[-1], mix(MOSS, BARK, 0.6)))

    # ---- dry hanging branches on the bare lower trunk + one broken stub ----
    for h0 in sorted(rnd.sample([11, 13.5, 16, 18.5, 21, 23.5, 26], 4)):
        h0 *= hk
        ang = rnd.uniform(0, math.tau)
        D = Vector((math.cos(ang), math.sin(ang), 0))
        base = trunk_center(h0) + D * (trunk_r(h0) * 0.6)
        L = rnd.uniform(2.2, 4.2)
        hang = rnd.uniform(2.0, 4.5)
        sd = D.cross(Z) * rnd.uniform(-0.5, 0.5)
        prof = [(0, 0, 0), (0.4, 0.1, 0.02), (0.72, -0.25, 0.1), (0.92, -0.6, 0.25), (1.0, -1.0, 0.35)]
        pts = [base + D * (L * d) + sd * (L * s) + Vector((0, 0, hang * z)) for d, z, s in prof]
        B.tube(pts, [0.24, 0.18, 0.12, 0.07, 0.02], 4, DRY, DRY_TIP)
        for k in rnd.sample((1, 2, 3), rnd.choice((1, 2))):
            sd2 = D.cross(Z) * rnd.choice((-1, 1))
            p = pts[k]
            l2 = rnd.uniform(0.7, 1.4)
            B.tube([p, p + sd2 * 0.6 * l2 + D * 0.3 * l2 + Vector((0, 0, -0.4 * l2)),
                    p + sd2 * 1.0 * l2 + D * 0.4 * l2 + Vector((0, 0, -1.3 * l2))], [0.08, 0.05, 0.01], 4, DRY, DRY_TIP)
    ang = rnd.uniform(0, math.tau)
    D = Vector((math.cos(ang), math.sin(ang), 0.15)).normalized()
    b = trunk_center(8.5 * hk) + Vector((D.x, D.y, 0)) * trunk_r(8.5 * hk) * 0.7
    B.tube([b, b + D * 0.6, b + D * 1.0], [0.3, 0.26, 0.12], 5, DRY, BARK)

    # ---- crown: real limbs at random heights/azimuths, each carrying a lap and clumps ----
    lo, hi = 26.0 * hk, 56.5 * hk
    hs = sorted(rnd.uniform(lo, hi) for _ in range(branches))
    gap = rnd.uniform(0, math.tau)
    for h in hs:
        f = (h - lo) / (hi - lo)
        while True:
            ang = rnd.uniform(0, math.tau)
            if abs(angdiff(ang, gap)) > 0.7 or rnd.random() < gap_keep:
                break
        # Chaos in shape, not in size: only a slight wind bias and a narrow length spread,
        # so no side of the crown ends up with giant foliage.
        windk = 1.0 + size_bias * math.cos(angdiff(ang, wind))
        Lb = (9.5 * (1 - f) ** 0.75 + 2.0) * windk * rnd.uniform(1 - size_spread, 1 + size_spread) * branch_scale
        D = Vector((math.cos(ang), math.sin(ang), rnd.uniform(0.05, 0.4))).normalized()
        start = trunk_center(h) + Vector((D.x, D.y, 0)) * trunk_r(h) * 0.5
        sd = Vector((D.x, D.y, 0)).cross(Z).normalized() * rnd.uniform(-0.25, 0.25)
        limb = Lb * rnd.uniform(0.45, 0.65)
        p1 = start + (D + sd) * limb * 0.5 + Z * limb * 0.06
        p2 = start + (D + sd * 1.6) * limb + Z * (-limb * rnd.uniform(0.0, 0.18))
        B.tube([start, p1, p2], [0.32 * (1.1 - 0.5 * f), 0.2, 0.09], 4, BARK, mix(BARK, DRY, 0.4))
        Dh = (p2 - p1).normalized()
        B.lap(p1 + (p2 - p1) * 0.3, Vector((Dh.x, Dh.y, Dh.z * 0.3)).normalized(), Lb * rnd.uniform(0.7, 0.95),
              Lb * rnd.uniform(0.3, 0.48), rnd.uniform(0.0, 0.2), rnd.uniform(0.25, 0.65) * (1.2 - f * 0.6),
              rnd.uniform(-0.25, 0.25), rnd.uniform(-0.35, 0.35), rnd.choice((5, 7, 7, 9)), inner=0.3)
        for _ in range(rnd.choice(pads_per_branch)):
            t = rnd.uniform(0.25, 1.0)
            pc = start + (p2 - start) * t + Z * rnd.uniform(0.2, 0.9) + sd * rnd.uniform(-2, 2)
            B.pad(pc, min(3.2, (Lb * rnd.uniform(0.18, 0.24) + 0.6) * pad_scale), rnd.choice((6, 7, 8)),
                  rnd.uniform(0.28, 0.45), rnd.uniform(0.15, 0.4), rnd.uniform(0.1, 0.35))

    # clumps hugging the trunk so the crown reads as one dark mass from below
    for _ in range(fillers):
        h = rnd.uniform(29 * hk, 57 * hk)
        f = (h - lo) / (hi - lo)
        ang = rnd.uniform(0, math.tau)
        d = trunk_r(h) + rnd.uniform(0.6, 2.6) * (1.2 - f)
        pc = trunk_center(h) + Vector((math.cos(ang), math.sin(ang), 0)) * d
        B.pad(pc, rnd.uniform(1.4, 2.6) * (1.2 - 0.5 * f) * pad_scale, rnd.choice((6, 7)),
              rnd.uniform(0.3, 0.5), rnd.uniform(0.2, 0.4), 0.2)

    # top: leader + uneven short laps
    B.lap(trunk_center(56.5 * hk), Vector((rnd.uniform(-0.15, 0.15), rnd.uniform(-0.15, 0.15), 1)).normalized(),
          rnd.uniform(5.5, 7.0) * hk, 1.3, 0, 0, 0, 0, 7)
    for _ in range(rnd.choice((3, 4))):
        ang = rnd.uniform(0, math.tau)
        B.lap(trunk_center(rnd.uniform(54.5, 58.5) * hk),
              Vector((math.cos(ang), math.sin(ang), rnd.uniform(0.3, 0.7))).normalized(),
              rnd.uniform(1.8, 3.2), rnd.uniform(0.7, 1.1), 0.2, 0.25, rnd.uniform(-0.2, 0.2), 0, 5)

    # ---- mesh + vertex colors ----
    old = bpy.data.objects.get(name)
    if old:
        old_me = old.data
        bpy.data.objects.remove(old, do_unlink=True)
        if old_me.users == 0:
            bpy.data.meshes.remove(old_me)
    B.bm.verts.index_update()
    me = bpy.data.meshes.new(name)
    B.bm.to_mesh(me)
    B.bm.free()
    attr = me.color_attributes.new("Col", 'BYTE_COLOR', 'CORNER')
    for li, loop in enumerate(me.loops):
        c = B.vcol[loop.vertex_index]
        attr.data[li].color_srgb = (c[0], c[1], c[2], 1.0)
    me.color_attributes.active_color = attr
    for p in me.polygons:
        p.use_smooth = False
    obj = bpy.data.objects.new(name, me)
    bpy.data.collections[collection].objects.link(obj)
    mat = bpy.data.materials.get("PineVC")
    if mat:
        me.materials.append(mat)
    me.calc_loop_triangles()
    return {"name": name, "tris": len(me.loop_triangles), "dims": [round(d, 1) for d in obj.dimensions], "seed": seed}
