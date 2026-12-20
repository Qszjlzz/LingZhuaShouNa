import UIKit
import Vision
import CoreImage

extension RoomLens {
    static func crop(_ data: Data, _ box: CGRect, margin: CGFloat = 0) -> CGImage? {
        guard let image = image(data) else { return nil }
        let rect = box.insetBy(dx:-margin,dy:-margin).intersection(CGRect(x:0,y:0,width:1,height:1))
        guard !rect.isEmpty else { return nil }
        return image.cropping(to:rect.applying(.init(scaleX:CGFloat(image.width),y:CGFloat(image.height))).integral)
    }

    func sticker(_ data:Data,box:CGRect) throws -> Data {
        guard let image = Self.crop(data,box,margin:0.045) else { throw CocoaError(.fileReadCorruptFile) }
        let handler = VNImageRequestHandler(cgImage:image)
        let request = VNGenerateForegroundInstanceMaskRequest()
        try handler.perform([request])
        guard let result = request.results?.first else { throw CocoaError(.fileReadUnknown) }
        let buffer = result.instanceMask
        CVPixelBufferLockBaseAddress(buffer,.readOnly)
        let h = CVPixelBufferGetHeight(buffer), w = CVPixelBufferGetWidth(buffer)
        let p = CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: UInt8.self)
        var votes = [Int:Int]()
        for y in stride(from:h/4,to:h*3/4,by:4) {
            for x in stride(from:w/4,to:w*3/4,by:4) {
                if let value = p?[y*CVPixelBufferGetBytesPerRow(buffer)+x],value>0 { votes[Int(value),default:0]+=1 }
            }
        }
        CVPixelBufferUnlockBaseAddress(buffer,.readOnly)
        guard let label = votes.max(by: { $0.value < $1.value })?.key else { throw CocoaError(.fileReadUnknown) }
        let cut = try result.generateMaskedImage(ofInstances:IndexSet(integer:label),from:handler,croppedToInstancesExtent:true)
        let ci = CIImage(cvPixelBuffer:cut)
        guard let cg = CIContext().createCGImage(ci,from:ci.extent),let png = UIImage(cgImage:cg).pngData() else { throw CocoaError(.fileReadUnknown) }
        return png
    }
}

struct DeskService {
    var base: String
    var key: String
    var model: String
    func request(image:Data,prompt:String,render:Bool) async throws -> (String,Data?) {
        guard var url = URL(string: base), url.scheme == "https", url.host != nil, url.user == nil, url.password == nil,
              !key.isEmpty, !model.isEmpty else { throw URLError(.badURL) }
        url.append(path:render ? "images/edits":"chat/completions")
        var req = URLRequest(url:url,timeoutInterval:render ? 120:25)
        req.httpMethod = "POST"
        req.setValue("Bearer "+key,forHTTPHeaderField:"Authorization")
        if render {
            let boundary = UUID().uuidString
            req.setValue("multipart/form-data; boundary="+boundary,forHTTPHeaderField:"Content-Type")
            var body = Data()
            for (name,value) in [("model",model),("prompt",prompt)] {
                body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
            }
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"image\"; filename=\"area.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".utf8))
            body.append(image)
            body.append(Data("\r\n--\(boundary)--\r\n".utf8))
            req.httpBody = body
        } else {
            req.setValue("application/json",forHTTPHeaderField:"Content-Type")
            let contents:[[String:Any]] = [["type":"text","text":prompt],["type":"image_url","image_url":["url":"data:image/jpeg;base64,"+image.base64EncodedString()]]]
            req.httpBody = try JSONSerialization.data(withJSONObject:["model":model,"messages":[["role":"user","content":contents]]])
        }
        let session = URLSession(configuration: .ephemeral, delegate: PlanNoRedirect(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let (data,response) = try await session.data(for:req)
        guard (response as? HTTPURLResponse)?.statusCode == 200,let result = try JSONSerialization.jsonObject(with:data) as? [String:Any] else { throw URLError(.badServerResponse) }
        if render,let b64 = (result["data"] as? [[String:Any]])?.first?["b64_json"] as? String,let bytes = Data(base64Encoded:b64),let jpg = LibraryImageData.downsample(bytes) { return ("",jpg) }
        if !render,let message = (result["choices"] as? [[String:Any]])?.first?["message"] as? [String:Any],let text = message["content"] as? String,!text.isEmpty { return (text,nil) }
        throw URLError(.cannotParseResponse)
    }
}

