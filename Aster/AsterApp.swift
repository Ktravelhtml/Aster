import SwiftUI

@main
struct AsterApp: App {
    @State private var store: LocalStorage

    init() {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--aster-ui-test"), let defaults = UserDefaults(suiteName: "AsterUITests") {
            let fixture = LocalStorage(defaults: defaults)
            fixture.update { data in
                data = .defaults()
                data.preferences.appearance = arguments.contains("--aster-ui-dark") ? .dark : .light
                data.preferences.quickLaunchEnabled = arguments.contains("--aster-ui-quick")
                let unavailable = LauncherApp(name: "Unsupported", launchURL: "aster-uitest-unhandled://open",
                                              iconReference: "app")
                data.categories[0].apps = [unavailable]
                var mediaApp = unavailable
                mediaApp.id = UUID()
                data.categories[4].apps = [mediaApp]
                data.categories[2].apps = (1...24).map {
                    LauncherApp(name: "Tool \($0)", launchURL: "aster-uitest-unhandled://open", iconReference: "wrench")
                }
            }
            _store = State(initialValue: fixture)
            return
        }
        #endif
        _store = State(initialValue: LocalStorage())
    }

    var body: some Scene {
        WindowGroup {
            HomeView(store: store)
                .preferredColorScheme(store.data.preferences.appearance.colorScheme)
        }
    }
}

extension UserPreferences.Appearance {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

extension Color {
    init(asterHex: String) {
        let (red, green, blue) = Self.rgb(asterHex)
        self.init(red: red, green: green, blue: blue)
    }

    static func contrastingForeground(for hex: String) -> Color {
        let (red, green, blue) = rgb(hex)
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        return luminance > 0.179 ? .black : .white
    }

    private static func rgb(_ hex: String) -> (Double, Double, Double) {
        let value = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x9674EF
        return (Double(value >> 16 & 255) / 255, Double(value >> 8 & 255) / 255, Double(value & 255) / 255)
    }
}

enum DesignTokens {
    static let controller: CGFloat = 68
    static let panelRadius: CGFloat = 35
    static let stage = "launcher-stage"
    static let select = Animation.smooth(duration: 0.15)
    static let expand = Animation.spring(duration: 0.34, bounce: 0.14)
    static let collapse = Animation.smooth(duration: 0.24)
    static let fade = Animation.easeOut(duration: 0.15)
}
