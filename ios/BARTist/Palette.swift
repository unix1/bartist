import SwiftUI
import UIKit

enum Appearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    var userInterfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }

    func applyToWindows() {
        #if WIDGET_EXTENSION
        return
        #else
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            windowScene.keyWindow?.overrideUserInterfaceStyle = userInterfaceStyle
            for window in windowScene.windows {
                window.overrideUserInterfaceStyle = userInterfaceStyle
            }
        }
        #endif
    }
}

enum Palette {
    static let backgroundUIColor = adaptive(
        light: UIColor(red: 243 / 255, green: 244 / 255, blue: 246 / 255, alpha: 1),
        dark: UIColor(red: 14 / 255, green: 17 / 255, blue: 22 / 255, alpha: 1)
    )
    static let background = Color(uiColor: backgroundUIColor)
    static let card = Color(uiColor: adaptive(
        light: .white,
        dark: UIColor(red: 26 / 255, green: 30 / 255, blue: 39 / 255, alpha: 1)
    ))
    static let row = Color(uiColor: adaptive(
        light: UIColor(red: 247 / 255, green: 249 / 255, blue: 252 / 255, alpha: 1),
        dark: UIColor(red: 36 / 255, green: 41 / 255, blue: 54 / 255, alpha: 1)
    ))
    static let line = Color(uiColor: adaptive(
        light: UIColor(red: 229 / 255, green: 231 / 255, blue: 235 / 255, alpha: 1),
        dark: UIColor(red: 50 / 255, green: 56 / 255, blue: 71 / 255, alpha: 1)
    ))
    static let text = Color(uiColor: adaptive(
        light: UIColor(red: 26 / 255, green: 26 / 255, blue: 26 / 255, alpha: 1),
        dark: UIColor(red: 240 / 255, green: 242 / 255, blue: 245 / 255, alpha: 1)
    ))
    static let muted = Color(uiColor: adaptive(
        light: UIColor(red: 92 / 255, green: 92 / 255, blue: 92 / 255, alpha: 1),
        dark: UIColor(red: 155 / 255, green: 163 / 255, blue: 176 / 255, alpha: 1)
    ))
    static let blueDark = Color(uiColor: adaptive(
        light: UIColor(red: 43 / 255, green: 95 / 255, blue: 154 / 255, alpha: 1),
        dark: UIColor(red: 139 / 255, green: 184 / 255, blue: 232 / 255, alpha: 1)
    ))

    static func background(for scheme: ColorScheme?) -> Color {
        pick(scheme, light: Color(red: 243 / 255, green: 244 / 255, blue: 246 / 255), dark: Color(red: 14 / 255, green: 17 / 255, blue: 22 / 255), system: background)
    }

    static func card(for scheme: ColorScheme?) -> Color {
        pick(scheme, light: .white, dark: Color(red: 26 / 255, green: 30 / 255, blue: 39 / 255), system: card)
    }

    static func row(for scheme: ColorScheme?) -> Color {
        pick(scheme, light: Color(red: 247 / 255, green: 249 / 255, blue: 252 / 255), dark: Color(red: 36 / 255, green: 41 / 255, blue: 54 / 255), system: row)
    }

    static func line(for scheme: ColorScheme?) -> Color {
        pick(scheme, light: Color(red: 229 / 255, green: 231 / 255, blue: 235 / 255), dark: Color(red: 50 / 255, green: 56 / 255, blue: 71 / 255), system: line)
    }

    static func text(for scheme: ColorScheme?) -> Color {
        pick(scheme, light: Color(red: 26 / 255, green: 26 / 255, blue: 26 / 255), dark: Color(red: 240 / 255, green: 242 / 255, blue: 245 / 255), system: text)
    }

    static func muted(for scheme: ColorScheme?) -> Color {
        pick(scheme, light: Color(red: 92 / 255, green: 92 / 255, blue: 92 / 255), dark: Color(red: 155 / 255, green: 163 / 255, blue: 176 / 255), system: muted)
    }

    static func blueDark(for scheme: ColorScheme?) -> Color {
        pick(scheme, light: Color(red: 43 / 255, green: 95 / 255, blue: 154 / 255), dark: Color(red: 139 / 255, green: 184 / 255, blue: 232 / 255), system: blueDark)
    }

    /// BART Real-Time API `color` / official line colors.
    static func bartLine(_ name: String) -> Color {
        switch name.uppercased() {
        case "BLUE": Color(red: 0, green: 153 / 255, blue: 204 / 255)
        case "GREEN": Color(red: 51 / 255, green: 153 / 255, blue: 51 / 255)
        case "ORANGE": Color(red: 1, green: 153 / 255, blue: 51 / 255)
        case "RED": Color(red: 1, green: 0, blue: 0)
        case "YELLOW": Color(red: 1, green: 1, blue: 51 / 255)
        case "WHITE", "BEIGE": Color(red: 213 / 255, green: 207 / 255, blue: 163 / 255)
        case "PURPLE": Color(red: 140 / 255, green: 104 / 255, blue: 166 / 255)
        default: muted
        }
    }

    private static func pick(_ scheme: ColorScheme?, light: Color, dark: Color, system: Color) -> Color {
        switch scheme {
        case .dark: dark
        case .light: light
        case nil: system
        @unknown default: system
        }
    }

    private static func adaptive(light: UIColor, dark: UIColor) -> UIColor {
        UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        }
    }
}
