import SwiftUI

// MARK: - Test

/// "Seviyemi bul": 12 soruluk, uyarlanır kelime testi. Doğru cevapta sonraki soru bir seviye
/// zorlaşır, yanlışta ya da "Bilmiyorum"da kolaylaşır. Sonunda en az iki soru sorulan ve
/// %60'ı bilinen en yüksek seviye önerilir.
struct PlacementTest {
    struct Answer {
        let level: Level
        let correct: Bool
    }

    static let length = 12
    /// Genel kelime bilgisi ölçülür; uzmanlık kategorisi dışarıda.
    private static let excluded: Set<Topic> = [.engineering]

    private let words: [Level: [Word]]
    private(set) var answers: [Answer] = []
    private(set) var question: ChoiceQuestion?
    private var current: Level = .intermediate
    private var used: Set<String> = []

    init(pair: LanguagePair, store: WordStore) {
        let topics = store.topics(for: pair).filter { !Self.excluded.contains($0) }
        let all = topics.flatMap { store.words(in: $0, pair: pair) }
        words = Dictionary(grouping: all, by: { $0.level })
        question = makeQuestion()
    }

    var isFinished: Bool { question == nil }
    var index: Int { answers.count }

    /// pick: seçilen şık; nil ise "Bilmiyorum".
    mutating func answer(_ pick: Int?) {
        guard let asked = question else { return }
        let right = pick == asked.answer
        answers.append(Answer(level: asked.word.level, correct: right))
        let next = min(max(current.rawValue + (right ? 1 : -1), 1), 3)
        current = Level(rawValue: next) ?? current
        question = answers.count < Self.length ? makeQuestion() : nil
    }

    /// Önerilen seviye.
    var result: Level {
        var best: Level = .beginner
        for level in Level.allCases {
            let score = tally(level)
            guard score.total >= 2 else { continue }
            if Double(score.correct) / Double(score.total) >= 0.6 { best = level }
        }
        return best
    }

    func tally(_ level: Level) -> (correct: Int, total: Int) {
        let atLevel = answers.filter { $0.level == level }
        return (atLevel.filter { $0.correct }.count, atLevel.count)
    }

    /// İstenen seviyeden, yoksa en yakın seviyeden henüz sorulmamış bir kelime.
    private mutating func makeQuestion() -> ChoiceQuestion? {
        let target = current.rawValue
        let order = Level.allCases.sorted { abs($0.rawValue - target) < abs($1.rawValue - target) }
        for level in order {
            let pool = words[level] ?? []
            for word in pool.filter({ !used.contains($0.id) }).shuffled().prefix(8) {
                if let made = PracticeBuilder.choice(word, prompt: .word, correct: word.shortMeaning,
                                                     pool: pool, value: { $0.shortMeaning }) {
                    used.insert(word.id)
                    return made
                }
            }
        }
        return nil
    }
}

// MARK: - Ekran

/// Seviye testi. Ayarlar → Seviye'den ve açılıştaki seviye sorusundan açılır.
struct PlacementView: View {
    let pair: LanguagePair
    /// Şu anki seviye (sonuç aynıysa "zaten bu seviyedesin" denir).
    let current: Level
    /// "Bu seviyeyle devam et" basılınca.
    let onApply: (Level) -> Void

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var test: PlacementTest?
    @State private var picked: Int?
    @State private var skipped = false
    @State private var tick = 0
    @State private var lastRight = false

