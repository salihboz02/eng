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
    @Environment(CoachTour.self) private var tour: CoachTour?
    @State private var lesson: [Word] = []
    @State private var running: LessonRun?
    @State private var showPaywall = false
    @State private var showExam = false
    @State private var showExamPicker = false
    /// Seçim penceresinde paket seçildi: pencere kapanınca sınav ekranı açılır.
    @State private var openExamAfterPick = false

    private struct LessonRun: Identifiable {
        let id = UUID()
        let words: [Word]
        var kind: LessonSessionView.Kind = .lesson
        var questions: [ChoiceQuestion]? = nil
    }

    private var doneToday: Int { model.journey.lessonsDone() }
    /// Arka planın kategorisi ("Kategoriye göre" temada): Bugün ekranındaki kelimeninki, sekmeler aynı görünsün.
    /// Yalnız "Kategoriye göre" temada hesaplanır; diğer temalarda kategori arka planı değiştirmez.
    private var screenTopic: Topic {
        let s = model.settings
        guard s.activeTheme == .auto else { return .daily }
        return model.store.word(at: s.wordIndex(forSlot: s.slot()), settings: s)?.topic ?? .daily
    }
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
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 18) {
                        weekStrip
                        if let exam = model.settings.activeExam, model.store.hasExam(exam) {
                            examCard(exam)
                                .coachMark(.examCard)
                                .id(CoachMarkID.examCard)
                        }
                        todayCard
                            .coachMark(.lessonsToday)
                            .id(CoachMarkID.lessonsToday)
                        if !model.journey.dueReviews().isEmpty {
                            reviewCard
                        }
                        if !model.personalPracticeWords.isEmpty {
                            personalPracticeCard
                        }
                        steps
                        // Sınav paketleri yalnızca İngilizce–Türkçe çiftinde (AppSettings.activeExam).
                        // Davet turda gösterilmez; tur adımı yalnız seçili sınavın kartı için.
                        if model.settings.activeExam == nil && model.settings.pair.isClassic {
                            examInvite
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
                // Uygulama turu ekran dışındaki yeri isterse ortaya kaydırılır.
                .onChange(of: tour?.scrollTarget, initial: true) { _, target in
                    guard let target, target == .examCard || target == .lessonsToday else { return }
                    withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo(target, anchor: .center) }
                }
            }
            // Seçili tema arka planda (Bugün ekranındaki gibi); kartlar cam zeminde.
            .themedScreen(model.settings.activeTheme, topic: screenTopic)
            .navigationTitle("Dersler")
            // Başlık ve durum çubuğu temanın cam görünümünde (açık fotoğrafta koyu, diğerlerinde beyaz).
            // Çubuk zemini sistemde kalır: en üstte saydam, kaydırınca iOS 17-18'de cam, iOS 26'da kenar bulanıklığı.
            .themedNavigationBar(model.settings.activeTheme)
        }
        .solidTabBarOverTheme()
        .task(id: planKey) {
            lesson = LessonPlan.words(settings: model.settings, journey: model.journey, store: model.store)
        }
        #if DRIVER
        // Deneme derlemesi: komutla gezme (DebugDriver.swift). Ders günlük kuralı atlanarak açılır.
        .onDriver { action in
            switch action {
            case .lessonStart:
                if lesson.isEmpty {
                    lesson = LessonPlan.words(settings: model.settings, journey: model.journey, store: model.store)
                }
                if !lesson.isEmpty { running = LessonRun(words: lesson) }
            case .close:
                running = nil
                showPaywall = false
                showExam = false
                showExamPicker = false
            default:
                break
            }
        }
        #endif
        .fullScreenCover(item: $running) { run in
            LessonSessionView(words: run.words, kind: run.kind, questions: run.questions)
                .environmentObject(model)
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView(highlight: String(localized: "Günde bir ders ücretsiz; ek dersler Premium'a özel"))
                .environmentObject(premium)
                // Sıklık sayacına sayılır (PaywallSchedule): kısa süre içinde kendiliğinden bir daha açılmasın.
                .onAppear { PaywallSchedule.recordShown() }
        }
        .fullScreenCover(isPresented: $showExam) {
            ExamView(pack: model.settings.activeExam)
                .environmentObject(model)
                .environmentObject(premium)
        }
        .sheet(isPresented: $showExamPicker, onDismiss: {
            if openExamAfterPick {
                openExamAfterPick = false
                showExam = true
            }
        }) {
            ExamPickerView { pack in
                model.settings.exam = pack
                openExamAfterPick = true
            }
            .environmentObject(model)
        }
    }

    // MARK: Sınavım

    /// Seçilen sınav paketi: adı, ilerlemesi ve "Devam et" (ExamView).
    private func examCard(_ exam: ExamPack) -> some View {
        let style = ExamStyle(pack: exam)
        let progress = ExamPlan.progress(model.store.examWords(exam), journey: model.journey, settings: model.settings)
        let done = progress.learned
        let total = progress.total
        return Button {
            showExam = true
        } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Sınavım")
                        .font(.caption.weight(.bold))
                        .textCase(.uppercase)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.2), in: Capsule())
                    Text(exam.title)
                        .font(.title2.weight(.heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text("\(done) / \(total) kelime öğrenildi")
                        .font(.subheadline)
                        .foregroundStyle(Color.white.opacity(0.85))
                    Label("Devam et", systemImage: "play.fill")
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(style.tint)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.white, in: Capsule())
                }
                Spacer(minLength: 0)
                ZStack {
                    ExamRing(fraction: progress.fraction, lineWidth: 9)
                    Image(systemName: progress.fraction >= 1 ? "trophy.fill" : exam.symbol)
                        .font(.title2.weight(.bold))
                        .accessibilityHidden(true)
                }
                .frame(width: 86, height: 86)
            }
            .foregroundStyle(.white)
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack(alignment: .topTrailing) {
                    style.gradient
                    Image(systemName: exam.symbol)
                        .font(.system(size: 130, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.08))
                        .rotationEffect(.degrees(-12))
                        .offset(x: 30, y: -24)
                }
                .accessibilityHidden(true)
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: style.tint.opacity(0.28), radius: 14, y: 6)
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("Sınav paketini açar"))
    }

    /// Sınav seçilmemişse (İngilizce–Türkçe çiftinde) küçük davet satırı.
    private var examInvite: some View {
        Button {
            showExamPicker = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "graduationcap.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 36, height: 36)
                    .background(.tint.opacity(0.14), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sınava mı hazırlanıyorsun?")
                        .font(.subheadline.weight(.semibold))
                    Text("YDS/YÖKDİL, YDT ve IELTS/TOEFL kelime paketleri")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(12)
            .screenGlass(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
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
        .screenGlass(RoundedRectangle(cornerRadius: 20, style: .continuous))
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
        let accent = model.settings.activeTheme.accent(for: topic)
        // Arka plandaki manzara kartta tekrarlanmaz: temanın renginde gradyan ve kategorinin simgesi.
        return ZStack(alignment: .bottomLeading) {
            accent
            LinearGradient(colors: [.white.opacity(0.18), .black.opacity(0.45)], startPoint: .topTrailing, endPoint: .bottomLeading)
            Image(systemName: topic.symbol)
                .font(.system(size: 150, weight: .bold))
                .foregroundStyle(.white.opacity(0.10))
                .rotationEffect(.degrees(-14))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .offset(x: 30, y: -20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 12) {
                (doneToday == 0 ? Text("Bugünün dersi") : Text("Ders \(doneToday + 1)"))
                    .font(.caption.weight(.bold))
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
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
                // Kart zaten tema renginde: düğme beyaz, yazısı tema renginde.
                startButton
                    .tint(.white)
                    .environment(\.accentInk, accent)
            }
            .foregroundStyle(.white)
            .padding(20)
        }
        .frame(minHeight: 300)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.white.opacity(0.25), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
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

    private var personalPracticeCard: some View {
        Button {
            let words = Array(model.personalPracticeWords.shuffled().prefix(5))
            guard !words.isEmpty else { return }
            let questions = LessonPlan.quiz(words, native: model.settings.nativeLanguage, store: model.store)
            running = LessonRun(words: words, kind: .study, questions: questions)
        } label: {
            Label("Kendi kelimelerimle çalış", systemImage: "bookmark")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .screenGlass(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }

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
                    .accessibilityHidden(true)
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
                    .accessibilityHidden(true)
            }
            .padding(16)
            .screenGlass(RoundedRectangle(cornerRadius: 20, style: .continuous))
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
        .screenGlass(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func stepRow(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: 28)
                .accessibilityHidden(true)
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

/// Bir ders: kartlar → mini test → sonuç. Sınav paketleri de kullanır: `.study` (kartlar → mini test,
/// günlük ders sayılmaz) ve `.test` (doğrudan verilen sorular; doğrular öğrenilir, yanlışlar tekrar kutusuna).
struct LessonSessionView: View {
    enum Kind {
        /// Dersler sekmesinin günlük dersi: ders günü (.lesson) yalnızca bunda işlenir.
        case lesson
        /// Sınav bölümünde çalışma: kartlar → mini test.
        case study
        /// Sınav bölümünde test: kartsız, doğrudan sorular.
        case test
    }

    let words: [Word]
    let kind: Kind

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
    /// Testte doğru bilinen kelimeler (gökyüzüne ve tekrar kutusuna girer).
    @State private var right: [Word] = []
    /// Oturumla gökyüzüne yeni giren kelimeler (oturumdan önce yıldızı olmayanlar).
    @State private var newStars: Set<String> = []

    private enum Phase {
        case learn, quiz, done
    }

    /// - Parameters:
    ///   - words: Kartlarda gösterilecek kelimeler (testte soruların kelimeleri).
    ///   - kind: Ders, çalışma ya da test.
    ///   - questions: Hazır sorular; verilmezse kelimelerden mini test kurulur. `.test` bunlarla başlar.
    init(words: [Word], kind: Kind = .lesson, questions: [ChoiceQuestion]? = nil) {
        self.words = words
        self.kind = kind
        _questions = State(initialValue: questions ?? [])
        _phase = State(initialValue: kind == .test ? .quiz : .learn)
    }

    /// Eş anlamlı testi mi? (Başlık için.)
    private var isSynonymTest: Bool {
        guard !questions.isEmpty else { return false }
        return questions.allSatisfy { question in
            if case .synonym = question.prompt { return true }
            return false
        }
    }

    /// Sonuç listesindeki kelimeler: testte sorulanlar, derste kartlar.
    private var resultWords: [Word] {
        kind == .test ? questions.map(\.word) : words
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
                    } else {
                        ContentUnavailableView("Soru hazırlanamadı", systemImage: "questionmark.circle",
                                               description: Text("Bu bölümde test için yeterli kelime yok."))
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
        .haptic(trigger: tick) { _, _ in lastRight ? HapticEvent.success : HapticEvent.error }
        // Kart çevirme (sonraki/önceki kart).
        .haptic(.tap, trigger: card)
        // Tamamlanan oturum kapanınca MainTabView ödeme ekranının günlük sınırını kontrol eder.
        // Oturumun içinde ödeme ekranı yok; o yüzden ayrı bir "gösterildi" denetimi gerekmez.
        .onDisappear {
            if phase == .done { model.notePaywallMoment() }
        }
        .onAppear {
            // Mini test yalnızca günlük derste burada kurulur. Sınavdaki çalışma (.study) ve test soruları
            // hazır gelir (ExamPlan, izinli bölümlerin şıkları); boş gelse de paketin tamamından kurulmaz.
            if questions.isEmpty && kind == .lesson {
                questions = LessonPlan.quiz(words, native: model.settings.nativeLanguage, store: model.store)
            }
        }
    }

    private var title: String {
        switch phase {
        case .learn:
            return String(localized: "Öğren")
        case .quiz:
            if kind != .test { return String(localized: "Mini test") }
            return isSynonymTest ? String(localized: "Eş anlamlı testi") : String(localized: "Bölüm testi")
        case .done:
            switch kind {
            case .lesson: return String(localized: "Ders tamam")
            case .study: return String(localized: "Çalışma tamam")
            case .test: return String(localized: "Test bitti")
            }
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
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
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
                case .synonym:
                    Text("Eş anlamlısı hangisi?")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(question.word.text)
                        .font(.system(size: 40, weight: .bold, design: .serif))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.5)
                    if picked != nil {
                        Text(question.word.shortMeaning)
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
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
            right.append(question.word)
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

    /// Oturum biter. Ders ve çalışmada kartlardaki kelimeler, testte yalnızca doğru bilinenler
    /// gökyüzüne ve tekrar kutusuna girer; bilinemeyenler tekrar kutusunun başına (yarın) döner.
    /// Ders günü (.lesson) yalnızca Dersler sekmesinin günlük dersinde işlenir.
    private func finish() {
        let before = model.journey.xp
        let starred = Set(model.journey.stars)
        newStars = kind == .test ? [] : Set(words.map(\.id)).subtracting(starred)
        for word in kind == .test ? right : words {
            model.record(.learn(word.id))
        }
        if !questions.isEmpty {
            model.record(.practice(correct: correct, total: questions.count))
        }
        for word in missed {
            model.missed(word)
        }
        if kind == .lesson {
            model.record(.lesson)
        }
        gained = model.journey.xp - before
    }

    /// Sonuç ekranının büyük başlığı.
    private var doneTitle: String {
        switch kind {
        case .lesson: return String(localized: "Ders tamam!")
        case .study: return String(localized: "Harika çalıştın!")
        case .test:
            if correct == questions.count { return String(localized: "Kusursuz!") }
            if correct * 10 >= questions.count * 7 { return String(localized: "Çok iyi!") }
            return String(localized: "Güzel deneme!")
        }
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
                Text(doneTitle)
                    .font(.title.weight(.bold))
                HStack(spacing: 12) {
                    if !questions.isEmpty {
                        stat("\(correct)/\(questions.count)", "doğru", "checkmark.circle.fill")
                    }
                    stat("+\(gained)", "XP", "sparkles")
                    if kind != .test && !newStars.isEmpty {
                        stat("\(newStars.count)", "\(newStars.count) yeni yıldız (birim)", "star.fill")
                    }
                }
                VStack(spacing: 0) {
                    ForEach(resultWords, id: \.id) { word in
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
                            } else if kind == .test {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                                    .accessibilityLabel("Doğru")
                            }
                        }
                        .padding(.vertical, 10)
                        if word.id != resultWords.last?.id {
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
