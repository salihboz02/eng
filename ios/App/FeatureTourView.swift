import SwiftUI

/// İlk açılışın son bölümü: kısa, kaydırmalı tanıtım turu (en çok 5 sayfa). Sıra: ilk kelime
/// kutlaması (konfeti) → ücretsiz özellikler (iki sayfa) → Premium (iki sayfa). Son sayfadaki düğme
/// ya da "Geç" `onFinish`'i çağırır; açılış ekranı ardından ödeme ekranını açar.
///
/// Sayfa başlıkları harf harf yazılır (dokununca hemen tamamlanır), özellikler başlık bitince sırayla
/// belirir. Sayılar koddan gelir (günlük haklar, oyun, rozet, tema sayısı); uydurma istatistik ya da
/// yorum yok. Simge satırı yalnızca pakette alternatif simge varsa, sınav paketleri satırı yalnızca
/// İngilizce–Türkçe çiftinde (sınav kelimeleri İngilizce–Türkçe) ve paketlerde kelime varsa çıkar.
struct FeatureTourView: View {
    /// Açılışta gösterilen ilk kelime; yoksa kutlama sayfası atlanır.
    let word: Word?
    /// Açılışta seçilen dil çifti: Premium kategorileri ve sınav satırı buna göre.
    let pair: LanguagePair
    /// Açılışta seçilen manzara: kutlama sayfasının arka planı.
    let theme: WordTheme
    /// Son sayfadaki düğme ya da "Geç".
    let onFinish: () -> Void

    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0
    /// Başlığı yazılmış, içeriği görünen sayfalar.
    @State private var revealed: Set<Int> = []
    /// Sayfaya dokununca artar: o sayfanın yazısı hemen tamamlanır.
    @State private var skipTick = 0
    /// İlk kelime kutlandı mı? (Konfeti ve başarı titreşimi bir kez.)
    @State private var celebrated = false
    @State private var confettiStart: Date?

    private var pages: [TourPage] {
        var list: [TourPage] = [.daily, .play, .unlimited, .glow]
        if word != nil { list.insert(.celebration, at: 0) }
        return list
    }

    private var page: TourPage { pages.indices.contains(index) ? pages[index] : .glow }
    private var isLast: Bool { index >= pages.count - 1 }

