import SwiftUI
import WatchKit

// Crimecouver on the wrist: the top-down city from apps/topdown, driven with one finger.
// Hold where you want to go, tap to get in or out of a car, take cars to the beacon for cash.

@main
struct CrimecouverWatchApp: App {
    var body: some Scene { WindowGroup { Streets() } }
}

// the watch plays no engine, siren or bangs
enum Sound {
    static var engine: Float = 0, siren = false
    static func bang(_ v: Float) {}
}

/// Points on screen to one unit of the city.
private let zoom: CGFloat = 0.55

struct Streets: View {
    @StateObject private var game: Game = {
        let game = Game()
        game.step = game.tut.count - 1   // straight to the deliveries
        game.newTarget()
        // the screen is small, so the first ride is waiting on the same street
        game.cars.append(Car(p: CGPoint(x: game.player.x + 70, y: game.player.y), color: .red))
        return game
    }()
    @State private var finger: CGSize?
    @State private var since = Date()
    @State private var moved = false
    @State private var drove = false
    @Environment(\.scenePhase) private var phase
    private let clock = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()

    var body: some View {
        GeometryReader { space in
            Canvas { context, size in draw(&context, size) }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { touch in
                        if finger == nil { since = Date(); moved = false }
                        if hypot(touch.translation.width, touch.translation.height) > 10 { moved = true }
                        finger = CGSize(width: touch.location.x - space.size.width / 2, height: touch.location.y - space.size.height / 2)
                    }
                    .onEnded { _ in
                        if !moved && Date().timeIntervalSince(since) < 0.22 { car() }
                        finger = nil
                    })
        }
        .ignoresSafeArea()
        .overlay(alignment: .topLeading) { money }
        .overlay(alignment: .bottom) { words }
        .onReceive(clock) { _ in if phase == .active { step() } }
        .onChange(of: phase) { _, now in if now != .active { finger = nil; game.keys = [] } }
        .onChange(of: game.msg) { _, message in
            if !message.isEmpty { WKInterfaceDevice.current().play(message == "BUSTED" ? .failure : .success) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Get in or out of a car") { car() }
    }

    private var money: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("$\(game.score)").font(.headline.monospacedDigit())
            if game.wanted > 0 { Text(String(repeating: "★", count: game.wanted)).font(.caption2).foregroundStyle(.yellow) }
        }
        .shadow(color: .black, radius: 2)
        .padding(.leading, 8)
        .allowsHitTesting(false)
    }

    private var words: some View {
        VStack(spacing: 1) {
            if !game.msg.isEmpty {
                Text(game.msg).font(.headline).foregroundStyle(game.msg == "BUSTED" ? .red : .yellow)
            } else if !drove {
                Text("Hold to walk\nTap by a car to get in").font(.caption2).multilineTextAlignment(.center)
            }
            Text(streetName(game.player)).font(.caption2).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
        }
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 10))
        .padding(.bottom, 2)
        .allowsHitTesting(false)
    }

    /// Point the walker or the car at the finger, then run the city at the Mac's 60 steps a second.
    private func step() {
        for _ in 0..<2 {
            game.keys = []
            if let finger, hypot(finger.width, finger.height) > 6 {
                let want = atan2(finger.height, finger.width)
                if let i = game.driving {
                    let turn = atan2(sin(want - game.cars[i].a), cos(want - game.cars[i].a))
                    game.cars[i].a += max(-0.07, min(0.07, turn))
                } else {
                    game.pa = want
                }
                game.keys = hypot(finger.width, finger.height) > 55 ? [13, 56] : [13]
            }
            game.last = Date().addingTimeInterval(-1.0 / 60)
            game.tick()
        }
    }

    /// The nearest car within reach, moving or not, or out of the one you are in.
    private func car() {
        if game.driving == nil,
           let near = game.cars.filter({ !$0.cop }).min(by: { dist($0.p, game.player) < dist($1.p, game.player) }),
           dist(near.p, game.player) < 90 {
            game.player = near.p
        }
        game.toggleCar()
        if game.driving != nil { drove = true }
        WKInterfaceDevice.current().play(.click)
    }

    // MARK: drawing

    private func draw(_ context: inout GraphicsContext, _ size: CGSize) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.11, green: 0.32, blue: 0.50)))
        var city = context
        city.translateBy(x: size.width / 2, y: size.height / 2)
        city.scaleBy(x: zoom, y: zoom)
        city.translateBy(x: -game.player.x, y: -game.player.y)
        let seen = CGRect(x: game.player.x - size.width / zoom / 2, y: game.player.y - size.height / zoom / 2,
                          width: size.width / zoom, height: size.height / zoom)
        for row in max(0, Int(seen.minY / block))...max(0, min(rows - 1, Int(seen.maxY / block))) {
            for col in max(0, Int(seen.minX / block))...max(0, min(cols - 1, Int(seen.maxX / block))) where row < rows && col < cols {
                ground(&city, vanMap[row][col], CGPoint(x: CGFloat(col) * block, y: CGFloat(row) * block))
            }
        }

        // the drop off
        let beat = CGFloat(Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1))
        circle(&city, game.target, 34 + 16 * beat, .yellow.opacity(0.35))
        circle(&city, game.target, 14, .yellow)

        for person in game.peds where seen.contains(person.p) {
            circle(&city, person.p, 8, Color(red: 0.85, green: 0.65, blue: 0.50))
            circle(&city, person.p, 4, Color(red: 0.25, green: 0.18, blue: 0.14))
        }
        let flash = Int(Date().timeIntervalSince1970 * 6) % 2 == 0
        for car in game.cars where seen.insetBy(dx: -60, dy: -60).contains(car.p) {
            var body = city
            body.translateBy(x: car.p.x, y: car.p.y)
            body.rotate(by: .radians(Double(car.a)))
            let (long, wide, _) = kinds[car.kind]
            let shape = CGRect(x: -long / 2, y: -wide / 2, width: long, height: wide)
            body.fill(Path(roundedRect: shape, cornerRadius: 6), with: .color(car.cop ? .white : car.kind == 2 ? .blue : car.color))
            body.fill(Path(roundedRect: CGRect(x: long / 2 - 16, y: -wide / 2 + 3, width: 7, height: wide - 6), cornerRadius: 2), with: .color(.black.opacity(0.55)))
            if car.cop { body.fill(Path(CGRect(x: -5, y: -wide / 2 + 2, width: 9, height: wide - 4)), with: .color(flash ? .red : .blue)) }
        }
        if game.driving == nil {
            circle(&city, game.player, 13, .white)
            circle(&city, game.player, 10, Color(red: 0.80, green: 0.14, blue: 0.12))
            circle(&city, CGPoint(x: game.player.x + cos(game.pa) * 12, y: game.player.y + sin(game.pa) * 12), 5, .white)
        }
        pointer(&context, size)
    }

    /// An arrow at the edge of the screen while the drop off is out of sight.
    private func pointer(_ context: inout GraphicsContext, _ size: CGSize) {
        let dx = (game.target.x - game.player.x) * zoom, dy = (game.target.y - game.player.y) * zoom
        guard abs(dx) > size.width / 2 || abs(dy) > size.height / 2 else { return }
        let a = atan2(dy, dx), reach = min(size.width, size.height) / 2 - 20
        var arrow = context
        arrow.translateBy(x: size.width / 2 + cos(a) * reach, y: size.height / 2 + sin(a) * reach)
        arrow.rotate(by: .radians(Double(a)))
        var tip = Path()
        tip.move(to: CGPoint(x: 11, y: 0))
        tip.addLine(to: CGPoint(x: -6, y: -8))
        tip.addLine(to: CGPoint(x: -6, y: 8))
        tip.closeSubpath()
        arrow.fill(tip, with: .color(.yellow))
        arrow.stroke(tip, with: .color(.black), lineWidth: 1)
    }

    private func ground(_ city: inout GraphicsContext, _ kind: Character, _ at: CGPoint) {
        if kind == "W" { return }
        let whole = CGRect(x: at.x, y: at.y, width: block + 1, height: block + 1)
        let asphalt = Color(white: 0.24), paint = Color(red: 0.90, green: 0.75, blue: 0.20)
        switch kind {
        case "P":
            city.fill(Path(whole), with: .color(Color(red: 0.18, green: 0.45, blue: 0.22)))
            for tree in 0..<6 {
                circle(&city, CGPoint(x: at.x + 30 + CGFloat(tree * 41 % 200), y: at.y + 40 + CGFloat(tree * 67 % 180)), 18, Color(red: 0.08, green: 0.30, blue: 0.14))
            }
        case "Y":
            city.fill(Path(whole), with: .color(Color(red: 0.80, green: 0.70, blue: 0.48)))
        case "R":
            city.fill(Path(whole), with: .color(asphalt))
            lines(&city, at, paint)
        default:
            city.fill(Path(whole), with: .color(asphalt))
            lines(&city, at, paint)
            let lot = CGRect(x: at.x + road, y: at.y + road, width: block - road, height: block - road)
            city.fill(Path(lot), with: .color(Color(white: 0.55)))
            let col = Int(at.x / block), row = Int(at.y / block)
            let tone = 0.42 + Double((col * 7 + row) % 5) * 0.09
            let roof = landmarks[kind]?.1 ?? Color(red: tone * 0.9, green: tone, blue: tone * 1.12)
            city.fill(Path(roundedRect: lot.insetBy(dx: 12, dy: 12), cornerRadius: kind == "S" || kind == "E" ? 80 : 8), with: .color(roof))
            if let name = landmarks[kind]?.0 {
                city.draw(Text(name).font(.system(size: 24, weight: .bold)).foregroundColor(.black), at: CGPoint(x: lot.midX, y: lot.midY))
            }
        }
    }

    private func lines(_ city: inout GraphicsContext, _ at: CGPoint, _ paint: Color) {
        var line = Path()
        line.move(to: CGPoint(x: at.x, y: at.y + road / 2))
        line.addLine(to: CGPoint(x: at.x + block, y: at.y + road / 2))
        line.move(to: CGPoint(x: at.x + road / 2, y: at.y))
        line.addLine(to: CGPoint(x: at.x + road / 2, y: at.y + block))
        city.stroke(line, with: .color(paint.opacity(0.8)), style: StrokeStyle(lineWidth: 3, dash: [22, 18]))
    }

    private func circle(_ city: inout GraphicsContext, _ at: CGPoint, _ r: CGFloat, _ color: Color) {
        city.fill(Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: 2 * r, height: 2 * r)), with: .color(color))
    }
}
