import SwiftUI

/// Kısa kutlama bildirimi: görev bitti, rozet kazanıldı, seviye atlandı.
struct Toast: Identifiable, Equatable {
    let id = UUID()
    let symbol: String
    let title: String
    let detail: String
}

/// Sıradaki kutlamayı ekranın üstünde gösterir; birkaç saniye sonra ya da dokununca kapanır.
/// Kök görünümde ve tam ekran açılan sayfalarda (koç, kamera) kullanılır.
struct ToastOverlay: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack {
            if let toast = model.toasts.first {
                ToastBanner(toast: toast)
                    .id(toast.id)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onTapGesture { model.dismissToast(toast) }
                    .task(id: toast.id) {
                        UIAccessibility.post(notification: .announcement,
                                             argument: "\(toast.title). \(toast.detail)")
                        do {
                            try await Task.sleep(nanoseconds: 2_800_000_000)
                        } catch {
                            return
                        }
                        model.dismissToast(toast)
                    }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: model.toasts.first?.id)
        .sensoryFeedback(.success, trigger: model.toasts.first?.id) { _, new in new != nil }
    }
}

private struct ToastBanner: View {
    let toast: Toast

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: toast.symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Glow.gradient, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(toast.title)
                    .font(.subheadline.weight(.bold))
                Text(toast.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Glow.gradient.opacity(0.6), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.18), radius: 16, y: 6)
        .accessibilityElement(children: .combine)
    }
}
