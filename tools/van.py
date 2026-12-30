"""Models the work van (Dad's, and the ones in traffic) and writes godot/assets/cars/van.glb: a high-roof panel van with
real edges in place of a baked picture. Every part is a plain material, so it stays sharp at any distance.
Run: /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python tools/van.py -- [preview.png]
Nose down -X like the sedan, 5.6 m long, wheels on z = 0."""
import bpy, bmesh, math, sys
from pathlib import Path
from mathutils import Vector

bpy.ops.wm.read_factory_settings(use_empty=True)
OUT = Path(__file__).resolve().parent.parent / 'godot/assets/cars/van.glb'

def mat(name, col, rough, metal=0.0, coat=0.0, emit=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True; b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*col, 1); b.inputs['Roughness'].default_value = rough; b.inputs['Metallic'].default_value = metal; b.inputs['Coat Weight'].default_value = coat
    if emit: b.inputs['Emission Color'].default_value = (*col, 1); b.inputs['Emission Strength'].default_value = emit
    return m
PAINT = mat('paint', (.80, .81, .80), .30, 0, 0); TRIM = mat('trim', (.022, .023, .025), .62); GLASS = mat('glass', (.012, .016, .02), .06, .3); SEAM = mat('seam', (.16, .165, .17), .7)
RUBBER = mat('rubber', (.018, .018, .019), .85); STEEL = mat('steel', (.42, .43, .45), .38, .85); LENS = mat('lens', (.86, .88, .9), .08, .1); RED = mat('red', (.45, .012, .015), .22); AMBER = mat('amber', (.85, .28, .02), .25); PLATE = mat('plate', (.75, .78, .82), .5); DARK = mat('dark', (.006, .006, .007), .95)

L, W = 5.6, 2.02
def half(z):  # the sides lean in above the belt line, and tuck in at the sill
    return W / 2 - (0.0 if z < 1.25 else 0.115 * ((z - 1.25) / 1.3) ** 1.4) - (0.03 if z < 0.45 else 0.0)

def smooth(o, bevel=0.0, seg=3, ang=35):
    if bevel:
        m = o.modifiers.new('b', 'BEVEL'); m.width = bevel; m.segments = seg; m.limit_method = 'ANGLE'; m.angle_limit = math.radians(ang); m.harden_normals = True
    for p in o.data.polygons: p.use_smooth = True
    return o

def solid(name, verts, faces, m):
    me = bpy.data.meshes.new(name); me.from_pydata(verts, [], faces); me.materials.append(m); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    b = bmesh.new(); b.from_mesh(me); bmesh.ops.recalc_face_normals(b, faces=b.faces); b.to_mesh(me); b.free(); return o

def box(name, c, s, m, bevel=0.0, seg=2, rot=None):
    x, y, z = [v / 2 for v in s]; v = [Vector(p) for p in [(-x, -y, -z), (x, -y, -z), (x, y, -z), (-x, y, -z), (-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z)]]
    if rot: v = [p.copy() for p in v]; [p.rotate(rot) for p in v]
    return smooth(solid(name, [tuple(p + Vector(c)) for p in v], [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], m), bevel, seg)

# the side view, nose at -x: bumper, short bonnet, raked windscreen, high roof, straight tail
SIDE = [(-2.72, .34), (-2.78, .62), (-2.74, .92), (-2.58, 1.10), (-2.02, 1.30), (-1.92, 1.36), (-1.10, 2.34), (-.86, 2.48), (-.45, 2.56), (.4, 2.60), (2.2, 2.60), (2.62, 2.54), (2.74, 2.30), (2.80, 1.2), (2.80, .34)]
def nose(x):  # seen from above the front corners round off
    return 1.0 if x > -2.0 else 1.0 - 0.16 * ((-2.0 - x) / .78) ** 2.2
# cross-section columns so the sides can lean: five heights joined across the width
def shell():
    n = len(SIDE); cols = [-1, -.72, .72, 1]; v = []
    for u in cols:
        for x, z in SIDE: v.append((x + (0.10 * (abs(u) - .72) / .28 if x < -2.5 else 0), u * half(z) * nose(x), z - (0.035 if abs(u) == 1 and z > 2.2 else 0)))
    f = []
    for c in range(3):
        for i in range(n): j = (i + 1) % n; f.append((c * n + i, c * n + j, (c + 1) * n + j, (c + 1) * n + i))
    f += [tuple(range(n)), tuple(range(3 * n, 4 * n))[::-1]]
    return solid('body', v, f, PAINT)
