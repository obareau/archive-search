import ArchiveCore
import SwiftUI

/// Les matières des archives : bois, laiton, carton, fiche.
enum Mat {
    static let card = Color(hex: "#EDE3CE"), ink = Color(hex: "#1A1814"), brass = Color(hex: "#B08D4C")
    static let steel = Color(hex: "#3A3F3C"), steelLight = Color(hex: "#59605B"), kraft = Color(hex: "#B98F5F"), kraftDark = Color(hex: "#8E6A41")
}

/// Ce qu'est l'item, pour le ranger dans le bon objet.
enum Medium {
    case film, sound, book, picture

    init(_ item: Item) {
        switch item.source {
        case "gutenberg": self = .book
        case "librivox", "freesound": self = .sound
        case "wikimedia": self = .picture
        default:
            switch item.type {
            case "audio", "etree": self = .sound
            case "texts": self = .book
            case "image": self = .picture
            default: self = .film
            }
        }
    }

    var tab: Color {
        switch self {
        case .film: Color(hex: "#5E7F8C")
        case .sound: Color(hex: "#C9893F")
        case .book: Color(hex: "#9C4A3C")
        case .picture: Color(hex: "#6F8A57")
        }
    }
}

// MARK: - Vignettes : une image de pellicule, une cassette, un livre, une diapo

struct MediumThumb: View {
    let item: Item
    static let size = CGSize(width: 104, height: 74)

    var body: some View {
        let medium = Medium(item)
        ZStack {
            switch medium {
            case .film:
                picture(108, 52, medium)
                FilmFrame().equatable()
            case .sound:
                Cassette().equatable()
                picture(80, 25, medium).clipShape(RoundedRectangle(cornerRadius: 1)).offset(y: -15)
            case .book:
                BookEdge().equatable()
                picture(46, 66, medium).offset(x: 3)
            case .picture:
                SlideMount().equatable()
                picture(68, 46, medium)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipped()
        .contentShape(Rectangle())
    }

    @ViewBuilder private func picture(_ w: CGFloat, _ h: CGFloat, _ medium: Medium) -> some View {
        if let u = URL(string: item.thumbnail), !item.thumbnail.isEmpty {
            AsyncImage(url: u) { phase in
                if let img = phase.image {
                    // la forme d'onde de Freesound s'étire, une photo se cadre
                    if item.source == "freesound" { img.resizable().background(Mat.ink) } else { img.resizable().scaledToFill() }
                } else { MotifArt(seed: item.title, tint: medium.tab).equatable() }
            }
            .frame(width: w, height: h).clipped()
        } else {
            MotifArt(seed: item.title, tint: medium.tab).equatable().frame(width: w, height: h)
        }
    }
}

/// Trame tirée du titre, quand la source ne donne pas d'image.
struct MotifArt: View, Equatable {
    let seed: String, tint: Color
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(tint))
            let motif = Motif(seed), dot: CGFloat = 2, cols = max(1, Int(size.width / dot)), rows = max(1, Int(size.height / dot))
            var p = Path()
            for r in 0..<rows { for c in 0..<cols where motif.dot(c, r, of: cols, rows) {
                p.addRect(CGRect(x: CGFloat(c) * dot, y: CGFloat(r) * dot, width: dot, height: dot))
            } }
            ctx.fill(p, with: .color(Mat.ink))
        }
    }
}

private struct FilmFrame: View, Equatable {
    var body: some View {
        Canvas { ctx, size in
            for y in [0, size.height - 11] {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 11)), with: .color(Color(hex: "#0B0B0C")))
                var holes = Path(), x: CGFloat = 4
                while x < size.width - 4 {
                    holes.addRoundedRect(in: CGRect(x: x, y: y + 3, width: 6, height: 5), cornerSize: CGSize(width: 1, height: 1)); x += 10.2
                }
                ctx.fill(holes, with: .color(Mat.card.opacity(0.85)))
            }
            for x in [0, size.width - 2] { ctx.fill(Path(CGRect(x: x, y: 0, width: 2, height: size.height)), with: .color(Color(hex: "#0B0B0C"))) }
        }
        .allowsHitTesting(false)
    }
}

