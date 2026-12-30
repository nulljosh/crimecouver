"""Cuts real windows into car bodies that came as a solid shell with black paint where the glass should be, and puts a
cabin behind them: a dark liner, a floor, seats, a dash and a wheel. Reads the shipped .glb and writes it back with
three new materials: glass (see-through), cabin, seat. Run it once per car: it stops if the car already has a cabin.
Run: blender -b --factory-startup --python tools/glass.py -- [preview_dir] [sedan truck van]"""
import bpy, bmesh, math, sys
from mathutils import Vector, Matrix
from mathutils.geometry import convex_hull_2d
A = sys.argv[sys.argv.index('--') + 1:]; OUT = A[0]; WHICH = A[1:] or ['sedan', 'truck', 'van']
PATH = {'sedan': 'godot/assets/sedan.glb', 'truck': 'godot/assets/cars/truck.glb', 'van': 'godot/assets/cars/van.glb'}
# outlines on the sedan, read off its own painted windows: side (x, z) and end-on (y, z), in the model's units
px = lambda pts, cx: [((x - cx) * .00315, (147.7 - y) * .00315) for x, y in pts]
SIDE = [px([(236, 112), (286, 71), (341, 64.5), (341, 108.5)], 316.5), px([(363, 64.5), (404, 67), (436, 75), (440, 105.5), (363, 108)], 316.5), px([(446, 78), (470, 91), (478, 100), (474, 104), (446, 105.5)], 316.5)]
FRONT = px([(860, 107), (1040, 107), (1022, 69), (878, 69)], 950); REAR = px([(1503, 95), (1667, 95), (1652, 65), (1518, 65)], 1585)

def mat(name, col, rough=.8, alpha=1.0, metal=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True; b = m.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value = (*col, 1); b.inputs['Roughness'].default_value = rough; b.inputs['Metallic'].default_value = metal; b.inputs['Alpha'].default_value = alpha
    if alpha < 1: m.surface_render_method = 'BLENDED'
    m.use_backface_culling = alpha == 1; return m

def inside(p, poly):
    s = [(b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0]) for a, b in zip(poly, poly[1:] + poly[:1])]; return all(v >= -1e-6 for v in s) or all(v <= 1e-6 for v in s)

def window(bm, axis, poly, near, facing, become, only=None, drop=False):
    """axis 1: seen from the side, poly is (x, z). axis 0: seen end-on, poly is (y, z). near(co) keeps to this side of the
    car, facing(n) to the outer skin. The faces inside turn to glass, or go if there is glass over them already."""
    u = 0 if axis == 1 else 1; lo = [min(p[i] for p in poly) - .02 for i in (0, 1)]; hi = [max(p[i] for p in poly) + .02 for i in (0, 1)]
    def picked():
        out = []
        for f in bm.faces:
            if only is not None and f.material_index not in only: continue
            if not facing(f.normal): continue
            c = f.calc_center_median()
            if near(c) and all(max(v.co[i] for v in f.verts) > l and min(v.co[i] for v in f.verts) < h for i, l, h in ((u, lo[0], hi[0]), (2, lo[1], hi[1]))): out.append(f)
        return out
    for a, b in zip(poly, poly[1:] + poly[:1]):
        fs = picked(); geom = fs + list({e for f in fs for e in f.edges}) + list({v for f in fs for v in f.verts}); no = Vector((0, 0, 0)); no[u] = b[1] - a[1]; no[2] = -(b[0] - a[0]); co = Vector((0, 0, 0)); co[u] = a[0]; co[2] = a[1]
        if no.length > 1e-6: bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=co, plane_no=no.normalized())
    hit = [f for f in picked() if inside((f.calc_center_median()[u], f.calc_center_median()[2]), poly)]
    if drop: bmesh.ops.delete(bm, geom=hit, context='FACES')
    else:
        for f in hit: f.material_index = become
    return len(hit)

