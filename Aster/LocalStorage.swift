import Foundation
import Observation

@Observable @MainActor
final class LocalStorage {
    private static let key = "aster.launcher.v1"
    private let defaults: UserDefaults
    private(set) var data: LauncherData
    var saveFailed = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let bytes = defaults.data(forKey: Self.key),
           var saved = try? JSONDecoder().decode(LauncherData.self, from: bytes),
           saved.categories.count == RadialDirection.count,
           Set(saved.categories.map(\.id)).count == RadialDirection.count {
            saved.categories.sort { $0.sortOrder < $1.sortOrder }
            for index in saved.categories.indices {
                saved.categories[index].apps.sort { $0.sortOrder < $1.sortOrder }
            }
            saved.normalizeOrder()
            data = saved
        } else {
            data = .defaults()
        }
    }

    @discardableResult
    func update(_ change: (inout LauncherData) -> Void) -> Bool {
        var updated = data
        change(&updated)
        updated.normalizeOrder()
        guard let bytes = try? JSONEncoder().encode(updated) else {
            saveFailed = true
            return false
        }
        let removed = Self.photoNames(in: data).subtracting(Self.photoNames(in: updated))
        defaults.set(bytes, forKey: Self.key)
        data = updated
        for name in removed { Task { await IconFiles.shared.remove(name) } }
        return true
    }

    private static func photoNames(in data: LauncherData) -> Set<String> {
        Set(data.categories.flatMap(\.apps).filter { $0.iconType == .photo }.map(\.iconReference))
    }
}
