import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct QRModalView: View {
    let order: ZahmaOrder
    let orderURL: URL
    let onClose: () -> Void

    @State private var copiedLink: Bool = false

    var body: some View {
        ZStack {
            ZahmaTheme.background.ignoresSafeArea()

            VStack(spacing: 24) {
                HStack {
                    Spacer()
                    Button(action: onClose) {
                        Label("إغلاق", systemImage: "xmark.circle.fill")
                            .font(.title3.bold())
                            .foregroundStyle(ZahmaTheme.ink)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(ZahmaTheme.surface, in: Capsule())
                            .overlay(Capsule().stroke(ZahmaTheme.border, lineWidth: 1))
                    }
                }

                Spacer(minLength: 0)

                VStack(spacing: 20) {
                    Text("رقم الطلب")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(ZahmaTheme.muted)

                    Text("#\(order.orderNumber)")
                        .font(.system(size: 82, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(ZahmaTheme.ink)

                    HStack(spacing: 10) {
                        Circle()
                            .fill(ZahmaTheme.dotColor(for: order.status))
                            .frame(width: 12, height: 12)
                        Text(order.status.titleArabic)
                            .font(.title3.bold())
                    }
                    .foregroundStyle(ZahmaTheme.badgeForeground(for: order.status))
                    .padding(.horizontal, 22)
                    .padding(.vertical, 10)
                    .background(ZahmaTheme.badgeBackground(for: order.status), in: Capsule())

                    qrImageView
                        .padding(20)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .stroke(ZahmaTheme.border, lineWidth: 2)
                        )
                        .shadow(color: ZahmaTheme.ink.opacity(0.06), radius: 16, x: 0, y: 6)

                    Text("خلّ العميل يمسح الرمز لمتابعة حالة طلبه تلقائياً")
                        .font(.title3.weight(.medium))
                        .foregroundStyle(ZahmaTheme.muted)
                        .multilineTextAlignment(.center)

                    HStack(spacing: 14) {
                        Button {
                            copyURL()
                        } label: {
                            Label(copiedLink ? "تم نسخ الرابط" : "نسخ الرابط", systemImage: copiedLink ? "checkmark" : "doc.on.doc")
                                .font(.headline)
                                .foregroundStyle(ZahmaTheme.ink)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 12)
                                .background(ZahmaTheme.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(ZahmaTheme.border, lineWidth: 1)
                                )
                        }

                        ShareLink(item: orderURL) {
                            Label("مشاركة", systemImage: "square.and.arrow.up")
                                .font(.headline)
                                .foregroundStyle(.white)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 12)
                                .background(ZahmaTheme.ink, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                }
                .padding(32)
                .frame(maxWidth: 520)
                .background(ZahmaTheme.surface, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 32, style: .continuous)
                        .stroke(ZahmaTheme.border, lineWidth: 1)
                )

                Spacer(minLength: 0)
            }
            .padding(24)
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    @ViewBuilder
    private var qrImageView: some View {
        #if canImport(UIKit)
        if let uiImage = QRCodeGenerator.makeImage(from: orderURL.absoluteString, scale: 14) {
            Image(uiImage: uiImage)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(width: 280, height: 280)
                .accessibilityLabel("رمز QR للطلب رقم \(order.orderNumber)")
        } else {
            ContentUnavailableView("تعذّر توليد الرمز", systemImage: "qrcode")
                .frame(width: 280, height: 280)
        }
        #else
        ContentUnavailableView("QR متاح على iPad", systemImage: "qrcode")
            .frame(width: 280, height: 280)
        #endif
    }

    private func copyURL() {
        #if canImport(UIKit)
        UIPasteboard.general.string = orderURL.absoluteString
        #endif
        copiedLink = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            copiedLink = false
        }
    }
}
