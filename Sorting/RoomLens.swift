import Foundation
import CoreML
import Vision
import ImageIO
import OSLog

struct Sighting: Codable, Identifiable {
    var id = UUID()
    var name: String
    var box: CGRect
    var score: Float
}

struct ScanEvidence: Codable {
    var scene: String
    var style: String
    var objects: [Sighting]
    var panels: [CGRect]
    var elapsedMS: Int
}

actor RoomLens {
    static let shared = RoomLens()
    private var detector: PhotoObjectDetector?

    private static let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
    private static let logger = Logger(subsystem: "com.qszjlzz.smartpaw.nest", category: "PhotoAnalysis")

    private struct Label {
        let identifiers: Set<String>
        let name: String
        let group: OrganizingGroup
        let minimum: Float
        let needsCheck: Bool

        init(_ identifiers: [String], _ name: String, _ group: OrganizingGroup, minimum: Float = 0.28, needsCheck: Bool = false) {
            self.identifiers = Set(identifiers)
            self.name = name
            self.group = group
            self.minimum = minimum
            self.needsCheck = needsCheck
        }
    }

    private struct Candidate {
        let label: Label
        // Vision classifies a region. This is the sampled area, which can contain several objects.
        let box: CGRect
        let score: Float
    }

    private static let labels: [Label] = [
        .init(["laptop", "laptop_computer"], "笔记本电脑", .equipment, minimum: 0.16),
        .init(["computer_monitor"], "显示屏", .equipment, minimum: 0.20),
        .init(["computer_keyboard"], "键盘", .equipment, minimum: 0.25),
        .init(["computer_mouse"], "鼠标", .equipment, minimum: 0.30),
        .init(["cellular_telephone", "mobile_phone"], "手机", .equipment, minimum: 0.27),
        .init(["book", "notebook"], "书本", .study),
        .init(["printed_page"], "纸张", .study, minimum: 0.29),
        .init(["pen", "pencil"], "笔", .study, minimum: 0.32),
        .init(["eyeglasses"], "眼镜", .daily, minimum: 0.30),
        .init(["scissors"], "剪刀", .daily, minimum: 0.34),
        .init(["backpack"], "背包", .daily, minimum: 0.35),
        .init(["toy", "stuffed_animals"], "玩具", .daily, minimum: 0.25, needsCheck: true),
        .init(["skin_care", "cosmetics", "makeup", "lipstick", "perfume"], "护肤或化妆用品", .care, needsCheck: true),
        .init(["mug", "coffee_mug", "cup"], "杯子", .drinks, minimum: 0.30, needsCheck: true),
        .init(["water_bottle", "bottle"], "瓶罐", .drinks, minimum: 0.21, needsCheck: true),
        .init(["bowl"], "碗", .drinks, minimum: 0.32, needsCheck: true),
        .init(["basket", "storage_bin"], "收纳盒或篮", .storage, minimum: 0.29, needsCheck: true),
        .init(["shirt", "jacket", "coat", "dress", "sweater", "jeans"], "衣物", .clothes, minimum: 0.36, needsCheck: true)
    ]

    func organizingScan(_ data: Data, photo: OrganizingPhoto = .original) throws -> OrganizingScan {
        let started = ContinuousClock.now
        guard let image = Self.image(data, size: 1_024) else { throw CocoaError(.fileReadCorruptFile) }
        try Task.checkCancellation()
        let hits: [PhotoObjectDetector.Hit]
        do {
            if detector == nil { detector = try PhotoObjectDetector() }
            hits = try detector?.detect(image) ?? []
        } catch {
            try Task.checkCancellation()
            Self.logger.error("Object detection unavailable. Using region classification.")
            hits = []
        }
        let analysis = try? inspect(image, regions: hits.isEmpty)
        try Task.checkCancellation()
        var result = PhotoObjectDetector.scan(hits, scene: analysis?.scene, photo: photo)
        result.surfaceMap = PhotoSurface(image: image)
        if !result.observations.isEmpty || analysis == nil || ["相机特写", "包袋特写", "鞋柜外观"].contains(analysis?.scene ?? "") {
            result.elapsedMS = Self.milliseconds(since: started)
            return result
        }
        // Only broad areas are known here. Do not treat them as precise item locations.
        let fallback = hits.isEmpty ? analysis : try? inspect(image)
        try Task.checkCancellation()
        guard let analysis = fallback else { return result }
        var bestByGroup: [OrganizingGroup: Candidate] = [:]
        for candidate in analysis.candidates {
            let group = candidate.label.group
            if let best = bestByGroup[group], best.score >= candidate.score { continue }
            bestByGroup[group] = candidate
        }
        let observations = OrganizingGroup.allCases.compactMap { group -> OrganizingObservation? in
            guard let candidate = bestByGroup[group] else { return nil }
            let tentative = candidate.label.needsCheck || candidate.score < 0.36
            let keep = group == .equipment && ["显示屏", "键盘", "笔记本电脑"].contains(candidate.label.name)
            return .init(group: group, name: tentative ? nil : candidate.label.name, box: candidate.box,
                         photo: photo, uncertain: tentative, keepsInPlace: keep && !tentative)
        }
        return OrganizingScan(kind: result.kind == .corner ? OrganizingKind.fromScene(analysis.scene) : result.kind, observations: observations,
                              source: observations.isEmpty ? .unavailable : .device, elapsedMS: Self.milliseconds(since: started),
                              suggestedFurniture: result.suggestedFurniture, surfaceMap: result.surfaceMap,
                              sceneHint: result.sceneHint)
    }

    // The prior UI still reads its original model and uses the same Vision evidence when reanalyzing a photo.
    func analyze(_ data: Data) throws -> ScanEvidence {
        let started = ContinuousClock.now
        guard let image = Self.image(data, size: 1_024) else { throw CocoaError(.fileReadCorruptFile) }
        let analysis = try inspect(image)
        var groups = Set<OrganizingGroup>()
        let objects = analysis.candidates.sorted { $0.score > $1.score }.compactMap { candidate -> Sighting? in
            guard !candidate.label.needsCheck, groups.insert(candidate.label.group).inserted else { return nil }
            return Sighting(name: candidate.label.name, box: candidate.box, score: candidate.score)
        }
        let rectangles = VNDetectRectanglesRequest()
        rectangles.maximumObservations = 12
        rectangles.minimumSize = 0.09
        rectangles.minimumConfidence = 0.65
        try? VNImageRequestHandler(cgImage: image).perform([rectangles])
        let panels = (rectangles.results ?? []).map { Self.topLeft($0.boundingBox) }
            .filter { $0.width * $0.height < 0.85 }
        return ScanEvidence(scene: analysis.scene, style: "", objects: objects, panels: panels,
                            elapsedMS: Self.milliseconds(since: started))
    }

    func organizingPreference(_ data: Data) throws -> OrganizingPreference? {
        guard let image = Self.image(data, size: 768) else { throw CocoaError(.fileReadCorruptFile) }
        let scores = try Self.classify(image)
        // Only suggest a feature visible in the reference. The user chooses which style to borrow.
        return (scores["bookshelf"] ?? 0) >= 0.58 || (scores["shelving"] ?? 0) >= 0.58 ? .shelf : nil
    }

    private func inspect(_ image: CGImage, regions: Bool = true) throws -> (scene: String, candidates: [Candidate]) {
        let whole = try Self.classify(image)
        let candidates = regions ? try classifyRegions(image) : []
        return (Self.scene(whole, candidates: candidates), candidates)
    }

    private func classifyRegions(_ image: CGImage) throws -> [Candidate] {
        let saliency = VNGenerateObjectnessBasedSaliencyImageRequest()
        Self.configureSimulatorCompute(for: saliency)
        try? VNImageRequestHandler(cgImage: image).perform([saliency])
        let areas = (saliency.results?.first?.salientObjects ?? [])
            .map { Self.topLeft($0.boundingBox).intersection(Self.unit) }
            .filter { $0.width >= 0.09 && $0.height >= 0.09 && $0.width * $0.height < 0.55 }
            .prefix(3)
        let columns = image.width >= image.height ? 3 : 2
        let rows = 6 / columns
        let tiles = (0..<(columns * rows)).map { index in
            CGRect(x: Double(index % columns) / Double(columns), y: Double(index / columns) / Double(rows),
                   width: 1 / Double(columns), height: 1 / Double(rows))
        }
        var candidates: [Candidate] = []
        for box in Array(areas) + tiles {
            try Task.checkCancellation()
            let pixels = box.applying(.init(scaleX: CGFloat(image.width), y: CGFloat(image.height))).integral
            guard let region = image.cropping(to: pixels), let scores = try? Self.classify(region) else { continue }
            for label in Self.labels {
                let score = label.identifiers.compactMap { scores[$0] }.max() ?? 0
                guard score >= label.minimum else { continue }
                if label.group == .study,
                   max(scores["screenshot"] ?? 0, scores["computer_monitor"] ?? 0) > score { continue }
                candidates.append(Candidate(label: label, box: box, score: score))
            }
        }
        return candidates
    }

    private static func scene(_ whole: [String: Float], candidates: [Candidate]) -> String {
        func score(_ names: String...) -> Float { names.compactMap { whole[$0] }.max() ?? 0 }
        if score("camera") >= 0.68 && score("furniture") < 0.25 { return "相机特写" }
        if score("purse", "briefcase", "suitcase") > 0.46 && score("furniture") < 0.15 { return "包袋特写" }
        if score("kitchen_sink", "kitchen_countertop", "kitchen") >= 0.36 || score("cookware") >= 0.4 { return "厨房台面" }
        if score("washbasin", "bathroom") >= 0.2 { return "洗手台" }
        if score("footwear", "shoes") >= 0.45 && score("structure") > 0.25 { return "鞋柜外观" }
        if score("wardrobe", "closet") >= 0.48 { return "衣柜" }
        if score("desk") >= 0.4 || score("laptop", "computer_keyboard") > 0.45 { return "书桌" }
        if score("bookshelf") >= 0.54 && score("book") > 0.28 || score("bookshelf") >= 0.80 { return "开放架" }
        if score("sofa") > 0.72 { return "沙发" }
        if score("bed") > 0.72 { return "床" }
        if score("cabinet") > 0.32 && score("door", "closet") > 0.24 { return "收纳柜" }
        if candidates.contains(where: { $0.label.group == .equipment }) { return "书桌" }
        return "其他"
    }

    private static func classify(_ image: CGImage) throws -> [String: Float] {
        try Task.checkCancellation()
        let classifier = VNClassifyImageRequest()
        configureSimulatorCompute(for: classifier)
        do {
            #if targetEnvironment(simulator)
            // Some simulator runtimes cannot create Vision's RGBA transfer buffer.
            // Core Graphics supplies an equivalent, supported BGRA image instead.
            let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
            var buffer: CVPixelBuffer?
            let options = [kCVPixelBufferCGImageCompatibilityKey: true, kCVPixelBufferCGBitmapContextCompatibilityKey: true]
            guard CVPixelBufferCreate(nil, image.width, image.height, kCVPixelFormatType_32BGRA,
                                      options as CFDictionary, &buffer) == kCVReturnSuccess, let buffer,
                  CVPixelBufferLockBaseAddress(buffer, []) == kCVReturnSuccess else { throw CocoaError(.coderInvalidValue) }
            do {
                defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
                guard let raster = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: image.width, height: image.height,
                                             bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmapInfo) else { throw CocoaError(.coderInvalidValue) }
                raster.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            }
            try VNImageRequestHandler(cvPixelBuffer: buffer).perform([classifier])
            #else
            try VNImageRequestHandler(cgImage: image).perform([classifier])
            #endif
        } catch {
            let failure = error as NSError
            logger.error("Vision classification failed (\(failure.domain, privacy: .public), \(failure.code)).")
            throw error
        }
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["GUIDE_EVAL_FOLDER"] != nil, image.width >= 490 {
            print("GUIDE_SCENE", image.width, image.height, (classifier.results ?? []).prefix(6).map { "\($0.identifier)=\(Int(100 * $0.confidence))" })
        }
        #endif
        return Dictionary((classifier.results ?? []).map { ($0.identifier.lowercased(), $0.confidence) },
                          uniquingKeysWith: { max($0, $1) })
    }

    private static func configureSimulatorCompute(for request: VNRequest) {
        #if targetEnvironment(simulator)
        // The simulator's default Vision compute context can be unavailable while CPU is supported.
        guard let stages = try? request.supportedComputeStageDevices else { return }
        for (stage, devices) in stages {
            if let cpu = devices.first(where: { if case .cpu = $0 { true } else { false } }) {
                request.setComputeDevice(cpu, for: stage)
            }
        }
        #endif
    }

    private static func topLeft(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: 1 - rect.maxY, width: rect.width, height: rect.height)
    }

    private static func milliseconds(since started: ContinuousClock.Instant) -> Int {
        let elapsed = started.duration(to: .now).components
        return Int(elapsed.seconds * 1_000 + elapsed.attoseconds / 1_000_000_000_000_000)
    }

    static func image(_ data: Data, size: Int = 1_280) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                       kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceThumbnailMaxPixelSize: size] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    }
}