def block(bm, c, size, mi, tilt=0.0):
    r = bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation(c) @ Matrix.Rotation(tilt, 4, 'Y') @ Matrix.Diagonal((*size, 1)))
    vs = r['verts']; fs = {f for v in vs for f in v.link_faces}; e = {x for f in fs for x in f.edges}; b = bmesh.ops.bevel(bm, geom=list(e), offset=min(size) * .28, segments=2, affect='EDGES', profile=.6)
    for f in {f for v in vs if v.is_valid for f in v.link_faces} | set(b['faces']) | {f for f in fs if f.is_valid}: f.material_index = mi

for name in WHICH:
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=PATH[name])
    o = [x for x in bpy.data.objects if x.type == 'MESH'][0]; me = o.data; bpy.context.view_layer.objects.active = o; o.select_set(True)
    names = [m.name for m in me.materials]; assert 'cabin' not in names, name + ' already has a cabin'
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True) if o.parent is None else None
    W = o.matrix_world.copy(); bm = bmesh.new(); bm.from_mesh(me); bm.transform(W); bm.normal_update(); before = len(bm.faces)
    G = len(names); C, S = G + 1, G + 2; me.materials.append(mat('glass_clear', (.03, .045, .05), .06, .34)); me.materials.append(mat('cabin', (.035, .036, .04), .9)); me.materials.append(mat('seat', (.075, .07, .068), .85))
    got = []
    if name == 'sedan':
        k = 1.0
        for s in (-1, 1):
            for p in SIDE: got.append(window(bm, 1, p, lambda c: c.y * s > .12 and abs(c.y) < .345, lambda n: n.y * s > .25, G))
        got.append(window(bm, 0, FRONT, lambda c: -.62 < c.x < .02 and c.z > .10, lambda n: n.x < -.15, G)); got.append(window(bm, 0, REAR, lambda c: .30 < c.x < .85 and c.z > .13, lambda n: n.x > .12, G))
        room = (-.42, .66, .10, .31); floor = -.12; seats = (-.02, .36); wheel = (-.25, -.13, .115); half = .27
    else:
        # these have panes already, over a solid shell: take the shell away behind each cab pane
        g = names.index('glass'); seen = set(); panes = []
        for f in bm.faces:
            if f.material_index != g or f in seen: continue
            todo = [f]; seen.add(f); comp = []; side = abs(f.normal.y) > abs(f.normal.x)   # side panes weld to the windshield: keep them apart
            while todo:
                q = todo.pop(); comp.append(q)
                for e in q.edges:
                    for r in e.link_faces:
                        if r.material_index == g and r not in seen and (abs(r.normal.y) > abs(r.normal.x)) == side: seen.add(r); todo.append(r)
            panes.append(comp)
        cab = 1.05 if name == 'truck' else -.55   # nothing behind here opens: the canopy and the load bay
        for comp in panes:
            c = sum((f.calc_center_median() for f in comp), Vector()) / len(comp); n = sum((f.normal * f.calc_area() for f in comp), Vector()); vs = {v for f in comp for v in f.verts}
            if c.x > cab: continue
            ax = 1 if abs(n.y) > abs(n.x) else 0; u = 0 if ax else 1; pts = [Vector((v.co[u], v.co[2])) for v in vs]
            if max(p.x for p in pts) - min(p.x for p in pts) < .15: continue
            hull = [pts[i] for i in convex_hull_2d(pts)]; mid = sum(hull, Vector((0, 0))) / len(hull); hull = [tuple(mid + (p - mid) * .94) for p in hull]
            step = max(1, len(hull) // 14); hull = hull[::step]; s = 1 if n.y > 0 else -1
            only = [i for i, m in enumerate(names) if m != 'glass']
            if ax: got.append(window(bm, 1, hull, lambda q: q.y * s > .35, lambda m: abs(m.y) > .2, G, only, True))
            else:
                x0 = c.x; got.append(window(bm, 0, hull, lambda q: abs(q.x - x0) < 1.0, lambda m: abs(m.x) > .15, G, only, True))
            for f in comp:
                if f.is_valid: f.material_index = G
        k = 2.9
        if name == 'truck': room = (-1.55, 1.02, 1.05, 1.9); floor = .72; seats = (-.62, .32); wheel = (-1.12, -.42, 1.28); half = 1.0
        else: room = (-2.0, -.5, 1.15, 2.5); floor = .85; seats = (-1.05,); wheel = (-1.62, -.45, 1.45); half = 1.05
    # the liner: the cabin's own skin again, turned inwards and a finger's width in
    x0, x1, belt, roof = room; bm.normal_update()
    src = [f for f in bm.faces if f.material_index < G and x0 - .12 * k < f.calc_center_median().x < x1 + .1 * k and f.calc_center_median().z > belt - .14 * k and abs(f.calc_center_median().y) < half * 1.25]
    d = bmesh.ops.duplicate(bm, geom=src); nf = [f for f in d['geom'] if isinstance(f, bmesh.types.BMFace)]; nv = [v for v in d['geom'] if isinstance(v, bmesh.types.BMVert)]
    mid = Vector(((x0 + x1) / 2, 0, belt))
    push = {v: v.normal.copy() for v in nv}
    for v in nv: v.co -= push[v] * .008 * k
    bmesh.ops.reverse_faces(bm, faces=nf)
    for f in nf: f.material_index = C
    lx = x1 - x0; block(bm, Vector(((x0 + x1) / 2, 0, floor - .02 * k)), (lx * .98, half * 1.9, .03 * k), C)
    for x in (x0, x1): block(bm, Vector((x, 0, (floor + belt) / 2)), (.03 * k, half * 1.85, belt - floor), C)   # firewall, parcel shelf
    block(bm, Vector((x0 + .07 * k, 0, belt - .015 * k)), (.13 * k, half * 1.75, .06 * k), C)   # the dash
    for x in seats:
        for y in (-half * .52, half * .52):
            block(bm, Vector((x, y, floor + .07 * k)), (.17 * k, .17 * k, .055 * k), S); block(bm, Vector((x + .095 * k, y, floor + .185 * k)), (.05 * k, .165 * k, .23 * k), S, .2); block(bm, Vector((x + .125 * k, y, floor + .325 * k)), (.035 * k, .09 * k, .055 * k), S)
    n = 20; R, r = .062 * k, .007 * k; M = Matrix.Translation(Vector(wheel)) @ Matrix.Rotation(-1.05, 4, 'Y'); ring = [[bm.verts.new(M @ Vector(((R + r * math.cos(b * math.tau / 6)) * math.cos(a * math.tau / n), (R + r * math.cos(b * math.tau / 6)) * math.sin(a * math.tau / n), r * math.sin(b * math.tau / 6)))) for b in range(6)] for a in range(n)]
    for a in range(n):
        for b in range(6): bm.faces.new((ring[a][b], ring[(a + 1) % n][b], ring[(a + 1) % n][(b + 1) % 6], ring[a][(b + 1) % 6])).material_index = S
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3]); bm.transform(W.inverted()); bm.to_mesh(me); bm.free()
    print('GLASS', name, before, '->', len(me.polygons), 'faces, windows', got)
    for x in bpy.data.objects: x.select_set(x == o or x.type == 'EMPTY')
    bpy.ops.export_scene.gltf(filepath=f'{OUT}/{name}.glb', export_format='GLB', export_image_format='AUTO', export_yup=True, export_apply=False)
    # a look at it, through real glass
    sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.samples = 12; w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (.62, .72, .85, 1); w.node_tree.nodes['Background'].inputs[1].default_value = 1.5
    sc.render.resolution_x, sc.render.resolution_y = 640, 400; L = max(o.dimensions); c = bpy.data.cameras.new('c'); c.lens = 60; cam = bpy.data.objects.new('c', c); sc.collection.objects.link(cam); sc.camera = cam; z = (belt + floor) / 2
    for i, v in enumerate([(-1.7, -1.35, .75), (.1, -2.1, .35), (1.8, 1.2, .8)]):
        cam.location = Vector((0, 0, z)) + Vector(v) * L; cam.rotation_euler = (Vector((0, 0, z)) - cam.location).to_track_quat('-Z', 'Y').to_euler(); sc.render.filepath = f'{OUT}/{name}{i}.png'; bpy.ops.render.render(write_still=True)
