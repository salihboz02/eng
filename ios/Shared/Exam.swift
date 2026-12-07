import Foundation

/// Sınav paketi: İngilizce–Türkçe listesinden ayrı, ünite ünite ilerleyen sınav kelimeleri.
/// rawValue, Resources/words/exam-<rawValue>.json dosyasının adı ve kelime kimliğinin başıdır
/// ("yds:assess").
enum ExamPack: String, CaseIterable, Identifiable, Codable {
    case yds
    case ydt
    case ielts

    var id: String { rawValue }

    /// Sınavın adı; her dilde aynı.
    var title: String {
        switch self {
        case .yds: return "YDS / YÖKDİL"  // l10n-ignore
        case .ydt: return "YDT"  // l10n-ignore
        case .ielts: return "IELTS / TOEFL"  // l10n-ignore
        }
    }

    var shortTitle: String {
        switch self {
        case .yds: return "YDS"  // l10n-ignore
        case .ydt: return "YDT"  // l10n-ignore
        case .ielts: return "IELTS"  // l10n-ignore
        }
    }

    /// Paketin ne için olduğunu anlatan alt başlık. Sınav adları başka kurumların markası; alt başlık
    /// "resmî paket" izlenimi vermez, yalnızca hangi sınav için hazırlandığını söyler.
    var subtitle: String {
        switch self {
        case .yds: return String(localized: "YDS ve YÖKDİL için akademik kelimeler")
        case .ydt: return String(localized: "YDT İngilizce testi için kelimeler")
        case .ielts: return String(localized: "IELTS ve TOEFL için akademik kelimeler")
        }
    }

    var symbol: String {
        switch self {
        case .yds: return "building.columns.fill"
        case .ydt: return "graduationcap.fill"
        case .ielts: return "globe.americas.fill"
        }
    }
}

/// Ünitenin konusu. rawValue, JSON'daki "u" alanı (words/exam/<paket>/<sıra>-<tür>.txt).
enum ExamUnitKind: String, CaseIterable, Codable {
    case essentials
    case verbs
    case nouns
    case modifiers
    case connectors
    case phrasal
    case collocations
    case advanced
    case science
    case society

    var title: String {
        switch self {
        case .essentials: return String(localized: "Temel kelimeler")
        case .verbs: return String(localized: "Akademik fiiller")
        case .nouns: return String(localized: "Akademik isimler")
        case .modifiers: return String(localized: "Sıfatlar ve zarflar")
        case .connectors: return String(localized: "Bağlaçlar ve geçiş ifadeleri")
        case .phrasal: return String(localized: "Phrasal verb'ler")
        case .collocations: return String(localized: "Kalıp ifadeler")
        case .advanced: return String(localized: "İleri seviye kelimeler")
        case .science: return String(localized: "Bilim, çevre ve teknoloji")
        case .society: return String(localized: "Sağlık ve toplum")
        }
    }

    var symbol: String {
        switch self {
        case .essentials: return "star.fill"
        case .verbs: return "bolt.fill"
        case .nouns: return "cube.fill"
        case .modifiers: return "paintpalette.fill"
        case .connectors: return "link"
        case .phrasal: return "arrow.triangle.branch"
        case .collocations: return "text.quote"
        case .advanced: return "brain.head.profile"
        case .science: return "atom"
        case .society: return "heart.text.square.fill"
        }
    }
}

/// Ünitenin bir bölümü: en çok `size` kelime (son bölüm küçük kalacaksa bir öncekine eklenir).
struct ExamSet: Identifiable, Hashable {
    static let size = 20

    let pack: ExamPack
    /// Ünitenin sırası (0'dan).
    let unit: Int
    /// Ünite içindeki bölüm sırası (0'dan).
    let index: Int
    let words: [Word]

    var id: String { "\(pack.rawValue)-\(unit)-\(index)" }

    /// Her paketin ilk ünitesinin ilk bölümü ücretsiz; gerisi Premium.
    var isFree: Bool { unit == 0 && index == 0 }
}

/// Paketin bir ünitesi: aynı konudaki kelimeler, JSON'daki sırayla.
struct ExamUnit: Identifiable, Hashable {
    let pack: ExamPack
    /// Ünitenin sırası (0'dan; JSON'daki "n" sırasına göre).
    let index: Int
    let kind: ExamUnitKind
    let words: [Word]

    var id: String { "\(pack.rawValue)-\(index)" }

    /// Kelimelerin çoğunluğunun seviyesi (eşitlikte düşük olan).
    var level: Level {
        var counts: [Level: Int] = [:]
        for word in words { counts[word.level, default: 0] += 1 }
        var best = Level.intermediate
        var bestCount = 0
        for level in Level.allCases {
            let count = counts[level] ?? 0
            if count > bestCount {
                best = level
                bestCount = count
            }
        }
        return best
    }

    /// 20'lik bölümler. Sondaki parça yarım bölümden azsa (10'dan az kelime) bir öncekine eklenir,
    /// böylece hiçbir bölüm birkaç kelimelik kalmaz.
    var sets: [ExamSet] {
        guard !words.isEmpty else { return [] }
        var chunks: [[Word]] = stride(from: 0, to: words.count, by: ExamSet.size).map {
            Array(words[$0..<min($0 + ExamSet.size, words.count)])
        }
        if chunks.count > 1, let last = chunks.last, last.count < ExamSet.size / 2 {
            chunks.removeLast()
            chunks[chunks.count - 1] += last
        }
        return chunks.enumerated().map { ExamSet(pack: pack, unit: index, index: $0.offset, words: $0.element) }
    }
}