private struct Cassette: View, Equatable {
    var body: some View {
        Canvas { ctx, size in
            let body = CGRect(x: 1, y: 3, width: size.width - 2, height: size.height - 6)
            ctx.fill(Path(roundedRect: body, cornerRadius: 4), with: .color(Color(hex: "#2A2724")))
            ctx.stroke(Path(roundedRect: body.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 4), with: .color(Color(hex: "#5B554D")), lineWidth: 1)
            ctx.fill(Path(roundedRect: CGRect(x: 9, y: 7, width: size.width - 18, height: 44), cornerRadius: 2), with: .color(Mat.card))
            let win = CGRect(x: 26, y: 37, width: size.width - 52, height: 13)
            ctx.fill(Path(roundedRect: win, cornerRadius: 6), with: .color(Mat.ink))
            for x in [win.minX + 7, win.maxX - 7] {
                let c = CGRect(x: x - 5, y: win.midY - 5, width: 10, height: 10)
                ctx.fill(Path(ellipseIn: c), with: .color(Mat.card))
                ctx.fill(Path(ellipseIn: c.insetBy(dx: 3, dy: 3)), with: .color(Mat.ink))
            }
            var foot = Path()
            foot.move(to: CGPoint(x: 24, y: body.maxY)); foot.addLine(to: CGPoint(x: 29, y: 56))
            foot.addLine(to: CGPoint(x: size.width - 29, y: 56)); foot.addLine(to: CGPoint(x: size.width - 24, y: body.maxY))
            ctx.stroke(foot, with: .color(Color(hex: "#5B554D")), lineWidth: 1)
        }
    }
}

private struct BookEdge: View, Equatable {
    var body: some View {
        Canvas { ctx, size in
            let x = size.width / 2 - 23
            ctx.fill(Path(CGRect(x: x + 4, y: 3, width: 50, height: 69)), with: .color(Mat.card))
            for k in 0..<3 { ctx.fill(Path(CGRect(x: x + 49 + CGFloat(k) * 2, y: 4, width: 0.7, height: 67)), with: .color(Mat.ink.opacity(0.35))) }
            ctx.fill(Path(roundedRect: CGRect(x: x - 3, y: 2, width: 9, height: 70), cornerRadius: 1), with: .color(Color(hex: "#5E2C24")))
            for y in [14.0, 56.0] { ctx.fill(Path(CGRect(x: x - 3, y: y, width: 6, height: 2)), with: .color(Mat.brass)) }
        }
    }
}

private struct SlideMount: View, Equatable {
    var body: some View {
        Canvas { ctx, size in
            let r = CGRect(x: 6, y: 1, width: size.width - 12, height: size.height - 2)
            ctx.fill(Path(roundedRect: r, cornerRadius: 4), with: .color(Mat.card))
            ctx.stroke(Path(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 4), with: .color(Mat.ink.opacity(0.35)), lineWidth: 1)
            ctx.stroke(Path(CGRect(x: 16.5, y: 12.5, width: size.width - 33, height: size.height - 25)), with: .color(Mat.ink.opacity(0.4)), lineWidth: 1)
            ctx.fill(Path(ellipseIn: CGRect(x: 10, y: size.height - 10, width: 4, height: 4)), with: .color(Color(hex: "#B0412C")))
        }
    }
}

/// Coup de tampon : encre de couleur, un peu de travers.
struct Stamp: View {
    let text: String, color: Color
    var tilt = -2.5
    var body: some View {
        Text(text.uppercased()).asFont(.caption2, mono: true).fontWeight(.bold)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .foregroundStyle(color)
            .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(color.opacity(0.85), lineWidth: 1.5))
            .rotationEffect(.degrees(tilt))
            .fixedSize()
    }
}

// MARK: - Le meuble à tiroirs

