import CoreML
import CoreGraphics
import CoreVideo
import Foundation

/// Confined to RoomLens. The model has no network or Photos dependency.
struct PhotoObjectDetector {
    struct Hit {
        let code: Int
        let score: Float
        let box: CGRect
    }

    private static let side = 512
    private let model: MLModel

    init() throws {
        guard let file = Bundle.main.url(forResource: "NestObjects", withExtension: "mlmodelc") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let configuration = MLModelConfiguration()
        #if targetEnvironment(simulator)
        configuration.computeUnits = .cpuOnly
        #endif
        model = try MLModel(contentsOf: file, configuration: configuration)
    }

    func detect(_ image: CGImage) throws -> [Hit] {
        let (buffer, size) = try Self.prepare(image)
        let input = try MLDictionaryFeatureProvider(dictionary: ["photo": MLFeatureValue(pixelBuffer: buffer)])
        let result = try model.prediction(from: input)
        guard let values = result.featureValue(for: "predictions")?.multiArrayValue else {
            throw CocoaError(.coderValueNotFound)
        }
        return try Self.decode(values, size: size)
    }

    /// Input has already been oriented by ImageIO. The top left stays fixed in both spaces.
    private static func prepare(_ image: CGImage) throws -> (CVPixelBuffer, CGSize) {
        var output: CVPixelBuffer?
        let options = [kCVPixelBufferCGImageCompatibilityKey: true, kCVPixelBufferCGBitmapContextCompatibilityKey: true]
        guard CVPixelBufferCreate(nil, side, side, kCVPixelFormatType_32BGRA, options as CFDictionary, &output) == kCVReturnSuccess,
              let output, CVPixelBufferLockBaseAddress(output, []) == kCVReturnSuccess else {
            throw CocoaError(.coderInvalidValue)
        }
        defer { CVPixelBufferUnlockBaseAddress(output, []) }
        let bitmap = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(output), width: side, height: side,
                                      bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(output),
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmap) else {
            throw CocoaError(.coderInvalidValue)
        }
        let ratio = CGFloat(side) / CGFloat(max(image.width, image.height))
        let size = CGSize(width: max(1, (CGFloat(image.width) * ratio).rounded()),
                          height: max(1, (CGFloat(image.height) * ratio).rounded()))
        context.setFillColor(gray: 114 / 255, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(origin: .init(x: 0, y: CGFloat(side) - size.height), size: size))
        return (output, size)
    }

    static func decode(_ array: MLMultiArray, size: CGSize) throws -> [Hit] {
        guard array.dataType == .float32, array.shape.map(\.intValue) == [1, 5376, 84],
              size.width > 0, size.height > 0 else { throw CocoaError(.coderInvalidValue) }
        let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
        var candidates = [Hit]()
        // Core ML may return a strided tensor. Never assume a contiguous last axis.
        array.withUnsafeBufferPointer(ofType: Float.self) { values in
            let rowStride = array.strides[1].intValue
            let channelStride = array.strides[2].intValue
            var row = 0
            for step in [8, 16, 32] {
                let count = side / step
                for i in 0..<(count * count) {
                    let offset = row * rowStride
                    row += 1
                    var score: Float = 0.36
                    var code = -1
                    for k in 0..<80 {
                        let confidence = values[offset + (k + 4) * channelStride]
                        if confidence > score && confidence <= 1 { code = k; score = confidence }
                    }
                    guard code >= 0 else { continue }
                    let sx = CGFloat(step) / size.width
                    let sy = CGFloat(step) / size.height
                    let x = (CGFloat(values[offset]) + CGFloat(i % count)) * sx
                    let y = (CGFloat(values[offset + channelStride]) + CGFloat(i / count)) * sy
                    let w = exp(CGFloat(values[offset + 2 * channelStride])) * sx
                    let h = exp(CGFloat(values[offset + 3 * channelStride])) * sy
                    guard x.isFinite, y.isFinite, w.isFinite, h.isFinite, w > 0, h > 0 else { continue }
                    let rect = CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h).intersection(unit)
                    guard !rect.isNull, min(rect.width, rect.height) > 0.018, rect.width * rect.height > 0.0016,
                          rect.width * rect.height >= w * h * 0.48 else { continue }
                    candidates.append(.init(code: code, score: score, box: rect))
                }
            }
        }
        try Task.checkCancellation()
        var kept = [Hit]()
        for candidate in candidates.sorted(by: { $0.score > $1.score }) {
            if !kept.contains(where: { existing in
                let a = candidate.box, b = existing.box
                let intersection = a.intersection(b)
                guard !intersection.isNull else { return false }
                let common = intersection.width * intersection.height
                let ratio = common / (a.width * a.height + b.width * b.height - common)
                return ratio > 0.42 || (candidate.code == existing.code && common > 0.85 * min(a.width * a.height, b.width * b.height))
            }) { kept.append(candidate) }
        }
        return kept
    }

    // Only categories relevant to organizing are exposed. Similar containers need a human check.
    private static let labels: [Int: (String, OrganizingGroup)] = [
        24: ("背包", .daily), 25: ("雨伞", .daily), 26: ("手提包", .daily), 27: ("领带", .clothes),
        28: ("行李箱", .storage), 39: ("瓶子", .drinks), 40: ("高脚杯", .drinks), 41: ("杯子", .drinks),
        42: ("叉子", .drinks), 44: ("勺子", .drinks), 45: ("碗", .drinks), 58: ("盆栽", .plants),
        62: ("显示屏", .equipment), 63: ("笔记本电脑", .equipment), 64: ("鼠标", .equipment),
        65: ("遥控器", .equipment), 66: ("键盘", .equipment), 67: ("手机", .equipment),
        73: ("书本", .study), 74: ("时钟", .daily), 75: ("花瓶", .plants),
        76: ("剪刀", .daily), 77: ("毛绒玩具", .daily), 78: ("吹风机", .care), 79: ("牙刷", .care)
    ]

    static func scan(_ hits: [Hit], scene: String?, photo: OrganizingPhoto) -> OrganizingScan {
        let equipment = hits.contains { [63, 64, 66].contains($0.code) && $0.score > 0.50 }
        let workspace = equipment || scene == "书桌"
        let closeUp = ["相机特写", "包袋特写"].contains(scene ?? "")
        let explicitScene = ["厨房台面", "洗手台", "鞋柜外观", "沙发", "床", "收纳柜"].contains(scene ?? "")
        let items = hits.compactMap { hit -> OrganizingObservation? in
            guard !closeUp, let (name, group) = labels[hit.code], hit.box.width * hit.box.height < 0.82 else { return nil }
            if scene == "鞋柜外观" && hit.code == 65 { return nil }
            if hit.code == 75 && hits.contains(where: { $0.code == 58 && $0.box.contains(CGPoint(x: hit.box.midX, y: hit.box.midY)) }) { return nil }
            // In a front-facing desk view, a row of upright spines near the top
            // usually belongs to the shelf behind the desk. Do not ask to move it.
            if workspace && hit.code == 73 && hit.box.midY < 0.45 && (hit.box.height > hit.box.width || hit.score < 0.55) { return nil }
            if workspace && hit.code == 58 && hit.box.maxY < 0.20 { return nil }
            if hit.code == 66 && hits.contains(where: { $0.code == 63 && $0.box.contains(CGPoint(x: hit.box.midX, y: hit.box.midY)) }) { return nil }
            if hit.code == 73 && min(hit.box.width, hit.box.height) < 0.047 && hit.score < 0.48 { return nil }
            let check = hit.score < 0.58 || group == .drinks || [28, 65, 74, 75, 76].contains(hit.code)
                || (group == .study && !workspace && scene != "开放架")
            return .init(group: group, name: name, box: hit.box, photo: photo, uncertain: check,
                         keepsInPlace: [62, 63, 66].contains(hit.code), localized: true)
        }
        let furniture = hits.first { [57, 59, 60].contains($0.code) && $0.score > 0.62 }
        var kind = OrganizingKind.fromScene(scene ?? "")
        let suggestionByScene: [String: FurnitureKind] = ["沙发": .sofa, "床": .bed, "收纳柜": .cabinet, "鞋柜外观": .shoes]
        var suggestion = suggestionByScene[scene ?? ""]
        let booksAndCups = hits.contains { $0.code == 73 } && hits.contains { $0.code == 41 && $0.score > 0.6 }
        if kind == .corner, !explicitScene, !closeUp, equipment || booksAndCups { kind = .desk }
        if kind == .corner && !explicitScene && !closeUp {
            switch furniture?.code {
            case 57: suggestion = .sofa
            case 59: if (furniture?.score ?? 0) > 0.78 { suggestion = .bed }
            case 60: suggestion = .table; kind = .desk
            default: break
            }
        }
        return .init(kind: kind, observations: items, source: items.isEmpty ? .unavailable : .device,
                     elapsedMS: 0, suggestedFurniture: suggestion,
                     sceneHint: explicitScene || closeUp ? scene : nil)
    }
}