body = shell()
# cut the side faces into strips so they follow the lean, then the wheel arches out of them
b = bmesh.new(); b.from_mesh(body.data)
for z in [.45, .8, 1.25, 1.5, 1.75, 2.0, 2.25]: bmesh.ops.bisect_plane(b, geom=b.verts[:] + b.edges[:] + b.faces[:], plane_co=(0, 0, z), plane_no=(0, 0, 1))
for x in [-2.6, -2.45, -2.3, -2.15, -2.0]: bmesh.ops.bisect_plane(b, geom=b.verts[:] + b.edges[:] + b.faces[:], plane_co=(x, 0, 0), plane_no=(1, 0, 0))  # flat strips round the nose, or the whole side sags
for v in b.verts:
    if abs(v.co.y) > W / 2 * .74 * nose(v.co.x) or abs(v.co.y) > .74 * half(v.co.z) * nose(v.co.x): v.co.y = math.copysign(half(v.co.z) * nose(v.co.x), v.co.y)
bmesh.ops.dissolve_degenerate(b, dist=1e-4, edges=b.edges); b.to_mesh(body.data); b.free()
AX = (-1.78, 1.72); R = .345
for x in AX:
    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=R + .085, depth=.42, location=(x, 0, R + .02), rotation=(math.pi / 2, 0, 0)); c = bpy.context.object
    for s in (-1, 1):
        d = c.copy(); d.data = c.data.copy(); bpy.context.collection.objects.link(d); d.location.y = s * .92
        m = body.modifiers.new('arch', 'BOOLEAN'); m.object = d; m.operation = 'DIFFERENCE'; m.solver = 'EXACT'; bpy.context.view_layer.objects.active = body; bpy.ops.object.modifier_apply(modifier='arch'); bpy.data.objects.remove(d)
    bpy.data.objects.remove(c)
smooth(body, .045, 4, 28)

def on_side(name, pts, m, out=.004, thick=.012, both=True, bevel=0.0):  # a flat piece following the leaning side: pts are (x, z)
    r = []
    for s in ((-1, 1) if both else (1,)):
        o = [(x, s * (half(z) * nose(x) + out), z) for x, z in pts]; i = [(x, s * (half(z) * nose(x) + out - thick - .03), z) for x, z in pts]; n = len(pts)
        r.append(smooth(solid(name, o + i, [tuple(range(n)), tuple(range(n, 2 * n))[::-1]] + [(k, (k + 1) % n, n + (k + 1) % n, n + k) for k in range(n)], m), bevel, 2))
    return r
def rounded(pts, r=.06, seg=4):
    out = []; n = len(pts)
    for i in range(n):
        p, a, c = Vector(pts[i]), Vector(pts[i - 1]), Vector(pts[(i + 1) % n]); d0 = (a - p).normalized() * min(r, (a - p).length / 2.2); d1 = (c - p).normalized() * min(r, (c - p).length / 2.2)
        for k in range(seg + 1): t = k / seg; q = (p + d0) * (1 - t) ** 2 + p * 2 * t * (1 - t) + (p + d1) * t * t; out.append((q.x, q.y))
    return out
door = [(-1.80, 1.36), (-1.02, 2.24), (-.40, 2.30), (-.40, 1.36)]
on_side('window_rubber', rounded([(-1.86, 1.32), (-1.05, 2.29), (-.36, 2.35), (-.36, 1.32)], .08), TRIM, .013)
on_side('window', rounded(door, .07), GLASS, .018)
on_side('pillar', [(-1.36, 1.33), (-1.33, 1.33), (-1.33, 1.92), (-1.36, 1.89)], TRIM, .022)
def seam(p, q, w=.009):
    d = (Vector(q) - Vector(p)).normalized(); n = Vector((-d.y, d.x)) * w / 2; p, q = Vector(p), Vector(q); k = 10  # in short pieces, so it follows the lean
    for i in range(k): a, c = p.lerp(q, i / k), p.lerp(q, (i + 1) / k); on_side('seam', [tuple(a + n), tuple(c + n), tuple(c - n), tuple(a - n)], SEAM, .006, .002)
for p, q in [((-.33, .42), (-.33, 2.40)), ((-1.30, .86), (-1.30, 1.31)), ((-1.98, 1.32), (-1.36, .98)), ((-.27, .46), (-.27, 2.36)), ((1.02, .46), (1.02, 2.36)), ((-.27, 2.36), (1.02, 2.36)), ((-1.30, .46), (-.33, .46)), ((-.27, .46), (1.02, .46))]: seam(p, q)
on_side('rail', rounded([(1.05, 1.13), (2.62, 1.13), (2.62, 1.17), (1.05, 1.17)], .015), TRIM, .006)      # the sliding door's track
on_side('sill', rounded([(-1.28, .36), (1.22, .36), (1.22, .60), (-1.28, .60)], .05), TRIM, .018, bevel=.01)  # rub strip along the bottom
on_side('sill2', rounded([(2.20, .36), (2.78, .36), (2.78, .60), (2.20, .60)], .05), TRIM, .018, bevel=.01)
for x in (-.55, -.10): on_side('handle', rounded([(x - .09, 1.12), (x + .09, 1.12), (x + .09, 1.18), (x - .09, 1.18)], .02), TRIM, .03, bevel=.008)
on_side('repeater', rounded([(-2.10, .98), (-1.99, .98), (-1.99, 1.02), (-2.10, 1.02)], .015), AMBER, .008)

