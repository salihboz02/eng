import SwiftUI
import StoreKit

/// Kişiselleştir sekmesinin yığınındaki sayfalar: sağ üstteki dişli → Ayarlar → Destek ve hakkında.
enum SettingsRoute: Hashable {
    case settings
    case about
}

/// Ayarlar ana listesi: Premium · Hesap · Öğrenme · Hatırlatma · Widget ekle · Destek ve hakkında →.
/// Sekme değil: Kişiselleştir sekmesinin (SettingsPersonalizeView) sağ üstündeki dişliyle onun
/// yığınına itilir; kendi NavigationStack'i yok. Destek ve hakkında (SettingsAboutView.swift) de
/// aynı yığına itilir.
struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(\.openURL) private var openURL
    @State private var notificationsDenied = false
    @State private var showPaywall = false
    @State private var showManage = false
    @State private var showPlacement = false
    @State private var showWidgetGuide = false

    #if SIDELOAD
    @State private var showPremiumTest = false
    #endif

    var body: some View {
        Form {
            premiumSection

            #if SIDELOAD
            Section {
                Button {
                    showPremiumTest = true
                } label: {
                    Label("Geliştirici (deneme sürümü)", systemImage: "wrench.and.screwdriver")
                }
            }
            #endif

            AccountSection()

            learningSection

            reminderSection

            Section {
                Button {
                    showWidgetGuide = true
                } label: {
                    Label("Widget ekle", systemImage: "apps.iphone.badge.plus")
                }
            } footer: {
                Text("Kelimeler ana ekranında ve kilit ekranında dursun: adım adım rehber.")
            }

            Section {
                NavigationLink(value: SettingsRoute.about) {
                    Label("Destek ve hakkında", systemImage: "info.circle.fill")
                }
            }
        }
        #if SIDELOAD
        .sheet(isPresented: $showPremiumTest) {
            NavigationStack {
                PremiumTestView()
            }
        }
        #endif
        .navigationTitle("Ayarlar")
        .task { notificationsDenied = await Reminders.isDenied() }
        .sheet(isPresented: $showPaywall) {
            PaywallView()
                .environmentObject(premium)
                .environmentObject(model)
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
        .alert("LIDA Premium", isPresented: $premium.showsMessage) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text(premium.message ?? "")
        }
    }

    /// Premium durumu; "Abonelikleri yönet" yalnız Premium açıkken, geri yükleme satın alım yokken.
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
                Button { showManage = true } label: {
                    Label("Abonelikleri yönet", systemImage: "creditcard.fill")
                }
            } else {
                PremiumNudge { showPaywall = true }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            if premium.activeProductID == nil {
                Button { Task { await premium.restore() } } label: {
                    Label("Satın alımları geri yükle", systemImage: "arrow.clockwise")
                }
            }
        }
    }

    // MARK: - Öğrenme

    /// Kelimelerin geldiği dil çifti.
    private var pair: LanguagePair { model.store.effectivePair(model.settings) }

    /// Ana dil, öğrenilen dil, sınav hedefi, seviye ve "Seviyemi bul".
    private var learningSection: some View {
        let classic = model.settings.pair.isClassic
        return Section {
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
            // Sınav kelimeleri İngilizce–Türkçe olduğu için başka dil çiftinde pasif (AppSettings.activeExam).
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
            Picker(selection: $model.settings.level) {
                ForEach(Level.allCases) { level in
                    Text(level.title).tag(level)
                }
            } label: {
                Label("Seviye", systemImage: "chart.bar.fill")
            }
            Button {
                showPlacement = true
            } label: {
                Label("Seviyemi bul", systemImage: "sparkle.magnifyingglass")
            }
        } header: {
            Text("Öğrenme")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text("Anlamlar ana dilinde gösterilir; uygulamanın yazıları telefonunun dilini izler. Seviyenden emin değilsen 12 soruluk kısa testi çöz.")
                if !classic {
                    Text("Sınav paketleri İngilizce–Türkçe çiftinde.")
                }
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

    // MARK: - Hatırlatma

    /// Günlük hatırlatma: açık/kapalı ve saat (açıkken gün içi dürtmeler de kendiliğinden kurulur);
    /// Dinamik Ada'daki günün sorusu ve "3 saniye sonra dene" de bu bölümde.
    private var reminderSection: some View {
        Section {
            Toggle(isOn: reminderBinding) {
                Label("Günlük hatırlatma", systemImage: "bell.badge.fill")
            }
            if model.settings.reminderOn {
                DatePicker("Saat", selection: reminderTime, displayedComponents: .hourAndMinute)
            }
            if notificationsDenied {
                Button {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                } label: {
                    Label("Bildirim izni kapalı · aç", systemImage: "exclamationmark.triangle.fill")
                }
            }
            // Dinamik Ada'da iki şıklı günün sorusu (LiveQuiz.swift) ve herkese açık deneme düğmesi.
            Toggle(isOn: liveQuizBinding) {
                Label("Dinamik Ada'da günün sorusu", systemImage: "questionmark.bubble.fill")
            }
            Button {
                if !LiveQuiz.shared.testInThreeSeconds() {
                    model.showToast(Toast(symbol: "exclamationmark.triangle.fill",
                                          title: String(localized: "Canlı Etkinlikler kapalı"),
                                          detail: String(localized: "Ayarlar → LIDA'dan Canlı Etkinlikler'i aç.")))
                }
            } label: {
                Label("3 saniye sonra dene", systemImage: "timer")
            }
        } header: {
            Text("Hatırlatma")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                if model.settings.reminderOn {
                    Text("Seçtiğin saatte günün kelimesi gelir. Hatırlatma açıkken gün içinde de kısa dürtmeler gelir: bir kelime ipucu ya da hızlı bir test. O gün zaten çalıştıysan gelmezler.")
                } else {
                    Text("Seçtiğin saatte günün kelimesi bildirim olarak gelir. O gün zaten çalıştıysan gelmez.")
                }
                Text("Düğmeye bas ve uygulamadan çık; 3 saniye sonra soru Dinamik Ada'da açılır.")
            }
        }
    }

    private var liveQuizBinding: Binding<Bool> {
        Binding(
            get: { model.settings.liveQuiz },
            set: { on in
                model.settings.liveQuiz = on
                Task { @MainActor in
                    if on {
                        LiveQuiz.shared.appBecameActive()
                    } else {
                        LiveQuiz.shared.stop()
                    }
                }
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
}


#if SIDELOAD
private struct PremiumTestView: View {
    @EnvironmentObject private var premium: PremiumStore
    @Environment(\.dismiss) private var dismiss
    @State private var devPremium = DevSwitch.premium

    var body: some View {
        Form {
            Toggle("Premium açık", isOn: $devPremium)
        }
        .navigationTitle("Geliştirici (deneme sürümü)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Tamam") { dismiss() }
            }
        }
        .onChange(of: devPremium) { _, value in
            DevSwitch.premium = value
            Task { await premium.refreshEntitlements() }
        }
    }
}
#endif
