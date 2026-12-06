import Foundation

/// Kullanıcının İngilizce seviyesi.
enum Level: Int, CaseIterable, Identifiable, Codable {
    case beginner = 1
    case intermediate = 2
    case advanced = 3

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .beginner: return "Başlangıç"
        case .intermediate: return "Orta"
        case .advanced: return "İleri"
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
        case .beginner: return "Temel kelimeleri biliyorum, kendimi geliştirmek istiyorum."
        case .intermediate: return "Konuşmaları anlıyorum, kelime dağarcığımı büyütmek istiyorum."
        case .advanced: return "Rahat okuyorum, ileri seviye ve uzmanlık kelimeleri istiyorum."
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
    var isFree: Bool { self == .daily }

    var title: String {
        switch self {
        case .daily: return "Günlük Konuşma"
        case .business: return "İş & Ofis"
        case .engineering: return "Mühendislik & Teknoloji"
        case .academic: return "Akademik & Sınav"
        case .travel: return "Seyahat"
        case .health: return "Sağlık & Tıp"
        case .love: return "Aşk & Duygular"
        }
    }

    var shortTitle: String {
        switch self {
        case .daily: return "Günlük"
        case .business: return "İş"
        case .engineering: return "Mühendislik"
        case .academic: return "Akademik"
        case .travel: return "Seyahat"
        case .health: return "Sağlık"
        case .love: return "Aşk"
        }
    }

    var subtitle: String {
        switch self {
        case .daily: return "Sohbet, kalıplar, gündelik hayat"
        case .business: return "Toplantı, e-posta, finans"
        case .engineering: return "Yazılım, donanım, üretim"
        case .academic: return "YDS, YÖKDİL, IELTS, TOEFL"
        case .travel: return "Havalimanı, otel, yol tarifi"
        case .health: return "Vücut, hastane, tedavi"
        case .love: return "Özlem, sevgi, şiirsel kelimeler"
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

    /// "Biliyorum" listesinde tutulan kimlik. İngilizce–Türkçe listede eski biçim korunur
    /// ("daily:resilient"); diğer çiftlerde "es:d0001" gibi dil + kavram.
    var id: String {
        if let conceptID { return "\(language.rawValue):\(conceptID)" }
        return "\(topic.rawValue):\(text)"
    }

    /// Okunuşun, kelimenin kendisinden farklı olan kısmı (gösterilecekse).
    var readingLine: String? {
        guard language.showsReading, !reading.isEmpty, reading != text else { return nil }
        return reading
    }

    /// Kelime türünün Türkçe kısaltması.
    var posLabel: String {
        switch pos {
        case "n": return "isim"
        case "v": return "fiil"
        case "adj": return "sıfat"
        case "adv": return "zarf"
        case "phr": return "kalıp"
        case "prep": return "edat"
        case "conj": return "bağlaç"
        case "pron": return "zamir"
        case "int": return "ünlem"
        case "abbr": return "kısaltma"
        default: return pos
        }
    }

    static let sample = Word(
        text: "resilient",
        level: .intermediate,
        pos: "adj",
        meaning: "dayanıklı, çabuk toparlanan",
        example: "Children are often more resilient than adults.",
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
