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
        let value = UInt32(asterHex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x9674EF
        self.init(red: Double(value >> 16 & 255) / 255,
                  green: Double(value >> 8 & 255) / 255,
                  blue: Double(value & 255) / 255)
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
