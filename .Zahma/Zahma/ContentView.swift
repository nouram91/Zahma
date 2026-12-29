import SwiftUI

struct ContentView: View {
    @State private var viewModel = ZahmaViewModel()

    var body: some View {
        Group {
            if !viewModel.isConfigured {
                SetupRequiredView()
            } else if !viewModel.isSignedIn {
                LoginView(viewModel: viewModel)
            } else {
                DashboardView(viewModel: viewModel)
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .environment(\.locale, Locale(identifier: "ar_SA"))
    }
}

#Preview {
    ContentView()
}
