import SwiftUI

struct SetupRequiredView: View {
    var body: some View {
        ZStack {
            ZahmaTheme.background.ignoresSafeArea()

            VStack(spacing: 24) {
                HStack(spacing: 12) {
                    Text("ز")
                        .font(.system(size: 28, weight: .black))
                        .foregroundStyle(.white)
                        .frame(width: 52, height: 52)
                        .background(ZahmaTheme.ink, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    Text("زحمة")
                        .font(.system(size: 32, weight: .black))
                        .foregroundStyle(ZahmaTheme.ink)
                }

                VStack(alignment: .leading, spacing: 14) {
                    Label("التطبيق يحتاج ربط Supabase", systemImage: "wrench.and.screwdriver.fill")
                        .font(.title2.bold())
                        .foregroundStyle(ZahmaTheme.ink)

                    Text("انسخ الملف `Config.example.plist` داخل المجلد `.Zahma/Zahma/` وسمّه `Config.plist`، وبعدها عبّي القيم التالية:")
                        .font(.body)
                        .foregroundStyle(ZahmaTheme.muted)

                    VStack(alignment: .leading, spacing: 10) {
                        configRow(key: "SUPABASE_URL", desc: "رابط مشروعك في Supabase")
                        configRow(key: "SUPABASE_ANON_KEY", desc: "المفتاح العام anon / publishable فقط")
                        configRow(key: "ORDER_PAGE_BASE_URL", desc: "رابط صفحة حالة الطلب للعميل")
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(ZahmaTheme.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "shield.lefthalf.filled")
                            .foregroundStyle(ZahmaTheme.dangerFG)
                        Text("لا تحط أبداً مفتاح `service_role` أو أي مفتاح سري داخل التطبيق أو في GitHub. ملف `Config.plist` مضاف تلقائياً داخل `.gitignore`.")
                            .font(.subheadline)
                            .foregroundStyle(ZahmaTheme.dangerFG)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(ZahmaTheme.dangerBG, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .padding(28)
                .frame(maxWidth: 580)
                .background(ZahmaTheme.surface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(ZahmaTheme.border, lineWidth: 1)
                )
            }
            .padding(24)
        }
    }

    private func configRow(key: String, desc: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(key)
                .font(.system(.subheadline, design: .monospaced).bold())
                .foregroundStyle(ZahmaTheme.ink)
            Text(desc)
                .font(.footnote)
                .foregroundStyle(ZahmaTheme.muted)
        }
    }
}
