import SwiftUI

// MARK: - Paket görünümü

/// Sınav paketlerinin renkleri (yalnızca uygulamada; ios/Shared'da SwiftUI yok).
/// Her paketin kendi gradyanı var: YDS lacivert–turkuaz, YDT turuncu–pembe, IELTS kırmızı–mor.
struct ExamStyle {
    let pack: ExamPack

    var colors: [Color] {
        switch pack {
        case .yds: return [Color(red: 0.16, green: 0.24, blue: 0.72), Color(red: 0.07, green: 0.60, blue: 0.70)]
        case .ydt: return [Color(red: 0.98, green: 0.47, blue: 0.20), Color(red: 0.89, green: 0.24, blue: 0.52)]
        case .ielts: return [Color(red: 0.80, green: 0.13, blue: 0.32), Color(red: 0.43, green: 0.21, blue: 0.80)]
        }
    }

    var gradient: LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Düğme ve halka rengi: gradyanın koyu ucu.
    var tint: Color { colors[0] }
    /// İkinci renk: ilerleme çubukları ve tikler.
    var glow: Color { colors[1] }
}

/// Paketin rozeti: gradyanlı yuvarlak kare içinde paketin simgesi.
struct ExamBadge: View {
    let pack: ExamPack
    var size: CGFloat = 56

    var body: some View {
        let style = ExamStyle(pack: pack)
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                .fill(style.gradient)
            RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                .strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
            Image(systemName: pack.symbol)
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: style.tint.opacity(0.35), radius: size * 0.15, y: size * 0.06)
        .accessibilityHidden(true)
    }
}

/// İlerleme halkası (0…1).
struct ExamRing: View {
    let fraction: Double
    var lineWidth: CGFloat = 8
    var track: Color = Color.white.opacity(0.25)
    var fill: AnyShapeStyle = AnyShapeStyle(Color.white)

    var body: some View {
        ZStack {
            Circle()
                .stroke(track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0, min(1, fraction)))
                .stroke(fill, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .animation(.spring(response: 0.6, dampingFraction: 0.8), value: fraction)
        .accessibilityHidden(true)
    }
}

/// Yüzde, arayüz dilinin biçimiyle ("%40").
private func percentText(_ fraction: Double) -> String {
    fraction.formatted(.percent.precision(.fractionLength(0)).locale(Locale.ui))  // l10n-ignore
}

/// İlerlemeye göre kısa, tatlı bir motivasyon cümlesi.
private func cheerLine(_ progress: ExamProgress) -> String {
    let size = ExamPlan.sessionSize
    let fraction = progress.fraction
    if progress.learned == 0 { return String(localized: "İlk bölümle başla: günde \(size) kelime yeter.") }
    if fraction < 0.25 { return String(localized: "Güzel başlangıç! Her bölüm seni sınava bir adım yaklaştırıyor.") }
    if fraction < 0.5 { return String(localized: "Harika gidiyorsun, böyle devam!") }
    if fraction < 0.75 { return String(localized: "Yarıyı geçtin! Bitiş çizgisi göründü.") }
    if fraction < 1 { return String(localized: "Çok az kaldı, son düzlüktesin!") }
    return String(localized: "Paketi bitirdin! Testlerle taze tut.")
}

// MARK: - Sınav ekranı

/// Sınav paketi: tam ekran, pakete özel renklerde. Üstte paket ve ilerleme, "Devam et" ile sıradaki
/// bölüm; altta üniteler ve 20'lik bölümleri (kilitli bölüm Premium'a özel). Bölüme dokununca kelime
/// listesi, çalışma oturumu, bölüm testi ve eş anlamlı testi.
struct ExamView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(\.dismiss) private var dismiss
    @State private var pack: ExamPack
    @State private var path: [ExamSet] = []
    @State private var showPaywall = false
    @State private var paywallNote: String?

    /// - Parameter pack: Açılacak paket; verilmezse YDS / YÖKDİL.
    init(pack: ExamPack? = nil) {
        _pack = State(initialValue: pack ?? .yds)
    }

    private var style: ExamStyle { ExamStyle(pack: pack) }

    /// Paketin üniteleri. WordStore önbellekli okur; ilk karede de dolu gelir (boş durum yanıp sönmez).
    private var units: [ExamUnit] { model.store.examUnits(pack) }

