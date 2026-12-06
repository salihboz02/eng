import SwiftUI
import StoreKit

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmReset = false
    @State private var showPaywall = false
    @State private var paywallNote: String?
    @State private var showManage = false
    #if SIDELOAD
    @State private var devPremium = DevSwitch.premium
    #endif

    var body: some View {
        NavigationStack {
            Form {
                premiumSection

                Section("Seviye") {
                    Picker("Seviye", selection: $model.settings.level) {
                        ForEach(Level.allCases) { level in
                            Text(level.title).tag(level)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section {
                    ForEach(Topic.allCases) { topic in
                        if premium.isActive || topic.isFree {
                            Toggle(isOn: binding(for: topic)) {
                                topicLabel(topic)
                            }
                            .disabled(model.settings.activeTopics == [topic])
                        } else {
                            Button {
                                openPaywall("\(topic.title) Premium'a özel")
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

                Section {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4),
                              spacing: 14) {
                        ForEach(WordTheme.allCases) { theme in
                            let locked = !premium.isActive && !theme.isFree
                            ThemeSwatch(theme: theme,
                                        selected: model.settings.activeTheme == theme,
                                        locked: locked) {
                                if locked {
                                    openPaywall("\(theme.title) teması Premium'a özel")
                                } else {
                                    model.settings.theme = theme
                                }
                            }
                        }
                    }
                    .padding(.vertical, 6)
                } header: {
                    Text("Tema")
                } footer: {
                    Text("Ana ekran widget'ında, kelime kartında ve paylaşımda görünür. Kilit ekranı widget'larını iOS tek renk gösterir.")
                }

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

                Section("Widget nasıl eklenir?") {
                    HelpRow(number: 1, text: "Kilit ekranına basılı tut, **Özelleştir**'e dokun.")
                    HelpRow(number: 2, text: "**Kilit Ekranı**'nı seç, saatin altındaki alana dokun.")
                    HelpRow(number: 3, text: "Listeden **eng**'i bul, istediğin boyutu ekle.")
                    HelpRow(number: 4, text: "Ana ekran için: boş bir yere basılı tut → **+** → **eng**.")
                }

                Section("İlerleme") {
                    LabeledContent("Bildiğin kelimeler", value: "\(model.settings.known.count)")
                    Button("Bildiklerimi sıfırla", role: .destructive) { confirmReset = true }
                        .disabled(model.settings.known.isEmpty)
                }

                #if SIDELOAD
                Section {
                    Toggle("Premium açık", isOn: $devPremium)
                } header: {
                    Text("Geliştirici (deneme sürümü)")
                } footer: {
                    Text("Bu bölüm sadece iloader ile kurulan deneme sürümünde var; App Store sürümünde görünmez. Kapatıp ücretsiz sürümü ve ödeme ekranını deneyebilirsin.")
                }
                #endif
            }
            .navigationTitle("Ayarlar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bitti") { dismiss() }
                }
            }
            .confirmationDialog("Bildiğin olarak işaretlediğin tüm kelimeler tekrar gösterilecek.",
                                isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Sıfırla", role: .destructive) { model.resetKnown() }
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView(highlight: paywallNote)
                    .environmentObject(premium)
            }
            .manageSubscriptionsSheet(isPresented: $showManage)
            .alert("eng Premium", isPresented: $premium.showsMessage) {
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
    private var premiumSection: some View {
        Section {
            if premium.isActive {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("eng Premium açık")
                            .font(.headline)
                        Text(premium.isLifetime ? "Ömür boyu" : "Tüm kategoriler ve temalar senin")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "crown.fill")
                        .foregroundStyle(WordTheme.rose.gradient(for: .love))
                }
                if premium.activeProductID != nil && !premium.isLifetime {
                    Button("Aboneliği yönet") { showManage = true }
                }
            } else {
                PremiumNudge { openPaywall(nil) }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            if premium.activeProductID == nil {
                Button("Satın alımları geri yükle") {
                    Task { await premium.restore() }
                }
            }
        }
    }

    private func topicLabel(_ topic: Topic) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(topic.title)
                Text("\(model.store.count(in: topic, level: model.settings.level)) kelime")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: topic.symbol)
                .foregroundStyle(Theme.accent)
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
        minutes < 60 ? "\(minutes) dakikada bir" : "\(minutes / 60) saatte bir"
    }
}

private struct ThemeSwatch: View {
    let theme: WordTheme
    let selected: Bool
    let locked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Circle()
                    .fill(theme.swatch)
                    .frame(width: 46, height: 46)
                    .overlay {
                        if locked {
                            Image(systemName: "lock.fill")
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(.white.opacity(0.9))
                        } else if theme == .auto {
                            Image(systemName: "sparkles")
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(.white)
                        } else if selected {
                            Image(systemName: "checkmark")
                                .font(.callout.weight(.bold))
                                .foregroundStyle(.white)
                        }
                    }
                    .overlay(
                        Circle()
                            .stroke(selected ? Theme.accent : Color.clear, lineWidth: 3)
                            .padding(-5)
                    )
                Text(theme.title)
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: selected)
    }
}

private struct HelpRow: View {
    let number: Int
    let text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(number)")
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Theme.accent, in: Circle())
            Text(text)
                .font(.subheadline)
        }
    }
}
