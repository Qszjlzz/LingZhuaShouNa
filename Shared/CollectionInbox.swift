import Foundation

struct CollectionImport: Codable, Identifiable, Equatable {
    var id = UUID()
    var createdAt = Date()
    var text: String
    var images: [Data]
    var warning: String? = nil
}

enum CollectionInbox {
    static let appGroup = "group.com.qszjlzz.smartpaw.nest.collections"
    static func directory(testing: Bool = false) throws -> URL {
        let base: URL
        if testing { base = URL.applicationSupportDirectory.appendingPathComponent("CollectionInboxTests", isDirectory: true) }
        else {
            guard let shared = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) else {
                throw CocoaError(.fileNoSuchFile, userInfo: [NSLocalizedDescriptionKey: "共享收件箱尚未配置，请在 Xcode 为主 App 和分享扩展启用同一 App Group。"])
            }
            base = shared
        }
        let url = base.appendingPathComponent("CollectionInbox", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    static func save(_ value: CollectionImport, to directory: URL) throws {
        guard value.images.count <= 20, value.images.reduce(0, { $0 + $1.count }) <= 15_000_000,
              !value.text.isEmpty || !value.images.isEmpty else { throw CocoaError(.fileWriteInapplicableStringEncoding) }
        let data = try JSONEncoder().encode(value)
        try data.write(to: directory.appendingPathComponent(value.id.uuidString + ".json"), options: .atomic)
    }
    static func read(from directory: URL) throws -> [CollectionImport] {
        try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .map { try JSONDecoder().decode(CollectionImport.self, from: Data(contentsOf: $0)) }
            .sorted { $0.createdAt > $1.createdAt }
    }
    static func remove(_ id: UUID, from directory: URL) throws {
        try FileManager.default.removeItem(at: directory.appendingPathComponent(id.uuidString + ".json"))
    }
}
