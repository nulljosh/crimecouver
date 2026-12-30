"""Models the family's own cars and writes godot/assets/cars/golf.glb (Joshua: a black 2015 hatchback wagon) and
lightning.glb (Ben: a red electric crew-cab pickup). No makers' badges. Borrows the van script's tools.
Run: blender -b --factory-startup --python tools/rides.py -- [preview_prefix]
Nose down -X like the sedan, wheels on z = 0."""
import ast, sys
from pathlib import Path
HERE = Path(__file__).resolve().parent
from mathutils import Euler
_src = (HERE / 'van.py').read_text()
_keep = [n for n in ast.parse(_src).body if isinstance(n, (ast.Import, ast.ImportFrom, ast.FunctionDef)) or (isinstance(n, ast.Assign) and 'mat(' in ast.get_source_segment(_src, n) and getattr(n.targets[0], 'id', '') != 'm')]
exec(compile(ast.Module(_keep, []), 'van.py', 'exec'))

def fresh(colour, rough, metal=0.0):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for n in _keep:  # the materials, made again in the clean file
        if isinstance(n, ast.Assign): exec(compile(ast.Module([n], []), 'van.py', 'exec'), globals())
    b = PAINT.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value = (*colour, 1)
    b.inputs['Roughness'].default_value = rough; b.inputs['Metallic'].default_value = metal; b.inputs['Coat Weight'].default_value = .6

def body_shell(strips, noses, axles, R, track, arch_depth):
    body = shell()
    b = bmesh.new(); b.from_mesh(body.data)
    for z in strips: bmesh.ops.bisect_plane(b, geom=b.verts[:] + b.edges[:] + b.faces[:], plane_co=(0, 0, z), plane_no=(0, 0, 1))
    for x in noses: bmesh.ops.bisect_plane(b, geom=b.verts[:] + b.edges[:] + b.faces[:], plane_co=(x, 0, 0), plane_no=(1, 0, 0))
    for v in b.verts:
        if abs(v.co.y) > .74 * half(v.co.z) * nose(v.co.x): v.co.y = math.copysign(half(v.co.z) * nose(v.co.x), v.co.y)
    bmesh.ops.dissolve_degenerate(b, dist=1e-4, edges=b.edges); b.to_mesh(body.data); b.free()
    for x in axles:
        bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=R + .07, depth=arch_depth, location=(x, 0, R + .01), rotation=(math.pi / 2, 0, 0)); c = bpy.context.object
        for s in (-1, 1):
            d = c.copy(); d.data = c.data.copy(); bpy.context.collection.objects.link(d); d.location.y = s * (track + .06)
            m = body.modifiers.new('arch', 'BOOLEAN'); m.object = d; m.operation = 'DIFFERENCE'; m.solver = 'EXACT'
            bpy.context.view_layer.objects.active = body; bpy.ops.object.modifier_apply(modifier='arch'); bpy.data.objects.remove(d)
        bpy.data.objects.remove(c)
    smooth(body, .05, 4, 28)
    return body

def wheel(x, s, R, track, spokes):
    at = (x, s * track, R); K = R / .40
    ring = lambda n, prof, m: lathe(n, [(r * K, w) for r, w in prof], m, at, s)
    ring('tyre', [(.27, .12), (.30, .15), (.35, .16), (.39, .145), (.40, .11), (.40, -.06), (.385, -.085), (.26, -.085)], RUBBER)
    ring('rim', [(.0, .11), (.06, .11), (.09, .08), (.23, .075), (.26, .11), (.28, .135), (.272, .08)], STEEL)
    for k in range(spokes):  # the dark gaps between the spokes
        a = k / spokes * math.tau
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=.052 * K, depth=.02, location=(x + .165 * K * math.cos(a), s * (track + .082), R + .165 * K * math.sin(a)), rotation=(math.pi / 2, 0, 0))
        bpy.context.object.data.materials.append(DARK)