    var body: some View {
        ZStack {
            backdrop
            VStack(spacing: 0) {
                header
                TabView(selection: $index) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { offset, item in
                        pageView(item, at: offset)
                            .tag(offset)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                footer
            }
            if let start = confettiStart {
                TourConfetti(start: start)
                    .ignoresSafeArea()
            }
        }
        // Gece manzarası üstünde her şey koyu görünümde: beyaz yazı, koyu cam.
        .environment(\.colorScheme, .dark)
        .sensoryFeedback(.selection, trigger: index)
        .sensoryFeedback(.success, trigger: celebrated)
        .task(id: confettiStart) {
            guard confettiStart != nil else { return }
            try? await Task.sleep(for: .seconds(TourConfetti.duration))
            confettiStart = nil
        }
    }

    // MARK: - Çerçeve

    /// Sayfaya göre değişen gece manzarası: ücretsiz sayfalarda ücretsiz, Premium sayfalarında
    /// Premium manzaralar.
    private var backdrop: some View {
        ZStack {
            ThemedBackground(theme: scene, topic: .daily, symbolSize: 280, tall: true, scrim: 0)
                .id(scene)
                .transition(.opacity)
            LinearGradient(colors: [.black.opacity(0.55), .black.opacity(0.15), .black.opacity(0.75)],
                           startPoint: .top, endPoint: .bottom)
        }
        .animation(.easeInOut(duration: 0.6), value: scene)
        .ignoresSafeArea()
    }

    private var scene: WordTheme {
        switch page {
        case .celebration: return theme
        case .daily: return .galaxy
        case .play: return .blossom
        case .unlimited: return .desert
        case .glow: return .neon
        }
    }

    /// İlerleme noktaları; solda geri, sağda "Geç".
    private var header: some View {
        ZStack {
            HStack(spacing: 6) {
                ForEach(pages.indices, id: \.self) { i in
                    Capsule()
                        .fill(i <= index ? Color.white : Color.white.opacity(0.25))
                        .frame(width: i == index ? 20 : 7, height: 7)
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: index)
            .accessibilityHidden(true)
            HStack {
                if index > 0 {
                    Button { go(to: index - 1) } label: {
                        Image(systemName: "chevron.left")
                            .font(.body.weight(.semibold))
                            .frame(width: 36, height: 36)
                            .background(Material.ultraThinMaterial, in: Circle())
                    }
                    .foregroundStyle(.primary)
                    .accessibilityLabel("Geri")
                }
                Spacer()
                if !isLast {
                    Button("Geç", action: onFinish)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                        .frame(minHeight: 36)
                }
            }
        }
        .frame(height: 36)
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var footer: some View {
        Button(action: advance) {
            Text(buttonTitle)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(buttonFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .foregroundStyle(.white)
                .shadow(color: (page.isPremium ? Glow.pink : onboardingGlow).opacity(0.45), radius: 16, y: 6)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private var buttonTitle: String {
        if !isLast { return String(localized: "Devam") }
        return premium.isActive ? String(localized: "Başlayalım") : String(localized: "Premium'u keşfet")
    }

    private var buttonFill: AnyShapeStyle {
        page.isPremium ? AnyShapeStyle(WordTheme.rose.gradient(for: .love)) : AnyShapeStyle(onboardingGradient)
    }

    // MARK: - Sayfalar

    private func pageView(_ item: TourPage, at i: Int) -> some View {
        let shown = revealed.contains(i)
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                chip(for: item)
                TypewriterText(title(for: item), isActive: i == index, startDelay: 0.25,
                               completeTrigger: skipTick, onFinish: { reveal(i) })
                    .font(.system(size: 32, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .shadow(color: .black.opacity(0.35), radius: 8)
                Text(subtitle(for: item))
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .shadow(color: .black.opacity(0.35), radius: 8)
                    .opacity(shown ? 1 : 0)
                    .animation(.easeOut(duration: 0.35), value: shown)
                content(for: item, shown: shown)
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        // Sayfanın herhangi bir yerine dokununca yazı hemen tamamlanır.
        .contentShape(Rectangle())
        .onTapGesture { skipTick += 1 }
    }

    @ViewBuilder
    private func chip(for item: TourPage) -> some View {
        switch item {
        case .celebration:
            EmptyView()
        case .daily, .play:
            Label("Herkese ücretsiz", systemImage: "gift.fill")
                .font(.caption.weight(.bold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.16), in: Capsule())
        case .unlimited, .glow:
            Label {
                Text(verbatim: "\(Brand.name) Premium")
            } icon: {
                Image(systemName: "crown.fill")
            }
            .font(.caption.weight(.heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(WordTheme.rose.gradient(for: .love), in: Capsule())
        }
    }

    @ViewBuilder
    private func content(for item: TourPage, shown: Bool) -> some View {
        switch item {
        case .celebration:
            if let word {
                celebrationCard(word, shown: shown)
            }
        default:
            featureList(features(for: item), shown: shown)
            if item == .glow {
                closingNote
                    .opacity(shown ? 1 : 0)
                    .animation(.easeOut(duration: 0.4).delay(0.3), value: shown)
            }
        }
    }

    private func title(for item: TourPage) -> String {
        switch item {
        case .celebration: return String(localized: "İlk kelimeni şimdiden öğrendin!")
        case .daily: return String(localized: "Kelimeler sana gelir")
        case .play: return String(localized: "Oyna, konuş, keşfet")
        case .unlimited: return String(localized: "Premium'la sınır yok")
        case .glow: return String(localized: "Ekranların da parlasın")
        }
    }

    private func subtitle(for item: TourPage) -> String {
        switch item {
        case .celebration: return String(localized: "Harika bir başlangıç! Şimdi seni nelerin beklediğine bakalım.")
        case .daily: return String(localized: "Hiç zorlanmadan, her gün biraz daha ileri.")
        case .play: return String(localized: "Oyunla, sesinle ve kameranla öğrenmek çok eğlenceli.")
        case .unlimited: return String(localized: "Ne kadar istersen o kadar öğren.")
        case .glow: return String(localized: "Kilit ekranından ana ekrana, her şey sana özel.")
        }
    }

    // MARK: - Kutlama

    /// İlk kelime, kazanılacak XP ve gökyüzündeki ilk yıldız. Kelime açılış bitince gökyüzüne
    /// ve tekrar kutusuna girer (OnboardingView.finish → AppModel.record(.learn)).
    private func celebrationCard(_ word: Word, shown: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(verbatim: "\(pair.target.flag) \(pair.target.title)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if let xp = xpGain(for: word) {
                    Text("+\(xp) XP")
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Glow.gradient, in: Capsule())
                }
            }
            Text(word.text)
                .font(.system(size: 40, weight: .heavy, design: .serif))
                .lineLimit(2)
                .minimumScaleFactor(0.5)
            if let reading = word.readingLine {
                Text(reading)
                    .foregroundStyle(.secondary)
            }
            Text(word.meaning)
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Rectangle()
                .fill(Color.white.opacity(0.15))
                .frame(height: 1)
            HStack(spacing: 14) {
                // Genişlik yükseklikten az: tek takımyıldız ortada durur (SkyLayout).
                StarSkyView(stars: skyStars(with: word), seed: model.settings.seed)
                    .frame(width: 92, height: 100)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text("İlk yıldızın parlıyor")
                        .font(.subheadline.weight(.bold))
                    Text(skyNote)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Material.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Glow.gradient.opacity(0.7), lineWidth: 1)
        }
        .opacity(shown ? 1 : 0)
        .scaleEffect(shown || reduceMotion ? 1 : 0.92)
        .animation(.spring(response: 0.5, dampingFraction: 0.75), value: shown)
    }

    private var skyNote: String {
        let size = SkyLayout.groupSize
        return String(localized: "Öğrendiğin her kelime gökyüzünde bir yıldız olur; \(size) yıldız bir takımyıldız.")
    }

    /// Açılış bitince gökyüzü: şimdiki yıldızlar ve ilk kelime.
    private func skyStars(with word: Word) -> [String] {
        let stars = model.journey.stars
        return stars.contains(word.id) ? stars : stars + [word.id]
    }

    /// Kelime zaten yıldızsa (açılış yeniden gösterildiyse) XP gelmez; o zaman gösterilmez.
    private func xpGain(for word: Word) -> Int? {
        model.journey.stars.contains(word.id) ? nil : JourneyEvent.learn(word.id).baseXP
    }

    /// Başlık yazılınca sayfanın içeriği belirir; ilk kelime sayfasında konfeti ve başarı titreşimi.
    private func reveal(_ i: Int) {
        revealed.insert(i)
        guard pages.indices.contains(i), pages[i] == .celebration, i == index, !celebrated else { return }
        celebrated = true
        if !reduceMotion { confettiStart = Date() }
    }

    // MARK: - Özellikler

    private func featureList(_ items: [TourFeature], shown: Bool) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(Array(items.enumerated()), id: \.element.id) { offset, feature in
                TourFeatureRow(feature: feature)
                    .opacity(shown ? 1 : 0)
                    .offset(y: shown || reduceMotion ? 0 : 14)
                    .animation(rowAnimation(offset), value: shown)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Material.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.1), lineWidth: 1)
        }
        .opacity(shown ? 1 : 0)
        .animation(.easeOut(duration: 0.25), value: shown)
    }

    /// Satırlar sırayla belirir; Hareketi Azalt açıksa yalnızca hafifçe görünür olur.
    private func rowAnimation(_ offset: Int) -> Animation {
        if reduceMotion { return Animation.easeOut(duration: 0.2) }
        return Animation.spring(response: 0.5, dampingFraction: 0.85).delay(Double(offset) * 0.08)
    }

    /// Sayfadaki özellikler. Sınırlar ve sayılar koddaki değerlerden gelir.
    private func features(for item: TourPage) -> [TourFeature] {
        switch item {
        case .celebration:
            return []
        case .daily:
            let size = LessonPlan.size
            return [
                TourFeature.free(symbol: "apps.iphone", tint: .teal,
                                 title: String(localized: "Günün Kelimesi widget'ı"),
                                 detail: String(localized: "Kilit ekranında ve küçük ana ekran widget'ında: telefona her bakışında yeni bir kelime.")),
                TourFeature.free(symbol: "book.fill", tint: .orange,
                                 title: String(localized: "Her gün bir ders"),
                                 detail: String(localized: "\(size) yeni kelime, kartlar ve mini test; yaklaşık 3 dakikada biter.")),
                TourFeature.free(symbol: "flame.fill", tint: .red,
                                 title: String(localized: "Seri, XP ve rozetler"),
                                 detail: String(localized: "Serini büyüt, seviye atla, \(Badge.allCases.count) rozetin hepsini topla.")),
                TourFeature.free(symbol: "globe.europe.africa.fill", tint: .blue,
                                 title: String(localized: "\(Language.allCases.count) dil"),
                                 detail: String(localized: "Ana dilinden istediğin dile; dilini istediğin an değiştirebilirsin.")),
            ]
        case .play:
            let games = PracticeMode.games
            let list = games.map(\.title).joined(separator: ", ")
            let n: Int = AppSettings.freeFavoriteLimit
            return [
                TourFeature.free(symbol: "gamecontroller.fill", tint: .indigo,
                                 title: String(localized: "\(games.count) pratik oyunu"),
                                 detail: String(localized: "\(list). Her gün \(DailyUsage.freeLimit) tur, tekrar sınırsız.")),
                TourFeature.free(symbol: "camera.viewfinder", tint: .teal,
                                 title: String(localized: "Kamerayla kelime avı"),
                                 detail: String(localized: "Kamerayı bir nesneye tut, öğrendiğin dildeki adını gör. Günde \(DailyUsage.freeLimit) av.")),
                TourFeature.free(symbol: "mic.fill", tint: .purple,
                                 title: String(localized: "Telaffuz koçu"),
                                 detail: String(localized: "Kelimeyi sesli söyle, telefonun dinleyip puanlasın. Günde \(DailyUsage.freeLimit) deneme.")),
                TourFeature.free(symbol: "magnifyingglass", tint: .blue,
                                 title: String(localized: "Arama ve favoriler"),
                                 detail: String(localized: "Aklındaki kelimeyi bul, kalbe dokunup sakla; \(n) favoriye kadar.")),
                TourFeature.free(symbol: "square.and.arrow.up", tint: .pink,
                                 title: String(localized: "Arkadaşlarınla paylaş"),
                                 detail: String(localized: "Kelime kartların, bil bakalım soruların, gökyüzün ve rozetlerin.")),
            ]
        case .unlimited:
            let locked = model.store.topics(for: pair).filter { !$0.isFree }
            var list: [TourFeature] = []
            if !locked.isEmpty {
                list.append(TourFeature.premium(symbol: "square.grid.2x2.fill",
                                                title: String(localized: "Bütün kategorilerin kilidi açılır"),
                                                detail: locked.map(\.shortTitle).joined(separator: ", ")))
            }
            list.append(TourFeature.premium(symbol: "infinity",
                                            title: String(localized: "Günlük sınır yok"),
                                            detail: String(localized: "Dersler, oyunlar, kelime avı ve telaffuz koçu: hepsi sınırsız.")))
            if pair.isClassic && ExamPack.allCases.contains(where: { model.store.hasExam($0) }) {
                list.append(TourFeature.premium(symbol: "graduationcap.fill",
                                                title: String(localized: "Sınav paketlerinin tamamı"),
                                                detail: String(localized: "YDS/YÖKDİL, YDT ve IELTS/TOEFL: ünite ünite kelimeler, bölüm testleri ve eş anlamlı testleri.")))
            }
            list.append(TourFeature.premium(symbol: "heart.fill",
                                            title: String(localized: "Favorilerin sınırsız"),
                                            detail: String(localized: "Sevdiğin her kelimeyi sakla, hepsiyle pratik yap.")))
            return list
        case .glow:
            let count = WordTheme.allCases.filter { !$0.isFree }.count
            var list: [TourFeature] = [
                TourFeature.premium(symbol: "textformat.size",
                                    title: String(localized: "Kocaman kelimeler ana ekranında"),
                                    detail: String(localized: "Orta ve büyük Günün Kelimesi widget'ları.")),
                TourFeature.premium(symbol: "flame.fill",
                                    title: String(localized: "Serin hep gözünün önünde"),
                                    detail: String(localized: "Seri widget'ı ana ekranında ve kilit ekranında.")),
                TourFeature.premium(symbol: "paintpalette.fill",
                                    title: String(localized: "Bütün temalar senin"),
                                    detail: String(localized: "\(count) Premium tema: manzaralar, tatlı karakterler, neon ışıklar, sade tasarımlar.")),
            ]
            if Self.hasAlternateIcons {
                list.append(TourFeature.premium(symbol: "app.fill",
                                                title: String(localized: "Uygulama simgeni seç"),
                                                detail: String(localized: "Ana ekranındaki Polyglow simgesi bile sana özel olsun.")))
            }
            return list
        }
    }

    /// Son sayfanın altındaki not: neden Premium (ya da Premium zaten açıksa teşekkür).
    private var closingNote: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: premium.isActive ? "checkmark.seal.fill" : "hand.raised.fill")
                .foregroundStyle(Glow.gold)
            Text(premium.isActive ? String(localized: "Premium'un açık: bunların hepsi zaten senin!")
                                  : String(localized: "Reklam yok, takip yok. Premium, Polyglow'un büyümesine destek olur."))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4)
    }

    /// Pakette alternatif uygulama simgesi var mı? actool simgeleri Info.plist'e CFBundleAlternateIcons
    /// olarak yazar; yoksa tur bu özelliği hiç anmaz.
    private static let hasAlternateIcons: Bool = {
        guard let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any],  // l10n-ignore
              let alternates = icons["CFBundleAlternateIcons"] as? [String: Any]  // l10n-ignore
        else { return false }
        return !alternates.isEmpty
    }()

