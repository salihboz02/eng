import SwiftUI

/// Kelime arama: etkin dil çiftindeki kelimelerde, kelime ya da anlam üzerinden.
/// Kalp yok; satıra basınca ayrıntı açılır.
struct SearchView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        let pair = model.store.effectivePair(model.settings)
        let title = query.trimmingCharacters(in: .whitespacesAndNewlines)
        // Latin yazıda tek harf aranmaz (CJK'de bir karakter yeter); o zaman ipucu gösterilir.
        let tooShort = title.count < 2 && title.unicodeScalars.allSatisfy { $0.value < 0x2E80 }
        // Premium kuralı: ücretsizde yalnızca ücretsiz kategorilerin kelimeleri aranır.
        let allowed = Set(Topic.allCases.filter { model.settings.premium || $0.isFree })
        let found: [Word] = tooShort ? [] : model.store.search(title, pair: pair, topics: allowed, limit: 50)

        NavigationStack {
            Group {
                if tooShort {
                    ContentUnavailableView("Aramaya başla", systemImage: "magnifyingglass")
                } else if found.isEmpty {
                    ContentUnavailableView(String(localized: "“\(title)” için sonuç yok"),
                                           systemImage: "magnifyingglass")
                } else {
                    List(found, id: \.id) { word in
                        NavigationLink {
                            WordDetailView(word: word)
                        } label: {
                            SearchRow(word: word)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Kelime ara")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: String(localized: "Kelime ya da anlam ara"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Kapat")
                }
            }
        }
    }
}

/// Arama sonucundaki tek satır: kelime, okunuş ve anlam.
private struct SearchRow: View {
    let word: Word

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(word.text)
                .font(.headline)
            if let reading = word.readingLine {
                Text(reading)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Text(word.meaning)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(.vertical, 2)
    }
}

/// Kelimenin ayrıntısı: kelime, okunuş, tür, anlam, örnek ve çevirisi, seslendirme.
private struct WordDetailView: View {
    let word: Word
    @EnvironmentObject private var model: AppModel

    var body: some View {
        List {
            Section {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(word.text)
                            .font(.system(size: 34, weight: .heavy, design: .serif))
                            .minimumScaleFactor(0.5)
                            .lineLimit(2)
                        if let reading = word.readingLine {
                            Text(reading)
                                .font(.title3.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                        Text(word.posLabel)
                            .font(.subheadline.italic())
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Button {
                        model.speak(word.text, language: word.language)
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Glow.gradient, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Okunuşu dinle")
                }
                .padding(.vertical, 4)
            }

            Section("Anlam") {
                Text(word.meaning)
                    .font(.title3.weight(.semibold))
            }

            if !word.example.isEmpty {
                Section("Örnek") {
                    Text(verbatim: "“\(word.example)”")
                        .font(.system(.body, design: .serif))
                        .italic()
                    if !word.exampleMeaning.isEmpty {
                        Text(word.exampleMeaning)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle(word.text)
        .navigationBarTitleDisplayMode(.inline)
    }
}