def finish(name, lo, hi):
    for o in list(bpy.data.objects):
        if o.type != 'MESH': continue
        bpy.context.view_layer.objects.active = o
        for mod in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.ops.object.select_all(action='SELECT'); bpy.context.view_layer.objects.active = bpy.data.objects['body']; bpy.ops.object.join(); o = bpy.context.object; o.name = name
    xs = [v.co.x for v in o.data.vertices]; zs = [v.co.z for v in o.data.vertices]; tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    print(name.upper(), 'tris', tris, 'length', round(max(xs) - min(xs), 2), 'ground', round(min(zs), 3)); assert tris < 40000 and abs(min(zs)) < .02 and lo < max(xs) - min(xs) < hi
    bpy.ops.export_scene.gltf(filepath=str(HERE.parent / f'godot/assets/cars/{name}.glb'), export_format='GLB', use_selection=True, export_apply=True, export_yup=True)
    if '--' in sys.argv and len(sys.argv) > sys.argv.index('--') + 1:  # a quick look from the front quarter and the side
        sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.samples = 16; w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (.6, .7, .85, 1); w.node_tree.nodes['Background'].inputs[1].default_value = 1.6
        for m in bpy.data.materials:
            if m.use_nodes: m.diffuse_color = m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value
        sc.render.resolution_x = 640; sc.render.resolution_y = 360
        ca = bpy.data.cameras.new('c'); ca.lens = 55; co = bpy.data.objects.new('c', ca); sc.collection.objects.link(co); sc.camera = co
        for i, p in enumerate([(-7.0, -5.6, 2.3), (0.0, -10.5, 1.2), (7.0, -5.6, 2.3)]):
            co.location = p; co.rotation_euler = (Vector((0, 0, .8)) - Vector(p)).to_track_quat('-Z', 'Y').to_euler(); sc.render.filepath = f'{sys.argv[-1]}_{name}{i}.png'; bpy.ops.render.render(write_still=True)

def cut(o, tool, keep=False):
    m = o.modifiers.new('cut', 'BOOLEAN'); m.object = tool; m.operation = 'DIFFERENCE'; m.solver = 'EXACT'
    bpy.context.view_layer.objects.active = o
    for mod in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=mod.name)
    if not keep: bpy.data.objects.remove(tool)

def prism(pts, y0, y1):  # an (x, z) outline pushed from y0 to y1, facing outwards
    n = len(pts); o = solid('tool', [(x, y0, z) for x, z in pts] + [(x, y1, z) for x, z in pts], [tuple(range(n)), tuple(range(n, 2 * n))[::-1]] + [(k, n + k, n + (k + 1) % n, (k + 1) % n) for k in range(n)], DARK)
    b = bmesh.new(); b.from_mesh(o.data); bmesh.ops.recalc_face_normals(b, faces=b.faces); b.to_mesh(o.data); b.free(); return o

def cabin(screen, panes, rear, room, seats, floor):
    """Hollows the cabin and opens the windows, so you see seats, a dash and a wheel through real glass."""
    body = bpy.data.objects['body']; n = len(room); inner = lambda z: half(z) - .07
    o = solid('tool', [(x, s * inner(z), z) for s in (-1, 1) for x, z in room], [tuple(range(n)), tuple(range(n, 2 * n))[::-1]] + [(k, n + k, n + (k + 1) % n, (k + 1) % n) for k in range(n)], DARK)
    b = bmesh.new(); b.from_mesh(o.data); bmesh.ops.recalc_face_normals(b, faces=b.faces); b.to_mesh(o.data); b.free(); cut(body, o)
    frames = [o for o in bpy.data.objects if o.name.startswith(('rubber', 'screen_rubber'))]
    for p in panes:
        for s in (-1, 1):
            t = prism(rounded(p, .06), s * .35, s * 1.4)
            for o in [body] + frames: cut(o, t, True)
            bpy.data.objects.remove(t)
    x0, z0, x1, z1, w0, w1 = screen; d = Vector((-(z1 - z0), 0, x1 - x0)).normalized() * .16
    v = [Vector((x, y, z)) + d * k for k in (1, -1) for x, y, z in [(x0, -w0, z0), (x0, w0, z0), (x1, w1, z1), (x1, -w1, z1)]]
    t = solid('tool', [tuple(q) for q in v], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], DARK)
    b = bmesh.new(); b.from_mesh(t.data); bmesh.ops.recalc_face_normals(b, faces=b.faces); b.to_mesh(t.data); b.free()
    for o in [body] + frames: cut(o, t, True)
    bpy.data.objects.remove(t)
    for x, z, w, h, tilt in rear: cut(body, box('tool', (x, 0, z), (.34, w - .06, h - .06), DARK, rot=Euler((0, tilt, 0))))
    for x in seats:
        for y in (-.40, .40):
            box('seat', (x, y, floor + .16), (.50, .50, .16), TRIM, .05, 3); box('seat_back', (x + .27, y, floor + .48), (.14, .48, .62), TRIM, .05, 3, rot=Euler((0, .22, 0))); box('head', (x + .36, y, floor + .86), (.09, .26, .16), TRIM, .04, 3)
    box('dash', (screen[0] + .30, 0, screen[1] - .07), (.36, 1.35, .16), DARK, .05, 3)
    ring = lathe('wheel', [(.165, -.012), (.185, 0), (.165, .012), (.150, 0), (.165, -.012)], TRIM, (0, 0, 0), 1); ring.rotation_euler = (0, 0, -math.pi / 2 + .001); ring.location = (seats[0] - .38, -.40, screen[1] - .02)
    b = GLASS.node_tree.nodes['Principled BSDF']; b.inputs['Alpha'].default_value = .30; GLASS.surface_render_method = 'BLENDED'

