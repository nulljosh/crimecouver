import SwiftUI

// The city and its rules, top-down GTA 1 style: shared by the Mac game (main.swift) and the Watch.
let block: CGFloat = 260, road: CGFloat = 80
// ponytail: hand-drawn Vancouver, one char per block. W water, P Stanley Park, R bridge deck, B city, letters = landmarks
let vanMap = [
    "WWRWWWWWWWWWWWWW",
    "WPRPWWWWWWWWWWWW",
    "PPPPPWWWWCWWWWWW",
    "PPPPBBBBBBHBGWWW",
    "WPPBBBBBBBBBBBBW",
    "WYBBBBBBABBBBBBB",
    "WWYBBBBBBBBBBBBB",
    "WWWWBBBBBBBSOBBB",
    "WWWWWWBBBBBBBBBB",
    "WWWWWRWIRWWWWWEW",
    "BBYYBBBBBBBBBBBB",
    "BBBBBBBBBBBBBBBB",
    "WWWWWRWWWWWWWWWW",
    "WWWWWRWWWWWWWWWW",
    "WWWBBBBBWWWWWWWW",
    "WWWBBLBBWWWWWWWW",
    "WWWBBBBBWWWWWWWW",
    "WWWWWWWWWWWWWWWW",
].map { Array($0) }
let cols = vanMap[0].count, rows = vanMap.count
let world = CGSize(width: block * CGFloat(cols), height: block * CGFloat(rows))
let landmarks: [Character: (String, Color)] = ["C": ("Canada Place", .white), "S": ("BC Place", Color(white: 0.85)), "E": ("Science World", Color(red: 0.8, green: 0.8, blue: 0.9)), "L": ("BC Legislature", Color(red: 0.8, green: 0.75, blue: 0.6))]
let aves = ["", "", "", "W Hastings", "W Pender", "W Georgia", "Robson", "Smithe", "Pacific", "False Creek", "W 2nd", "W 4th"]
let streets = ["Chilco", "Denman", "Bidwell", "Nicola", "Bute", "Thurlow", "Burrard", "Hornby", "Granville", "Seymour", "Richards", "Homer", "Cambie", "Beatty", "Quebec", "Main"]

func cell(_ p: CGPoint) -> Character? {
    let c = Int(p.x / block), r = Int(p.y / block)
    return p.x < 0 || p.y < 0 || c >= cols || r >= rows ? nil : vanMap[r][c]
}
func solid(_ p: CGPoint) -> Bool {
    guard let k = cell(p), k != "W" else { return true }
    if k == "P" || k == "R" || k == "Y" { return false }
    let x = p.x.truncatingRemainder(dividingBy: block), y = p.y.truncatingRemainder(dividingBy: block)
    return x > road && y > road
}
func streetName(_ p: CGPoint) -> String {
    let c = Int(p.x / block), r = Int(p.y / block)
    if cell(p) == "P" { return "Stanley Park" }
    if cell(p) == "R" { return r >= 12 ? "Ferry Causeway" : c == 5 ? "Burrard Bridge" : "Granville Bridge" }
    if r >= 14 { return ["Belleville St", "Government St", "Douglas St"][(r - 14) % 3] + ", Victoria" }
    let x = p.x.truncatingRemainder(dividingBy: block), y = p.y.truncatingRemainder(dividingBy: block)
    let ave = r < aves.count ? aves[r] : "", st = c < streets.count ? streets[c] : ""
    if x <= road && y <= road { return "\(st) & \(ave)" }
    return x <= road ? st : ave
}

struct Car { var p: CGPoint; var a: CGFloat = 0; var v: CGFloat = 0; var color: Color; var cop = false; var ai = false; var kind = 0; var hp = 3 }
// kinds: 0 sedan, 1 taxi, 2 bus, 3 sports. (length, width, top speed)
let kinds: [(CGFloat, CGFloat, CGFloat)] = [(40, 20, 420), (40, 20, 400), (80, 24, 260), (38, 18, 600)]
struct Ped { var p: CGPoint; var a: CGFloat; var t: CGFloat = 0 }
// sidewalk walker: snap across-axis to the road edge so peds walk down the street, not through it
func sidewalkPed(_ p: CGPoint) -> Ped {
    let vert = Bool.random(), a: CGFloat = vert ? (Bool.random() ? .pi / 2 : -.pi / 2) : (Bool.random() ? 0 : .pi)
    var q = p; let edge: CGFloat = Bool.random() ? 6 : road - 6
    if vert { q.x = floor(q.x / block) * block + edge } else { q.y = floor(q.y / block) * block + edge }
    return Ped(p: solid(q) ? p : q, a: a, t: .random(in: 0...6))
}

final class Game: ObservableObject {
    var keys = Set<UInt16>()
    var player = CGPoint(x: 8 * block + 40, y: 5 * block + 40), pa: CGFloat = 0
    var cars: [Car] = [], peds: [Ped] = []
    var mouseDX: CGFloat = 0, paused = false, z: CGFloat = 0, vz: CGFloat = 0
    var driving: Int? = nil
    var wanted = 0, score = 0, last = Date()