/// Un tiroir par source. Ouvert, on voit les fiches ; le voyant dit où en est la source.
struct Drawer: View {
    enum Light { case off, waiting, ready, failed }
    let name: String
    let line: String
    let cards: Int
    let open: Bool
    let light: Light
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                HStack(spacing: 5) {
                    lamp
                    Text(name).asFont(.caption, mono: true).fontWeight(.bold).lineLimit(1).minimumScaleFactor(0.75)
                }
                Text(line).asFont(.caption2, mono: true).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Mat.ink.opacity(0.65))
            }
            .foregroundStyle(Mat.ink)
            .padding(.horizontal, 7).padding(.vertical, 4)
            .frame(maxWidth: .infinity)
            .background(Mat.card)
            .overlay(Rectangle().strokeBorder(Mat.brass, lineWidth: 2))
            .padding(.horizontal, 8).padding(.top, open ? 15 : 8).padding(.bottom, 15)
            .background(Front(open: open, cards: cards).equatable())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.18), value: open)
        .accessibilityLabel("Tiroir \(name), \(line)")
        .accessibilityAddTraits(open ? .isSelected : [])
    }

    @ViewBuilder private var lamp: some View {
        switch light {
        case .off: Circle().strokeBorder(Mat.ink.opacity(0.4), lineWidth: 1).frame(width: 7, height: 7)
        case .ready: Circle().fill(Color.licOK).frame(width: 7, height: 7)
        case .failed: Circle().fill(Color.licBad).frame(width: 7, height: 7)
        case .waiting:
            TimelineView(.periodic(from: .now, by: 0.45)) { t in
                Circle().fill(Int(t.date.timeIntervalSinceReferenceDate / 0.45) % 2 == 0 ? Mat.brass : Mat.brass.opacity(0.2)).frame(width: 7, height: 7)
            }
            .frame(width: 7, height: 7)
        }
    }

    private struct Front: View, Equatable {
        let open: Bool, cards: Int
        var body: some View {
            Canvas { ctx, size in
                let top: CGFloat = open ? 9 : 2, front = CGRect(x: 1, y: top, width: size.width - 2, height: size.height - top - 2)
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: "#1D201E")))
                if open {
                    // les fiches qui dépassent : une par résultat, jusqu'à quarante
                    let n = min(40, cards), w = size.width - 14
                    for i in 0..<n {
                        let x = 7 + w * CGFloat(i) / CGFloat(max(1, n))
                        ctx.fill(Path(CGRect(x: x, y: 2 + CGFloat((i * 7) % 4), width: max(1.5, w / CGFloat(n) - 1), height: 9)), with: .color(Mat.card.opacity(i % 5 == 0 ? 1 : 0.75)))
                    }
                }
                ctx.fill(Path(roundedRect: front, cornerRadius: 2), with: .linearGradient(Gradient(colors: [open ? Color(hex: "#6E766F") : Mat.steelLight, Mat.steel]),
                    startPoint: CGPoint(x: 0, y: front.minY), endPoint: CGPoint(x: 0, y: front.maxY)))
                ctx.fill(Path(CGRect(x: front.minX + 1, y: front.minY, width: front.width - 2, height: 1)), with: .color(.white.opacity(0.25)))
                // la poignée
                let pull = CGRect(x: size.width / 2 - 15, y: size.height - 13, width: 30, height: 7)
                ctx.fill(Path(roundedRect: pull.offsetBy(dx: 0, dy: 1.5), cornerRadius: 3), with: .color(.black.opacity(0.5)))
                ctx.fill(Path(roundedRect: pull, cornerRadius: 3), with: .color(Mat.brass))
            }
        }
    }
}

/// L'accueil : le meuble entier. On ouvre le tiroir où chercher.
struct Cabinet: View {
    @ObservedObject var model: SearchModel
    private static let drawers: [(id: String, name: String, line: String)] = [
        ("archive.org", "archive.org", "films, audio, livres"), ("freesound", "Freesound", "sons"), ("wikimedia", "Wikimedia", "images"),
        ("librivox", "LibriVox", "livres lus"), ("gutenberg", "Gutenberg", "livres"), ("loc.gov", "Library of Congress", "dans le navigateur"),
    ]

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                Text("ARCHIVE SEARCH").font(.custom("Menlo-Bold", size: 15)).tracking(5).foregroundStyle(Mat.brass).padding(.vertical, 6)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                    ForEach(Self.drawers, id: \.id) { d in
                        let on = model.source == d.id
                        Drawer(name: d.name, line: d.line, cards: 24, open: on,
                               light: on || (model.isAll && d.id != "loc.gov") ? .ready : .off) { model.source = on ? Sources.allID : d.id }
                    }
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: "#262A27")))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.black.opacity(0.5), lineWidth: 1))
            .shadow(color: .black.opacity(0.35), radius: 8, y: 5)
            .frame(maxWidth: 560)
            Text(model.notice ?? (model.isAll ? "Les cinq tiroirs allumés seront fouillés ensemble. Clique un tiroir pour n'en ouvrir qu'un."
                                  : "Un seul tiroir ouvert. Clique-le encore pour les fouiller tous."))
                .asFont(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(20)
    }
}

// MARK: - Le carton du projet

/// Un dossier dépasse par item, à la couleur de ce qu'il est.
struct ProjectBox: View, Equatable {
    let name: String
    let media: [Medium]

