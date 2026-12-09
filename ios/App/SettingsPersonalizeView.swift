import SwiftUI

/// Kişiselleştir sekmesi: tema galerisi, görünüm, uygulama simgesi, kelime değişim aralığı,
/// kategoriler ve bildiklerim. Sekmenin kökü; kendi NavigationStack'i var. Öteki ayarlar
/// (SettingsView) sağ üstteki dişliyle bu yığına itilir (Ayarlar → Destek ve hakkında da öyle).
/// Uygulama turunun son adımı ilk tema ailesini gösterir (`CoachMarkID.personalize`).
struct SettingsPersonalizeView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(CoachTour.self) private var tour: CoachTour?
    @State private var confirmReset = false
    @State private var showPaywall = false
    @State private var paywallNote: String?
    /// Yığındaki sayfalar (Ayarlar, Destek ve hakkında).
    @State private var path: [SettingsRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in
                Form {
                    themeSection

                    appearanceSection

                    appIconSection

                    widgetSection

                    topicSection

                    Section("Bildiklerim") {
                        LabeledContent("Bildiğin kelimeler", value: "\(model.settings.known.count)")
                        Button("Bildiklerimi sıfırla", role: .destructive) { confirmReset = true }
                            .disabled(model.settings.known.isEmpty)
                    }
                }
                // Uygulama turu tema seçiciyi isterse liste başa kaydırılır.
                .onChange(of: tour?.scrollTarget, initial: true) { _, target in
                    guard target == .personalize, let first = ThemeFamily.allCases.first else { return }
                    withAnimation(.easeInOut(duration: 0.35)) {
                        proxy.scrollTo(first.id, anchor: .top)
                    }
                }
            }
            .navigationTitle("Kişiselleştir")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        path.append(.settings)
                    } label: {
                        Image(systemName: "gearshape.fill")
                    }
                    .accessibilityLabel("Ayarlar")
                }
            }
            .navigationDestination(for: SettingsRoute.self) { route in
                switch route {
                case .settings:
                    SettingsView()
                case .about:
                    // Turu tekrar izle: yığın doğrudan köke döner (sekme gizliyken onChange'e güvenilmez).
                    SettingsAboutView(popToRoot: { path.removeAll() })
                }
            }
            .confirmationDialog("Bildiğin olarak işaretlediğin tüm kelimeler tekrar gösterilecek.",
                                isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Sıfırla", role: .destructive) { model.resetKnown() }
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView(highlight: paywallNote)
                    .environmentObject(premium)
                    .environmentObject(model)
            }
        }
        // Tur başlayınca yığın köke döner: turun son adımı bu sekmenin kökündeki tema seçiciyi gösterir.
        // (Tekrar izlemede SettingsAboutView `popToRoot` ile zaten döndürür; bu ek bir güvence.)
        .onChange(of: tour?.isActive ?? false) { _, active in
            if active { path.removeAll() }
        }
        #if DRIVER
        // Deneme derlemesi: komutla gezme (DebugDriver.swift).
        .onDriver { action in
            switch action {
            case .route(let routes):
                showPaywall = false
                path = routes
            case .close:
                showPaywall = false
                confirmReset = false
                path.removeAll()
            default:
                break
            }
        }
        #endif
    }

    /// Kelimelerin geldiği dil çifti.
    private var pair: LanguagePair { model.store.effectivePair(model.settings) }

    private func openPaywall(_ note: String?) {
        paywallNote = note
        showPaywall = true
    }

    /// Tema galerisi: ailelere ayrılmış, büyük önizlemeli.
    private var themeSection: some View {
        Section {
            ForEach(ThemeFamily.allCases) { family in
                VStack(alignment: .leading, spacing: 10) {
                    Label(family.title, systemImage: family.symbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(family.themes) { theme in
                                let locked = !premium.isActive && !theme.isFree
                                ThemeTile(theme: theme,
                                          selected: model.settings.activeTheme == theme,
                                          locked: locked) {
                                    if locked {
                                        openPaywall(String(localized: "\(theme.title) teması Premium'a özel"))
                                    } else {
                                        model.settings.theme = theme
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 4)
                        .padding(.trailing, 16)
                    }
                }
                // Uygulama turu ilk aileyi (galerinin başı) gösterir.
                .coachMark(.personalize, enabled: family == ThemeFamily.allCases.first)
                .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 0))
            }
        } header: {
            Text("Tema")
        } footer: {
            Text("Uygulamanın arka planında, ana ekran widget'ında ve paylaşım kartında görünür. Her widget'a ayrı tema da verebilirsin: widget'a basılı tut → **Widget'ı Düzenle**. Kilit ekranı widget'larını iOS tek renk gösterir.")
        }
    }

    /// Görünüm: Otomatik / Gündüz / Gece.
    private var appearanceSection: some View {
        Section {
            Picker("Görünüm", selection: $model.settings.appearance) {
                ForEach(Appearance.allCases) { appearance in
                    Text(appearance.title).tag(appearance)
                }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        } header: {
            Text("Görünüm")
        } footer: {
            Text("Otomatik: telefonun açık/koyu ayarını izler. Gece görünümünde çizilen manzaralar gece haline geçer; fotoğraflar aynı kalır.")
        }
    }

    /// Ana ekrandaki uygulama simgesi; ücretsiz sürümde satırda Premium etiketi.
    private var appIconSection: some View {
        Section {
            NavigationLink {
                AppIconPickerView()
            } label: {
                HStack {
                    Label("Uygulama simgesi", systemImage: "app.fill")
                    Spacer()
                    if !premium.isActive {
                        PremiumBadge()
                    }
                }
            }
        }
    }

    /// Widget'taki kelimenin değişim aralığı; App Group çalışmıyorsa uyarı.
    private var widgetSection: some View {
        Section {
            Picker("Kelime değişimi", selection: $model.settings.intervalMinutes) {
                ForEach(AppSettings.intervalOptions, id: \.self) { minutes in
                    Text(intervalText(minutes)).tag(minutes)
                }
            }
        } header: {
            Text("Widget")
        } footer: {
            if AppSettings.isShared {
                Text("Uygulamada **Sonraki**'ye basınca widget da değişir. iOS widget'ları kendi zamanlamasıyla yeniler; değişim birkaç dakika gecikebilir.")
            } else {
                Text("⚠️ Widget bu ayarları göremiyor (ücretsiz imzada App Group çalışmadı). Widget varsayılanlarla, 5 dakikada bir değişir.")
            }
        }
    }

    /// Kategoriler: ücretsizde yalnız Günlük Konuşma açık, diğerleri ödeme ekranını açar.
    private var topicSection: some View {
        Section {
            ForEach(model.store.topics(for: pair)) { topic in
                if premium.isActive || topic.isFree {
                    Toggle(isOn: binding(for: topic)) {
                        topicLabel(topic)
                    }
                    // Listedeki son açık kategori kapatılamaz (anahtarlarla aynı küme: shownActiveTopics).
                    .disabled(shownActiveTopics == [topic])
                } else {
                    Button {
                        openPaywall(String(localized: "\(topic.title) Premium'a özel"))
                    } label: {
                        HStack {
                            topicLabel(topic)
                            Spacer()
                            PremiumBadge()
                        }
                    }
                    .foregroundStyle(.primary)
                }
            }
        } header: {
            Text("Kategoriler")
        } footer: {
            Text(premium.isActive
                 ? "En az bir kategori seçili kalmalı."
                 : "Ücretsiz sürümde Günlük Konuşma açık; diğer kategoriler Premium.")
        }
    }

    private func topicLabel(_ topic: Topic) -> some View {
        Label {
            Text(topic.title)
        } icon: {
            Image(systemName: topic.symbol)
                .foregroundStyle(.tint)
        }
    }

    /// Bu dil çiftinin listesinde görünen ve fiilen açık olan kategoriler.
    private var shownActiveTopics: [Topic] {
        let offered = Set(model.store.topics(for: pair))
        return model.settings.activeTopics.filter { offered.contains($0) }
    }

    /// Anahtarlar fiilen kullanılan kümeyi gösterir (`activeTopics`): kayıtlı küme boşsa ya da
    /// ücretsiz sürümde yalnız Premium kategoriler varsa geri düşülen varsayılan (Günlük Konuşma) açık görünür.
    /// Değişiklikte o küme kayda geçer; ücretsizde saklanan Premium seçimleri korunur.
    private func binding(for topic: Topic) -> Binding<Bool> {
        Binding(
            get: { model.settings.activeTopics.contains(topic) },
            set: { on in
                let active = model.settings.activeTopics
                var chosen = model.settings.topics.union(active)
                if on {
                    chosen.insert(topic)
                } else {
                    guard shownActiveTopics.count > 1 else { return }
                    chosen.remove(topic)
                }
                model.settings.topics = chosen
            }
        )
    }

    private func intervalText(_ minutes: Int) -> String {
        if minutes == 60 { return String(localized: "Saatte bir") }
        return minutes < 60 ? String(localized: "\(minutes) dakikada bir") : String(localized: "\(minutes / 60) saatte bir")
    }
}