    init() {
        walkFrom = player
        let colors: [Color] = [.red, .yellow, .orange, .green, .white, .pink]
        for i in 0..<25 { cars.append(Car(p: roadPoint(), a: CGFloat(i % 4) * .pi / 2, color: i % 5 == 1 ? .yellow : colors[i % colors.count], ai: i % 3 != 0, kind: i % 7 == 0 ? 2 : i % 5 == 1 ? 1 : i % 6 == 0 ? 3 : 0)) }
        for _ in 0..<60 { peds.append(sidewalkPed(roadPoint())) }
    }
    func roadPoint() -> CGPoint {
        while true { let p = CGPoint(x: .random(in: 10...world.width - 10), y: .random(in: 10...world.height - 10)); if !solid(p) { return p } }
    }
    func down(_ k: UInt16) -> Bool { keys.contains(k) }

    func toggleCar() {
        if let i = driving { driving = nil; player = CGPoint(x: cars[i].p.x - sin(cars[i].a) * 30, y: cars[i].p.y + cos(cars[i].a) * 30); if solid(player) { player = cars[i].p }; return }
        // ponytail: jacking an AI car just takes it out of traffic
        if let i = cars.indices.filter({ !cars[$0].cop }).min(by: { dist(cars[$0].p, player) < dist(cars[$1].p, player) }), dist(cars[i].p, player) < 45 { driving = i; cars[i].ai = false; wanted = max(wanted, 1) }
    }

