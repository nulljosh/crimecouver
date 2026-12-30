"""Models Dad's work truck and writes godot/assets/cars/truck.glb: a matte grey crew-cab mid-size pickup with a green
canopy and the shop's wrap (tools/truck_wrap.py). No maker's badge. Borrows the van script's tools.
Run: /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python tools/truck.py -- [preview.png]
Nose down -X like the sedan, 5.4 m long, wheels on z = 0."""
import ast, sys
from pathlib import Path
HERE = Path(__file__).resolve().parent
from mathutils import Euler
_src = (HERE / 'van.py').read_text()
_keep = [n for n in ast.parse(_src).body if isinstance(n, (ast.Import, ast.ImportFrom, ast.FunctionDef)) or (isinstance(n, ast.Assign) and 'mat(' in ast.get_source_segment(_src, n) and getattr(n.targets[0], 'id', '') != 'm')]
exec(compile(ast.Module(_keep, []), 'van.py', 'exec'))
bpy.ops.wm.read_factory_settings(use_empty=True)
for _n in _keep:  # the materials, made again in the clean file
    if isinstance(_n, ast.Assign): exec(compile(ast.Module([_n], []), 'van.py', 'exec'))
OUT = HERE.parent / 'godot/assets/cars/truck.glb'
W = 1.92
PAINT.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (.162, .168, .178, 1); PAINT.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = .5  # his is matte grey
MINT = mat('mint', (.209, .578, .305), .4); OLIVE = mat('olive', (.241, .420, .150), .4); BRONZE = mat('bronze', (.060, .046, .034), .45, .6)
def half(z): return W / 2 - (0.0 if z < 1.22 else 0.15 * ((z - 1.22) / 0.65) ** 1.2) - (0.02 if z < 0.62 else 0.0)
def nose(x): return 1.0 if x > -2.0 else 1.0 - 0.13 * ((-2.0 - x) / .70) ** 2.2
SIDE = [(-2.62, .50), (-2.70, .74), (-2.69, 1.03), (-2.60, 1.17), (-1.95, 1.25), (-1.30, 1.30), (-.80, 1.79), (-.56, 1.87), (.60, 1.86), (.80, 1.79), (.86, 1.25), (2.66, 1.25), (2.72, 1.18), (2.72, .52)]
body = shell()
b = bmesh.new(); b.from_mesh(body.data)
for z in [.62, .9, 1.22, 1.45, 1.66]: bmesh.ops.bisect_plane(b, geom=b.verts[:] + b.edges[:] + b.faces[:], plane_co=(0, 0, z), plane_no=(0, 0, 1))
for x in [-2.6, -2.45, -2.3, -2.15, -2.0]: bmesh.ops.bisect_plane(b, geom=b.verts[:] + b.edges[:] + b.faces[:], plane_co=(x, 0, 0), plane_no=(1, 0, 0))
for v in b.verts:
    if abs(v.co.y) > .74 * half(v.co.z) * nose(v.co.x): v.co.y = math.copysign(half(v.co.z) * nose(v.co.x), v.co.y)
bmesh.ops.dissolve_degenerate(b, dist=1e-4, edges=b.edges); b.to_mesh(body.data); b.free()
AX = (-1.78, 1.62); R = .44  # big all-terrain tyres
for x in AX:
    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=R + .09, depth=.44, location=(x, 0, R + .02), rotation=(math.pi / 2, 0, 0)); c = bpy.context.object
    for s in (-1, 1):
        d = c.copy(); d.data = c.data.copy(); bpy.context.collection.objects.link(d); d.location.y = s * .88
        m = body.modifiers.new('arch', 'BOOLEAN'); m.object = d; m.operation = 'DIFFERENCE'; m.solver = 'EXACT'; bpy.context.view_layer.objects.active = body; bpy.ops.object.modifier_apply(modifier='arch'); bpy.data.objects.remove(d)
    bpy.data.objects.remove(c)
