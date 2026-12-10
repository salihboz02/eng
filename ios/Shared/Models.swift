import Foundation

/// Kullanıcının İngilizce seviyesi.
enum Level: Int, CaseIterable, Identifiable, Codable {
    case beginner = 1
    case intermediate = 2
    case advanced = 3

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .beginner: return String(localized: "Başlangıç")
        case .intermediate: return String(localized: "Orta")
        case .advanced: return String(localized: "İleri")
        }
    }

    var cefr: String {
        switch self {
        case .beginner: return "A1 – A2"
        case .intermediate: return "B1 – B2"
        case .advanced: return "C1 – C2"
        }
    }

    var detail: String {
        switch self {
        case .beginner: return String(localized: "Temel kelimeleri biliyorum, kendimi geliştirmek istiyorum.")
        case .intermediate: return String(localized: "Konuşmaları anlıyorum, kelime dağarcığımı büyütmek istiyorum.")
        case .advanced: return String(localized: "Rahat okuyorum, ileri seviye ve uzmanlık kelimeleri istiyorum.")
        }
    }
}

/// Kelime kategorisi. rawValue, Resources/words/<rawValue>.json dosyasının adıdır.
enum Topic: String, CaseIterable, Identifiable, Codable {
    case daily
    case business
    case engineering
    case academic
    case travel
    case health
    case love

    var id: String { rawValue }

    /// Ücretsiz sürümde açık mı? Diğer kategoriler Premium.
    var isFree: Bool {
        switch self {
        case .daily, .love, .travel, .business: return true
        case .health, .engineering, .academic: return false
        }
    }

    var title: String {
        switch self {
        case .daily: return String(localized: "Günlük Konuşma")
        case .business: return String(localized: "İş & Ofis")
        case .engineering: return String(localized: "Mühendislik & Teknoloji")
        case .academic: return String(localized: "Akademik & Sınav")
        case .travel: return String(localized: "Seyahat")
        case .health: return String(localized: "Sağlık & Tıp")
        case .love: return String(localized: "Duygular ve ilişkiler")
        }
    }

    var shortTitle: String {
        switch self {
        case .daily: return String(localized: "Günlük")
        case .business: return String(localized: "İş")
        case .engineering: return String(localized: "Mühendislik")
        case .academic: return String(localized: "Akademik")
        case .travel: return String(localized: "Seyahat")
        case .health: return String(localized: "Sağlık")
        case .love: return String(localized: "Duygular")
        }
    }

    var subtitle: String {
        switch self {
        case .daily: return String(localized: "Sohbet, kalıplar, gündelik hayat")
        case .business: return String(localized: "Toplantı, e-posta, finans")
        case .engineering: return String(localized: "Yazılım, donanım, üretim")
        case .academic: return String(localized: "YDS, YÖKDİL, IELTS, TOEFL")
        case .travel: return String(localized: "Havalimanı, otel, yol tarifi")
        case .health: return String(localized: "Vücut, hastane, tedavi")
        case .love: return String(localized: "Özlem, sevgi, şiirsel kelimeler")
        }
    }

    var symbol: String {
        switch self {
        case .daily: return "bubble.left.and.bubble.right.fill"
        case .business: return "briefcase.fill"
        case .engineering: return "gearshape.2.fill"
        case .academic: return "graduationcap.fill"
        case .travel: return "airplane"
        case .health: return "cross.case.fill"
        case .love: return "heart.fill"
        }
    }
}

