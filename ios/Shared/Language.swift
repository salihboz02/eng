import Foundation

/// Uygulamanın desteklediği diller. Her biri hem ana dil hem öğrenilecek dil olabilir.
/// Ham değerler ayarlarda, kelime kimliklerinde ve `lang-<kod>.json` dosya adlarında kullanılır.
enum Language: String, CaseIterable, Identifiable, Codable {
    case en
    case tr
    case es
    case de
    case fr
    case it
    case ja
    case ko

    var id: String { rawValue }

    /// Dilin kendi dilindeki adı: "Español", "日本語"…
    var nativeName: String {
        switch self {
        case .en: return "English"  // l10n-ignore
        case .tr: return "Türkçe"  // l10n-ignore
        case .es: return "Español"  // l10n-ignore
        case .de: return "Deutsch"  // l10n-ignore
        case .fr: return "Français"  // l10n-ignore
        case .it: return "Italiano"  // l10n-ignore
        case .ja: return "日本語"  // l10n-ignore
        case .ko: return "한국어"  // l10n-ignore
        }
    }

    /// Cümle içindeki adı, arayüz dilinde: "İngilizce", "inglés", "anglais", "Englisch"…
    /// İspanyolca, Fransızca ve İtalyancada dil adları cümle içinde küçük harfle yazılır.
    var nameInSentence: String {
        Locale.ui.localizedString(forLanguageCode: rawValue) ?? nativeName
    }

    /// Arayüz dilindeki adı, tek başına (liste, başlık): "İngilizce", "Inglés"…
    var title: String {
        let ui = Locale.ui
        let name = ui.localizedString(forLanguageCode: rawValue) ?? nativeName
        guard let first = name.first else { return nativeName }
        return String(first).uppercased(with: ui) + name.dropFirst()
    }

    var flag: String {
        switch self {
        case .en: return "🇬🇧"
        case .tr: return "🇹🇷"
        case .es: return "🇪🇸"
        case .de: return "🇩🇪"
        case .fr: return "🇫🇷"
        case .it: return "🇮🇹"
        case .ja: return "🇯🇵"
        case .ko: return "🇰🇷"
        }
    }

    /// Seslendirme ve konuşma tanıma için bölge kodu.
    var voiceCode: String {
        switch self {
        case .en: return "en-US"
        case .tr: return "tr-TR"
        case .es: return "es-ES"
        case .de: return "de-DE"
        case .fr: return "fr-FR"
        case .it: return "it-IT"
        case .ja: return "ja-JP"
        case .ko: return "ko-KR"
        }
    }

    var locale: Locale { Locale(identifier: voiceCode) }

    /// Kelimenin altında okunuşu gösterilir mi? (Japonca: kana ve romaji, Korece: romanizasyon)
    var showsReading: Bool { self == .ja || self == .ko }

    /// İsimlerin önündeki artikeller: telaffuz puanında artikelsiz söyleyiş de kabul edilir.
    var articles: [String] {
        switch self {
        case .es: return ["el ", "la ", "los ", "las ", "un ", "una "]
        case .de: return ["der ", "die ", "das ", "ein ", "eine "]
        case .fr: return ["le ", "la ", "les ", "l'", "l’", "un ", "une "]
        case .it: return ["il ", "lo ", "la ", "i ", "gli ", "le ", "l'", "l’", "un ", "uno ", "una ", "un'"]
        case .en: return ["the ", "a ", "an ", "to "]
        default: return []
        }
    }

    /// Telefonun dili destekleniyorsa o, değilse İngilizce.
    static var device: Language {
        for identifier in Locale.preferredLanguages {
            if let code = Locale(identifier: identifier).language.languageCode?.identifier,
               let language = Language(rawValue: code) {
                return language
            }
        }
        return .en
    }
}

/// Ana dil (anlamların dili) ve öğrenilecek dil.
struct LanguagePair: Hashable {
    var native: Language
    var target: Language

    /// İlk sürümden gelen zengin İngilizce → Türkçe liste (7 kategori, 6.000+ kelime).
    static let classic = LanguagePair(native: .tr, target: .en)

    var isClassic: Bool { self == .classic }
}

extension Locale {
    /// Arayüzün gösterildiği dil: uygulamanın çevirileri arasından telefonun diline en yakını
    /// (telefonun dili desteklenmiyorsa İngilizce). Dil adları ve büyük harfe çevirme bunu kullanır;
    /// `Locale.current` telefonun bölge ayarıdır ve arayüz dilinden farklı olabilir.
    static var ui: Locale {
        Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")
    }
}
