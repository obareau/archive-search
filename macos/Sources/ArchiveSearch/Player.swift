import AVKit
import ArchiveCore
import PDFKit
import SwiftUI

/// Ce que le panneau de droite sait montrer pour un item.
enum Playable: Equatable {
    case none
    case loading
    case media(URL, video: Bool)
    case pdf(URL)
    case image(URL)
    case unavailable(String)
}

@MainActor
final class PlayerModel: ObservableObject {
    @Published private(set) var state: Playable = .none
    @Published private(set) var torrent: URL?
    let player = AVPlayer()
    private var current: String?
    private var task: Task<Void, Never>?

    // Ce que la machine montre. Les vues dessinées sont prévenues trente fois
    // par seconde, seulement tant que ça tourne ; SwiftUI, une fois par seconde.
    @Published private(set) var playing = false
    @Published private(set) var second = 0
    @Published private(set) var duration = 0.0
    @Published private(set) var volume = 0.7
    /// Crêtes de tout le son, pour un aperçu Freesound. Vide sinon.
    @Published private(set) var wave: [Float] = []
    /// Crêtes de ce qui a été écouté : une vidéo d'une heure ne se télécharge
    /// pas en entier pour dessiner sa bande.
    private(set) var heard = [Float](repeating: 0, count: 240)
    private(set) var level = -60.0
    private(set) var measured = false
    static let normalVolume = 0.7
    private var tap: LevelTap?, taps: Task<Void, Never>?, waves: Task<Void, Never>?
    private let views = NSHashTable<NSView>.weakObjects()
    private var ticker: Timer?, lastTick = 0.0
    private var watching: [NSKeyValueObservation] = []

    init() {
        let env = ProcessInfo.processInfo.environment["ARCHIVE_DEMO_VOLUME"].flatMap(Double.init)
        volume = env ?? UserDefaults.standard.object(forKey: "volume") as? Double ?? Self.normalVolume
        player.volume = Float(volume)
        watching = [
            player.observe(\.timeControlStatus) { [weak self] p, _ in
                let on = p.timeControlStatus != .paused
                Task { @MainActor in self?.turned(on) }
            },
            // le lecteur vidéo a son propre curseur : les deux disent la même chose
            player.observe(\.volume) { [weak self] p, _ in
                let v = Double(p.volume)
                Task { @MainActor in if let self, abs(self.volume - v) > 0.005 { self.setVolume(v) } }
            },
        ]
    }

    var time: Double { let t = player.currentTime().seconds; return t.isFinite ? max(0, t) : 0 }
    var part: Double { duration > 0 ? min(1, time / duration) : 0 }

    func watch(_ v: NSView) { views.add(v) }

    func setVolume(_ v: Double) {
        volume = v
        player.volume = Float(v)
        if ProcessInfo.processInfo.environment["ARCHIVE_DEMO_VOLUME"] == nil { UserDefaults.standard.set(v, forKey: "volume") }
    }

    func toggle() {
        guard duration > 0 else { return }
        if playing { player.pause(); return }
        if time >= duration - 0.15 { player.seek(to: .zero) }       // la bande est au bout : on rembobine
        player.play()
    }

    func seek(_ t: Double) {
        guard duration > 0 else { return }
        player.seek(to: CMTime(seconds: min(duration, max(0, t)), preferredTimescale: 600))
        second = Int(t)
        startTicking()
    }
    func seek(part: Double) { seek(min(1, max(0, part)) * duration) }
    func skip(_ d: Double) { seek(time + d) }

    private func turned(_ on: Bool) {
        if playing != on { playing = on }
        startTicking()
    }

    private func startTicking() {
        settle = 0
        guard ticker == nil else { return }
        lastTick = ProcessInfo.processInfo.systemUptime
        let t = Timer(timeInterval: 1 / 30, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }
    private var settle = 0

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime, peak = tap?.read() ?? 0
        let db = peak <= 0.001 ? -60 : min(0, 20 * log10(peak))
        level = max(db, level - (now - lastTick) * 45, -60)
        lastTick = now
        if peak > 0 {
            measured = true
            if duration > 0 { let i = min(heard.count - 1, Int(part * Double(heard.count))); heard[i] = max(heard[i], Float(min(1, peak))) }
        }
        if let d = player.currentItem?.duration.seconds, d.isFinite, d > 0, abs(d - duration) > 0.05 { duration = d }
        if Int(time) != second { second = Int(time) }
        views.allObjects.forEach { $0.needsDisplay = true }
        // à l'arrêt : le temps que l'aiguille retombe et que la position se pose
        settle = playing || level > -60 ? 0 : settle + 1
        if settle > 20 { ticker?.invalidate(); ticker = nil }
    }

