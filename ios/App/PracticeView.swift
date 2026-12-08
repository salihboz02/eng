import SwiftUI

/// Pratik sekmesi: aralıklı tekrar ve beş oyun.
struct PracticeView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(CoachTour.self) private var tour: CoachTour?
    @State private var active: PracticeMode?
    @State private var showPaywall = false
    @State private var favoritesRun = false

    private var remaining: Int { model.remainingUses(.practice) }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ReviewBanner(due: model.journey.dueReviews().count, boxes: boxCounts) {
                            start(.review)
                        }
                        FavoritesRow(count: model.favoriteCount) {
                            start(.quiz, favoritesOnly: true)
                        }
                        // Tur yalnız başlığı ve ilk iki oyunu gösterir (bütün liste küçük ekrana sığmaz).
                        VStack(alignment: .leading, spacing: 14) {
                            Text("Oyunlar")
                                .font(.title3.weight(.bold))
                                .padding(.top, 8)
                            ForEach(Array(PracticeMode.games.prefix(2))) { mode in
                                gameRow(mode)
                            }
                        }
                        .coachMark(.practiceGames)
                        .id(CoachMarkID.practiceGames)
                        ForEach(Array(PracticeMode.games.dropFirst(2))) { mode in
                            gameRow(mode)
                        }
                        Text(footnote)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                }
                // Uygulama turu ekran dışındaki yeri isterse ortaya kaydırılır.
                .onChange(of: tour?.scrollTarget, initial: true) { _, target in
                    guard target == .practiceGames else { return }
                    withAnimation(.easeInOut(duration: 0.35)) {
                        proxy.scrollTo(CoachMarkID.practiceGames, anchor: .center)
                    }
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Pratik")
        }
        .fullScreenCover(item: $active) { mode in
            PracticeSessionView(mode: mode)
                .environmentObject(model)
                .environmentObject(premium)
        }
        .fullScreenCover(isPresented: $favoritesRun) {
            PracticeSessionView(mode: .quiz, favoritesOnly: true)
                .environmentObject(model)
                .environmentObject(premium)
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView(highlight: String(localized: "Bugünkü \(DailyUsage.freeLimit) ücretsiz oyun turun bitti"))
                .environmentObject(premium)
        }
    }

    private func gameRow(_ mode: PracticeMode) -> some View {
        GameRow(mode: mode, locked: !premium.isActive && remaining == 0) {
            start(mode)
        }
    }

    /// Kutulardaki kelime sayıları (1…5).
    private var boxCounts: [Int] {
        var counts = Array(repeating: 0, count: 5)
        for card in model.journey.review.values {
            counts[min(max(card.box, 1), 5) - 1] += 1
        }
        return counts
    }

    private var footnote: String {
        premium.isActive
            ? String(localized: "Premium: oyunlar sınırsız. Doğru ve yanlışların görevlere ve tekrar kutularına işlenir.")
            : String(localized: "Ücretsiz sürümde günde \(DailyUsage.freeLimit) oyun turu; bugün \(remaining) tur kaldı. Tekrar herkese sınırsız.")
    }

    /// Oyunu başlatır; günlük hak mod için normal şekilde düşer.
    private func start(_ mode: PracticeMode, favoritesOnly: Bool = false) {
        // Favori yetmiyorsa hak düşmeden açılır; oturum "en az 4 kelime" uyarısını gösterir.
        if favoritesOnly && model.favoriteCount < 4 {
            favoritesRun = true
            return
        }
        if mode.isFree || model.useFeature(.practice) {
            if favoritesOnly {
                favoritesRun = true
            } else {
                active = mode
            }
        } else {
            showPaywall = true
        }
    }
}