def windows(screen, panes, rear):
    for i, p in enumerate(panes):
        cx = sum(q[0] for q in p) / len(p); cz = sum(q[1] for q in p) / len(p)
        on_side(f'rubber{i}', rounded([(cx + (x - cx) * 1.06, cz + (z - cz) * 1.10) for x, z in p], .07), TRIM, .004)
        on_side(f'glass{i}', rounded(p, .06), GLASS, .012)
    x0, z0, x1, z1, w0, w1 = screen
    slope('screen_rubber', x0 - .035, z0 - .035, x1 + .035, z1 + .035, w0 + .04, w1 + .04, TRIM, .006); slope('screen', x0, z0, x1, z1, w0, w1, GLASS, .012)
    for x, z, w, h, tilt in rear: box('rear_glass', (x, 0, z), (.035, w, h), GLASS, .015, 3, rot=Euler((0, tilt, 0)))

# ---- Joshua's: a long black hatchback wagon ----
fresh((.006, .006, .007), .22, .5)
W = 1.80
def half(z): return W / 2 - (0.0 if z < .95 else 0.17 * ((z - .95) / .55) ** 1.25) - (0.025 if z < .40 else 0.0)
def nose(x): return 1.0 if x > -1.55 else 1.0 - 0.15 * ((-1.55 - x) / .75) ** 2.2
SIDE = [(-2.22, .24), (-2.29, .50), (-2.26, .72), (-2.12, .84), (-1.20, 1.00), (-.40, 1.42), (-.10, 1.49), (.75, 1.49), (1.55, 1.43), (1.93, 1.33), (2.22, .98), (2.27, .70), (2.24, .28)]
AX = (-1.38, 1.25); R = .32
body_shell([.42, .62, .82, 1.0, 1.15, 1.3], [-2.2, -2.05, -1.9, -1.72, -1.55], AX, R, .77, .40)
windows((-1.11, 1.05, -.45, 1.39, .76, .62),
        [[(-.86, 1.05), (-.38, 1.37), (.06, 1.39), (.06, 1.02)], [(.14, 1.02), (.14, 1.39), (.82, 1.38), (.86, 1.03)], [(.95, 1.04), (.93, 1.37), (1.55, 1.32), (1.78, 1.10)]],
        [(2.07, 1.19, 1.18, .34, -.70)])
cabin((-1.11, 1.05, -.45, 1.39, .76, .62),
      [[(-.86, 1.05), (-.38, 1.37), (.06, 1.39), (.06, 1.02)], [(.14, 1.02), (.14, 1.39), (.82, 1.38), (.86, 1.03)], [(.95, 1.04), (.93, 1.37), (1.55, 1.32), (1.78, 1.10)]],
      [(2.07, 1.19, 1.18, .34, -.70)], [(-1.00, .50), (-1.00, .98), (-.36, 1.36), (-.10, 1.43), (.75, 1.43), (1.52, 1.37), (1.86, 1.28), (2.02, 1.02), (2.02, .80), (.82, .80), (.74, .50)], (-.28, .62), .46)