    var body: some View {
        let units = self.units
        let next = ExamPlan.nextSet(pack, store: model.store, journey: model.journey, settings: model.settings)
        return NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 18) {
                    hero(next: next)
                    if units.isEmpty {
                        ContentUnavailableView("Bu paket henüz hazır değil", systemImage: "graduationcap",
                                               description: Text("Bu sürümde paketin kelimeleri bulunamadı."))
                            .padding(.top, 24)
                    } else {
                        HStack {
                            Text("Üniteler")
                                .font(.title3.weight(.bold))
                            Spacer()
                        }
                        .padding(.top, 4)
                        ForEach(Array(units.enumerated()), id: \.element.id) { offset, unit in
                            unitCard(unit, n: offset + 1, next: next)
                        }
                        if !model.isPremium {
                            premiumCard
                        }
                    }
                    ExamTrademarkNote()
                        .padding(.top, 6)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .background(backdrop)
            .navigationTitle(pack.shortTitle)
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
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Picker("Sınav paketi", selection: $pack) {
                            ForEach(ExamPack.allCases) { item in
                                Label(item.title, systemImage: item.symbol)
                                    .tag(item)
                            }
                        }
                    } label: {
                        Label("Paketi değiştir", systemImage: "arrow.left.arrow.right.circle")
                    }
                }
            }
            .navigationDestination(for: ExamSet.self) { set in
                ExamSetView(set: set, n: set.index + 1, unitTitle: unitTitle(of: set))
            }
        }
        .tint(style.tint)
        .environment(\.accentInk, .white)
        .overlay(alignment: .top) { ToastOverlay() }
        .onChange(of: pack) { _, value in
            path = []
            model.settings.exam = value
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView(highlight: paywallNote)
                .environmentObject(premium)
                .environmentObject(model)
        }
    }

    // MARK: Parçalar

    /// Üstte paketin renginde hafif bir ışık, aşağıda sade zemin.
    private var backdrop: some View {
        ZStack(alignment: .top) {
            Color(.systemGroupedBackground)
            style.gradient
                .frame(height: 420)
                .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
                .opacity(0.3)
        }
        .ignoresSafeArea()
    }

    private func hero(next: ExamSet?) -> some View {
        let progress = ExamPlan.progress(model.store.examWords(pack), journey: model.journey, settings: model.settings)
        let done = progress.learned
        let total = progress.total
        let count = progress.mastered
        return VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: pack.symbol)
                    .font(.system(size: 24, weight: .bold))
                    .frame(width: 54, height: 54)
                    .background(Color.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Sınav paketi")
                        .font(.caption.weight(.bold))
                        .textCase(.uppercase)
                        .foregroundStyle(Color.white.opacity(0.8))
                    Text(pack.title)
                        .font(.title.weight(.heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(pack.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Color.white.opacity(0.85))
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 18) {
                ZStack {
                    ExamRing(fraction: progress.fraction, lineWidth: 10)
                    if progress.fraction >= 1 {
                        Image(systemName: "trophy.fill")
                            .font(.title.weight(.bold))
                    } else {
                        Text(verbatim: percentText(progress.fraction))
                            .font(.title3.weight(.heavy))
                            .monospacedDigit()
                    }
                }
                .frame(width: 92, height: 92)
                VStack(alignment: .leading, spacing: 8) {
                    Label(String(localized: "\(done) / \(total) kelime öğrenildi"), systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                    Label(String(localized: "\(count) kelimede ustalaştın"), systemImage: "star.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(Color.white.opacity(0.85))
                    Text(cheerLine(progress))
                        .font(.footnote)
                        .foregroundStyle(Color.white.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            if let next {
                let title = unitTitle(of: next)
                let n = next.index + 1
                Button {
                    open(next)
                } label: {
                    VStack(spacing: 2) {
                        Label("Devam et", systemImage: "play.fill")
                            .font(.headline)
                        Text("Sıradaki: \(title) · Bölüm \(n)")
                            .font(.caption)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .opacity(0.8)
                    }
                    .foregroundStyle(style.tint)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            } else if progress.fraction < 1 && !model.isPremium && !units.isEmpty {
                // Ücretsiz bölüm bitti; gerisi Premium.
                Button {
                    openPaywall()
                } label: {
                    HStack {
                        Text("Sonraki bölümleri aç")
                        PremiumBadge()
                    }
                    .font(.headline)
                    .foregroundStyle(style.tint)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .background {
            ZStack(alignment: .topTrailing) {
                style.gradient
                Image(systemName: pack.symbol)
                    .font(.system(size: 170, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.09))
                    .rotationEffect(.degrees(-12))
                    .offset(x: 40, y: -30)
                Circle()
                    .fill(Color.white.opacity(0.08))
                    .frame(width: 220, height: 220)
                    .offset(x: -230, y: 170)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: style.tint.opacity(0.3), radius: 18, y: 8)
        .padding(.top, 8)
    }

    private func unitCard(_ unit: ExamUnit, n: Int, next: ExamSet?) -> some View {
        let progress = ExamPlan.progress(unit.words, journey: model.journey, settings: model.settings)
        let finished = progress.fraction >= 1
        let done = progress.learned
        let total = progress.total
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: unit.kind.symbol)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(style.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Ünite \(n)")
                        .font(.caption.weight(.bold))
                        .textCase(.uppercase)
                        .foregroundStyle(.secondary)
                    Text(unit.kind.title)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Text(unit.level.title)
                        Text(verbatim: "·")
                        Text(verbatim: unit.level.cefr)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                ZStack {
                    ExamRing(fraction: progress.fraction, lineWidth: 5,
                             track: Color.secondary.opacity(0.15), fill: AnyShapeStyle(style.gradient))
                    if finished {
                        Image(systemName: "checkmark")
                            .font(.footnote.weight(.heavy))
                            .foregroundStyle(style.glow)
                            .symbolEffect(.bounce, value: finished)
                    }
                }
                .frame(width: 38, height: 38)
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(Text("\(done) / \(total) kelime"))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 62), spacing: 10)], alignment: .leading, spacing: 12) {
                ForEach(unit.sets) { set in
                    setNode(set, isNext: set.id == next?.id)
                }
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    /// Bölüm düğümü: ilerleme halkası, bitince tik, kilitliyse kilit; sıradaki bölüm çerçeveli.
    private func setNode(_ set: ExamSet, isNext: Bool) -> some View {
        let fraction = ExamPlan.progress(set.words, journey: model.journey, settings: model.settings).fraction
        let finished = fraction >= 1
        let locked = !model.settings.allows(set)
        let n = set.index + 1
        return Button {
            open(set)
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(finished ? AnyShapeStyle(style.gradient) : AnyShapeStyle(Color(.tertiarySystemGroupedBackground)))
                    if !finished && fraction > 0 {
                        ExamRing(fraction: fraction, lineWidth: 4, track: .clear, fill: AnyShapeStyle(style.gradient))
                            .padding(2)
                    }
                    if locked {
                        Image(systemName: "lock.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.secondary)
                    } else if finished {
                        Image(systemName: "checkmark")
                            .font(.headline.weight(.heavy))
                            .foregroundStyle(.white)
                            .symbolEffect(.bounce, value: finished)
                    } else {
                        Text(verbatim: "\(n)")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(isNext ? style.tint : Color.primary)
                    }
                }
                .frame(width: 52, height: 52)
                .overlay {
                    if isNext {
                        Circle()
                            .strokeBorder(style.tint, lineWidth: 2)
                            .padding(-5)
                    }
                }
                .padding(5)
                Text("Bölüm \(n)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isNext ? style.tint : Color.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue(locked ? String(localized: "Premium'a özel") : percentText(fraction))
    }

    private var premiumCard: some View {
        Button {
            openPaywall()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "crown.fill")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(WordTheme.rose.gradient(for: .love), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Paketin tamamı Premium'la açılır")
                        .font(.subheadline.weight(.bold))
                    Text("İlk bölüm ve testleri herkese ücretsiz; diğer bölümler Premium'da.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: Eylemler

    private func unitTitle(of set: ExamSet) -> String {
        units.first(where: { $0.index == set.unit })?.kind.title ?? ""
    }

    private func open(_ set: ExamSet) {
        if model.settings.allows(set) {
            path.append(set)
        } else {
            openPaywall()
        }
    }

    private func openPaywall() {
        paywallNote = String(localized: "\(pack.title) paketinin tamamı Premium'a özel")
        showPaywall = true
    }
}

// MARK: - Bölüm ekranı

/// Bir bölüm: kelime listesi (tür, anlam, eş anlamlılar, örnek, seslendirme) ve üç çalışma yolu.
private struct ExamSetView: View {
    let set: ExamSet
    let n: Int
    let unitTitle: String

    @EnvironmentObject private var model: AppModel
    @State private var run: ExamRun?
    /// Oturumdan önce bölüm bitmiş miydi? (Bitince küçük kutlama.)
    @State private var wasFinished = false
    @State private var celebrate = false
    @State private var cheerTick = 0

    private struct ExamRun: Identifiable {
        let id = UUID()
        let words: [Word]
        let kind: LessonSessionView.Kind
        let questions: [ChoiceQuestion]?
    }

    private var style: ExamStyle { ExamStyle(pack: set.pack) }
    private var hasSynonyms: Bool { self.set.words.contains { !$0.synonyms.isEmpty } }

    var body: some View {
        let progress = ExamPlan.progress(set.words, journey: model.journey, settings: model.settings)
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header(progress)
                if celebrate {
                    celebration
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
                actions
                Text("Kelimeler")
                    .font(.title3.weight(.bold))
                    .padding(.top, 4)
                wordList
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle(String(localized: "Bölüm \(n)"))
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success, trigger: cheerTick)
        .fullScreenCover(item: $run, onDismiss: checkFinished) { item in
            LessonSessionView(words: item.words, kind: item.kind, questions: item.questions)
                .environmentObject(model)
        }
    }

    private func header(_ progress: ExamProgress) -> some View {
        let done = progress.learned
        let total = progress.total
        return HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(unitTitle)
                    .font(.caption.weight(.bold))
                    .textCase(.uppercase)
                    .foregroundStyle(Color.white.opacity(0.8))
                Text("Bölüm \(n)")
                    .font(.title.weight(.heavy))
                Text("\(done) / \(total) kelime öğrenildi")
                    .font(.subheadline)
                    .foregroundStyle(Color.white.opacity(0.85))
            }
            Spacer(minLength: 0)
            ZStack {
                ExamRing(fraction: progress.fraction, lineWidth: 8)
                if progress.fraction >= 1 {
                    Image(systemName: "checkmark")
                        .font(.title2.weight(.heavy))
                } else {
                    Text(verbatim: percentText(progress.fraction))
                        .font(.subheadline.weight(.heavy))
                        .monospacedDigit()
                }
            }
            .frame(width: 70, height: 70)
        }
        .foregroundStyle(.white)
        .padding(20)
        .background(style.gradient, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
    }

    private var celebration: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.title2.weight(.bold))
                .foregroundStyle(style.gradient)
                .symbolEffect(.bounce, value: cheerTick)
            VStack(alignment: .leading, spacing: 2) {
                Text("Bölüm tamam!")
                    .font(.headline)
                Text("Bu bölümdeki bütün kelimeleri öğrendin. Testle pekiştirmeyi unutma.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(style.glow.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(style.glow.opacity(0.4), lineWidth: 1))
    }

    // MARK: Çalışma yolları

    private var actions: some View {
        let study = ExamPlan.session(set, journey: model.journey, settings: model.settings)
        let count = study.count
        let total = ExamPlan.testLength
        let synonymFirst = set.pack == .yds
        return VStack(spacing: 10) {
            actionRow(symbol: "rectangle.on.rectangle.angled",
                      title: String(localized: "Çalış"),
                      detail: String(localized: "\(count) kelime: kartlar ve mini test"),
                      badge: nil, prominent: true, enabled: !study.isEmpty) {
                // Mini test burada kurulur: şıklar yalnızca izinli bölümlerden (kilitli kelime görünmesin).
                let questions = ExamPlan.studyQuiz(study, set: set, store: model.store, settings: model.settings)
                start(words: study, kind: .study, questions: questions)
            }
            if synonymFirst && hasSynonyms {
                synonymRow(total: total, badge: String(localized: "YDS'de sık çıkar"))
            }
            actionRow(symbol: "checklist",
                      title: String(localized: "Bölüm testi"),
                      detail: String(localized: "En çok \(total) soru: anlam, kelime ve eş anlamlı"),
                      badge: nil, prominent: false, enabled: true) {
                let questions = ExamPlan.test(set, store: model.store, settings: model.settings)
                start(words: questions.map(\.word), kind: .test, questions: questions)
            }
            if !synonymFirst && hasSynonyms {
                synonymRow(total: total, badge: nil)
            }
        }
    }

    private func synonymRow(total: Int, badge: String?) -> some View {
        actionRow(symbol: "equal.circle.fill",
                  title: String(localized: "Eş anlamlı testi"),
                  detail: String(localized: "En çok \(total) soru: kelimenin eş anlamlısını bul"),
                  badge: badge, prominent: false, enabled: true) {
            let questions = ExamPlan.synonymTest(set.words, store: model.store, settings: model.settings)
            start(words: questions.map(\.word), kind: .test, questions: questions)
        }
    }

    private func actionRow(symbol: String, title: String, detail: String, badge: String?, prominent: Bool,
                           enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(prominent ? AnyShapeStyle(style.tint) : AnyShapeStyle(Color.white))
                    .frame(width: 46, height: 46)
                    .background(prominent ? AnyShapeStyle(Color.white) : AnyShapeStyle(style.gradient),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(.headline)
                        if let badge {
                            Text(badge)
                                .font(.system(size: 10, weight: .heavy))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(style.gradient, in: Capsule())
                        }
                    }
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(prominent ? AnyShapeStyle(Color.white.opacity(0.85)) : AnyShapeStyle(.secondary))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "play.fill")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(prominent ? AnyShapeStyle(Color.white) : AnyShapeStyle(.tertiary))
            }
            .foregroundStyle(prominent ? AnyShapeStyle(Color.white) : AnyShapeStyle(.primary))
            .padding(14)
            .background(prominent ? AnyShapeStyle(style.gradient) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)),
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
    }

    // MARK: Kelimeler

    private var wordList: some View {
        VStack(spacing: 0) {
            ForEach(set.words) { word in
                wordRow(word)
                if word.id != set.words.last?.id {
                    Divider()
                }
            }
        }
        .padding(.horizontal, 16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func wordRow(_ word: Word) -> some View {
        let learned = ExamPlan.isLearned(word, journey: model.journey, settings: model.settings)
        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(word.text)
                        .font(.headline)
                    Text(verbatim: word.posLabel)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.12), in: Capsule())
                    if learned {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(style.glow)
                            .accessibilityLabel("Öğrenildi")
                    }
                }
                Text(word.meaning)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                if !word.synonyms.isEmpty {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("Eş anlamlı")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(style.tint)
                        Text(verbatim: word.synonyms.joined(separator: ", "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if !word.example.isEmpty {
                    Text(verbatim: "“\(word.example)”")
                        .font(.footnote)
                        .italic()
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            SpeakButton(word: word)
        }
        .padding(.vertical, 12)
    }

    // MARK: Oturum

    private func start(words: [Word], kind: LessonSessionView.Kind, questions: [ChoiceQuestion]?) {
        wasFinished = ExamPlan.progress(set.words, journey: model.journey, settings: model.settings).fraction >= 1
        run = ExamRun(words: words, kind: kind, questions: questions)
    }

    /// Oturum kapanınca: bölüm şimdi bittiyse küçük kutlama.
    private func checkFinished() {
        let finished = ExamPlan.progress(set.words, journey: model.journey, settings: model.settings).fraction >= 1
        guard finished && !wasFinished else { return }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { celebrate = true }
        cheerTick += 1
    }
}

// MARK: - Marka notu

/// Sınav adları başka kurumların markası: paketlerin bağımsız olduğunu söyleyen küçük not
/// (sınav ekranının ve sınav seçiminin altında).
struct ExamTrademarkNote: View {
    var body: some View {
        Text("Bu paketler bağımsız olarak hazırlandı; ÖSYM, ETS, British Council, IDP ve Cambridge ile bağlantılı değildir. Sınav adları sahiplerinin markasıdır.")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }
}

// MARK: - Sınav seçimi

/// "Sınava mı hazırlanıyorsun?": paket seçimi (Dersler sekmesinden açılır).
struct ExamPickerView: View {
    let onPick: (ExamPack) -> Void

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Sınavına özel kelimeler: ünite ünite bölümler, bölüm testleri ve eş anlamlı testleri.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(ExamPack.allCases) { pack in
                        packRow(pack)
                    }
                    Text("İstediğin zaman Ayarlar → Sınav hedefi'nden değiştirebilirsin.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                    ExamTrademarkNote()
                        .padding(.top, 8)
                }
                .padding(20)
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("Sınav hedefin")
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
    }

    private func packRow(_ pack: ExamPack) -> some View {
        let count = model.store.examWords(pack).count
        let available = count > 0
        return Button {
            onPick(pack)
            dismiss()
        } label: {
            HStack(spacing: 14) {
                ExamBadge(pack: pack, size: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text(pack.title)
                        .font(.headline)
                    Text(pack.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if available {
                        Text("\(count) kelime")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(ExamStyle(pack: pack).tint)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!available)
        .opacity(available ? 1 : 0.45)
    }
}
