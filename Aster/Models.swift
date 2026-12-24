import Foundation

struct Category: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var colorHex: String
    var symbolName: String
    var sortOrder: Int
    var apps: [LauncherApp] = []
}

struct LauncherApp: Codable, Identifiable, Equatable {
    enum IconType: String, Codable, CaseIterable, Identifiable {
        case symbol, photo
        var id: Self { self }
    }

    var id = UUID()
    var name: String
    var launchURL: String
    var browserFallbackURL: String?
    var iconType: IconType = .symbol
    var iconReference: String
    var sortOrder = 0
}

struct UserPreferences: Codable, Equatable {
    enum Appearance: String, Codable, CaseIterable, Identifiable {
        case system, light, dark
        var id: Self { self }
    }

    var appearance: Appearance = .system
    var hapticsEnabled = true
    var quickLaunchEnabled = false
}

struct LauncherData: Codable, Equatable {
    var categories: [Category]
    var preferences = UserPreferences()

    static func defaults() -> Self {
        var categories = [
            Category(name: "AI", colorHex: "#9674EF", symbolName: "sparkles", sortOrder: 0),
            Category(name: "SNS", colorHex: "#469DF5", symbolName: "bubble.left.and.bubble.right", sortOrder: 1),
            Category(name: "Tools", colorHex: "#35C6A0", symbolName: "wrench", sortOrder: 2),
            Category(name: "Games", colorHex: "#F3A64A", symbolName: "gamecontroller", sortOrder: 3),
            Category(name: "Media", colorHex: "#ED719D", symbolName: "play.rectangle", sortOrder: 4),
            Category(name: "More", colorHex: "#E5C95C", symbolName: "ellipsis", sortOrder: 5)
        ]
        for preset in AppPreset.all {
            categories[preset.category].apps.append(preset.makeApp(at: categories[preset.category].apps.count))
        }
        return Self(categories: categories)
    }

    mutating func normalizeOrder() {
        for index in categories.indices {
            categories[index].sortOrder = index
            for appIndex in categories[index].apps.indices {
                categories[index].apps[appIndex].sortOrder = appIndex
            }
        }
    }
}

struct AppPreset: Identifiable {
    let name: String
    let url: String
    let symbol: String
    let category: Int
    var id: String { url }

    func makeApp(at index: Int) -> LauncherApp {
        LauncherApp(name: name, launchURL: url, browserFallbackURL: browserFallbackURL,
                    iconReference: symbol, sortOrder: index)
    }

    let browserFallbackURL: String?

    init(name: String, url: String, symbol: String, category: Int, browserFallbackURL: String? = nil) {
        self.name = name
        self.url = url
        self.symbol = symbol
        self.category = category
        self.browserFallbackURL = browserFallbackURL
    }

    static let all = [
        Self(name: "ChatGPT", url: "https://chatgpt.com/open-app", symbol: "sparkles", category: 0, browserFallbackURL: "https://chatgpt.com"),
        Self(name: "Claude", url: "https://claude.ai/new", symbol: "sun.max", category: 0, browserFallbackURL: "https://claude.ai"),
        Self(name: "Gemini", url: "https://gemini.google.com/chat", symbol: "diamond", category: 0, browserFallbackURL: "https://gemini.google.com/app"),
        Self(name: "LINE", url: "https://line.me/R/", symbol: "message.fill", category: 1),
        Self(name: "Discord", url: "https://discord.com/app", symbol: "headphones", category: 1),
        Self(name: "Instagram", url: "https://www.instagram.com", symbol: "camera", category: 1),
        Self(name: "YouTube", url: "https://www.youtube.com", symbol: "play.rectangle.fill", category: 4),
        Self(name: "Apple Web", url: "https://www.apple.com", symbol: "globe", category: 5)
    ]
}
