import Foundation

/// Un dessin tramé tiré d'un texte : le même titre donne toujours le même
/// motif, un autre titre en donne un autre. Rien n'est enregistré.
struct Motif: Equatable, Sendable {
    enum Family: Int, CaseIterable, Sendable { case waves, rings, horizon, signal, weave }

    let family: Family
    let a, b, phase, cx, cy: Double

    init(_ seed: String) {
        // FNV-1a : `hashValue` change à chaque lancement, pas celui-ci.
        var h: UInt64 = 0xcbf29ce484222325
        for b in seed.trimmingCharacters(in: .whitespaces).lowercased().utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        // Brassage final : sans lui, deux titres voisins se ressemblent.
        h = (h ^ (h >> 33)) &* 0xff51afd7ed558ccd
        h = (h ^ (h >> 33)) &* 0xc4ceb9fe1a85ec53
        h ^= h >> 33
        func part(_ shift: UInt64) -> Double { Double((h >> shift) & 0xff) / 255 }
        family = Family.allCases[Int((h >> 56) % UInt64(Family.allCases.count))]
        a = part(0); b = part(8); phase = part(16) * 2 * .pi; cx = part(24) * 1.6 - 0.8; cy = part(32) * 1.6 - 0.8
    }

    /// Densité d'encre (0…1) en un point ; `u` et `v` vont de -1 à 1.
    func ink(_ u: Double, _ v: Double) -> Double {
        let x: Double
        switch family {
        case .waves: x = 0.5 + 0.5 * sin((3 + a * 5) * u + phase) * cos((2 + b * 5) * v + phase / 3)
        case .rings: x = 0.5 + 0.5 * sin(hypot(u - cx, v - cy) * (9 + a * 12) - phase)
        case .horizon: x = (v + 1) / 2 + 0.28 * sin((2 + a * 4) * u + phase) + 0.12 * sin((7 + b * 9) * u)
        case .signal:
            let line = 0.55 * sin((2 + a * 4) * u + phase) * cos((1 + b * 3) * u)
            x = 1.05 - abs(v - line) * (1.3 + b)
        case .weave: x = 0.5 + 0.3 * sin((u + v) * (5 + a * 9) + phase) + 0.3 * sin((u - v) * (4 + b * 7))
        }
        return min(1, max(0, x))
    }

    private static let bayer: [[Double]] = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]

    /// Vrai si le point de trame est encré.
    func dot(_ col: Int, _ row: Int, of cols: Int, _ rows: Int) -> Bool {
        let side = Double(max(cols, rows))
        let u = (Double(col) + 0.5 - Double(cols) / 2) / side * 2, v = (Double(row) + 0.5 - Double(rows) / 2) / Double(rows) * 2
        return ink(u * min(3, Double(cols) / Double(rows)), v) > (Self.bayer[row % 4][col % 4] + 0.5) / 16
    }
}
