import Foundation
import LinkPresentation
import UniformTypeIdentifiers
import ImageIO

struct InspirationPreview {
    var title: String
    var image: Data?
    var resolvedURL: URL?
}

@MainActor
final class InspirationPreviewLoader {
    private let provider = LPMetadataProvider()
    init() { provider.timeout = 12 }
    func cancel() { provider.cancel() }
    func load(_ url: URL) async throws -> InspirationPreview {
        let metadata = try await provider.startFetchingMetadata(for: url)
        try Task.checkCancellation()
        let rawTitle = metadata.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let generic = rawTitle.replacingOccurrences(of: " ", with: "")
        let blocked = ["登录", "安全验证", "访问受限", "页面不见了", "Page Not Found", "Sign in"].contains { rawTitle.localizedCaseInsensitiveContains($0) }
            || ["小红书", "-小红书", "小红书-你的生活兴趣社区"].contains(generic)
            || metadata.url?.path.hasPrefix("/404") == true
        guard !blocked, !rawTitle.isEmpty else { throw URLError(.cannotParseResponse) }
        var photo: Data?
        let host = url.host?.lowercased() ?? ""
        let isXiaohongshu = host == "xiaohongshu.com" || host.hasSuffix(".xiaohongshu.com") || host == "xhslink.com" || host.hasSuffix(".xhslink.com")
        if let imageProvider = metadata.imageProvider {
            let data: Data? = try? await withCheckedThrowingContinuation { continuation in
                imageProvider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, error in
                    if let error { continuation.resume(throwing: error) } else { continuation.resume(returning: data) }
                }
            }
            if let data, data.count < 20_000_000,
               let candidate = LibraryImageData.downsample(data), !(isXiaohongshu && Self.isRedPlatformPlaceholder(candidate)) { photo = candidate }
        }
        try Task.checkCancellation()
        return InspirationPreview(title: rawTitle, image: photo, resolvedURL: metadata.url)
    }
    private static func isRedPlatformPlaceholder(_ data: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let bytes = image.dataProvider?.data as Data?, let pixels = CFDataGetBytePtr(bytes as CFData) else { return false }
        let components = image.bitsPerPixel / image.bitsPerComponent
        guard components >= 3, image.width > 0, image.height > 0 else { return false }
        var red = 0, sampled = 0
        for row in 0..<8 { for column in 0..<8 {
            let x = column * image.width / 8, y = row * image.height / 8
            let offset = y * image.bytesPerRow + x * components
            if pixels[offset] > 200 && pixels[offset + 1] < 90 && pixels[offset + 2] < 115 { red += 1 }
            sampled += 1
        } }
        return sampled > 0 && Double(red) / Double(sampled) > 0.65
    }
}
