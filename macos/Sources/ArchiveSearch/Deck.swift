import AppKit
import ArchiveCore
import SwiftUI

/// La machine qui passe l'item : deux bobines, un vumètre, la bande.
/// Tout se dessine d'un coup dans une vue AppKit, sans réveiller SwiftUI.
struct DeckView: NSViewRepresentable {
    let player: PlayerModel
    /// Pellicule perforée plutôt que bande magnétique.
    let film: Bool
    let wave: [Float]
    let accent: Color

    func makeNSView(context: Context) -> DeckDrawing {
        let v = DeckDrawing()
        v.player = player
        player.watch(v)
        return v
    }
    func updateNSView(_ v: DeckDrawing, context: Context) {
        v.film = film; v.wave = wave; v.accent = NSColor(accent)
        v.needsDisplay = true
    }
}

final class DeckDrawing: NSView {
    weak var player: PlayerModel?
    var film = false, wave: [Float] = [], accent = NSColor.orange
    private var grip: Grip?
    private enum Grip { case strip, reel(center: NSPoint, angle: Double, time: Double) }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: Géométrie

    private var R: CGFloat { min(56, (bounds.width - 118) / 4) }
    private var reels: (NSPoint, NSPoint) {
        (NSPoint(x: 10 + R, y: 10 + R), NSPoint(x: bounds.width - 10 - R, y: 10 + R))
    }
    private var strip: NSRect { NSRect(x: 10, y: bounds.height - 56, width: bounds.width - 20, height: 46) }
    private var meter: NSRect {
        let x = 10 + 2 * R + 12
        return NSRect(x: x, y: 14, width: bounds.width - 2 * x, height: min(82, 2 * R - 8))
    }
    /// Un tour de bobine vaut 4,5 secondes.
    private static let speed = 80.0

    // MARK: Dessin

