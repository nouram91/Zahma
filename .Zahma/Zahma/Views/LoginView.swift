import SwiftUI

struct LoginView: View {
    @Bindable var viewModel: ZahmaViewModel
    @State private var email: String = ""
    @State private var password: String = ""
    @State private var showPassword: Bool = false

    var body: some View {
        ZStack {
            ZahmaTheme.background.ignoresSafeArea()

            VStack(spacing: 28) {
                VStack(spacing: 10) {
                    Text("ز")
                        .font(.system(size: 36, weight: .black))
                        .foregroundStyle(.white)
                        .frame(width: 72, height: 72)
                        .background(ZahmaTheme.ink, in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                    Text("زحمة")
                        .font(.system(size: 36, weight: .black))
                        .foregroundStyle(ZahmaTheme.ink)

                    Text("دخول الكاشير")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(ZahmaTheme.muted)
                }

                VStack(spacing: 18) {
                    if viewModel.isOffline {
                        HStack(spacing: 10) {
                            Image(systemName: "wifi.slash")
                            Text("انقطع الاتصال بالإنترنت — ما تقدر تسجل دخول بدون نت.")
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ZahmaTheme.preparingFG)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(ZahmaTheme.preparingBG, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("البريد الإلكتروني")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(ZahmaTheme.ink)

                        TextField("cashier@example.com", text: $email)
                            .environment(\.layoutDirection, .leftToRight)
                            .environment(\.locale, Locale(identifier: "en_US_POSIX"))
                            .multilineTextAlignment(.leading)
                            .autocorrectionDisabled()
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            .keyboardType(.emailAddress)
                            #endif
                            .padding(16)
                            .background(ZahmaTheme.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(ZahmaTheme.border, lineWidth: 1)
                            )
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("كلمة المرور")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(ZahmaTheme.ink)

                        HStack(spacing: 8) {
                            Group {
                                if showPassword {
                                    TextField("••••••••", text: $password)
                                } else {
                                    SecureField("••••••••", text: $password)
                                }
                            }
                            .environment(\.layoutDirection, .leftToRight)
                            .environment(\.locale, Locale(identifier: "en_US_POSIX"))
                            .multilineTextAlignment(.leading)
                            .autocorrectionDisabled()
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            .keyboardType(.asciiCapable)
                            #endif

                            Button {
                                showPassword.toggle()
                            } label: {
                                Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill")
                                    .foregroundStyle(ZahmaTheme.muted)
                                    .padding(6)
                            }
                            .accessibilityLabel(showPassword ? "إخفاء كلمة المرور" : "إظهار كلمة المرور")
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(ZahmaTheme.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(ZahmaTheme.border, lineWidth: 1)
                        )
                    }

                    if let errorMessage = viewModel.errorMessage {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                            Text(errorMessage)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ZahmaTheme.dangerFG)
                        .padding(14)
                        .background(ZahmaTheme.dangerBG, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    Button {
                        Task {
                            await viewModel.signIn(email: email, password: password)
                        }
                    } label: {
                        HStack(spacing: 10) {
                            if viewModel.isAuthenticating {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Image(systemName: "arrow.left.circle.fill")
                            }
                            Text(viewModel.isAuthenticating ? "جاري الدخول..." : "تسجيل الدخول")
                                .font(.title3.bold())
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(ZahmaTheme.ink, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .disabled(viewModel.isAuthenticating)
                    .padding(.top, 4)

                    Text("محد يقدر ينشئ أو يعدّل الطلبات بدون تسجيل دخول الكاشير.")
                        .font(.footnote)
                        .foregroundStyle(ZahmaTheme.muted)
                        .multilineTextAlignment(.center)
                }
                .padding(32)
                .frame(maxWidth: 460)
                .background(ZahmaTheme.surface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(ZahmaTheme.border, lineWidth: 1)
                )
                .shadow(color: ZahmaTheme.ink.opacity(0.06), radius: 24, x: 0, y: 12)
            }
            .padding(24)
        }
    }
}
