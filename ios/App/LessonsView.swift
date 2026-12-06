import SwiftUI

// MARK: - Ders planı

/// Günlük ders: seçili dil çifti, seviye ve kategorilerden henüz öğrenilmemiş 5 kelime.
/// Kartlarla öğrenilir, mini testle pekiştirilir; kelimeler gökyüzüne ve tekrar kutusuna girer.
/// Gün içinde aynı sıradaki ders hep aynı kelimeleri gösterir.
enum LessonPlan {
    static let size = 5

    static func words(settings: AppSettings, journey: Journey, store: WordStore, now: Date = Date()) -> [Word] {
        let pool = PracticeBuilder.deck(settings: settings, store: store)
        let learned = Set(journey.stars).union(settings.known)
        var fresh = pool.filter { !learned.contains($0.id) }
        if fresh.count < size { fresh = pool }
        let key = "lesson-\(Journey.day(now))-\(journey.lessonsDone(on: now))"
        var rng = SplitMix64(seed: settings.seed ^ Journey.stableHash(key))
        return Array(fresh.shuffled(using: &rng).prefix(size))
    }

    /// Her kelimeye bir soru: sırayla anlamını ya da kelimenin kendisini seçtirir.
    static func quiz(_ words: [Word], native: Language, store: WordStore) -> [ChoiceQuestion] {
        let questions = words.enumerated().compactMap { i, word -> ChoiceQuestion? in
            let pool = store.siblings(of: word, native: native)
            let byMeaning = PracticeBuilder.choice(word, prompt: .word, correct: word.shortMeaning,
                                                   pool: pool, value: { $0.shortMeaning })
            guard i % 2 == 1 else { return byMeaning }
            return PracticeBuilder.choice(word, prompt: .meaning, correct: word.text,
                                          pool: pool, value: { $0.text }) ?? byMeaning
        }
        return questions.shuffled()
    }
}

// MARK: - Dersler sekmesi

