import ActivityKit
import Foundation
import SwiftUI

@MainActor enum OrganizingLiveActivity {
    static var enabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    static func isShowing(_ id: UUID) -> Bool {
        Activity<OrganizingActivityAttributes>.activities.contains {
            $0.attributes.captureID == id && ($0.activityState == .active || $0.activityState == .stale)
        }
    }

    static func show(_ id: UUID, session: OrganizingSession) throws {
        guard enabled, session.isActive, !session.stages.isEmpty, !isShowing(id) else { return }
        let previous = Activity<OrganizingActivityAttributes>.activities
        _ = try Activity.request(attributes: OrganizingActivityAttributes(captureID: id),
                                 content: content(for: session, observedAt: .now), pushType: nil)
        Task {
            for activity in previous where activity.attributes.captureID != id {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    static func refresh(_ id: UUID, session: OrganizingSession) {
        let relevant = Activity<OrganizingActivityAttributes>.activities.filter { $0.attributes.captureID == id }
        guard !relevant.isEmpty else { return }
        let latest = content(for: session, observedAt: session.updatedAt)
        let finished = session.isFinished || session.stages.isEmpty
        Task {
            for activity in relevant {
                if finished {
                    await activity.end(latest, dismissalPolicy: .immediate, timestamp: session.updatedAt)
                } else if activity.content.state != latest.state {
                    await activity.update(latest, timestamp: session.updatedAt)
                }
            }
        }
    }

    static func hide(_ id: UUID) {
        let relevant = Activity<OrganizingActivityAttributes>.activities.filter { $0.attributes.captureID == id }
        Task {
            for activity in relevant {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    private static func content(for session: OrganizingSession, observedAt: Date) -> ActivityContent<OrganizingActivityAttributes.ContentState> {
        .init(state: .init(completed: session.completed, total: session.stages.count,
                           waiting: session.pending == nil && session.deferred > 0),
              staleDate: observedAt.addingTimeInterval(2 * 60 * 60))
    }
}

@MainActor @Observable final class OrganizingActivityRoute {
    var visiblePhoto: UUID?
    var requestedPhoto: UUID?
}

private struct OrganizingActivityRouteKey: EnvironmentKey {
    static let defaultValue: OrganizingActivityRoute? = nil
}

extension EnvironmentValues {
    var organizingActivityRoute: OrganizingActivityRoute? {
        get { self[OrganizingActivityRouteKey.self] }
        set { self[OrganizingActivityRouteKey.self] = newValue }
    }
}