    private static func color(_ hex: Int, _ a: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
    }
    private static func disc(_ c: NSPoint, _ r: CGFloat) -> NSBezierPath {
        NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
    }
    private func line(_ a: NSPoint, _ b: NSPoint, _ width: CGFloat, _ color: NSColor) {
        let p = NSBezierPath()
        p.move(to: a); p.line(to: b); p.lineWidth = width; color.setStroke(); p.stroke()
    }
    private func text(_ s: String, _ size: CGFloat, _ color: NSColor) -> NSAttributedString {
        NSAttributedString(string: s, attributes: [.font: NSFont(name: "Menlo-Bold", size: size) ?? .boldSystemFont(ofSize: size), .foregroundColor: color])
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let player else { return }
        let plate = NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8)
        Self.color(0x1C1A18).setFill(); plate.fill()
        let time = player.time, part = player.part
        let stock = film ? Self.color(0x3B4046) : Self.color(0x5A3A29), edge = film ? Self.color(0x6C747C) : Self.color(0x8A5B42)
        // la bande descend des bobines vers la fenêtre de lecture
        for (c, f, side) in [(reels.0, 1 - part, CGFloat(-1)), (reels.1, part, CGFloat(1))] {
            let r = pack(f)
            line(NSPoint(x: c.x + side * r, y: c.y), NSPoint(x: side < 0 ? strip.minX + 3 : strip.maxX - 3, y: strip.minY + 8), 2, edge)
        }
        reel(reels.0, 1 - part, time, stock, edge)
        reel(reels.1, part, time, stock, edge)
        drawMeter(player)
        drawStrip(player, part)
    }

    private func pack(_ f: Double) -> CGFloat {
        let hub = 0.32 * R, top = 0.9 * R
        return sqrt(hub * hub + min(1, max(0, f)) * (top * top - hub * hub))
    }

    private func reel(_ c: NSPoint, _ f: Double, _ time: Double, _ stock: NSColor, _ edge: NSColor) {
        Self.color(0x100E0D).setFill(); Self.disc(c, R + 2).fill()
        let r = pack(f)
        stock.setFill(); Self.disc(c, r).fill()
        edge.withAlphaComponent(0.45).setStroke()
        for k in stride(from: 0.32 * R + 5, to: r, by: 5) { let p = Self.disc(c, k); p.lineWidth = 0.5; p.stroke() }
        // le flasque : trois grands jours, qui tournent avec la position
        let turn = -time * Self.speed * .pi / 180
        let flange = Self.disc(c, R)
        for k in 0..<3 {
            let a = turn + Double(k) * 2 * .pi / 3
            flange.append(Self.disc(NSPoint(x: c.x + 0.58 * R * cos(a), y: c.y + 0.58 * R * sin(a)), 0.27 * R))
        }
        flange.windingRule = .evenOdd
        Self.color(0xC9C2B4, 0.9).setFill(); flange.fill()
        Self.color(0x7A746A).setStroke(); let rim = Self.disc(c, R - 0.5); rim.lineWidth = 1; rim.stroke()
        Self.color(0x2A2623).setFill(); Self.disc(c, 0.2 * R).fill()
        for k in 0..<3 {
            let a = turn + Double(k) * 2 * .pi / 3 + .pi / 3
            line(c, NSPoint(x: c.x + 0.2 * R * cos(a), y: c.y + 0.2 * R * sin(a)), 3, Self.color(0xE8E4DC))
        }
        accent.setFill(); Self.disc(c, 0.055 * R).fill()
    }

    private static func place(_ db: Double) -> Double { pow(max(0, min(1, (db + 60) / 60)), 1.8) }

    private func drawMeter(_ player: PlayerModel) {
        let m = meter
        guard m.width > 70 else { return }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSBezierPath(roundedRect: m, xRadius: 4, yRadius: 4).addClip()
        let ink = Self.color(0x1A1814), live = player.measured
        Self.color(live ? 0xEDE3CE : 0x8E877A).setFill(); m.fill()
        let c = NSPoint(x: m.midX, y: m.maxY + 4), radius = min(m.height * 0.82, m.width * 0.6)
        func at(_ x: Double, _ r: CGFloat) -> NSPoint {
            let a = (x * 2 - 1) * 0.66
            return NSPoint(x: c.x + r * sin(a), y: c.y - r * cos(a))
        }
        let hot = Self.place(-6)
        for k in 0..<32 {
            let y = Double(k + 1) / 32
            line(at(Double(k) / 32, radius), at(y, radius), y > hot ? 3 : 1.2, y > hot ? accent : ink)
        }
        for (db, name) in [(-60.0, "60"), (-20, "20"), (-12, "12"), (-6, "6"), (0, "0")] {
            let p = at(Self.place(db), radius + 8), t = text(name, 7, db >= -6 ? accent : ink)
            t.draw(at: NSPoint(x: p.x - t.size().width / 2, y: p.y - t.size().height / 2))
        }
        line(c, at(Self.place(live ? player.level : -60), radius + 4), 1.5, ink)
        let foot = NSRect(x: m.minX, y: m.maxY - 14, width: m.width, height: 14)
        ink.setFill(); foot.fill()
        let label = live ? (player.level <= -60 ? "-∞ dB" : "\(Int(player.level.rounded())) dB") : player.playing ? "sans mesure" : "au repos"
        let t = text(label, 8, Self.color(0xE8E4DC, live ? 1 : 0.6))
        t.draw(at: NSPoint(x: foot.midX - t.size().width / 2, y: foot.minY + 2))
    }

    private func drawStrip(_ player: PlayerModel, _ part: Double) {
        let s = strip
        (film ? Self.color(0x0B0B0C) : Self.color(0x2B1B12)).setFill()
        NSBezierPath(roundedRect: s, xRadius: 2, yRadius: 2).fill()
        var zone = s.insetBy(dx: 0, dy: 4)
        if film {
            // la pellicule défile vraiment : ses perforations suivent la position
            let holes = NSBezierPath(), step: CGFloat = 12, shift = CGFloat((player.time * 24).truncatingRemainder(dividingBy: Double(step)))
            var x = s.minX - shift
            while x < s.maxX {
                for y in [s.minY + 3, s.maxY - 8] {
                    let r = NSRect(x: x, y: y, width: 6, height: 5).intersection(s)
                    if r.width > 1 { holes.append(NSBezierPath(roundedRect: r, xRadius: 1, yRadius: 1)) }
                }
                x += step
            }
            Self.color(0xE8E4DC, 0.75).setFill(); holes.fill()
            zone = s.insetBy(dx: 0, dy: 11)
        }
        let head = s.minX + s.width * CGFloat(part)
        let full = !wave.isEmpty, values = full ? wave : player.heard
        let before = NSBezierPath(), after = NSBezierPath()
        let w = zone.width / CGFloat(max(1, values.count))
        for (i, v) in values.enumerated() where v > 0 {
            let x = zone.minX + CGFloat(i) * w, h = max(1, zone.height * CGFloat(min(1, pow(Double(v), 0.7))))
            (full && x > head ? after : before).append(NSBezierPath(rect: NSRect(x: x, y: zone.midY - h / 2, width: max(0.6, w * 0.75), height: h)))
        }
        Self.color(0xE8E4DC, 0.4).setFill(); after.fill()
        accent.setFill(); before.fill()
        if !full && player.duration > 0 && values.allSatisfy({ $0 == 0 }) {
            let t = text(film ? "la pellicule attend" : "la bande s'imprime à l'écoute", 9, Self.color(0xE8E4DC, 0.45))
            t.draw(at: NSPoint(x: s.midX - t.size().width / 2, y: s.midY - 6))
        }
        Self.color(0xE8E4DC).setFill()
        NSRect(x: min(s.maxX - 2, max(s.minX, head - 1)), y: s.minY - 3, width: 2, height: s.height + 6).fill()
    }

    // MARK: Souris : la bande se pose, les bobines se tournent à la main

    private func angle(_ p: NSPoint, _ c: NSPoint) -> Double { atan2(p.y - c.y, p.x - c.x) }

    override func mouseDown(with e: NSEvent) {
        guard let player, player.duration > 0 else { return }
        let p = convert(e.locationInWindow, from: nil)
        if strip.insetBy(dx: -4, dy: -6).contains(p) {
            grip = .strip
            player.seek(part: (p.x - strip.minX) / strip.width)
        } else if let c = [reels.0, reels.1].first(where: { hypot(p.x - $0.x, p.y - $0.y) <= R }) {
            grip = .reel(center: c, angle: angle(p, c), time: player.time)
        }
    }

    override func mouseDragged(with e: NSEvent) {
        guard let player else { return }
        let p = convert(e.locationInWindow, from: nil)
        switch grip {
        case .strip: player.seek(part: (p.x - strip.minX) / strip.width)
        case .reel(let c, let a, let t):
            let now = angle(p, c), d = atan2(sin(now - a), cos(now - a))
            let time = min(player.duration, max(0, t - d * 180 / .pi / Self.speed))
            player.seek(time)
            grip = .reel(center: c, angle: now, time: time)
        case nil: break
        }
    }

    override func mouseUp(with e: NSEvent) { grip = nil }

    override func resetCursorRects() {
        addCursorRect(strip, cursor: .resizeLeftRight)
        for c in [reels.0, reels.1] { addCursorRect(NSRect(x: c.x - R, y: c.y - R, width: 2 * R, height: 2 * R), cursor: .openHand) }
    }

    // MARK: Accessibilité

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .slider }
    override func accessibilityLabel() -> String? { "Position de lecture" }
    override func accessibilityValue() -> Any? { player.map { "\(DeckKeys.clock($0.time)) sur \(DeckKeys.clock($0.duration))" } }
    override func accessibilityPerformIncrement() -> Bool { player?.skip(10); return true }
    override func accessibilityPerformDecrement() -> Bool { player?.skip(-10); return true }
}