    var body: some View {
        Canvas { ctx, size in
            let front = CGRect(x: 4, y: size.height * 0.36, width: size.width - 8, height: size.height * 0.64 - 3)
            ctx.fill(Path(CGRect(x: 9, y: front.minY - 12, width: size.width - 18, height: 20)), with: .color(Color(hex: "#5E4528")))
            let n = min(28, media.count), w = size.width - 34
            for i in 0..<n {
                let x = 12 + w * CGFloat(i) / CGFloat(max(12, n)), lift = CGFloat((i * 5) % 7)
                let sheet = CGRect(x: x, y: front.minY - 17 - lift, width: 13, height: 40)
                ctx.fill(Path(roundedRect: sheet, cornerRadius: 1.5), with: .color(media[i].tab))
                ctx.stroke(Path(roundedRect: sheet, cornerRadius: 1.5), with: .color(.black.opacity(0.35)), lineWidth: 0.7)
            }
            ctx.fill(Path(roundedRect: front, cornerRadius: 2), with: .linearGradient(Gradient(colors: [Mat.kraft, Mat.kraftDark]),
                startPoint: CGPoint(x: 0, y: front.minY), endPoint: CGPoint(x: 0, y: front.maxY)))
            ctx.fill(Path(CGRect(x: front.minX, y: front.minY, width: front.width, height: 1.5)), with: .color(.white.opacity(0.3)))
            let label = front.insetBy(dx: 12, dy: 7)
            ctx.fill(Path(label), with: .color(Mat.card))
            ctx.stroke(Path(label.insetBy(dx: 2, dy: 2)), with: .color(Mat.ink.opacity(0.4)), lineWidth: 0.7)
            let title = ctx.resolve(Text(name.count > 17 ? String(name.prefix(16)) + "…" : name).font(.custom("Menlo-Bold", size: 10)).foregroundColor(Mat.ink))
            ctx.draw(title, at: CGPoint(x: label.midX, y: label.midY - 6))
            ctx.draw(Text("\(media.count) pièce\(media.count > 1 ? "s" : "")").font(.custom("Menlo", size: 9)).foregroundColor(Mat.ink.opacity(0.7)),
                     at: CGPoint(x: label.midX, y: label.midY + 7))
        }
        .accessibilityElement().accessibilityLabel("Carton \(name), \(media.count) pièces")
    }
}

// MARK: - Le pneumatique : la cartouche avance avec les octets reçus

struct PneumaticTube: View {
    let part: Double
    let done: Int, total: Int
    @Environment(\.archiveStyle) private var style

    var body: some View {
        GeometryReader { g in
            let run = g.size.width - 56
            ZStack(alignment: .leading) {
                Tube(done: done, total: total, accent: style.accent).equatable()
                Capsule1(accent: style.accent).frame(width: 44, height: 16)
                    .offset(x: 6 + run * min(1, max(0, part)), y: -5)
                    // les octets arrivent toutes les 0,4 s : on lisse entre deux relevés,
                    // sauf au changement de fichier, où une nouvelle cartouche repart
                    .animation(.linear(duration: 0.4), value: part)
                    .id(done)
            }
        }
        .frame(height: 34)
        .accessibilityElement().accessibilityLabel("Fichier \(min(done + 1, total)) sur \(total), \(Int(part * 100)) %")
    }

    private struct Capsule1: View {
        let accent: Color
        var body: some View {
            Canvas { ctx, size in
                ctx.fill(Path(roundedRect: CGRect(x: 3, y: 1, width: size.width - 6, height: size.height - 2), cornerRadius: 6), with: .color(Mat.card))
                ctx.fill(Path(CGRect(x: size.width / 2 - 8, y: 1, width: 16, height: size.height - 2)), with: .color(accent))
                for x in [0, size.width - 6] { ctx.fill(Path(roundedRect: CGRect(x: x, y: 0, width: 6, height: size.height), cornerRadius: 2), with: .color(Mat.ink)) }
            }
        }
    }

