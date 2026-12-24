import UIKit
import ImageIO
import UniformTypeIdentifiers

actor IconFiles {
    static let shared = IconFiles()

    enum ImageError: Error { case invalid }

    func write(_ bytes: Data) throws -> (String, Data) {
        guard let source = CGImageSourceCreateWithData(bytes as CFData, [
            kCGImageSourceShouldCache: false
        ] as CFDictionary),
        let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 192
        ] as CFDictionary) else { throw ImageError.invalid }

        let encoded = NSMutableData()
        guard let encoder = CGImageDestinationCreateWithData(encoded as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw ImageError.invalid }
        CGImageDestinationAddImage(encoder, image, [kCGImageDestinationLossyCompressionQuality: 0.84] as CFDictionary)
        guard CGImageDestinationFinalize(encoder) else { throw ImageError.invalid }

        var folder = try directory()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        let name = UUID().uuidString + ".jpg"
        let result = encoded as Data
        try result.write(to: folder.appendingPathComponent(name), options: .atomic)
        return (name, result)
    }

    func read(_ name: String) -> Data? {
        guard let url = url(for: name) else { return nil }
        return try? Data(contentsOf: url)
    }

    func remove(_ name: String) {
        if let url = url(for: name) { try? FileManager.default.removeItem(at: url) }
    }

    private func directory() throws -> URL {
        try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                    appropriateFor: nil, create: false).appendingPathComponent("Icons", isDirectory: true)
    }

    private func url(for name: String) -> URL? {
        guard name.hasSuffix(".jpg"), UUID(uuidString: String(name.dropLast(4))) != nil,
              let folder = try? directory() else { return nil }
        return folder.appendingPathComponent(name)
    }
}