/// Favori kelimelerle test satırı: kelime sayısı ve kısa açıklama.
private struct FavoritesRow: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 50, height: 50)
                    .background(Glow.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Favorilerim")
                        .font(.headline)
                    Text("Yalnızca favori kelimelerinle test")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Favorilerinde \(count) kelime var")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// Tekrar kartı: zamanı gelen kelime sayısı ve 5 kutunun doluluğu.
private struct ReviewBanner: View {
    let due: Int
    let boxes: [Int]
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    Image(systemName: PracticeMode.review.symbol)
                        .font(.system(size: 22, weight: .bold))
                        .frame(width: 52, height: 52)
                        .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Tekrar")
                            .font(.title3.weight(.bold))
                        Text(due > 0 ? "\(due) kelimenin tekrar zamanı geldi" : "Bugün tekrar zamanı gelen kelime yok")
                            .font(.subheadline)
                            .foregroundStyle(Color.white.opacity(0.85))
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "play.fill")
                        .font(.system(size: 16, weight: .bold))
                        .frame(width: 40, height: 40)
                        .background(Color.white.opacity(0.22), in: Circle())
                }
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(0..<5, id: \.self) { i in
                        VStack(spacing: 4) {
                            Text("\(boxes[i])")
                                .font(.caption.weight(.bold))
                                .monospacedDigit()
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(Color.white.opacity(0.3 + 0.12 * Double(i)))
                                .frame(height: barHeight(i))
                            Text("\(i + 1). kutu")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.75))
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Kutular: \(boxes.map(String.init).joined(separator: ", "))")
                Text("Doğru bildiğin kelime bir üst kutuya geçer ve daha seyrek sorulur: 1, 2, 4, 8, 16 gün.")
                    .font(.caption)
                    .foregroundStyle(Color.white.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(.white)
            .padding(18)
            .background(PracticeMode.review.gradient, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func barHeight(_ i: Int) -> CGFloat {
        let most = max(boxes.max() ?? 0, 1)
        return 6 + 40 * CGFloat(boxes[i]) / CGFloat(most)
    }
}

private struct GameRow: View {
    let mode: PracticeMode
    let locked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: mode.symbol)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 50, height: 50)
                    .background(mode.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(mode.title)
                        .font(.headline)
                    Text(mode.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if locked {
                    PremiumBadge()
                } else {
                    Image(systemName: "chevron.right")
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Oyun oturumu

/// Tam ekran oyun: soruları hazırlar, oyunu oynatır, sonucu gösterir.
struct PracticeSessionView: View {
    let mode: PracticeMode
    /// Yalnızca favori kelimelerle oyna (Pratik → Favorilerim).
    var favoritesOnly = false
    /// Sonuç bu oyun sayılsın (yol haritası: istenen oyuna kelime yetmeyince hızlı test açılır).
    var creditAs: PracticeMode? = nil
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(\.dismiss) private var dismiss
    @State private var content: PracticeContent?
    @State private var outcome: PracticeOutcome?
    @State private var gainedXP = 0
    @State private var startXP = 0
    @State private var round = 0
    @State private var showPaywall = false

    init(mode: PracticeMode, favoritesOnly: Bool = false, creditAs: PracticeMode? = nil) {
        self.mode = mode
        self.favoritesOnly = favoritesOnly
        self.creditAs = creditAs
    }

    var body: some View {
        NavigationStack {
            Group {
                if let outcome {
                    PracticeResultView(mode: mode, outcome: outcome, xp: gainedXP,
                                       onAgain: again, onDone: { dismiss() })
                } else if let content {
                    game(content)
                        .id(round)
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle(favoritesOnly ? String(localized: "Favorilerim") : mode.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Kapat")
                }
            }
        }
        .overlay(alignment: .top) { ToastOverlay() }
        .task(id: round) { prepare() }
        .sheet(isPresented: $showPaywall) {
            PaywallView(highlight: String(localized: "Bugünkü \(DailyUsage.freeLimit) ücretsiz oyun turun bitti"))
                .environmentObject(premium)
        }
    }

    @ViewBuilder
    private func game(_ content: PracticeContent) -> some View {
        switch content {
        case .choices(let questions, let note):
            ChoiceGame(mode: mode, questions: questions, note: note, onFinish: finish)
        case .letters(let puzzles):
            LetterGame(puzzles: puzzles, onFinish: finish)
        case .match(let words):
            MatchGame(words: words, onFinish: finish)
        case .empty(let message):
            ContentUnavailableView("Kelime yetmedi", systemImage: "text.book.closed",
                                   description: Text(message))
        }
    }

    private func prepare() {
        startXP = model.journey.xp
        outcome = nil
        content = PracticeBuilder.make(mode, settings: model.settings, journey: model.journey, store: model.store,
                                       favoritesOnly: favoritesOnly)
    }

    private func finish(_ result: PracticeOutcome) {
        // Tekrarda her cevap ayrı işlenir; oyunlarda tur sonunda.
        if mode != .review {
            model.record(.practice(correct: result.correct, total: result.total, mode: (creditAs ?? mode).rawValue))
        }
        gainedXP = max(0, model.journey.xp - startXP)
        outcome = result
    }

    private func again() {
        if mode.isFree || model.useFeature(.practice) {
            round += 1
        } else {
            showPaywall = true
        }
    }
}

// MARK: - Çoktan seçmeli oyunlar (hızlı test, dinle ve bul, boşluk doldur, tekrar)

private struct ChoiceGame: View {
    let mode: PracticeMode
    let questions: [ChoiceQuestion]
    let note: String?
    let onFinish: (PracticeOutcome) -> Void
    @EnvironmentObject private var model: AppModel
    @State private var index = 0
    @State private var picked: Int?
    @State private var correct = 0
    @State private var missed: [Word] = []
    @State private var tick = 0
    @State private var lastRight = false

    private var question: ChoiceQuestion { questions[min(index, questions.count - 1)] }

    var body: some View {
        VStack(spacing: 16) {
            RoundHeader(index: index, total: questions.count, correct: correct)
            if let note, index == 0, picked == nil {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Spacer(minLength: 0)
            prompt
                .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
            VStack(spacing: 10) {
                ForEach(Array(question.options.enumerated()), id: \.offset) { i, option in
                    OptionButton(text: option, mark: mark(for: i)) { choose(i) }
                }
            }
            if let picked, picked != question.answer {
                Button(action: advance) {
                    Text(index + 1 < questions.count ? "Devam" : "Sonuçları gör")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.accent)
            }
        }
        .padding(20)
        .haptic(trigger: tick) { _, _ in lastRight ? HapticEvent.success : HapticEvent.error }
        .onAppear(perform: playIfNeeded)
        .onChange(of: index) { playIfNeeded() }
    }

    @ViewBuilder
    private var prompt: some View {
        let word = question.word
        switch question.prompt {
        case .word:
            VStack(spacing: 8) {
                Text("Anlamı hangisi?")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(word.text)
                    .font(.system(size: 40, weight: .bold, design: .serif))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                if let reading = word.readingLine {
                    Text(reading)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                SpeakButton(word: word)
            }
        case .meaning:
            VStack(spacing: 8) {
                Text("Hangi kelime?")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(word.meaning)
                    .font(.system(size: 28, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                if picked != nil {
                    SpeakButton(word: word)
                }
            }
        case .audio:
            VStack(spacing: 14) {
                Text("Duyduğun kelime hangisi?")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button { model.speak(word.text, language: word.language) } label: {
                    Image(systemName: "speaker.wave.3.fill")
                        .font(.system(size: 40, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 120, height: 120)
                        .background(mode.gradient, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Tekrar dinle")
                if picked != nil {
                    Text("\(word.text) · \(word.shortMeaning)")
                        .font(.headline)
                        .multilineTextAlignment(.center)
                }
            }
        case .sentence(let sentence):
            VStack(spacing: 10) {
                Text("Boşluğa hangi kelime gelir?")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(picked == nil ? sentence : word.example)
                    .font(.system(size: 24, weight: .medium, design: .serif))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                Text(word.exampleMeaning.isEmpty ? String(localized: "İpucu: \(word.meaning)") : word.exampleMeaning)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        case .synonym:
            // Sınav paketleri: kelime gösterilir, şıklar İngilizce eş anlamlılar.
            VStack(spacing: 8) {
                Text("Eş anlamlısı hangisi?")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(word.text)
                    .font(.system(size: 40, weight: .bold, design: .serif))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                if picked != nil {
                    Text(word.shortMeaning)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                SpeakButton(word: word)
            }
        }
    }

    private func mark(for i: Int) -> OptionButton.Mark {
        guard let picked else { return .idle }
        if i == question.answer { return .right }
        return i == picked ? .wrong : .dimmed
    }

    private func choose(_ i: Int) {
        guard picked == nil else { return }
        picked = i
        let right = i == question.answer
        lastRight = right
        tick += 1
        if right {
            correct += 1
        } else {
            missed.append(question.word)
        }
        if mode == .review {
            model.review(question.word, correct: right)
        } else if !right {
            model.missed(question.word)
        }
        // Doğruysa kendiliğinden geçer; yanlışsa doğru cevabı görsün diye "Devam" bekler.
        if right {
            let current = index
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 750_000_000)
                if index == current && picked != nil { advance() }
            }
        }
    }

    private func advance() {
        if index + 1 < questions.count {
            picked = nil
            index += 1
        } else {
            onFinish(PracticeOutcome(correct: correct, total: questions.count, missed: missed))
        }
    }

    private func playIfNeeded() {
        if case .audio = question.prompt {
            model.speak(question.word.text, language: question.word.language)
        }
    }
}

/// Şık düğmesi: cevaptan sonra doğrusu yeşil, seçilen yanlış kırmızı. Seviye testi de kullanır.
struct OptionButton: View {
    enum Mark {
        case idle, right, wrong, dimmed
    }

    let text: String
    let mark: Mark
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(text)
                    .font(.body.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if mark == .right {
                    Image(systemName: "checkmark.circle.fill")
                } else if mark == .wrong {
                    Image(systemName: "xmark.circle.fill")
                }
            }
            .foregroundStyle(mark == .right || mark == .wrong ? Color.white : Color.primary)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(mark == .idle ? 0.08 : 0), lineWidth: 1)
            }
            .opacity(mark == .dimmed ? 0.45 : 1)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(mark == .idle)
        .accessibilityValue(mark == .right ? "Doğru cevap" : mark == .wrong ? "Yanlış" : "")
    }

    private var fill: Color {
        switch mark {
        case .right: return Color(red: 0.18, green: 0.68, blue: 0.40)
        case .wrong: return Color(red: 0.90, green: 0.30, blue: 0.30)
        default: return Color(.secondarySystemGroupedBackground)
        }
    }
}

/// Tur ilerlemesi ve doğru sayısı.
private struct RoundHeader: View {
    let index: Int
    let total: Int
    let correct: Int

    var body: some View {
        HStack(spacing: 12) {
            ProgressView(value: Double(index), total: Double(max(total, 1)))
            Text("\(min(index + 1, total))/\(total)")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
            Label("\(correct)", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.green)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Soru \(min(index + 1, total)) / \(total), \(correct) doğru")
    }
}

struct SpeakButton: View {
    let word: Word
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Button { model.speak(word.text, language: word.language) } label: {
            Image(systemName: "speaker.wave.2.fill")
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .background(.tint.opacity(0.12), in: Circle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
        .accessibilityLabel("Okunuşu dinle")
    }
}

// MARK: - Harfleri diz

private struct LetterGame: View {
    let puzzles: [LetterPuzzle]
    let onFinish: (PracticeOutcome) -> Void
    @EnvironmentObject private var model: AppModel
    @State private var index = 0
    @State private var chosen: [LetterPuzzle.Tile] = []
    @State private var tries = 0
    @State private var phase = Phase.playing
    @State private var correct = 0
    @State private var missed: [Word] = []
    @State private var tick = 0
    @State private var shake: CGFloat = 0

    private enum Phase {
        case playing, solved, revealed
    }

    private var puzzle: LetterPuzzle { puzzles[min(index, puzzles.count - 1)] }
    private var answerLetters: [String] { puzzle.answer.map { String($0) } }

    var body: some View {
        VStack(spacing: 18) {
            RoundHeader(index: index, total: puzzles.count, correct: correct)
            Spacer(minLength: 0)
            VStack(spacing: 8) {
                Text("Bu anlama gelen kelimeyi kur")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(puzzle.word.meaning)
                    .font(.system(size: 26, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                Text(puzzle.word.posLabel)
                    .font(.subheadline.italic())
                    .foregroundStyle(.secondary)
            }
            slots
                .modifier(Shake(amount: shake))
            Spacer(minLength: 0)
            tiles
            controls
        }
        .padding(20)
        .haptic(trigger: tick) { _, _ in phase == .solved ? HapticEvent.success : HapticEvent.error }
    }

    private var slots: some View {
        HStack(spacing: 6) {
            ForEach(0..<answerLetters.count, id: \.self) { i in
                let letter = i < chosen.count ? chosen[i].letter : (phase == .revealed ? answerLetters[i] : "")
                Text(letter)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(phase == .playing ? Color.primary : Color.white)
                    .frame(maxWidth: 40)
                    .frame(height: 48)
                    .background(slotFill(i), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .onTapGesture { removeFrom(i) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(chosen.isEmpty ? String(localized: "Boş") : chosen.map(\.letter).joined())
    }

    private var tiles: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 50, maximum: 64), spacing: 10)], spacing: 10) {
            ForEach(puzzle.tiles) { tile in
                let used = chosen.contains(tile)
                Button { add(tile) } label: {
                    Text(tile.letter)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(Color(.secondarySystemGroupedBackground),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .shadow(color: .black.opacity(0.08), radius: 2, y: 2)
                }
                .buttonStyle(.plain)
                .opacity(used ? 0.15 : 1)
                .allowsHitTesting(!used && phase == .playing)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 12) {
            if phase == .playing {
                Button(action: removeLast) {
                    Label("Sil", systemImage: "delete.left")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(chosen.isEmpty)
                Button(action: reveal) {
                    Label("Göster", systemImage: "eye")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            } else {
                Button(action: advance) {
                    Text(index + 1 < puzzles.count ? "Devam" : "Sonuçları gör")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.accent)
            }
        }
        .controlSize(.large)
    }

    private func slotFill(_ i: Int) -> AnyShapeStyle {
        switch phase {
        case .solved: return AnyShapeStyle(Color(red: 0.18, green: 0.68, blue: 0.40))
        case .revealed: return AnyShapeStyle(Color(red: 0.95, green: 0.55, blue: 0.20))
        case .playing:
            return i < chosen.count ? AnyShapeStyle(.tint.opacity(0.18)) : AnyShapeStyle(Color(.tertiarySystemFill))
        }
    }

    private func add(_ tile: LetterPuzzle.Tile) {
        guard phase == .playing, !chosen.contains(tile) else { return }
        chosen.append(tile)
        if chosen.count == puzzle.tiles.count { check() }
    }

    private func removeLast() {
        guard phase == .playing, !chosen.isEmpty else { return }
        chosen.removeLast()
    }

    private func removeFrom(_ i: Int) {
        guard phase == .playing, i < chosen.count else { return }
        chosen.removeSubrange(i...)
    }

    private func check() {
        if chosen.map(\.letter).joined() == puzzle.answer {
            phase = .solved
            correct += 1
            tick += 1
            model.speak(puzzle.word.text, language: puzzle.word.language)
            let current = index
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_100_000_000)
                if index == current && phase == .solved { advance() }
            }
        } else {
            tries += 1
            tick += 1
            withAnimation(.linear(duration: 0.4)) { shake += 1 }
            if tries >= 2 {
                reveal()
            } else {
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    if phase == .playing { chosen = [] }
                }
            }
        }
    }

    private func reveal() {
        guard phase == .playing else { return }
        phase = .revealed
        chosen = []
        missed.append(puzzle.word)
        model.missed(puzzle.word)
        model.speak(puzzle.word.text, language: puzzle.word.language)
    }

    private func advance() {
        if index + 1 < puzzles.count {
            index += 1
            chosen = []
            tries = 0
            phase = .playing
        } else {
            onFinish(PracticeOutcome(correct: correct, total: puzzles.count, missed: missed))
        }
    }
}

/// Yanlış denemede yatay sallanma.
private struct Shake: GeometryEffect {
    var amount: CGFloat

    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 8 * sin(amount * .pi * 4), y: 0))
    }
}

// MARK: - Eşleştir

private struct MatchGame: View {
    let words: [Word]
    let onFinish: (PracticeOutcome) -> Void
    @EnvironmentObject private var model: AppModel
    @State private var left: [Word] = []
    @State private var right: [Word] = []
    @State private var pickedLeft: String?
    @State private var pickedRight: String?
    @State private var matched: Set<String> = []
    @State private var flashing: Set<String> = []
    @State private var missed: Set<String> = []
    @State private var start = Date()
    @State private var tick = 0
    @State private var lastRight = false

    private enum Side {
        case left, right
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Label {
                    Text(start, style: .timer)
                        .monospacedDigit()
                } icon: {
                    Image(systemName: "stopwatch")
                }
                Spacer()
                Text("\(matched.count)/\(words.count) eşleşti")
                    .monospacedDigit()
            }
            .font(.subheadline.weight(.semibold))
            Text("Önce bir kelimeye, sonra anlamına dokun")
                .font(.footnote)
                .foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 10) {
                    ForEach(left) { word in
                        tile(word.text, id: word.id, side: .left)
                    }
                }
                VStack(spacing: 10) {
                    ForEach(right) { word in
                        tile(word.shortMeaning, id: word.id, side: .right)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .onAppear {
            guard left.isEmpty else { return }
            left = words.shuffled()
            right = words.shuffled()
            start = Date()
        }
        // Doğru çift: .success; yanlış eşleşme: .error.
        .haptic(trigger: tick) { _, _ in lastRight ? HapticEvent.success : HapticEvent.error }
    }

    private func tile(_ text: String, id: String, side: Side) -> some View {
        let done = matched.contains(id)
        let picked = (side == .left ? pickedLeft : pickedRight) == id
        let wrong = flashing.contains(key(id, side))
        let font: Font = side == .left ? Font.system(.body, design: .serif).weight(.bold)
                                       : Font.subheadline.weight(.semibold)
        return Button { tap(id, side: side) } label: {
            Text(text)
                .font(font)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 60)
                .foregroundStyle(wrong ? Color.white : Color.primary)
                .background(fill(done: done, picked: picked, wrong: wrong),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(picked ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.clear), lineWidth: 2)
                }
        }
        .buttonStyle(.plain)
        .opacity(done ? 0.35 : 1)
        .allowsHitTesting(!done)
    }

    private func key(_ id: String, _ side: Side) -> String { (side == .left ? "L|" : "R|") + id }

    private func fill(done: Bool, picked: Bool, wrong: Bool) -> AnyShapeStyle {
        if wrong { return AnyShapeStyle(Color(red: 0.90, green: 0.30, blue: 0.30)) }
        if done { return AnyShapeStyle(Color(red: 0.18, green: 0.68, blue: 0.40).opacity(0.45)) }
        if picked { return AnyShapeStyle(.tint.opacity(0.15)) }
        return AnyShapeStyle(Color(.secondarySystemGroupedBackground))
    }

    private func tap(_ id: String, side: Side) {
        if side == .left {
            pickedLeft = pickedLeft == id ? nil : id
        } else {
            pickedRight = pickedRight == id ? nil : id
        }
        guard let l = pickedLeft, let r = pickedRight else { return }
        pickedLeft = nil
        pickedRight = nil
        if l == r {
            matched.insert(l)
            lastRight = true
            tick += 1
        } else {
            lastRight = false
            tick += 1
            missed.insert(l)
            let flash: Set<String> = [key(l, .left), key(r, .right)]
            flashing.formUnion(flash)
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 450_000_000)
                flashing.subtract(flash)
            }
        }
        if matched.count == words.count {
            let seconds = Int(Date().timeIntervalSince(start))
            let missedWords = words.filter { missed.contains($0.id) }
            missedWords.forEach { model.missed($0) }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 500_000_000)
                onFinish(PracticeOutcome(correct: words.count - missedWords.count, total: words.count,
                                         missed: missedWords, seconds: seconds))
            }
        }
    }
}

// MARK: - Sonuç

private struct PracticeResultView: View {
    let mode: PracticeMode
    let outcome: PracticeOutcome
    let xp: Int
    let onAgain: () -> Void
    let onDone: () -> Void

    private var ratio: Double { Double(outcome.correct) / Double(max(outcome.total, 1)) }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .stroke(Color.primary.opacity(0.08), lineWidth: 14)
                    Circle()
                        .trim(from: 0, to: max(ratio, 0.001))
                        .stroke(mode.gradient, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("\(outcome.correct)/\(outcome.total)")
                            .font(.system(size: 40, weight: .heavy, design: .rounded))
                        Text("doğru")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 170, height: 170)
                .padding(.top, 24)
                .accessibilityElement(children: .combine)

                Text(headline)
                    .font(.title2.weight(.bold))

                HStack(spacing: 10) {
                    StatChip(symbol: "sparkles", text: "+\(xp) XP")
                    if let seconds = outcome.seconds {
                        StatChip(symbol: "stopwatch", text: String(format: "%d:%02d", seconds / 60, seconds % 60))
                    }
                }

                if !outcome.missed.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(mode == .review ? "Bunlar 1. kutuya döndü" : "Tekrar kutusuna eklendi")
                            .font(.headline)
                        ForEach(outcome.missed) { word in
                            MissedRow(word: word)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }

                VStack(spacing: 10) {
                    Button(action: onAgain) {
                        Text("Yeniden oyna")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.accent)
                    Button(action: onDone) {
                        Text("Bitti")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                .controlSize(.large)
            }
            .padding(20)
        }
    }

    private var headline: String {
        if ratio >= 1 { return String(localized: "Kusursuz!") }
        if ratio >= 0.8 { return String(localized: "Harika!") }
        if ratio >= 0.5 { return String(localized: "İyi gidiyorsun") }
        return String(localized: "Biraz daha pratik")
    }
}

private struct StatChip: View {
    let symbol: String
    let text: String

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.subheadline.weight(.bold))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
    }
}

private struct MissedRow: View {
    let word: Word
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(word.text)
                    .font(.system(.body, design: .serif).weight(.bold))
                Text(word.meaning)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button { model.speak(word.text, language: word.language) } label: {
                Image(systemName: "speaker.wave.2.fill")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("\(word.text) okunuşunu dinle")
        }
    }
}