def front(z, y=0.0):  # where the nose's skin is at this height
    for (x0, z0), (x1, z1) in zip(SIDE, SIDE[1:]):
        if z0 <= z <= z1: return x0 + (x1 - x0) * (z - z0) / (z1 - z0) + max(0, .10 * (abs(y) / (W / 2) - .72) / .28)
    raise ValueError(z)
def slope(name, x0, z0, x1, z1, w0, w1, m, out, bevel=0.0, r=.07):
    n = Vector((-(z1 - z0), 0, (x1 - x0))).normalized(); n = n if n.x < 0 else -n; p = rounded([(-w0, 0), (w0, 0), (w1, 1), (-w1, 1)], r); a, c = Vector((x0, 0, z0)), Vector((x1, 0, z1))
    pts = [a.lerp(c, t) + Vector((0, y, 0)) + n * out for y, t in p]; k = len(pts); q = [v - n * .03 for v in pts]
    return smooth(solid(name, [tuple(v) for v in pts + q], [tuple(range(k)), tuple(range(k, 2 * k))[::-1]] + [(i, (i + 1) % k, k + (i + 1) % k, k + i) for i in range(k)], m), bevel)
slope('screen_rubber', -1.955, 1.335, -1.07, 2.375, .93, .80, TRIM, .004); slope('screen', -1.915, 1.375, -1.105, 2.335, .89, .765, GLASS, .010)
for y in (-.45, .32): box('wiper', (-1.83, y, 1.50), (.03, .52, .02), TRIM, rot=None)
slope('grille', front(.64), .64, front(.915), .915, .60, .58, TRIM, .016, .01, .05)
for i in range(4): box('slat', (front(.69 + i * .06) - .020, 0, .69 + i * .06), (.018, 1.08, .014), STEEL if i == 3 else DARK, .004)
box('bumper', (-2.70, 0, .47), (.26, 1.72, .30), TRIM, .07, 4); box('bumper_lip', (-2.80, 0, .40), (.12, 1.1, .08), DARK, .02)
for s in (-1, 1):
    box('bumper_end', (-2.42, s * .86, .47), (.42, .20, .30), TRIM, .06, 3)
    # a dark housing wrapping the corner, the clear lamp inside it
    for name, m, out, g in [('lamp_house', DARK, .012, 0.0), ('lamp', LENS, .024, .028)]:
        side = lambda x, z: (x, half(z) * nose(x) + out, z); face = lambda y, z: (front(z, y) - out, y, z)
        ring = [face(.64 + g, .78 + g), face(.84, .78 + g), side(-2.50, .82 + g), side(-2.22 - g, .99), side(-2.16 - g * 1.5, 1.10 - g), side(-2.44, 1.09 - g), face(.86, 1.085 - g), face(.68 + g, 1.03 - g)]
        c = tuple(sum(v[i] for v in ring) / 8 + (-.03 if i == 0 else .05 if i == 1 else 0) for i in range(3)); v = [(x, s * y, z) for x, y, z in ring + [c]] + [(x + .10, s * (y - .10), z) for x, y, z in ring]
        smooth(solid(name, v, [(i, (i + 1) % 8, 8) for i in range(8)] + [(i, (i + 1) % 8, 9 + (i + 1) % 8, 9 + i) for i in range(8)] + [tuple(range(9, 17))], m))
    box('fog', (-2.815, s * .66, .47), (.05, .16, .09), LENS, .02)
    box('mirror_arm', (-1.72, s * 1.05, 1.43), (.07, .16, .05), TRIM, .015); box('mirror', (-1.74, s * 1.17, 1.60), (.13, .19, .40), TRIM, .045, 4); box('mirror_glass', (-1.672, s * 1.17, 1.60), (.012, .15, .34), STEEL, .004)
    box('tail', (2.80, s * (half(1.35) - .085), 1.30), (.05, .13, .66), RED, .02, 3); box('tail_amber', (2.812, s * (half(1.35) - .085), 1.56), (.05, .11, .12), AMBER, .015); box('tail_white', (2.812, s * (half(1.35) - .085), 1.40), (.05, .11, .10), LENS, .015)
    box('hinge', (2.80, s * (half(1.9) - .05), 1.95), (.04, .06, .09), TRIM, .01)
    box('rear_window', (2.785, s * .43, 1.92), (.06, .62, .52), GLASS, .05, 4)
