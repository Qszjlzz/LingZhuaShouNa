import ActivityKit
import Foundation

struct OrganizingActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let completed: Int
        let total: Int
        let waiting: Bool

        var fraction: Double { total > 0 ? Double(completed) / Double(total) : 0 }
        var count: String { "\(completed)/\(total)" }
    }

    let captureID: UUID

    var resumeURL: URL? {
        var route = URLComponents()
        route.scheme = "smartpawnest"
        route.host = "organizing"
        route.path = "/" + captureID.uuidString
        return route.url
    }

    static func captureID(for url: URL) -> UUID? {
        guard let route = URLComponents(url: url, resolvingAgainstBaseURL: false),
              route.scheme == "smartpawnest", route.host == "organizing",
              route.query == nil, route.fragment == nil, route.user == nil,
              route.password == nil, route.port == nil, route.path.hasPrefix("/") else { return nil }
        return UUID(uuidString: String(route.path.dropFirst()))
    }
}
