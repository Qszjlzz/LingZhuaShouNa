import Foundation
import SwiftData

@Model
final class CaptureRecord {
    var id: UUID
    @Attribute(.externalStorage) var imageData: Data
    var createdAt: Date
    @Attribute(.externalStorage) var sortingData: Data? = nil

    init(imageData: Data) {
        id = UUID()
        self.imageData = imageData
        createdAt = Date()
    }
}