/// Optional deployment of the shared plan API. The service owns provider credentials.
/// The iPhone uses the same on-device planner when there is no connection or deployment.
struct OrganizingPlanService {
    let url: URL

    static var configured: Self? {
        let value = Bundle.main.object(forInfoDictionaryKey: "OrganizingPlanURL") as? String
        #if DEBUG
        if let override = ProcessInfo.processInfo.environment["PAW_PLAN_DEBUG_URL"] {
            return make(from: override)
        }
        #endif
        if let configured = make(from: value) { return configured }
        #if DEBUG && targetEnvironment(simulator)
        if !ProcessInfo.processInfo.arguments.contains("--ui-testing") {
            return make(from: "http://127.0.0.1:8841/v1/plan")
        }
        #endif
        return nil
    }

    private static func make(from value: String?) -> Self? {
        guard let value, let url = URL(string: value), url.user == nil, url.password == nil else { return nil }
        if url.scheme == "https", url.host != nil { return Self(url: url) }
        #if DEBUG
        if url.scheme == "http", ["localhost", "127.0.0.1"].contains(url.host ?? "") { return Self(url: url) }
        #endif
        return nil
    }

    struct Result {
        let scan: OrganizingScan
        let advice: OrganizingServiceAdvice?
        let cloudFellBack: Bool
    }

    struct Context: Encodable {
        let kind: String
        let fixed: [String: String]
        let available: [String]
        let blocked: [String]
        let preference: String?

        init(_ session: OrganizingSession) {
            kind = session.kind.rawValue
            fixed = session.stages.filter { $0.status == .done || $0.manualPosition }
                .reduce(into: [:]) { $0[$1.group.rawValue] = $1.position.serviceCode }
            available = session.confirmed.map(\.serviceCode).sorted()
            blocked = (session.blocked ?? []).map(\.serviceCode).sorted()
            preference = session.reference?.explicitlyChosen == true ? session.reference?.preference?.rawValue : nil
        }
    }