for p, q in [((-.98, .40), (-.98, 1.01)), ((.10, .40), (.10, 1.00)), ((.90, .62), (.90, 1.00)), ((-.98, .40), (.90, .40))]: seam(p, q)
for x in (-.22, .66): on_side('handle', rounded([(x - .08, .88), (x + .08, .88), (x + .08, .925), (x - .08, .925)], .02), PAINT, .025, bevel=.008)
on_side('sill', rounded([(-1.0, .26), (.88, .26), (.88, .40), (-1.0, .40)], .04), TRIM, .012, bevel=.008)
for s in (-1, 1):
    box('rail', (.55, s * .58, 1.535), (1.75, .035, .03), STEEL, .012)
    box('mirror_arm', (-.92, s * .93, 1.02), (.07, .12, .04), TRIM, .012); box('mirror', (-.93, s * 1.02, 1.08), (.14, .18, .13), PAINT, .05, 4)
    box('lamp_house', (-2.19, s * .60, .72), (.12, .34, .12), DARK, .04, 3); box('lamp', (-2.245, s * .61, .725), (.05, .29, .075), LENS, .025, 3)
    box('tail_house', (2.20, s * .70, .99), (.09, .22, .26), RED, .035, 3); box('tail_white', (2.248, s * .70, .93), (.02, .14, .05), LENS, .008)
    box('fog', (-2.27, s * .62, .40), (.04, .20, .06), DARK, .012)
box('grille', (-2.275, 0, .70), (.04, .82, .10), TRIM, .012); box('grille_line', (-2.30, 0, .735), (.012, .84, .012), STEEL, .003)
box('intake', (-2.27, 0, .40), (.07, 1.0, .16), DARK, .02); box('bumper_lip', (-2.24, 0, .26), (.14, 1.55, .08), TRIM, .03)
box('rear_bumper', (2.22, 0, .42), (.14, 1.66, .26), TRIM, .06, 3); box('spoiler', (1.93, 0, 1.40), (.22, 1.20, .035), PAINT, .015)
box('plate', (-2.31, 0, .52), (.015, .31, .13), PLATE, .004); box('rear_plate', (2.30, 0, .70), (.015, .31, .13), PLATE, .004)
box('floor', (0, 0, .34), (3.9, 1.30, .16), DARK)
for x in AX:
    for s in (-1, 1): wheel(x, s, R, .77, 10)
finish('golf', 4.3, 4.8)

# ---- Ben's: a red electric crew-cab pickup ----
fresh((.33, .004, .010), .24, .45)
W = 2.03
def half(z): return W / 2 - (0.0 if z < 1.30 else 0.15 * ((z - 1.30) / .66) ** 1.2) - (0.02 if z < .62 else 0.0)
def nose(x): return 1.0 if x > -2.25 else 1.0 - 0.10 * ((-2.25 - x) / .70) ** 2.4
SIDE = [(-2.86, .50), (-2.94, .76), (-2.94, 1.20), (-2.82, 1.36), (-1.55, 1.46), (-1.00, 1.92), (-.74, 1.98), (.66, 1.97), (.90, 1.90), (.95, 1.38), (2.88, 1.38), (2.95, 1.30), (2.95, .55)]
AX = (-1.98, 1.72); R = .42
body = body_shell([.66, .95, 1.3, 1.55, 1.78], [-2.85, -2.7, -2.55, -2.4, -2.25], AX, R, .86, .46)
bpy.ops.mesh.primitive_cube_add(size=1, location=(1.93, 0, 1.24)); c = bpy.context.object; c.scale = (1.72, 1.62, .62)  # the open bed
m = body.modifiers.new('bed', 'BOOLEAN'); m.object = c; m.operation = 'DIFFERENCE'; m.solver = 'EXACT'; bpy.context.view_layer.objects.active = body
for mod in list(body.modifiers): bpy.ops.object.modifier_apply(modifier=mod.name)
bpy.data.objects.remove(c)
windows((-1.50, 1.49, -1.01, 1.90, .86, .74),
        [[(-1.38, 1.44), (-.96, 1.87), (-.30, 1.91), (-.30, 1.44)], [(-.20, 1.44), (-.20, 1.91), (.66, 1.89), (.82, 1.44)]],
        [(.945, 1.66, 1.40, .34, 0.0)])