/// Les touches sous la machine, l'horloge et le volume.
struct DeckKeys: View {
    @ObservedObject var player: PlayerModel
    @Environment(\.archiveStyle) private var style

    static func clock(_ t: Double) -> String {
        let s = Int(max(0, t.isFinite ? t : 0))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%02d:%02d", s / 60, s % 60)
    }

    var body: some View {
        HStack(spacing: 6) {
            key("gobackward.10", "Reculer de 10 secondes") { player.skip(-10) }
            key(player.playing ? "pause.fill" : "play.fill", player.playing ? "Pause" : "Lecture", wide: true) { player.toggle() }
            key("goforward.10", "Avancer de 10 secondes") { player.skip(10) }
            VStack(alignment: .leading, spacing: 0) {
                Text(Self.clock(Double(player.second))).font(.custom("Menlo-Bold", size: 17))
                    .foregroundStyle(player.playing ? style.accent : Color(hex: "#E8E4DC"))
                Text("/ \(Self.clock(player.duration))").font(.custom("Menlo", size: 10)).foregroundStyle(Color(hex: "#9A938A"))
            }
            .fixedSize().padding(.leading, 6)
            Spacer(minLength: 4)
            Fader(value: Binding(get: { player.volume }, set: { player.setVolume($0) })).frame(width: 84, height: 30)
        }
        .padding(.horizontal, 10).padding(.bottom, 10)
    }

