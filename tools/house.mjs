// A real house for the game, from a plan made in Homeqi. Builds the plan with Homeqi's own 3D models, adds an outside
// (siding, roof, real glass, an open front door), and writes house.glb and house.json for godot/scripts/house.gd.
// The plan and where it stands are private: they come from files you name, and the output goes in the game's save
// folder, never in the repo. Run: node tools/house.mjs plan.json place.json out_dir  (PLAYWRIGHT=path to the package)
import { createServer } from 'node:http'; import { readFile, writeFile } from 'node:fs/promises'; import { extname } from 'node:path';
const [planFile, placeFile, out] = process.argv.slice(2), HOMEQI = process.env.HOMEQI ?? new URL('../../homeqi/', import.meta.url).pathname;
const { chromium } = (m => m.default ?? m)(await import(process.env.PLAYWRIGHT ?? 'playwright'));
const plan = JSON.parse(await readFile(planFile)), place = JSON.parse(await readFile(placeFile));
const PAGE = `<!doctype html><script type="importmap">{"imports":{"three":"https://cdn.jsdelivr.net/npm/three@0.170.0/build/three.module.min.js","three/addons/":"https://cdn.jsdelivr.net/npm/three@0.170.0/examples/jsm/"}}</script><script src="room-logic.js"></script><script src="house-logic.js"></script><script>const L={WALLS,TYPES,FLOOR,cleanHouse,passages,stairsOf,boxes}</script>`;
const srv = createServer(async (q, r) => {
  if (q.url === '/') return r.end(PAGE);
  try {
    let b = await readFile(HOMEQI + q.url.slice(1).replace(/[^\w.-]/g, '')); if (q.url.includes('room-models.js')) b = String(b).replace('RoundedBoxGeometry(w, h, d, 3,', 'RoundedBoxGeometry(w, h, d, 1,').replace(/, 28\)/g, ', 14)').replace(/, 24, 18\)/g, ', 14, 10)');
    r.setHeader('content-type', { '.js':'text/javascript' }[extname(q.url)] ?? 'application/octet-stream'); r.end(b);
  } catch { r.statusCode = 404; r.end(); }
}).listen(0, '127.0.0.1');
await new Promise(k => srv.on('listening', k));
const br = await chromium.launch(process.env.CHROME ? { executablePath:process.env.CHROME } : {}), pg = await br.newPage(); pg.on('pageerror', e => console.log('page:', e.message)); pg.on('console', m => m.type() === 'error' && console.log('page:', m.text()));
await pg.goto(`http://127.0.0.1:${srv.address().port}/`);
const got = await pg.evaluate(async ({ plan, place }) => {
  const T = await import('three'), { GLTFExporter } = await import('three/addons/exporters/GLTFExporter.js'), { mergeGeometries } = await import('three/addons/utils/BufferGeometryUtils.js');
  const { H, along, slab, buildRoom } = await import('/room-build.js'), { MAKE, HOLES } = await import('/house-models.js'), { mat, box, add, trim } = await import('/room-models.js');
  const { WALLS, TYPES, FLOOR, cleanHouse, passages, stairsOf, boxes } = L;
  const house = cleanHouse(plan);
  if (place.paintingRoom) for (const a of house.rooms) if (a.name !== place.paintingRoom) a.items = a.items.filter(t => t.t !== 'picture');   // the big painting hangs in one room only
  const ways = passages(house), glassy = new T.MeshStandardMaterial({ color:'#a9c4cf', roughness:.05, transparent:true, opacity:.22, side:T.DoubleSide });
  // windows and the back doors are real openings with real glass here, not pictures of a view
  const PANE = { window:[4, 3, 6], smallwin:[1.3, 5.2, 6.5], glass:[5, .05, 6.8] }; Object.assign(HOLES, PANE);
  for (const [k, [w, a, b]] of Object.entries(PANE)) MAKE[k] = g => { trim(g, w, a, b); add(g, new T.PlaneGeometry(w, b - a), glassy, 0, (a + b) / 2, 0).name = 'pane'; box(g, .1, b - a, .1, '#f3ead4', 0, a, 0); };
  const root = new T.Group(), solid = [], blocks = [], lights = [], things = [];
  const up = o => (o.updateWorldMatrix(true, true), o);
  const block = b => blocks.push([b.min.x, b.min.y, b.min.z, b.max.x, b.max.y, b.max.z].map(v => +v.toFixed(2)));
  // the way in: a door that leads nowhere mapped, on the front (the bottom wall) if there is one
  const outdoors = ways.filter(p => p.j < 0 && p.it.t === 'door'), entry = outdoors.find(p => p.r === 2) ?? outdoors[0], stairs = stairsOf(house).map(s => ({ ...s, box:s.r % 2 ? s.box : [s.box[0], s.r === 0 ? s.box[1] + 1.2 : s.box[1], s.box[2], s.r === 2 ? s.box[3] - 1.2 : s.box[3]] }));
  house.rooms.forEach((a, i) => {
    const cuts = [], open = new Set();
    for (const p of ways) {
      if (p === entry && p.i === i) open.add(p.it);
      if (p.j < 0 || p.it.t === 'rail') { if (p.it.t === 'rail' && p.j === i && a.tall && p.f > a.f) cuts.push({ r:(p.r + 2) % 4, at:along(p.x - a.x, p.y - a.y, (p.r + 2) % 4, a.w, a.d), w:p.len, y1:FLOOR, y2:FLOOR + H }); continue; }
      if (p.i === i) open.add(p.it);
      if (p.j === i) { const r = (p.r + 2) % 4, hole = p.it.t === 'arch' ? HOLES.arch : [p.len, 0, 6.7]; cuts.push({ r, at:along(p.x - a.x, p.y - a.y, r, a.w, a.d), w:hole[0], y1:0, y2:hole[2] }); }
    }
    const well = f => stairs.filter(s => s.f === f).map(s => [s.box[0] - a.x, s.box[1] - a.y, s.box[2] - a.x, s.box[3] - a.y]).filter(h => h[0] < a.w && h[2] > 0 && h[1] < a.d && h[3] > 0);
    const h = a.tall ? FLOOR + H : H, { group:g, walls } = buildRoom({ ...a, items:a.items.filter(t => t.t !== 'stairs') }, { inset:.12, thick:.12, cuts, open, holes:well(a.f - 1), height:h });
    g.position.set(a.x, a.f * FLOOR, a.y); root.add(g); up(g);
    const lid = slab(a.w, a.d, .2, mat('#efece4', { roughness:.95, side:T.DoubleSide }), h + .2, well(a.f)); g.add(lid); up(lid); solid.push(lid);
    walls.forEach(w => solid.push(w.children[0])); solid.push(g.children.find(o => o.isMesh && o !== lid));
    walls.forEach((w, r) => a.items.filter(t => WALLS[t.t] && t.r === r).forEach(t => { if (['closet', 'bath', 'rail', 'glass'].includes(t.t) || t.t === 'door' && !open.has(t)) { const l = WALLS[t.t].len, b = new T.Box3(new T.Vector3(-l / 2, 0, -.15), new T.Vector3(l / 2, t.t === 'rail' ? 3.2 : 6.8, .15)); const o = new T.Object3D(); o.position.set(along(t.x, t.y, r, a.w, a.d), 0, .12); w.add(o); up(o); block(b.applyMatrix4(o.matrixWorld)); } }));
    for (const o of g.children) if (o.name && TYPES[o.name]) { const b = new T.Box3().setFromObject(o), c = b.getCenter(new T.Vector3()); if (!['rug', 'stairs'].includes(o.name)) block(b); things.push([o.name, +c.x.toFixed(2), +b.min.y.toFixed(2), +c.z.toFixed(2), a.name]); }
    lights.push([a.x + a.w / 2, a.f * FLOOR + (a.tall ? 11 : H - 1.2), a.y + a.d / 2, Math.max(a.w, a.d)]);
  });
  // the stairs, redrawn to the shorter run that leaves a landing at the top, and the lining of the hole above them
  const ramps = [];
  for (const s of stairs) {
    const [x1, y1, x2, y2] = s.box, n = 14, alongY = s.r % 2 === 0, len = alongY ? y2 - y1 : x2 - x1, y0 = s.f * FLOOR;
    for (let i = 0; i < n; i++) { const a = i / n * len, st = len / n, h = (i + 1) * FLOOR / n, m = '#cfc2a8', c = s.r === 0 ? y2 - a - st / 2 : s.r === 2 ? y1 + a + st / 2 : s.r === 1 ? x1 + a + st / 2 : x2 - a - st / 2; alongY ? box(root, x2 - x1 - .1, h, st, m, (x1 + x2) / 2, y0, c) : box(root, st, h, y2 - y1 - .1, m, c, y0, (y1 + y2) / 2); }
    ramps.push({ box:s.box, r:s.r, y0, y1:y0 + FLOOR });
    for (const [w, d, x, z] of [[x2 - x1, .1, (x1 + x2) / 2, y1], [x2 - x1, .1, (x1 + x2) / 2, y2], [.1, y2 - y1, x1, (y1 + y2) / 2], [.1, y2 - y1, x2, (y1 + y2) / 2]]) box(root, w, 1.2, d, '#efece4', x, y0 + H - .1, z);
    // a rail up on the landing, round the hole, open at the top step
    const rails = { 0:[1, 2, 3], 2:[0, 1, 3], 1:[0, 2, 3], 3:[0, 1, 2] }[s.r], side = [[x1, y1, x2, y1], [x2, y1, x2, y2], [x1, y2, x2, y2], [x1, y1, x1, y2]];
    for (const k of rails) { const [a, b, c, d] = side[k], l = Math.hypot(c - a, d - b), hz = b === d, yy = y0 + FLOOR; box(root, hz ? l : .16, .16, hz ? .16 : l, '#2b2320', (a + c) / 2, yy + 2.9, (b + d) / 2); for (let i = 0; i <= l / .5; i++) box(root, .07, 2.9, .07, '#2b2320', hz ? a + i * .5 : a, yy, hz ? b : b + i * .5); blocks.push([Math.min(a, c) - .06, yy, Math.min(b, d) - .06, Math.max(a, c) + .06, yy + 3.1, Math.max(b, d) + .06]); }
  }
  // outside: siding with the same openings, trim, a step, a hipped roof over each block of the house
  const panes = house.rooms.flatMap(a => a.items.filter(t => PANE[t.t]).map(it => ({ j:-1, it, x:a.x + it.x, y:a.y + it.y, r:it.r, f:a.f })));
  const TOP = 2 * FLOOR - .6, side = mat('#d8d3c6', { roughness:.9, side:T.DoubleSide }), shingle = mat('#3f4247', { roughness:.95, side:T.DoubleSide }), white = '#f2efe8', inner = ([x1, y1, x2, y2], x, y) => x > x1 && x < x2 && y > y1 && y < y2;
  place.shell.forEach((q, n) => {
    const [x1, y1, x2, y2] = q, others = place.shell.filter(o => o !== q);
    [[x1, x2, y1], [y1, y2, x2], [x1, x2, y2], [y1, y2, x1]].forEach(([a, b, at], r) => {
      const hz = r % 2 === 0, outw = r === 0 || r === 3 ? -1 : 1, spans = []; let run = null;   // the stretches of this side that aren't up against another block
      for (let u = a; u < b - 1e-6; u += .5) { const bare = !others.some(o => hz ? inner(o, u + .25, at + outw * .2) : inner(o, at + outw * .2, u + .25)); if (bare) { run ??= [u, u]; run[1] = u + .5; } else if (run) { spans.push(run); run = null; } }
      if (run) spans.push(run);
      for (const [u1, u2] of spans) {
        const e1 = u1 === a ? .4 : 0, e2 = u2 === b ? .4 : 0, s = new T.Shape([[u1 - e1, -.6], [u2 + e2, -.6], [u2 + e2, TOP], [u1 - e1, TOP]].map(p => new T.Vector2(...p))), g = new T.Group(), holes = [];
        for (const p of panes.concat(ways.filter(p => p === entry))) if (p.j < 0 && p.r === r) { const u = hz ? p.x : p.y, v = hz ? p.y : p.x, [w, z1, z2] = PANE[p.it.t] ?? [3, 0, 6.7]; if (u > u1 && u < u2 && Math.abs(v - at) < 3) holes.push([u, w, z1 + p.f * FLOOR, z2 + p.f * FLOOR]); }
        for (const [er, u, w, z1, z2] of place.extra ?? []) if (er === r && n === 0 && u > u1 && u < u2) { const o = new T.Group(); hz ? o.position.set(u, 0, at + outw * .42) : (o.position.set(at + outw * .42, 0, u), o.rotation.y = Math.PI / 2); box(o, w, z2 - z1, .04, '#27323a', 0, z1, 0); trim(o, w, z1, z2); root.add(o); }
        for (const [u, w, z1, z2] of holes) { s.holes.push(new T.Path([[u - w / 2, z1], [u + w / 2, z1], [u + w / 2, z2], [u - w / 2, z2]].map(p => new T.Vector2(...p)))); for (const [ww, hh, uu, zz] of [[w + .7, .35, u, z2], [w + .7, .35, u, z1 - .35], [.35, z2 - z1, u - w / 2 - .175, z1], [.35, z2 - z1, u + w / 2 + .175, z1]]) if (zz + hh > .01) hz ? box(root, ww, hh, .12, white, uu, zz, at + outw * .45) : box(root, .12, hh, ww, white, at + outw * .45, zz, uu); }
        const m = new T.Mesh(new T.ExtrudeGeometry(s, { depth:.25, bevelEnabled:false }), side); g.add(m); m.position.z = .15;
        // the wall's own frame: u along it, +z outward
        g.matrixAutoUpdate = false; g.matrix.copy(hz ? new T.Matrix4().makeBasis(new T.Vector3(1, 0, 0), new T.Vector3(0, 1, 0), new T.Vector3(0, 0, outw)).setPosition(0, 0, at) : new T.Matrix4().makeBasis(new T.Vector3(0, 0, 1), new T.Vector3(0, 1, 0), new T.Vector3(outw, 0, 0)).setPosition(at, 0, 0));
        root.add(g); up(g); solid.push(m);
        for (let y = .4; y < TOP - .3; y += .62) for (let [c1, c2] of holes.filter(h => y > h[2] - .4 && y < h[3] + .4).sort((p, q) => p[0] - q[0]).reduce((acc, h) => { const l = acc.pop(); return [...acc, [l[0], h[0] - h[1] / 2 - .35], [h[0] + h[1] / 2 + .35, l[1]]]; }, [[u1 - e1, u2 + e2]])) if (c2 - c1 > .1) hz ? box(root, c2 - c1, .05, .05, '#c3bdae', (c1 + c2) / 2, y, at + outw * .42, .01) : box(root, .05, .05, c2 - c1, '#c3bdae', at + outw * .42, y, (c1 + c2) / 2, .01);   // the laps in the siding
      }
    });
    let [a, b, c, d] = q; if (n > 0) d += 7; a -= 1.6; b -= 1.6; c += 1.6; d += 1.6;   // a back block's roof runs on into the main one
    const w = c - a, l = d - b, k = Math.min(w, l) / 2, rise = k * (n ? .42 : .45), wide = w >= l, P = wide ? [[a + k, (b + d) / 2], [c - k, (b + d) / 2]] : [[(a + c) / 2, b + k], [(a + c) / 2, d - k]], Y = TOP + rise;
    const tri = wide ? [[a, TOP, b], [P[0][0], Y, P[0][1]], [c, TOP, b], [c, TOP, b], [P[0][0], Y, P[0][1]], [P[1][0], Y, P[1][1]], [c, TOP, b], [P[1][0], Y, P[1][1]], [c, TOP, d], [c, TOP, d], [P[1][0], Y, P[1][1]], [P[0][0], Y, P[0][1]], [c, TOP, d], [P[0][0], Y, P[0][1]], [a, TOP, d], [a, TOP, d], [P[0][0], Y, P[0][1]], [a, TOP, b]]
      : [[a, TOP, b], [P[0][0], Y, P[0][1]], [c, TOP, b], [c, TOP, b], [P[0][0], Y, P[0][1]], [c, TOP, d], [c, TOP, d], [P[0][0], Y, P[0][1]], [P[1][0], Y, P[1][1]], [c, TOP, d], [P[1][0], Y, P[1][1]], [a, TOP, d], [a, TOP, d], [P[1][0], Y, P[1][1]], [P[0][0], Y, P[0][1]], [a, TOP, d], [P[0][0], Y, P[0][1]], [a, TOP, b]];
    const geo = new T.BufferGeometry(); geo.setAttribute('position', new T.Float32BufferAttribute(tri.flat(), 3)); geo.setAttribute('uv', new T.Float32BufferAttribute(tri.flatMap(p => [p[0] / 4, p[2] / 4]), 2)); geo.computeVertexNormals(); const roof = new T.Mesh(geo, shingle); root.add(roof);
    box(root, w, .55, l, white, (a + c) / 2, TOP - .5, (b + d) / 2, .02);
  });
  // the yard, as place.json draws it: slabs [x1, z1, x2, z2, colour], porch and sheds [x1, z1, x2, z2, height] under a gable roof, bushes [x, z, size]
  const gable = (x1, z1, x2, z2, y) => {
    const m = (x1 + x2) / 2, top = y + (x2 - x1) * .3, a = x1 - .8, b = x2 + .8, e = z2 + .8;
    const pts = [a, y, z1, m, top, z1, m, top, e, a, y, z1, m, top, e, a, y, e, m, top, z1, b, y, z1, b, y, e, m, top, z1, b, y, e, m, top, e, a, y, e, m, top, e, b, y, e, a, y, z1, b, y, z1, m, top, z1];
    const geo = new T.BufferGeometry(); geo.setAttribute('position', new T.Float32BufferAttribute(pts, 3)); geo.setAttribute('uv', new T.Float32BufferAttribute(pts.filter((_, i) => i % 3 !== 1).map(v => v / 4), 2)); geo.computeVertexNormals(); root.add(new T.Mesh(geo, shingle));
  };
  const yard = place.yard ?? {};
  for (const [x1, z1, x2, z2, col] of yard.slabs ?? []) box(root, x2 - x1, .05, z2 - z1, col, (x1 + x2) / 2, -.2, (z1 + z2) / 2);
  for (const [x1, z1, x2, z2, h] of yard.porch ?? []) { gable(x1, z1, x2, z2, h); for (const x of [x1 + .5, x2 - .5]) { box(root, .5, h, .5, white, x, -.2, z2 - .5); block(new T.Box3(new T.Vector3(x - .25, 0, z2 - .75), new T.Vector3(x + .25, h, z2 - .25))); } }
  for (const [x1, z1, x2, z2, h] of yard.sheds ?? []) {
    box(root, x2 - x1, h, z2 - z1, '#b9b4a8', (x1 + x2) / 2, -.2, (z1 + z2) / 2); gable(x1, z1, x2, z2, h); box(root, (x2 - x1) * .6, h * .7, .2, '#e8e5dc', (x1 + x2) / 2, -.2, z2 + .1);
    block(new T.Box3(new T.Vector3(x1, 0, z1), new T.Vector3(x2, h, z2)));
  }
  for (const [x, z, r] of yard.bushes ?? []) { const m = new T.Mesh(new T.IcosahedronGeometry(r, 1), mat('#3f5e34', { roughness:1 })); m.position.set(x, r * .7, z); root.add(m); }
  // the front door stands open against the wall, with a step and a mat
  const E = { x:entry.x, z:entry.y, r:entry.r }, dir = [[0, -1], [1, 0], [0, 1], [-1, 0]][E.r], leaf = new T.Group(); leaf.position.set(E.x, 0, E.z); leaf.rotation.y = [Math.PI, Math.PI / 2, 0, -Math.PI / 2][E.r]; root.add(leaf);
  box(leaf, .14, 6.6, 2.9, '#5a2f27', -1.55, .05, -1.7); box(leaf, .2, .2, .25, '#c9a24a', -1.42, 3.1, -2.9); box(leaf, 6, .5, 4, '#a9a69f', 0, -.55, 2.3); box(leaf, 3, .06, 1.6, '#4b4238', 0, -.04, 1.5); box(leaf, 4, .06, 24, '#b5b2aa', 0, -.1, 15);   // and a path to the street
  lights.push([E.x + dir[0] * 1.5, 8, E.z + dir[1] * 1.5, 8]);
  // one mesh per material: a few dozen draws in place of a couple of thousand
  up(root); const bins = new Map(); let n = 0;
  root.traverse(o => { if (!o.isMesh) return; const m = o.material, key = m.map ? m.map.uuid : JSON.stringify([m.color, m.roughness, m.metalness, m.emissive, m.emissiveIntensity, m.opacity, m.side]); let g = o.geometry.index ? o.geometry.toNonIndexed() : o.geometry.clone(); g.applyMatrix4(o.matrixWorld); if (!g.attributes.normal) g.computeVertexNormals(); if (!g.attributes.uv) g.setAttribute('uv', new T.Float32BufferAttribute(new Float32Array(g.attributes.position.count * 2), 2)); for (const k of Object.keys(g.attributes)) if (!['position', 'normal', 'uv'].includes(k)) g.deleteAttribute(k); g.morphAttributes = {};
    if (m.map && m.map.repeat.x !== 1) { const uv = g.attributes.uv; for (let i = 0; i < uv.count; i++) uv.setXY(i, uv.getX(i) * m.map.repeat.x, uv.getY(i) * m.map.repeat.y); }
    n++; if (!bins.has(key)) bins.set(key, { m, gs:[] }); bins.get(key).gs.push(g); });
  const scene = new T.Scene(); let tris = 0; for (const { m, gs } of bins.values()) { const g = mergeGeometries(gs); if (m.map) { m.map = m.map.clone(); m.map.repeat.set(1, 1); m.map.needsUpdate = true; } tris += g.attributes.position.count / 3; const o = new T.Mesh(g, m); scene.add(o); }
  const hard = []; for (const o of solid) { const g = o.geometry.index ? o.geometry.toNonIndexed() : o.geometry.clone(); g.applyMatrix4(o.matrixWorld); for (const v of g.attributes.position.array) hard.push(+v.toFixed(2)); }
  const glb = await new GLTFExporter().parseAsync(scene, { binary:true }); let s = ''; const u = new Uint8Array(glb); for (let i = 0; i < u.length; i += 32768) s += String.fromCharCode(...u.subarray(i, i + 32768));
  return { glb:btoa(s), json:{ ...place, entry:[E.x, E.z, ...dir], hard, blocks, ramps, lights, things, rooms:house.rooms.map(r => [r.name, r.f, r.x, r.y, r.w, r.d]) }, say:`${n} pieces in ${bins.size} meshes, ${Math.round(tris)} triangles, ${blocks.length} blocks` };
}, { plan, place });
await br.close(); srv.close(); await writeFile(out + '/house.glb', Buffer.from(got.glb, 'base64')); await writeFile(out + '/house.json', JSON.stringify(got.json)); console.log('house:', got.say);