/// Bir kelime kaydı.
struct Word: Hashable, Identifiable {
    let text: String
    let level: Level
    let pos: String
    /// Ana dildeki anlamı.
    let meaning: String
    /// Öğrenilen dilde örnek cümle.
    let example: String
    let topic: Topic
    /// Okunuş (Japonca: "ねこ · neko", Korece: "goyangi"); diğer dillerde boş.
    var reading: String = ""
    /// Örnek cümlenin ana dildeki karşılığı (çok dilli sözlükte var).
    var exampleMeaning: String = ""
    /// Kelimenin dili (seslendirme ve telaffuz koçu için).
    var language: Language = .en
    /// Çok dilli sözlükteki kavram kimliği (d0001…); İngilizce–Türkçe listede nil.
    var conceptID: String? = nil
    /// Duygusal, paylaşılası kelime (words/<kategori>/feel.txt, concepts.txt'te "feel"):
    /// widget'ta kalp çıkartmasıyla görünür.
    var feel: Bool = false
    /// Sınav paketinin kelimesi (Resources/words/exam-<paket>.json); diğer listelerde nil.
    /// Sınav kelimesinde topic .academic, language .en, meaning Türkçe.
    var exam: ExamPack? = nil
    /// Eş anlamlılar (yalnızca sınav kelimelerinde var).
    var synonyms: [String] = []

    /// "Biliyorum" listesinde tutulan kimlik. İngilizce–Türkçe listede eski biçim korunur
    /// ("daily:resilient"); diğer çiftlerde "es:d0001" gibi dil + kavram; sınav paketinde
    /// "yds:assess" gibi paket + kelime.
    var id: String {
        if let exam { return "\(exam.rawValue):\(text)" }
        if let conceptID { return "\(language.rawValue):\(conceptID)" }
        return "\(topic.rawValue):\(text)"
    }

    /// Okunuşun, kelimenin kendisinden farklı olan kısmı (gösterilecekse).
    var readingLine: String? {
        guard language.showsReading, !reading.isEmpty, reading != text else { return nil }
        return reading
    }

    /// Kelime türünün arayüz dilindeki adı.
    var posLabel: String {
        switch pos {
        case "n": return String(localized: "isim")
        case "v": return String(localized: "fiil")
        case "adj": return String(localized: "sıfat")
        case "adv": return String(localized: "zarf")
        case "phr": return String(localized: "kalıp")
        case "prep": return String(localized: "edat")
        case "conj": return String(localized: "bağlaç")
        case "pron": return String(localized: "zamir")
        case "int": return String(localized: "ünlem")
        case "abbr": return String(localized: "kısaltma")
        default: return pos
        }
    }

    static let sample = Word(
        text: "resilient",
        level: .intermediate,
        pos: "adj",
        meaning: String(localized: "dayanıklı, çabuk toparlanan"),
        example: "Children are often more resilient than adults.",  // l10n-ignore
        topic: .daily
    )
}

/// JSON'daki ham kayıt: {"w": ..., "l": 1, "p": "n", "t": ..., "e": ...}
struct WordRecord: Decodable {
    let w: String
    let l: Int
    let p: String
    let t: String
    let e: String
    /// 1: duygusal kelime.
    let f: Int?
}

// MARK: - Çıkartmalar

extension Topic {
    /// Widget'ta ve önizlemelerde kelimenin yanındaki çıkartma: kategoriye göre sevimli emojiler.
    var stickers: [String] {
        switch self {
        case .daily: return ["💬", "☀️", "😊", "☕️", "🌈"]
        case .business: return ["💼", "📈", "🤝", "💡", "🗂️"]
        case .engineering: return ["⚙️", "💡", "🔧", "🚀", "🤖"]
        case .academic: return ["🎓", "📚", "✏️", "🧠", "🔬"]
        case .travel: return ["✈️", "🧳", "🌍", "🗺️", "🏝️"]
        case .health: return ["🩺", "💪", "🍎", "🧘", "🌿"]
        case .love: return ["❤️", "💕", "🥰", "💘", "🌹"]
        }
    }
}

extension Word {
    /// Kelimenin çıkartması; aynı kelime hep aynı emojiyle görünür. Duygusal kelimelerde kalpler.
    var sticker: String {
        let set = feel ? Self.feelStickers : topic.stickers
        return set[Int(Journey.stableHash(id) % UInt64(set.count))]
    }

    static let feelStickers = ["💖", "💗", "💞", "🫶", "✨"]
}