    private func unload() {
        taps?.cancel(); waves?.cancel()
        tap = nil; measured = false; level = -60
        heard = [Float](repeating: 0, count: 240)
        wave = []; duration = 0; second = 0
        views.allObjects.forEach { $0.needsDisplay = true }
    }

    func load(_ item: Item?) {
        guard item?.id != current else { return }
        current = item?.id
        task?.cancel()
        player.pause()
        player.replaceCurrentItem(with: nil)
        unload()
        torrent = nil
        guard let item else { state = .none; return }

        // Freesound donne déjà le mp3 de prévisualisation : pas de second appel.
        if let p = item.preview, let u = URL(string: p), !p.isEmpty {
            play(u, video: false)
            waves = Task { let w = await Self.peaks(of: u); if !Task.isCancelled, current == item.id { wave = w } }
            return
        }
        if item.source == "wikimedia", let u = URL(string: item.thumbnail), !item.thumbnail.isEmpty {
            state = .image(u); return
        }
        guard item.source == "archive.org" else {
            state = .unavailable("Cette source renvoie une page web, pas un fichier lisible ici.")
            return
        }
        state = .loading
        task = Task {
            do {
                let r = try await Sources.resolveArchiveFile(item.identifier)
                guard !Task.isCancelled, current == item.id else { return }
                guard let url = r.url else {
                    state = .unavailable("Aucun fichier lisible (\(r.mediatype.isEmpty ? "type inconnu" : r.mediatype)) — upload incomplet ou item retiré.")
                    return
                }
                switch r.mediatype {
                case "texts": state = .pdf(url)
                case "audio": play(url, video: false)
                default: play(url, video: true)
                }
                torrent = try? await Sources.resolveArchiveTorrent(item.identifier)
            } catch {
                guard current == item.id else { return }
                state = .unavailable(error.localizedDescription)
            }
        }
    }

    private func play(_ url: URL, video: Bool) {
        let asset = AVURLAsset(url: url), playing = AVPlayerItem(asset: asset)
        player.replaceCurrentItem(with: playing)
        state = .media(url, video: video)
        player.play()
        taps = Task {
            guard let track = try? await asset.loadTracks(withMediaType: .audio).first, !Task.isCancelled,
                  player.currentItem === playing else { return }
            let t = LevelTap()
            if let mix = t.mix(for: track) { playing.audioMix = mix; tap = t }
        }
    }

    /// Les crêtes d'un aperçu : quelques centaines de Ko, lus en entier.
    private nonisolated static func peaks(of url: URL) async -> [Float] {
        guard let (data, _) = try? await URLSession.shared.data(from: url), data.count < 20_000_000 else { return [] }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).\(url.pathExtension)")
        defer { try? FileManager.default.removeItem(at: file) }
        guard (try? data.write(to: file)) != nil, let f = try? AVAudioFile(forReading: file), f.length > 0,
              let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 8192) else { return [] }
        var out = [Float](repeating: 0, count: 240), at: Int64 = 0
        while at < f.length, (try? f.read(into: b)) != nil, b.frameLength > 0, let ch = b.floatChannelData {
            for i in 0..<Int(b.frameLength) {
                let k = min(239, Int((at + Int64(i)) * 240 / f.length))
                for c in 0..<Int(b.format.channelCount) { out[k] = max(out[k], abs(ch[c][i])) }
            }
            at += Int64(b.frameLength)
        }
        let top = out.max() ?? 0
        return top > 0 ? out.map { $0 / top } : []
    }

    func stop() { player.pause() }
}