    var body: some View {
        NavigationStack {
            Group {
                if let test {
                    if let question = test.question {
                        questionView(test, question)
                            .id(question.id)
                            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                    removal: .opacity))
                    } else if test.answers.isEmpty {
                        emptyView
                    } else {
                        resultView(test)
                            .transition(.scale(scale: 0.92).combined(with: .opacity))
                    }
                } else {
                    intro
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { backdrop }
            .navigationTitle("Seviyemi bul")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Kapat") { dismiss() }
                }
            }
        }
        .themeAccent(model.settings.activeTheme)
        // Doğru güçlü başarı, yanlış belirgin hata; "Bilmiyorum" yalnız hafif dokunuş.
        .haptic(trigger: tick) { _, _ in lastRight ? HapticEvent.success : (skipped ? HapticEvent.tap : HapticEvent.error) }
        // Test bitip sonuç açılınca kutlama.
        .haptic(.celebrate, trigger: showsResult) { old, new in !old && new }
    }

    private var backdrop: some View {
        ZStack {
            Color(.systemGroupedBackground)
            Rectangle()
                .fill(.tint.opacity(0.14))
                .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .center))
        }
        .ignoresSafeArea()
    }

    // MARK: Giriş

    private var intro: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 0)
            Image(systemName: "sparkle.magnifyingglass")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(width: 104, height: 104)
                .background(.tint.opacity(0.14), in: Circle())
            Text("\(pair.target.nameInSentence) seviyeni bulalım")
                .font(.title2.weight(.bold))
                .multilineTextAlignment(.center)
            Text("12 kısa soru, yaklaşık bir dakika. Bildikçe sorular zorlaşır. Emin değilsen \"Bilmiyorum\"a bas; tahmin etmek sonucu şaşırtır.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer(minLength: 0)
            Button {
                withAnimation(.easeInOut(duration: 0.25)) {
                    test = PlacementTest(pair: pair, store: model.store)
                }
            } label: {
                Text("Başla")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.accent)
        }
    }

    // MARK: Soru

    private func questionView(_ test: PlacementTest, _ question: ChoiceQuestion) -> some View {
        VStack(spacing: 20) {
            HStack(spacing: 12) {
                ProgressView(value: Double(test.index), total: Double(PlacementTest.length))
                Text("\(test.index + 1)/\(PlacementTest.length)")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Soru \(test.index + 1) / \(PlacementTest.length)")
            Spacer(minLength: 0)
            VStack(spacing: 8) {
                Text("Anlamı hangisi?")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(question.word.text)
                    .font(.system(size: 40, weight: .bold, design: .serif))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                if let reading = question.word.readingLine {
                    Text(reading)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                SpeakButton(word: question.word)
            }
            .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
            VStack(spacing: 10) {
                ForEach(Array(question.options.enumerated()), id: \.offset) { i, option in
                    OptionButton(text: option, mark: mark(i, question)) { choose(i) }
                }
            }
            Button {
                choose(nil)
            } label: {
                Text("Bilmiyorum")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .disabled(picked != nil || skipped)
        }
    }

    private func mark(_ i: Int, _ question: ChoiceQuestion) -> OptionButton.Mark {
        guard picked != nil || skipped else { return .idle }
        if i == question.answer { return .right }
        if i == picked { return .wrong }
        return .dimmed
    }

    /// Sonuç ekranı görünüyor mu (en az bir cevapla bitmiş test)?
    private var showsResult: Bool {
        guard let test else { return false }
        return test.isFinished && !test.answers.isEmpty
    }

    private func choose(_ pick: Int?) {
        guard let question = test?.question, picked == nil, !skipped else { return }
        if let pick { picked = pick } else { skipped = true }
        lastRight = pick == question.answer
        tick += 1
        // Doğru cevap kısa, yanlış cevap biraz daha uzun görünür; sonra sıradaki soru.
        let wait: Duration = lastRight ? .milliseconds(550) : .milliseconds(1200)
        Task { @MainActor in
            try? await Task.sleep(for: wait)
            withAnimation(.easeInOut(duration: 0.25)) {
                test?.answer(pick)
                picked = nil
                skipped = false
            }
        }
    }

    // MARK: Sonuç

    private func resultView(_ test: PlacementTest) -> some View {
        let level = test.result
        return ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 4) {
                    Text(level.title)
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                    Text(level.cefr)
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
                .frame(width: 180, height: 180)
                .background(.tint.opacity(0.14), in: Circle())
                .overlay(Circle().strokeBorder(.tint, lineWidth: 3))
                .padding(.top, 8)
                Text("\(pair.target.nameInSentence) seviyen")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(Self.message(for: level))
                    .font(.body)
                    .multilineTextAlignment(.center)
                VStack(spacing: 12) {
                    ForEach(Level.allCases) { item in
                        tallyRow(item, test.tally(item))
                    }
                }
                .padding(16)
                .background(Color(.secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                if level == current {
                    Text("Zaten bu seviyedesin.")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Button { dismiss() } label: {
                        Text("Tamam")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.accent)
                } else {
                    Button {
                        onApply(level)
                        dismiss()
                    } label: {
                        Text("Bu seviyeyle devam et")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.accent)
                }
                HStack(spacing: 12) {
                    ShareLink(item: shareText(level)) {
                        Label("Paylaş", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    Button {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            self.test = PlacementTest(pair: pair, store: model.store)
                        }
                    } label: {
                        Label("Yeniden çöz", systemImage: "arrow.counterclockwise")
                            .frame(maxWidth: .infinity)
                    }
                }
                .font(.body.weight(.semibold))
                .buttonStyle(.bordered)
                Text("Kelime bilgine göre yaklaşık bir tahmin. Seviyeni istediğin zaman Ayarlar'dan değiştirebilirsin.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .scrollIndicators(.hidden)
    }

    private func tallyRow(_ level: Level, _ score: (correct: Int, total: Int)) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(level.title)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if score.total == 0 {
                    Text(verbatim: "–")
                        .foregroundStyle(.secondary)
                } else {
                    Text("\(score.correct)/\(score.total) doğru")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            ProgressView(value: Double(score.correct), total: Double(max(score.total, 1)))
        }
        .accessibilityElement(children: .combine)
    }

    private static func message(for level: Level) -> String {
        switch level {
        case .beginner:
            return String(localized: "Temelden başlıyoruz: en sık kullanılan kelimelerle hızla ilerleyeceksin.")
        case .intermediate:
            return String(localized: "Günlük konuşmaları anlıyorsun. Şimdi kelime dağarcığını büyütme zamanı.")
        case .advanced:
            return String(localized: "Harika! İleri seviye ve uzmanlık kelimeleriyle devam edebilirsin.")
        }
    }

    private func shareText(_ level: Level) -> String {
        let language = pair.target.nameInSentence
        let title = level.title
        let cefr = level.cefr
        var text = String(localized: "LIDA'daki testte \(language) seviyem: \(title) (\(cefr)). Sen de seviyeni bul!")
        if let link = Brand.shareURL?.absoluteString { text += " " + link }
        return text
    }

    private var emptyView: some View {
        VStack(spacing: 12) {
            Image(systemName: "text.book.closed")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("Bu dil için test hazırlayacak kadar kelime yok.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("Kapat") { dismiss() }
                .buttonStyle(.accent)
        }
        .frame(maxHeight: .infinity)
    }
}
