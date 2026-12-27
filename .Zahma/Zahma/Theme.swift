import SwiftUI

enum ZahmaTheme {
    static let background = Color(red: 0.984, green: 0.973, blue: 0.953) // #FBF8F3
    static let surface = Color.white
    static let border = Color(red: 0.922, green: 0.890, blue: 0.839) // #EBE3D6
    static let ink = Color(red: 0.122, green: 0.102, blue: 0.090) // #1F1A17
    static let muted = Color(red: 0.420, green: 0.380, blue: 0.345) // #6B6158

    static let preparingBG = Color(red: 1.0, green: 0.961, blue: 0.890)
    static let preparingFG = Color(red: 0.604, green: 0.357, blue: 0.0)
    static let preparingDot = Color(red: 0.851, green: 0.541, blue: 0.071)

    static let readyBG = Color(red: 0.906, green: 0.973, blue: 0.933)
    static let readyFG = Color(red: 0.059, green: 0.420, blue: 0.196)
    static let readyDot = Color(red: 0.086, green: 0.639, blue: 0.290)

    static let deliveredBG = Color(red: 0.933, green: 0.949, blue: 0.965)
    static let deliveredFG = Color(red: 0.200, green: 0.255, blue: 0.333)
    static let deliveredDot = Color(red: 0.392, green: 0.455, blue: 0.545)

    static let dangerBG = Color(red: 0.996, green: 0.949, blue: 0.949)
    static let dangerFG = Color(red: 0.706, green: 0.137, blue: 0.094)

    static func badgeBackground(for status: OrderStatus) -> Color {
        switch status {
        case .preparing: return preparingBG
        case .ready: return readyBG
        case .delivered: return deliveredBG
        }
    }

    static func badgeForeground(for status: OrderStatus) -> Color {
        switch status {
        case .preparing: return preparingFG
        case .ready: return readyFG
        case .delivered: return deliveredFG
        }
    }

    static func dotColor(for status: OrderStatus) -> Color {
        switch status {
        case .preparing: return preparingDot
        case .ready: return readyDot
        case .delivered: return deliveredDot
        }
    }
}