smooth(body, .045, 4, 28)
bpy.ops.mesh.primitive_cube_add(size=1, location=(1.795, 0, 1.12)); c = bpy.context.object; c.scale = (1.66, 1.50, .66)  # the open bed
m = body.modifiers.new('bed', 'BOOLEAN'); m.object = c; m.operation = 'DIFFERENCE'; m.solver = 'EXACT'; bpy.context.view_layer.objects.active = body
for mod in list(body.modifiers): bpy.ops.object.modifier_apply(modifier=mod.name)
bpy.data.objects.remove(c)
skin = body.copy(); skin.data = body.data.copy(); skin.name = 'wrap'; bpy.context.collection.objects.link(skin)

for x in AX:  # black fender flares
    arc = lambda r, a0, a1: [(x + r * math.cos(a), R + .02 + r * math.sin(a)) for a in [a0 + (a1 - a0) * i / 14 for i in range(15)]]
    on_side('flare', arc(R + .13, .12, 3.02) + arc(R + .075, 3.02, .12), PAINT if x < 0 else OLIVE, .028, .02, bevel=.012)
for s in (-1, 1): box('step', (-.08, s * 1.01, .47), (1.95, .17, .07), TRIM, .025, 3)
on_side('rubber1', rounded([(-1.27, 1.29), (-.78, 1.78), (-.17, 1.81), (-.17, 1.29)], .07), TRIM, .004); on_side('glass1', rounded([(-1.19, 1.33), (-.76, 1.74), (-.21, 1.77), (-.21, 1.33)], .06), GLASS, .01)
on_side('rubber2', rounded([(-.13, 1.29), (-.13, 1.81), (.62, 1.80), (.78, 1.29)], .07), TRIM, .004); on_side('glass2', rounded([(-.09, 1.33), (-.09, 1.77), (.56, 1.76), (.71, 1.33)], .06), GLASS, .01)
for p, q in [((-1.34, .60), (-1.34, 1.27)), ((-.15, .60), (-.15, 1.28)), ((.90, .84), (.90, 1.24)), ((-1.34, .60), (.78, .60))]: seam(p, q)
for x in (-.40, .48): on_side('handle', rounded([(x - .09, 1.17), (x + .09, 1.17), (x + .09, 1.22), (x - .09, 1.22)], .02), PAINT if x < 0 else MINT, .03, bevel=.008)
slope('screen_rubber', -1.31, 1.30, -.80, 1.81, .84, .70, TRIM, .006); slope('screen', -1.275, 1.335, -.84, 1.77, .80, .665, GLASS, .012)
for y in (-.40, .30): box('wiper', (-1.20, y, 1.42), (.03, .48, .02), TRIM)
slope('grille', front(.72), .72, front(.975), .975, .50, .62, TRIM, .018, .012, .06)
for i in range(3): box('slat', (front(.77 + i * .075) - .022, 0, .77 + i * .075), (.018, .94 + i * .10, .016), DARK, .004)
box('bar', (front(.985) - .016, 0, .99), (.03, 1.16, .035), STEEL, .008)
box('bumper', (-2.66, 0, .60), (.24, 1.78, .24), TRIM, .08, 4); box('skid', (-2.74, 0, .49), (.12, .86, .09), STEEL, .025)
box('plate', (-2.79, 0, .62), (.02, .32, .14), PLATE, .006)
for s in (-1, 1):
    box('lamp_house', (-2.60, s * .64, 1.05), (.16, .32, .11), DARK, .035, 3); box('lamp', (-2.665, s * .65, 1.055), (.06, .25, .07), LENS, .02, 3)
    box('fog', (-2.775, s * .68, .60), (.04, .15, .08), LENS, .018)
    box('mirror_arm', (-1.17, s * 1.01, 1.33), (.08, .16, .05), TRIM, .015); box('mirror', (-1.18, s * 1.14, 1.42), (.15, .22, .24), PAINT, .06, 4); box('mirror_glass', (-1.10, s * 1.14, 1.42), (.012, .18, .19), STEEL, .004)
    box('tail', (2.725, s * .82, 1.00), (.05, .15, .34), RED, .025, 3); box('tail_white', (2.737, s * .82, .90), (.05, .12, .08), LENS, .012)