struct PlayerPane: View {
    let item: Item?
    @ObservedObject var player: PlayerModel
    @Environment(\.archiveStyle) private var style
    var onSimilar: ((Item) -> Void)?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let item {
                    viewer
                    ItemDetail(item: item, torrent: player.torrent, direct: directURL, onSimilar: onSimilar)
                } else {
                    ContentUnavailableView("Rien de sélectionné", systemImage: "play.rectangle",
                                           description: Text("Choisir un résultat pour le lire ou le voir ici."))
                        .padding(.top, 60)
                }
            }
            .padding(16)
        }
        .onChange(of: item?.id) { player.load(item) }
        .onAppear { player.load(item) }
    }

    private var directURL: URL? {
        switch player.state {
        case .media(let u, _), .pdf(let u): u
        default: nil
        }
    }

    @ViewBuilder private var viewer: some View {
        switch player.state {
        case .none: EmptyView()
        case .loading:
            ProgressView("Recherche du fichier…").frame(maxWidth: .infinity, minHeight: 180)
        case .media(_, let video):
            if video {
                AVPlayerPane(player: player.player)
                    .frame(minHeight: 240, maxHeight: 420)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .padding(7).background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: "#1C1A18")))
            }
            VStack(spacing: 0) {
                DeckView(player: player, film: video, wave: player.wave, accent: style.accent).frame(height: 190)
                DeckKeys(player: player)
            }
            .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: "#1C1A18")))
        case .pdf(let u):
            PDFPane(url: u).frame(minHeight: 420).clipShape(RoundedRectangle(cornerRadius: 8))
        case .image(let u):
            AsyncImage(url: u) { $0.resizable().scaledToFit() } placeholder: { ProgressView() }
                .frame(maxWidth: .infinity, minHeight: 200)
                // une diapo, dans son cache de carton
                .padding(3).background(Mat.ink).padding(18)
                .background(RoundedRectangle(cornerRadius: 8).fill(Mat.card))
        case .unavailable(let why):
            Label(why, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct ItemDetail: View {
    let item: Item
    let torrent: URL?
    let direct: URL?
    var onSimilar: ((Item) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(item.title).asHeading(.title3).fontWeight(.semibold).textSelection(.enabled)
            Text([item.creator, item.year, item.type].filter { !$0.isEmpty && $0 != "N/A" }.joined(separator: " · "))
                .foregroundStyle(.secondary)
            LicenseBadge(license: item.license, long: true)
            if let a = item.analysisLabel {
                Text("\(a) — estimé par Freesound")
                    .asFont(.caption).foregroundStyle(.secondary)
                    .help("Calculé pour tous les sons, même sans rythme ni note : fiable sur une boucle ou un instrument, pas sur un bruitage")
            }
            if !item.description.isEmpty {
                Text(item.description).asFont(.callout).textSelection(.enabled)
            }
            if let kw = item.keywords, !kw.isEmpty {
                Text(kw.joined(separator: " · ")).asFont(.caption).foregroundStyle(.secondary)
            }
            HStack {
                if let u = URL(string: item.url), !item.url.isEmpty {
                    Link(destination: u) { Label("Ouvrir la page", systemImage: "arrow.up.right.square") }
                }
                if let direct {
                    Link(destination: direct) { Label("Fichier", systemImage: "doc") }
                }
                if let torrent {
                    Link(destination: torrent) { Label(".torrent", systemImage: "arrow.down.circle") }
                }
                if item.source == "freesound", let onSimilar {
                    Button { onSimilar(item) } label: { Label("Sons similaires", systemImage: "waveform.badge.magnifyingglass") }
                        .buttonStyle(.link)
                }
            }
            // La racine impose la couleur du texte du thème : sans ça, les
            // liens perdaient la leur et ne se distinguaient plus.
            .foregroundStyle(.tint)
            .padding(.top, 4)
        }
    }
}

/// PDFDocument(url:) charge en synchrone sur le fil principal : on rapatrie
/// les octets d'abord.
struct PDFPane: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        load(into: v)
        return v
    }
    func updateNSView(_ v: PDFView, context: Context) {
        if v.document?.documentURL != url { load(into: v) }
    }
    private func load(into v: PDFView) {
        let url = url
        Task {
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let doc = PDFDocument(data: data) else { return }
            await MainActor.run { v.document = doc }
        }
    }
}

/// AVPlayerView d'AppKit plutôt que le `VideoPlayer` de SwiftUI : compilé avec
/// les seuls Command Line Tools, `_AVKit_SwiftUI` plante à l'initialisation de
/// ses métadonnées (SIGABRT dans getSuperclassMetadata, constaté le 2026-11-15).
struct AVPlayerPane: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> AVPlayerView {
        let v = AVPlayerView()
        v.player = player
        v.controlsStyle = .floating
        v.showsFullScreenToggleButton = true
        return v
    }
    func updateNSView(_ v: AVPlayerView, context: Context) {
        if v.player !== player { v.player = player }
    }
}
