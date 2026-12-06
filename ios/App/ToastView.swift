import SwiftUI

/// Kısa kutlama bildirimi: görev bitti, rozet kazanıldı, seviye atlandı.
struct Toast: Identifiable, Equatable {
    let id = UUID()
    let symbol: String
    let title: String
    let detail: String
    /// Bu anı paylaşmak için kart (rozet, seviye, bitirilen görevler); yoksa "Paylaş" düğmesi çıkmaz.
    var share: ShareSubject? = nil

    static func == (lhs: Toast, rhs: Toast) -> Bool { lhs.id == rhs.id }
}

/// Sıradaki kutlamayı ekranın üstünde gösterir; birkaç saniye sonra ya da dokununca kapanır.
/// Kök görünümde ve tam ekran açılan sayfalarda (koç, kamera, pratik) kullanılır.
/// Paylaşılabilir kutlamalarda "Paylaş" düğmesi paylaşım stüdyosunu açar.
struct ToastOverlay: View {
    /// "Paylaş" düğmesi gösterilsin mi? (Paylaşım stüdyosunun kendisinde gösterilmez.)
    var allowsShare: Bool

    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @State private var studio: ShareRequest?

    init(allowsShare: Bool = true) {
        self.allowsShare = allowsShare
    }

    var body: some View {
        ZStack {
            if let toast = model.toasts.first {
                ToastBanner(toast: toast, onShare: shareAction(for: toast))
                    .id(toast.id)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onTapGesture { model.dismissToast(toast) }
                    .task(id: toast.id) {
                        UIAccessibility.post(notification: .announcement,
                                             argument: "\(toast.title). \(toast.detail)")
                        // Paylaşılabilir kutlamalar düğmeye basılabilsin diye biraz daha uzun kalır.
                        let seconds: UInt64 = shareAction(for: toast) == nil ? 3 : 5
                        do {
                            try await Task.sleep(nanoseconds: seconds * 1_000_000_000)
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
        .sheet(item: $studio) { request in
            ShareStudioView(request: request)
                .environmentObject(model)
                .environmentObject(premium)
        }
    }

    private func shareAction(for toast: Toast) -> (() -> Void)? {
        guard allowsShare, toast.share != nil else { return nil }
        return { open(toast) }
    }

    private func open(_ toast: Toast) {
        guard let subject = toast.share else { return }
        model.dismissToast(toast)
        studio = ShareRequest(subject: subject)
    }
}

private struct ToastBanner: View {
    let toast: Toast
    let onShare: (() -> Void)?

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
            if let onShare {
                Button(action: onShare) {
                    Text("Paylaş")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Glow.gradient, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityHidden(true)
            }
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Glow.gradient.opacity(0.6), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.18), radius: 16, y: 6)
        .accessibilityElement(children: .combine)
        .accessibilityActions {
            if let onShare {
                Button("Paylaş", action: onShare)
            }
        }
    }
}