box('rear_window', (.865, 0, 1.56), (.04, 1.30, .36), GLASS, .03, 3)
CAP = [(.90, 1.262), (.95, 1.80), (1.05, 1.865), (2.50, 1.85), (2.60, 1.79), (2.71, 1.262)]; n = len(CAP)  # the canopy, wrapped like the bed below it
canopy = solid('canopy', [(x, s * (half(z) - .012), z) for s in (-1, 1) for x, z in CAP], [tuple(range(n)), tuple(range(n, 2 * n))[::-1]] + [(k, n + k, n + (k + 1) % n, (k + 1) % n) for k in range(n)], MINT); smooth(canopy, .035, 3, 28)
for s in (-1, 1): box('rack', (1.78, s * .60, 1.91), (1.50, .035, .035), TRIM, .01)
for x in (1.15, 2.38): box('rack_bar', (x, 0, 1.91), (.04, 1.24, .03), TRIM, .01)
for y, a in ((-.34, -1.45), (-.26, -1.30), (.30, -1.45)): box('pipe', ((2.66 + a) / 2, y, 1.945), (2.66 - a, .035, .035), STEEL, .012)  # torsion tubes on the roof
box('cap_glass', (2.668, 0, 1.55), (.03, 1.22, .36), GLASS, .012, 3, rot=Euler((0, -.20, 0))); box('cap_lamp', (2.60, 0, 1.815), (.04, .26, .035), RED, .01); box('cap_latch', (2.715, 0, 1.32), (.03, .14, .035), TRIM, .008)
box('liner', (1.795, 0, .80), (1.65, 1.49, .02), DARK)
for s in (-1, 1): box('liner_side', (1.795, s * .744, 1.02), (1.65, .012, .42), DARK); box('rail_cap', (1.80, s * .845, 1.262), (1.80, .16, .03), TRIM, .01); box('arch_box', (1.62, s * .64, .92), (.86, .22, .24), DARK, .05, 3)
for x in (.972, 2.618): box('liner_end', (x, 0, 1.02), (.012, 1.49, .42), DARK)
box('tailgate_seam', (2.723, 0, .72), (.012, 1.56, .012), SEAM); box('tail_handle', (2.73, 0, 1.08), (.03, .20, .05), TRIM, .012); box('rear_plate', (2.74, 0, .86), (.02, .32, .15), PLATE, .006)
box('rear_bumper', (2.74, 0, .55), (.22, 1.86, .16), PAINT, .05, 3)
box('floor', (0, 0, .55), (4.9, 1.42, .22), DARK); box('inside', (-.2, 0, .95), (2.0, 1.40, .50), DARK)

def lathe_wheel(x, s):
    at = (x, s * .80, R); K = R / .40; lathe = lambda n, prof, *a: globals()['lathe'](n, [(r * K, w) for r, w in prof], *a)
    lathe('tyre', [(.235, .14), (.26, .175), (.34, .19), (.385, .175), (.40, .145), (.40, -.05), (.385, -.075), (.23, -.075)], RUBBER, at, s)
    lathe('rim', [(.0, .12), (.05, .12), (.07, .095), (.11, .09), (.17, .12), (.205, .115), (.225, .145), (.245, .165), (.238, .09)], BRONZE, at, s)
    for k in range(8):
        a = k / 8 * math.tau
        bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=.036, depth=.02, location=(x + .147 * K * math.cos(a), s * .915, R + .147 * K * math.sin(a)), rotation=(math.pi / 2, 0, 0)); bpy.context.object.data.materials.append(DARK)
for x in AX:
    for s in (-1, 1): lathe_wheel(x, s)

