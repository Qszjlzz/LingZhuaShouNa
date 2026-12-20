import ActivityKit
import SwiftUI
import WidgetKit

@main struct OrganizingActivityWidget: Widget {
    private let orange = Color(red: 0.98, green: 0.54, blue: 0.23)
    private let cream = Color(red: 1, green: 0.98, blue: 0.93)
    private let brown = Color(red: 0.34, green: 0.21, blue: 0.15)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: OrganizingActivityAttributes.self) { context in
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(context.state.waiting || context.isStale ? "继续整理" : "正在整理", systemImage: "pawprint.fill")
                        .font(.headline)
                    Spacer()
                    Text("已完成 \(context.state.count) 组").font(.subheadline.monospacedDigit())
                }
                ProgressView(value: context.state.fraction).tint(orange)
                Text("轻点回到这一处").font(.caption).foregroundStyle(brown.opacity(0.82))
            }
            .padding(16)
            .foregroundStyle(brown)
            .activityBackgroundTint(cream)
            .activitySystemActionForegroundColor(brown)
            .widgetURL(context.attributes.resumeURL)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("灵爪收纳", systemImage: "pawprint.fill").foregroundStyle(orange)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.state.count).font(.subheadline.monospacedDigit())
                        .accessibilityLabel("已完成 \(context.state.count) 组")
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        ProgressView(value: context.state.fraction).tint(orange)
                        Text(context.state.waiting || context.isStale ? "接着整理这一处" : "轻点回到整理").font(.caption)
                    }.padding(.horizontal, 5)
                }
            } compactLeading: {
                Image(systemName: "pawprint.fill").foregroundStyle(orange)
                    .accessibilityLabel("灵爪收纳")
            } compactTrailing: {
                Text(context.state.count).font(.caption2.monospacedDigit())
                    .accessibilityLabel("已完成 \(context.state.count) 组")
            } minimal: {
                Image(systemName: "pawprint.fill").foregroundStyle(orange)
                    .accessibilityLabel("灵爪收纳")
            }
            .widgetURL(context.attributes.resumeURL)
            .keylineTint(orange)
        }
    }
}