    private struct Tube: View, Equatable {
        let done: Int, total: Int, accent: Color
        var body: some View {
            Canvas { ctx, size in
                let tube = CGRect(x: 0, y: 1, width: size.width, height: 22)
                ctx.fill(Path(roundedRect: tube, cornerRadius: 11), with: .linearGradient(
                    Gradient(colors: [Color(hex: "#3B403D"), Color(hex: "#1B1E1C"), Color(hex: "#30342F")]), startPoint: .zero, endPoint: CGPoint(x: 0, y: 23)))
                ctx.fill(Path(roundedRect: CGRect(x: 10, y: 4, width: size.width - 20, height: 2), cornerRadius: 1), with: .color(.white.opacity(0.3)))
                var x: CGFloat = 60
                while x < size.width - 30 { ctx.fill(Path(CGRect(x: x, y: 0, width: 5, height: 24)), with: .color(Mat.brass)); x += 120 }
                // un repère par fichier du lot
                let n = max(1, total), w = size.width / CGFloat(n)
                for i in 0..<n {
                    ctx.fill(Path(CGRect(x: CGFloat(i) * w, y: 28, width: max(1, w - 2), height: 4)), with: .color(i < done ? accent : .gray.opacity(0.35)))
                }
            }
        }
    }
}

// MARK: - La fouille : une fiche par terme, encrée de ce qu'il a rapporté

struct HuntCards: View, Equatable {
    let steps: Int
    let found: [Int]
    let accent: Color

    var body: some View {
        Canvas { ctx, size in
            let n = max(1, steps), w = min(46, size.width / CGFloat(n)), top = Double(max(1, found.max() ?? 1))
            for i in 0..<n {
                let r = CGRect(x: CGFloat(i) * w, y: i == found.count ? 0 : 5, width: w - 3, height: size.height - 6)
                let read = i < found.count
                ctx.fill(Path(roundedRect: r, cornerRadius: 1.5), with: .color(read || i == found.count ? Mat.card : Mat.card.opacity(0.25)))
                guard read else { continue }
                let h = found[i] == 0 ? 3 : max(3, (r.height - 4) * sqrt(Double(found[i]) / top))
                ctx.fill(Path(CGRect(x: r.minX + 2, y: r.maxY - 2 - h, width: r.width - 4, height: h)), with: .color(found[i] == 0 ? Color.licBad : accent))
            }
        }
        .frame(height: 36)
        .help("Une fiche par terme : plus elle est remplie, plus il a rapporté. Rouge : rien")
        .accessibilityElement().accessibilityLabel("\(found.count) termes lus sur \(steps)")
    }
}

// MARK: - L'horloge de ronde de la veille

struct WatchClock: View {
    let last: Date?
    let interval: TimeInterval
    let active: Bool, running: Bool
    @Environment(\.archiveStyle) private var style

    var body: some View {
        TimelineView(.periodic(from: .now, by: running ? 0.1 : 30)) { t in
            let part = running ? (t.date.timeIntervalSinceReferenceDate / 2).truncatingRemainder(dividingBy: 1)
                : active ? min(1, max(0, last.map { t.date.timeIntervalSince($0) / interval } ?? 1)) : 0
            Canvas { ctx, size in
                let R = min(size.width, size.height) / 2 - 1, c = CGPoint(x: size.width / 2, y: size.height / 2)
                func disc(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)) }
                func at(_ x: Double, _ r: CGFloat) -> CGPoint { CGPoint(x: c.x + r * sin(x * 2 * .pi), y: c.y - r * cos(x * 2 * .pi)) }
                ctx.fill(disc(R), with: .color(Mat.brass)); ctx.fill(disc(R - 4), with: .color(active ? Mat.card : Color(hex: "#8E877A")))
                if active && !running {
                    var pie = Path(); pie.move(to: c)
                    pie.addArc(center: c, radius: R - 6, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * part), clockwise: false)
                    ctx.fill(pie, with: .color(style.accent.opacity(0.4)))
                }
                for k in 0..<6 {
                    var p = Path(); p.move(to: at(Double(k) / 6, R - 5)); p.addLine(to: at(Double(k) / 6, R - (k == 0 ? 12 : 9)))
                    ctx.stroke(p, with: .color(Mat.ink), lineWidth: k == 0 ? 2.5 : 1.5)
                }
                var hand = Path(); hand.move(to: at(part + 0.5, 5)); hand.addLine(to: at(part, R - 9))
                ctx.stroke(hand, with: .color(Mat.ink), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                ctx.fill(disc(3), with: .color(running ? Color.licBad : Mat.ink))
            }
        }
        .frame(width: 58, height: 58)
        .help(active ? "Un tour vaut \(Int(interval / 3600)) h : l'aiguille en haut, la ronde part" : "Aucune recherche sous veille : l'horloge est arrêtée")
        .accessibilityHidden(true)
    }
}
