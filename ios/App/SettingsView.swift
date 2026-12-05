import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            Form {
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
                        Toggle(isOn: binding(for: topic)) {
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
                        .disabled(model.settings.topics == [topic])
                    }
                } header: {
                    Text("Kategoriler")
                } footer: {
                    Text("En az bir kategori seçili kalmalı.")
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
        }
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
