import UIKit

enum LaunchAddress {
    static func parse(_ input: String) -> URL? {
        let raw = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.contains(where: \.isWhitespace),
              let parts = URLComponents(string: raw),
              let scheme = parts.scheme?.lowercased(),
              !["file", "javascript", "data", "aster-launcher", "prefs", "app-prefs"].contains(scheme),
              let url = parts.url else { return nil }
        if ["https", "http"].contains(scheme), parts.host?.isEmpty != false { return nil }
        return url
    }
}

struct AppLauncher {
    typealias Open = @MainActor (URL, Bool) async -> Bool

    @MainActor
    static func launch(_ input: String, fallback: String? = nil, open: Open = systemOpen) async -> Bool {
        guard let url = LaunchAddress.parse(input) else { return false }
        if url.scheme?.lowercased() == "https", await open(url, true) { return true }
        let browserURL = fallback.flatMap(LaunchAddress.parse) ?? url
        return await open(browserURL, false)
    }

    @MainActor
    static func systemOpen(_ url: URL, universalOnly: Bool) async -> Bool {
        let options: [UIApplication.OpenExternalURLOptionsKey: Any] = universalOnly ? [.universalLinksOnly: true] : [:]
        return await UIApplication.shared.open(url, options: options)
    }
}
