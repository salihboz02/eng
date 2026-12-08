import SwiftUI
import StoreKit

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(\.openURL) private var openURL
    @State private var confirmReset = false
    @State private var notificationsDenied = false
    @State private var showPaywall = false
    @State private var paywallNote: String?
    @State private var showManage = false
    @State private var showMail = false
    @State private var showPlacement = false
    @State private var showWidgetGuide = false
    #if SIDELOAD
    @State private var devPremium = DevSwitch.premium
    #endif

    var body: some View {
        NavigationStack {
            Form {
                premiumSection

                AccountSection()

                languageSection

                examSection

                Section {
                    Picker("Seviye", selection: $model.settings.level) {
                        ForEach(Level.allCases) { level in
                            Text(level.title).tag(level)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                    Button {
                        showPlacement = true
                    } label: {
                        Label("Seviyemi bul", systemImage: "sparkle.magnifyingglass")
                    }
                } header: {
                    Text("Seviye")
                } footer: {
                    Text("Emin değilsen 12 soruluk kısa testle seviyeni bul.")
                }

                Section {
                    ForEach(model.store.topics(for: pair)) { topic in
                        if premium.isActive || topic.isFree {
                            Toggle(isOn: binding(for: topic)) {
                                topicLabel(topic)
                            }
                            .disabled(model.settings.activeTopics == [topic])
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

                themeSection

                appearanceSection

                appIconSection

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
                        Text("⚠️ Widget bu ayarları göremiyor (ücretsiz imzada App Group çalışmadı). Widget varsayılanlarla, 30 dakikada bir değişir.")
                    }
                }

                reminderSection

                Section("Widget nasıl eklenir?") {
                    HelpRow(number: 1, text: "Kilit ekranına basılı tut, **Özelleştir**'e dokun.")
                    HelpRow(number: 2, text: "**Kilit Ekranı**'nı seç, saatin altındaki alana dokun.")
                    HelpRow(number: 3, text: "Listeden **LIDA**'yı bul, istediğin boyutu ekle.")
                    HelpRow(number: 4, text: "Ana ekran için: boş bir yere basılı tut → **+** → **LIDA**.")
                }

                Section("Bildiklerim") {
                    LabeledContent("Bildiğin kelimeler", value: "\(model.settings.known.count)")
                    Button("Bildiklerimi sıfırla", role: .destructive) { confirmReset = true }
                        .disabled(model.settings.known.isEmpty)
                }

                Section {
                    Button {
                        showWidgetGuide = true
                    } label: {
                        Label("Widget ekle", systemImage: "apps.iphone.badge.plus")
                    }
                } footer: {
                    Text("Kelimeler ana ekranında ve kilit ekranında dursun: adım adım rehber.")
                }

                supportSection

                aboutSection

                #if SIDELOAD
                Section {
                    Toggle("Premium açık", isOn: $devPremium)
                    Button("Açılışı yeniden göster") { model.settings.onboarded = false }
                } header: {
                    Text("Geliştirici (deneme sürümü)")
                } footer: {
                    Text("Bu bölüm sadece iloader ile kurulan deneme sürümünde var; App Store sürümünde görünmez. Kapatıp ücretsiz sürümü ve ödeme ekranını deneyebilirsin.")
                }
                #endif
            }
            .navigationTitle("Ayarlar")
            .task { notificationsDenied = await Reminders.isDenied() }
            .confirmationDialog("Bildiğin olarak işaretlediğin tüm kelimeler tekrar gösterilecek.",
                                isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Sıfırla", role: .destructive) { model.resetKnown() }
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView(highlight: paywallNote)
                    .environmentObject(premium)
            }
            .manageSubscriptionsSheet(isPresented: $showManage)
            .sheet(isPresented: $showWidgetGuide) {
                WidgetGuideView()
                    .environmentObject(model)
            }
            .sheet(isPresented: $showPlacement) {
                PlacementView(pair: pair, current: model.settings.level,
                              onApply: { found in model.settings.level = found })
                    .environmentObject(model)
            }
            .sheet(isPresented: $showMail) {
                MailComposer(recipient: Brand.feedbackEmail,
                             subject: Feedback.subject,
                             body: Feedback.body(settings: model.settings)) {
                    showMail = false
                }
                .ignoresSafeArea()
            }
            .alert("LIDA Premium", isPresented: $premium.showsMessage) {
                Button("Tamam", role: .cancel) {}
            } message: {
                Text(premium.message ?? "")
            }
            #if SIDELOAD
            .onChange(of: devPremium) { _, value in
                DevSwitch.premium = value
                Task { await premium.refreshEntitlements() }
            }
            #endif
        }
    }

    @ViewBuilder
    /// Sürüm, uygulamayı önerme, puanlama ve yasal bağlantılar.
    private var aboutSection: some View {
        Section {
            HStack(spacing: 14) {
                PolyglowMark(size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Brand.name)
                        .font(.headline)
                    Text(verbatim: Brand.expansion)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("Sürüm \(Brand.version)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
            if let url = Brand.shareURL {
                ShareLink(item: url,
                          message: Text("Kilit ekranında her gün yeni bir kelime öğreniyorum. Sen de dene:")) {
                    Label("LIDA'yı arkadaşına öner", systemImage: "heart.fill")
                }
            }
            if let review = Brand.reviewURL {
                Link(destination: review) {
                    Label("Uygulamayı puanla", systemImage: "star.fill")
                }
            }
        } header: {
            Text("Hakkında")
        } footer: {
            Text("Reklam yok, takip yok. Giriş yapmazsan ilerlemen yalnızca bu telefonda saklanır.")
        }
    }

    /// Geri bildirim, gizlilik politikası ve kullanım koşulları.
    private var supportSection: some View {
        Section {
            Button(action: sendFeedback) {
                Label("Geri bildirim gönder", systemImage: "envelope.fill")
            }
            Link(destination: Links.privacy) {
                Label("Gizlilik politikası", systemImage: "hand.raised.fill")
            }
            Link(destination: Links.terms) {
                Label("Kullanım koşulları", systemImage: "doc.text")
            }
        } header: {
            Text("Destek")
        } footer: {
            Text("Öneri, hata ya da soru için: \(Brand.feedbackEmail)")
        }
    }

    /// Mail ayarlıysa uygulamanın içinde e-posta, değilse varsayılan e-posta uygulaması.
    private func sendFeedback() {
        if Feedback.canCompose {
            showMail = true
        } else if let url = Feedback.mailtoURL(settings: model.settings) {
            openURL(url)
        }
    }

    private var premiumSection: some View {
        Section {
            if premium.isActive {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("LIDA Premium açık")
                            .font(.headline)
                        Text("Tüm kategoriler ve temalar senin")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "crown.fill")
                        .foregroundStyle(WordTheme.rose.gradient(for: .love))
                }
            } else {
                PremiumNudge { openPaywall(nil) }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            Button { showManage = true } label: {
                Label("Abonelikleri yönet", systemImage: "creditcard.fill")
            }
            if premium.activeProductID == nil {
                Button { Task { await premium.restore() } } label: {
                    Label("Satın alımları geri yükle", systemImage: "arrow.clockwise")
                }
            }
        }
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
            Text("Otomatik: telefonun açık/koyu ayarını izler. Gece görünümünde manzaralar gece haline geçer.")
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

    /// Günlük hatırlatma: açık/kapalı, saat ve gün içi hatırlatmalar.
    private var reminderSection: some View {
        Section {
            Toggle(isOn: reminderBinding) {
                Label("Günlük hatırlatma", systemImage: "bell.badge.fill")
            }
            if model.settings.reminderOn {
                DatePicker("Saat", selection: reminderTime, displayedComponents: .hourAndMinute)
                Toggle(isOn: dayNudgesBinding) {
                    Label("Gün içi hatırlatmalar", systemImage: "lightbulb.fill")
                }
            }
            if notificationsDenied {
                Button {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                } label: {
                    Label("Bildirim izni kapalı · aç", systemImage: "exclamationmark.triangle.fill")
                }
            }
        } header: {
            Text("Hatırlatma")
        } footer: {
            if model.settings.reminderOn {
                Text("Seçtiğin saatte günün kelimesi gelir. Gün içi hatırlatmalar rastgele bir saatte, çoğu gün yalnızca bir kez, kelime ipucu ya da kısa bir test getirir. O gün zaten çalıştıysan gelmezler.")
            } else {
                Text("Seçtiğin saatte günün kelimesi bildirim olarak gelir. O gün zaten çalıştıysan gelmez.")
            }
        }
    }

    /// Gün içi hatırlatmalar. AppModel yalnızca hatırlatma açılıp kapanınca ya da saat/dil değişince
    /// yeniden kurar; bu anahtar değişince bildirimler burada hemen yeniden kurulur.
    private var dayNudgesBinding: Binding<Bool> {
        Binding(
            get: { model.settings.dayNudges },
            set: { on in
                model.settings.dayNudges = on
                model.refreshReminders()
            }
        )
    }

    private var reminderBinding: Binding<Bool> {
        Binding(
            get: { model.settings.reminderOn },
            set: { on in
                guard on else {
                    model.settings.reminderOn = false
                    return
                }
                Task { @MainActor in
                    let granted = await Reminders.requestPermission()
                    notificationsDenied = !granted
                    model.settings.reminderOn = granted
                }
            }
        )
    }

    private var reminderTime: Binding<Date> {
        Binding(
            get: {
                let minutes = model.settings.reminderMinutes
                return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0,
                                             of: Date()) ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                model.settings.reminderMinutes = (parts.hour ?? 20) * 60 + (parts.minute ?? 0)
            }
        )
    }

    /// Kelimelerin geldiği dil çifti.
    private var pair: LanguagePair { model.store.effectivePair(model.settings) }

    private var languageSection: some View {
        Section {
            Picker(selection: nativeBinding) {
                ForEach(model.store.nativeLanguages()) { language in
                    Text("\(language.flag) \(language.nativeName)").tag(language)
                }
            } label: {
                Label("Ana dilim", systemImage: "person.wave.2.fill")
            }
            Picker(selection: targetBinding) {
                ForEach(model.store.targetLanguages(for: model.settings.nativeLanguage)) { language in
                    Text("\(language.flag) \(language.nativeName)").tag(language)
                }
            } label: {
                Label("Öğrendiğim dil", systemImage: "character.bubble.fill")
            }
        } header: {
            Text("Diller")
        } footer: {
            Text("Anlamlar ana dilinde gösterilir; her dilin kendi \"biliyorum\" listesi olur. Uygulamanın yazıları telefonunun dilini izler.")
        }
    }

    /// Sınav hedefi: Genel İngilizce ya da bir sınav paketi (Dersler → Sınavım). Sınav kelimeleri
    /// İngilizce–Türkçe olduğu için başka dil çiftinde pasif (AppSettings.activeExam).
    private var examSection: some View {
        let classic = model.settings.pair.isClassic
        return Section {
            Picker(selection: examBinding) {
                Text("Genel İngilizce").tag(ExamPack?.none)
                // Kelimeleri bu sürümde olmayan paket listede çıkmaz.
                ForEach(ExamPack.allCases.filter { model.store.hasExam($0) }) { pack in
                    Text(pack.title).tag(ExamPack?.some(pack))
                }
            } label: {
                Label("Sınav hedefi", systemImage: "graduationcap.fill")
            }
            .disabled(!classic)
        } header: {
            Text("Sınav")
        } footer: {
            if classic {
                Text("Sınavına özel kelime paketi Dersler sekmesinde: ünite ünite bölümler, bölüm testleri ve eş anlamlı testleri.")
            } else {
                Text("Sınav paketleri İngilizce–Türkçe çiftinde.")
            }
        }
    }

    private var examBinding: Binding<ExamPack?> {
        Binding(
            get: {
                // Listede olmayan (kelimesiz) paket seçiliyse "Genel İngilizce" görünür.
                guard model.settings.pair.isClassic, let exam = model.settings.exam,
                      model.store.hasExam(exam) else { return nil }
                return exam
            },
            set: { model.settings.exam = $0 }
        )
    }

    private var nativeBinding: Binding<Language> {
        Binding(
            get: { model.settings.nativeLanguage },
            set: { language in
                var s = model.settings
                s.nativeLanguage = language
                if s.targetLanguage == language || !model.store.isAvailable(s.pair) {
                    let targets = model.store.targetLanguages(for: language)
                    s.targetLanguage = targets.contains(.en) && language != .en ? .en : targets.first ?? .en
                }
                model.settings = s
            }
        )
    }

    private var targetBinding: Binding<Language> {
        Binding(get: { model.settings.targetLanguage }, set: { model.settings.targetLanguage = $0 })
    }

    private func topicLabel(_ topic: Topic) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(topic.title)
                Text("\(model.store.count(in: topic, level: model.settings.level, pair: pair)) kelime")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: topic.symbol)
                .foregroundStyle(.tint)
        }
    }

    private func openPaywall(_ note: String?) {
        paywallNote = note
        showPaywall = true
    }

    private func binding(for topic: Topic) -> Binding<Bool> {
        Binding(
            get: { model.settings.topics.contains(topic) },
            set: { on in
                if on {
                    model.settings.topics.insert(topic)
                } else if model.settings.topics.count > 1 {
                    model.settings.topics.remove(topic)
                }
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
        .sensoryFeedback(.selection, trigger: selected)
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

private struct HelpRow: View {
    let number: Int
    let text: LocalizedStringKey
    @Environment(\.accentInk) private var accentInk

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(number)")
                .font(.caption.weight(.bold))
                .foregroundStyle(accentInk)
                .frame(width: 22, height: 22)
                .background(.tint, in: Circle())
            Text(text)
                .font(.subheadline)
        }
    }
}