    private func key(_ symbol: String, _ help: String, wide: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .bold)).frame(width: wide ? 46 : 34, height: 30)
        }
        .buttonStyle(DeckKey(lit: wide && player.playing, accent: style.accent)).help(help).accessibilityLabel(help)
        .disabled(player.duration <= 0)
    }
}

/// Touche de magnétophone : elle s'enfonce.
struct DeckKey: ButtonStyle {
    var lit = false
    var accent = archiveAmber
    func makeBody(configuration c: Configuration) -> some View {
        c.label
            .foregroundStyle(lit ? Color.black : Color(hex: "#1A1814"))
            .background(RoundedRectangle(cornerRadius: 3).fill(lit ? accent : Color(hex: "#D8D0C0")))
            .background(RoundedRectangle(cornerRadius: 3).fill(Color(hex: lit ? "#5C2A10" : "#7C7466")).offset(y: c.isPressed ? 0 : 3))
            .offset(y: c.isPressed ? 2 : 0)
            .contentShape(Rectangle())
    }
}

/// Fader de volume. Double-clic : 70 %.
struct Fader: View {
    @Binding var value: Double

    var body: some View {
        GeometryReader { g in
            let x = 7 + (g.size.width - 14) * value, mid = g.size.height / 2
            Canvas { ctx, size in
                for k in 0...8 {
                    ctx.fill(Path(CGRect(x: 7 + (size.width - 14) * Double(k) / 8, y: mid - 10, width: 1, height: k % 4 == 0 ? 20 : 14).offsetBy(dx: 0, dy: k % 4 == 0 ? 0 : 3)),
                             with: .color(.white.opacity(0.22)))
                }
                ctx.fill(Path(roundedRect: CGRect(x: 4, y: mid - 2, width: size.width - 8, height: 4), cornerRadius: 2), with: .color(.black))
                let cap = CGRect(x: x - 6, y: mid - 11, width: 12, height: 22)
                ctx.fill(Path(roundedRect: cap.offsetBy(dx: 0, dy: 2), cornerRadius: 2), with: .color(.black.opacity(0.5)))
                ctx.fill(Path(roundedRect: cap, cornerRadius: 2), with: .color(Color(hex: "#D8D0C0")))
                ctx.fill(Path(CGRect(x: x - 0.75, y: cap.minY + 2, width: 1.5, height: 18)), with: .color(Color(hex: "#1A1814")))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value = min(1, max(0, ($0.location.x - 7) / (g.size.width - 14))) })
            .simultaneousGesture(TapGesture(count: 2).onEnded { value = PlayerModel.normalVolume })
        }
        .help("Volume : \(Int((value * 100).rounded())) %. Double-clic : 70 %")
        .accessibilityElement().accessibilityLabel("Volume").accessibilityValue("\(Int((value * 100).rounded())) %")
        .accessibilityAdjustableAction { value = min(1, max(0, value + ($0 == .increment ? 0.05 : -0.05))) }
    }
}
