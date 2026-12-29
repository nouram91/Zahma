import Foundation

nonisolated enum OrderStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case preparing
    case ready
    case delivered

    var id: String { rawValue }

    var titleArabic: String {
        switch self {
        case .preparing:
            return "قيد التحضير"
        case .ready:
            return "جاهز"
        case .delivered:
            return "تم التسليم"
        }
    }

    var nextStatus: OrderStatus? {
        switch self {
        case .preparing:
            return .ready
        case .ready:
            return .delivered
        case .delivered:
            return nil
        }
    }

    var tapHintArabic: String {
        switch self {
        case .preparing:
            return "اضغط لتحويله إلى جاهز"
        case .ready:
            return "اضغط لتأكيد التسليم"
        case .delivered:
            return "مكتمل"
        }
    }

    var symbolName: String {
        switch self {
        case .preparing:
            return "clock.fill"
        case .ready:
            return "checkmark.circle.fill"
        case .delivered:
            return "bag.fill.badge.plus"
        }
    }
}

nonisolated struct ZahmaOrder: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let businessDate: String
    let orderNumber: Int
    let publicToken: String
    var status: OrderStatus
    let createdAt: Date
    var updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case businessDate = "business_date"
        case orderNumber = "order_number"
        case publicToken = "public_token"
        case status
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

nonisolated struct AuthSession: Codable, Equatable, Sendable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: Date
    let userEmail: String?
    let userId: String

    var isExpiringSoon: Bool {
        Date().addingTimeInterval(60) >= expiresAt
    }
}

nonisolated struct OrderStatusUndoAction: Equatable, Sendable {
    let orderId: UUID
    let orderNumber: Int
    let previousStatus: OrderStatus
    let newStatus: OrderStatus

    var messageArabic: String {
        "تم تغيير طلب #\(orderNumber) إلى «\(newStatus.titleArabic)»"
    }
}

nonisolated enum ZahmaError: LocalizedError, Equatable, Sendable {
    case offline
    case missingConfig
    case invalidCredentials
    case unauthorized
    case invalidOrderURL
    case invalidResponse
    case network(String)
    case server(String)

    var errorDescription: String? {
        switch self {
        case .offline:
            return "انقطع الاتصال بالإنترنت. تأكد من الشبكة وحاول مرة ثانية."
        case .missingConfig:
            return "إعدادات Supabase ناقصة. انسخ Config.example.plist باسم Config.plist وعبي البيانات المطلوبة."
        case .invalidCredentials:
            return "البريد الإلكتروني أو كلمة المرور غير صحيحة."
        case .unauthorized:
            return "انتهت جلسة الدخول. سجّل دخولك مرة ثانية للمتابعة."
        case .invalidOrderURL:
            return "رابط صفحة الطلب غير صحيح. راجع قيمة ORDER_PAGE_BASE_URL في Config.plist."
        case .invalidResponse:
            return "وصل رد غير متوقع من السيرفر. حاول مرة ثانية."
        case .network(let message):
            return "مشكلة في الاتصال: \(message)"
        case .server(let message):
            return message
        }
    }
}

nonisolated enum RiyadhDateHelper {
    static let timeZone = TimeZone(identifier: "Asia/Riyadh") ?? TimeZone(secondsFromGMT: 3 * 3600)!

    static func formattedToday(from date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ar_SA")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "EEEE، d MMMM yyyy"
        return formatter.string(from: date)
    }

    static func formattedTime(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ar_SA")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: date)
    }
}