m = mat('wrap', (1, 1, 1), .34); t = m.node_tree.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(str(HERE / 'truck_wrap.webp')); m.node_tree.links.new(t.outputs['Color'], m.node_tree.nodes['Principled BSDF'].inputs['Base Color'])
def wrap_uv(x, z, s):  # the wrap picture: right side on top, left side below; 2.72 is the tail, the band runs z 0.40 to 1.86
    u = (2.72 - x) / 5.42; return (u if s > 0 else 1 - u, 1 - (min(.999, max(.001, (1.86 - z) / 1.46)) + (0 if s > 0 else 1)) / 2)
b = bmesh.new(); b.from_mesh(skin.data); bmesh.ops.delete(b, geom=[f for f in b.faces if abs(f.normal.y) < .8 or f.calc_center_median().x < -1.30], context='FACES'); uv = b.loops.layers.uv.verify()
for f in b.faces:
    s = 1 if f.calc_center_median().y > 0 else -1; f.smooth = True
    for l in f.loops: l[uv].uv = wrap_uv(l.vert.co.x, l.vert.co.z, s)
for v in b.verts: v.co.y += math.copysign(.003, v.co.y)
b.to_mesh(skin.data); b.free(); skin.data.materials.clear(); skin.data.materials.append(m)
bpy.context.view_layer.objects.active = canopy
for mod in list(canopy.modifiers): bpy.ops.object.modifier_apply(modifier=mod.name)
canopy.data.materials.append(m); uvs = canopy.data.uv_layers.new(name='UVMap')
for p in canopy.data.polygons:
    if abs(p.normal.y) > .8:
        p.material_index = 1
        for li in p.loop_indices: co = canopy.data.vertices[canopy.data.loops[li].vertex_index].co; uvs.data[li].uv = wrap_uv(co.x, co.z, 1 if p.center.y > 0 else -1)
for o in list(bpy.data.objects):
    if o.type != 'MESH': continue
    bpy.context.view_layer.objects.active = o
    for mod in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=mod.name)
bpy.ops.object.select_all(action='SELECT'); bpy.context.view_layer.objects.active = body; bpy.ops.object.join(); body = bpy.context.object; body.name = 'truck'
tris = sum(len(p.vertices) - 2 for p in body.data.polygons); zs = [v.co.z for v in body.data.vertices]; xs = [v.co.x for v in body.data.vertices]
print('TRUCK tris', tris, 'length', round(max(xs) - min(xs), 2), 'ground', round(min(zs), 3)); assert tris < 40000 and abs(min(zs)) < .02 and 5.2 < max(xs) - min(xs) < 5.7
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format='GLB', use_selection=True, export_apply=True, export_yup=True, export_image_format='WEBP')
if '--' in sys.argv and len(sys.argv) > sys.argv.index('--') + 1:
    sc = bpy.context.scene; w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (.55, .65, .8, 1); w.node_tree.nodes['Background'].inputs[1].default_value = .8
    bpy.ops.mesh.primitive_plane_add(size=40); bpy.context.object.data.materials.append(mat('road', (.08, .08, .085), .8))
    su = bpy.data.lights.new('s', 'SUN'); su.energy = 3; su.angle = .02; so = bpy.data.objects.new('s', su); so.rotation_euler = (.7, -.5, .3); sc.collection.objects.link(so)
    ca = bpy.data.cameras.new('c'); ca.lens = 45; co = bpy.data.objects.new('c', ca); sc.collection.objects.link(co); sc.camera = co
    sc.render.resolution_x = 1280; sc.render.resolution_y = 720; sc.render.engine = 'CYCLES'; sc.cycles.samples = 24; sc.cycles.use_denoising = False
    for i, p in enumerate([(-6.4, -5.0, 1.8), (6.2, -5.4, 2.2), (0, 9.2, 1.15)]):
        co.location = p; co.rotation_euler = (Vector((0, 0, .95)) - Vector(p)).to_track_quat('-Z', 'Y').to_euler(); sc.render.filepath = sys.argv[-1].replace('.png', f'{i}.png'); bpy.ops.render.render(write_still=True)