/// Tema galerisindeki büyük önizleme: görselli temalarda küçük resim (gündüz/gece kendiliğinden),
/// renk temalarında gradyan.
private struct ThemeTile: View {
    let theme: WordTheme
    let selected: Bool
    let locked: Bool
    let action: () -> Void
    @Environment(\.accentInk) private var accentInk

    private let side: CGFloat = 92
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 18, style: .continuous) }
    private var stateText: String { selected ? String(localized: "Seçili") : (locked ? String(localized: "Premium") : "") }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                preview
                    .frame(width: side, height: side)
                    .clipShape(shape)
                    .overlay(alignment: .topTrailing) { badge }
                    .overlay {
                        shape.strokeBorder(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.1)),
                                           lineWidth: selected ? 3 : 1)
                    }
                Text(theme.title)
                    .font(.caption)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(.primary)
                    .frame(width: side)
            }
        }
        .buttonStyle(.plain)
        // Yalnız seçilen kutucuk titreşir (seçimi bırakan sessiz).
        .haptic(.select, trigger: selected, when: { _, isSelected in isSelected })
        .accessibilityLabel(theme.title)
        .accessibilityValue(stateText)
    }

    @ViewBuilder
    private var preview: some View {
        if let thumb = theme.thumbName {
            Image(thumb)
                .resizable()
                .scaledToFill()
        } else {
            Rectangle()
                .fill(theme.swatch)
                .overlay {
                    if theme == .auto {
                        Image(systemName: "sparkles")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.white)
                    }
                }
        }
    }

    @ViewBuilder
    private var badge: some View {
        if locked {
            Image(systemName: "lock.fill")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white)
                .padding(6)
                .background(Color.black.opacity(0.45), in: Circle())
                .padding(6)
        } else if selected {
            Image(systemName: "checkmark")
                .font(.caption2.weight(.heavy))
                .foregroundStyle(accentInk)
                .padding(6)
                .background(.tint, in: Circle())
                .padding(6)
        }
    }
}