cabin((-1.50, 1.49, -1.01, 1.90, .86, .74),
      [[(-1.38, 1.44), (-.96, 1.87), (-.30, 1.91), (-.30, 1.44)], [(-.20, 1.44), (-.20, 1.91), (.66, 1.89), (.82, 1.44)]],
      [(.945, 1.66, 1.40, .34, 0.0)], [(-1.40, .78), (-1.40, 1.42), (-.96, 1.86), (-.72, 1.92), (.64, 1.91), (.84, 1.85), (.86, .78)], (-.62, .32), .80)
for p, q in [((-1.52, .66), (-1.52, 1.41)), ((-.25, .66), (-.25, 1.42)), ((.92, .90), (.92, 1.36)), ((-1.52, .66), (.80, .66)), ((1.02, .66), (1.02, 1.34))]: seam(p, q)
for x in (-.48, .52): on_side('handle', rounded([(x - .10, 1.28), (x + .10, 1.28), (x + .10, 1.335), (x - .10, 1.335)], .02), PAINT, .028, bevel=.008)
for s in (-1, 1):
    box('step', (-.30, s * 1.05, .48), (2.15, .17, .07), TRIM, .025, 3)
    for x in AX: box('flare', (x, s * 1.02, R * 2 + .10), (.86, .07, .09), TRIM, .03, 3)
    box('mirror_arm', (-1.36, s * 1.07, 1.50), (.08, .16, .05), TRIM, .015); box('mirror', (-1.37, s * 1.20, 1.60), (.16, .22, .25), PAINT, .06, 4)
    box('lamp', (-2.925, s * .78, 1.14), (.05, .26, .22), LENS, .025, 3); box('lamp_drop', (-2.93, s * .90, .92), (.05, .07, .30), LENS, .02)
    box('tail', (2.955, s * .90, 1.12), (.04, .13, .40), RED, .02, 3)
    box('rail_cap', (1.92, s * .91, 1.39), (1.95, .19, .035), TRIM, .012)
CAP = [(.99, 1.40), (1.03, 1.90), (1.12, 1.96), (2.72, 1.95), (2.82, 1.89), (2.94, 1.40)]; n = len(CAP)  # the canopy he camps in
canopy = solid('canopy', [(x, s * (half(z) - .015), z) for s in (-1, 1) for x, z in CAP], [tuple(range(n)), tuple(range(n, 2 * n))[::-1]] + [(k, n + k, n + (k + 1) % n, (k + 1) % n) for k in range(n)], PAINT)
b = bmesh.new(); b.from_mesh(canopy.data); bmesh.ops.recalc_face_normals(b, faces=b.faces); b.to_mesh(canopy.data); b.free(); smooth(canopy, .04, 3, 28)
CAPWIN = [(1.22, 1.52), (1.22, 1.82), (2.66, 1.81), (2.72, 1.52)]
on_side('cap_rubber', rounded([(1.18, 1.49), (1.18, 1.85), (2.70, 1.84), (2.77, 1.49)], .07), TRIM, -.004); on_side('cap_glass', rounded(CAPWIN, .06), GLASS, .006)
box('cap_back', (2.90, 0, 1.64), (.03, 1.36, .34), GLASS, .012, 3, rot=Euler((0, -.22, 0)))
box('light_bar', (-2.955, 0, 1.235), (.03, 1.34, .045), LENS, .008)  # the lit strip right across the nose
box('grille', (-2.95, 0, 1.02), (.04, 1.26, .34), TRIM, .03); box('grille_bar', (-2.978, 0, 1.02), (.012, 1.18, .022), STEEL, .004)
box('tail_bar', (2.962, 0, 1.28), (.02, 1.72, .045), RED, .008)
box('bumper', (-2.90, 0, .60), (.20, 1.92, .26), TRIM, .07, 4); box('rear_bumper', (2.95, 0, .60), (.18, 1.96, .18), TRIM, .05, 3)
box('plate', (-3.01, 0, .62), (.015, .31, .14), PLATE, .004); box('rear_plate', (2.975, 0, .86), (.015, .31, .14), PLATE, .004)
box('floor', (0, 0, .58), (5.2, 1.50, .24), DARK); box('liner', (1.93, 0, .94), (1.70, 1.60, .02), DARK)
for x in AX:
    for s in (-1, 1): wheel(x, s, R, .86, 8)
finish('lightning', 5.7, 6.2)