    func plan(_ image: Data, reference: Data?, context: Context) async throws -> Result {
        let boundary = UUID().uuidString
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 95
        configuration.timeoutIntervalForResource = 100
        let session = URLSession(configuration: configuration, delegate: PlanNoRedirect(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue("1", forHTTPHeaderField: "X-Desk")
        var body = Data()
        func appendPart(name: String, data: Data, filename: String? = nil) {
            var header = "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\""
            if let filename { header += "; filename=\"\(filename)\"\r\nContent-Type: image/jpeg" }
            body.append(Data((header + "\r\n\r\n").utf8))
            body.append(data)
            body.append(Data("\r\n".utf8))
        }
        appendPart(name: "mode", data: Data("quality".utf8))
        appendPart(name: "context", data: try JSONEncoder().encode(context))
        appendPart(name: "photo", data: image, filename: "organize.jpg")
        if let reference { appendPart(name: "reference", data: reference, filename: "reference.jpg") }
        body.append(Data("--\(boundary)--\r\n".utf8))
        request.httpBody = body
        let (data, response) = try await session.data(for: request)
        guard data.count <= 1_048_576, (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try Self.decode(data, kind: OrganizingKind(rawValue: context.kind) ?? .corner, hasReference: reference != nil)
    }

    static func decode(_ data: Data, kind: OrganizingKind, hasReference: Bool) throws -> Result {
        let payload = try JSONDecoder().decode(Contract.self, from: data)
        guard payload.version == 1, payload.status == "ready",
              ["cloud", "local"].contains(payload.source) else { throw URLError(.cannotParseResponse) }
        let observations = OrganizingScan.reviewable(payload.items.prefix(40).compactMap { item -> OrganizingObservation? in
            guard let group = OrganizingGroup(rawValue: item.group), item.box.count == 4,
                  item.box.allSatisfy({ $0.isFinite && (0...1).contains($0) }) else { return nil }
            let box = CGRect(x: item.box[0], y: item.box[1], width: item.box[2] - item.box[0], height: item.box[3] - item.box[1])
            guard box.width > 0.01, box.height > 0.01 else { return nil }
            let name = clean(item.name, limit: 30)
            let keep = ["显示屏", "笔记本电脑", "键盘"].contains(name ?? "")
            let uncertain = item.uncertain == true || name == nil
            return .init(group: group, name: uncertain ? nil : name, box: box, uncertain: uncertain, keepsInPlace: keep)
        })
        guard !observations.isEmpty else { throw URLError(.cannotParseResponse) }
        let scan = OrganizingScan(kind: kind, observations: observations,
                                  source: payload.source == "cloud" ? .service : .localService,
                                  elapsedMS: max(0, payload.elapsedMs))
        let observed = Set(observations.map(\.group))
        var accepted: Set<OrganizingGroup> = []
        let steps: [OrganizingServiceAdvice.Step] = (payload.stages ?? []).prefix(16).compactMap { step in
            guard let group = OrganizingGroup(rawValue: step.group), observed.contains(group),
                  let zone = payload.layout?.first(where: { $0.group == step.group }),
                  let code = zone.positionCode, let position = OrganizingPosition(serviceCode: code),
                  code == step.positionCode, accepted.insert(group).inserted else { return nil }
            return .init(group: group, position: position, action: clean(step.action, limit: 160),
                         check: clean(step.check, limit: 100), reason: clean(step.reason, limit: 100))
        }
        let referenceSource: OrganizingServiceAdvice.ReferenceSource? = hasReference
            ? (payload.referenceSource.flatMap(OrganizingServiceAdvice.ReferenceSource.init(rawValue:)) ?? .unreadable)
            : nil
        let advice = OrganizingServiceAdvice(steps: steps, reference: hasReference && referenceSource != .unreadable ? clean(payload.reference, limit: 150) : nil,
                                             referenceSource: referenceSource)
        return .init(scan: scan, advice: steps.isEmpty && referenceSource == nil ? nil : advice,
                     cloudFellBack: payload.warnings?.contains("cloud_failed") == true)
    }

    private static func clean(_ value: String?, limit: Int) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return String(value.prefix(limit))
    }

    private struct Contract: Decodable {
        var version: Int
        var status: String
        var source: String
        var elapsedMs: Int
        var items: [Item]
        var layout: [Zone]?
        var stages: [Step]?
        var reference: String?
        var referenceSource: String?
        var warnings: [String]?

        struct Item: Decodable { var group: String; var name: String?; var box: [CGFloat]; var uncertain: Bool? }
        struct Zone: Decodable { var group: String; var positionCode: String? }
        struct Step: Decodable {
            var group: String
            var positionCode: String?
            var action: String?
            var check: String?
            var reason: String?
        }
    }
}

private final class PlanNoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

struct OrganizingMetric: Codable, Equatable {
    let id: UUID
    let kind: String
    let groups: Int
    let completed: Int
    let reference: Bool

    init?(before: OrganizingSession, after: OrganizingSession) {
        guard !after.stages.isEmpty else { return nil }
        if after.completed > before.completed {
            kind = after.isFinished ? "finish" : "step"
        } else if before.stages.isEmpty || before.source != after.source ||
                    before.usedImageReference != after.usedImageReference {
            kind = "plan"
        } else { return nil }
        id = UUID()
        groups = after.stages.count
        completed = after.completed
        reference = after.usedImageReference
    }
}

@MainActor
enum OrganizingMetrics {
    static let preference = NestLocal.key("organizing.shareUsage.v1")
    private static var sending = false

    static func sync(_ event: OrganizingMetric? = nil) {
        guard let base = OrganizingPlanService.configured?.url,
              let endpoint = URL(string: "/api/events", relativeTo: base)?.absoluteURL else { return }
        let defaults = UserDefaults.standard
        let key = NestLocal.key("organizing.pending." + endpoint.absoluteString)
        guard defaults.bool(forKey: preference) else {
            defaults.removeObject(forKey: key)
            return
        }
        if let event, let data = try? JSONEncoder().encode(event) {
            let old = defaults.array(forKey: key) as? [Data] ?? []
            defaults.set(Array((old + [data]).suffix(100)), forKey: key)
        }
        guard !sending else { return }
        sending = true
        Task {
            defer { sending = false }
            let session = URLSession(configuration: .ephemeral, delegate: PlanNoRedirect(), delegateQueue: nil)
            defer { session.finishTasksAndInvalidate() }
            while defaults.bool(forKey: preference),
                  let data = (defaults.array(forKey: key) as? [Data])?.first {
                var request = URLRequest(url: endpoint, timeoutInterval: 8)
                request.httpMethod = "POST"
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.setValue("1", forHTTPHeaderField: "X-Desk")
                request.httpBody = data
                guard let (_, response) = try? await session.data(for: request),
                      (response as? HTTPURLResponse)?.statusCode == 200 else { break }
                var remaining = defaults.array(forKey: key) as? [Data] ?? []
                remaining.removeAll { $0 == data }
                defaults.set(remaining, forKey: key)
            }
        }
    }
}