struct LessonsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(\.accentInk) private var ink
    @State private var lesson: [Word] = []
    @State private var running: LessonRun?
    @State private var showPaywall = false

    private struct LessonRun: Identifiable {
        let id = UUID()
        let words: [Word]
    }

    private var doneToday: Int { model.journey.lessonsDone() }
    /// Ücretsiz sürümde günde bir ders; Premium'da sınırsız.
    private var locked: Bool { doneToday >= 1 && !premium.isActive }

    /// Ders kelimelerini yeniden seçtiren durum: gün, biten ders sayısı, seviye, kategoriler, dil.
    private var planKey: String {
        let s = model.settings
        let topics = s.orderedTopics.map(\.rawValue).joined(separator: ",")
        return "\(Journey.day(Date()))|\(doneToday)|\(s.level.rawValue)|\(topics)|\(s.pair)|\(premium.isActive)"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    weekStrip
                    todayCard
                    if !model.journey.dueReviews().isEmpty {
                        reviewCard
                    }
                    steps
                }
                .padding(20)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Dersler")
        }
        .task(id: planKey) {
            lesson = LessonPlan.words(settings: model.settings, journey: model.journey, store: model.store)
        }
        .fullScreenCover(item: $running) { run in
            LessonSessionView(words: run.words)
                .environmentObject(model)
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView(highlight: String(localized: "Günde bir ders ücretsiz; ek dersler Premium'a özel"))
                .environmentObject(premium)
        }
    }

    // MARK: Hafta

    private var weekStrip: some View {
        let days = Self.currentWeek()
        let count = days.filter { model.journey.lessonsDone(on: $0) > 0 }.count
        return VStack(spacing: 12) {
            HStack(spacing: 0) {
                ForEach(days, id: \.self) { date in
                    let done = model.journey.lessonsDone(on: date) > 0
                    let today = Calendar.current.isDateInToday(date)
                    VStack(spacing: 6) {
                        Text(date.formatted(.dateTime.weekday(.narrow)))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(today ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                        ZStack {
                            Circle()
                                .fill(done ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.secondary.opacity(0.15)))
                            if done {
                                Image(systemName: "checkmark")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(ink)
                            }
                        }
                        .frame(width: 34, height: 34)
                        .overlay {
                            if today && !done {
                                Circle().strokeBorder(.tint, lineWidth: 2)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            Text(count == 0 ? String(localized: "Bu hafta henüz ders yok. Bugün başla!")
                            : String(localized: "Bu hafta \(count) gün ders yaptın"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// Bu haftanın günleri (haftanın ilk günü telefonun ayarına göre).
    private static func currentWeek(now: Date = Date()) -> [Date] {
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? calendar.startOfDay(for: now)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    // MARK: Bugünün dersi

    private var todayCard: some View {
        let topic = lesson.first?.topic ?? .daily
        return ZStack(alignment: .bottomLeading) {
            ThemedBackground(theme: model.settings.activeTheme, topic: topic, symbolSize: 120, scrim: 0.25)
            LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.65)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 12) {
                (doneToday == 0 ? Text("Bugünün dersi") : Text("Ders \(doneToday + 1)"))
                    .font(.caption.weight(.bold))
                    .textCase(.uppercase)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.ultraThinMaterial, in: Capsule())
                (doneToday == 0 ? Text("\(lesson.count) yeni kelime") : Text("Bugünkü dersi bitirdin"))
                    .font(.title.weight(.bold))
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.85))
                if !lesson.isEmpty {
                    wordChips
                }
                startButton
            }
            .foregroundStyle(.white)
            .padding(20)
        }
        .frame(minHeight: 300)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .environment(\.colorScheme, .dark)
    }

    private var subtitle: String {
        if lesson.isEmpty { return String(localized: "Bu seviye ve kategorilerde kelime bulunamadı.") }
        let topics = Array(Set(lesson.map(\.topic))).sorted { $0.rawValue < $1.rawValue }.map(\.shortTitle)
        let list = topics.joined(separator: " · ")
        if doneToday == 0 { return String(localized: "\(list) · yaklaşık 3 dakika") }
        return String(localized: "Sıradaki derste: \(list)")
    }

    /// Kelimeler tek satıra sığmazsa iki satıra bölünür.
    private var wordChips: some View {
        let count = lesson.count
        let split = min(3, count)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { chipRow(0..<count) }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) { chipRow(0..<split) }
                HStack(spacing: 6) { chipRow(split..<count) }
            }
        }
    }

    private func chipRow(_ range: Range<Int>) -> some View {
        ForEach(lesson[range.clamped(to: 0..<lesson.count)], id: \.id) { word in
            Text(word.text)
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.white.opacity(0.18), in: Capsule())
        }
    }

    @ViewBuilder
    private var startButton: some View {
        if lesson.isEmpty {
            EmptyView()
        } else if locked {
            Button {
                showPaywall = true
            } label: {
                HStack {
                    Text("Bir ders daha")
                    PremiumBadge()
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.accent)
            Text("Yarın yeni ders seni bekliyor.")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.8))
        } else {
            Button {
                running = LessonRun(words: lesson)
            } label: {
                Label(doneToday == 0 ? String(localized: "Derse başla") : String(localized: "Bir ders daha"),
                      systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.accent)
        }
    }

    // MARK: Tekrar ve nasıl çalışır

    private var reviewCard: some View {
        let due = model.journey.dueReviews().count
        return Button {
            model.tab = .practice
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 44, height: 44)
                    .background(.tint.opacity(0.14), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tekrar zamanı")
                        .font(.headline)
                    Text("\(due) kelimenin tekrarı geldi. Pratik → Tekrar")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
            }
            .padding(16)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Nasıl çalışır?")
                .font(.headline)
            stepRow("rectangle.on.rectangle.angled", "Kartlarla öğren", "Her kelimenin anlamı, örnek cümlesi ve okunuşu")
            stepRow("checklist", "Mini testle pekiştir", "Beş kısa soru; bilemediklerin tekrar kutusuna girer")
            stepRow("calendar.badge.clock", "Zamanında tekrar et", "Öğrendiklerin unutmadan önce tekrar karşına çıkar")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func stepRow(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Ders akışı

/// Bir ders: kartlar → mini test → sonuç.
struct LessonSessionView: View {
    let words: [Word]

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var phase: Phase = .learn
    @State private var card = 0
    @State private var questions: [ChoiceQuestion] = []
    @State private var index = 0
    @State private var picked: Int?
    @State private var correct = 0
    @State private var missed: [Word] = []
    @State private var gained = 0
    @State private var tick = 0
    @State private var lastRight = false

    private enum Phase {
        case learn, quiz, done
    }

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .learn:
                    learnView
                case .quiz:
                    if questions.indices.contains(index) {
                        quizView(questions[index])
                    }
                case .done:
                    doneView
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                ZStack {
                    Color(.systemGroupedBackground)
                    Rectangle()
                        .fill(.tint.opacity(0.12))
                        .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .center))
                }
                .ignoresSafeArea()
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Kapat")
                }
            }
        }
        .themeAccent(model.settings.activeTheme)
        .sensoryFeedback(trigger: tick) { _, _ in lastRight ? .success : .error }
        .onAppear {
            if questions.isEmpty {
                questions = LessonPlan.quiz(words, native: model.settings.nativeLanguage, store: model.store)
            }
        }
    }

    private var title: String {
        switch phase {
        case .learn: return String(localized: "Öğren")
        case .quiz: return String(localized: "Mini test")
        case .done: return String(localized: "Ders tamam")
        }
    }

    // MARK: Kartlar

    @ViewBuilder
    private var learnView: some View {
        if words.indices.contains(card) {
            let word = words[card]
            VStack(spacing: 18) {
                HStack(spacing: 6) {
                    ForEach(words.indices, id: \.self) { i in
                        Capsule()
                            .fill(i <= card ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.secondary.opacity(0.2)))
                            .frame(height: 5)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Kart \(card + 1) / \(words.count)")
                Spacer(minLength: 0)
                VStack(spacing: 12) {
                    Text(verbatim: word.posLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.secondary.opacity(0.12), in: Capsule())
                    Text(word.text)
                        .font(.system(size: 42, weight: .bold, design: .serif))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.5)
                    if let reading = word.readingLine {
                        Text(reading)
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    SpeakButton(word: word)
                    Divider()
                        .padding(.vertical, 4)
                    Text(word.meaning)
                        .font(.title3.weight(.semibold))
                        .multilineTextAlignment(.center)
                    if !word.example.isEmpty {
                        VStack(spacing: 4) {
                            Text(word.example)
                                .italic()
                            if !word.exampleMeaning.isEmpty {
                                Text(word.exampleMeaning)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .font(.callout)
                        .multilineTextAlignment(.center)
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                .id(word.id)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                        removal: .move(edge: .leading).combined(with: .opacity)))
                Spacer(minLength: 0)
                HStack(spacing: 12) {
                    if card > 0 {
                        Button {
                            withAnimation(.easeInOut(duration: 0.25)) { card -= 1 }
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.headline)
                                .frame(width: 52, height: 52)
                                .background(Color(.secondarySystemGroupedBackground), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Önceki kart")
                    }
                    Button {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            if card + 1 < words.count {
                                card += 1
                            } else {
                                phase = questions.isEmpty ? .done : .quiz
                                if questions.isEmpty { finish() }
                            }
                        }
                    } label: {
                        Text(card + 1 < words.count ? "Sonraki" : "Teste geç")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.accent)
                }
            }
        }
    }

    // MARK: Mini test

    private func quizView(_ question: ChoiceQuestion) -> some View {
        VStack(spacing: 20) {
            HStack(spacing: 12) {
                ProgressView(value: Double(index), total: Double(max(questions.count, 1)))
                Text("\(index + 1)/\(questions.count)")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
            Spacer(minLength: 0)
            VStack(spacing: 8) {
                switch question.prompt {
                case .meaning:
                    Text("Hangi kelime?")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(question.word.shortMeaning)
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .minimumScaleFactor(0.5)
                default:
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
                }
            }
            .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
            VStack(spacing: 10) {
                ForEach(Array(question.options.enumerated()), id: \.offset) { i, option in
                    OptionButton(text: option, mark: mark(i, question)) { choose(i, question) }
                }
            }
            if let picked, picked != question.answer {
                Button(action: advance) {
                    Text(index + 1 < questions.count ? "Devam" : "Sonucu gör")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.accent)
            }
        }
        .id(question.id)
        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
    }

    private func mark(_ i: Int, _ question: ChoiceQuestion) -> OptionButton.Mark {
        guard let picked else { return .idle }
        if i == question.answer { return .right }
        if i == picked { return .wrong }
        return .dimmed
    }

    private func choose(_ i: Int, _ question: ChoiceQuestion) {
        guard picked == nil else { return }
        picked = i
        lastRight = i == question.answer
        tick += 1
        if lastRight {
            correct += 1
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(600))
                advance()
            }
        } else {
            missed.append(question.word)
        }
    }

    private func advance() {
        withAnimation(.easeInOut(duration: 0.25)) {
            picked = nil
            if index + 1 < questions.count {
                index += 1
            } else {
                finish()
                phase = .done
            }
        }
    }

    /// Ders biter: kelimeler gökyüzüne ve tekrar kutusuna, test sonucu ve ders XP'si işlenir.
    private func finish() {
        let before = model.journey.xp
        for word in words {
            model.record(.learn(word.id))
        }
        if !questions.isEmpty {
            model.record(.practice(correct: correct, total: questions.count))
        }
        for word in missed {
            model.missed(word)
        }
        model.record(.lesson)
        gained = model.journey.xp - before
    }

    // MARK: Sonuç

    private var doneView: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(.tint)
                    .frame(width: 120, height: 120)
                    .background(.tint.opacity(0.14), in: Circle())
                    .padding(.top, 12)
                Text("Ders tamam!")
                    .font(.title.weight(.bold))
                HStack(spacing: 12) {
                    if !questions.isEmpty {
                        stat("\(correct)/\(questions.count)", "doğru", "checkmark.circle.fill")
                    }
                    stat("+\(gained)", "XP", "sparkles")
                    stat("\(words.count)", "\(words.count) yeni yıldız (birim)", "star.fill")
                }
                VStack(spacing: 0) {
                    ForEach(words, id: \.id) { word in
                        HStack(alignment: .firstTextBaseline) {
                            Text(word.text)
                                .font(.body.weight(.semibold))
                            Spacer(minLength: 12)
                            Text(word.shortMeaning)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.trailing)
                            if missed.contains(where: { $0.id == word.id }) {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .foregroundStyle(.orange)
                                    .accessibilityLabel("Tekrar kutusunda")
                            }
                        }
                        .padding(.vertical, 10)
                        if word.id != words.last?.id {
                            Divider()
                        }
                    }
                }
                .padding(.horizontal, 16)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                (missed.isEmpty ? Text("Hepsini bildin! Yarın tekrar karşına çıkacaklar.")
                                : Text("Bilemediklerin tekrar kutusunda; yarın yeniden sorulacak."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button {
                    dismiss()
                } label: {
                    Text("Bitti")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.accent)
            }
        }
        .scrollIndicators(.hidden)
    }

    private func stat(_ value: String, _ label: LocalizedStringKey, _ symbol: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .foregroundStyle(.tint)
            Text(verbatim: value)
                .font(.title3.weight(.bold))
                .monospacedDigit()
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
