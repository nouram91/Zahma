import Foundation

nonisolated struct AppConfig: Equatable, Sendable {
    let supabaseURL: URL
    let supabaseAnonKey: String
    let orderPageBaseURL: URL

    static func loadFromBundle(_ bundle: Bundle = .main) -> AppConfig? {
        guard let url = bundle.url(forResource: "Config", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else {
            return nil
        }

        return parse(dict)
    }

    static func parse(_ dict: [String: Any]) -> AppConfig? {
        guard let rawSupabaseURL = (dict["SUPABASE_URL"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              let rawAnonKey = (dict["SUPABASE_ANON_KEY"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              let rawOrderURL = (dict["ORDER_PAGE_BASE_URL"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawSupabaseURL.isEmpty,
              !rawAnonKey.isEmpty,
              !rawOrderURL.isEmpty,
              !rawSupabaseURL.contains("YOUR_PROJECT_REF"),
              !rawAnonKey.contains("YOUR_SUPABASE_ANON"),
              let supabaseURL = URL(string: rawSupabaseURL),
              let orderPageBaseURL = URL(string: rawOrderURL),
              let scheme = supabaseURL.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              let orderScheme = orderPageBaseURL.scheme?.lowercased(),
              orderScheme == "https" || orderScheme == "http"
        else {
            return nil
        }

        return AppConfig(
            supabaseURL: supabaseURL,
            supabaseAnonKey: rawAnonKey,
            orderPageBaseURL: orderPageBaseURL
        )
    }

    func orderURL(for token: String) -> URL? {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              var components = URLComponents(url: orderPageBaseURL, resolvingAgainstBaseURL: false)
        else {
            return nil
        }

        var items = components.queryItems ?? []
        items.removeAll { $0.name == "t" || $0.name == "token" }
        items.append(URLQueryItem(name: "t", value: trimmed))
        components.queryItems = items
        return components.url
    }
}