    func tick() {
        if paused { last = Date(); return }
        let now = Date(); let dt = CGFloat(min(now.timeIntervalSince(last), 0.05)); last = now
        let fwd = down(13) || down(126), back = down(1) || down(125), left = down(0) || down(123), right = down(2) || down(124)
        if let i = driving {
            var c = cars[i]
            c.v += (fwd ? 500 : 0) * dt - (back ? 400 : 0) * dt; c.v *= 0.98; c.v = max(-150, min(kinds[c.kind].2, c.v)); Sound.engine = Float(abs(c.v) / 600)
            c.a += ((right ? 1 : 0) - (left ? 1 : 0)) * 2.8 * dt * (c.v / 300)
            move(&c, dt); cars[i] = c; player = c.p
        } else {
            pa += ((right ? 1 : 0) - (left ? 1 : 0)) * 3 * dt + mouseDX * 0.004; mouseDX = 0
            let s: CGFloat = (fwd ? (down(56) ? 270 : 140) : 0) - (back ? 80 : 0)
            let n = CGPoint(x: player.x + cos(pa) * s * dt, y: player.y + sin(pa) * s * dt)
            if !solid(n) { player = n }
            if z > 0 || vz > 0 { vz -= 600 * dt; z = max(0, z + vz * dt); if z == 0 { vz = 0 } }
        }
        for i in peds.indices {
            let n = CGPoint(x: peds[i].p.x + cos(peds[i].a) * 30 * dt, y: peds[i].p.y + sin(peds[i].a) * 30 * dt)
            peds[i].t += dt * 8
            if solid(n) || n.x < 0 || n.y < 0 { let d = (0..<4).map { CGFloat($0) * .pi / 2 }.filter { !solid(CGPoint(x: peds[i].p.x + cos($0) * 8, y: peds[i].p.y + sin($0) * 8)) }; peds[i].a = d.randomElement() ?? peds[i].a + .pi } else { peds[i].p = n }
        }
        // ponytail: O(cars*peds) hit scan, fine at 25x60; grid-bucket it if counts grow
        // ambient traffic: cruise, turn to a free cardinal heading when blocked
        for i in cars.indices where cars[i].ai && i != driving {
            var c = cars[i]; c.v = 150
            let ahead = CGPoint(x: c.p.x + cos(c.a) * 45, y: c.p.y + sin(c.a) * 45)
            if solid(ahead) || cars.indices.contains(where: { $0 != i && dist(cars[$0].p, ahead) < 25 }) {
                let dirs = (0..<4).map { CGFloat($0) * .pi / 2 }.filter { !solid(CGPoint(x: c.p.x + cos($0) * 45, y: c.p.y + sin($0) * 45)) }
                c.a = dirs.randomElement() ?? c.a + .pi; c.v = 0
            }
            move(&c, dt); cars[i] = c
        }
        for (ci, c) in cars.enumerated() where ci == driving && abs(c.v) > 120 { peds.removeAll { p in let hit = dist(p.p, c.p) < 20; if hit { score += 10; wanted = min(5, wanted + 1) }; return hit } }
        if peds.count < 50 { peds.append(sidewalkPed(roadPoint())) }
        let copCount = cars.filter(\.cop).count
        if copCount < wanted { var p = roadPoint(); while dist(p, player) < 500 { p = roadPoint() }; cars.append(Car(p: p, color: .blue, cop: true)) }
        for i in cars.indices where cars[i].cop {
            var c = cars[i]
            let want = atan2(player.y - c.p.y, player.x - c.p.x)
            c.a += max(-3 * dt, min(3 * dt, atan2(sin(want - c.a), cos(want - c.a))))
            c.v = min(c.v + 300 * dt, 330); move(&c, dt); cars[i] = c
            if dist(c.p, player) < 30 && (driving == nil || abs(cars[driving!].v) < 60) { busted() ; return }
        }
        if wanted > 0 && .random(in: 0...1) < 0.0008 { wanted -= 1; if let j = cars.lastIndex(where: \.cop) { cars.remove(at: j) } }
        progress()
        Sound.siren = wanted > 0 && cars.contains { $0.cop && dist($0.p, player) < 900 }
        if driving == nil { Sound.engine = 0 }
        flash = max(0, flash - Double(dt)); if !msg.isEmpty && Int(now.timeIntervalSince1970 * 60) % 240 == 0 { msg = "" }
        objectWillChange.send()
    }
    func move(_ c: inout Car, _ dt: CGFloat) {
        let n = CGPoint(x: c.p.x + cos(c.a) * c.v * dt, y: c.p.y + sin(c.a) * c.v * dt)
        if solid(n) { if abs(c.v) > 200 { Sound.bang(0.5) }; c.v *= -0.3 } else { c.p = n }
    }
    var ammo = 60, flash = 0.0, msg = ""
    // two playable heroes, Tab swaps (GTA V style). Inactive one is frozen where you left them.
    struct Hero { var name: String; var p: CGPoint; var a: CGFloat = 0; var driving: Int?; var ammo = 60 }
    var heroes = [Hero(name: "Joshua", p: CGPoint(x: 8 * block + 40, y: 5 * block + 40), driving: nil), Hero(name: "Alexandre", p: CGPoint(x: 5 * block + 40, y: 15 * block + 40), driving: nil)]
    var cur = 0
    // tutorial steps, then endless delivery missions to landmarks
    let tut = ["Walk with W A S D", "Aim with the mouse, click to shoot", "Find a car and press E to get in", "Drive to the yellow beacon", "Press Tab to switch to Alexandre", "Tutorial done. Deliver cars to the beacon for cash"]
    var step = 0, walkFrom = CGPoint.zero
    var target = CGPoint(x: 9 * block + 170, y: 2 * block + 40)
    static let spots: [CGPoint] = vanMap.indices.flatMap { r in vanMap[r].indices.compactMap { c in "CSEL".contains(vanMap[r][c]) ? CGPoint(x: CGFloat(c) * block + 40, y: CGFloat(r) * block + 40) : nil } }
    func progress() {
        switch step {
        case 0: if dist(player, walkFrom) > 100 { step = 1 }
        case 1: if ammo < 60 { step = 2 }
        case 2: if driving != nil { step = 3 }
        case 3: if dist(player, target) < 120 { step = 4; score += 100; Sound.bang(0.3) }
        case 4: if cur == 1 { step = 5; newTarget() }
        default: if driving != nil && dist(player, target) < 120 { score += 250; msg = "Delivered! +$250"; Sound.bang(0.3); newTarget() }
        }
    }
    func newTarget() { target = (Game.spots.filter { dist($0, player) > 600 }.randomElement() ?? target) }
    func swapHero() {
        heroes[cur] = Hero(name: heroes[cur].name, p: player, a: pa, driving: driving, ammo: ammo)
        cur ^= 1; let h = heroes[cur]
        player = h.p; pa = h.a; ammo = h.ammo
        // ponytail: stored car index may have shifted if cars were destroyed meanwhile; drop it rather than track ids
        driving = h.driving.flatMap { $0 < cars.count && !cars[$0].cop ? $0 : nil }
        if let d = driving { cars[d].v = 0 }
        msg = "Now playing \(h.name)"; Sound.bang(0.2)
    }
    func shoot() {
        guard driving == nil, ammo > 0 else { return }
        ammo -= 1; flash = 0.08; Sound.bang(1)
        let d = CGPoint(x: cos(pa), y: sin(pa))
        // ponytail: hitscan, nearest target within 12u of the ray, no walls check beyond first 600u
        func along(_ p: CGPoint) -> CGFloat? { let v = CGPoint(x: p.x - player.x, y: p.y - player.y); let t = v.x * d.x + v.y * d.y; return t > 0 && t < 600 && abs(v.x * d.y - v.y * d.x) < 14 ? t : nil }
        let pi = peds.indices.compactMap { i in along(peds[i].p).map { (i, $0) } }.min { $0.1 < $1.1 }
        let ci = cars.indices.compactMap { i in along(cars[i].p).map { (i, $0) } }.min { $0.1 < $1.1 }
        if let (i, t) = pi, t < (ci?.1 ?? .infinity) { peds.remove(at: i); score += 20; wanted = min(5, wanted + 1) }
        else if let (i, _) = ci { cars[i].hp -= 1; if cars[i].hp <= 0 { if cars[i].cop { score += 100 }; Sound.bang(1); cars.remove(at: i); if let dr = driving, dr > i { driving = dr - 1 }; wanted = min(5, wanted + 1) } }
    }
    func busted() { msg = "BUSTED"; ammo = 60; cars.removeAll(where: \.cop); wanted = 0; score = max(0, score - 50); driving = nil; player = CGPoint(x: 8 * block + 40, y: 5 * block + 40) }
}
func dist(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