    // MARK: - Gezinme

    private func advance() {
        if isLast { onFinish() } else { go(to: index + 1) }
    }

    private func go(to page: Int) {
        withAnimation(.easeInOut(duration: 0.35)) { index = page }
    }
}

/// Turun sayfaları.
private enum TourPage: Hashable {
    case celebration, daily, play, unlimited, glow

    var isPremium: Bool { self == .unlimited || self == .glow }
}

/// Turdaki bir özellik satırı.
private struct TourFeature: Identifiable {
    let symbol: String
    let fill: AnyShapeStyle
    let title: String
    let detail: String

    var id: String { title }

    /// Ücretsiz özellik: renkli simge.
    static func free(symbol: String, tint: Color, title: String, detail: String) -> TourFeature {
        TourFeature(symbol: symbol, fill: AnyShapeStyle(tint.gradient), title: title, detail: detail)
    }

    /// Premium özellik: Premium rozetinin gül rengi.
    static func premium(symbol: String, title: String, detail: String) -> TourFeature {
        TourFeature(symbol: symbol, fill: AnyShapeStyle(WordTheme.rose.gradient(for: .love)),
                    title: title, detail: detail)
    }
}

private struct TourFeatureRow: View {
    let feature: TourFeature

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: feature.symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(feature.fill, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(feature.title)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(feature.detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Kısa konfeti patlaması: Polyglow'un ışıltı renklerinde şeritler ve parıltılar (✦). Ekranın üst
/// ortasından yukarı ve yanlara saçılır, sonra düşerek kaybolur. Hareketi Azalt açıksa gösterilmez.
private struct TourConfetti: View {
    let start: Date

    static let duration: Double = 2.6

    private struct Piece {
        let vx: Double
        let vy: Double
        let spin: Double
        let flip: Double
        let angle: Double
        let size: Double
        let color: Color
        let sparkle: Bool
    }

    /// Hep aynı tohumdan: her açılışta aynı, dengeli dağılım.
    private static let pieces: [Piece] = {
        var rng = SplitMix64(seed: 0x9E37_79B9)
        let colors: [Color] = [Glow.gold, Glow.pink, Glow.violet, .white,
                               Color(red: 0.45, green: 0.85, blue: 1.0)]
        return (0..<72).map { i -> Piece in
            // Yukarı doğru bir yelpaze: 10°–170°.
            let angle = (0.055 + rng.unit() * 0.89) * Double.pi
            let speed = 0.5 + rng.unit() * 0.6
            return Piece(vx: cos(angle) * speed * 0.65,
                         vy: -sin(angle) * speed,
                         spin: (rng.unit() - 0.5) * 12,
                         flip: 4 + rng.unit() * 8,
                         angle: rng.unit() * Double.pi,
                         size: 6 + rng.unit() * 6,
                         color: colors[i % colors.count],
                         sparkle: i % 4 == 0)
        }
    }()

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSince(start)
                guard t >= 0, t < Self.duration else { return }
                let gravity = 1.35
                let fade = min(1, (Self.duration - t) / 0.6)
                let origin = CGPoint(x: size.width * 0.5, y: size.height * 0.3)
                for piece in Self.pieces {
                    // Yanlara hız havada yavaşlar; aşağı doğru yerçekimi (ekran boyuna göre).
                    let x = origin.x + CGFloat(piece.vx * t / (1 + 0.5 * t)) * size.width
                    let y = origin.y + CGFloat(piece.vy * t + 0.5 * gravity * t * t) * size.height
                    var layer = context
                    layer.opacity = fade
                    layer.translateBy(x: x, y: y)
                    layer.rotate(by: .radians(piece.angle + piece.spin * t))
                    let s = CGFloat(piece.size)
                    if piece.sparkle {
                        layer.fill(Sparkle().path(in: CGRect(x: -s, y: -s, width: s * 2, height: s * 2)),
                                   with: .color(piece.color))
                    } else {
                        // Şerit dönerken incelip kalınlaşır (kâğıt gibi).
                        layer.scaleBy(x: 1, y: CGFloat(max(0.15, abs(cos(piece.flip * t)))))
                        layer.fill(Path(roundedRect: CGRect(x: -s / 2, y: -s / 4, width: s, height: s / 2),
                                        cornerRadius: 1.5),
                                   with: .color(piece.color))
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