box('rear_bumper', (2.80, 0, .44), (.20, 1.90, .20), TRIM, .05, 3); box('rear_seam', (2.803, 0, 1.45), (.012, .012, 1.9), SEAM); box('plate', (2.83, -.32, .92), (.02, .32, .16), PLATE, .006); box('front_plate', (-2.845, 0, .50), (.02, .32, .16), PLATE, .006); box('rear_handle', (2.82, -.10, 1.18), (.05, .16, .05), TRIM, .012)
box('floor', (0, 0, .42), (5.1, 1.6, .22), DARK); box('inside', (0, 0, .75), (4.3, 1.56, .55), DARK)
for i in range(5): box('roof_rib', (-.1 + i * .55, 0, 2.602), (.05, 1.25, .018), PAINT, .008)

def lathe(name, prof, m, at, s, seg=36):  # prof: (radius, out)
    v = []; f = []; n = len(prof)
    for i in range(seg):
        a = i / seg * math.tau; v += [(at[0] + r * math.cos(a), at[1] + s * d, at[2] + r * math.sin(a)) for r, d in prof]
    for i in range(seg):
        for k in range(n - 1): j = (i + 1) % seg; f.append((i * n + k, i * n + k + 1, j * n + k + 1, j * n + k))
    return smooth(solid(name, v, f, m), 0)
for x in AX:
    for s in (-1, 1):
        at = (x, s * .80, R)
        lathe('tyre', [(.205, .16), (.225, .185), (.30, .19), (.335, .175), (.345, .15), (.345, -.03), (.33, -.05), (.20, -.05)], RUBBER, at, s)
        lathe('rim', [(.0, .125), (.045, .125), (.06, .105), (.105, .10), (.14, .125), (.175, .115), (.198, .15), (.212, .172), (.206, .10)], STEEL, at, s)
        for k in range(8): a = k / 8 * math.tau; bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=.017, depth=.012, location=(x + .155 * math.cos(a), s * .921, R + .155 * math.sin(a)), rotation=(math.pi / 2, 0, 0)); bpy.context.object.data.materials.append(DARK)
        for k in range(5): a = k / 5 * math.tau; bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=.011, depth=.03, location=(x + .075 * math.cos(a), s * .905, R + .075 * math.sin(a)), rotation=(math.pi / 2, 0, 0)); bpy.context.object.data.materials.append(STEEL)

for o in list(bpy.data.objects):
    if o.type != 'MESH': continue
    bpy.context.view_layer.objects.active = o
    for m in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=m.name)
bpy.ops.object.select_all(action='SELECT'); bpy.context.view_layer.objects.active = body; bpy.ops.object.join(); body = bpy.context.object; body.name = 'van'
tris = sum(len(p.vertices) - 2 for p in body.data.polygons); zs = [v.co.z for v in body.data.vertices]; xs = [v.co.x for v in body.data.vertices]
print('VAN tris', tris, 'length', round(max(xs) - min(xs), 2), 'ground', round(min(zs), 3)); assert tris < 40000 and abs(min(zs)) < .02 and 5.4 < max(xs) - min(xs) < 5.9
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format='GLB', use_selection=True, export_apply=True, export_yup=True)

if '--' in sys.argv and len(sys.argv) > sys.argv.index('--') + 1:  # a look at it
    sc = bpy.context.scene; w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (.55, .65, .8, 1); w.node_tree.nodes['Background'].inputs[1].default_value = .8
    bpy.ops.mesh.primitive_plane_add(size=40); bpy.context.object.data.materials.append(mat('road', (.08, .08, .085), .8))
    su = bpy.data.lights.new('s', 'SUN'); su.energy = 3; su.angle = .02; so = bpy.data.objects.new('s', su); so.rotation_euler = (.7, -.5, .3); sc.collection.objects.link(so)
    ca = bpy.data.cameras.new('c'); ca.lens = 45; co = bpy.data.objects.new('c', ca); sc.collection.objects.link(co); sc.camera = co
    sc.render.resolution_x = 1280; sc.render.resolution_y = 720; sc.render.engine = 'CYCLES'; sc.cycles.samples = 24; sc.cycles.use_denoising = False
    for i, p in enumerate([(-6.6, -5.2, 1.9), (6.4, -5.6, 2.3)]):
        co.location = p; co.rotation_euler = (Vector((0, 0, 1.15)) - Vector(p)).to_track_quat('-Z', 'Y').to_euler(); sc.render.filepath = sys.argv[-1].replace('.png', f'{i}.png'); bpy.ops.render.render(write_still=True)
